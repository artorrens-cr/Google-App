import {useEffect, useMemo, useRef, useState} from 'react';
import {onAuthStateChanged, signOut, User} from 'firebase/auth';
import {
  Bell,
  Check,
  CheckCircle2,
  Circle,
  Copy,
  ExternalLink,
  LogOut,
  Pin,
  Plus,
  Search,
  Trash2,
  X,
} from 'lucide-react';
import {
  CalculatorAppIcon,
  CloudSyncAppIcon,
  DualMonitorAppIcon,
  MailAppIcon,
  MaintenanceAppIcon,
  NotesAppIcon,
  OdooLogoIcon,
  SafariAppIcon,
  SettingsAppIcon,
  TasksAppIcon,
  TeamsLogoIcon,
  WhatsAppAppIcon,
} from './components/BrandIcons';
import {CalculatorPanel} from './components/CalculatorPanel';
import {CodemagicModal} from './components/CodemagicModal';
import {MailWorkspace} from './components/MailWorkspace';
import {SafariBrowserPreview} from './components/SafariBrowserPreview';
import {YouTubeMusicMiniPlayer} from './components/YouTubeMusicMiniPlayer';
import {
  auth,
  clearCachedGmailAccessToken,
  getCachedGmailAccessToken,
  signInWithGoogleWorkspace,
} from './firebase';
import {
  createMaintenanceRemote,
  createNoteRemote,
  createTaskRemote,
  deleteMaintenanceRemote,
  deleteNoteRemote,
  deleteTaskRemote,
  ensureUserBootstrap,
  LIMITS,
  saveSettingsRemote,
  subscribeWorkspace,
  syncBrowserBookmarksRemote,
  updateMaintenanceStatusRemote,
  updateNoteRemote,
  updateTaskStatusRemote,
} from './firestoreSync';
import {loadWorkspace, saveWorkspace} from './storage';
import {
  BrowserBookmarkItem,
  MaintenanceJob,
  MaintenanceStatus,
  MaintenanceType,
  NoteItem,
  TabId,
  TaskItem,
  TaskPriority,
  TaskStatus,
  WorkspaceSettings,
  WorkspaceState,
} from './types';

const TASK_PRIORITIES: TaskPriority[] = ['Baja', 'Media', 'Alta', 'Urgente'];
const TASK_STATUSES: TaskStatus[] = ['Pendiente', 'En progreso', 'Completada'];
const MAINTENANCE_TYPES: MaintenanceType[] = ['Preventivo', 'Correctivo', 'Inspección'];
const MAINTENANCE_STATUSES: MaintenanceStatus[] = [
  'Programado',
  'En ejecución',
  'Completado',
  'Pospuesto',
];

const SESSION_UUIDS: Record<'odoo' | 'teams' | 'whatsapp1' | 'whatsapp2' | 'whatsapp3', string> = {
  odoo: 'A0000001-0000-0000-0000-000000000001',
  teams: 'A0000001-0000-0000-0000-000000000002',
  whatsapp1: 'A0000001-0000-0000-0000-000000000003',
  whatsapp2: 'A0000001-0000-0000-0000-000000000004',
  whatsapp3: 'A0000001-0000-0000-0000-000000000005',
};

