import React, {useMemo, useState} from 'react';
import {Check, Copy, Pencil, Plus, Search, Trash2, X, Zap} from 'lucide-react';
import {LIMITS} from '../firestoreSync';
import {QuickReplyScope, QuickReplyTemplate, TabId} from '../types';

interface QuickRepliesModalProps {
  open: boolean;
  activeTab: TabId;
  accountLabels: Record<TabId, string>;
  replies: QuickReplyTemplate[];
  isCloudConnected: boolean;
  onClose: () => void;
  onSaveReply: (reply: QuickReplyTemplate) => void;
  onDeleteReply: (id: string) => void;
}

export function QuickRepliesModal({
  open,
  activeTab,
  accountLabels,
  replies,
  isCloudConnected,
  onClose,
  onSaveReply,
  onDeleteReply,
}: QuickRepliesModalProps) {
  const [search, setSearch] = useState('');
  const [scopeFilter, setScopeFilter] = useState<'active' | 'all'>('active');
  const [editingId, setEditingId] = useState<string | null>(null);
  const [draftTitle, setDraftTitle] = useState('');
  const [draftBody, setDraftBody] = useState('');
  const [draftScope, setDraftScope] = useState<QuickReplyScope>('all');
  const [showForm, setShowForm] = useState(false);
  const [copiedId, setCopiedId] = useState<string | null>(null);

  const filteredReplies = useMemo(() => {
    const q = search.trim().toLowerCase();
    return replies.filter((item) => {
      if (scopeFilter === 'active' && item.scope !== 'all' && item.scope !== activeTab) {
        return false;
      }
      if (!q) return true;
      return (
        item.title.toLowerCase().includes(q) ||
        item.body.toLowerCase().includes(q)
      );
    });
  }, [replies, scopeFilter, activeTab, search]);

  if (!open) return null;

  const startNew = () => {
    setEditingId(null);
    setDraftTitle('');
    setDraftBody('');
    setDraftScope('all');
    setShowForm(true);
  };

  const startEdit = (item: QuickReplyTemplate) => {
    setEditingId(item.id);
    setDraftTitle(item.title);
    setDraftBody(item.body);
    setDraftScope(item.scope);
    setShowForm(true);
  };

  const handleSave = (e: React.FormEvent) => {
    e.preventDefault();
    const title = draftTitle.trim().slice(0, LIMITS.QUICK_REPLY_TITLE_MAX);
    const body = draftBody.trim().slice(0, LIMITS.QUICK_REPLY_BODY_MAX);
    if (!title || !body) return;
    onSaveReply({
      id: editingId || `qr_${Date.now()}`,
      title,
      body,
      scope: draftScope,
    });
    setShowForm(false);
    setEditingId(null);
  };

  const handleCopy = async (item: QuickReplyTemplate) => {
    try {
      await navigator.clipboard.writeText(item.body);
      setCopiedId(item.id);
      window.setTimeout(() => setCopiedId(null), 1600);
    } catch {
      // Ignore clipboard failures
    }
  };

  const scopeLabel = (scope: QuickReplyScope) =>
    scope === 'all' ? 'Todas las cuentas' : accountLabels[scope];

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4 backdrop-blur-sm"
      role="dialog"
      aria-modal="true"
    >
      <div className="flex max-h-[85vh] w-full max-w-lg flex-col rounded-xl border border-white/10 bg-[#1d1f23] p-5 text-[#f5f5f7] shadow-2xl">
        <div className="flex items-center justify-between border-b border-white/[0.08] pb-3">
          <div className="flex items-center gap-2">
            <Zap className="h-4 w-4 text-[#FFB340]" />
            <div>
              <h2 className="text-[15px] font-semibold">Respuestas rápidas</h2>
              <p className="text-[11px] text-[#98989f]">
                {isCloudConnected
                  ? 'Sincronizadas con Firebase entre tus Macs'
                  : 'Guardadas localmente (conecta Firebase para sincronizar)'}
              </p>
            </div>
          </div>
          <div className="flex items-center gap-1.5">
            {!showForm && (
              <button
                type="button"
                onClick={startNew}
                className="flex items-center gap-1 rounded-lg bg-[#25D366] px-2.5 py-1.5 text-[12px] font-semibold text-[#0b1f12] hover:opacity-90"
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
              <label className="text-[12px] font-medium text-[#d1d1d6]">Título</label>
              <input
                type="text"
                autoFocus
                maxLength={LIMITS.QUICK_REPLY_TITLE_MAX}
                value={draftTitle}
                onChange={(e) => setDraftTitle(e.target.value)}
                placeholder="Ej. Datos bancarios"
                className="mt-1 w-full rounded-lg border border-white/10 bg-[#16171a] px-3 py-2 text-[13px] text-[#f5f5f7] outline-none focus:border-[#FFB340]"
              />
            </div>

            <div>
              <label className="text-[12px] font-medium text-[#d1d1d6]">Cuenta</label>
              <select
                value={draftScope}
                onChange={(e) => setDraftScope(e.target.value as QuickReplyScope)}
                className="mt-1 w-full rounded-lg border border-white/10 bg-[#16171a] px-3 py-2 text-[13px] text-[#f5f5f7] outline-none focus:border-[#FFB340]"
              >
                <option value="all">Todas las cuentas</option>
                <option value="whatsapp1">{accountLabels.whatsapp1}</option>
                <option value="whatsapp2">{accountLabels.whatsapp2}</option>
                <option value="whatsapp3">{accountLabels.whatsapp3}</option>
              </select>
            </div>

            <div>
              <label className="text-[12px] font-medium text-[#d1d1d6]">Mensaje</label>
              <textarea
                rows={4}
                maxLength={LIMITS.QUICK_REPLY_BODY_MAX}
                value={draftBody}
                onChange={(e) => setDraftBody(e.target.value)}
                placeholder="Escribe el texto completo de la plantilla..."
                className="mt-1 w-full resize-none rounded-lg border border-white/10 bg-[#16171a] px-3 py-2 text-[13px] text-[#f5f5f7] outline-none focus:border-[#FFB340]"
              />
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
                className="rounded-lg bg-[#FFB340] px-4 py-1.5 text-[12px] font-semibold text-[#1a1200] hover:opacity-90"
              >
                Guardar plantilla
              </button>
            </div>
          </form>
        ) : (
          <>
            <div className="mt-3 flex items-center gap-2">
              <div className="relative flex-1">
                <Search className="pointer-events-none absolute left-2.5 top-1/2 h-3.5 w-3.5 -translate-y-1/2 text-[#98989f]" />
                <input
                  type="text"
                  value={search}
                  onChange={(e) => setSearch(e.target.value)}
                  placeholder="Buscar plantilla..."
                  className="w-full rounded-lg border border-white/10 bg-[#16171a] py-1.5 pl-8 pr-3 text-[12.5px] text-[#f5f5f7] outline-none focus:border-white/25"
                />
              </div>

              <div className="flex rounded-lg border border-white/10 bg-[#16171a] p-0.5 text-[11.5px]">
                <button
                  type="button"
                  onClick={() => setScopeFilter('active')}
                  className={`rounded-md px-2.5 py-1 transition-colors ${
                    scopeFilter === 'active'
                      ? 'bg-white/15 font-medium text-white'
                      : 'text-[#98989f] hover:text-white'
                  }`}
                >
                  {accountLabels[activeTab]}
                </button>
                <button
                  type="button"
                  onClick={() => setScopeFilter('all')}
                  className={`rounded-md px-2.5 py-1 transition-colors ${
                    scopeFilter === 'all'
                      ? 'bg-white/15 font-medium text-white'
                      : 'text-[#98989f] hover:text-white'
                  }`}
                >
                  Todas
                </button>
              </div>
            </div>

            <div className="mt-3 flex-1 space-y-2 overflow-y-auto pr-1">
              {filteredReplies.length === 0 ? (
                <div className="rounded-lg border border-dashed border-white/10 p-6 text-center text-[12.5px] text-[#98989f]">
                  No hay respuestas rápidas que coincidan.
                </div>
              ) : (
                filteredReplies.map((item) => (
                  <div
                    key={item.id}
                    className="rounded-lg border border-white/[0.08] bg-[#16171a] p-3"
                  >
                    <div className="flex items-start justify-between gap-2">
                      <div className="min-w-0">
                        <div className="flex items-center gap-2">
                          <span className="truncate text-[13px] font-semibold text-[#f5f5f7]">
                            {item.title}
                          </span>
                          <span className="rounded bg-white/[0.07] px-1.5 py-0.5 text-[10px] text-[#98989f]">
                            {scopeLabel(item.scope)}
                          </span>
                        </div>
                        <p className="mt-1 whitespace-pre-wrap text-[12px] leading-relaxed text-[#d1d1d6]">
                          {item.body}
                        </p>
                      </div>

                      <div className="flex shrink-0 items-center gap-1">
                        <button
                          type="button"
                          onClick={() => handleCopy(item)}
                          title="Copiar texto"
                          className="flex items-center gap-1 rounded-md border border-white/10 bg-[#2a2d33] px-2 py-1 text-[11px] font-medium text-[#f5f5f7] hover:bg-white/15"
                        >
                          {copiedId === item.id ? (
                            <>
                              <Check className="h-3 w-3 text-[#25D366]" />
                              Copiado
                            </>
                          ) : (
                            <>
                              <Copy className="h-3 w-3" />
                              Copiar
                            </>
                          )}
                        </button>
                        <button
                          type="button"
                          onClick={() => startEdit(item)}
                          title="Editar"
                          className="rounded-md p-1.5 text-[#98989f] hover:bg-white/[0.08] hover:text-white"
                        >
                          <Pencil className="h-3.5 w-3.5" />
                        </button>
                        <button
                          type="button"
                          onClick={() => onDeleteReply(item.id)}
                          title="Eliminar"
                          className="rounded-md p-1.5 text-[#98989f] hover:bg-red-500/15 hover:text-red-300"
                        >
                          <Trash2 className="h-3.5 w-3.5" />
                        </button>
                      </div>
                    </div>
                  </div>
                ))
              )}
            </div>
          </>
        )}
      </div>
    </div>
  );
}
