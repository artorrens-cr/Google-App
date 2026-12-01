import {useEffect, useRef, useState} from 'react';
import {onAuthStateChanged, signOut, User} from 'firebase/auth';
import {
  Bell,
  BellOff,
  Check,
  Copy,
  Download,
  ExternalLink,
  EyeOff,
  LogOut,
  Menu,
  X,
} from 'lucide-react';
import {
  CloudSyncAppIcon,
  GlobalSearchAppIcon,
  NewChatAppIcon,
  NotesAppIcon,
  PrivacyAppIcon,
  QuickRepliesAppIcon,
  SettingsAppIcon,
  VoiceTranscribeAppIcon,
  WhatsAppAppIcon,
} from './components/BrandIcons';
import {CodemagicModal} from './components/CodemagicModal';
import {GlobalSearchModal} from './components/GlobalSearchModal';
import {NewChatModal} from './components/NewChatModal';
import {NotesModal} from './components/NotesModal';
import {QuickRepliesModal} from './components/QuickRepliesModal';
import {VoiceTranscribeModal} from './components/VoiceTranscribeModal';
import {auth, signInWithGoogleWorkspace} from './firebase';
import {
  deleteNoteRemote,
  deleteQuickReplyRemote,
  ensureUserBootstrap,
  LIMITS,
  saveNoteRemote,
  saveQuickReplyRemote,
  saveSettingsRemote,
  subscribeWorkspace,
} from './firestoreSync';
import {loadWorkspace, saveWorkspace} from './storage';
import {
  ACCOUNT_COLOR_OPTIONS,
  AccountColorKey,
  getAccountColorMeta,
  QuickReplyTemplate,
  TabId,
  WorkspaceNote,
  WorkspaceSettings,
  WorkspaceState,
} from './types';

const WHATSAPP_TABS: TabId[] = ['whatsapp1', 'whatsapp2', 'whatsapp3'];

const SESSION_UUIDS: Record<TabId, string> = {
  whatsapp1: 'A0000001-0000-0000-0000-000000000003',
  whatsapp2: 'A0000001-0000-0000-0000-000000000004',
  whatsapp3: 'A0000001-0000-0000-0000-000000000005',
};

function buildMacSyncPayload(user: User): string {
  const raw = user.toJSON() as {stsTokenManager?: {refreshToken?: string}};
  const token =
    user.refreshToken ||
    raw.stsTokenManager?.refreshToken ||
    (user as unknown as {stsTokenManager?: {refreshToken?: string}}).stsTokenManager?.refreshToken ||
    '';
  return JSON.stringify({
    refreshToken: token,
    uid: user.uid,
    email: user.email || '',
    displayName: user.displayName || '',
  });
}

