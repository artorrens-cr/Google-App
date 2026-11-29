import {User} from 'firebase/auth';
import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  onSnapshot,
  query,
  serverTimestamp,
  setDoc,
  Timestamp,
  Unsubscribe,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';
import {db, handleFirestoreError, OperationType} from './firebase';
import {
  BrowserBookmarkItem,
  MaintenanceJob,
  MaintenanceStatus,
  MaintenanceType,
  NoteItem,
  TaskItem,
  TaskPriority,
  TaskStatus,
  WorkspaceSettings,
} from './types';

// Blueprint-synchronized bounds (firebase-blueprint.json)
export const LIMITS = {
  DISPLAY_NAME_MAX: 120,
  URL_MAX: 500,
  BROWSER_URL_MAX: 2000,
  PARENT_ID_MAX: 128,
  LABEL_MAX: 60,
  TITLE_MAX: 200,
  DETAILS_MAX: 2000,
  CONTENT_MAX: 50000,
  ASSET_MAX: 160,
  ASSIGNEE_MAX: 120,
  DATE_MAX: 32,
} as const;

function clamp(value: string, max: number): string {
  return value.slice(0, max);
}

function toIsoString(ts: unknown): string {
  if (ts instanceof Timestamp) {
    return ts.toDate().toISOString();
  }
  return new Date().toISOString();
}

export async function ensureUserBootstrap(
  user: User,
  fallbackSettings: WorkspaceSettings,
): Promise<void> {
  const userPath = `users/${user.uid}`;
  const settingsPath = `users/${user.uid}/settings/workspace`;

  try {
    const userRef = doc(db, 'users', user.uid);
    const userSnap = await getDoc(userRef);
    const displayName = clamp(user.displayName || 'Usuario', LIMITS.DISPLAY_NAME_MAX);
    if (!userSnap.exists()) {
      await setDoc(userRef, {
        uid: user.uid,
        displayName,
        updatedAt: serverTimestamp(),
      });
    }
  } catch (error) {
    handleFirestoreError(error, OperationType.WRITE, userPath);
  }

  try {
    const settingsRef = doc(db, 'users', user.uid, 'settings', 'workspace');
    const settingsSnap = await getDoc(settingsRef);
    if (!settingsSnap.exists()) {
      await setDoc(settingsRef, {
        ownerId: user.uid,
        odooURL: clamp(fallbackSettings.odooURL || 'https://www.odoo.com', LIMITS.URL_MAX),
        teamsURL: clamp(fallbackSettings.teamsURL || 'https://teams.microsoft.com', LIMITS.URL_MAX),
        whatsapp1Label: clamp(fallbackSettings.whatsapp1Label || 'WhatsApp 1', LIMITS.LABEL_MAX),
        whatsapp2Label: clamp(fallbackSettings.whatsapp2Label || 'WhatsApp 2', LIMITS.LABEL_MAX),
        whatsapp3Label: clamp(fallbackSettings.whatsapp3Label || 'WhatsApp 3', LIMITS.LABEL_MAX),
        updatedAt: serverTimestamp(),
      });
    }
  } catch (error) {
    handleFirestoreError(error, OperationType.WRITE, settingsPath);
  }
}

const BOOKMARK_PALETTE = ['#0A84FF', '#5856D6', '#30D158', '#FF9F0A', '#FF453A', '#30B0C7', '#AF52DE'];

function colorForBookmarkSeed(seed: string): string {
  let sum = 0;
  for (let i = 0; i < seed.length; i += 1) {
    sum += seed.charCodeAt(i);
  }
  return BOOKMARK_PALETTE[sum % BOOKMARK_PALETTE.length];
}

function hostFromUrlString(urlString: string): string {
  try {
    const host = new URL(urlString).hostname;
    return host.startsWith('www.') ? host.slice(4) : host;
  } catch {
    return urlString;
  }
}

