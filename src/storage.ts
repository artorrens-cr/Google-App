import {WorkspaceState} from './types';

const STORAGE_KEY = 'whatsapp_plus_workspace_v1';
const LEGACY_STORAGE_KEY = 'organiza_workspace_v2';

export const DEFAULT_WORKSPACE: WorkspaceState = {
  settings: {
    whatsapp1Label: 'WhatsApp 1',
    whatsapp2Label: 'WhatsApp 2',
    whatsapp3Label: 'WhatsApp 3',
  },
};

function sanitizeSettings(raw: Partial<WorkspaceState> | null): WorkspaceState {
  const s = raw?.settings;
  return {
    settings: {
      whatsapp1Label:
        typeof s?.whatsapp1Label === 'string' && s.whatsapp1Label.trim()
          ? s.whatsapp1Label.trim()
          : DEFAULT_WORKSPACE.settings.whatsapp1Label,
      whatsapp2Label:
        typeof s?.whatsapp2Label === 'string' && s.whatsapp2Label.trim()
          ? s.whatsapp2Label.trim()
          : DEFAULT_WORKSPACE.settings.whatsapp2Label,
      whatsapp3Label:
        typeof s?.whatsapp3Label === 'string' && s.whatsapp3Label.trim()
          ? s.whatsapp3Label.trim()
          : DEFAULT_WORKSPACE.settings.whatsapp3Label,
    },
  };
}

export function loadWorkspace(): WorkspaceState {
  try {
    const raw =
      localStorage.getItem(STORAGE_KEY) || localStorage.getItem(LEGACY_STORAGE_KEY);
    if (!raw) return DEFAULT_WORKSPACE;
    const parsed = JSON.parse(raw) as Partial<WorkspaceState>;
    return sanitizeSettings(parsed);
  } catch {
    return DEFAULT_WORKSPACE;
  }
}

export function saveWorkspace(state: WorkspaceState): void {
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(state));
  } catch {
    // Ignore storage quota issues
  }
}
