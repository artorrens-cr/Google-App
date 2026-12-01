import React, {useEffect, useMemo, useRef, useState} from 'react';
import {
  Check,
  Copy,
  Search,
  StickyNote,
  X,
  Zap,
} from 'lucide-react';
import {
  AccountColorKey,
  getAccountColorMeta,
  QuickReplyTemplate,
  TabId,
  WorkspaceNote,
} from '../types';

interface GlobalSearchModalProps {
  open: boolean;
  accountLabels: Record<TabId, string>;
  accountColors: Record<TabId, AccountColorKey>;
  unreadCounts: Record<TabId, number>;
  notes: WorkspaceNote[];
  quickReplies: QuickReplyTemplate[];
  onClose: () => void;
  onSelectTab: (tab: TabId) => void;
  onOpenNotes: () => void;
  onOpenQuickReplies: () => void;
  onToggleNoteDone: (note: WorkspaceNote) => void;
}

type SearchResultItem =
  | {
      kind: 'account';
      id: string;
      tab: TabId;
      title: string;
      subtitle: string;
      unread: number;
    }
  | {
      kind: 'note';
      id: string;
      note: WorkspaceNote;
      tab: TabId | null;
      title: string;
      subtitle: string;
    }
  | {
      kind: 'reply';
      id: string;
      reply: QuickReplyTemplate;
      tab: TabId | null;
      title: string;
      subtitle: string;
    };

