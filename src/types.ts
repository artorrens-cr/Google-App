export type TabId =
  | 'tasks'
  | 'notes'
  | 'maintenance'
  | 'whatsapp1'
  | 'whatsapp2'
  | 'whatsapp3';

export type TaskPriority = 'Baja' | 'Media' | 'Alta' | 'Urgente';
export type TaskStatus = 'Pendiente' | 'En progreso' | 'Completada';

export type MaintenanceType = 'Preventivo' | 'Correctivo' | 'Inspección';
export type MaintenanceStatus = 'Programado' | 'En ejecución' | 'Completado' | 'Pospuesto';

export interface WorkspaceSettings {
  whatsapp1Label: string;
  whatsapp2Label: string;
  whatsapp3Label: string;
}

export interface TaskItem {
  id: string;
  title: string;
  details: string;
  priority: TaskPriority;
  status: TaskStatus;
  dueDate: string;
  createdAt: string;
}

export type NoteFolderColor = 'slate' | 'blue' | 'amber' | 'emerald' | 'purple' | 'rose';

export interface NoteFolder {
  id: string;
  name: string;
  parentId: string;
  color: NoteFolderColor;
  icon: string;
  sortOrder: number;
  createdAt: string;
  updatedAt: string;
}

export interface NoteItem {
  id: string;
  title: string;
  content: string;
  isPinned: boolean;
  folderId: string;
  tags: string[];
  isTrashed: boolean;
  trashedAt: string;
  isLocked: boolean;
  createdAt: string;
  updatedAt: string;
}

export interface MaintenanceJob {
  id: string;
  title: string;
  assetName: string;
  type: MaintenanceType;
  status: MaintenanceStatus;
  assignee: string;
  scheduledDate: string;
  notes: string;
}

export interface WorkspaceState {
  settings: WorkspaceSettings;
  tasks: TaskItem[];
  noteFolders: NoteFolder[];
  notes: NoteItem[];
  maintenanceJobs: MaintenanceJob[];
}
