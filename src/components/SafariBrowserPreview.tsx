import {useState} from 'react';
import {
  ChevronLeft,
  ChevronRight,
  Globe,
  Lock,
  Plus,
  RotateCw,
  Search,
  Star,
  Trash2,
  X,
} from 'lucide-react';

interface BookmarkItem {
  id: string;
  title: string;
  url: string;
  color: string;
}

const DEFAULT_BOOKMARKS: BookmarkItem[] = [
  {id: 'google', title: 'Google', url: 'https://www.google.com', color: '#0A84FF'},
  {id: 'apple', title: 'Apple', url: 'https://www.apple.com', color: '#5856D6'},
  {id: 'github', title: 'GitHub', url: 'https://github.com', color: '#32363F'},
  {id: 'wikipedia', title: 'Wikipedia', url: 'https://es.wikipedia.org', color: '#30B0C7'},
  {id: 'drive', title: 'Google Drive', url: 'https://drive.google.com', color: '#30D158'},
  {id: 'translate', title: 'Traductor', url: 'https://translate.google.com', color: '#FF9F0A'},
  {id: 'youtube', title: 'YouTube', url: 'https://www.youtube.com', color: '#FF453A'},
  {id: 'maps', title: 'Maps', url: 'https://maps.google.com', color: '#AF52DE'},
];

function resolveAddress(raw: string): string {
  const trimmed = raw.trim();
  if (!trimmed) return '';
  const lower = trimmed.toLowerCase();
  if (lower.startsWith('http://') || lower.startsWith('https://')) {
    return trimmed;
  }
  if (!trimmed.includes(' ') && (trimmed.includes('.') || lower.startsWith('localhost'))) {
    return lower.startsWith('localhost') ? `http://${trimmed}` : `https://${trimmed}`;
  }
  return `https://www.google.com/search?q=${encodeURIComponent(trimmed)}`;
}

function getHost(url: string): string {
  try {
    const host = new URL(url).hostname;
    return host.startsWith('www.') ? host.slice(4) : host;
  } catch {
    return url;
  }
}