export function GlobalSearchModal({
  open,
  accountLabels,
  accountColors,
  unreadCounts,
  notes,
  quickReplies,
  onClose,
  onSelectTab,
  onOpenNotes,
  onOpenQuickReplies,
  onToggleNoteDone,
}: GlobalSearchModalProps) {
  const [query, setQuery] = useState('');
  const [scopeFilter, setScopeFilter] = useState<'all' | TabId>('all');
  const [selectedIndex, setSelectedIndex] = useState(0);
  const [copiedId, setCopiedId] = useState<string | null>(null);
  const inputRef = useRef<HTMLInputElement | null>(null);

  useEffect(() => {
    if (open) {
      setQuery('');
      setSelectedIndex(0);
      window.setTimeout(() => {
        inputRef.current?.focus();
      }, 30);
    }
  }, [open]);

  const results = useMemo<SearchResultItem[]>(() => {
    const q = query.trim().toLowerCase();
    const items: SearchResultItem[] = [];

    const tabs: TabId[] = ['whatsapp1', 'whatsapp2', 'whatsapp3'];
    for (const tab of tabs) {
      if (scopeFilter !== 'all' && scopeFilter !== tab) continue;
      const label = accountLabels[tab];
      if (!q || label.toLowerCase().includes(q) || tab.includes(q) || 'whatsapp'.includes(q)) {
        items.push({
          kind: 'account',
          id: `acc-${tab}`,
          tab,
          title: label,
          subtitle: 'Abrir cuenta en el panel principal',
          unread: unreadCounts[tab] ?? 0,
        });
      }
    }

    for (const note of notes) {
      if (scopeFilter !== 'all' && note.scope !== 'all' && note.scope !== scopeFilter) continue;
      const hay = `${note.contactName} ${note.text}`.toLowerCase();
      if (!q || hay.includes(q)) {
        const tab = note.scope === 'all' ? null : note.scope;
        items.push({
          kind: 'note',
          id: `note-${note.id}`,
          note,
          tab,
          title: note.contactName ? `${note.contactName} · Nota` : 'Nota sincronizada',
          subtitle: note.text,
        });
      }
    }

    for (const reply of quickReplies) {
      if (scopeFilter !== 'all' && reply.scope !== 'all' && reply.scope !== scopeFilter) continue;
      const hay = `${reply.title} ${reply.body}`.toLowerCase();
      if (!q || hay.includes(q)) {
        const tab = reply.scope === 'all' ? null : reply.scope;
        items.push({
          kind: 'reply',
          id: `qr-${reply.id}`,
          reply,
          tab,
          title: reply.title,
          subtitle: reply.body,
        });
      }
    }

    return items.slice(0, 24);
  }, [query, scopeFilter, accountLabels, unreadCounts, notes, quickReplies]);

  useEffect(() => {
    setSelectedIndex(0);
  }, [query, scopeFilter]);

  if (!open) return null;

  const activateItem = async (item: SearchResultItem) => {
    if (item.kind === 'account') {
      onSelectTab(item.tab);
      onClose();
      return;
    }
    if (item.kind === 'note') {
      if (item.tab) onSelectTab(item.tab);
      onClose();
      onOpenNotes();
      return;
    }
    if (item.kind === 'reply') {
      try {
        await navigator.clipboard.writeText(item.reply.body);
        setCopiedId(item.id);
        window.setTimeout(() => setCopiedId(null), 1200);
      } catch {
        onClose();
        onOpenQuickReplies();
      }
    }
  };

  const handleKeyDown = (e: React.KeyboardEvent) => {
    if (e.key === 'Escape') {
      e.preventDefault();
      onClose();
      return;
    }
    if (e.key === 'ArrowDown') {
      e.preventDefault();
      setSelectedIndex((prev) => (results.length > 0 ? (prev + 1) % results.length : 0));
      return;
    }
    if (e.key === 'ArrowUp') {
      e.preventDefault();
      setSelectedIndex((prev) => (results.length > 0 ? (prev - 1 + results.length) % results.length : 0));
      return;
    }
    if (e.key === 'Enter' && results[selectedIndex]) {
      e.preventDefault();
      void activateItem(results[selectedIndex]);
    }
  };

  return (
    <div
      className="fixed inset-0 z-50 flex items-start justify-center bg-black/75 px-4 pt-16 backdrop-blur-sm"
      role="dialog"
      aria-modal="true"
      onClick={onClose}
    >
      <div
        className="w-full max-w-xl overflow-hidden rounded-xl border border-white/[0.12] bg-[#16171a] text-[#f5f5f7] shadow-2xl"
        onClick={(e) => e.stopPropagation()}
        onKeyDown={handleKeyDown}
      >
        {/* Search Input */}
        <div className="flex items-center gap-3 border-b border-white/[0.08] bg-[#1d1f23] px-4 py-3">
          <Search className="h-4 w-4 shrink-0 text-[#5AC8FA]" />
          <input
            ref={inputRef}
            type="text"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder="Buscar en las 3 cuentas, notas y respuestas rápidas…"
            className="min-w-0 flex-1 bg-transparent text-[13.5px] text-[#f5f5f7] placeholder-[#98989f] outline-none"
          />
          <span className="hidden rounded border border-white/10 bg-[#16171a] px-1.5 py-0.5 font-mono text-[10px] text-[#98989f] sm:inline">
            ⌘⇧K
          </span>
          <button
            type="button"
            onClick={onClose}
            className="rounded-lg p-1 text-[#98989f] hover:bg-white/[0.08] hover:text-[#f5f5f7]"
          >
            <X className="h-4 w-4" />
          </button>
        </div>

        {/* Account Scope Filter */}
        <div className="flex items-center justify-between gap-2 border-b border-white/[0.06] bg-[#16171a] px-4 py-2">
          <div className="flex items-center gap-1.5">
            {(['all', 'whatsapp1', 'whatsapp2', 'whatsapp3'] as const).map((scope) => {
              const active = scopeFilter === scope;
              const label = scope === 'all' ? 'Todas' : accountLabels[scope];
              const colorHex = scope === 'all' ? '#5AC8FA' : getAccountColorMeta(accountColors[scope]).hex;
              return (
                <button
                  key={scope}
                  type="button"
                  onClick={() => setScopeFilter(scope)}
                  className={`flex items-center gap-1.5 rounded-md px-2.5 py-1 text-[11.5px] font-medium transition-colors ${
                    active
                      ? 'bg-white/[0.13] text-[#f5f5f7] ring-1 ring-white/[0.14]'
                      : 'text-[#98989f] hover:bg-white/[0.05] hover:text-[#f5f5f7]'
                  }`}
                >
                  {scope !== 'all' && (
                    <span className="h-2 w-2 rounded-full" style={{backgroundColor: colorHex}} />
                  )}
                  {label}
                </button>
              );
            })}
          </div>
          <span className="font-mono text-[11px] text-[#98989f] tabular-nums">
            {results.length} resultados
          </span>
        </div>

        {/* Results */}
        <div className="max-h-[380px] overflow-y-auto p-2">
          {results.length === 0 ? (
            <div className="py-10 text-center text-[12.5px] text-[#98989f]">
              Sin coincidencias para "{query}".
            </div>
          ) : (
            <div className="space-y-1">
              {results.map((item, index) => {
                const isSelected = index === selectedIndex;
                const dotColor = item.tab
                  ? getAccountColorMeta(accountColors[item.tab]).hex
                  : '#98989f';
                return (
                  <div
                    key={item.id}
                    onMouseEnter={() => setSelectedIndex(index)}
                    onClick={() => void activateItem(item)}
                    className={`flex cursor-pointer items-center gap-3 rounded-lg px-3 py-2.5 transition-colors ${
                      isSelected ? 'bg-white/[0.10]' : 'hover:bg-white/[0.05]'
                    }`}
                  >
                    <div className="flex h-7 w-7 shrink-0 items-center justify-center rounded-lg border border-white/[0.08] bg-[#1d1f23]">
                      {item.kind === 'account' && (
                        <span className="h-2.5 w-2.5 rounded-full" style={{backgroundColor: dotColor}} />
                      )}
                      {item.kind === 'note' && (
                        <StickyNote className="h-3.5 w-3.5 text-[#FFD43B]" />
                      )}
                      {item.kind === 'reply' && (
                        <Zap className="h-3.5 w-3.5 text-[#FFB340]" />
                      )}
                    </div>

                    <div className="min-w-0 flex-1">
                      <div className="flex items-center gap-2">
                        <span className="truncate text-[12.5px] font-medium text-[#f5f5f7]">
                          {item.title}
                        </span>
                        {item.tab && (
                          <span className="flex items-center gap-1 text-[10.5px] text-[#98989f]">
                            <span className="h-1.5 w-1.5 rounded-full" style={{backgroundColor: dotColor}} />
                            {accountLabels[item.tab]}
                          </span>
                        )}
                      </div>
                      <div className="truncate text-[11.5px] text-[#98989f]">{item.subtitle}</div>
                    </div>

                    {item.kind === 'account' && item.unread > 0 && (
                      <span className="rounded bg-[#ff3b30] px-1.5 py-0.5 font-mono text-[10px] font-bold text-white tabular-nums">
                        {item.unread}
                      </span>
                    )}

                    {item.kind === 'note' && (
                      <button
                        type="button"
                        onClick={(e) => {
                          e.stopPropagation();
                          onToggleNoteDone(item.note);
                        }}
                        title={item.note.isDone ? 'Marcar pendiente' : 'Completar nota'}
                        className={`flex h-6 w-6 shrink-0 items-center justify-center rounded border transition-colors ${
                          item.note.isDone
                            ? 'border-[#25D366] bg-[#25D366] text-[#0b1f12]'
                            : 'border-white/20 text-transparent hover:border-white/40'
                        }`}
                      >
                        <Check className="h-3.5 w-3.5" />
                      </button>
                    )}

                    {item.kind === 'reply' && (
                      <span className="flex shrink-0 items-center gap-1 rounded border border-white/10 bg-[#1d1f23] px-2 py-0.5 text-[11px] text-[#d1d1d6]">
                        {copiedId === item.id ? (
                          <>
                            <Check className="h-3 w-3 text-[#25D366]" />
                            Copiada
                          </>
                        ) : (
                          <>
                            <Copy className="h-3 w-3" />
                            Copiar
                          </>
                        )}
                      </span>
                    )}
                  </div>
                );
              })}
            </div>
          )}
        </div>

        {/* Footer hints */}
        <div className="flex items-center justify-between border-t border-white/[0.08] bg-[#1d1f23] px-4 py-2 text-[11px] text-[#98989f]">
          <span>En la app de macOS también busca en chats activos y PDFs descargados.</span>
          <span className="font-mono">↑↓ · Enter · Esc</span>
        </div>
      </div>
    </div>
  );
}
