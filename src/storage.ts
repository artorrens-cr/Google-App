import {WorkspaceState} from './types';

const STORAGE_KEY = 'organiza_macos_preview_v2';

export const DEFAULT_WORKSPACE: WorkspaceState = {
  settings: {
    odooURL: 'https://www.odoo.com',
    teamsURL: 'https://teams.microsoft.com',
    whatsapp1Label: 'WhatsApp 1',
    whatsapp2Label: 'WhatsApp 2',
    whatsapp3Label: 'WhatsApp 3',
  },
  tasks: [
    {
      id: 't-1',
      title: 'Revisar órdenes de compra pendientes en Odoo',
      details: 'Validar aprobaciones de la semana antes del cierre.',
      priority: 'Alta',
      status: 'En progreso',
      dueDate: '2026-11-27',
      createdAt: '2026-11-25T10:00:00Z',
    },
    {
      id: 't-2',
      title: 'Coordinar reunión semanal en Teams',
      details: 'Confirmar agenda de mantenimiento preventivo.',
      priority: 'Media',
      status: 'Pendiente',
      dueDate: '2026-11-28',
      createdAt: '2026-11-25T09:15:00Z',
    },
  ],
  notes: [
    {
      id: 'n-1',
      title: 'Cuentas activas de WhatsApp',
      content:
        'WhatsApp 1, WhatsApp 2 y WhatsApp 3 mantienen sesiones independientes mediante WKWebsiteDataStore en la app nativa de macOS.',
      isPinned: true,
      updatedAt: '2026-11-25T11:20:00Z',
    },
    {
      id: 'n-2',
      title: 'Checklist de inspección semanal',
      content:
        '1. Verificar presión y temperatura de equipos.\n2. Comprobar respaldo eléctrico.\n3. Registrar novedades en Mantenimiento.',
      isPinned: false,
      updatedAt: '2026-11-24T17:45:00Z',
    },
  ],
  maintenanceJobs: [
    {
      id: 'm-1',
      title: 'Limpieza y calibración de unidad HVAC-01',
      assetName: 'HVAC-01 · Edificio Central',
      type: 'Preventivo',
      status: 'Programado',
      assignee: 'Carlos Méndez',
      scheduledDate: '2026-11-29',
      notes: 'Cambio de filtros de aire y revisión de termostato.',
    },
    {
      id: 'm-2',
      title: 'Revisión de servidor local y respaldo NAS',
      assetName: 'Rack-A · Sala de Datos',
      type: 'Inspección',
      status: 'En ejecución',
      assignee: 'Equipo TI',
      scheduledDate: '2026-11-26',
      notes: 'Validar estado SMART de discos y sincronización nocturna.',
    },
  ],
};

export function loadWorkspace(): WorkspaceState {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (!raw) return DEFAULT_WORKSPACE;
    const parsed = JSON.parse(raw) as WorkspaceState;
    if (!parsed.settings) {
      return DEFAULT_WORKSPACE;
    }
    return parsed;
  } catch {
    return DEFAULT_WORKSPACE;
  }
}

export function saveWorkspace(state: WorkspaceState): void {
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(state));
  } catch {
    // Ignore storage quota errors
  }
}
