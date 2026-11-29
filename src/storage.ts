import {isValidAccountColor, WorkspaceState} from './types';

const STORAGE_KEY = 'whatsapp_plus_workspace_v1';
const LEGACY_STORAGE_KEY = 'organiza_workspace_v2';

export const DEFAULT_WORKSPACE: WorkspaceState = {
  settings: {
    whatsapp1Label: 'WhatsApp 1',
    whatsapp2Label: 'WhatsApp 2',
    whatsapp3Label: 'WhatsApp 3',
    whatsapp1Color: 'green',
    whatsapp2Color: 'blue',
    whatsapp3Color: 'amber',
    whatsapp1Dnd: false,
    whatsapp2Dnd: false,
    whatsapp3Dnd: false,
  },
  privacyMode: false,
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
      whatsapp1Color: isValidAccountColor(s?.whatsapp1Color)
        ? s.whatsapp1Color
        : DEFAULT_WORKSPACE.settings.whatsapp1Color,
      whatsapp2Color: isValidAccountColor(s?.whatsapp2Color)
        ? s.whatsapp2Color
        : DEFAULT_WORKSPACE.settings.whatsapp2Color,
      whatsapp3Color: isValidAccountColor(s?.whatsapp3Color)
        ? s.whatsapp3Color
        : DEFAULT_WORKSPACE.settings.whatsapp3Color,
      whatsapp1Dnd: Boolean(s?.whatsapp1Dnd),
      whatsapp2Dnd: Boolean(s?.whatsapp2Dnd),
      whatsapp3Dnd: Boolean(s?.whatsapp3Dnd),
    },
    privacyMode: Boolean(raw?.privacyMode),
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
