export type TabId =
  | 'tasks'
  | 'notes'
  | 'maintenance'
  | 'mail'
  | 'browser'
  | 'odoo'
  | 'teams'
  | 'whatsapp1'
  | 'whatsapp2'
  | 'whatsapp3';

export type MailAccountId = 'gmail' | 'outlookPersonal' | 'microsoft365' | 'icloud' | 'hostinger';

export type TaskPriority = 'Baja' | 'Media' | 'Alta' | 'Urgente';
export type TaskStatus = 'Pendiente' | 'En progreso' | 'Completada';

export type MaintenanceType = 'Preventivo' | 'Correctivo' | 'Inspección';
export type MaintenanceStatus = 'Programado' | 'En ejecución' | 'Completado' | 'Pospuesto';

export interface WorkspaceSettings {
  odooURL: string;
  teamsURL: string;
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

export interface NoteItem {
  id: string;
  title: string;
  content: string;
  isPinned: boolean;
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
  notes: NoteItem[];
  maintenanceJobs: MaintenanceJob[];
}
