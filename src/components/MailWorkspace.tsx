import {useCallback, useEffect, useMemo, useState} from 'react';
import {
  Archive,
  ExternalLink,
  Inbox,
  MailOpen,
  PanelLeft,
  PenSquare,
  RefreshCw,
  Reply,
  Search,
  Send,
  SlidersHorizontal,
  Trash2,
  X,
} from 'lucide-react';
import {
  archiveGmailMessage,
  GmailMessageSummary,
  listGmailMessages,
  markGmailReadState,
  sendGmailMessage,
  trashGmailMessage,
} from '../gmailApi';
import {MailAccountCustomization, MailAccountId} from '../types';
import {
  defaultMailCustomization,
  GmailLogoIcon,
  MailAccountBrandTile,
} from './BrandIcons';
import {
  MailAccountCustomizerModal,
  MailAccountMeta,
} from './MailAccountCustomizerModal';

interface MailWorkspaceProps {
  gmailAccessToken: string | null;
  userEmail: string | null;
  hostingerURL: string;
  onUpdateHostingerURL: (url: string) => void;
  onConnectGmail: () => Promise<void>;
  onUnreadCountChange: (count: number) => void;
}

interface PendingConfirmAction {
  title: string;
  description: string;
  confirmLabel: string;
  destructive?: boolean;
  run: () => Promise<void>;
}

const DEFAULT_MAIL_ORDER: MailAccountId[] = [
  'gmail',
  'outlookPersonal',
  'microsoft365',
  'icloud',
  'hostinger',
];

const MAIL_ORDER_STORAGE_KEY = 'organiza_mail_account_order_v1';
const MAIL_CUSTOM_STORAGE_KEY = 'organiza_mail_customizations_v1';

const MAIL_ACCOUNTS: MailAccountMeta[] = [
  {
    id: 'gmail',
    name: 'Gmail',
    subtitle: 'API Google Workspace',
    defaultURL: 'https://mail.google.com',
  },
  {
    id: 'outlookPersonal',
    name: 'Outlook personal',
    subtitle: 'outlook.live.com',
    defaultURL: 'https://outlook.live.com/mail/',
  },
  {
    id: 'microsoft365',
    name: 'Microsoft 365',
    subtitle: 'outlook.office.com',
    defaultURL: 'https://outlook.office.com/mail/',
  },
  {
    id: 'icloud',
    name: 'iCloud Mail',
    subtitle: 'icloud.com/mail',
    defaultURL: 'https://www.icloud.com/mail',
  },
  {
    id: 'hostinger',
    name: 'Hostinger',
    subtitle: 'Correo corporativo',
    defaultURL: 'https://mail.hostinger.com',
  },
];

function loadInitialMailOrder(): MailAccountId[] {
  try {
    const raw = localStorage.getItem(MAIL_ORDER_STORAGE_KEY);
    if (!raw) return DEFAULT_MAIL_ORDER;
    const parsed = JSON.parse(raw) as unknown;
    if (!Array.isArray(parsed)) return DEFAULT_MAIL_ORDER;
    const valid = new Set<MailAccountId>(DEFAULT_MAIL_ORDER);
    const seen = new Set<MailAccountId>();
    const result: MailAccountId[] = [];
    for (const item of parsed) {
      if (typeof item === 'string' && valid.has(item as MailAccountId) && !seen.has(item as MailAccountId)) {
        seen.add(item as MailAccountId);
        result.push(item as MailAccountId);
      }
    }
    for (const id of DEFAULT_MAIL_ORDER) {
      if (!seen.has(id)) result.push(id);
    }
    return result;
  } catch {
    return DEFAULT_MAIL_ORDER;
  }
}

function loadInitialCustomizations(): Partial<Record<MailAccountId, MailAccountCustomization>> {
  try {
    const raw = localStorage.getItem(MAIL_CUSTOM_STORAGE_KEY);
    if (!raw) return {};
    const parsed = JSON.parse(raw) as unknown;
    if (!parsed || typeof parsed !== 'object') return {};
    return parsed as Partial<Record<MailAccountId, MailAccountCustomization>>;
  } catch {
    return {};
  }
}

