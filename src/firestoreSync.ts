import {User} from 'firebase/auth';
import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  onSnapshot,
  query,
  serverTimestamp,
  setDoc,
  Timestamp,
  Unsubscribe,
  updateDoc,
  where,
} from 'firebase/firestore';
import {db, handleFirestoreError, OperationType} from './firebase';
import {
  MaintenanceJob,
  MaintenanceStatus,
  MaintenanceType,
  NoteFolder,
  NoteFolderColor,
  NoteItem,
  TaskItem,
  TaskPriority,
  TaskStatus,
  WorkspaceSettings,
} from './types';

// Blueprint-synchronized bounds (firebase-blueprint.json)
export const LIMITS = {
  DISPLAY_NAME_MAX: 120,
  LABEL_MAX: 60,
  TITLE_MAX: 200,
  DETAILS_MAX: 2000,
  CONTENT_MAX: 50000,
  ASSET_MAX: 160,
  ASSIGNEE_MAX: 120,
  DATE_MAX: 32,
  FOLDER_NAME_MAX: 80,
  FOLDER_ICON_MAX: 40,
  ID_MAX: 128,
  TAG_MAX: 40,
  TAGS_MAX_COUNT: 20,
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

export function subscribeWorkspace(
  uid: string,
  callbacks: {
    onSettings: (settings: WorkspaceSettings) => void;
    onTasks: (tasks: TaskItem[]) => void;
    onNoteFolders: (folders: NoteFolder[]) => void;
    onNotes: (notes: NoteItem[]) => void;
    onMaintenance: (jobs: MaintenanceJob[]) => void;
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

  const foldersPath = `users/${uid}/noteFolders`;
  unsubs.push(
    onSnapshot(
      query(collection(db, 'users', uid, 'noteFolders'), where('ownerId', '==', uid)),
      (snap) => {
        const list: NoteFolder[] = snap.docs.map((docSnap) => {
          const d = docSnap.data();
          return {
            id: docSnap.id,
            name: String(d.name ?? 'Carpeta'),
            parentId: String(d.parentId ?? ''),
            color: (d.color as NoteFolderColor) ?? 'blue',
            icon: String(d.icon ?? 'folder'),
            sortOrder: typeof d.sortOrder === 'number' ? d.sortOrder : 0,
            createdAt: toIsoString(d.createdAt),
            updatedAt: toIsoString(d.updatedAt ?? d.createdAt),
          };
        });
        list.sort((a, b) => a.sortOrder - b.sortOrder || a.name.localeCompare(b.name));
        callbacks.onNoteFolders(list);
      },
      (error) => handleFirestoreError(error, OperationType.LIST, foldersPath),
    ),
  );

  const notesPath = `users/${uid}/notes`;
  unsubs.push(
    onSnapshot(
      query(collection(db, 'users', uid, 'notes'), where('ownerId', '==', uid)),
      (snap) => {
        const list: NoteItem[] = snap.docs.map((docSnap) => {
          const d = docSnap.data();
          const updatedAt = toIsoString(d.updatedAt);
          const createdAt = d.createdAt ? toIsoString(d.createdAt) : updatedAt;
          return {
            id: docSnap.id,
            title: String(d.title ?? ''),
            content: String(d.content ?? ''),
            isPinned: Boolean(d.isPinned),
            folderId: String(d.folderId ?? ''),
            tags: Array.isArray(d.tags) ? d.tags.map(String) : [],
            isTrashed: Boolean(d.isTrashed),
            trashedAt: String(d.trashedAt ?? ''),
            isLocked: Boolean(d.isLocked),
            createdAt,
            updatedAt,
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

  return () => {
    unsubs.forEach((fn) => fn());
  };
}

export async function saveSettingsRemote(uid: string, settings: WorkspaceSettings): Promise<void> {
  const path = `users/${uid}/settings/workspace`;
  try {
    await updateDoc(doc(db, 'users', uid, 'settings', 'workspace'), {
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

function sanitizeTags(tags: string[]): string[] {
  const seen = new Set<string>();
  const out: string[] = [];
  for (const raw of tags) {
    const clean = clamp(raw.trim().replace(/^#+/, '').toLowerCase(), LIMITS.TAG_MAX);
    if (clean && !seen.has(clean)) {
      seen.add(clean);
      out.push(clean);
      if (out.length >= LIMITS.TAGS_MAX_COUNT) break;
    }
  }
  return out;
}

export async function createNoteFolderRemote(
  uid: string,
  folderId: string,
  input: {name: string; parentId: string; color: NoteFolderColor; icon: string; sortOrder: number},
): Promise<void> {
  const path = `users/${uid}/noteFolders/${folderId}`;
  const cleanName = clamp(input.name.trim(), LIMITS.FOLDER_NAME_MAX);
  if (!cleanName) return;
  try {
    await setDoc(doc(db, 'users', uid, 'noteFolders', folderId), {
      ownerId: uid,
      name: cleanName,
      parentId: clamp(input.parentId, LIMITS.ID_MAX),
      color: input.color,
      icon: clamp(input.icon || 'folder', LIMITS.FOLDER_ICON_MAX),
      sortOrder: Math.max(0, Math.min(100000, Math.round(input.sortOrder))),
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
  } catch (error) {
    handleFirestoreError(error, OperationType.CREATE, path);
  }
}

export async function updateNoteFolderRemote(
  uid: string,
  folderId: string,
  patch: Partial<Pick<NoteFolder, 'name' | 'parentId' | 'color' | 'icon' | 'sortOrder'>>,
): Promise<void> {
  const path = `users/${uid}/noteFolders/${folderId}`;
  const payload: Record<string, unknown> = {
    updatedAt: serverTimestamp(),
  };
  if (patch.name !== undefined) {
    payload.name = clamp(patch.name.trim() || 'Carpeta', LIMITS.FOLDER_NAME_MAX);
  }
  if (patch.parentId !== undefined) payload.parentId = clamp(patch.parentId, LIMITS.ID_MAX);
  if (patch.color !== undefined) payload.color = patch.color;
  if (patch.icon !== undefined) payload.icon = clamp(patch.icon || 'folder', LIMITS.FOLDER_ICON_MAX);
  if (patch.sortOrder !== undefined) {
    payload.sortOrder = Math.max(0, Math.min(100000, Math.round(patch.sortOrder)));
  }
  try {
    await updateDoc(doc(db, 'users', uid, 'noteFolders', folderId), payload);
  } catch (error) {
    handleFirestoreError(error, OperationType.UPDATE, path);
  }
}

export async function deleteNoteFolderRemote(uid: string, folderId: string): Promise<void> {
  const path = `users/${uid}/noteFolders/${folderId}`;
  try {
    await deleteDoc(doc(db, 'users', uid, 'noteFolders', folderId));
  } catch (error) {
    handleFirestoreError(error, OperationType.DELETE, path);
  }
}

export async function createNoteRemote(
  uid: string,
  noteId: string,
  input: {
    title: string;
    content: string;
    isPinned: boolean;
    folderId?: string;
    tags?: string[];
    isTrashed?: boolean;
    trashedAt?: string;
    isLocked?: boolean;
  },
): Promise<void> {
  const path = `users/${uid}/notes/${noteId}`;
  try {
    await setDoc(doc(db, 'users', uid, 'notes', noteId), {
      ownerId: uid,
      title: clamp(input.title, LIMITS.TITLE_MAX),
      content: clamp(input.content, LIMITS.CONTENT_MAX),
      isPinned: Boolean(input.isPinned),
      folderId: clamp(input.folderId ?? '', LIMITS.ID_MAX),
      tags: sanitizeTags(input.tags ?? []),
      isTrashed: Boolean(input.isTrashed),
      trashedAt: clamp(input.trashedAt ?? '', LIMITS.DATE_MAX),
      isLocked: Boolean(input.isLocked),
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
  patch: Partial<
    Pick<
      NoteItem,
      'title' | 'content' | 'isPinned' | 'folderId' | 'tags' | 'isTrashed' | 'trashedAt' | 'isLocked'
    >
  >,
): Promise<void> {
  const path = `users/${uid}/notes/${noteId}`;
  const payload: Record<string, unknown> = {
    updatedAt: serverTimestamp(),
  };
  if (patch.title !== undefined) payload.title = clamp(patch.title, LIMITS.TITLE_MAX);
  if (patch.content !== undefined) payload.content = clamp(patch.content, LIMITS.CONTENT_MAX);
  if (patch.isPinned !== undefined) payload.isPinned = patch.isPinned;
  if (patch.folderId !== undefined) payload.folderId = clamp(patch.folderId, LIMITS.ID_MAX);
  if (patch.tags !== undefined) payload.tags = sanitizeTags(patch.tags);
  if (patch.isTrashed !== undefined) payload.isTrashed = patch.isTrashed;
  if (patch.trashedAt !== undefined) payload.trashedAt = clamp(patch.trashedAt, LIMITS.DATE_MAX);
  if (patch.isLocked !== undefined) payload.isLocked = patch.isLocked;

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
