import {
  isValidAccountColor,
  QuickReplyScope,
  QuickReplyTemplate,
  WorkspaceNote,
  WorkspaceState,
} from './types';

const STORAGE_KEY = 'whatsapp_plus_workspace_v1';
const LEGACY_STORAGE_KEY = 'organiza_workspace_v2';

export const DEFAULT_QUICK_REPLIES: QuickReplyTemplate[] = [
  {
    id: 'qr_saludo',
    title: 'Saludo inicial',
    body: '¡Hola! ¿En qué te puedo ayudar hoy?',
    scope: 'all',
  },
  {
    id: 'qr_seguimiento',
    title: 'Seguimiento rápido',
    body: 'Hola, te escribo para dar seguimiento a lo que conversamos. Quedo atento.',
    scope: 'all',
  },
];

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
  quickReplies: DEFAULT_QUICK_REPLIES,
  notes: [],
};

function isValidQuickReplyScope(value: unknown): value is QuickReplyScope {
  return (
    value === 'all' ||
    value === 'whatsapp1' ||
    value === 'whatsapp2' ||
    value === 'whatsapp3'
  );
}

function sanitizeQuickReplies(raw: unknown): QuickReplyTemplate[] {
  if (!Array.isArray(raw)) {
    return DEFAULT_QUICK_REPLIES;
  }
  const result: QuickReplyTemplate[] = [];
  for (const item of raw) {
    if (!item || typeof item !== 'object') continue;
    const obj = item as Record<string, unknown>;
    const rawId = typeof obj.id === 'string' ? obj.id.trim() : '';
    const id = /^[a-zA-Z0-9_-]{1,128}$/.test(rawId)
      ? rawId
      : `qr_${result.length + 1}`;
    const title = typeof obj.title === 'string' ? obj.title.trim().slice(0, 60) : '';
    const body = typeof obj.body === 'string' ? obj.body.trim().slice(0, 2000) : '';
    const scope = isValidQuickReplyScope(obj.scope) ? obj.scope : 'all';
    if (!title || !body) continue;
    result.push({id, title, body, scope});
  }
  return result;
}

function sanitizeNotes(raw: unknown): WorkspaceNote[] {
  if (!Array.isArray(raw)) {
    return [];
  }
  const result: WorkspaceNote[] = [];
  for (const item of raw) {
    if (!item || typeof item !== 'object') continue;
    const obj = item as Record<string, unknown>;
    const rawId = typeof obj.id === 'string' ? obj.id.trim() : '';
    const id = /^[a-zA-Z0-9_-]{1,128}$/.test(rawId)
      ? rawId
      : `note_${result.length + 1}`;
    const text = typeof obj.text === 'string' ? obj.text.trim().slice(0, 1000) : '';
    if (!text) continue;
    const contactName =
      typeof obj.contactName === 'string' ? obj.contactName.trim().slice(0, 120) : '';
    const scope = isValidQuickReplyScope(obj.scope) ? obj.scope : 'all';
    const isDone = Boolean(obj.isDone);
    const rawReminder =
      typeof obj.reminderAtMs === 'number' && Number.isFinite(obj.reminderAtMs)
        ? Math.trunc(obj.reminderAtMs)
        : 0;
    const reminderAtMs = Math.max(0, Math.min(4102444800000, rawReminder));
    const reminderFired = Boolean(obj.reminderFired);
    const updatedAtMs =
      typeof obj.updatedAtMs === 'number' && Number.isFinite(obj.updatedAtMs)
        ? Math.trunc(obj.updatedAtMs)
        : Date.now();
    result.push({
      id,
      text,
      contactName,
      scope,
      isDone,
      reminderAtMs,
      reminderFired,
      updatedAtMs,
    });
  }
  return result;
}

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
    quickReplies: sanitizeQuickReplies(raw?.quickReplies),
    notes: sanitizeNotes(raw?.notes),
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
