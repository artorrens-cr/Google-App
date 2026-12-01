import React, {useMemo, useState} from 'react';
import {
  AlarmClock,
  Check,
  Pencil,
  Plus,
  Search,
  StickyNote,
  Trash2,
  UserRound,
  X,
} from 'lucide-react';
import {LIMITS} from '../firestoreSync';
import {QuickReplyScope, TabId, WorkspaceNote} from '../types';

interface NotesModalProps {
  open: boolean;
  activeTab: TabId;
  accountLabels: Record<TabId, string>;
  notes: WorkspaceNote[];
  isCloudConnected: boolean;
  onClose: () => void;
  onSaveNote: (note: WorkspaceNote) => void;
  onToggleDone: (note: WorkspaceNote) => void;
  onDeleteNote: (id: string) => void;
}

function toLocalDateTimeInputValue(ms: number): string {
  if (!ms || ms <= 0) return '';
  const date = new Date(ms);
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}T${pad(date.getHours())}:${pad(date.getMinutes())}`;
}

function formatReminderLabel(ms: number): string {
  if (!ms || ms <= 0) return '';
  const date = new Date(ms);
  return date.toLocaleString('es-ES', {
    day: '2-digit',
    month: 'short',
    hour: '2-digit',
    minute: '2-digit',
  });
}

export function NotesModal({
  open,
  activeTab,
  accountLabels,
  notes,
  isCloudConnected,
  onClose,
  onSaveNote,
  onToggleDone,
  onDeleteNote,
}: NotesModalProps) {
  const [search, setSearch] = useState('');
  const [filterMode, setFilterMode] = useState<'account' | 'all' | 'pending'>('account');
  const [showForm, setShowForm] = useState(false);
  const [editingId, setEditingId] = useState<string | null>(null);
  const [draftText, setDraftText] = useState('');
  const [draftContact, setDraftContact] = useState('');
  const [draftScope, setDraftScope] = useState<QuickReplyScope>(activeTab);
  const [hasReminder, setHasReminder] = useState(false);
  const [draftReminderLocal, setDraftReminderLocal] = useState('');

  const filteredNotes = useMemo(() => {
    const q = search.trim().toLowerCase();
    return notes.filter((note) => {
      if (filterMode === 'account' && note.scope !== 'all' && note.scope !== activeTab) {
        return false;
      }
      if (filterMode === 'pending' && note.isDone) {
        return false;
      }
      if (!q) return true;
      return (
        note.text.toLowerCase().includes(q) ||
        note.contactName.toLowerCase().includes(q)
      );
    });
  }, [notes, filterMode, activeTab, search]);

  if (!open) return null;

  const startNew = () => {
    setEditingId(null);
    setDraftText('');
    setDraftContact('');
    setDraftScope(activeTab);
    setHasReminder(false);
    const inOneHour = Date.now() + 60 * 60 * 1000;
    setDraftReminderLocal(toLocalDateTimeInputValue(inOneHour));
    setShowForm(true);
  };

  const startEdit = (note: WorkspaceNote) => {
    setEditingId(note.id);
    setDraftText(note.text);
    setDraftContact(note.contactName);
    setDraftScope(note.scope);
    const hasRem = note.reminderAtMs > 0;
    setHasReminder(hasRem);
    setDraftReminderLocal(
      hasRem
        ? toLocalDateTimeInputValue(note.reminderAtMs)
        : toLocalDateTimeInputValue(Date.now() + 60 * 60 * 1000),
    );
    setShowForm(true);
  };

  const handleSave = (e: React.FormEvent) => {
    e.preventDefault();
    const text = draftText.trim().slice(0, LIMITS.NOTE_TEXT_MAX);
    if (!text) return;
    const contactName = draftContact.trim().slice(0, LIMITS.NOTE_CONTACT_MAX);

    let reminderAtMs = 0;
    if (hasReminder && draftReminderLocal) {
      const parsed = new Date(draftReminderLocal).getTime();
      if (Number.isFinite(parsed) && parsed > 0) {
        reminderAtMs = Math.min(LIMITS.REMINDER_MS_MAX, Math.trunc(parsed));
      }
    }

    const existing = editingId ? notes.find((n) => n.id === editingId) : undefined;
    const reminderChanged = existing ? existing.reminderAtMs !== reminderAtMs : true;

    onSaveNote({
      id: editingId || `note_${Date.now()}`,
      text,
      contactName,
      scope: draftScope,
      isDone: existing ? existing.isDone : false,
      reminderAtMs,
      reminderFired: reminderAtMs > 0 ? (reminderChanged ? false : existing?.reminderFired ?? false) : false,
      updatedAtMs: Date.now(),
    });
    setShowForm(false);
    setEditingId(null);
  };

  const scopeLabel = (scope: QuickReplyScope) =>
    scope === 'all' ? 'Todas las cuentas' : accountLabels[scope];

  const pendingCount = notes.filter((n) => !n.isDone).length;

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4 backdrop-blur-sm"
      role="dialog"
      aria-modal="true"
    >
      <div className="flex max-h-[85vh] w-full max-w-lg flex-col rounded-xl border border-white/10 bg-[#1d1f23] p-5 text-[#f5f5f7] shadow-2xl">
        <div className="flex items-center justify-between border-b border-white/[0.08] pb-3">
          <div className="flex items-center gap-2.5">
            <StickyNote className="h-4 w-4 text-[#FFD43B]" />
            <div>
              <div className="flex items-center gap-2">
                <h2 className="text-[15px] font-semibold">Notas y recordatorios</h2>
                {pendingCount > 0 && (
                  <span className="rounded-md bg-[#FFD43B]/15 px-1.5 py-0.5 font-mono text-[10.5px] font-semibold text-[#FFD43B] tabular-nums">
                    {pendingCount}
                  </span>
                )}
              </div>
              <p className="text-[11px] text-[#98989f]">
                {isCloudConnected
                  ? 'Sincronizadas con Firebase entre tus Macs · ⌘⇧L'
                  : 'Guardadas localmente (conecta Firebase para sincronizar)'}
              </p>
            </div>
          </div>
          <div className="flex items-center gap-1.5">
            {!showForm && (
              <button
                type="button"
                onClick={startNew}
                className="flex items-center gap-1 rounded-lg bg-[#FFD43B] px-2.5 py-1.5 text-[12px] font-semibold text-[#1f1600] hover:opacity-90"
              >
                <Plus className="h-3.5 w-3.5" />
                Nueva
              </button>
            )}
            <button
              type="button"
              onClick={onClose}
              className="rounded-lg p-1 text-[#98989f] hover:bg-white/[0.08] hover:text-[#f5f5f7]"
            >
              <X className="h-4 w-4" />
            </button>
          </div>
        </div>

        {showForm ? (
          <form onSubmit={handleSave} className="mt-4 space-y-3">
            <div>
              <label className="text-[12px] font-medium text-[#d1d1d6]">Nota</label>
              <textarea
                rows={3}
                autoFocus
                maxLength={LIMITS.NOTE_TEXT_MAX}
                value={draftText}
                onChange={(e) => setDraftText(e.target.value)}
                placeholder="Ej. Enviar factura corregida y confirmar entrega"
                className="mt-1 w-full resize-none rounded-lg border border-white/10 bg-[#16171a] px-3 py-2 text-[13px] text-[#f5f5f7] outline-none focus:border-[#FFD43B]"
              />
            </div>

            <div className="grid gap-3 sm:grid-cols-2">
              <div>
                <label className="text-[12px] font-medium text-[#d1d1d6]">
                  Contacto / chat (opcional)
                </label>
                <input
                  type="text"
                  maxLength={LIMITS.NOTE_CONTACT_MAX}
                  value={draftContact}
                  onChange={(e) => setDraftContact(e.target.value)}
                  placeholder="Ej. Rachel Furati"
                  className="mt-1 w-full rounded-lg border border-white/10 bg-[#16171a] px-3 py-2 text-[13px] text-[#f5f5f7] outline-none focus:border-[#FFD43B]"
                />
              </div>

              <div>
                <label className="text-[12px] font-medium text-[#d1d1d6]">Cuenta</label>
                <select
                  value={draftScope}
                  onChange={(e) => setDraftScope(e.target.value as QuickReplyScope)}
                  className="mt-1 w-full rounded-lg border border-white/10 bg-[#16171a] px-3 py-2 text-[13px] text-[#f5f5f7] outline-none focus:border-[#FFD43B]"
                >
                  <option value="all">Todas las cuentas</option>
                  <option value="whatsapp1">{accountLabels.whatsapp1}</option>
                  <option value="whatsapp2">{accountLabels.whatsapp2}</option>
                  <option value="whatsapp3">{accountLabels.whatsapp3}</option>
                </select>
              </div>
            </div>

            <div className="rounded-lg border border-white/[0.08] bg-[#16171a] p-3">
              <div className="flex items-center justify-between gap-2">
                <label className="flex cursor-pointer items-center gap-2 text-[12.5px] font-medium text-[#f5f5f7]">
                  <input
                    type="checkbox"
                    checked={hasReminder}
                    onChange={(e) => setHasReminder(e.target.checked)}
                    className="h-4 w-4 rounded border-white/20 accent-[#FFD43B]"
                  />
                  <AlarmClock className="h-3.5 w-3.5 text-[#FFD43B]" />
                  Programar recordatorio
                </label>
                {hasReminder && (
                  <input
                    type="datetime-local"
                    value={draftReminderLocal}
                    onChange={(e) => setDraftReminderLocal(e.target.value)}
                    className="rounded-md border border-white/10 bg-[#1d1f23] px-2.5 py-1 text-[12px] text-[#f5f5f7] outline-none focus:border-[#FFD43B]"
                  />
                )}
              </div>
            </div>

            <div className="flex justify-end gap-2 pt-1">
              <button
                type="button"
                onClick={() => {
                  setShowForm(false);
                  setEditingId(null);
                }}
                className="rounded-lg border border-white/10 px-3 py-1.5 text-[12px] text-[#d1d1d6] hover:bg-white/[0.06]"
              >
                Cancelar
              </button>
              <button
                type="submit"
                disabled={!draftText.trim()}
                className="rounded-lg bg-[#FFD43B] px-4 py-1.5 text-[12px] font-semibold text-[#1f1600] hover:opacity-90 disabled:opacity-45"
              >
                Guardar nota
              </button>
            </div>
          </form>
        ) : (
          <>
            <div className="mt-3 flex flex-wrap items-center gap-2">
              <div className="relative min-w-[160px] flex-1">
                <Search className="pointer-events-none absolute left-2.5 top-1/2 h-3.5 w-3.5 -translate-y-1/2 text-[#98989f]" />
                <input
                  type="text"
                  value={search}
                  onChange={(e) => setSearch(e.target.value)}
                  placeholder="Buscar nota o contacto..."
                  className="w-full rounded-lg border border-white/10 bg-[#16171a] py-1.5 pl-8 pr-3 text-[12.5px] text-[#f5f5f7] outline-none focus:border-white/25"
                />
              </div>

              <div className="flex rounded-lg border border-white/10 bg-[#16171a] p-0.5 text-[11.5px]">
                <button
                  type="button"
                  onClick={() => setFilterMode('account')}
                  className={`rounded-md px-2.5 py-1 transition-colors ${
                    filterMode === 'account'
                      ? 'bg-white/15 font-medium text-white'
                      : 'text-[#98989f] hover:text-white'
                  }`}
                >
                  {accountLabels[activeTab]}
                </button>
                <button
                  type="button"
                  onClick={() => setFilterMode('pending')}
                  className={`rounded-md px-2.5 py-1 transition-colors ${
                    filterMode === 'pending'
                      ? 'bg-white/15 font-medium text-white'
                      : 'text-[#98989f] hover:text-white'
                  }`}
                >
                  Pendientes
                </button>
                <button
                  type="button"
                  onClick={() => setFilterMode('all')}
                  className={`rounded-md px-2.5 py-1 transition-colors ${
                    filterMode === 'all'
                      ? 'bg-white/15 font-medium text-white'
                      : 'text-[#98989f] hover:text-white'
                  }`}
                >
                  Todas
                </button>
              </div>
            </div>

            <div className="mt-3 flex-1 space-y-2 overflow-y-auto pr-1">
              {filteredNotes.length === 0 ? (
                <div className="rounded-lg border border-dashed border-white/10 p-6 text-center text-[12.5px] text-[#98989f]">
                  No hay notas guardadas en esta vista.
                </div>
              ) : (
                filteredNotes.map((note) => {
                  const isDue =
                    !note.isDone && note.reminderAtMs > 0 && note.reminderAtMs <= Date.now();
                  return (
                    <div
                      key={note.id}
                      className={`rounded-lg border p-3 transition-colors ${
                        note.isDone
                          ? 'border-white/[0.05] bg-[#16171a]/60 opacity-65'
                          : isDue
                            ? 'border-[#FFD43B]/45 bg-[#FFD43B]/[0.06]'
                            : 'border-white/[0.08] bg-[#16171a]'
                      }`}
                    >
                      <div className="flex items-start gap-2.5">
                        <button
                          type="button"
                          onClick={() => onToggleDone(note)}
                          title={note.isDone ? 'Marcar como pendiente' : 'Completar nota'}
                          className={`mt-0.5 flex h-4 w-4 shrink-0 items-center justify-center rounded border transition-colors ${
                            note.isDone
                              ? 'border-[#25D366] bg-[#25D366] text-[#0b1f12]'
                              : 'border-white/25 bg-transparent hover:border-[#FFD43B]'
                          }`}
                        >
                          {note.isDone && <Check className="h-3 w-3 stroke-[3]" />}
                        </button>

                        <div className="min-w-0 flex-1">
                          <p
                            className={`whitespace-pre-wrap text-[12.5px] leading-relaxed ${
                              note.isDone ? 'line-through text-[#98989f]' : 'text-[#f5f5f7]'
                            }`}
                          >
                            {note.text}
                          </p>

                          <div className="mt-1.5 flex flex-wrap items-center gap-1.5 text-[10.5px]">
                            {note.contactName && (
                              <span className="inline-flex items-center gap-1 rounded bg-white/[0.08] px-1.5 py-0.5 text-[#d1d1d6]">
                                <UserRound className="h-2.5 w-2.5 text-[#3FB9FF]" />
                                {note.contactName}
                              </span>
                            )}
                            <span className="rounded bg-white/[0.06] px-1.5 py-0.5 text-[#98989f]">
                              {scopeLabel(note.scope)}
                            </span>
                            {note.reminderAtMs > 0 && (
                              <span
                                className={`inline-flex items-center gap-1 rounded px-1.5 py-0.5 ${
                                  isDue
                                    ? 'bg-[#FFD43B]/20 font-medium text-[#FFD43B]'
                                    : 'bg-white/[0.06] text-[#d1d1d6]'
                                }`}
                              >
                                <AlarmClock className="h-2.5 w-2.5" />
                                {formatReminderLabel(note.reminderAtMs)}
                              </span>
                            )}
                          </div>
                        </div>

                        <div className="flex shrink-0 items-center gap-0.5">
                          <button
                            type="button"
                            onClick={() => startEdit(note)}
                            title="Editar"
                            className="rounded-md p-1.5 text-[#98989f] hover:bg-white/[0.08] hover:text-white"
                          >
                            <Pencil className="h-3.5 w-3.5" />
                          </button>
                          <button
                            type="button"
                            onClick={() => onDeleteNote(note.id)}
                            title="Eliminar"
                            className="rounded-md p-1.5 text-[#98989f] hover:bg-red-500/15 hover:text-red-300"
                          >
                            <Trash2 className="h-3.5 w-3.5" />
                          </button>
                        </div>
                      </div>
                    </div>
                  );
                })
              )}
            </div>
          </>
        )}
      </div>
    </div>
  );
}
