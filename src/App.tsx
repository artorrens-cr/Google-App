import {useEffect, useRef, useState} from 'react';
import {onAuthStateChanged, signOut, User} from 'firebase/auth';
import {
  Bell,
  Check,
  Copy,
  Download,
  ExternalLink,
  LogOut,
  Menu,
  X,
} from 'lucide-react';
import {
  CloudSyncAppIcon,
  DualMonitorAppIcon,
  SettingsAppIcon,
  WhatsAppAppIcon,
} from './components/BrandIcons';
import {CodemagicModal} from './components/CodemagicModal';
import {auth, signInWithGoogleWorkspace} from './firebase';
import {
  ensureUserBootstrap,
  LIMITS,
  saveSettingsRemote,
  subscribeWorkspace,
} from './firestoreSync';
import {loadWorkspace, saveWorkspace} from './storage';
import {
  ACCOUNT_COLOR_OPTIONS,
  AccountColorKey,
  getAccountColorMeta,
  TabId,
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
  const [dualMonitorMode, setDualMonitorMode] = useState(false);
  const [secondaryTab, setSecondaryTab] = useState<TabId>('whatsapp2');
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

  // Settings modal state
  const [settingsOpen, setSettingsOpen] = useState(false);
  const [draftSettings, setDraftSettings] = useState<WorkspaceSettings>(workspace.settings);

  useEffect(() => {
    if (!user) {
      saveWorkspace(workspace);
    }
  }, [workspace, user]);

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

  const handleSelectPrimaryTab = (tab: TabId) => {
    if (dualMonitorMode && tab === secondaryTab) {
      const previous = activeTab;
      setActiveTab(tab);
      setSecondaryTab(previous !== tab ? previous : tab === 'whatsapp1' ? 'whatsapp2' : 'whatsapp1');
    } else {
      setActiveTab(tab);
    }
  };

  const handleSelectSecondaryTab = (tab: TabId) => {
    if (dualMonitorMode && tab === activeTab) {
      const previous = secondaryTab;
      setSecondaryTab(tab);
      setActiveTab(previous !== tab ? previous : tab === 'whatsapp1' ? 'whatsapp2' : 'whatsapp1');
    } else {
      setSecondaryTab(tab);
    }
  };

  const toggleDualMonitor = () => {
    if (!dualMonitorMode && secondaryTab === activeTab) {
      setSecondaryTab(activeTab === 'whatsapp1' ? 'whatsapp2' : 'whatsapp1');
    }
    setDualMonitorMode((prev) => !prev);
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
    setWorkspace({settings: nextSettings});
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
    setWorkspace({settings: nextSettings});
    if (user) {
      void saveSettingsRemote(user.uid, nextSettings);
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
    };
    setWorkspace({settings: cleaned});
    if (user) {
      void saveSettingsRemote(user.uid, cleaned);
    }
    setSettingsOpen(false);
  };

  const openSettingsModal = () => {
    setDraftSettings(workspace.settings);
    setSettingsOpen(true);
  };

  const simulateUnreadMessage = (tab: TabId) => {
    setUnreadCounts((prev) => ({
      ...prev,
      [tab]: (prev[tab] ?? 0) + 1,
    }));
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
            className="mx-auto mb-4 h-14 w-14 rounded-2xl object-cover"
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

  const renderWhatsAppButton = (
    tab: TabId,
    selected: boolean,
    onSelect: (tab: TabId) => void,
    compact = false,
  ) => {
    const unread = unreadCounts[tab] ?? 0;
    const label = tabLabel(tab);
    const colorKey = tabColor(tab);
    const colorMeta = getAccountColorMeta(colorKey);
    return (
      <button
        key={tab}
        type="button"
        title={label}
        onClick={() => onSelect(tab)}
        className={`relative flex shrink-0 items-center gap-2 whitespace-nowrap rounded-lg px-2.5 py-1 transition-all ${
          selected
            ? 'bg-white/[0.13] text-[#f5f5f7] ring-1 ring-white/[0.16]'
            : 'text-[#98989f] hover:bg-white/[0.06] hover:text-[#f5f5f7]'
        }`}
      >
        <div className="relative flex items-center justify-center">
          <WhatsAppAppIcon className={compact ? 'h-5 w-5' : 'h-6 w-6'} colorKey={colorKey} />
          {unread > 0 && (
            <span className="absolute -right-1.5 -top-1 rounded-full bg-[#ff3b30] px-1 text-[9px] font-bold leading-[14px] text-white tabular-nums ring-1 ring-[#16171a]">
              {unread > 99 ? '99+' : unread}
            </span>
          )}
        </div>
        <span
          className="h-2 w-2 shrink-0 rounded-full"
          style={{backgroundColor: colorMeta.hex}}
        />
        <span className="max-w-[120px] truncate text-[12px] font-medium">
          {label}
        </span>
        {selected && (
          <span
            className="absolute -bottom-1 left-1/2 h-[2.5px] w-5 -translate-x-1/2 rounded-full"
            style={{backgroundColor: colorMeta.hex}}
          />
        )}
      </button>
    );
  };

  const renderWhatsAppAccountCard = (tab: TabId, windowTag?: string) => {
    const label = tabLabel(tab);
    const slot = tabSlotNumber(tab);
    const unread = unreadCounts[tab] ?? 0;
    const sessionUUID = SESSION_UUIDS[tab];
    const colorKey = tabColor(tab);
    const colorMeta = getAccountColorMeta(colorKey);

    return (
      <div className="flex h-full flex-col overflow-y-auto bg-[#16171a]">
        <div className="h-[3px] w-full shrink-0" style={{backgroundColor: colorMeta.hex}} />
        <div className="mx-auto w-full max-w-2xl space-y-5 p-6 lg:p-8">
          <div className="flex flex-wrap items-center justify-between gap-4 rounded-xl border border-white/[0.08] bg-[#1d1f23] p-5">
            <div className="flex items-center gap-3.5">
              <WhatsAppAppIcon className="h-11 w-11 shrink-0" colorKey={colorKey} />
              <div>
                <div className="flex items-center gap-2">
                  <span
                    className="h-2.5 w-2.5 rounded-full"
                    style={{backgroundColor: colorMeta.hex}}
                  />
                  <h2 className="text-[17px] font-semibold tracking-tight text-[#f5f5f7]">
                    {label}
                  </h2>
                  {windowTag && (
                    <span className="rounded bg-white/[0.07] px-2 py-0.5 text-[11px] font-medium text-[#98989f]">
                      {windowTag}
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
                className="mt-2 w-full rounded-lg border border-white/10 bg-[#16171a] px-3 py-2 text-[13px] text-[#f5f5f7] outline-none focus:border-white/30"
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
                  Notificaciones sin leer
                </span>
                <span className="font-mono text-[13px] font-semibold text-[#f5f5f7] tabular-nums">
                  {unread}
                </span>
              </div>
              <div className="mt-3 flex items-center gap-2">
                <button
                  type="button"
                  onClick={() => simulateUnreadMessage(tab)}
                  className="flex flex-1 items-center justify-center gap-1.5 whitespace-nowrap rounded-lg border border-white/10 bg-[#2a2d33] px-3 py-2 text-[12px] font-medium text-[#f5f5f7] transition-colors hover:bg-white/15"
                >
                  <Bell className="h-3.5 w-3.5" style={{color: colorMeta.hex}} />
                  Probar badge
                </button>
                <button
                  type="button"
                  onClick={() => clearUnreadMessages(tab)}
                  disabled={unread === 0}
                  className="whitespace-nowrap rounded-lg border border-white/10 bg-[#16171a] px-3 py-2 text-[12px] text-[#98989f] transition-colors hover:text-[#f5f5f7] disabled:opacity-40"
                >
                  Limpiar
                </button>
              </div>
              <p className="mt-2 text-[11.5px] text-[#98989f]">
                En macOS también verás el total y acceso directo desde la barra de menú superior.
              </p>
            </div>
          </div>

          <div className="grid gap-4 sm:grid-cols-2">
            <div className="rounded-xl border border-white/[0.08] bg-[#1d1f23] p-4">
              <div className="flex items-center gap-2 text-[12.5px] font-medium text-[#f5f5f7]">
                <Menu className="h-4 w-4 text-[#3FB9FF]" />
                Barra de menú de macOS
              </div>
              <p className="mt-1.5 text-[12px] leading-relaxed text-[#98989f]">
                Cambia rápido entre tus 3 cuentas de WhatsApp desde el ícono superior junto al reloj, incluso con la ventana cerrada.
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
            <div className="grid gap-3 text-[12px] sm:grid-cols-2">
              <div>
                <div className="text-[#98989f]">Almacenamiento aislado (WKWebsiteDataStore)</div>
                <div className="mt-1 truncate font-mono text-[11.5px] text-[#d1d1d6]">
                  {sessionUUID}
                </div>
              </div>
              <div>
                <div className="text-[#98989f]">Funciones activas en Mac</div>
                <div className="mt-1 text-[#d1d1d6]">
                  Ticks de lectura, ahorro de RAM y color por cuenta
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
      <header className="flex h-[54px] shrink-0 items-center justify-between gap-3 border-b border-white/[0.08] bg-[#1c1e22] px-4">
        <div className="flex min-w-0 items-center gap-3">
          <div className="flex items-center gap-2.5">
            <img
              src="/whatsapp-plus-icon.png"
              alt="WhatsApp +"
              className="h-7 w-7 shrink-0 rounded-lg object-cover"
            />
            <div className="leading-tight">
              <div className="whitespace-nowrap text-[13.5px] font-semibold tracking-tight text-[#f5f5f7]">
                WhatsApp +
              </div>
              <div className="font-mono text-[9.5px] text-[#98989f] tabular-nums">
                v1.1.0
              </div>
            </div>
          </div>

          <div className="h-5 w-px shrink-0 bg-white/[0.12]" />

          <nav className="flex items-center gap-1.5 overflow-x-auto py-0.5" aria-label="Cuentas de WhatsApp">
            {WHATSAPP_TABS.map((tab) =>
              renderWhatsAppButton(tab, activeTab === tab, handleSelectPrimaryTab),
            )}
          </nav>
        </div>

        {/* Right Utility Actions */}
        <div className="flex shrink-0 items-center gap-1.5">
          <button
            type="button"
            title={dualMonitorMode ? 'Cerrar segundo monitor' : 'Extender a 2 monitores'}
            onClick={toggleDualMonitor}
            className={`relative flex shrink-0 items-center gap-1.5 whitespace-nowrap rounded-lg px-2 py-1.5 text-[12px] transition-colors ${
              dualMonitorMode
                ? 'bg-white/[0.13] text-[#f5f5f7] ring-1 ring-white/[0.16]'
                : 'text-[#98989f] hover:bg-white/[0.06] hover:text-[#f5f5f7]'
            }`}
          >
            <DualMonitorAppIcon className="h-5 w-5" active={dualMonitorMode} />
            <span className="hidden md:inline">2 Monitores</span>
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

      {/* Main Content Area (Single or Split Dual-Monitor Preview) */}
      <main className="flex min-h-0 flex-1 overflow-hidden">
        <section className="flex min-w-0 flex-1 flex-col overflow-hidden">
          {renderWhatsAppAccountCard(activeTab, dualMonitorMode ? 'Monitor 1' : undefined)}
        </section>

        {dualMonitorMode && (
          <section className="flex min-w-0 flex-1 flex-col overflow-hidden border-l border-white/[0.1]">
            <div className="flex h-11 shrink-0 items-center justify-between gap-2 border-b border-white/[0.08] bg-[#1a1c20] px-3">
              <div className="flex items-center gap-2">
                <img
                  src="/whatsapp-plus-icon.png"
                  alt="WhatsApp +"
                  className="h-5 w-5 rounded object-cover"
                />
                <span className="whitespace-nowrap text-[12px] font-semibold text-[#d1d1d6]">
                  Monitor 2
                </span>
              </div>
              <div className="flex items-center gap-1 overflow-x-auto">
                {WHATSAPP_TABS.map((tab) =>
                  renderWhatsAppButton(tab, secondaryTab === tab, handleSelectSecondaryTab, true),
                )}
              </div>
            </div>
            <div className="min-h-0 flex-1 overflow-hidden">
              {renderWhatsAppAccountCard(secondaryTab, 'Monitor 2')}
            </div>
          </section>
        )}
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
                  Nombre y color de las 3 cuentas
                </div>

                {([
                  {
                    labelKey: 'whatsapp1Label',
                    colorKey: 'whatsapp1Color',
                    placeholder: 'WhatsApp 1',
                  },
                  {
                    labelKey: 'whatsapp2Label',
                    colorKey: 'whatsapp2Color',
                    placeholder: 'WhatsApp 2',
                  },
                  {
                    labelKey: 'whatsapp3Label',
                    colorKey: 'whatsapp3Color',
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

      <CodemagicModal open={codemagicOpen} onClose={() => setCodemagicOpen(false)} />
    </div>
  );
}