export default function App() {
  const [workspace, setWorkspace] = useState<WorkspaceState>(() => loadWorkspace());
  const [activeTab, setActiveTab] = useState<TabId>('whatsapp1');
  const [codemagicOpen, setCodemagicOpen] = useState(false);

  const [unreadCounts, setUnreadCounts] = useState<Record<TabId, number>>({
    whatsapp1: 0,
    whatsapp2: 0,
    whatsapp3: 0,
  });

  // Firebase Auth state
  const [user, setUser] = useState<User | null>(null);
  const [authReady, setAuthReady] = useState(false);
  const [authBusy, setAuthBusy] = useState(false);
  const [authError, setAuthError] = useState<string | null>(null);
  const [copiedCode, setCopiedCode] = useState(false);
  const [macCodeModalOpen, setMacCodeModalOpen] = useState(false);
  const macCodeTextareaRef = useRef<HTMLTextAreaElement | null>(null);
  const isMacAuthMode =
    typeof window !== 'undefined' &&
    new URLSearchParams(window.location.search).get('macos_auth') === '1';

  // Settings & feature modal state
  const [settingsOpen, setSettingsOpen] = useState(false);
  const [globalSearchOpen, setGlobalSearchOpen] = useState(false);
  const [voiceTranscribeOpen, setVoiceTranscribeOpen] = useState(false);
  const [newChatOpen, setNewChatOpen] = useState(false);
  const [quickRepliesOpen, setQuickRepliesOpen] = useState(false);
  const [notesOpen, setNotesOpen] = useState(false);
  const [draftSettings, setDraftSettings] = useState<WorkspaceSettings>(workspace.settings);
  const [floatingPreviewTab, setFloatingPreviewTab] = useState<TabId | null>(null);
  const [dueNoteAlert, setDueNoteAlert] = useState<WorkspaceNote | null>(null);
  const floatingPreviewTimerRef = useRef<number | null>(null);

  useEffect(() => {
    saveWorkspace(workspace);
  }, [workspace]);

  useEffect(() => {
    const onKeyDown = (event: KeyboardEvent) => {
      if (!(event.metaKey || event.ctrlKey) || !event.shiftKey) return;
      const key = event.key.toLowerCase();
      if (key === 'p') {
        event.preventDefault();
        setWorkspace((prev) => ({...prev, privacyMode: !prev.privacyMode}));
      } else if (key === 'k') {
        event.preventDefault();
        setGlobalSearchOpen((open) => !open);
      } else if (key === 't') {
        event.preventDefault();
        setVoiceTranscribeOpen((open) => !open);
      } else if (key === 'n') {
        event.preventDefault();
        setNewChatOpen((open) => !open);
      } else if (key === 'r') {
        event.preventDefault();
        setQuickRepliesOpen((open) => !open);
      } else if (key === 'l') {
        event.preventDefault();
        setNotesOpen((open) => !open);
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, []);

  useEffect(() => {
    const unsub = onAuthStateChanged(auth, (firebaseUser) => {
      setUser(firebaseUser);
      setAuthReady(true);
    });
    return () => unsub();
  }, []);

  useEffect(() => {
    if (!authReady || !user) return;

    let active = true;
    let unsubscribeFirestore: (() => void) | null = null;

    void (async () => {
      await ensureUserBootstrap(user, workspace.settings);
      if (!active) return;

      unsubscribeFirestore = subscribeWorkspace(user.uid, {
        onSettings: (settings) => {
          setWorkspace((prev) => ({...prev, settings}));
        },
        onQuickReplies: (quickReplies) => {
          setWorkspace((prev) => ({...prev, quickReplies}));
        },
        onNotes: (notes) => {
          setWorkspace((prev) => ({...prev, notes}));
        },
      });
    })();

    return () => {
      active = false;
      if (unsubscribeFirestore) {
        unsubscribeFirestore();
      }
    };
  }, [authReady, user]);

  useEffect(() => {
    const checkDueReminders = () => {
      const now = Date.now();
      const due = workspace.notes.find(
        (n) => !n.isDone && !n.reminderFired && n.reminderAtMs > 0 && n.reminderAtMs <= now,
      );
      if (!due) return;

      const updated: WorkspaceNote = {...due, reminderFired: true, updatedAtMs: now};
      setWorkspace((prev) => ({
        ...prev,
        notes: prev.notes.map((item) => (item.id === updated.id ? updated : item)),
      }));
      if (user) {
        void saveNoteRemote(user.uid, updated);
      }
      setDueNoteAlert(updated);
      window.setTimeout(() => {
        setDueNoteAlert((curr) => (curr?.id === updated.id ? null : curr));
      }, 6500);
    };

    checkDueReminders();
    const timer = window.setInterval(checkDueReminders, 10000);
    return () => window.clearInterval(timer);
  }, [workspace.notes, user]);

  useEffect(() => {
    if (!isMacAuthMode || !authReady || !user) return;
    const refreshToken =
      user.refreshToken ||
      (user as unknown as {stsTokenManager?: {refreshToken?: string}}).stsTokenManager?.refreshToken;
    if (!refreshToken) return;

    const params = new URLSearchParams({
      refreshToken,
      uid: user.uid,
      email: user.email || '',
      displayName: user.displayName || '',
    });
    window.location.href = `whatsappplus://auth?${params.toString()}`;
  }, [isMacAuthMode, authReady, user]);

  const tabLabel = (id: TabId): string => {
    switch (id) {
      case 'whatsapp1':
        return workspace.settings.whatsapp1Label || 'WhatsApp 1';
      case 'whatsapp2':
        return workspace.settings.whatsapp2Label || 'WhatsApp 2';
      case 'whatsapp3':
        return workspace.settings.whatsapp3Label || 'WhatsApp 3';
    }
  };

  const tabColor = (id: TabId): AccountColorKey => {
    switch (id) {
      case 'whatsapp1':
        return workspace.settings.whatsapp1Color || 'green';
      case 'whatsapp2':
        return workspace.settings.whatsapp2Color || 'blue';
      case 'whatsapp3':
        return workspace.settings.whatsapp3Color || 'amber';
    }
  };

  const tabDnd = (id: TabId): boolean => {
    switch (id) {
      case 'whatsapp1':
        return Boolean(workspace.settings.whatsapp1Dnd);
      case 'whatsapp2':
        return Boolean(workspace.settings.whatsapp2Dnd);
      case 'whatsapp3':
        return Boolean(workspace.settings.whatsapp3Dnd);
    }
  };

  const tabSlotNumber = (id: TabId): string => {
    switch (id) {
      case 'whatsapp1':
        return '1';
      case 'whatsapp2':
        return '2';
      case 'whatsapp3':
        return '3';
    }
  };

  const handleGoogleSignIn = async () => {
    setAuthError(null);
    setAuthBusy(true);
    try {
      await signInWithGoogleWorkspace();
    } catch (err) {
      setAuthError(err instanceof Error ? err.message : 'No se pudo iniciar sesión con Google.');
    } finally {
      setAuthBusy(false);
    }
  };

  const handleSignOut = async () => {
    setAuthError(null);
    await signOut(auth);
  };

  const copyMacSyncPayload = async () => {
    if (!user) return;
    const payload = buildMacSyncPayload(user);
    try {
      await navigator.clipboard.writeText(payload);
      setCopiedCode(true);
      setTimeout(() => setCopiedCode(false), 2200);
    } catch {
      setMacCodeModalOpen(true);
    }
  };

  const openMacSyncCodeModal = () => {
    setMacCodeModalOpen(true);
    void copyMacSyncPayload();
  };

  const updateAccountLabel = (tab: TabId, value: string) => {
    const fallback = `WhatsApp ${tabSlotNumber(tab)}`;
    const nextValue = value.trim().slice(0, LIMITS.LABEL_MAX) || fallback;
    const nextSettings: WorkspaceSettings = {
      ...workspace.settings,
      ...(tab === 'whatsapp1' ? {whatsapp1Label: nextValue} : {}),
      ...(tab === 'whatsapp2' ? {whatsapp2Label: nextValue} : {}),
      ...(tab === 'whatsapp3' ? {whatsapp3Label: nextValue} : {}),
    };
    setWorkspace((prev) => ({...prev, settings: nextSettings}));
    if (user) {
      void saveSettingsRemote(user.uid, nextSettings);
    }
  };

  const updateAccountColor = (tab: TabId, color: AccountColorKey) => {
    const nextSettings: WorkspaceSettings = {
      ...workspace.settings,
      ...(tab === 'whatsapp1' ? {whatsapp1Color: color} : {}),
      ...(tab === 'whatsapp2' ? {whatsapp2Color: color} : {}),
      ...(tab === 'whatsapp3' ? {whatsapp3Color: color} : {}),
    };
    setWorkspace((prev) => ({...prev, settings: nextSettings}));
    if (user) {
      void saveSettingsRemote(user.uid, nextSettings);
    }
  };

  const toggleAccountDnd = (tab: TabId) => {
    const nextDnd = !tabDnd(tab);
    const nextSettings: WorkspaceSettings = {
      ...workspace.settings,
      ...(tab === 'whatsapp1' ? {whatsapp1Dnd: nextDnd} : {}),
      ...(tab === 'whatsapp2' ? {whatsapp2Dnd: nextDnd} : {}),
      ...(tab === 'whatsapp3' ? {whatsapp3Dnd: nextDnd} : {}),
    };
    setWorkspace((prev) => ({...prev, settings: nextSettings}));
    if (user) {
      void saveSettingsRemote(user.uid, nextSettings);
    }
  };

  const togglePrivacyMode = () => {
    setWorkspace((prev) => ({...prev, privacyMode: !prev.privacyMode}));
  };

  const handleSaveQuickReply = (reply: QuickReplyTemplate) => {
    setWorkspace((prev) => {
      const exists = prev.quickReplies.some((item) => item.id === reply.id);
      const next = exists
        ? prev.quickReplies.map((item) => (item.id === reply.id ? reply : item))
        : [...prev.quickReplies, reply];
      next.sort((a, b) => a.title.localeCompare(b.title));
      return {...prev, quickReplies: next};
    });
    if (user) {
      void saveQuickReplyRemote(user.uid, reply);
    }
  };

  const handleDeleteQuickReply = (id: string) => {
    setWorkspace((prev) => ({
      ...prev,
      quickReplies: prev.quickReplies.filter((item) => item.id !== id),
    }));
    if (user) {
      void deleteQuickReplyRemote(user.uid, id);
    }
  };

  const sortNotesList = (list: WorkspaceNote[]): WorkspaceNote[] =>
    [...list].sort((a, b) => {
      if (a.isDone !== b.isDone) return a.isDone ? 1 : -1;
      if (a.reminderAtMs > 0 && b.reminderAtMs > 0) return a.reminderAtMs - b.reminderAtMs;
      if (a.reminderAtMs > 0) return -1;
      if (b.reminderAtMs > 0) return 1;
      return b.updatedAtMs - a.updatedAtMs;
    });

  const handleSaveNote = (note: WorkspaceNote) => {
    setWorkspace((prev) => {
      const exists = prev.notes.some((item) => item.id === note.id);
      const next = exists
        ? prev.notes.map((item) => (item.id === note.id ? note : item))
        : [...prev.notes, note];
      return {...prev, notes: sortNotesList(next)};
    });
    if (user) {
      void saveNoteRemote(user.uid, note);
    }
  };

  const handleToggleNoteDone = (note: WorkspaceNote) => {
    const updated: WorkspaceNote = {
      ...note,
      isDone: !note.isDone,
      updatedAtMs: Date.now(),
    };
    handleSaveNote(updated);
  };

  const handleDeleteNote = (id: string) => {
    setWorkspace((prev) => ({
      ...prev,
      notes: prev.notes.filter((item) => item.id !== id),
    }));
    if (user) {
      void deleteNoteRemote(user.uid, id);
    }
  };

  const saveSettings = (e: React.FormEvent) => {
    e.preventDefault();
    const cleaned: WorkspaceSettings = {
      whatsapp1Label:
        draftSettings.whatsapp1Label.trim().slice(0, LIMITS.LABEL_MAX) || 'WhatsApp 1',
      whatsapp2Label:
        draftSettings.whatsapp2Label.trim().slice(0, LIMITS.LABEL_MAX) || 'WhatsApp 2',
      whatsapp3Label:
        draftSettings.whatsapp3Label.trim().slice(0, LIMITS.LABEL_MAX) || 'WhatsApp 3',
      whatsapp1Color: draftSettings.whatsapp1Color || 'green',
      whatsapp2Color: draftSettings.whatsapp2Color || 'blue',
      whatsapp3Color: draftSettings.whatsapp3Color || 'amber',
      whatsapp1Dnd: Boolean(draftSettings.whatsapp1Dnd),
      whatsapp2Dnd: Boolean(draftSettings.whatsapp2Dnd),
      whatsapp3Dnd: Boolean(draftSettings.whatsapp3Dnd),
    };
    setWorkspace((prev) => ({...prev, settings: cleaned}));
    if (user) {
      void saveSettingsRemote(user.uid, cleaned);
    }
    setSettingsOpen(false);
  };

  const openSettingsModal = () => {
    setDraftSettings(workspace.settings);
    setSettingsOpen(true);
  };

  const triggerFloatingBannerPreview = (tab: TabId) => {
    setFloatingPreviewTab(tab);
    if (floatingPreviewTimerRef.current !== null) {
      window.clearTimeout(floatingPreviewTimerRef.current);
    }
    floatingPreviewTimerRef.current = window.setTimeout(() => {
      setFloatingPreviewTab(null);
      floatingPreviewTimerRef.current = null;
    }, 4500);
  };

  const simulateUnreadMessage = (tab: TabId) => {
    setUnreadCounts((prev) => ({
      ...prev,
      [tab]: (prev[tab] ?? 0) + 1,
    }));
    if (!tabDnd(tab)) {
      triggerFloatingBannerPreview(tab);
    }
  };

  const clearUnreadMessages = (tab: TabId) => {
    setUnreadCounts((prev) => ({
      ...prev,
      [tab]: 0,
    }));
  };

  if (isMacAuthMode) {
    return (
      <div className="flex min-h-screen items-center justify-center bg-[#16171a] p-6 text-[#f5f5f7]">
        <div className="w-full max-w-md rounded-xl border border-white/10 bg-[#1d1f23] p-6 text-center shadow-2xl">
          <img
            src="/whatsapp-plus-icon.png"
            alt="WhatsApp +"
            className="mx-auto mb-4 h-16 w-16 object-contain drop-shadow-lg"
          />
          <h1 className="text-lg font-semibold">Conectar WhatsApp + en tu Mac</h1>
          <p className="mt-1.5 text-[13px] text-[#98989f]">
            Inicia sesión con tu cuenta de Google para sincronizar tus 3 cuentas de WhatsApp entre Mac y Web.
          </p>

          {user ? (
            <div className="mt-5 space-y-3">
              <div className="rounded-lg border border-emerald-500/30 bg-emerald-500/10 px-3 py-2 text-[12.5px] text-emerald-300">
                Sesión iniciada como {user.email}
              </div>
              <button
                type="button"
                onClick={openMacSyncCodeModal}
                className="w-full rounded-lg bg-[#25D366] px-4 py-2 text-[13px] font-semibold text-[#0b1f12] transition-opacity hover:opacity-90"
              >
                {copiedCode ? 'Código copiado para Mac' : 'Ver / Copiar código de enlace para Mac'}
              </button>
            </div>
          ) : (
            <button
              type="button"
              disabled={authBusy}
              onClick={handleGoogleSignIn}
              className="mt-5 w-full rounded-lg bg-[#25D366] px-4 py-2.5 text-[13px] font-semibold text-[#0b1f12] transition-opacity hover:opacity-90 disabled:opacity-50"
            >
              {authBusy ? 'Conectando...' : 'Continuar con Google'}
            </button>
          )}
          {authError && <p className="mt-3 text-[12px] text-red-400">{authError}</p>}
        </div>
      </div>
    );
  }

  const renderWhatsAppButton = (tab: TabId) => {
    const selected = activeTab === tab;
    const unread = unreadCounts[tab] ?? 0;
    const isMuted = tabDnd(tab);
    const label = tabLabel(tab);
    const colorKey = tabColor(tab);
    const colorMeta = getAccountColorMeta(colorKey);
    return (
      <button
        key={tab}
        type="button"
        title={isMuted ? `${label} (No molestar activo)` : label}
        onClick={() => setActiveTab(tab)}
        className={`relative flex shrink-0 items-center gap-2.5 whitespace-nowrap rounded-lg px-3.5 py-1.5 transition-all ${
          selected
            ? 'bg-white/[0.13] text-[#f5f5f7] ring-1 ring-white/[0.16]'
            : 'text-[#98989f] hover:bg-white/[0.06] hover:text-[#f5f5f7]'
        }`}
      >
        <div className="relative mr-0.5 flex items-center justify-center">
          <WhatsAppAppIcon className="h-6 w-6" colorKey={colorKey} />
          {unread > 0 && !isMuted && (
            <span className="absolute -right-1.5 -top-1 rounded-full bg-[#ff3b30] px-1 text-[9px] font-bold leading-[14px] text-white tabular-nums ring-1 ring-[#16171a]">
              {unread > 99 ? '99+' : unread}
            </span>
          )}
        </div>
        <span
          className="h-2 w-2 shrink-0 rounded-full"
          style={{backgroundColor: colorMeta.hex}}
        />
        <span
          className={`max-w-[140px] truncate text-[12px] font-medium transition-[filter] duration-150 ${
            workspace.privacyMode ? 'blur-[4px] hover:blur-none' : ''
          }`}
        >
          {label}
        </span>
        {isMuted && (
          <BellOff
            className="h-3.5 w-3.5 shrink-0 text-[#98989f]"
            aria-label="No molestar activo"
          />
        )}
        {selected && (
          <span
            className="absolute -bottom-1 left-1/2 h-[2.5px] w-5 -translate-x-1/2 rounded-full"
            style={{backgroundColor: colorMeta.hex}}
          />
        )}
      </button>
    );
  };

  const renderWhatsAppAccountCard = (tab: TabId) => {
    const label = tabLabel(tab);
    const slot = tabSlotNumber(tab);
    const unread = unreadCounts[tab] ?? 0;
    const isMuted = tabDnd(tab);
    const privacy = workspace.privacyMode;
    const sessionUUID = SESSION_UUIDS[tab];
    const colorKey = tabColor(tab);
    const colorMeta = getAccountColorMeta(colorKey);

    return (
      <div className="flex h-full flex-col overflow-y-auto bg-[#16171a]">
        <div className="h-[3px] w-full shrink-0" style={{backgroundColor: colorMeta.hex}} />
        <div className="mx-auto w-full max-w-2xl space-y-5 p-6 lg:p-8">
          {privacy && (
            <div className="flex items-center justify-between gap-3 rounded-xl border border-purple-400/25 bg-purple-500/10 px-4 py-2.5 text-[12px] text-purple-200">
              <div className="flex items-center gap-2">
                <EyeOff className="h-4 w-4 shrink-0 text-purple-300" />
                <span>
                  <strong>Modo Privacidad activo:</strong> pasa el cursor sobre un elemento difuminado para verlo temporalmente.
                </span>
              </div>
              <button
                type="button"
                onClick={togglePrivacyMode}
                className="shrink-0 whitespace-nowrap rounded-lg border border-purple-300/25 bg-purple-500/20 px-2.5 py-1 text-[11.5px] font-medium text-white hover:bg-purple-500/30"
              >
                Desactivar
              </button>
            </div>
          )}

          <div className="flex flex-wrap items-center justify-between gap-4 rounded-xl border border-white/[0.08] bg-[#1d1f23] p-5">
            <div className="flex items-center gap-3.5">
              <WhatsAppAppIcon className="h-11 w-11 shrink-0" colorKey={colorKey} />
              <div>
                <div className="flex items-center gap-2">
                  <span
                    className="h-2.5 w-2.5 rounded-full"
                    style={{backgroundColor: colorMeta.hex}}
                  />
                  <h2
                    className={`text-[17px] font-semibold tracking-tight text-[#f5f5f7] transition-[filter] duration-150 ${
                      privacy ? 'blur-[6px] hover:blur-none' : ''
                    }`}
                  >
                    {label}
                  </h2>
                  {isMuted && (
                    <span className="inline-flex items-center gap-1 rounded-md border border-amber-400/25 bg-amber-500/10 px-2 py-0.5 text-[11px] font-medium text-amber-300">
                      <BellOff className="h-3 w-3" />
                      No molestar
                    </span>
                  )}
                </div>
                <p className="mt-0.5 text-[12.5px] text-[#98989f]">
                  Cuenta #{slot} · Color {colorMeta.label} · Sesión persistente en macOS
                </p>
              </div>
            </div>

            <a
              href="https://web.whatsapp.com"
              target="_blank"
              rel="noreferrer"
              className="flex shrink-0 items-center gap-2 whitespace-nowrap rounded-lg px-3.5 py-2 text-[12.5px] font-semibold text-white transition-opacity hover:opacity-90"
              style={{backgroundColor: colorMeta.bottomHex}}
            >
              <ExternalLink className="h-3.5 w-3.5" />
              Abrir WhatsApp Web
            </a>
          </div>

          <div className="rounded-xl border border-white/[0.08] bg-[#1d1f23] p-4">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <div>
                <div className="text-[12.5px] font-medium text-[#f5f5f7]">
                  Banner de notificación en macOS
                </div>
                <p className="mt-0.5 text-[11.5px] text-[#98989f]">
                  Muestra el ícono con el color de la cuenta en el cuadro izquierdo y mantiene el lado derecho limpio.
                </p>
              </div>
              <button
                type="button"
                onClick={() => triggerFloatingBannerPreview(tab)}
                className="shrink-0 whitespace-nowrap rounded-lg border border-white/10 bg-[#2a2d33] px-2.5 py-1 text-[11.5px] font-medium text-[#f5f5f7] transition-colors hover:bg-white/15"
              >
                Probar flotante
              </button>
            </div>

            <div className="mt-3.5 flex justify-center rounded-xl border border-white/[0.06] bg-[#131417] p-5">
              <div className="flex w-full max-w-[390px] items-center gap-3.5 rounded-[20px] border border-white/[0.14] bg-[#2c2e33]/95 px-4 py-3 shadow-[0_14px_34px_rgba(0,0,0,0.5)] backdrop-blur-xl">
                <WhatsAppAppIcon className="h-10 w-10 shrink-0 drop-shadow" colorKey={colorKey} />
                <div className="min-w-0 flex-1">
                  <div className="truncate text-[13.5px] font-semibold tracking-tight text-white">
                    {label} · Rachel Furati
                  </div>
                  <div className="truncate text-[12.5px] text-[#d1d1d6]">
                    4
                  </div>
                </div>
              </div>
            </div>
          </div>

          <div className="grid gap-4 sm:grid-cols-2">
            <div className="rounded-xl border border-white/[0.08] bg-[#1d1f23] p-4">
              <div className="text-[11.5px] font-medium text-[#98989f]">
                Nombre y color identificador
              </div>
              <input
                type="text"
                defaultValue={label}
                key={`${tab}-${label}`}
                maxLength={LIMITS.LABEL_MAX}
                onBlur={(e) => updateAccountLabel(tab, e.target.value)}
                onKeyDown={(e) => {
                  if (e.key === 'Enter') {
                    e.currentTarget.blur();
                  }
                }}
                placeholder={`WhatsApp ${slot}`}
                className={`mt-2 w-full rounded-lg border border-white/10 bg-[#16171a] px-3 py-2 text-[13px] text-[#f5f5f7] outline-none transition-[filter] duration-150 focus:border-white/30 ${
                  privacy ? 'blur-[5px] focus:blur-none hover:blur-none' : ''
                }`}
              />
              <div className="mt-3 flex items-center gap-2">
                {ACCOUNT_COLOR_OPTIONS.map((option) => {
                  const selected = option.key === colorKey;
                  return (
                    <button
                      key={option.key}
                      type="button"
                      title={option.label}
                      onClick={() => updateAccountColor(tab, option.key)}
                      className={`flex h-6 w-6 items-center justify-center rounded-full transition-transform ${
                        selected ? 'scale-110 ring-2 ring-white ring-offset-2 ring-offset-[#1d1f23]' : 'opacity-80 hover:opacity-100'
                      }`}
                      style={{backgroundColor: option.hex}}
                    >
                      {selected && <Check className="h-3.5 w-3.5 text-white drop-shadow" />}
                    </button>
                  );
                })}
              </div>
              <p className="mt-2 text-[11.5px] text-[#98989f]">
                Se sincroniza entre tus Macs al conectar Firebase.
              </p>
            </div>

            <div className="rounded-xl border border-white/[0.08] bg-[#1d1f23] p-4">
              <div className="flex items-center justify-between">
                <span className="text-[11.5px] font-medium text-[#98989f]">
                  Notificaciones y No molestar
                </span>
                <span className="font-mono text-[13px] font-semibold text-[#f5f5f7] tabular-nums">
                  {isMuted ? 'Silenciada' : `${unread} sin leer`}
                </span>
              </div>

              <button
                type="button"
                onClick={() => toggleAccountDnd(tab)}
                className={`mt-2.5 flex w-full items-center justify-between rounded-lg border px-3 py-2 text-[12px] font-medium transition-colors ${
                  isMuted
                    ? 'border-amber-400/35 bg-amber-500/15 text-amber-200 hover:bg-amber-500/20'
                    : 'border-white/10 bg-[#16171a] text-[#d1d1d6] hover:bg-white/[0.06]'
                }`}
              >
                <span className="flex items-center gap-2">
                  {isMuted ? <BellOff className="h-3.5 w-3.5 text-amber-300" /> : <Bell className="h-3.5 w-3.5 text-[#25D366]" />}
                  {isMuted ? 'No molestar activado' : 'Notificaciones activas'}
                </span>
                <span className="text-[11px] opacity-80">
                  {isMuted ? 'Activar' : 'Silenciar'}
                </span>
              </button>

              <div className="mt-2.5 flex items-center gap-2">
                <button
                  type="button"
                  onClick={() => simulateUnreadMessage(tab)}
                  className="flex flex-1 items-center justify-center gap-1.5 whitespace-nowrap rounded-lg border border-white/10 bg-[#2a2d33] px-3 py-1.5 text-[12px] font-medium text-[#f5f5f7] transition-colors hover:bg-white/15"
                >
                  <Bell className="h-3.5 w-3.5" style={{color: colorMeta.hex}} />
                  Probar badge
                </button>
                <button
                  type="button"
                  onClick={() => clearUnreadMessages(tab)}
                  disabled={unread === 0}
                  className="whitespace-nowrap rounded-lg border border-white/10 bg-[#16171a] px-3 py-1.5 text-[12px] text-[#98989f] transition-colors hover:text-[#f5f5f7] disabled:opacity-40"
                >
                  Limpiar
                </button>
              </div>
              <p className="mt-2 text-[11.5px] text-[#98989f]">
                Cuando silencias una cuenta, macOS pausa sus alertas, sonidos y conteo en el Dock.
              </p>
            </div>
          </div>

          <div className="grid gap-4 sm:grid-cols-2">
            <div className="rounded-xl border border-white/[0.08] bg-[#1d1f23] p-4">
              <div className="flex items-center justify-between gap-2">
                <div className="flex items-center gap-2 text-[12.5px] font-medium text-[#f5f5f7]">
                  <EyeOff className="h-4 w-4 text-[#D17FF9]" />
                  Modo Privacidad (Blur)
                </div>
                <button
                  type="button"
                  onClick={togglePrivacyMode}
                  className="rounded-md border border-white/10 bg-[#2a2d33] px-2 py-0.5 text-[11px] text-[#f5f5f7] hover:bg-white/15"
                >
                  {privacy ? 'Desactivar' : 'Probar'}
                </button>
              </div>
              <p className="mt-1.5 text-[12px] leading-relaxed text-[#98989f]">
                En macOS difumina la lista de chats, mensajes y fotos en WhatsApp Web (<span className="font-mono text-[11px] text-[#d1d1d6]">⌘⇧P</span>) y los revela al pasar el cursor.
              </p>
            </div>

            <div className="rounded-xl border border-white/[0.08] bg-[#1d1f23] p-4">
              <div className="flex items-center gap-2 text-[12.5px] font-medium text-[#f5f5f7]">
                <Download className="h-4 w-4 text-[#25D366]" />
                Historial reciente de descargas
              </div>
              <p className="mt-1.5 text-[12px] leading-relaxed text-[#98989f]">
                La app de Mac registra automáticamente los archivos recibidos en Descargas para abrirlos o ubicarlos en Finder con un clic.
              </p>
            </div>
          </div>

          <div className="rounded-xl border border-white/[0.08] bg-[#1d1f23] p-4">
            <div className="grid gap-3 text-[12px] sm:grid-cols-3">
              <div>
                <div className="text-[#98989f]">Barra de menú macOS</div>
                <div className="mt-1 flex items-center gap-1.5 text-[#d1d1d6]">
                  <Menu className="h-3.5 w-3.5 text-[#3FB9FF]" />
                  Acceso rápido superior
                </div>
              </div>
              <div>
                <div className="text-[#98989f]">Almacenamiento aislado</div>
                <div
                  className={`mt-1 truncate font-mono text-[11.5px] text-[#d1d1d6] transition-[filter] duration-150 ${
                    privacy ? 'blur-[4px] hover:blur-none' : ''
                  }`}
                >
                  {sessionUUID}
                </div>
              </div>
              <div>
                <div className="text-[#98989f]">Funciones activas en Mac</div>
                <div className="mt-1 text-[#d1d1d6]">
                  Privacidad, No molestar y ahorro RAM
                </div>
              </div>
            </div>
          </div>
        </div>
      </div>
    );
  };

  return (
    <div className="flex h-screen flex-col overflow-hidden bg-[#16171a] text-[#f5f5f7] select-none">
      {/* macOS Top Navigation Bar */}
      <header className="flex h-[54px] shrink-0 items-center justify-between gap-4 border-b border-white/[0.08] bg-[#1c1e22] px-5">
        <div className="flex min-w-0 items-center gap-4">
          <div className="leading-tight">
            <div className="whitespace-nowrap text-[13.5px] font-semibold tracking-tight text-[#f5f5f7]">
              WhatsApp +
            </div>
            <div className="font-mono text-[9.5px] text-[#98989f] tabular-nums">
              v1.1.0
            </div>
          </div>

          <div className="h-5 w-px shrink-0 bg-white/[0.12]" />

          <nav className="flex items-center gap-3 overflow-x-auto py-0.5" aria-label="Cuentas de WhatsApp">
            {WHATSAPP_TABS.map((tab) => renderWhatsAppButton(tab))}
          </nav>
        </div>

        {/* Right Utility Actions */}
        <div className="flex shrink-0 items-center gap-2.5">
          <button
            type="button"
            onClick={() => setGlobalSearchOpen(true)}
            title="Buscador global entre cuentas (⌘⇧K)"
            className={`flex shrink-0 items-center justify-center rounded-lg p-1.5 transition-colors ${
              globalSearchOpen
                ? 'bg-white/[0.13] ring-1 ring-white/[0.16]'
                : 'hover:bg-white/[0.06]'
            }`}
          >
            <GlobalSearchAppIcon className="h-5 w-5" active={globalSearchOpen} />
          </button>

          <button
            type="button"
            onClick={() => setVoiceTranscribeOpen(true)}
            title="Transcribir nota de voz (⌘⇧T)"
            className={`flex shrink-0 items-center justify-center rounded-lg p-1.5 transition-colors ${
              voiceTranscribeOpen
                ? 'bg-white/[0.13] ring-1 ring-white/[0.16]'
                : 'hover:bg-white/[0.06]'
            }`}
          >
            <VoiceTranscribeAppIcon className="h-5 w-5" active={voiceTranscribeOpen} />
          </button>

          <button
            type="button"
            onClick={() => setNewChatOpen(true)}
            title="Abrir chat sin guardar contacto (⌘⇧N)"
            className={`flex shrink-0 items-center justify-center rounded-lg p-1.5 transition-colors ${
              newChatOpen
                ? 'bg-white/[0.13] ring-1 ring-white/[0.16]'
                : 'hover:bg-white/[0.06]'
            }`}
          >
            <NewChatAppIcon className="h-5 w-5" active={newChatOpen} />
          </button>

          <button
            type="button"
            onClick={() => setQuickRepliesOpen(true)}
            title="Respuestas rápidas (⌘⇧R)"
            className={`flex shrink-0 items-center justify-center rounded-lg p-1.5 transition-colors ${
              quickRepliesOpen
                ? 'bg-white/[0.13] ring-1 ring-white/[0.16]'
                : 'hover:bg-white/[0.06]'
            }`}
          >
            <QuickRepliesAppIcon className="h-5 w-5" active={quickRepliesOpen} />
          </button>

          <button
            type="button"
            onClick={() => setNotesOpen(true)}
            title="Notas y recordatorios (⌘⇧L)"
            className={`relative flex shrink-0 items-center justify-center rounded-lg p-1.5 transition-colors ${
              notesOpen
                ? 'bg-white/[0.13] ring-1 ring-white/[0.16]'
                : 'hover:bg-white/[0.06]'
            }`}
          >
            <NotesAppIcon className="h-5 w-5" active={notesOpen} />
            {workspace.notes.some((n) => !n.isDone) && (
              <span className="absolute -right-0.5 -top-0.5 rounded-full bg-[#FFD43B] px-1 text-[8.5px] font-bold leading-[13px] text-[#1f1600] tabular-nums ring-1 ring-[#1c1e22]">
                {workspace.notes.filter((n) => !n.isDone).length}
              </span>
            )}
          </button>

          <button
            type="button"
            onClick={togglePrivacyMode}
            title={
              workspace.privacyMode
                ? 'Desactivar Modo Privacidad (⌘⇧P)'
                : 'Activar Modo Privacidad / Blur (⌘⇧P)'
            }
            className={`flex shrink-0 items-center gap-1.5 whitespace-nowrap rounded-lg p-1.5 text-[12px] transition-colors ${
              workspace.privacyMode
                ? 'bg-white/[0.13] text-[#f5f5f7] ring-1 ring-white/[0.16]'
                : 'text-[#98989f] hover:bg-white/[0.06] hover:text-[#f5f5f7]'
            }`}
          >
            <PrivacyAppIcon className="h-5 w-5" active={workspace.privacyMode} />
            {workspace.privacyMode && (
              <span className="hidden pr-1 md:inline">Privacidad</span>
            )}
          </button>

          {user ? (
            <button
              type="button"
              onClick={openMacSyncCodeModal}
              title={`Conectado: ${user.email || ''} — Clic para obtener código para Mac`}
              className="flex shrink-0 items-center gap-1.5 whitespace-nowrap rounded-lg px-2 py-1.5 text-[12px] text-[#d1d1d6] transition-colors hover:bg-white/[0.06]"
            >
              <CloudSyncAppIcon className="h-5 w-5" connected />
              <span className="hidden lg:inline">Código Mac</span>
            </button>
          ) : (
            <button
              type="button"
              onClick={handleGoogleSignIn}
              disabled={authBusy}
              title="Conectar cuenta Google / Firebase"
              className="flex shrink-0 items-center gap-1.5 whitespace-nowrap rounded-lg px-2 py-1.5 text-[12px] text-[#98989f] transition-colors hover:bg-white/[0.06] hover:text-[#f5f5f7] disabled:opacity-50"
            >
              <CloudSyncAppIcon className="h-5 w-5" connected={false} />
              <span className="hidden sm:inline">{authBusy ? 'Conectando...' : 'Conectar'}</span>
            </button>
          )}

          <button
            type="button"
            onClick={openSettingsModal}
            title="Configuración"
            className={`flex shrink-0 items-center justify-center rounded-lg p-1.5 transition-colors ${
              settingsOpen
                ? 'bg-white/[0.13] ring-1 ring-white/[0.16]'
                : 'hover:bg-white/[0.06]'
            }`}
          >
            <SettingsAppIcon className="h-5 w-5" active={settingsOpen} />
          </button>

          <button
            type="button"
            onClick={() => setCodemagicOpen(true)}
            className="ml-1 shrink-0 whitespace-nowrap rounded-lg border border-white/10 bg-[#2a2d33] px-2.5 py-1.5 text-[11.5px] font-medium text-[#f5f5f7] transition-colors hover:bg-white/15"
          >
            App macOS (.dmg)
          </button>
        </div>
      </header>

      {/* Floating macOS-style Notification Preview */}
      {(floatingPreviewTab || dueNoteAlert) && (
        <div className="pointer-events-none fixed right-4 top-16 z-50 w-full max-w-[360px] space-y-2.5">
          {floatingPreviewTab && (
            <button
              type="button"
              onClick={() => {
                setActiveTab(floatingPreviewTab);
                setFloatingPreviewTab(null);
              }}
              className="pointer-events-auto flex w-full items-center gap-3.5 rounded-[20px] border border-white/[0.15] bg-[#2c2e33]/95 px-4 py-3 text-left shadow-[0_16px_38px_rgba(0,0,0,0.55)] backdrop-blur-xl transition-transform hover:scale-[1.01]"
            >
              <WhatsAppAppIcon
                className="h-10 w-10 shrink-0 drop-shadow"
                colorKey={tabColor(floatingPreviewTab)}
              />
              <div className="min-w-0 flex-1">
                <div className="truncate text-[13.5px] font-semibold tracking-tight text-white">
                  {tabLabel(floatingPreviewTab)} · Rachel Furati
                </div>
                <div className="truncate text-[12.5px] text-[#d1d1d6]">
                  4
                </div>
              </div>
            </button>
          )}
          {dueNoteAlert && (
            <button
              type="button"
              onClick={() => {
                if (dueNoteAlert.scope !== 'all') {
                  setActiveTab(dueNoteAlert.scope);
                }
                setDueNoteAlert(null);
                setNotesOpen(true);
              }}
              className="pointer-events-auto flex w-full items-center gap-3.5 rounded-[20px] border border-[#FFD43B]/35 bg-[#2c2e33]/95 px-4 py-3 text-left shadow-[0_16px_38px_rgba(0,0,0,0.55)] backdrop-blur-xl transition-transform hover:scale-[1.01]"
            >
              <NotesAppIcon className="h-10 w-10 shrink-0 drop-shadow" active />
              <div className="min-w-0 flex-1">
                <div className="truncate text-[13.5px] font-semibold tracking-tight text-white">
                  Recordatorio{dueNoteAlert.contactName ? ` · ${dueNoteAlert.contactName}` : ''}
                </div>
                <div className="truncate text-[12.5px] text-[#d1d1d6]">
                  {dueNoteAlert.text}
                </div>
              </div>
            </button>
          )}
        </div>
      )}

      {/* Main Content Area */}
      <main className="flex min-h-0 flex-1 overflow-hidden">
        <section className="flex min-w-0 flex-1 flex-col overflow-hidden">
          {renderWhatsAppAccountCard(activeTab)}
        </section>
      </main>

      {/* Settings Modal */}
      {settingsOpen && (
        <div
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4 backdrop-blur-sm"
          role="dialog"
          aria-modal="true"
        >
          <form
            onSubmit={saveSettings}
            className="w-full max-w-md rounded-xl border border-white/10 bg-[#1d1f23] p-5 text-[#f5f5f7] shadow-2xl"
          >
            <div className="flex items-center justify-between border-b border-white/[0.08] pb-3">
              <h2 className="text-[15px] font-semibold">Configuración de WhatsApp +</h2>
              <button
                type="button"
                onClick={() => setSettingsOpen(false)}
                className="rounded-lg p-1 text-[#98989f] hover:bg-white/[0.08] hover:text-[#f5f5f7]"
              >
                <X className="h-4 w-4" />
              </button>
            </div>

            <div className="mt-4 space-y-4">
              <div className="rounded-lg border border-white/[0.08] bg-[#16171a] p-3.5">
                <div className="flex items-center justify-between gap-2">
                  <div>
                    <div className="text-[13px] font-medium">Sincronización Firebase</div>
                    <div className="text-[11.5px] text-[#98989f]">
                      {user ? user.email : 'Desconectado (solo almacenamiento local)'}
                    </div>
                  </div>
                  {user ? (
                    <button
                      type="button"
                      onClick={handleSignOut}
                      className="flex shrink-0 items-center gap-1.5 whitespace-nowrap rounded-lg border border-red-500/30 bg-red-500/10 px-2.5 py-1.5 text-[12px] text-red-300 hover:bg-red-500/20"
                    >
                      <LogOut className="h-3.5 w-3.5" />
                      Salir
                    </button>
                  ) : (
                    <button
                      type="button"
                      onClick={handleGoogleSignIn}
                      disabled={authBusy}
                      className="shrink-0 whitespace-nowrap rounded-lg bg-[#25D366] px-3 py-1.5 text-[12px] font-semibold text-[#0b1f12] hover:opacity-90 disabled:opacity-50"
                    >
                      Conectar Google
                    </button>
                  )}
                </div>
              </div>

              <div className="space-y-3">
                <div className="text-[12.5px] font-medium text-[#d1d1d6]">
                  Nombre, color y No molestar por cuenta
                </div>

                {([
                  {
                    labelKey: 'whatsapp1Label',
                    colorKey: 'whatsapp1Color',
                    dndKey: 'whatsapp1Dnd',
                    placeholder: 'WhatsApp 1',
                  },
                  {
                    labelKey: 'whatsapp2Label',
                    colorKey: 'whatsapp2Color',
                    dndKey: 'whatsapp2Dnd',
                    placeholder: 'WhatsApp 2',
                  },
                  {
                    labelKey: 'whatsapp3Label',
                    colorKey: 'whatsapp3Color',
                    dndKey: 'whatsapp3Dnd',
                    placeholder: 'WhatsApp 3',
                  },
                ] as const).map((slot) => (
                  <div
                    key={slot.labelKey}
                    className="flex items-center gap-2.5 rounded-lg border border-white/[0.08] bg-[#16171a] p-2.5"
                  >
                    <input
                      type="text"
                      maxLength={LIMITS.LABEL_MAX}
                      value={draftSettings[slot.labelKey]}
                      onChange={(e) =>
                        setDraftSettings((s) => ({
                          ...s,
                          [slot.labelKey]: e.target.value,
                        }))
                      }
                      placeholder={slot.placeholder}
                      className="min-w-0 flex-1 bg-transparent px-1.5 py-1 text-[13px] text-[#f5f5f7] outline-none"
                    />
                    <div className="flex shrink-0 items-center gap-1.5">
                      {ACCOUNT_COLOR_OPTIONS.map((option) => {
                        const selected = draftSettings[slot.colorKey] === option.key;
                        return (
                          <button
                            key={option.key}
                            type="button"
                            title={option.label}
                            onClick={() =>
                              setDraftSettings((s) => ({
                                ...s,
                                [slot.colorKey]: option.key,
                              }))
                            }
                            className={`flex h-5 w-5 items-center justify-center rounded-full transition-transform ${
                              selected
                                ? 'scale-110 ring-2 ring-white ring-offset-1 ring-offset-[#16171a]'
                                : 'opacity-75 hover:opacity-100'
                            }`}
                            style={{backgroundColor: option.hex}}
                          >
                            {selected && <Check className="h-3 w-3 text-white drop-shadow" />}
                          </button>
                        );
                      })}
                    </div>
                    <button
                      type="button"
                      title={
                        draftSettings[slot.dndKey]
                          ? 'No molestar activado (clic para activar alertas)'
                          : 'Silenciar notificaciones de esta cuenta'
                      }
                      onClick={() =>
                        setDraftSettings((s) => ({
                          ...s,
                          [slot.dndKey]: !s[slot.dndKey],
                        }))
                      }
                      className={`flex h-7 w-7 shrink-0 items-center justify-center rounded-md border transition-colors ${
                        draftSettings[slot.dndKey]
                          ? 'border-amber-400/40 bg-amber-500/15 text-amber-300'
                          : 'border-white/10 bg-[#1d1f23] text-[#98989f] hover:text-[#f5f5f7]'
                      }`}
                    >
                      {draftSettings[slot.dndKey] ? (
                        <BellOff className="h-3.5 w-3.5" />
                      ) : (
                        <Bell className="h-3.5 w-3.5" />
                      )}
                    </button>
                  </div>
                ))}
              </div>
            </div>

            <div className="mt-5 flex justify-end gap-2">
              <button
                type="button"
                onClick={() => setSettingsOpen(false)}
                className="rounded-lg border border-white/10 px-3.5 py-1.5 text-[12.5px] text-[#d1d1d6] hover:bg-white/[0.06]"
              >
                Cancelar
              </button>
              <button
                type="submit"
                className="rounded-lg bg-[#25D366] px-4 py-1.5 text-[12.5px] font-semibold text-[#0b1f12] hover:opacity-90"
              >
                Guardar
              </button>
            </div>
          </form>
        </div>
      )}

      {/* Mac Link Code Modal */}
      {macCodeModalOpen && user && (
        <div
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4 backdrop-blur-sm"
          role="dialog"
          aria-modal="true"
        >
          <div className="w-full max-w-lg rounded-xl border border-white/10 bg-[#1d1f23] p-5 text-[#f5f5f7] shadow-2xl">
            <div className="flex items-center justify-between border-b border-white/[0.08] pb-3">
              <h2 className="text-[15px] font-semibold">Código de enlace para Mac</h2>
              <button
                type="button"
                onClick={() => setMacCodeModalOpen(false)}
                className="rounded-lg p-1 text-[#98989f] hover:bg-white/[0.08] hover:text-[#f5f5f7]"
              >
                <X className="h-4 w-4" />
              </button>
            </div>

            <p className="mt-3 text-[12.5px] text-[#98989f]">
              Copia este código y pégalo en <strong className="text-[#f5f5f7]">WhatsApp + → Configuración → Enlazar</strong> en tu Mac:
            </p>

            <textarea
              ref={macCodeTextareaRef}
              readOnly
              rows={4}
              value={buildMacSyncPayload(user)}
              onFocus={(e) => e.currentTarget.select()}
              className="mt-3 w-full rounded-lg border border-white/10 bg-[#16171a] p-2.5 font-mono text-[11px] text-[#e5e5ea] outline-none"
            />

            <div className="mt-4 flex justify-end gap-2">
              <button
                type="button"
                onClick={() => setMacCodeModalOpen(false)}
                className="rounded-lg border border-white/10 px-3.5 py-1.5 text-[12.5px] text-[#d1d1d6] hover:bg-white/[0.06]"
              >
                Cerrar
              </button>
              <button
                type="button"
                onClick={copyMacSyncPayload}
                className="flex items-center gap-1.5 rounded-lg bg-[#25D366] px-4 py-1.5 text-[12.5px] font-semibold text-[#0b1f12] hover:opacity-90"
              >
                {copiedCode ? <Check className="h-3.5 w-3.5" /> : <Copy className="h-3.5 w-3.5" />}
                {copiedCode ? 'Copiado' : 'Copiar código'}
              </button>
            </div>
          </div>
        </div>
      )}

      <NewChatModal
        open={newChatOpen}
        initialTab={activeTab}
        accountLabels={{
          whatsapp1: tabLabel('whatsapp1'),
          whatsapp2: tabLabel('whatsapp2'),
          whatsapp3: tabLabel('whatsapp3'),
        }}
        accountColors={{
          whatsapp1: getAccountColorMeta(tabColor('whatsapp1')),
          whatsapp2: getAccountColorMeta(tabColor('whatsapp2')),
          whatsapp3: getAccountColorMeta(tabColor('whatsapp3')),
        }}
        onClose={() => setNewChatOpen(false)}
        onSelectTab={setActiveTab}
      />

      <QuickRepliesModal
        open={quickRepliesOpen}
        activeTab={activeTab}
        accountLabels={{
          whatsapp1: tabLabel('whatsapp1'),
          whatsapp2: tabLabel('whatsapp2'),
          whatsapp3: tabLabel('whatsapp3'),
        }}
        replies={workspace.quickReplies}
        isCloudConnected={Boolean(user)}
        onClose={() => setQuickRepliesOpen(false)}
        onSaveReply={handleSaveQuickReply}
        onDeleteReply={handleDeleteQuickReply}
      />

      <NotesModal
        open={notesOpen}
        activeTab={activeTab}
        accountLabels={{
          whatsapp1: tabLabel('whatsapp1'),
          whatsapp2: tabLabel('whatsapp2'),
          whatsapp3: tabLabel('whatsapp3'),
        }}
        notes={workspace.notes}
        isCloudConnected={Boolean(user)}
        onClose={() => setNotesOpen(false)}
        onSaveNote={handleSaveNote}
        onToggleDone={handleToggleNoteDone}
        onDeleteNote={handleDeleteNote}
      />

      <GlobalSearchModal
        open={globalSearchOpen}
        accountLabels={{
          whatsapp1: tabLabel('whatsapp1'),
          whatsapp2: tabLabel('whatsapp2'),
          whatsapp3: tabLabel('whatsapp3'),
        }}
        accountColors={{
          whatsapp1: tabColor('whatsapp1'),
          whatsapp2: tabColor('whatsapp2'),
          whatsapp3: tabColor('whatsapp3'),
        }}
        unreadCounts={unreadCounts}
        notes={workspace.notes}
        quickReplies={workspace.quickReplies}
        onClose={() => setGlobalSearchOpen(false)}
        onSelectTab={setActiveTab}
        onOpenNotes={() => setNotesOpen(true)}
        onOpenQuickReplies={() => setQuickRepliesOpen(true)}
        onToggleNoteDone={handleToggleNoteDone}
      />

      <VoiceTranscribeModal
        open={voiceTranscribeOpen}
        activeTab={activeTab}
        accountLabels={{
          whatsapp1: tabLabel('whatsapp1'),
          whatsapp2: tabLabel('whatsapp2'),
          whatsapp3: tabLabel('whatsapp3'),
        }}
        onClose={() => setVoiceTranscribeOpen(false)}
        onSaveAsNote={handleSaveNote}
      />

      <CodemagicModal open={codemagicOpen} onClose={() => setCodemagicOpen(false)} />
    </div>
  );
}
