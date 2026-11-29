export type TabId = 'whatsapp1' | 'whatsapp2' | 'whatsapp3';

export interface WorkspaceSettings {
  whatsapp1Label: string;
  whatsapp2Label: string;
  whatsapp3Label: string;
}

export interface WorkspaceState {
  settings: WorkspaceSettings;
}
