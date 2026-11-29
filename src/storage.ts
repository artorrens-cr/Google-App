import {WorkspaceState} from './types';

const STORAGE_KEY = 'organiza_macos_preview_v2';

export const DEFAULT_WORKSPACE: WorkspaceState = {
  settings: {
    whatsapp1Label: 'WhatsApp 1',
    whatsapp2Label: 'WhatsApp 2',
    whatsapp3Label: 'WhatsApp 3',
  },
  tasks: [
    {
      id: 't-1',
      title: 'Revisar órdenes de compra pendientes',
      details: 'Validar aprobaciones de la semana antes del cierre.',
      priority: 'Alta',
      status: 'En progreso',
      dueDate: '2026-11-27',
      createdAt: '2026-11-25T10:00:00Z',
    },
    {
      id: 't-2',
      title: 'Coordinar reunión semanal de mantenimiento',
      details: 'Confirmar agenda de mantenimiento preventivo.',
      priority: 'Media',
      status: 'Pendiente',
      dueDate: '2026-11-28',
      createdAt: '2026-11-25T09:15:00Z',
    },
  ],
  noteFolders: [
    {
      id: 'folder-general',
      name: 'Operaciones',
      parentId: '',
      color: 'blue',
      icon: 'folder',
      sortOrder: 0,
      createdAt: '2026-11-25T10:00:00Z',
      updatedAt: '2026-11-25T10:00:00Z',
    },
  ],
  notes: [
    {
      id: 'n-1',
      title: 'Cuentas activas de WhatsApp',
      content:
        '## Configuración multisesión\n\nWhatsApp 1, WhatsApp 2 y WhatsApp 3 mantienen sesiones independientes mediante `WKWebsiteDataStore` en la app nativa de macOS.\n\n- [x] Verificar WhatsApp 1\n- [ ] Revisar respaldo de sesión #operaciones',
      isPinned: true,
      folderId: 'folder-general',
      tags: ['operaciones', 'whatsapp'],
      isTrashed: false,
      trashedAt: '',
      isLocked: false,
      createdAt: '2026-11-25T11:20:00Z',
      updatedAt: '2026-11-25T11:20:00Z',
    },
    {
      id: 'n-2',
      title: 'Checklist de inspección semanal',
      content:
        '- [ ] Verificar presión y temperatura de equipos\n- [ ] Comprobar respaldo eléctrico\n- [ ] Registrar novedades en Mantenimiento\n\n| Área | Responsable | Frecuencia |\n| --- | --- | --- |\n| HVAC-01 | Carlos Méndez | Semanal |\n| Rack-A | Equipo TI | Diaria |',
      isPinned: false,
      folderId: 'folder-general',
      tags: ['inspeccion'],
      isTrashed: false,
      trashedAt: '',
      isLocked: false,
      createdAt: '2026-11-24T17:45:00Z',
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
    const parsed = JSON.parse(raw) as Partial<WorkspaceState>;
    if (!parsed.settings) {
      return DEFAULT_WORKSPACE;
    }
    const normalizedNotes = Array.isArray(parsed.notes)
      ? parsed.notes.map((n) => ({
          id: String(n.id),
          title: String(n.title ?? ''),
          content: String(n.content ?? ''),
          isPinned: Boolean(n.isPinned),
          folderId: String(n.folderId ?? ''),
          tags: Array.isArray(n.tags) ? n.tags.map(String) : [],
          isTrashed: Boolean(n.isTrashed),
          trashedAt: String(n.trashedAt ?? ''),
          isLocked: Boolean(n.isLocked),
          createdAt: String(n.createdAt ?? n.updatedAt ?? new Date().toISOString()),
          updatedAt: String(n.updatedAt ?? new Date().toISOString()),
        }))
      : DEFAULT_WORKSPACE.notes;
    const normalizedFolders = Array.isArray(parsed.noteFolders)
      ? parsed.noteFolders.map((f) => ({
          id: String(f.id),
          name: String(f.name ?? 'Carpeta'),
          parentId: String(f.parentId ?? ''),
          color: (f.color ?? 'blue') as WorkspaceState['noteFolders'][number]['color'],
          icon: String(f.icon ?? 'folder'),
          sortOrder: Number(f.sortOrder ?? 0),
          createdAt: String(f.createdAt ?? new Date().toISOString()),
          updatedAt: String(f.updatedAt ?? new Date().toISOString()),
        }))
      : [];
    return {
      settings: {
        whatsapp1Label: String(parsed.settings.whatsapp1Label ?? 'WhatsApp 1'),
        whatsapp2Label: String(parsed.settings.whatsapp2Label ?? 'WhatsApp 2'),
        whatsapp3Label: String(parsed.settings.whatsapp3Label ?? 'WhatsApp 3'),
      },
      tasks: Array.isArray(parsed.tasks) ? parsed.tasks : [],
      noteFolders: normalizedFolders,
      notes: normalizedNotes,
      maintenanceJobs: Array.isArray(parsed.maintenanceJobs) ? parsed.maintenanceJobs : [],
    };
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
