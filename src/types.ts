export type TabId = 'whatsapp1' | 'whatsapp2' | 'whatsapp3';

export type AccountColorKey =
  | 'green'
  | 'blue'
  | 'amber'
  | 'purple'
  | 'rose'
  | 'cyan';

export const ACCOUNT_COLOR_OPTIONS: {
  key: AccountColorKey;
  label: string;
  hex: string;
  topHex: string;
  bottomHex: string;
}[] = [
  {
    key: 'green',
    label: 'Verde',
    hex: '#25D366',
    topHex: '#3FDF79',
    bottomHex: '#13A64A',
  },
  {
    key: 'blue',
    label: 'Azul',
    hex: '#0A84FF',
    topHex: '#3FB9FF',
    bottomHex: '#0A74E6',
  },
  {
    key: 'amber',
    label: 'Ámbar',
    hex: '#FF9F0A',
    topHex: '#FFB340',
    bottomHex: '#E07A00',
  },
  {
    key: 'purple',
    label: 'Morado',
    hex: '#BF5AF2',
    topHex: '#D17FF9',
    bottomHex: '#8E32C9',
  },
  {
    key: 'rose',
    label: 'Rosa',
    hex: '#FF375F',
    topHex: '#FF6482',
    bottomHex: '#D61F45',
  },
  {
    key: 'cyan',
    label: 'Turquesa',
    hex: '#32ADE6',
    topHex: '#64D2FF',
    bottomHex: '#0F88C2',
  },
];

export function isValidAccountColor(value: unknown): value is AccountColorKey {
  return (
    value === 'green' ||
    value === 'blue' ||
    value === 'amber' ||
    value === 'purple' ||
    value === 'rose' ||
    value === 'cyan'
  );
}

export function getAccountColorMeta(key: AccountColorKey) {
  return (
    ACCOUNT_COLOR_OPTIONS.find((item) => item.key === key) ??
    ACCOUNT_COLOR_OPTIONS[0]
  );
}

export type QuickReplyScope = 'all' | TabId;

export interface QuickReplyTemplate {
  id: string;
  title: string;
  body: string;
  scope: QuickReplyScope;
}

export interface WorkspaceNote {
  id: string;
  text: string;
  contactName: string;
  scope: QuickReplyScope;
  isDone: boolean;
  reminderAtMs: number;
  reminderFired: boolean;
  updatedAtMs: number;
}

export interface WorkspaceSettings {
  whatsapp1Label: string;
  whatsapp2Label: string;
  whatsapp3Label: string;
  whatsapp1Color: AccountColorKey;
  whatsapp2Color: AccountColorKey;
  whatsapp3Color: AccountColorKey;
  whatsapp1Dnd: boolean;
  whatsapp2Dnd: boolean;
  whatsapp3Dnd: boolean;
}

export interface WorkspaceState {
  settings: WorkspaceSettings;
  privacyMode: boolean;
  quickReplies: QuickReplyTemplate[];
  notes: WorkspaceNote[];
}