export function MailWorkspace({
  gmailAccessToken,
  userEmail,
  hostingerURL,
  onUpdateHostingerURL,
  onConnectGmail,
  onUnreadCountChange,
}: MailWorkspaceProps) {
  const [accountOrder, setAccountOrder] = useState<MailAccountId[]>(() => loadInitialMailOrder());
  const [customizations, setCustomizations] = useState<
    Partial<Record<MailAccountId, MailAccountCustomization>>
  >(() => loadInitialCustomizations());
  const [selectedAccount, setSelectedAccount] = useState<MailAccountId>(
    () => loadInitialMailOrder()[0] ?? 'gmail',
  );
  const [draggingId, setDraggingId] = useState<MailAccountId | null>(null);
  const [dropTargetId, setDropTargetId] = useState<MailAccountId | null>(null);
  const [customizerOpenAccount, setCustomizerOpenAccount] = useState<MailAccountId | null>(null);
  const [sidebarExpanded, setSidebarExpanded] = useState(false);
  const [gmailFolder, setGmailFolder] = useState<'INBOX' | 'SENT'>('INBOX');
  const [searchQuery, setSearchQuery] = useState('');
  const [messages, setMessages] = useState<GmailMessageSummary[]>([]);
  const [selectedMessageId, setSelectedMessageId] = useState<string | null>(null);
  const [loadingGmail, setLoadingGmail] = useState(false);
  const [gmailError, setGmailError] = useState<string | null>(null);
  const [connecting, setConnecting] = useState(false);

  const [composeOpen, setComposeOpen] = useState(false);
  const [composeTo, setComposeTo] = useState('');
  const [composeSubject, setComposeSubject] = useState('');
  const [composeBody, setComposeBody] = useState('');
  const [composeThreadId, setComposeThreadId] = useState<string | undefined>(undefined);

  const [pendingAction, setPendingAction] = useState<PendingConfirmAction | null>(null);
  const [actionBusy, setActionBusy] = useState(false);

  const [hostingerDraft, setHostingerDraft] = useState(hostingerURL);

  useEffect(() => {
    setHostingerDraft(hostingerURL);
  }, [hostingerURL]);

  useEffect(() => {
    try {
      localStorage.setItem(MAIL_ORDER_STORAGE_KEY, JSON.stringify(accountOrder));
    } catch {
      // Ignore storage quota errors
    }
  }, [accountOrder]);

  useEffect(() => {
    try {
      localStorage.setItem(MAIL_CUSTOM_STORAGE_KEY, JSON.stringify(customizations));
    } catch {
      // Ignore storage quota errors
    }
  }, [customizations]);

  const isDefaultOrder = useMemo(
    () => accountOrder.every((id, i) => DEFAULT_MAIL_ORDER[i] === id),
    [accountOrder],
  );

  const moveAccount = useCallback((dragged: MailAccountId, target: MailAccountId) => {
    if (dragged === target) return;
    setAccountOrder((prev) => {
      const fromIdx = prev.indexOf(dragged);
      const toIdx = prev.indexOf(target);
      if (fromIdx === -1 || toIdx === -1) return prev;
      const next = [...prev];
      const [item] = next.splice(fromIdx, 1);
      next.splice(toIdx, 0, item);
      return next;
    });
  }, []);

  const stepAccount = useCallback((account: MailAccountId, delta: -1 | 1) => {
    setAccountOrder((prev) => {
      const idx = prev.indexOf(account);
      const nextIdx = idx + delta;
      if (idx === -1 || nextIdx < 0 || nextIdx >= prev.length) return prev;
      const next = [...prev];
      [next[idx], next[nextIdx]] = [next[nextIdx], next[idx]];
      return next;
    });
  }, []);

  const updateAccountCustomization = useCallback(
    (account: MailAccountId, next: MailAccountCustomization) => {
      const sanitized: MailAccountCustomization = {
        ...next,
        customLabel: next.customLabel.slice(0, 40),
        monogram: next.monogram.slice(0, 3),
      };
      setCustomizations((prev) => {
        if (sanitized.mode === 'brand' && !sanitized.customLabel.trim()) {
          const copy = {...prev};
          delete copy[account];
          return copy;
        }
        return {...prev, [account]: sanitized};
      });
    },
    [],
  );

  const resetAccountCustomization = useCallback((account: MailAccountId) => {
    setCustomizations((prev) => {
      const copy = {...prev};
      delete copy[account];
      return copy;
    });
  }, []);

  const loadGmailInbox = useCallback(async () => {
    if (!gmailAccessToken) return;
    setLoadingGmail(true);
    setGmailError(null);
    try {
      const {messages: fetched, unreadCount} = await listGmailMessages(gmailAccessToken, {
        labelId: gmailFolder,
        query: searchQuery,
        maxResults: 20,
      });
      setMessages(fetched);
      if (gmailFolder === 'INBOX') {
        onUnreadCountChange(unreadCount);
      }
      setSelectedMessageId((prev) =>
        prev && fetched.some((m) => m.id === prev) ? prev : fetched[0]?.id ?? null,
      );
    } catch (err) {
      const status = (err as {status?: number}).status;
      if (status === 401 || status === 403) {
        setGmailError(
          'La autorización de Gmail expiró o necesita permiso de lectura/envío. Vuelve a conectar Gmail.',
        );
      } else {
        setGmailError(err instanceof Error ? err.message : 'No se pudo cargar Gmail.');
      }
    } finally {
      setLoadingGmail(false);
    }
  }, [gmailAccessToken, gmailFolder, searchQuery, onUnreadCountChange]);

  useEffect(() => {
    if (selectedAccount === 'gmail' && gmailAccessToken) {
      void loadGmailInbox();
    }
  }, [selectedAccount, gmailAccessToken, gmailFolder, loadGmailInbox]);

  const selectedMessage = useMemo(
    () => messages.find((m) => m.id === selectedMessageId) ?? null,
    [messages, selectedMessageId],
  );

  const handleConnectClick = async () => {
    setConnecting(true);
    setGmailError(null);
    try {
      await onConnectGmail();
    } catch (err) {
      setGmailError(err instanceof Error ? err.message : 'No se pudo conectar Gmail.');
    } finally {
      setConnecting(false);
    }
  };

  const openReply = (msg: GmailMessageSummary) => {
    setComposeTo(msg.from);
    setComposeSubject(msg.subject.startsWith('Re:') ? msg.subject : `Re: ${msg.subject}`);
    setComposeBody(`\n\n--- Mensaje original de ${msg.from} ---\n${msg.bodyText.slice(0, 800)}`);
    setComposeThreadId(msg.threadId);
    setComposeOpen(true);
  };

  const openNewCompose = () => {
    setComposeTo('');
    setComposeSubject('');
    setComposeBody('');
    setComposeThreadId(undefined);
    setComposeOpen(true);
  };

  const requestConfirmSend = (e: React.FormEvent) => {
    e.preventDefault();
    if (!gmailAccessToken || !composeTo.trim() || !composeSubject.trim()) return;
    const to = composeTo.trim();
    const subject = composeSubject.trim();
    const body = composeBody;
    const threadId = composeThreadId;

    setPendingAction({
      title: 'Confirmar envío de correo',
      description: `¿Deseas enviar el correo "${subject}" a ${to}?`,
      confirmLabel: 'Enviar correo',
      run: async () => {
        await sendGmailMessage(gmailAccessToken, {to, subject, body, threadId});
        setComposeOpen(false);
        setComposeTo('');
        setComposeSubject('');
        setComposeBody('');
        setComposeThreadId(undefined);
        await loadGmailInbox();
      },
    });
  };

  const requestToggleRead = (msg: GmailMessageSummary) => {
    if (!gmailAccessToken) return;
    const nextRead = msg.isUnread;
    setPendingAction({
      title: nextRead ? 'Marcar correo como leído' : 'Marcar correo como no leído',
      description: `¿Confirmas cambiar el estado de "${msg.subject}"?`,
      confirmLabel: nextRead ? 'Marcar leído' : 'Marcar no leído',
      run: async () => {
        await markGmailReadState(gmailAccessToken, msg.id, nextRead);
        await loadGmailInbox();
      },
    });
  };

  const requestArchive = (msg: GmailMessageSummary) => {
    if (!gmailAccessToken) return;
    setPendingAction({
      title: 'Confirmar archivado',
      description: `¿Deseas archivar "${msg.subject}" y quitarlo de Recibidos?`,
      confirmLabel: 'Archivar',
      run: async () => {
        await archiveGmailMessage(gmailAccessToken, msg.id);
        await loadGmailInbox();
      },
    });
  };

  const requestTrash = (msg: GmailMessageSummary) => {
    if (!gmailAccessToken) return;
    setPendingAction({
      title: 'Mover correo a la papelera',
      description: `¿Confirmas mover "${msg.subject}" a la papelera de Gmail?`,
      confirmLabel: 'Mover a papelera',
      destructive: true,
      run: async () => {
        await trashGmailMessage(gmailAccessToken, msg.id);
        await loadGmailInbox();
      },
    });
  };

  const executePendingAction = async () => {
    if (!pendingAction) return;
    setActionBusy(true);
    try {
      await pendingAction.run();
      setPendingAction(null);
    } catch (err) {
      setGmailError(err instanceof Error ? err.message : 'No se pudo completar la acción.');
      setPendingAction(null);
    } finally {
      setActionBusy(false);
    }
  };

  const renderAccountIcon = (id: MailAccountId, sizeClass = 'h-[22px] w-[22px]') => (
    <MailAccountBrandTile
      account={id}
      customization={customizations[id] ?? defaultMailCustomization(id)}
      className={sizeClass}
    />
  );

  const metaById = useMemo(
    () => new Map(MAIL_ACCOUNTS.map((acc) => [acc.id, acc])),
    [],
  );

  const orderedAccounts = useMemo(
    () =>
      accountOrder
        .map((id) => metaById.get(id))
        .filter((acc): acc is MailAccountMeta => Boolean(acc)),
    [accountOrder, metaById],
  );

  const activeAccountMeta = metaById.get(selectedAccount) ?? MAIL_ACCOUNTS[0];
  const activeAccountTitle =
    customizations[activeAccountMeta.id]?.customLabel.trim() || activeAccountMeta.name;
  const activeAccountURL =
    selectedAccount === 'hostinger' ? hostingerURL : activeAccountMeta.defaultURL;

  return (
    <div className="flex h-full min-h-[540px] bg-[#16171a] text-[#f5f5f7]">
      {/* Left Rail: 5 Mail Accounts (expands 224px or collapses to 56px icon rail) */}
      <aside
        className={`flex shrink-0 flex-col border-r border-white/[0.08] bg-[#1d1f23] transition-[width] duration-150 ${
          sidebarExpanded ? 'w-56' : 'w-14'
        }`}
      >
        <div
          className={`flex items-center border-b border-white/[0.08] py-3 ${
            sidebarExpanded ? 'justify-between px-4' : 'justify-center px-2'
          }`}
        >
          {sidebarExpanded && (
            <h1 className="text-sm font-semibold text-[#f5f5f7]">Correo</h1>
          )}
          <button
            type="button"
            onClick={() => setSidebarExpanded((v) => !v)}
            className="rounded p-1 text-[#98989f] hover:bg-white/[0.08] hover:text-[#f5f5f7]"
            title={sidebarExpanded ? 'Contraer barra a solo iconos' : 'Expandir barra de cuentas'}
            aria-label={sidebarExpanded ? 'Contraer barra' : 'Expandir barra'}
          >
            <PanelLeft className="h-4 w-4" />
          </button>
        </div>

        <div className={`flex-1 space-y-1.5 overflow-y-auto ${sidebarExpanded ? 'p-2' : 'flex flex-col items-center p-2'}`}>
          {orderedAccounts.map((acc) => {
            const active = selectedAccount === acc.id;
            const isDropTarget = dropTargetId === acc.id && draggingId !== acc.id;
            const displayTitle = customizations[acc.id]?.customLabel.trim() || acc.name;
            const gmailUnread =
              acc.id === 'gmail' ? messages.filter((m) => m.isUnread).length : 0;
            return (
              <button
                key={acc.id}
                type="button"
                draggable
                onDragStart={() => setDraggingId(acc.id)}
                onDragOver={(e) => {
                  e.preventDefault();
                  setDropTargetId(acc.id);
                  if (draggingId && draggingId !== acc.id) {
                    moveAccount(draggingId, acc.id);
                  }
                }}
                onDragLeave={() => {
                  if (dropTargetId === acc.id) setDropTargetId(null);
                }}
                onDrop={(e) => {
                  e.preventDefault();
                  setDraggingId(null);
                  setDropTargetId(null);
                }}
                onDragEnd={() => {
                  setDraggingId(null);
                  setDropTargetId(null);
                }}
                onContextMenu={(e) => {
                  e.preventDefault();
                  setCustomizerOpenAccount(acc.id);
                }}
                onClick={() => setSelectedAccount(acc.id)}
                title={`${displayTitle} · Arrastra para ordenar o clic derecho para personalizar`}
                aria-label={displayTitle}
                className={`relative flex items-center transition-colors ${
                  sidebarExpanded
                    ? 'w-full justify-between gap-2.5 rounded-lg px-2.5 py-2 text-left'
                    : 'h-9 w-9 justify-center rounded-lg'
                } ${
                  isDropTarget
                    ? 'bg-[#0A84FF]/15 ring-1 ring-[#0A84FF]'
                    : active
                      ? 'bg-white/[0.12] text-[#f5f5f7] ring-1 ring-white/[0.16]'
                      : 'text-[#98989f] hover:bg-white/[0.06] hover:text-[#f5f5f7]'
                }`}
              >
                {sidebarExpanded ? (
                  <>
                    <div className="flex min-w-0 items-center gap-2.5">
                      {renderAccountIcon(acc.id)}
                      <div className="min-w-0">
                        <p className="truncate text-xs font-medium text-[#f5f5f7]">{displayTitle}</p>
                        <p className="truncate text-[10px] text-[#98989f]">{acc.subtitle}</p>
                      </div>
                    </div>
                    {gmailUnread > 0 && (
                      <span className="shrink-0 rounded-full bg-[#ff3b30] px-1.5 py-0.5 text-[10px] font-bold text-white tabular-nums">
                        {gmailUnread}
                      </span>
                    )}
                  </>
                ) : (
                  <>
                    {renderAccountIcon(acc.id)}
                    {gmailUnread > 0 && (
                      <span className="absolute -top-1 -right-1 flex h-4 min-w-[16px] items-center justify-center rounded-full bg-[#ff3b30] px-1 text-[9px] font-bold text-white tabular-nums">
                        {gmailUnread}
                      </span>
                    )}
                  </>
                )}
              </button>
            );
          })}
        </div>

        {selectedAccount === 'gmail' && gmailAccessToken && (
          <div className={`border-t border-white/[0.08] ${sidebarExpanded ? 'p-3' : 'flex justify-center p-2'}`}>
            <button
              type="button"
              onClick={openNewCompose}
              title="Redactar correo"
              aria-label="Redactar correo"
              className={`inline-flex items-center justify-center rounded-lg bg-[#0A84FF] text-xs font-medium text-white hover:bg-[#2392ff] ${
                sidebarExpanded ? 'w-full gap-1.5 px-3 py-2' : 'h-9 w-9'
              }`}
            >
              <PenSquare className="h-3.5 w-3.5" />
              {sidebarExpanded && <span>Redactar correo</span>}
            </button>
          </div>
        )}

        <div className={`border-t border-white/[0.08] ${sidebarExpanded ? 'px-3 py-2' : 'flex justify-center py-2'}`}>
          <button
            type="button"
            onClick={() => setCustomizerOpenAccount(selectedAccount)}
            title="Reordenar cuentas y personalizar iconos"
            aria-label="Ordenar e iconos"
            className={`inline-flex items-center rounded-md text-[11.5px] font-medium text-[#98989f] hover:bg-white/[0.06] hover:text-[#f5f5f7] ${
              sidebarExpanded ? 'w-full gap-2 px-2 py-1.5' : 'h-8 w-8 justify-center'
            }`}
          >
            <SlidersHorizontal className="h-3.5 w-3.5 shrink-0" />
            {sidebarExpanded && <span>Ordenar e iconos</span>}
          </button>
        </div>
      </aside>

      {/* Main Mail Area */}
      {selectedAccount === 'gmail' ? (
        !gmailAccessToken ? (
          <div className="flex flex-1 flex-col items-center justify-center p-8 text-center">
            <div className="w-full max-w-md rounded-lg border border-slate-800 bg-slate-900 p-7">
              <div className="mx-auto mb-3 flex h-11 w-11 items-center justify-center rounded-lg border border-slate-800 bg-slate-950">
                <GmailLogoIcon className="h-6 w-6" />
              </div>
              <h2 className="text-base font-semibold text-slate-100">Conectar Gmail</h2>
              <p className="mt-1.5 text-xs leading-relaxed text-slate-400">
                {userEmail
                  ? `Autoriza el acceso a Gmail para ${userEmail} y consulta tu bandeja de entrada, busca mensajes y envía respuestas directamente aquí.`
                  : 'Inicia sesión con Google para leer, buscar, organizar y responder tus correos de Gmail dentro de Organiza.'}
              </p>

              {gmailError && (
                <p className="mt-3 rounded border border-red-900/60 bg-red-950/40 px-3 py-2 text-xs text-red-300">
                  {gmailError}
                </p>
              )}

              <div className="mt-5 flex justify-center">
                <button
                  type="button"
                  disabled={connecting}
                  onClick={() => void handleConnectClick()}
                  className="inline-flex h-10 items-center gap-3 rounded-md border border-slate-300 bg-white px-4 text-sm font-medium text-slate-900 shadow-xs transition-colors hover:bg-slate-100 disabled:opacity-60"
                >
                  <svg viewBox="0 0 48 48" className="h-4 w-4 shrink-0" aria-hidden="true">
                    <path
                      fill="#EA4335"
                      d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z"
                    />
                    <path
                      fill="#4285F4"
                      d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z"
                    />
                    <path
                      fill="#FBBC05"
                      d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z"
                    />
                    <path
                      fill="#34A853"
                      d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z"
                    />
                  </svg>
                  <span>{connecting ? 'Conectando...' : 'Sign in with Google'}</span>
                </button>
              </div>
            </div>
          </div>
        ) : (
          <div className="flex min-w-0 flex-1 overflow-hidden">
            {/* Message List Column */}
            <div className="flex w-80 shrink-0 flex-col border-r border-slate-800 bg-slate-900/40">
              <div className="space-y-2.5 border-b border-slate-800 p-3">
                <div className="flex items-center justify-between gap-2">
                  <div className="flex items-center gap-1 rounded-md border border-slate-800 bg-slate-900 p-0.5">
                    <button
                      type="button"
                      onClick={() => setGmailFolder('INBOX')}
                      className={`inline-flex items-center gap-1 rounded px-2.5 py-1 text-xs font-medium ${
                        gmailFolder === 'INBOX'
                          ? 'bg-slate-800 text-slate-100'
                          : 'text-slate-400 hover:text-slate-200'
                      }`}
                    >
                      <Inbox className="h-3.5 w-3.5" />
                      Recibidos
                    </button>
                    <button
                      type="button"
                      onClick={() => setGmailFolder('SENT')}
                      className={`inline-flex items-center gap-1 rounded px-2.5 py-1 text-xs font-medium ${
                        gmailFolder === 'SENT'
                          ? 'bg-slate-800 text-slate-100'
                          : 'text-slate-400 hover:text-slate-200'
                      }`}
                    >
                      <Send className="h-3.5 w-3.5" />
                      Enviados
                    </button>
                  </div>

                  <button
                    type="button"
                    onClick={() => void loadGmailInbox()}
                    disabled={loadingGmail}
                    className="rounded-md border border-slate-800 bg-slate-900 p-1.5 text-slate-300 hover:bg-slate-800 disabled:opacity-50"
                    title="Actualizar correos"
                  >
                    <RefreshCw className={`h-3.5 w-3.5 ${loadingGmail ? 'animate-spin' : ''}`} />
                  </button>
                </div>

                <form
                  onSubmit={(e) => {
                    e.preventDefault();
                    void loadGmailInbox();
                  }}
                  className="relative"
                >
                  <Search className="pointer-events-none absolute top-1/2 left-2.5 h-3.5 w-3.5 -translate-y-1/2 text-slate-500" />
                  <input
                    type="text"
                    value={searchQuery}
                    onChange={(e) => setSearchQuery(e.target.value)}
                    placeholder="Buscar en Gmail..."
                    className="w-full rounded-md border border-slate-800 bg-slate-950 py-1.5 pr-3 pl-8 text-xs text-slate-100 placeholder:text-slate-500 focus:border-slate-600 focus:outline-none"
                  />
                </form>
              </div>

              {gmailError && (
                <div className="border-b border-red-900/50 bg-red-950/40 px-3 py-2 text-xs text-red-300">
                  {gmailError}
                </div>
              )}

              <div className="flex-1 divide-y divide-slate-800/80 overflow-y-auto">
                {messages.length === 0 ? (
                  <div className="p-6 text-center text-xs text-slate-500">
                    {loadingGmail ? 'Cargando mensajes...' : 'No hay mensajes en esta vista.'}
                  </div>
                ) : (
                  messages.map((msg) => {
                    const active = msg.id === selectedMessageId;
                    return (
                      <button
                        key={msg.id}
                        type="button"
                        onClick={() => setSelectedMessageId(msg.id)}
                        className={`w-full px-3.5 py-3 text-left transition-colors ${
                          active ? 'bg-slate-800/90' : 'hover:bg-slate-800/40'
                        }`}
                      >
                        <div className="flex items-center justify-between gap-2">
                          <span
                            className={`truncate text-xs ${
                              msg.isUnread
                                ? 'font-semibold text-white'
                                : 'font-medium text-slate-300'
                            }`}
                          >
                            {msg.from.replace(/<[^>]+>/g, '').trim() || msg.from}
                          </span>
                          <span className="shrink-0 text-[10px] text-slate-400 tabular-nums">
                            {msg.date}
                          </span>
                        </div>
                        <p
                          className={`mt-0.5 truncate text-xs ${
                            msg.isUnread ? 'font-medium text-sky-300' : 'text-slate-200'
                          }`}
                        >
                          {msg.subject}
                        </p>
                        <p className="mt-1 line-clamp-2 text-[11px] text-slate-400">
                          {msg.snippet}
                        </p>
                      </button>
                    );
                  })
                )}
              </div>
            </div>

            {/* Message Reader */}
            <div className="flex min-w-0 flex-1 flex-col bg-slate-950">
              {selectedMessage ? (
                <>
                  <div className="flex flex-wrap items-start justify-between gap-3 border-b border-slate-800 px-6 py-4">
                    <div className="min-w-0">
                      <h2 className="text-base font-semibold text-slate-100">
                        {selectedMessage.subject}
                      </h2>
                      <p className="mt-1 text-xs text-slate-400">
                        De: <span className="text-slate-200">{selectedMessage.from}</span>
                        {selectedMessage.date ? ` · ${selectedMessage.date}` : ''}
                      </p>
                    </div>

                    <div className="flex shrink-0 items-center gap-2">
                      <button
                        type="button"
                        onClick={() => openReply(selectedMessage)}
                        className="inline-flex items-center gap-1.5 rounded-md border border-slate-700 bg-slate-900 px-2.5 py-1.5 text-xs font-medium text-slate-200 hover:bg-slate-800"
                      >
                        <Reply className="h-3.5 w-3.5" />
                        Responder
                      </button>
                      <button
                        type="button"
                        onClick={() => requestToggleRead(selectedMessage)}
                        className="rounded-md border border-slate-800 bg-slate-900 p-1.5 text-slate-300 hover:bg-slate-800"
                        title={
                          selectedMessage.isUnread ? 'Marcar como leído' : 'Marcar como no leído'
                        }
                      >
                        <MailOpen className="h-4 w-4" />
                      </button>
                      <button
                        type="button"
                        onClick={() => requestArchive(selectedMessage)}
                        className="rounded-md border border-slate-800 bg-slate-900 p-1.5 text-slate-300 hover:bg-slate-800"
                        title="Archivar"
                      >
                        <Archive className="h-4 w-4" />
                      </button>
                      <button
                        type="button"
                        onClick={() => requestTrash(selectedMessage)}
                        className="rounded-md border border-slate-800 bg-slate-900 p-1.5 text-slate-400 hover:border-red-900/60 hover:bg-red-950/60 hover:text-red-400"
                        title="Mover a papelera"
                      >
                        <Trash2 className="h-4 w-4" />
                      </button>
                    </div>
                  </div>

                  <div className="flex-1 overflow-y-auto p-6">
                    <pre className="whitespace-pre-wrap font-sans text-sm leading-relaxed text-slate-200">
                      {selectedMessage.bodyText || selectedMessage.snippet}
                    </pre>
                  </div>
                </>
              ) : (
                <div className="flex flex-1 flex-col items-center justify-center p-8 text-center">
                  <p className="text-sm font-medium text-slate-200">Selecciona un correo</p>
                  <p className="mt-1 text-xs text-slate-400">
                    Elige un mensaje de la lista para leerlo o responderlo.
                  </p>
                </div>
              )}
            </div>
          </div>
        )
      ) : (
        /* Outlook Personal, Microsoft 365, iCloud, Hostinger (Web Companion Panel) */
        <div className="flex flex-1 flex-col justify-center p-8">
          <div className="mx-auto w-full max-w-2xl rounded-lg border border-slate-800 bg-slate-900 p-6">
            <div className="flex flex-wrap items-start justify-between gap-4 border-b border-slate-800 pb-5">
              <div className="flex items-center gap-3">
                <div className="flex h-10 w-10 items-center justify-center rounded-lg border border-white/[0.10] bg-[#16171a]">
                  {renderAccountIcon(selectedAccount, 'h-6 w-6')}
                </div>
                <div>
                  <h2 className="text-base font-semibold text-[#f5f5f7]">
                    {activeAccountTitle}
                  </h2>
                  <p className="text-xs text-[#98989f]">{activeAccountURL}</p>
                </div>
              </div>

              <a
                href={activeAccountURL}
                target="_blank"
                rel="noopener noreferrer"
                className="inline-flex items-center gap-1.5 whitespace-nowrap shrink-0 rounded-md bg-blue-600 px-3.5 py-2 text-xs font-medium text-white hover:bg-blue-500"
              >
                Abrir bandeja
                <ExternalLink className="h-3.5 w-3.5" />
              </a>
            </div>

            <div className="mt-5 space-y-4 text-sm text-slate-300">
              <p className="text-xs leading-relaxed text-slate-300">
                En la aplicación nativa de <strong className="text-slate-100">macOS</strong>, esta
                bandeja carga directamente dentro de su propia sesión aislada (
                <code className="font-mono text-slate-200">WKWebsiteDataStore</code>), conservando
                tu inicio de sesión y mostrando globos de correos no leídos sin salir de Organiza.
              </p>

              {selectedAccount === 'hostinger' && (
                <div className="rounded-md border border-slate-800 bg-slate-950 p-4">
                  <label className="mb-1.5 block text-xs font-medium text-slate-300">
                    URL de correo Webmail (Hostinger / dominio propio)
                  </label>
                  <div className="flex gap-2">
                    <input
                      type="text"
                      value={hostingerDraft}
                      onChange={(e) => setHostingerDraft(e.target.value)}
                      placeholder="https://mail.hostinger.com"
                      className="flex-1 rounded-md border border-slate-700 bg-slate-900 px-3 py-2 font-mono text-xs text-slate-100 focus:border-slate-500 focus:outline-none"
                    />
                    <button
                      type="button"
                      onClick={() =>
                        onUpdateHostingerURL(
                          hostingerDraft.trim() || 'https://mail.hostinger.com',
                        )
                      }
                      className="whitespace-nowrap shrink-0 rounded-md bg-blue-600 px-4 py-2 text-xs font-medium text-white hover:bg-blue-500"
                    >
                      Guardar URL
                    </button>
                  </div>
                </div>
              )}
            </div>
          </div>
        </div>
      )}

      {/* Compose / Reply Modal */}
      {composeOpen && (
        <div
          className="fixed inset-0 z-40 flex items-center justify-center bg-black/70 p-4 backdrop-blur-xs"
          role="dialog"
          aria-modal="true"
        >
          <form
            onSubmit={requestConfirmSend}
            className="w-full max-w-lg rounded-lg border border-slate-800 bg-slate-900 p-6 shadow-2xl"
          >
            <div className="mb-4 flex items-center justify-between">
              <h3 className="text-base font-semibold text-slate-100">
                {composeThreadId ? 'Responder correo' : 'Nuevo correo (Gmail)'}
              </h3>
              <button
                type="button"
                onClick={() => setComposeOpen(false)}
                className="rounded p-1 text-slate-400 hover:text-slate-100"
              >
                <X className="h-4 w-4" />
              </button>
            </div>
            <div className="space-y-3">
              <div>
                <label className="mb-1 block text-xs font-medium text-slate-300">Para</label>
                <input
                  type="text"
                  required
                  value={composeTo}
                  onChange={(e) => setComposeTo(e.target.value)}
                  placeholder="destinatario@empresa.com"
                  className="w-full rounded-md border border-slate-700 bg-slate-950 px-3 py-2 text-xs text-slate-100 focus:border-slate-500 focus:outline-none"
                />
              </div>
              <div>
                <label className="mb-1 block text-xs font-medium text-slate-300">Asunto</label>
                <input
                  type="text"
                  required
                  value={composeSubject}
                  onChange={(e) => setComposeSubject(e.target.value)}
                  placeholder="Asunto del mensaje"
                  className="w-full rounded-md border border-slate-700 bg-slate-950 px-3 py-2 text-xs text-slate-100 focus:border-slate-500 focus:outline-none"
                />
              </div>
              <div>
                <label className="mb-1 block text-xs font-medium text-slate-300">Mensaje</label>
                <textarea
                  rows={7}
                  required
                  value={composeBody}
                  onChange={(e) => setComposeBody(e.target.value)}
                  className="w-full rounded-md border border-slate-700 bg-slate-950 px-3 py-2 text-xs leading-relaxed text-slate-100 focus:border-slate-500 focus:outline-none"
                />
              </div>
            </div>
            <div className="mt-5 flex justify-end gap-2">
              <button
                type="button"
                onClick={() => setComposeOpen(false)}
                className="rounded-md border border-slate-700 px-4 py-2 text-xs font-medium text-slate-300 hover:bg-slate-800"
              >
                Cancelar
              </button>
              <button
                type="submit"
                className="inline-flex items-center gap-1.5 rounded-md bg-blue-600 px-4 py-2 text-xs font-medium text-white hover:bg-blue-500"
              >
                <Send className="h-3.5 w-3.5" />
                Enviar
              </button>
            </div>
          </form>
        </div>
      )}

      {/* Mandatory Confirmation Modal for Gmail Mutations */}
      {pendingAction && (
        <div
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4 backdrop-blur-xs"
          role="dialog"
          aria-modal="true"
        >
          <div className="w-full max-w-md rounded-lg border border-slate-800 bg-slate-900 p-6 shadow-2xl">
            <h3 className="text-base font-semibold text-slate-100">{pendingAction.title}</h3>
            <p className="mt-2 text-xs leading-relaxed text-slate-300">
              {pendingAction.description}
            </p>
            <div className="mt-5 flex justify-end gap-2">
              <button
                type="button"
                disabled={actionBusy}
                onClick={() => setPendingAction(null)}
                className="rounded-md border border-slate-700 px-4 py-2 text-xs font-medium text-slate-300 hover:bg-slate-800 disabled:opacity-50"
              >
                Cancelar
              </button>
              <button
                type="button"
                disabled={actionBusy}
                onClick={() => void executePendingAction()}
                className={`rounded-md px-4 py-2 text-xs font-medium text-white disabled:opacity-50 ${
                  pendingAction.destructive
                    ? 'bg-red-600 hover:bg-red-500'
                    : 'bg-blue-600 hover:bg-blue-500'
                }`}
              >
                {actionBusy ? 'Procesando...' : pendingAction.confirmLabel}
              </button>
            </div>
          </div>
        </div>
      )}

      {customizerOpenAccount && (
        <MailAccountCustomizerModal
          isOpen
          initialAccount={customizerOpenAccount}
          accounts={MAIL_ACCOUNTS}
          accountOrder={accountOrder}
          customizations={customizations}
          isDefaultOrder={isDefaultOrder}
          onClose={() => setCustomizerOpenAccount(null)}
          onMoveAccount={moveAccount}
          onStepAccount={stepAccount}
          onResetOrder={() => setAccountOrder(DEFAULT_MAIL_ORDER)}
          onUpdateCustomization={updateAccountCustomization}
          onResetCustomization={resetAccountCustomization}
        />
      )}
    </div>
  );
}