function generateFirestoreId(prefix: string): string {
  if (typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function') {
    return `${prefix}_${crypto.randomUUID()}`;
  }
  return `${prefix}_${Date.now()}_${Math.random().toString(36).slice(2, 10)}`;
}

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
  const [activeTab, setActiveTab] = useState<TabId>('tasks');
  const [dualMonitorMode, setDualMonitorMode] = useState(false);
  const [secondaryTab, setSecondaryTab] = useState<TabId>('teams');
  const [calculatorOpen, setCalculatorOpen] = useState(false);
  const [codemagicOpen, setCodemagicOpen] = useState(false);

  // Unread badges for Mail, Teams & 3 WhatsApp accounts
  const [unreadCounts, setUnreadCounts] = useState<Partial<Record<TabId, number>>>({
    mail: 0,
    teams: 2,
    whatsapp1: 3,
    whatsapp2: 1,
    whatsapp3: 0,
  });

  // Hostinger Webmail URL (persisted locally so Firestore schema stays backward-compatible)
  const [hostingerMailURL, setHostingerMailURL] = useState<string>(() => {
    try {
      return localStorage.getItem('organiza_hostinger_mail_url') || 'https://mail.hostinger.com';
    } catch {
      return 'https://mail.hostinger.com';
    }
  });
  const [draftHostingerURL, setDraftHostingerURL] = useState(hostingerMailURL);

  // Firebase Auth & in-memory Gmail OAuth state
  const [user, setUser] = useState<User | null>(null);
  const [gmailAccessToken, setGmailAccessToken] = useState<string | null>(() =>
    getCachedGmailAccessToken(),
  );
  const [authReady, setAuthReady] = useState(false);
  const [authBusy, setAuthBusy] = useState(false);
  const [authError, setAuthError] = useState<string | null>(null);
  const [cloudBookmarks, setCloudBookmarks] = useState<BrowserBookmarkItem[]>([]);
  const [hasCloudBookmarksLoaded, setHasCloudBookmarksLoaded] = useState(false);
  const [copiedCode, setCopiedCode] = useState(false);
  const [macCodeModalOpen, setMacCodeModalOpen] = useState(false);
  const macCodeTextareaRef = useRef<HTMLTextAreaElement | null>(null);
  const isMacAuthMode =
    typeof window !== 'undefined' &&
    new URLSearchParams(window.location.search).get('macos_auth') === '1';

  // Tasks UI state
  const [taskSearch, setTaskSearch] = useState('');
  const [taskFilter, setTaskFilter] = useState<TaskStatus | 'Todas'>('Todas');
  const [taskModalOpen, setTaskModalOpen] = useState(false);
  const [newTaskTitle, setNewTaskTitle] = useState('');
  const [newTaskDetails, setNewTaskDetails] = useState('');
  const [newTaskPriority, setNewTaskPriority] = useState<TaskPriority>('Media');
  const [newTaskDueDate, setNewTaskDueDate] = useState('2026-11-30');

  // Notes UI state
  const [noteSearch, setNoteSearch] = useState('');
  const [selectedNoteId, setSelectedNoteId] = useState<string | null>(null);
  const noteSaveTimersRef = useRef<Record<string, ReturnType<typeof setTimeout>>>({});

  // Maintenance UI state
  const [maintFilter, setMaintFilter] = useState<MaintenanceStatus | 'Todos'>('Todos');
  const [maintModalOpen, setMaintModalOpen] = useState(false);
  const [newMaintTitle, setNewMaintTitle] = useState('');
  const [newMaintAsset, setNewMaintAsset] = useState('');
  const [newMaintType, setNewMaintType] = useState<MaintenanceType>('Preventivo');
  const [newMaintAssignee, setNewMaintAssignee] = useState('');
  const [newMaintDate, setNewMaintDate] = useState('2026-11-30');
  const [newMaintNotes, setNewMaintNotes] = useState('');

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
      if (!firebaseUser) {
        setGmailAccessToken(null);
      }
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
        onTasks: (tasks) => {
          setWorkspace((prev) => ({...prev, tasks}));
        },
        onNotes: (notes) => {
          setWorkspace((prev) => ({...prev, notes}));
        },
        onMaintenance: (maintenanceJobs) => {
          setWorkspace((prev) => ({...prev, maintenanceJobs}));
        },
        onBookmarks: (bookmarks) => {
          setCloudBookmarks(bookmarks);
          setHasCloudBookmarksLoaded(true);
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
    window.location.href = `organiza://auth?${params.toString()}`;
  }, [isMacAuthMode, authReady, user]);

  const sortedNotes = useMemo(() => {
    return [...workspace.notes].sort((a, b) => {
      if (a.isPinned !== b.isPinned) return a.isPinned ? -1 : 1;
      return b.updatedAt.localeCompare(a.updatedAt);
    });
  }, [workspace.notes]);

  const sortedMaintenance = useMemo(() => {
    return [...workspace.maintenanceJobs].sort((a, b) =>
      a.scheduledDate.localeCompare(b.scheduledDate),
    );
  }, [workspace.maintenanceJobs]);

  useEffect(() => {
    if (!selectedNoteId || !sortedNotes.some((n) => n.id === selectedNoteId)) {
      setSelectedNoteId(sortedNotes[0]?.id ?? null);
    }
  }, [sortedNotes, selectedNoteId]);

  const filteredTasks = useMemo(() => {
    return workspace.tasks.filter((t) => {
      const matchesStatus = taskFilter === 'Todas' || t.status === taskFilter;
      const q = taskSearch.trim().toLowerCase();
      const matchesSearch =
        !q || t.title.toLowerCase().includes(q) || t.details.toLowerCase().includes(q);
      return matchesStatus && matchesSearch;
    });
  }, [workspace.tasks, taskFilter, taskSearch]);

  const filteredNotes = useMemo(() => {
    const q = noteSearch.trim().toLowerCase();
    return sortedNotes.filter(
      (n) => !q || n.title.toLowerCase().includes(q) || n.content.toLowerCase().includes(q),
    );
  }, [sortedNotes, noteSearch]);

  const filteredMaintenance = useMemo(() => {
    return sortedMaintenance.filter((m) => maintFilter === 'Todos' || m.status === maintFilter);
  }, [sortedMaintenance, maintFilter]);

  const selectedNote = sortedNotes.find((n) => n.id === selectedNoteId) ?? null;

  // Auth Actions
  const handleSignIn = async () => {
    setAuthBusy(true);
    setAuthError(null);
    try {
      const {accessToken} = await signInWithGoogleWorkspace();
      if (accessToken) {
        setGmailAccessToken(accessToken);
      }
    } catch (error) {
      setAuthError(error instanceof Error ? error.message : 'No se pudo iniciar sesión con Google.');
    } finally {
      setAuthBusy(false);
    }
  };

  const handleSignOut = async () => {
    clearCachedGmailAccessToken();
    setGmailAccessToken(null);
    setCloudBookmarks([]);
    setHasCloudBookmarksLoaded(false);
    await signOut(auth);
    setWorkspace(loadWorkspace());
  };

  const handleCopyMacCode = async () => {
    if (!user) return;
    const payload = buildMacSyncPayload(user);
    setMacCodeModalOpen(true);
    try {
      await navigator.clipboard.writeText(payload);
      setCopiedCode(true);
      setTimeout(() => setCopiedCode(false), 2000);
    } catch {
      if (macCodeTextareaRef.current) {
        macCodeTextareaRef.current.select();
        try {
          document.execCommand('copy');
          setCopiedCode(true);
          setTimeout(() => setCopiedCode(false), 2000);
        } catch {
          // User can copy manually from the modal textarea
        }
      }
    }
  };

  const triggerTestNotification = async (tab: TabId, title: string) => {
    setUnreadCounts((prev) => ({...prev, [tab]: (prev[tab] ?? 0) + 1}));
    if (typeof Notification !== 'undefined') {
      if (Notification.permission === 'default') {
        await Notification.requestPermission();
      }
      if (Notification.permission === 'granted') {
        new Notification(title, {
          body: 'Nuevo mensaje recibido (vista previa de notificación nativa).',
          icon: '/organiza-icon.png',
        });
      }
    }
  };

  // Data Handlers
  const handleAddTask = async (e: React.FormEvent) => {
    e.preventDefault();
    const cleanTitle = newTaskTitle.trim().slice(0, LIMITS.TITLE_MAX);
    if (!cleanTitle) return;

    const id = generateFirestoreId('task');
    if (user) {
      await createTaskRemote(user.uid, id, {
        title: cleanTitle,
        details: newTaskDetails,
        priority: newTaskPriority,
        dueDate: newTaskDueDate,
      });
    } else {
      const item: TaskItem = {
        id,
        title: cleanTitle,
        details: newTaskDetails.trim().slice(0, LIMITS.DETAILS_MAX),
        priority: newTaskPriority,
        status: 'Pendiente',
        dueDate: newTaskDueDate.slice(0, LIMITS.DATE_MAX),
        createdAt: new Date().toISOString(),
      };
      setWorkspace((prev) => ({...prev, tasks: [item, ...prev.tasks]}));
    }

    setNewTaskTitle('');
    setNewTaskDetails('');
    setNewTaskPriority('Media');
    setTaskModalOpen(false);
  };

  const handleToggleTask = async (id: string) => {
    const target = workspace.tasks.find((t) => t.id === id);
    if (!target) return;
    const nextStatus: TaskStatus = target.status === 'Completada' ? 'Pendiente' : 'Completada';
    if (user) {
      await updateTaskStatusRemote(user.uid, id, nextStatus);
    } else {
      setWorkspace((prev) => ({
        ...prev,
        tasks: prev.tasks.map((t) => (t.id === id ? {...t, status: nextStatus} : t)),
      }));
    }
  };

  const handleUpdateTaskStatus = async (id: string, status: TaskStatus) => {
    if (user) {
      await updateTaskStatusRemote(user.uid, id, status);
    } else {
      setWorkspace((prev) => ({
        ...prev,
        tasks: prev.tasks.map((t) => (t.id === id ? {...t, status} : t)),
      }));
    }
  };

  const handleDeleteTask = async (id: string) => {
    if (user) {
      await deleteTaskRemote(user.uid, id);
    } else {
      setWorkspace((prev) => ({
        ...prev,
        tasks: prev.tasks.filter((t) => t.id !== id),
      }));
    }
  };

  const handleCreateNote = async () => {
    const id = generateFirestoreId('note');
    if (user) {
      await createNoteRemote(user.uid, id, {
        title: 'Nueva nota',
        content: '',
        isPinned: false,
      });
      setSelectedNoteId(id);
      setActiveTab('notes');
    } else {
      const note: NoteItem = {
        id,
        title: 'Nueva nota',
        content: '',
        isPinned: false,
        updatedAt: new Date().toISOString(),
      };
      setWorkspace((prev) => ({...prev, notes: [note, ...prev.notes]}));
      setSelectedNoteId(note.id);
      setActiveTab('notes');
    }
  };

  const handleUpdateNote = (id: string, patch: Partial<NoteItem>) => {
    const clampedPatch: Partial<NoteItem> = {...patch};
    if (clampedPatch.title !== undefined) {
      clampedPatch.title = clampedPatch.title.slice(0, LIMITS.TITLE_MAX);
    }
    if (clampedPatch.content !== undefined) {
      clampedPatch.content = clampedPatch.content.slice(0, LIMITS.CONTENT_MAX);
    }

    setWorkspace((prev) => ({
      ...prev,
      notes: prev.notes.map((n) =>
        n.id === id ? {...n, ...clampedPatch, updatedAt: new Date().toISOString()} : n,
      ),
    }));

    if (user) {
      if (noteSaveTimersRef.current[id]) {
        clearTimeout(noteSaveTimersRef.current[id]);
      }
      if (clampedPatch.isPinned !== undefined && Object.keys(clampedPatch).length === 1) {
        void updateNoteRemote(user.uid, id, clampedPatch);
      } else {
        noteSaveTimersRef.current[id] = setTimeout(() => {
          void updateNoteRemote(user.uid, id, clampedPatch);
        }, 450);
      }
    }
  };

  const handleDeleteNote = async (id: string) => {
    if (selectedNoteId === id) setSelectedNoteId(null);
    if (user) {
      await deleteNoteRemote(user.uid, id);
    } else {
      setWorkspace((prev) => ({
        ...prev,
        notes: prev.notes.filter((n) => n.id !== id),
      }));
    }
  };

  const handleAddMaintenance = async (e: React.FormEvent) => {
    e.preventDefault();
    const cleanTitle = newMaintTitle.trim().slice(0, LIMITS.TITLE_MAX);
    if (!cleanTitle) return;

    const id = generateFirestoreId('job');
    if (user) {
      await createMaintenanceRemote(user.uid, id, {
        title: cleanTitle,
        assetName: newMaintAsset,
        type: newMaintType,
        assignee: newMaintAssignee,
        scheduledDate: newMaintDate,
        notes: newMaintNotes,
      });
    } else {
      const job: MaintenanceJob = {
        id,
        title: cleanTitle,
        assetName: (newMaintAsset.trim() || 'Sin especificar').slice(0, LIMITS.ASSET_MAX),
        type: newMaintType,
        status: 'Programado',
        assignee: (newMaintAssignee.trim() || 'Sin asignar').slice(0, LIMITS.ASSIGNEE_MAX),
        scheduledDate: newMaintDate.slice(0, LIMITS.DATE_MAX),
        notes: newMaintNotes.trim().slice(0, LIMITS.DETAILS_MAX),
      };
      setWorkspace((prev) => ({...prev, maintenanceJobs: [...prev.maintenanceJobs, job]}));
    }

    setNewMaintTitle('');
    setNewMaintAsset('');
    setNewMaintAssignee('');
    setNewMaintNotes('');
    setMaintModalOpen(false);
  };

  const handleUpdateMaintStatus = async (id: string, status: MaintenanceStatus) => {
    if (user) {
      await updateMaintenanceStatusRemote(user.uid, id, status);
    } else {
      setWorkspace((prev) => ({
        ...prev,
        maintenanceJobs: prev.maintenanceJobs.map((m) => (m.id === id ? {...m, status} : m)),
      }));
    }
  };

  const handleDeleteMaint = async (id: string) => {
    if (user) {
      await deleteMaintenanceRemote(user.uid, id);
    } else {
      setWorkspace((prev) => ({
        ...prev,
        maintenanceJobs: prev.maintenanceJobs.filter((m) => m.id !== id),
      }));
    }
  };

  const updateHostingerURL = (url: string) => {
    const clean = (url.trim() || 'https://mail.hostinger.com').slice(0, LIMITS.URL_MAX);
    setHostingerMailURL(clean);
    setDraftHostingerURL(clean);
    try {
      localStorage.setItem('organiza_hostinger_mail_url', clean);
    } catch {
      // Ignore storage quota errors
    }
  };

  const openSettingsModal = () => {
    setDraftSettings(workspace.settings);
    setDraftHostingerURL(hostingerMailURL);
    setSettingsOpen(true);
  };

  const persistSettings = async (next: WorkspaceSettings) => {
    const clean: WorkspaceSettings = {
      odooURL: (next.odooURL.trim() || 'https://www.odoo.com').slice(0, LIMITS.URL_MAX),
      teamsURL: (next.teamsURL.trim() || 'https://teams.microsoft.com').slice(0, LIMITS.URL_MAX),
      whatsapp1Label: (next.whatsapp1Label.trim() || 'WhatsApp 1').slice(0, LIMITS.LABEL_MAX),
      whatsapp2Label: (next.whatsapp2Label.trim() || 'WhatsApp 2').slice(0, LIMITS.LABEL_MAX),
      whatsapp3Label: (next.whatsapp3Label.trim() || 'WhatsApp 3').slice(0, LIMITS.LABEL_MAX),
    };
    if (user) {
      await saveSettingsRemote(user.uid, clean);
    } else {
      setWorkspace((prev) => ({...prev, settings: clean}));
    }
  };

  const handleSaveSettings = async (e: React.FormEvent) => {
    e.preventDefault();
    updateHostingerURL(draftHostingerURL);
    await persistSettings(draftSettings);
    setSettingsOpen(false);
  };

  const pendingTaskCount = workspace.tasks.filter((t) => t.status !== 'Completada').length;
  const activeMaintCount = workspace.maintenanceJobs.filter(
    (m) => m.status !== 'Completado',
  ).length;

  if (isMacAuthMode) {
    return (
      <div className="flex min-h-screen items-center justify-center bg-slate-950 p-6 text-slate-100">
        <div className="w-full max-w-md rounded-lg border border-slate-800 bg-slate-900 p-6">
          <h1 className="text-base font-semibold text-slate-100">
            Conectar Organiza en tu Mac
          </h1>
          <p className="mt-1.5 text-xs text-slate-400">
            Inicia sesión con tu cuenta de Google para sincronizar tus tareas, notas, mantenimientos
            y URLs entre tus Macs.
          </p>

          {authError && (
            <p className="mt-3 rounded border border-red-900/60 bg-red-950/40 px-3 py-2 text-xs text-red-300">
              {authError}
            </p>
          )}

          {!user ? (
            <button
              type="button"
              disabled={authBusy}
              onClick={handleSignIn}
              className="mt-5 w-full rounded-md bg-blue-600 px-4 py-2.5 text-xs font-medium text-white hover:bg-blue-500 disabled:opacity-50"
            >
              {authBusy ? 'Conectando...' : 'Iniciar sesión con Google'}
            </button>
          ) : (
            <div className="mt-5 space-y-3">
              <p className="text-xs text-emerald-400">
                Sesión iniciada como {user.email}. Si Organiza no se abrió automáticamente, copia
                este código y pégalo en Configuración → Sincronización en tu Mac.
              </p>
              <button
                type="button"
                onClick={handleCopyMacCode}
                className="inline-flex w-full items-center justify-center gap-2 rounded-md bg-blue-600 px-4 py-2 text-xs font-medium text-white hover:bg-blue-500"
              >
                {copiedCode ? <Check className="h-3.5 w-3.5" /> : <Copy className="h-3.5 w-3.5" />}
                {copiedCode ? 'Código copiado' : 'Copiar código para Mac'}
              </button>
            </div>
          )}
        </div>
      </div>
    );
  }

  const renderTabContent = (tabToRender: TabId) => {
    if (tabToRender === 'tasks') {
      return (
        <div className="mx-auto max-w-5xl p-6">
          <div className="mb-5 flex flex-wrap items-center justify-between gap-4">
            <div className="flex items-center gap-4">
              <h1 className="text-lg font-semibold text-slate-100">Tareas</h1>
              <span className="text-xs text-slate-400 tabular-nums">
                {pendingTaskCount} pendientes
              </span>
            </div>

            <div className="flex flex-wrap items-center gap-3">
              <div className="relative w-52">
                <Search className="pointer-events-none absolute top-1/2 left-3 h-3.5 w-3.5 -translate-y-1/2 text-slate-500" />
                <input
                  type="text"
                  value={taskSearch}
                  onChange={(e) => setTaskSearch(e.target.value)}
                  placeholder="Buscar tareas..."
                  className="w-full rounded-md border border-slate-800 bg-slate-900 py-1.5 pr-3 pl-8 text-xs text-slate-100 placeholder:text-slate-500 focus:border-slate-600 focus:outline-none"
                />
              </div>

              <div className="flex items-center gap-1 rounded-lg border border-slate-800 bg-slate-900 p-1">
                {(['Todas', ...TASK_STATUSES] as const).map((status) => (
                  <button
                    key={status}
                    type="button"
                    onClick={() => setTaskFilter(status)}
                    className={`whitespace-nowrap shrink-0 rounded-md px-2.5 py-1 text-xs font-medium transition-colors ${
                      taskFilter === status
                        ? 'bg-slate-800 text-slate-100'
                        : 'text-slate-400 hover:text-slate-200'
                    }`}
                  >
                    {status}
                  </button>
                ))}
              </div>

              <button
                type="button"
                onClick={() => setTaskModalOpen(true)}
                className="inline-flex items-center gap-1.5 whitespace-nowrap shrink-0 rounded-md bg-blue-600 px-3.5 py-2 text-xs font-medium text-white hover:bg-blue-500"
              >
                <Plus className="h-3.5 w-3.5" />
                Nueva tarea
              </button>
            </div>
          </div>

          {filteredTasks.length === 0 ? (
            <div className="rounded-lg border border-slate-800 bg-slate-900 p-12 text-center">
              <p className="text-sm font-medium text-slate-100">No hay tareas en esta vista</p>
              <p className="mt-1 text-xs text-slate-400">
                Crea una nueva tarea o cambia el filtro de estado.
              </p>
              <button
                type="button"
                onClick={() => setTaskModalOpen(true)}
                className="mt-4 rounded-md bg-blue-600 px-4 py-2 text-xs font-medium text-white hover:bg-blue-500"
              >
                Crear primera tarea
              </button>
            </div>
          ) : (
            <div className="divide-y divide-slate-800 rounded-lg border border-slate-800 bg-slate-900">
              {filteredTasks.map((task) => (
                <div
                  key={task.id}
                  className="flex items-start justify-between gap-4 px-5 py-4 hover:bg-slate-800/40"
                >
                  <div className="flex min-w-0 items-start gap-3">
                    <button
                      type="button"
                      onClick={() => handleToggleTask(task.id)}
                      className="mt-0.5 shrink-0 text-slate-500 hover:text-emerald-400"
                      aria-label={`Marcar ${task.title}`}
                    >
                      {task.status === 'Completada' ? (
                        <CheckCircle2 className="h-5 w-5 text-emerald-400" />
                      ) : (
                        <Circle className="h-5 w-5" />
                      )}
                    </button>

                    <div className="min-w-0">
                      <p
                        className={`text-sm font-medium ${
                          task.status === 'Completada'
                            ? 'text-slate-500 line-through'
                            : 'text-slate-100'
                        }`}
                      >
                        {task.title}
                      </p>
                      {task.details && (
                        <p className="mt-0.5 text-xs text-slate-400">{task.details}</p>
                      )}
                      <div className="mt-1.5 flex flex-wrap items-center gap-2 text-xs text-slate-400 tabular-nums">
                        <span
                          className={
                            task.priority === 'Urgente'
                              ? 'font-medium text-red-400'
                              : task.priority === 'Alta'
                                ? 'font-medium text-amber-400'
                                : ''
                          }
                        >
                          Prioridad {task.priority}
                        </span>
                        <span aria-hidden="true">·</span>
                        <span>{task.status}</span>
                        {task.dueDate && (
                          <>
                            <span aria-hidden="true">·</span>
                            <span>Vence {task.dueDate}</span>
                          </>
                        )}
                      </div>
                    </div>
                  </div>

                  <div className="flex shrink-0 items-center gap-2">
                    <select
                      value={task.status}
                      onChange={(e) =>
                        handleUpdateTaskStatus(task.id, e.target.value as TaskStatus)
                      }
                      aria-label="Cambiar estado de tarea"
                      className="rounded-md border border-slate-700 bg-slate-800 px-2.5 py-1 text-xs text-slate-200 focus:border-slate-500 focus:outline-none"
                    >
                      {TASK_STATUSES.map((s) => (
                        <option key={s} value={s}>
                          {s}
                        </option>
                      ))}
                    </select>
                    <button
                      type="button"
                      onClick={() => handleDeleteTask(task.id)}
                      className="rounded p-1.5 text-slate-500 hover:bg-red-950/60 hover:text-red-400"
                      aria-label="Eliminar tarea"
                    >
                      <Trash2 className="h-4 w-4" />
                    </button>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      );
    }

    if (tabToRender === 'notes') {
      return (
        <div className="flex h-full min-h-[500px]">
          <div className="flex w-64 shrink-0 flex-col border-r border-slate-800 bg-slate-900">
            <div className="flex items-center justify-between border-b border-slate-800 px-3.5 py-2.5">
              <h1 className="text-sm font-semibold text-slate-100">Notas</h1>
              <button
                type="button"
                onClick={handleCreateNote}
                className="inline-flex items-center gap-1 whitespace-nowrap shrink-0 rounded-md bg-blue-600 px-2.5 py-1.5 text-xs font-medium text-white hover:bg-blue-500"
              >
                <Plus className="h-3.5 w-3.5" />
                Nueva
              </button>
            </div>
            <div className="border-b border-slate-800 p-3">
              <div className="relative">
                <Search className="pointer-events-none absolute top-1/2 left-2.5 h-3.5 w-3.5 -translate-y-1/2 text-slate-500" />
                <input
                  type="text"
                  value={noteSearch}
                  onChange={(e) => setNoteSearch(e.target.value)}
                  placeholder="Buscar notas..."
                  className="w-full rounded-md border border-slate-700 bg-slate-950 py-1.5 pr-2.5 pl-8 text-xs text-slate-100 placeholder:text-slate-500 focus:border-slate-500 focus:outline-none"
                />
              </div>
            </div>

            <div className="flex-1 divide-y divide-slate-800/80 overflow-y-auto">
              {filteredNotes.length === 0 ? (
                <div className="p-6 text-center text-xs text-slate-500">Sin notas.</div>
              ) : (
                filteredNotes.map((note) => (
                  <button
                    key={note.id}
                    type="button"
                    onClick={() => setSelectedNoteId(note.id)}
                    className={`w-full px-4 py-3 text-left transition-colors ${
                      selectedNoteId === note.id
                        ? 'bg-slate-800 text-slate-100'
                        : 'hover:bg-slate-800/40'
                    }`}
                  >
                    <div className="flex items-center gap-1.5">
                      {note.isPinned && <Pin className="h-3 w-3 shrink-0 text-amber-400" />}
                      <span className="truncate text-sm font-medium text-slate-100">
                        {note.title || 'Sin título'}
                      </span>
                    </div>
                    <p className="mt-1 line-clamp-2 text-xs text-slate-400">
                      {note.content || 'Nota vacía'}
                    </p>
                  </button>
                ))
              )}
            </div>
          </div>

          <div className="flex flex-1 flex-col bg-slate-950">
            {selectedNote ? (
              <>
                <div className="flex items-center justify-between gap-4 border-b border-slate-800 px-6 py-4">
                  <input
                    type="text"
                    maxLength={LIMITS.TITLE_MAX}
                    value={selectedNote.title}
                    onChange={(e) =>
                      handleUpdateNote(selectedNote.id, {title: e.target.value})
                    }
                    placeholder="Título de la nota"
                    className="w-full bg-transparent text-lg font-semibold text-slate-100 focus:outline-none"
                  />
                  <div className="flex shrink-0 items-center gap-2">
                    <button
                      type="button"
                      onClick={() =>
                        handleUpdateNote(selectedNote.id, {isPinned: !selectedNote.isPinned})
                      }
                      className={`rounded-md p-2 text-xs transition-colors ${
                        selectedNote.isPinned
                          ? 'bg-amber-500/15 text-amber-400'
                          : 'text-slate-400 hover:bg-slate-800 hover:text-slate-200'
                      }`}
                      title={selectedNote.isPinned ? 'Desfijar nota' : 'Fijar nota'}
                    >
                      <Pin className="h-4 w-4" />
                    </button>
                    <button
                      type="button"
                      onClick={() => handleDeleteNote(selectedNote.id)}
                      className="rounded-md p-2 text-slate-400 hover:bg-red-950/60 hover:text-red-400"
                      title="Eliminar nota"
                    >
                      <Trash2 className="h-4 w-4" />
                    </button>
                  </div>
                </div>
                <textarea
                  maxLength={LIMITS.CONTENT_MAX}
                  value={selectedNote.content}
                  onChange={(e) =>
                    handleUpdateNote(selectedNote.id, {content: e.target.value})
                  }
                  placeholder="Escribe aquí tus notas..."
                  className="flex-1 resize-none bg-transparent p-6 text-sm leading-relaxed text-slate-200 placeholder:text-slate-600 focus:outline-none"
                />
              </>
            ) : (
              <div className="flex flex-1 flex-col items-center justify-center p-8 text-center">
                <p className="text-sm font-medium text-slate-100">Selecciona o crea una nota</p>
                <button
                  type="button"
                  onClick={handleCreateNote}
                  className="mt-4 inline-flex items-center gap-1.5 rounded-md bg-blue-600 px-4 py-2 text-xs font-medium text-white hover:bg-blue-500"
                >
                  <Plus className="h-3.5 w-3.5" />
                  Nueva nota
                </button>
              </div>
            )}
          </div>
        </div>
      );
    }

    if (tabToRender === 'maintenance') {
      return (
        <div className="mx-auto max-w-6xl p-6">
          <div className="mb-5 flex flex-wrap items-center justify-between gap-4">
            <div className="flex items-center gap-4">
              <h1 className="text-lg font-semibold text-slate-100">Trabajos de mantenimiento</h1>
              <span className="text-xs text-slate-400 tabular-nums">
                {activeMaintCount} activos
              </span>
            </div>

            <div className="flex flex-wrap items-center gap-3">
              <div className="flex items-center gap-1 rounded-lg border border-slate-800 bg-slate-900 p-1">
                {(['Todos', ...MAINTENANCE_STATUSES] as const).map((status) => (
                  <button
                    key={status}
                    type="button"
                    onClick={() => setMaintFilter(status)}
                    className={`whitespace-nowrap shrink-0 rounded-md px-2.5 py-1 text-xs font-medium transition-colors ${
                      maintFilter === status
                        ? 'bg-slate-800 text-slate-100'
                        : 'text-slate-400 hover:text-slate-200'
                    }`}
                  >
                    {status}
                  </button>
                ))}
              </div>

              <button
                type="button"
                onClick={() => setMaintModalOpen(true)}
                className="inline-flex items-center gap-1.5 whitespace-nowrap shrink-0 rounded-md bg-blue-600 px-3.5 py-2 text-xs font-medium text-white hover:bg-blue-500"
              >
                <Plus className="h-3.5 w-3.5" />
                Registrar trabajo
              </button>
            </div>
          </div>

          {filteredMaintenance.length === 0 ? (
            <div className="rounded-lg border border-slate-800 bg-slate-900 p-12 text-center">
              <p className="text-sm font-medium text-slate-100">
                Sin trabajos de mantenimiento registrados
              </p>
              <p className="mt-1 text-xs text-slate-400">
                Programa trabajos preventivos, correctivos o inspecciones.
              </p>
              <button
                type="button"
                onClick={() => setMaintModalOpen(true)}
                className="mt-4 rounded-md bg-blue-600 px-4 py-2 text-xs font-medium text-white hover:bg-blue-500"
              >
                Registrar primer trabajo
              </button>
            </div>
          ) : (
            <div className="overflow-x-auto rounded-lg border border-slate-800 bg-slate-900">
              <table className="w-full border-collapse text-left text-sm">
                <thead>
                  <tr className="border-b border-slate-800 bg-slate-950/60 text-xs font-medium text-slate-400">
                    <th className="px-4 py-3">Trabajo</th>
                    <th className="px-4 py-3">Equipo / Área</th>
                    <th className="px-4 py-3">Tipo</th>
                    <th className="px-4 py-3">Responsable</th>
                    <th className="px-4 py-3">Fecha</th>
                    <th className="px-4 py-3">Estado</th>
                    <th className="px-4 py-3 text-right">Acción</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-800">
                  {filteredMaintenance.map((job) => (
                    <tr key={job.id} className="hover:bg-slate-800/40">
                      <td className="px-4 py-3">
                        <p className="font-medium text-slate-100">{job.title}</p>
                        {job.notes && (
                          <p className="mt-0.5 text-xs text-slate-400">{job.notes}</p>
                        )}
                      </td>
                      <td className="px-4 py-3 text-xs text-slate-300">{job.assetName}</td>
                      <td className="px-4 py-3 text-xs text-slate-300">{job.type}</td>
                      <td className="px-4 py-3 text-xs text-slate-300">{job.assignee}</td>
                      <td className="px-4 py-3 font-mono text-xs text-slate-400 tabular-nums">
                        {job.scheduledDate}
                      </td>
                      <td className="px-4 py-3">
                        <select
                          value={job.status}
                          onChange={(e) =>
                            handleUpdateMaintStatus(
                              job.id,
                              e.target.value as MaintenanceStatus,
                            )
                          }
                          aria-label="Estado de mantenimiento"
                          className="rounded border border-slate-700 bg-slate-800 px-2 py-1 text-xs font-medium text-slate-200 focus:border-slate-500 focus:outline-none"
                        >
                          {MAINTENANCE_STATUSES.map((s) => (
                            <option key={s} value={s}>
                              {s}
                            </option>
                          ))}
                        </select>
                      </td>
                      <td className="px-4 py-3 text-right">
                        <button
                          type="button"
                          onClick={() => handleDeleteMaint(job.id)}
                          className="rounded p-1.5 text-slate-500 hover:bg-red-950/60 hover:text-red-400"
                          aria-label="Eliminar trabajo"
                        >
                          <Trash2 className="h-4 w-4" />
                        </button>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </div>
      );
    }

    if (tabToRender === 'browser') {
      return (
        <SafariBrowserPreview
          cloudBookmarks={cloudBookmarks}
          hasCloudBookmarksLoaded={hasCloudBookmarksLoaded}
          isSignedIn={Boolean(user)}
          onSyncBookmarks={(next) => {
            if (user) {
              void syncBrowserBookmarksRemote(user.uid, next);
            }
          }}
        />
      );
    }

    if (tabToRender === 'mail') {
      return (
        <MailWorkspace
          gmailAccessToken={gmailAccessToken}
          userEmail={user?.email ?? null}
          hostingerURL={hostingerMailURL}
          onUpdateHostingerURL={updateHostingerURL}
          onConnectGmail={handleSignIn}
          onUnreadCountChange={(count) =>
            setUnreadCounts((prev) => (prev.mail === count ? prev : {...prev, mail: count}))
          }
        />
      );
    }

    return (
      <WebIntegrationPanel
        tab={tabToRender}
        settings={workspace.settings}
        sessionUUID={SESSION_UUIDS[tabToRender]}
        unreadCount={unreadCounts[tabToRender] ?? 0}
        onUpdateSettings={(patch) => {
          void persistSettings({...workspace.settings, ...patch});
        }}
        onSimulateNotification={(title) => void triggerTestNotification(tabToRender, title)}
        onClearUnread={() => setUnreadCounts((prev) => ({...prev, [tabToRender]: 0}))}
      />
    );
  };

  return (
    <div className="flex h-screen w-full flex-col overflow-hidden bg-[#16171a] text-[#f5f5f7]">
      {/* Single-Row Unified Native macOS Dark Top Bar */}
      <header className="flex h-[52px] shrink-0 items-center justify-between gap-3 border-b border-white/[0.08] bg-[#1d1f23]/95 px-4 backdrop-blur-md">
        {/* Left Zone: Brand + Divider + Squircle App Icons */}
        <div className="flex min-w-0 items-center gap-3">
          <div className="flex items-center gap-2 shrink-0">
            <img
              src="/organiza-icon.png"
              alt="Organiza"
              referrerPolicy="no-referrer"
              className="h-6 w-6 shrink-0 rounded-[6px] shadow-sm"
            />
            <div className="flex flex-col leading-none">
              <span className="text-[13.5px] font-semibold tracking-tight text-[#f5f5f7] whitespace-nowrap">
                Organiza
              </span>
              <span className="mt-0.5 font-mono text-[9.5px] font-medium text-[#98989f]">
                v1.1.0
              </span>
            </div>
          </div>

          <span className="h-5 w-px shrink-0 bg-white/[0.08]" aria-hidden="true" />

          <nav
            aria-label="Menú principal"
            className="flex min-w-0 items-center gap-1 overflow-x-auto py-1"
          >
            <TopIconButton
              active={activeTab === 'tasks'}
              onClick={() => setActiveTab('tasks')}
              icon={<TasksAppIcon className="h-[22px] w-[22px]" />}
              label="Tareas"
            />
            <TopIconButton
              active={activeTab === 'notes'}
              onClick={() => setActiveTab('notes')}
              icon={<NotesAppIcon className="h-[22px] w-[22px]" />}
              label="Notas"
            />
            <TopIconButton
              active={activeTab === 'maintenance'}
              onClick={() => setActiveTab('maintenance')}
              icon={<MaintenanceAppIcon className="h-[22px] w-[22px]" />}
              label="Mantenimiento"
            />

            <span className="mx-1 h-4 w-px shrink-0 bg-white/[0.08]" aria-hidden="true" />

            <TopIconButton
              active={activeTab === 'browser'}
              onClick={() => setActiveTab('browser')}
              icon={<SafariAppIcon className="h-[22px] w-[22px]" />}
              label="Navegador"
            />
            <TopIconButton
              active={activeTab === 'mail'}
              onClick={() => setActiveTab('mail')}
              icon={<MailAppIcon className="h-[22px] w-[22px]" />}
              label="Correo (5 cuentas)"
              unreadCount={unreadCounts.mail ?? 0}
            />
            <TopIconButton
              active={activeTab === 'odoo'}
              onClick={() => setActiveTab('odoo')}
              icon={<OdooLogoIcon className="h-[22px] w-[22px]" />}
              label="Odoo"
            />
            <TopIconButton
              active={activeTab === 'teams'}
              onClick={() => setActiveTab('teams')}
              icon={<TeamsLogoIcon className="h-[22px] w-[22px]" />}
              label="Teams"
              unreadCount={unreadCounts.teams ?? 0}
            />

            <span className="mx-1 h-4 w-px shrink-0 bg-white/[0.08]" aria-hidden="true" />

            <TopIconButton
              active={activeTab === 'whatsapp1'}
              onClick={() => setActiveTab('whatsapp1')}
              icon={<WhatsAppAppIcon className="h-[22px] w-[22px]" />}
              label={workspace.settings.whatsapp1Label}
              unreadCount={unreadCounts.whatsapp1 ?? 0}
            />
            <TopIconButton
              active={activeTab === 'whatsapp2'}
              onClick={() => setActiveTab('whatsapp2')}
              icon={<WhatsAppAppIcon className="h-[22px] w-[22px]" />}
              label={workspace.settings.whatsapp2Label}
              unreadCount={unreadCounts.whatsapp2 ?? 0}
            />
            <TopIconButton
              active={activeTab === 'whatsapp3'}
              onClick={() => setActiveTab('whatsapp3')}
              icon={<WhatsAppAppIcon className="h-[22px] w-[22px]" />}
              label={workspace.settings.whatsapp3Label}
              unreadCount={unreadCounts.whatsapp3 ?? 0}
            />
          </nav>
        </div>

        {/* Center Zone: Compact Always-Active YouTube Music Mini Player */}
        <div className="flex shrink-0 items-center justify-center">
          <YouTubeMusicMiniPlayer />
        </div>

        {/* Right Zone: Utilities + Sync + Settings */}
        <div className="flex shrink-0 items-center gap-1">
          <TopUtilityButton
            active={dualMonitorMode}
            indicatorColor="#0A84FF"
            onClick={() => setDualMonitorMode((v) => !v)}
            icon={<DualMonitorAppIcon active={dualMonitorMode} className="h-[22px] w-[22px]" />}
            label={dualMonitorMode ? 'Cerrar vista dividida' : 'Extender a 2 monitores (Vista dividida)'}
          />

          <TopUtilityButton
            active={calculatorOpen}
            indicatorColor="#FF9F0A"
            onClick={() => setCalculatorOpen((v) => !v)}
            icon={<CalculatorAppIcon active={calculatorOpen} className="h-[22px] w-[22px]" />}
            label="Calculadora"
          />

          <TopUtilityButton
            active={false}
            disabled={authBusy}
            onClick={() => {
              if (user) {
                void handleCopyMacCode();
              } else {
                void handleSignIn();
              }
            }}
            icon={<CloudSyncAppIcon connected={!!user} className="h-[22px] w-[22px]" />}
            label={
              user
                ? `Conectado (${user.email}) · Clic para copiar código para Mac`
                : authBusy
                  ? 'Conectando Google...'
                  : 'Conectar Google para sincronizar entre tus Macs'
            }
          />

          <TopUtilityButton
            active={settingsOpen}
            indicatorColor="#0A84FF"
            onClick={openSettingsModal}
            icon={<SettingsAppIcon active={settingsOpen} className="h-[22px] w-[22px]" />}
            label={user ? `Configuración · Sincronizado (${user.email})` : 'Configuración y Firebase'}
          />

          <button
            type="button"
            onClick={() => setCodemagicOpen(true)}
            className="ml-1 hidden h-[30px] items-center whitespace-nowrap rounded-lg border border-white/[0.1] bg-white/[0.05] px-2.5 text-[11px] font-medium text-[#f5f5f7]/80 transition-colors hover:bg-white/[0.1] hover:text-white xl:inline-flex"
            title="Instrucciones para compilar .dmg en Codemagic"
          >
            .dmg
          </button>
        </div>
      </header>

      {/* Main Content + Optional Monitor 2 Split */}
      <div className="flex min-h-0 flex-1 overflow-hidden">
        <div
          className={`grid min-w-0 flex-1 ${
            dualMonitorMode ? 'grid-cols-1 lg:grid-cols-2 lg:divide-x lg:divide-slate-800' : 'grid-cols-1'
          }`}
        >
          <main className="flex min-h-0 flex-col overflow-y-auto bg-[#16171a]">
            {renderTabContent(activeTab)}
          </main>

          {dualMonitorMode && (
            <section
              aria-label="Segunda vista"
              className="flex min-h-0 flex-col overflow-hidden bg-[#16171a]"
            >
              <div className="flex shrink-0 items-center justify-between gap-2 border-b border-white/[0.08] bg-[#1d1f23]/95 px-4 py-2 backdrop-blur-md">
                <div className="flex items-center gap-1.5 shrink-0">
                  <img
                    src="/organiza-icon.png"
                    alt="Organiza"
                    referrerPolicy="no-referrer"
                    className="h-4 w-4 shrink-0 rounded-[4px]"
                  />
                  <span className="text-xs font-semibold tracking-tight text-[#f5f5f7] whitespace-nowrap">
                    Organiza
                  </span>
                </div>
                <div className="flex items-center gap-1 overflow-x-auto">
                  <TopIconButton
                    active={secondaryTab === 'tasks'}
                    onClick={() => setSecondaryTab('tasks')}
                    icon={<TasksAppIcon className="h-[19px] w-[19px]" />}
                    label="Tareas"
                  />
                  <TopIconButton
                    active={secondaryTab === 'notes'}
                    onClick={() => setSecondaryTab('notes')}
                    icon={<NotesAppIcon className="h-[19px] w-[19px]" />}
                    label="Notas"
                  />
                  <TopIconButton
                    active={secondaryTab === 'maintenance'}
                    onClick={() => setSecondaryTab('maintenance')}
                    icon={<MaintenanceAppIcon className="h-[19px] w-[19px]" />}
                    label="Mantenimiento"
                  />
                  <TopIconButton
                    active={secondaryTab === 'browser'}
                    onClick={() => setSecondaryTab('browser')}
                    icon={<SafariAppIcon className="h-[19px] w-[19px]" />}
                    label="Navegador"
                  />
                  <TopIconButton
                    active={secondaryTab === 'mail'}
                    onClick={() => setSecondaryTab('mail')}
                    icon={<MailAppIcon className="h-[19px] w-[19px]" />}
                    label="Correo"
                    unreadCount={unreadCounts.mail ?? 0}
                  />
                  <TopIconButton
                    active={secondaryTab === 'odoo'}
                    onClick={() => setSecondaryTab('odoo')}
                    icon={<OdooLogoIcon className="h-[19px] w-[19px]" />}
                    label="Odoo"
                  />
                  <TopIconButton
                    active={secondaryTab === 'teams'}
                    onClick={() => setSecondaryTab('teams')}
                    icon={<TeamsLogoIcon className="h-[19px] w-[19px]" />}
                    label="Teams"
                    unreadCount={unreadCounts.teams ?? 0}
                  />
                  <TopIconButton
                    active={secondaryTab === 'whatsapp1'}
                    onClick={() => setSecondaryTab('whatsapp1')}
                    icon={<WhatsAppAppIcon className="h-[19px] w-[19px]" />}
                    label={workspace.settings.whatsapp1Label}
                    unreadCount={unreadCounts.whatsapp1 ?? 0}
                  />
                  <TopIconButton
                    active={secondaryTab === 'whatsapp2'}
                    onClick={() => setSecondaryTab('whatsapp2')}
                    icon={<WhatsAppAppIcon className="h-[19px] w-[19px]" />}
                    label={workspace.settings.whatsapp2Label}
                    unreadCount={unreadCounts.whatsapp2 ?? 0}
                  />
                  <TopIconButton
                    active={secondaryTab === 'whatsapp3'}
                    onClick={() => setSecondaryTab('whatsapp3')}
                    icon={<WhatsAppAppIcon className="h-[19px] w-[19px]" />}
                    label={workspace.settings.whatsapp3Label}
                    unreadCount={unreadCounts.whatsapp3 ?? 0}
                  />
                </div>
              </div>
              <div className="min-h-0 flex-1 overflow-y-auto">
                {renderTabContent(secondaryTab)}
              </div>
            </section>
          )}
        </div>
      </div>

      <CalculatorPanel isOpen={calculatorOpen} onClose={() => setCalculatorOpen(false)} />

      {/* Modal Nueva Tarea */}
      {taskModalOpen && (
        <div className="fixed inset-0 z-40 flex items-center justify-center bg-black/70 p-4 backdrop-blur-xs">
          <form
            onSubmit={handleAddTask}
            className="w-full max-w-md rounded-lg border border-slate-800 bg-slate-900 p-6 shadow-2xl"
          >
            <div className="mb-4 flex items-center justify-between">
              <h3 className="text-base font-semibold text-slate-100">Nueva tarea</h3>
              <button
                type="button"
                onClick={() => setTaskModalOpen(false)}
                className="rounded p-1 text-slate-400 hover:text-slate-100"
              >
                <X className="h-4 w-4" />
              </button>
            </div>
            <div className="space-y-4">
              <div>
                <label className="mb-1 block text-xs font-medium text-slate-300">Título</label>
                <input
                  type="text"
                  required
                  maxLength={LIMITS.TITLE_MAX}
                  value={newTaskTitle}
                  onChange={(e) => setNewTaskTitle(e.target.value)}
                  placeholder="Ej. Aprobar factura en Odoo"
                  className="w-full rounded-md border border-slate-700 bg-slate-950 px-3 py-2 text-sm text-slate-100 placeholder:text-slate-500 focus:border-slate-500 focus:outline-none"
                />
              </div>
              <div>
                <label className="mb-1 block text-xs font-medium text-slate-300">Detalles</label>
                <textarea
                  rows={3}
                  maxLength={LIMITS.DETAILS_MAX}
                  value={newTaskDetails}
                  onChange={(e) => setNewTaskDetails(e.target.value)}
                  className="w-full rounded-md border border-slate-700 bg-slate-950 px-3 py-2 text-sm text-slate-100 focus:border-slate-500 focus:outline-none"
                />
              </div>
              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="mb-1 block text-xs font-medium text-slate-300">Prioridad</label>
                  <select
                    value={newTaskPriority}
                    onChange={(e) => setNewTaskPriority(e.target.value as TaskPriority)}
                    className="w-full rounded-md border border-slate-700 bg-slate-950 px-3 py-2 text-sm text-slate-100 focus:border-slate-500 focus:outline-none"
                  >
                    {TASK_PRIORITIES.map((p) => (
                      <option key={p} value={p}>
                        {p}
                      </option>
                    ))}
                  </select>
                </div>
                <div>
                  <label className="mb-1 block text-xs font-medium text-slate-300">Fecha límite</label>
                  <input
                    type="date"
                    value={newTaskDueDate}
                    onChange={(e) => setNewTaskDueDate(e.target.value)}
                    className="w-full rounded-md border border-slate-700 bg-slate-950 px-3 py-2 text-sm text-slate-100 focus:border-slate-500 focus:outline-none"
                  />
                </div>
              </div>
            </div>
            <div className="mt-6 flex justify-end gap-2">
              <button
                type="button"
                onClick={() => setTaskModalOpen(false)}
                className="rounded-md border border-slate-700 px-4 py-2 text-xs font-medium text-slate-300 hover:bg-slate-800"
              >
                Cancelar
              </button>
              <button
                type="submit"
                className="rounded-md bg-blue-600 px-4 py-2 text-xs font-medium text-white hover:bg-blue-500"
              >
                Guardar tarea
              </button>
            </div>
          </form>
        </div>
      )}

      {/* Modal Nuevo Trabajo de Mantenimiento */}
      {maintModalOpen && (
        <div className="fixed inset-0 z-40 flex items-center justify-center bg-black/70 p-4 backdrop-blur-xs">
          <form
            onSubmit={handleAddMaintenance}
            className="w-full max-w-lg rounded-lg border border-slate-800 bg-slate-900 p-6 shadow-2xl"
          >
            <div className="mb-4 flex items-center justify-between">
              <h3 className="text-base font-semibold text-slate-100">
                Registrar trabajo de mantenimiento
              </h3>
              <button
                type="button"
                onClick={() => setMaintModalOpen(false)}
                className="rounded p-1 text-slate-400 hover:text-slate-100"
              >
                <X className="h-4 w-4" />
              </button>
            </div>
            <div className="space-y-4">
              <div>
                <label className="mb-1 block text-xs font-medium text-slate-300">
                  Título del trabajo
                </label>
                <input
                  type="text"
                  required
                  maxLength={LIMITS.TITLE_MAX}
                  value={newMaintTitle}
                  onChange={(e) => setNewMaintTitle(e.target.value)}
                  placeholder="Ej. Mantenimiento preventivo compresor"
                  className="w-full rounded-md border border-slate-700 bg-slate-950 px-3 py-2 text-sm text-slate-100 placeholder:text-slate-500 focus:border-slate-500 focus:outline-none"
                />
              </div>
              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="mb-1 block text-xs font-medium text-slate-300">
                    Equipo o área
                  </label>
                  <input
                    type="text"
                    maxLength={LIMITS.ASSET_MAX}
                    value={newMaintAsset}
                    onChange={(e) => setNewMaintAsset(e.target.value)}
                    placeholder="Ej. HVAC-01"
                    className="w-full rounded-md border border-slate-700 bg-slate-950 px-3 py-2 text-sm text-slate-100 placeholder:text-slate-500 focus:border-slate-500 focus:outline-none"
                  />
                </div>
                <div>
                  <label className="mb-1 block text-xs font-medium text-slate-300">Tipo</label>
                  <select
                    value={newMaintType}
                    onChange={(e) => setNewMaintType(e.target.value as MaintenanceType)}
                    className="w-full rounded-md border border-slate-700 bg-slate-950 px-3 py-2 text-sm text-slate-100 focus:border-slate-500 focus:outline-none"
                  >
                    {MAINTENANCE_TYPES.map((t) => (
                      <option key={t} value={t}>
                        {t}
                      </option>
                    ))}
                  </select>
                </div>
              </div>
              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="mb-1 block text-xs font-medium text-slate-300">
                    Responsable
                  </label>
                  <input
                    type="text"
                    maxLength={LIMITS.ASSIGNEE_MAX}
                    value={newMaintAssignee}
                    onChange={(e) => setNewMaintAssignee(e.target.value)}
                    placeholder="Ej. Técnico asignado"
                    className="w-full rounded-md border border-slate-700 bg-slate-950 px-3 py-2 text-sm text-slate-100 placeholder:text-slate-500 focus:border-slate-500 focus:outline-none"
                  />
                </div>
                <div>
                  <label className="mb-1 block text-xs font-medium text-slate-300">
                    Fecha programada
                  </label>
                  <input
                    type="date"
                    value={newMaintDate}
                    onChange={(e) => setNewMaintDate(e.target.value)}
                    className="w-full rounded-md border border-slate-700 bg-slate-950 px-3 py-2 text-sm text-slate-100 focus:border-slate-500 focus:outline-none"
                  />
                </div>
              </div>
              <div>
                <label className="mb-1 block text-xs font-medium text-slate-300">
                  Notas técnicas
                </label>
                <textarea
                  rows={3}
                  maxLength={LIMITS.DETAILS_MAX}
                  value={newMaintNotes}
                  onChange={(e) => setNewMaintNotes(e.target.value)}
                  className="w-full rounded-md border border-slate-700 bg-slate-950 px-3 py-2 text-sm text-slate-100 focus:border-slate-500 focus:outline-none"
                />
              </div>
            </div>
            <div className="mt-6 flex justify-end gap-2">
              <button
                type="button"
                onClick={() => setMaintModalOpen(false)}
                className="rounded-md border border-slate-700 px-4 py-2 text-xs font-medium text-slate-300 hover:bg-slate-800"
              >
                Cancelar
              </button>
              <button
                type="submit"
                className="rounded-md bg-blue-600 px-4 py-2 text-xs font-medium text-white hover:bg-blue-500"
              >
                Guardar trabajo
              </button>
            </div>
          </form>
        </div>
      )}

      {/* Modal Configuración + Firebase Sync */}
      {settingsOpen && (
        <div className="fixed inset-0 z-40 flex items-center justify-center bg-black/70 p-4 backdrop-blur-xs">
          <form
            onSubmit={handleSaveSettings}
            className="w-full max-w-lg rounded-lg border border-slate-800 bg-slate-900 p-6 shadow-2xl"
          >
            <div className="mb-4 flex items-center justify-between">
              <h3 className="text-base font-semibold text-slate-100">
                Configuración y sincronización
              </h3>
              <button
                type="button"
                onClick={() => setSettingsOpen(false)}
                className="rounded p-1 text-slate-400 hover:text-slate-100"
              >
                <X className="h-4 w-4" />
              </button>
            </div>

            <div className="space-y-4">
              <div className="rounded-md border border-slate-800 bg-slate-950 p-4">
                <div className="flex items-center justify-between gap-3">
                  <div>
                    <p className="text-xs font-medium text-slate-200">
                      Sincronización Firebase (2 Macs + Web)
                    </p>
                    <p className="mt-0.5 text-xs text-slate-400">
                      {user
                        ? `Conectado como ${user.email}`
                        : 'Inicia sesión con Google para sincronizar tus datos'}
                    </p>
                  </div>
                  {user ? (
                    <button
                      type="button"
                      onClick={handleSignOut}
                      className="inline-flex items-center gap-1.5 rounded-md border border-slate-700 px-2.5 py-1.5 text-xs text-slate-300 hover:bg-slate-800"
                    >
                      <LogOut className="h-3.5 w-3.5" />
                      Salir
                    </button>
                  ) : (
                    <button
                      type="button"
                      disabled={authBusy}
                      onClick={handleSignIn}
                      className="whitespace-nowrap shrink-0 rounded-md bg-blue-600 px-3 py-1.5 text-xs font-medium text-white hover:bg-blue-500"
                    >
                      Conectar Google
                    </button>
                  )}
                </div>

                {authError && <p className="mt-2 text-xs text-red-400">{authError}</p>}

                {user && (
                  <div className="mt-3 flex items-center justify-between border-t border-slate-800 pt-3">
                    <span className="text-xs text-slate-400">
                      Enlazar otro Mac manualmente
                    </span>
                    <button
                      type="button"
                      onClick={handleCopyMacCode}
                      className="inline-flex items-center gap-1.5 rounded-md border border-slate-700 bg-slate-900 px-2.5 py-1 text-xs font-medium text-slate-200 hover:bg-slate-800"
                    >
                      {copiedCode ? (
                        <Check className="h-3.5 w-3.5 text-emerald-400" />
                      ) : (
                        <Copy className="h-3.5 w-3.5" />
                      )}
                      {copiedCode ? 'Copiado' : 'Copiar código para Mac'}
                    </button>
                  </div>
                )}
              </div>

              <div>
                <label className="mb-1 block text-xs font-medium text-slate-300">URL de Odoo</label>
                <input
                  type="text"
                  maxLength={LIMITS.URL_MAX}
                  value={draftSettings.odooURL}
                  onChange={(e) =>
                    setDraftSettings((s) => ({...s, odooURL: e.target.value}))
                  }
                  className="w-full rounded-md border border-slate-700 bg-slate-950 px-3 py-2 font-mono text-xs text-slate-100 focus:border-slate-500 focus:outline-none"
                />
              </div>
              <div>
                <label className="mb-1 block text-xs font-medium text-slate-300">
                  URL de Microsoft Teams
                </label>
                <input
                  type="text"
                  maxLength={LIMITS.URL_MAX}
                  value={draftSettings.teamsURL}
                  onChange={(e) =>
                    setDraftSettings((s) => ({...s, teamsURL: e.target.value}))
                  }
                  className="w-full rounded-md border border-slate-700 bg-slate-950 px-3 py-2 font-mono text-xs text-slate-100 focus:border-slate-500 focus:outline-none"
                />
              </div>
              <div>
                <label className="mb-1 block text-xs font-medium text-slate-300">
                  URL de Correo Hostinger
                </label>
                <input
                  type="text"
                  maxLength={LIMITS.URL_MAX}
                  value={draftHostingerURL}
                  onChange={(e) => setDraftHostingerURL(e.target.value)}
                  className="w-full rounded-md border border-slate-700 bg-slate-950 px-3 py-2 font-mono text-xs text-slate-100 focus:border-slate-500 focus:outline-none"
                />
              </div>
              <div className="grid grid-cols-3 gap-2">
                <div>
                  <label className="mb-1 block text-xs font-medium text-slate-300">WhatsApp 1</label>
                  <input
                    type="text"
                    maxLength={LIMITS.LABEL_MAX}
                    value={draftSettings.whatsapp1Label}
                    onChange={(e) =>
                      setDraftSettings((s) => ({...s, whatsapp1Label: e.target.value}))
                    }
                    className="w-full rounded-md border border-slate-700 bg-slate-950 px-2.5 py-1.5 text-xs text-slate-100 focus:border-slate-500 focus:outline-none"
                  />
                </div>
                <div>
                  <label className="mb-1 block text-xs font-medium text-slate-300">WhatsApp 2</label>
                  <input
                    type="text"
                    maxLength={LIMITS.LABEL_MAX}
                    value={draftSettings.whatsapp2Label}
                    onChange={(e) =>
                      setDraftSettings((s) => ({...s, whatsapp2Label: e.target.value}))
                    }
                    className="w-full rounded-md border border-slate-700 bg-slate-950 px-2.5 py-1.5 text-xs text-slate-100 focus:border-slate-500 focus:outline-none"
                  />
                </div>
                <div>
                  <label className="mb-1 block text-xs font-medium text-slate-300">WhatsApp 3</label>
                  <input
                    type="text"
                    maxLength={LIMITS.LABEL_MAX}
                    value={draftSettings.whatsapp3Label}
                    onChange={(e) =>
                      setDraftSettings((s) => ({...s, whatsapp3Label: e.target.value}))
                    }
                    className="w-full rounded-md border border-slate-700 bg-slate-950 px-2.5 py-1.5 text-xs text-slate-100 focus:border-slate-500 focus:outline-none"
                  />
                </div>
              </div>
            </div>
            <div className="mt-6 flex justify-end gap-2">
              <button
                type="button"
                onClick={() => setSettingsOpen(false)}
                className="rounded-md border border-slate-700 px-4 py-2 text-xs font-medium text-slate-300 hover:bg-slate-800"
              >
                Cancelar
              </button>
              <button
                type="submit"
                className="rounded-md bg-blue-600 px-4 py-2 text-xs font-medium text-white hover:bg-blue-500"
              >
                Guardar
              </button>
            </div>
          </form>
        </div>
      )}

      <CodemagicModal isOpen={codemagicOpen} onClose={() => setCodemagicOpen(false)} />

      {/* Modal Código de Enlace para Mac */}
      {macCodeModalOpen && user && (
        <div
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4 backdrop-blur-xs"
          role="dialog"
          aria-modal="true"
          aria-labelledby="mac-sync-code-title"
        >
          <div className="w-full max-w-lg rounded-lg border border-slate-800 bg-slate-900 p-6 text-slate-100 shadow-2xl">
            <div className="mb-3 flex items-center justify-between">
              <h3 id="mac-sync-code-title" className="text-base font-semibold text-slate-100">
                Código de enlace para tus Macs
              </h3>
              <button
                type="button"
                onClick={() => setMacCodeModalOpen(false)}
                className="rounded p-1 text-slate-400 hover:text-slate-100"
              >
                <X className="h-4 w-4" />
              </button>
            </div>
            <p className="mb-3 text-xs text-slate-400">
              Copia este código y pégalo en tu Mac en{' '}
              <strong className="text-slate-200">Configuración (⚙️) → Pegar código de enlace JSON → Enlazar</strong>.
            </p>
            <textarea
              ref={macCodeTextareaRef}
              readOnly
              rows={4}
              value={buildMacSyncPayload(user)}
              onFocus={(e) => e.currentTarget.select()}
              className="w-full rounded-md border border-slate-700 bg-slate-950 p-3 font-mono text-xs text-slate-200 focus:border-blue-500 focus:outline-none"
            />
            <div className="mt-4 flex justify-end gap-2">
              <button
                type="button"
                onClick={() => setMacCodeModalOpen(false)}
                className="rounded-md border border-slate-700 px-4 py-2 text-xs font-medium text-slate-300 hover:bg-slate-800"
              >
                Cerrar
              </button>
              <button
                type="button"
                onClick={() => {
                  if (macCodeTextareaRef.current) {
                    macCodeTextareaRef.current.select();
                  }
                  void handleCopyMacCode();
                }}
                className="inline-flex items-center gap-1.5 rounded-md bg-blue-600 px-4 py-2 text-xs font-medium text-white hover:bg-blue-500"
              >
                {copiedCode ? <Check className="h-3.5 w-3.5" /> : <Copy className="h-3.5 w-3.5" />}
                {copiedCode ? 'Copiado al portapapeles' : 'Copiar código'}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}

interface TopIconButtonProps {
  active: boolean;
  onClick: () => void;
  icon: React.ReactNode;
  label: string;
  unreadCount?: number;
}

function TopIconButton({
  active,
  onClick,
  icon,
  label,
  unreadCount = 0,
}: TopIconButtonProps) {
  return (
    <button
      type="button"
      onClick={onClick}
      title={label}
      aria-label={label}
      className={`relative flex h-9 w-9 shrink-0 items-center justify-center rounded-[9px] transition-all ${
        active
          ? 'bg-white/[0.12] shadow-inner'
          : 'hover:bg-white/[0.06]'
      }`}
    >
      <span className={`transition-transform duration-150 ${active ? 'scale-[1.03]' : 'opacity-90 hover:opacity-100'}`}>
        {icon}
      </span>
      {active && (
        <span
          aria-hidden="true"
          className="pointer-events-none absolute bottom-[2px] left-1/2 h-[2px] w-3.5 -translate-x-1/2 rounded-full bg-[#0A84FF]"
        />
      )}
      {unreadCount > 0 && (
        <span className="pointer-events-none absolute -top-1 -right-1 flex h-4 min-w-[16px] items-center justify-center rounded-full bg-[#ff3b30] px-1 text-[9.5px] font-bold text-white tabular-nums shadow-xs">
          {unreadCount > 99 ? '99+' : unreadCount}
        </span>
      )}
    </button>
  );
}

interface TopUtilityButtonProps {
  active: boolean;
  indicatorColor?: string;
  disabled?: boolean;
  onClick: () => void;
  icon: React.ReactNode;
  label: string;
}

function TopUtilityButton({
  active,
  indicatorColor = '#0A84FF',
  disabled = false,
  onClick,
  icon,
  label,
}: TopUtilityButtonProps) {
  return (
    <button
      type="button"
      disabled={disabled}
      onClick={onClick}
      title={label}
      aria-label={label}
      className={`relative flex h-9 w-9 shrink-0 items-center justify-center rounded-[9px] transition-all disabled:opacity-50 ${
        active
          ? 'bg-white/[0.13] ring-1 ring-white/[0.16] shadow-inner'
          : 'hover:bg-white/[0.06]'
      }`}
    >
      <span className={`transition-transform duration-150 ${active ? 'scale-[1.03]' : 'opacity-95 hover:opacity-100'}`}>
        {icon}
      </span>
      {active && (
        <span
          aria-hidden="true"
          className="pointer-events-none absolute bottom-[2px] left-1/2 h-[2px] w-3.5 -translate-x-1/2 rounded-full"
          style={{backgroundColor: indicatorColor}}
        />
      )}
    </button>
  );
}

interface WebIntegrationPanelProps {
  tab: 'odoo' | 'teams' | 'whatsapp1' | 'whatsapp2' | 'whatsapp3';
  settings: WorkspaceSettings;
  sessionUUID: string;
  unreadCount: number;
  onUpdateSettings: (patch: Partial<WorkspaceSettings>) => void;
  onSimulateNotification: (title: string) => void;
  onClearUnread: () => void;
}

function WebIntegrationPanel({
  tab,
  settings,
  sessionUUID,
  unreadCount,
  onUpdateSettings,
  onSimulateNotification,
  onClearUnread,
}: WebIntegrationPanelProps) {
  const isWhatsApp = tab === 'whatsapp1' || tab === 'whatsapp2' || tab === 'whatsapp3';
  const supportsNotifications = isWhatsApp || tab === 'teams';

  const currentURL =
    tab === 'odoo'
      ? settings.odooURL
      : tab === 'teams'
        ? settings.teamsURL
        : 'https://web.whatsapp.com';

  const [urlInput, setUrlInput] = useState(currentURL);

  useEffect(() => {
    setUrlInput(currentURL);
  }, [currentURL, tab]);

  const title =
    tab === 'odoo'
      ? 'Odoo'
      : tab === 'teams'
        ? 'Microsoft Teams'
        : tab === 'whatsapp1'
          ? settings.whatsapp1Label
          : tab === 'whatsapp2'
            ? settings.whatsapp2Label
            : settings.whatsapp3Label;

  return (
    <div className="mx-auto max-w-3xl p-8">
      <div className="rounded-lg border border-slate-800 bg-slate-900 p-6">
        <div className="flex flex-wrap items-start justify-between gap-4 border-b border-slate-800 pb-5">
          <div>
            <h2 className="text-lg font-semibold text-slate-100">{title}</h2>
            <p className="mt-1 text-xs text-slate-400">
              Sesión aislada en macOS con WKWebsiteDataStore · ID {sessionUUID}
            </p>
          </div>
          <a
            href={currentURL}
            target="_blank"
            rel="noopener noreferrer"
            className="inline-flex items-center gap-1.5 whitespace-nowrap shrink-0 rounded-md border border-slate-700 bg-slate-800 px-3 py-1.5 text-xs font-medium text-slate-200 hover:bg-slate-700"
          >
            Abrir en navegador externo
            <ExternalLink className="h-3.5 w-3.5" />
          </a>
        </div>

        <div className="mt-5 space-y-4 text-sm text-slate-300">
          <p>
            {isWhatsApp
              ? 'En la aplicación nativa de macOS (/macos), WhatsApp Web carga directamente dentro de su WKWebView aislado, detecta automáticamente los mensajes no leídos para el globo rojo y envía notificaciones nativas de macOS.'
              : 'En la aplicación nativa de macOS (/macos), Odoo y Microsoft Teams cargan directamente dentro de WKWebView con cookies persistentes, permisos de cámara/micrófono y notificaciones nativas de macOS.'}
          </p>

          {supportsNotifications && (
            <div className="flex flex-wrap items-center justify-between gap-3 rounded-md border border-slate-800 bg-slate-950 p-3.5">
              <span className="text-xs text-slate-300 tabular-nums">
                Globos sin leer en esta pestaña: <strong>{unreadCount}</strong>
              </span>
              <div className="flex items-center gap-2">
                <button
                  type="button"
                  onClick={() => onSimulateNotification(title)}
                  className="inline-flex items-center gap-1.5 rounded-md border border-slate-700 bg-slate-800 px-2.5 py-1.5 text-xs font-medium text-slate-200 hover:bg-slate-700"
                >
                  <Bell className="h-3.5 w-3.5 text-amber-400" />
                  Probar notificación
                </button>
                {unreadCount > 0 && (
                  <button
                    type="button"
                    onClick={onClearUnread}
                    className="rounded-md border border-slate-700 px-2.5 py-1.5 text-xs text-slate-300 hover:bg-slate-800"
                  >
                    Marcar leído
                  </button>
                )}
              </div>
            </div>
          )}

          {(tab === 'odoo' || tab === 'teams') && (
            <div className="pt-2">
              <label className="mb-1.5 block text-xs font-medium text-slate-300">
                URL configurada
              </label>
              <div className="flex gap-2">
                <input
                  type="text"
                  maxLength={LIMITS.URL_MAX}
                  value={urlInput}
                  onChange={(e) => setUrlInput(e.target.value)}
                  className="flex-1 rounded-md border border-slate-700 bg-slate-950 px-3 py-2 font-mono text-xs text-slate-100 focus:border-slate-500 focus:outline-none"
                />
                <button
                  type="button"
                  onClick={() =>
                    onUpdateSettings(tab === 'odoo' ? {odooURL: urlInput} : {teamsURL: urlInput})
                  }
                  className="whitespace-nowrap shrink-0 rounded-md bg-blue-600 px-4 py-2 text-xs font-medium text-white hover:bg-blue-500"
                >
                  Guardar URL
                </button>
              </div>
            </div>
          )}

          {isWhatsApp && (
            <div className="pt-2">
              <label className="mb-1.5 block text-xs font-medium text-slate-300">
                Nombre o etiqueta (tooltip)
              </label>
              <input
                type="text"
                maxLength={LIMITS.LABEL_MAX}
                value={
                  tab === 'whatsapp1'
                    ? settings.whatsapp1Label
                    : tab === 'whatsapp2'
                      ? settings.whatsapp2Label
                      : settings.whatsapp3Label
                }
                onChange={(e) => {
                  const val = e.target.value;
                  if (tab === 'whatsapp1') onUpdateSettings({whatsapp1Label: val});
                  if (tab === 'whatsapp2') onUpdateSettings({whatsapp2Label: val});
                  if (tab === 'whatsapp3') onUpdateSettings({whatsapp3Label: val});
                }}
                className="w-full rounded-md border border-slate-700 bg-slate-950 px-3 py-2 text-sm text-slate-100 focus:border-slate-500 focus:outline-none"
              />
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