export function SafariBrowserPreview() {
  const [bookmarks, setBookmarks] = useState<BookmarkItem[]>(DEFAULT_BOOKMARKS);
  const [tabs, setTabs] = useState<Array<{id: string; title: string; url: string}>>([
    {id: 'tab-1', title: 'Página de inicio', url: ''},
  ]);
  const [activeTabId, setActiveTabId] = useState('tab-1');
  const [addressDraft, setAddressDraft] = useState('');
  const [isEditingAddress, setIsEditingAddress] = useState(false);
  const [newFavTitle, setNewFavTitle] = useState('');
  const [newFavUrl, setNewFavUrl] = useState('');
  const [addingFav, setAddingFav] = useState(false);

  const activeTab = tabs.find((t) => t.id === activeTabId) ?? tabs[0];

  const navigateTab = (rawInput: string) => {
    const resolved = resolveAddress(rawInput);
    if (!resolved) {
      setTabs((prev) =>
        prev.map((t) => (t.id === activeTab.id ? {...t, title: 'Página de inicio', url: ''} : t)),
      );
      setIsEditingAddress(false);
      return;
    }
    const host = getHost(resolved);
    setTabs((prev) => prev.map((t) => (t.id === activeTab.id ? {...t, title: host, url: resolved} : t)));
    setAddressDraft(resolved);
    setIsEditingAddress(false);
  };

  const handleAddTab = () => {
    const id = `tab-${Date.now()}`;
    setTabs((prev) => [...prev, {id, title: 'Página de inicio', url: ''}]);
    setActiveTabId(id);
    setAddressDraft('');
    setIsEditingAddress(true);
  };

  const handleCloseTab = (id: string) => {
    if (tabs.length === 1) {
      setTabs([{id: tabs[0].id, title: 'Página de inicio', url: ''}]);
      setAddressDraft('');
      return;
    }
    const idx = tabs.findIndex((t) => t.id === id);
    const next = tabs.filter((t) => t.id !== id);
    setTabs(next);
    if (activeTabId === id && next.length > 0) {
      setActiveTabId(next[Math.min(idx, next.length - 1)].id);
    }
  };

  const handleAddBookmark = (e: React.FormEvent) => {
    e.preventDefault();
    const resolved = resolveAddress(newFavUrl);
    if (!resolved) return;
    const host = getHost(resolved);
    setBookmarks((prev) => [
      ...prev,
      {
        id: `bm-${Date.now()}`,
        title: newFavTitle.trim() || host,
        url: resolved,
        color: '#0A84FF',
      },
    ]);
    setNewFavTitle('');
    setNewFavUrl('');
    setAddingFav(false);
  };

  return (
    <div className="flex h-full flex-col bg-[#16171a] text-[#f5f5f7]">
      {/* Safari Toolbar */}
      <div className="flex h-[42px] shrink-0 items-center justify-between gap-3 border-b border-white/[0.08] bg-[#1d1f23] px-3">
        <div className="flex items-center gap-1">
          <button
            type="button"
            disabled={!activeTab.url}
            onClick={() => navigateTab('')}
            title="Página de inicio"
            className="flex h-7 w-7 items-center justify-center rounded-md text-[#98989f] hover:bg-white/[0.08] hover:text-white disabled:opacity-35"
          >
            <ChevronLeft className="h-4 w-4" />
          </button>
          <button
            type="button"
            disabled
            title="Adelante"
            className="flex h-7 w-7 items-center justify-center rounded-md text-[#98989f] opacity-35"
          >
            <ChevronRight className="h-4 w-4" />
          </button>
        </div>

        <form
          onSubmit={(e) => {
            e.preventDefault();
            navigateTab(addressDraft);
          }}
          className="relative flex h-7 w-full max-w-xl items-center rounded-lg border border-white/[0.14] bg-[#2a2d33]/80 px-2.5 focus-within:border-[#0A84FF] focus-within:bg-[#191b1f]"
        >
          {activeTab.url && !isEditingAddress ? (
            <button
              type="button"
              onClick={() => {
                setAddressDraft(activeTab.url);
                setIsEditingAddress(true);
              }}
              className="flex w-full items-center justify-center gap-1.5 text-xs font-medium text-[#f5f5f7]"
            >
              <Lock className="h-3 w-3 text-[#98989f]" />
              <span className="truncate">{getHost(activeTab.url)}</span>
            </button>
          ) : (
            <div className="flex w-full items-center gap-2">
              <Search className="h-3.5 w-3.5 shrink-0 text-[#98989f]" />
              <input
                type="text"
                value={addressDraft}
                onFocus={() => setIsEditingAddress(true)}
                onBlur={() => setIsEditingAddress(false)}
                onChange={(e) => setAddressDraft(e.target.value)}
                placeholder="Buscar o escribir un sitio web"
                className="w-full bg-transparent text-xs text-[#f5f5f7] placeholder:text-[#98989f] focus:outline-none"
              />
            </div>
          )}
          {activeTab.url && (
            <button
              type="button"
              onClick={() => navigateTab(activeTab.url)}
              title="Recargar"
              className="ml-1.5 text-[#98989f] hover:text-white"
            >
              <RotateCw className="h-3 w-3" />
            </button>
          )}
        </form>

        <div className="flex items-center gap-1">
          <button
            type="button"
            onClick={handleAddTab}
            title="Nueva pestaña"
            className="flex h-7 w-7 items-center justify-center rounded-md text-[#f5f5f7]/85 hover:bg-white/[0.08]"
          >
            <Plus className="h-4 w-4" />
          </button>
        </div>
      </div>

      {/* Conditional Tab Strip (shown only when 2+ tabs exist) */}
      {tabs.length > 1 && (
        <div className="flex h-[30px] shrink-0 items-center gap-1 border-b border-white/[0.08] bg-[#181a1e] px-2 overflow-x-auto">
          {tabs.map((tab) => {
            const selected = tab.id === activeTab.id;
            return (
              <div
                key={tab.id}
                onClick={() => setActiveTabId(tab.id)}
                className={`group flex h-6 min-w-[140px] max-w-[210px] flex-1 cursor-pointer items-center justify-between gap-2 rounded-md px-2 text-[11.5px] ${
                  selected
                    ? 'border border-white/[0.12] bg-[#2a2d33] text-[#f5f5f7]'
                    : 'text-[#98989f] hover:bg-white/[0.05]'
                }`}
              >
                <button
                  type="button"
                  onClick={(e) => {
                    e.stopPropagation();
                    handleCloseTab(tab.id);
                  }}
                  className="opacity-0 group-hover:opacity-100 hover:text-white"
                  aria-label="Cerrar pestaña"
                >
                  <X className="h-3 w-3" />
                </button>
                <span className="flex items-center gap-1.5 truncate">
                  <Globe className="h-3 w-3 shrink-0 text-[#98989f]" />
                  <span className="truncate">{tab.title}</span>
                </span>
                <span className="w-3" />
              </div>
            );
          })}
        </div>
      )}

      {/* Viewport */}
      <div className="flex-1 overflow-y-auto bg-radial-[at_top] from-[#0A84FF]/10 via-[#16171a] to-[#16171a] p-8">
        <div className="mx-auto max-w-3xl space-y-8">
          {activeTab.url ? (
            <div className="rounded-xl border border-white/[0.08] bg-[#1d1f23] p-6">
              <div className="flex flex-wrap items-center justify-between gap-4 border-b border-white/[0.08] pb-4">
                <div>
                  <h2 className="text-base font-semibold text-[#f5f5f7]">{getHost(activeTab.url)}</h2>
                  <p className="mt-0.5 font-mono text-xs text-[#98989f]">{activeTab.url}</p>
                </div>
                <div className="flex items-center gap-2">
                  <button
                    type="button"
                    onClick={() => navigateTab('')}
                    className="rounded-md border border-white/[0.12] px-3 py-1.5 text-xs font-medium text-[#f5f5f7] hover:bg-white/[0.06]"
                  >
                    Página de inicio
                  </button>
                  <a
                    href={activeTab.url}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="rounded-md bg-[#0A84FF] px-3.5 py-1.5 text-xs font-medium text-white hover:bg-[#0A84FF]/90"
                  >
                    Abrir sitio
                  </a>
                </div>
              </div>
              <p className="mt-4 text-xs leading-relaxed text-[#98989f]">
                En la app nativa de macOS (<span className="text-[#f5f5f7]">Organiza.app</span>), este navegador ejecuta un <span className="text-[#f5f5f7]">WKWebView</span> real por pestaña con cookies compartidas de sesión, gestos de trackpad, búsqueda en página (⌘F), barra de favoritos y descargas automáticas en Descargas.
              </p>
            </div>
          ) : (
            <div>
              <div className="mb-4 flex items-center justify-between">
                <h2 className="text-lg font-bold tracking-tight text-[#f5f5f7]">Favoritos</h2>
                <button
                  type="button"
                  onClick={() => setAddingFav((v) => !v)}
                  className="inline-flex items-center gap-1 text-xs font-medium text-[#98989f] hover:text-white"
                >
                  <Plus className="h-3.5 w-3.5" />
                  Añadir favorito
                </button>
              </div>

              {addingFav && (
                <form
                  onSubmit={handleAddBookmark}
                  className="mb-5 flex flex-wrap items-center gap-2 rounded-lg border border-white/[0.08] bg-[#1d1f23] p-3"
                >
                  <input
                    type="text"
                    value={newFavTitle}
                    onChange={(e) => setNewFavTitle(e.target.value)}
                    placeholder="Nombre"
                    className="w-40 rounded-md border border-white/[0.1] bg-[#16171a] px-2.5 py-1.5 text-xs text-[#f5f5f7] focus:outline-none"
                  />
                  <input
                    type="text"
                    value={newFavUrl}
                    onChange={(e) => setNewFavUrl(e.target.value)}
                    placeholder="https://ejemplo.com"
                    className="min-w-[200px] flex-1 rounded-md border border-white/[0.1] bg-[#16171a] px-2.5 py-1.5 text-xs text-[#f5f5f7] focus:outline-none"
                  />
                  <button
                    type="submit"
                    className="rounded-md bg-[#0A84FF] px-3 py-1.5 text-xs font-medium text-white"
                  >
                    Guardar
                  </button>
                </form>
              )}

              <div className="grid grid-cols-4 gap-5 sm:grid-cols-6">
                {bookmarks.map((bm) => (
                  <div key={bm.id} className="group relative flex flex-col items-center gap-2">
                    <button
                      type="button"
                      onClick={() => navigateTab(bm.url)}
                      className="flex h-16 w-16 items-center justify-center rounded-[15px] border border-white/20 text-2xl font-bold text-white shadow-md transition-transform hover:scale-[1.03]"
                      style={{backgroundColor: bm.color}}
                    >
                      {bm.title.slice(0, 1).toUpperCase()}
                    </button>
                    <span className="max-w-full truncate text-xs font-medium text-[#f5f5f7]/90">
                      {bm.title}
                    </span>
                    <button
                      type="button"
                      onClick={() => setBookmarks((prev) => prev.filter((item) => item.id !== bm.id))}
                      title="Quitar favorito"
                      className="absolute -top-1.5 right-1 hidden rounded-full bg-[#1d1f23] p-1 text-[#98989f] shadow group-hover:flex hover:text-red-400"
                    >
                      <Trash2 className="h-3 w-3" />
                    </button>
                  </div>
                ))}
              </div>

              <div className="mt-10 rounded-lg border border-white/[0.08] bg-[#1d1f23]/70 p-4 text-xs text-[#98989f]">
                <div className="flex items-center gap-2 font-medium text-[#f5f5f7]">
                  <Star className="h-3.5 w-3.5 text-amber-400" />
                  <span>Navegador integrado estilo Safari</span>
                </div>
                <p className="mt-1 leading-relaxed">
                  En tu Mac dispones de pestañas múltiples reales, barra inteligente de dominio, favoritos, historial, búsqueda en página (⌘F), zoom (⌘+/⌘-) y descargas directas a la carpeta Descargas.
                </p>
              </div>
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