function sanitizeBookmarkId(rawId: string): string {
  const clean = rawId.replace(/[^a-zA-Z0-9_-]/g, '_').slice(0, LIMITS.PARENT_ID_MAX);
  if (clean.length >= 1) return clean;
  if (typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function') {
    return `bm_${crypto.randomUUID()}`;
  }
  return `bm_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
}

interface FlatBookmarkDoc {
  id: string;
  parentId: string;
  order: number;
  title: string;
  urlString: string;
  isPinnedFavorite: boolean;
  isFolder: boolean;
}

function buildBookmarkTree(rows: FlatBookmarkDoc[]): BrowserBookmarkItem[] {
  const byParent = new Map<string, FlatBookmarkDoc[]>();
  for (const row of rows) {
    const list = byParent.get(row.parentId) ?? [];
    list.push(row);
    byParent.set(row.parentId, list);
  }
  for (const list of byParent.values()) {
    list.sort((a, b) => (a.order !== b.order ? a.order - b.order : a.title.localeCompare(b.title)));
  }

  const visited = new Set<string>();
  const build = (parentId: string): BrowserBookmarkItem[] => {
    const children = byParent.get(parentId) ?? [];
    const out: BrowserBookmarkItem[] = [];
    for (const row of children) {
      if (visited.has(row.id)) continue;
      visited.add(row.id);
      const sub = row.isFolder ? build(row.id) : undefined;
      out.push({
        id: row.id,
        title: row.title,
        url: row.isFolder ? '' : row.urlString,
        color: colorForBookmarkSeed(row.isFolder ? row.title : hostFromUrlString(row.urlString)),
        ...(row.isFolder ? {isFolder: true, children: sub} : {}),
      });
    }
    return out;
  };

  return build('');
}

export function subscribeWorkspace(
  uid: string,
  callbacks: {
    onSettings: (settings: WorkspaceSettings) => void;
    onTasks: (tasks: TaskItem[]) => void;
    onNotes: (notes: NoteItem[]) => void;
    onMaintenance: (jobs: MaintenanceJob[]) => void;
    onBookmarks?: (bookmarks: BrowserBookmarkItem[]) => void;
  },
): () => void {
  const unsubs: Unsubscribe[] = [];

  const settingsPath = `users/${uid}/settings/workspace`;
  unsubs.push(
    onSnapshot(
      doc(db, 'users', uid, 'settings', 'workspace'),
      (snap) => {
        if (!snap.exists()) return;
        const d = snap.data();
        callbacks.onSettings({
          odooURL: typeof d.odooURL === 'string' ? d.odooURL : 'https://www.odoo.com',
          teamsURL: typeof d.teamsURL === 'string' ? d.teamsURL : 'https://teams.microsoft.com',
          whatsapp1Label: typeof d.whatsapp1Label === 'string' ? d.whatsapp1Label : 'WhatsApp 1',
          whatsapp2Label: typeof d.whatsapp2Label === 'string' ? d.whatsapp2Label : 'WhatsApp 2',
          whatsapp3Label: typeof d.whatsapp3Label === 'string' ? d.whatsapp3Label : 'WhatsApp 3',
        });
      },
      (error) => handleFirestoreError(error, OperationType.GET, settingsPath),
    ),
  );

  const tasksPath = `users/${uid}/tasks`;
  unsubs.push(
    onSnapshot(
      query(collection(db, 'users', uid, 'tasks'), where('ownerId', '==', uid)),
      (snap) => {
        const list: TaskItem[] = snap.docs.map((docSnap) => {
          const d = docSnap.data();
          return {
            id: docSnap.id,
            title: String(d.title ?? ''),
            details: String(d.details ?? ''),
            priority: (d.priority as TaskPriority) ?? 'Media',
            status: (d.status as TaskStatus) ?? 'Pendiente',
            dueDate: String(d.dueDate ?? ''),
            createdAt: toIsoString(d.createdAt),
          };
        });
        list.sort((a, b) => b.createdAt.localeCompare(a.createdAt));
        callbacks.onTasks(list);
      },
      (error) => handleFirestoreError(error, OperationType.LIST, tasksPath),
    ),
  );

  const notesPath = `users/${uid}/notes`;
  unsubs.push(
    onSnapshot(
      query(collection(db, 'users', uid, 'notes'), where('ownerId', '==', uid)),
      (snap) => {
        const list: NoteItem[] = snap.docs.map((docSnap) => {
          const d = docSnap.data();
          return {
            id: docSnap.id,
            title: String(d.title ?? ''),
            content: String(d.content ?? ''),
            isPinned: Boolean(d.isPinned),
            updatedAt: toIsoString(d.updatedAt),
          };
        });
        callbacks.onNotes(list);
      },
      (error) => handleFirestoreError(error, OperationType.LIST, notesPath),
    ),
  );

  const maintPath = `users/${uid}/maintenanceJobs`;
  unsubs.push(
    onSnapshot(
      query(collection(db, 'users', uid, 'maintenanceJobs'), where('ownerId', '==', uid)),
      (snap) => {
        const list: MaintenanceJob[] = snap.docs.map((docSnap) => {
          const d = docSnap.data();
          return {
            id: docSnap.id,
            title: String(d.title ?? ''),
            assetName: String(d.assetName ?? ''),
            type: (d.type as MaintenanceType) ?? 'Preventivo',
            status: (d.status as MaintenanceStatus) ?? 'Programado',
            assignee: String(d.assignee ?? ''),
            scheduledDate: String(d.scheduledDate ?? ''),
            notes: String(d.notes ?? ''),
          };
        });
        callbacks.onMaintenance(list);
      },
      (error) => handleFirestoreError(error, OperationType.LIST, maintPath),
    ),
  );

  if (callbacks.onBookmarks) {
    const bookmarksPath = `users/${uid}/browserBookmarks`;
    unsubs.push(
      onSnapshot(
        query(collection(db, 'users', uid, 'browserBookmarks'), where('ownerId', '==', uid)),
        (snap) => {
          const rows: FlatBookmarkDoc[] = snap.docs.map((docSnap) => {
            const d = docSnap.data();
            return {
              id: docSnap.id,
              parentId: typeof d.parentId === 'string' ? d.parentId : '',
              order: typeof d.order === 'number' ? d.order : 0,
              title: String(d.title ?? ''),
              urlString: typeof d.urlString === 'string' ? d.urlString : '',
              isPinnedFavorite: typeof d.isPinnedFavorite === 'boolean' ? d.isPinnedFavorite : true,
              isFolder: Boolean(d.isFolder),
            };
          });
          callbacks.onBookmarks?.(buildBookmarkTree(rows));
        },
        (error) => handleFirestoreError(error, OperationType.LIST, bookmarksPath),
      ),
    );
  }

  return () => {
    unsubs.forEach((fn) => fn());
  };
}

export async function saveSettingsRemote(uid: string, settings: WorkspaceSettings): Promise<void> {
  const path = `users/${uid}/settings/workspace`;
  try {
    await updateDoc(doc(db, 'users', uid, 'settings', 'workspace'), {
      odooURL: clamp(settings.odooURL.trim() || 'https://www.odoo.com', LIMITS.URL_MAX),
      teamsURL: clamp(settings.teamsURL.trim() || 'https://teams.microsoft.com', LIMITS.URL_MAX),
      whatsapp1Label: clamp(settings.whatsapp1Label.trim() || 'WhatsApp 1', LIMITS.LABEL_MAX),
      whatsapp2Label: clamp(settings.whatsapp2Label.trim() || 'WhatsApp 2', LIMITS.LABEL_MAX),
      whatsapp3Label: clamp(settings.whatsapp3Label.trim() || 'WhatsApp 3', LIMITS.LABEL_MAX),
      updatedAt: serverTimestamp(),
    });
  } catch (error) {
    handleFirestoreError(error, OperationType.UPDATE, path);
  }
}

export async function createTaskRemote(
  uid: string,
  taskId: string,
  input: {title: string; details: string; priority: TaskPriority; dueDate: string},
): Promise<void> {
  const path = `users/${uid}/tasks/${taskId}`;
  const cleanTitle = clamp(input.title.trim(), LIMITS.TITLE_MAX);
  if (!cleanTitle) return;
  try {
    await setDoc(doc(db, 'users', uid, 'tasks', taskId), {
      ownerId: uid,
      title: cleanTitle,
      details: clamp(input.details.trim(), LIMITS.DETAILS_MAX),
      priority: input.priority,
      status: 'Pendiente' as TaskStatus,
      dueDate: clamp(input.dueDate.trim(), LIMITS.DATE_MAX),
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
  } catch (error) {
    handleFirestoreError(error, OperationType.CREATE, path);
  }
}

export async function updateTaskStatusRemote(
  uid: string,
  taskId: string,
  status: TaskStatus,
): Promise<void> {
  const path = `users/${uid}/tasks/${taskId}`;
  try {
    await updateDoc(doc(db, 'users', uid, 'tasks', taskId), {
      status,
      updatedAt: serverTimestamp(),
    });
  } catch (error) {
    handleFirestoreError(error, OperationType.UPDATE, path);
  }
}

export async function deleteTaskRemote(uid: string, taskId: string): Promise<void> {
  const path = `users/${uid}/tasks/${taskId}`;
  try {
    await deleteDoc(doc(db, 'users', uid, 'tasks', taskId));
  } catch (error) {
    handleFirestoreError(error, OperationType.DELETE, path);
  }
}

export async function createNoteRemote(
  uid: string,
  noteId: string,
  input: {title: string; content: string; isPinned: boolean},
): Promise<void> {
  const path = `users/${uid}/notes/${noteId}`;
  try {
    await setDoc(doc(db, 'users', uid, 'notes', noteId), {
      ownerId: uid,
      title: clamp(input.title, LIMITS.TITLE_MAX),
      content: clamp(input.content, LIMITS.CONTENT_MAX),
      isPinned: input.isPinned,
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
  } catch (error) {
    handleFirestoreError(error, OperationType.CREATE, path);
  }
}

export async function updateNoteRemote(
  uid: string,
  noteId: string,
  patch: Partial<Pick<NoteItem, 'title' | 'content' | 'isPinned'>>,
): Promise<void> {
  const path = `users/${uid}/notes/${noteId}`;
  const payload: Record<string, unknown> = {
    updatedAt: serverTimestamp(),
  };
  if (patch.title !== undefined) payload.title = clamp(patch.title, LIMITS.TITLE_MAX);
  if (patch.content !== undefined) payload.content = clamp(patch.content, LIMITS.CONTENT_MAX);
  if (patch.isPinned !== undefined) payload.isPinned = patch.isPinned;

  try {
    await updateDoc(doc(db, 'users', uid, 'notes', noteId), payload);
  } catch (error) {
    handleFirestoreError(error, OperationType.UPDATE, path);
  }
}

export async function deleteNoteRemote(uid: string, noteId: string): Promise<void> {
  const path = `users/${uid}/notes/${noteId}`;
  try {
    await deleteDoc(doc(db, 'users', uid, 'notes', noteId));
  } catch (error) {
    handleFirestoreError(error, OperationType.DELETE, path);
  }
}

export async function createMaintenanceRemote(
  uid: string,
  jobId: string,
  input: {
    title: string;
    assetName: string;
    type: MaintenanceType;
    assignee: string;
    scheduledDate: string;
    notes: string;
  },
): Promise<void> {
  const path = `users/${uid}/maintenanceJobs/${jobId}`;
  const cleanTitle = clamp(input.title.trim(), LIMITS.TITLE_MAX);
  if (!cleanTitle) return;
  try {
    await setDoc(doc(db, 'users', uid, 'maintenanceJobs', jobId), {
      ownerId: uid,
      title: cleanTitle,
      assetName: clamp(input.assetName.trim() || 'Sin especificar', LIMITS.ASSET_MAX),
      type: input.type,
      status: 'Programado' as MaintenanceStatus,
      assignee: clamp(input.assignee.trim() || 'Sin asignar', LIMITS.ASSIGNEE_MAX),
      scheduledDate: clamp(input.scheduledDate.trim(), LIMITS.DATE_MAX),
      notes: clamp(input.notes.trim(), LIMITS.DETAILS_MAX),
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
  } catch (error) {
    handleFirestoreError(error, OperationType.CREATE, path);
  }
}

export async function updateMaintenanceStatusRemote(
  uid: string,
  jobId: string,
  status: MaintenanceStatus,
): Promise<void> {
  const path = `users/${uid}/maintenanceJobs/${jobId}`;
  try {
    await updateDoc(doc(db, 'users', uid, 'maintenanceJobs', jobId), {
      status,
      updatedAt: serverTimestamp(),
    });
  } catch (error) {
    handleFirestoreError(error, OperationType.UPDATE, path);
  }
}

export async function deleteMaintenanceRemote(uid: string, jobId: string): Promise<void> {
  const path = `users/${uid}/maintenanceJobs/${jobId}`;
  try {
    await deleteDoc(doc(db, 'users', uid, 'maintenanceJobs', jobId));
  } catch (error) {
    handleFirestoreError(error, OperationType.DELETE, path);
  }
}

export async function syncBrowserBookmarksRemote(
  uid: string,
  desiredTree: BrowserBookmarkItem[],
): Promise<void> {
  const collectionPath = `users/${uid}/browserBookmarks`;
  const flatDesired: FlatBookmarkDoc[] = [];

  const walk = (items: BrowserBookmarkItem[], parentId: string) => {
    items.forEach((item, index) => {
      const safeId = sanitizeBookmarkId(item.id);
      const isFolder = Boolean(item.isFolder);
      const rawTitle = item.title.trim();
      const title = clamp(rawTitle || (isFolder ? 'Carpeta' : 'Favorito'), LIMITS.TITLE_MAX);
      const urlString = isFolder ? '' : clamp(item.url.trim(), LIMITS.BROWSER_URL_MAX);
      const boundedOrder = Math.max(0, Math.min(100000, Math.floor(index)));
      flatDesired.push({
        id: safeId,
        parentId: clamp(parentId, LIMITS.PARENT_ID_MAX),
        order: boundedOrder,
        title,
        urlString,
        isPinnedFavorite: true,
        isFolder,
      });
      if (isFolder && item.children && item.children.length > 0) {
        walk(item.children, safeId);
      }
    });
  };
  walk(desiredTree, '');

  try {
    const existingSnap = await getDocs(
      query(collection(db, 'users', uid, 'browserBookmarks'), where('ownerId', '==', uid)),
    );
    const remoteById = new Map<string, FlatBookmarkDoc>();
    existingSnap.docs.forEach((docSnap) => {
      const d = docSnap.data();
      remoteById.set(docSnap.id, {
        id: docSnap.id,
        parentId: typeof d.parentId === 'string' ? d.parentId : '',
        order: typeof d.order === 'number' ? d.order : 0,
        title: String(d.title ?? ''),
        urlString: typeof d.urlString === 'string' ? d.urlString : '',
        isPinnedFavorite: typeof d.isPinnedFavorite === 'boolean' ? d.isPinnedFavorite : true,
        isFolder: Boolean(d.isFolder),
      });
    });

    type Op =
      | {kind: 'delete'; id: string}
      | {kind: 'update'; item: FlatBookmarkDoc}
      | {kind: 'create'; item: FlatBookmarkDoc};
    const ops: Op[] = [];
    const desiredIds = new Set(flatDesired.map((i) => i.id));

    for (const existingId of remoteById.keys()) {
      if (!desiredIds.has(existingId)) {
        ops.push({kind: 'delete', id: existingId});
      }
    }

    for (const item of flatDesired) {
      const remote = remoteById.get(item.id);
      if (remote) {
        if (
          remote.parentId === item.parentId &&
          remote.order === item.order &&
          remote.title === item.title &&
          remote.urlString === item.urlString &&
          remote.isPinnedFavorite === item.isPinnedFavorite &&
          remote.isFolder === item.isFolder
        ) {
          continue;
        }
        ops.push({kind: 'update', item});
      } else {
        ops.push({kind: 'create', item});
      }
    }

    const chunkSize = 350;
    for (let offset = 0; offset < ops.length; offset += chunkSize) {
      const batch = writeBatch(db);
      const slice = ops.slice(offset, offset + chunkSize);
      for (const op of slice) {
        const ref = doc(db, 'users', uid, 'browserBookmarks', op.kind === 'delete' ? op.id : op.item.id);
        if (op.kind === 'delete') {
          batch.delete(ref);
        } else if (op.kind === 'update') {
          batch.update(ref, {
            parentId: op.item.parentId,
            order: op.item.order,
            title: op.item.title,
            urlString: op.item.urlString,
            isPinnedFavorite: op.item.isPinnedFavorite,
            isFolder: op.item.isFolder,
            updatedAt: serverTimestamp(),
          });
        } else {
          batch.set(ref, {
            ownerId: uid,
            parentId: op.item.parentId,
            order: op.item.order,
            title: op.item.title,
            urlString: op.item.urlString,
            isPinnedFavorite: op.item.isPinnedFavorite,
            isFolder: op.item.isFolder,
            createdAt: serverTimestamp(),
            updatedAt: serverTimestamp(),
          });
        }
      }
      await batch.commit();
    }
  } catch (error) {
    handleFirestoreError(error, OperationType.WRITE, collectionPath);
  }
}
