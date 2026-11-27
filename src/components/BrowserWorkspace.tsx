import {useEffect, useMemo, useState} from 'react';
import {
  ArrowLeft,
  ArrowRight,
  Bookmark,
  BookOpen,
  Clock,
  Compass,
  ExternalLink,
  Globe,
  History,
  LayoutGrid,
  Lock,
  PanelLeft,
  Pin,
  Plus,
  RotateCcw,
  RotateCw,
  Search,
  ShieldCheck,
  Star,
  Trash2,
  X,
} from 'lucide-react';

interface BrowserBookmark {
  id: string;
  title: string;
  url: string;
}

interface BrowserReadingItem {
  id: string;
  title: string;
  url: string;
  domain: string;
  isRead: boolean;
}

interface BrowserHistoryItem {
  id: string;
  title: string;
  url: string;
  visitedAt: string;
}

interface BrowserTabItem {
  id: string;
  title: string;
  history: string[];
  historyIndex: number;
  reloadKey: number;
  isPinned?: boolean;
  isPrivate?: boolean;
}

type SidebarSection = 'bookmarks' | 'reading' | 'history';

const BOOKMARKS_KEY = 'organiza_browser_bookmarks';
const READING_LIST_KEY = 'organiza_browser_reading_list';
const HISTORY_KEY = 'organiza_browser_history';

const DEFAULT_BOOKMARKS: BrowserBookmark[] = [
  {id: 'bm_google', title: 'Google', url: 'https://www.google.com'},
  {id: 'bm_drive', title: 'Google Drive', url: 'https://drive.google.com'},
  {id: 'bm_docs', title: 'Google Docs', url: 'https://docs.google.com'},
  {id: 'bm_calendar', title: 'Calendar', url: 'https://calendar.google.com'},
  {id: 'bm_github', title: 'GitHub', url: 'https://github.com'},
];

function normalizeBrowserInput(raw: string): string {
  const trimmed = raw.trim();
  if (!trimmed || trimmed === 'organiza://start') return 'organiza://start';
  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
    return trimmed;
  }
  const hasWhitespace = /\s/.test(trimmed);
  const isLocal = trimmed.startsWith('localhost') || trimmed.startsWith('127.0.0.1');
  if (isLocal) return `http://${trimmed}`;
  if (!hasWhitespace && trimmed.includes('.')) return `https://${trimmed}`;
  return `https://www.google.com/search?q=${encodeURIComponent(trimmed)}`;
}

function getTitleFromUrl(url: string): string {
  if (url === 'organiza://start') return 'Página de inicio';
  try {
    const parsed = new URL(url);
    return parsed.hostname.replace(/^www\./, '') || url;
  } catch {
    return 'Nueva pestaña';
  }
}

export function BrowserWorkspace() {
  const [bookmarks, setBookmarks] = useState<BrowserBookmark[]>(() => {
    try {
      const saved = localStorage.getItem(BOOKMARKS_KEY);
      if (saved) {
        const parsed = JSON.parse(saved) as BrowserBookmark[];
        if (Array.isArray(parsed)) return parsed;
      }
    } catch {
      // Ignore parse errors
    }
    return DEFAULT_BOOKMARKS;
  });

  const [readingList, setReadingList] = useState<BrowserReadingItem[]>(() => {
    try {
      const saved = localStorage.getItem(READING_LIST_KEY);
      if (saved) {
        const parsed = JSON.parse(saved) as BrowserReadingItem[];
        if (Array.isArray(parsed)) return parsed;
      }
    } catch {
      // Ignore parse errors
    }
    return [];
  });

  const [historyList, setHistoryList] = useState<BrowserHistoryItem[]>(() => {
    try {
      const saved = localStorage.getItem(HISTORY_KEY);
      if (saved) {
        const parsed = JSON.parse(saved) as BrowserHistoryItem[];
        if (Array.isArray(parsed)) return parsed;
      }
    } catch {
      // Ignore parse errors
    }
    return [];
  });

  const [closedTabs, setClosedTabs] = useState<string[]>([]);
  const [showSidebar, setShowSidebar] = useState(false);
  const [sidebarSection, setSidebarSection] = useState<SidebarSection>('bookmarks');
  const [sidebarSearch, setSidebarSearch] = useState('');
  const [showBookmarksBar, setShowBookmarksBar] = useState(true);
  const [showTabOverview, setShowTabOverview] = useState(false);

  const [tabs, setTabs] = useState<BrowserTabItem[]>(() => [
    {
      id: 'tab_1',
      title: 'Página de inicio',
      history: ['organiza://start'],
      historyIndex: 0,
      reloadKey: 0,
      isPinned: false,
      isPrivate: false,
    },
  ]);
  const [activeTabId, setActiveTabId] = useState('tab_1');

  const orderedTabs = useMemo(
    () => [...tabs.filter((t) => t.isPinned), ...tabs.filter((t) => !t.isPinned)],
    [tabs],
  );

  const activeTab = tabs.find((t) => t.id === activeTabId) ?? tabs[0];
  const currentUrl = activeTab.history[activeTab.historyIndex] ?? 'organiza://start';
  const isStartPage = currentUrl === 'organiza://start';

  const [addressInput, setAddressInput] = useState(isStartPage ? '' : currentUrl);

  useEffect(() => {
    setAddressInput(currentUrl === 'organiza://start' ? '' : currentUrl);
  }, [activeTab.id, currentUrl]);

  useEffect(() => {
    try {
      localStorage.setItem(BOOKMARKS_KEY, JSON.stringify(bookmarks));
    } catch {
      // Ignore storage errors
    }
  }, [bookmarks]);

  useEffect(() => {
    try {
      localStorage.setItem(READING_LIST_KEY, JSON.stringify(readingList));
    } catch {
      // Ignore storage errors
    }
  }, [readingList]);

  useEffect(() => {
    try {
      localStorage.setItem(HISTORY_KEY, JSON.stringify(historyList));
    } catch {
      // Ignore storage errors
    }
  }, [historyList]);

  const recordHistory = (url: string, isPrivate?: boolean) => {
    if (isPrivate || (!url.startsWith('http://') && !url.startsWith('https://'))) return;
    const title = getTitleFromUrl(url);
    setHistoryList((prev) => {
      if (prev[0]?.url === url) return prev;
      return [
        {
          id: `hist_${Date.now()}_${Math.random().toString(36).slice(2, 6)}`,
          title,
          url,
          visitedAt: new Date().toISOString(),
        },
        ...prev,
      ].slice(0, 120);
    });
  };

  const navigateActiveTab = (rawInput: string) => {
    const targetUrl = normalizeBrowserInput(rawInput);
    recordHistory(targetUrl, activeTab.isPrivate);
    setTabs((prev) =>
      prev.map((tab) => {
        if (tab.id !== activeTab.id) return tab;
        const sliced = tab.history.slice(0, tab.historyIndex + 1);
        const nextHistory = [...sliced, targetUrl];
        return {
          ...tab,
          title: getTitleFromUrl(targetUrl),
          history: nextHistory,
          historyIndex: nextHistory.length - 1,
          reloadKey: tab.reloadKey + 1,
        };
      }),
    );
    setShowTabOverview(false);
  };

  const openNewTab = (initialUrl = 'organiza://start', isPrivate = false) => {
    const id = `tab_${Date.now()}_${Math.random().toString(36).slice(2, 6)}`;
    const nextTab: BrowserTabItem = {
      id,
      title: isPrivate
        ? 'Navegación privada'
        : initialUrl === 'organiza://start'
          ? 'Página de inicio'
          : getTitleFromUrl(initialUrl),
      history: [initialUrl],
      historyIndex: 0,
      reloadKey: 0,
      isPinned: false,
      isPrivate,
    };
    if (initialUrl !== 'organiza://start') {
      recordHistory(initialUrl, isPrivate);
    }
    setTabs((prev) => [...prev, nextTab]);
    setActiveTabId(id);
    setShowTabOverview(false);
  };

  const closeTab = (id: string) => {
    const closing = tabs.find((t) => t.id === id);
    const closingUrl = closing ? closing.history[closing.historyIndex] : undefined;
    if (closingUrl && closingUrl !== 'organiza://start' && !closing?.isPrivate) {
      setClosedTabs((prev) => [...prev, closingUrl].slice(-15));
    }

    setTabs((prev) => {
      if (prev.length <= 1) {
        return [
          {
            id: prev[0].id,
            title: 'Página de inicio',
            history: ['organiza://start'],
            historyIndex: 0,
            reloadKey: prev[0].reloadKey + 1,
            isPinned: false,
            isPrivate: false,
          },
        ];
      }
      const idx = prev.findIndex((t) => t.id === id);
      const next = prev.filter((t) => t.id !== id);
      if (id === activeTabId) {
        const nextActive = next[Math.min(idx, next.length - 1)];
        setActiveTabId(nextActive.id);
      }
      return next;
    });
  };

  const reopenClosedTab = () => {
    const last = closedTabs[closedTabs.length - 1];
    if (!last) return;
    setClosedTabs((prev) => prev.slice(0, -1));
    openNewTab(last);
  };

  const togglePinTab = (id: string) => {
    setTabs((prev) => prev.map((t) => (t.id === id ? {...t, isPinned: !t.isPinned} : t)));
  };

  const goBack = () => {
    if (activeTab.historyIndex <= 0) return;
    setTabs((prev) =>
      prev.map((tab) => {
        if (tab.id !== activeTab.id) return tab;
        const nextIdx = tab.historyIndex - 1;
        const nextUrl = tab.history[nextIdx];
        return {
          ...tab,
          historyIndex: nextIdx,
          title: getTitleFromUrl(nextUrl),
        };
      }),
    );
  };

  const goForward = () => {
    if (activeTab.historyIndex >= activeTab.history.length - 1) return;
    setTabs((prev) =>
      prev.map((tab) => {
        if (tab.id !== activeTab.id) return tab;
        const nextIdx = tab.historyIndex + 1;
        const nextUrl = tab.history[nextIdx];
        return {
          ...tab,
          historyIndex: nextIdx,
          title: getTitleFromUrl(nextUrl),
        };
      }),
    );
  };

  const reloadActive = () => {
    setTabs((prev) =>
      prev.map((tab) => (tab.id === activeTab.id ? {...tab, reloadKey: tab.reloadKey + 1} : tab)),
    );
  };

  const isBookmarked =
    !isStartPage && bookmarks.some((b) => b.url.toLowerCase() === currentUrl.toLowerCase());

  const toggleBookmarkCurrent = () => {
    if (isStartPage) return;
    if (isBookmarked) {
      setBookmarks((prev) => prev.filter((b) => b.url.toLowerCase() !== currentUrl.toLowerCase()));
    } else {
      setBookmarks((prev) => [
        ...prev,
        {
          id: `bm_${Date.now()}`,
          title: getTitleFromUrl(currentUrl),
          url: currentUrl,
        },
      ]);
    }
  };

  const addToReadingList = () => {
    if (isStartPage) return;
    if (readingList.some((r) => r.url.toLowerCase() === currentUrl.toLowerCase())) return;
    const domain = getTitleFromUrl(currentUrl);
    setReadingList((prev) => [
      {
        id: `rl_${Date.now()}`,
        title: domain,
        url: currentUrl,
        domain,
        isRead: false,
      },
      ...prev,
    ]);
  };

  return (
    <div className="flex h-full min-h-[540px] flex-col bg-slate-950 text-slate-100">
      {/* Safari Unified Toolbar */}
      <div className="flex items-center justify-between gap-3 border-b border-slate-800 bg-slate-900 px-3 py-1.5">
        {/* Left: Sidebar + Back/Forward + Shield */}
        <div className="flex items-center gap-1">
          <button
            type="button"
            onClick={() => setShowSidebar((v) => !v)}
            className={`rounded-md p-1.5 transition-colors ${
              showSidebar
                ? 'bg-blue-600/20 text-blue-400'
                : 'text-slate-400 hover:bg-slate-800 hover:text-slate-200'
            }`}
            title="Barra lateral (Favoritos, Lectura e Historial)"
            aria-label="Barra lateral"
          >
            <PanelLeft className="h-4 w-4" />
          </button>
          <button
            type="button"
            disabled={activeTab.historyIndex <= 0}
            onClick={goBack}
            className="rounded p-1.5 text-slate-300 hover:bg-slate-800 disabled:opacity-35"
            title="Atrás"
            aria-label="Atrás"
          >
            <ArrowLeft className="h-4 w-4" />
          </button>
          <button
            type="button"
            disabled={activeTab.historyIndex >= activeTab.history.length - 1}
            onClick={goForward}
            className="rounded p-1.5 text-slate-300 hover:bg-slate-800 disabled:opacity-35"
            title="Adelante"
            aria-label="Adelante"
          >
            <ArrowRight className="h-4 w-4" />
          </button>
          <span
            className="hidden rounded p-1.5 text-emerald-400 sm:inline-flex"
            title="Protección de privacidad activa en macOS"
          >
            <ShieldCheck className="h-4 w-4" />
          </span>
        </div>

        {/* Center: Safari Smart Search / URL Bar */}
        <form
          onSubmit={(e) => {
            e.preventDefault();
            if (addressInput.trim()) {
              navigateActiveTab(addressInput);
            }
          }}
          className={`flex min-w-0 flex-1 max-w-xl items-center gap-2 rounded-lg border px-3 py-1.5 focus-within:border-blue-500 ${
            activeTab.isPrivate
              ? 'border-purple-700/70 bg-purple-950/30'
              : 'border-slate-700 bg-slate-950'
          }`}
        >
          {currentUrl.startsWith('https://') ? (
            <Lock className="h-3.5 w-3.5 shrink-0 text-emerald-400" />
          ) : (
            <Search className="h-3.5 w-3.5 shrink-0 text-slate-500" />
          )}
          <input
            type="text"
            value={addressInput}
            onChange={(e) => setAddressInput(e.target.value)}
            placeholder={
              activeTab.isPrivate
                ? 'Búsqueda privada o sitio web...'
                : 'Buscar o ingresar sitio web'
            }
            className="min-w-0 flex-1 bg-transparent text-xs text-slate-100 placeholder:text-slate-500 focus:outline-none"
          />
          {!isStartPage && (
            <button
              type="button"
              onClick={reloadActive}
              className="shrink-0 rounded p-0.5 text-slate-400 hover:text-slate-100"
              title="Recargar"
            >
              <RotateCw className="h-3.5 w-3.5" />
            </button>
          )}
        </form>

        {/* Right: Bookmark, Reading List, Bookmarks Bar, New Tab, Tab Overview, External */}
        <div className="flex items-center gap-1">
          {!isStartPage && (
            <>
              <button
                type="button"
                onClick={toggleBookmarkCurrent}
                className="rounded p-1.5 text-slate-400 hover:bg-slate-800 hover:text-amber-400"
                title={isBookmarked ? 'Quitar de Favoritos' : 'Agregar a Favoritos'}
              >
                <Star
                  className={`h-4 w-4 ${isBookmarked ? 'fill-amber-400 text-amber-400' : ''}`}
                />
              </button>
              <button
                type="button"
                onClick={addToReadingList}
                className="rounded p-1.5 text-slate-400 hover:bg-slate-800 hover:text-sky-400"
                title="Agregar a Lista de lectura"
              >
                <BookOpen className="h-4 w-4" />
              </button>
            </>
          )}

          <button
            type="button"
            onClick={() => setShowBookmarksBar((v) => !v)}
            className={`rounded-md p-1.5 transition-colors ${
              showBookmarksBar
                ? 'bg-blue-600/20 text-blue-400'
                : 'text-slate-400 hover:bg-slate-800 hover:text-slate-200'
            }`}
            title="Mostrar u ocultar barra de favoritos"
          >
            <Bookmark className="h-4 w-4" />
          </button>

          {closedTabs.length > 0 && (
            <button
              type="button"
              onClick={reopenClosedTab}
              className="rounded-md p-1.5 text-slate-400 hover:bg-slate-800 hover:text-slate-200"
              title="Reabrir última pestaña cerrada"
            >
              <RotateCcw className="h-4 w-4" />
            </button>
          )}

          <button
            type="button"
            onClick={() => openNewTab()}
            className="rounded-md p-1.5 text-slate-400 hover:bg-slate-800 hover:text-slate-100"
            title="Nueva pestaña"
          >
            <Plus className="h-4 w-4" />
          </button>

          <button
            type="button"
            onClick={() => setShowTabOverview((v) => !v)}
            className={`rounded-md p-1.5 transition-colors ${
              showTabOverview
                ? 'bg-blue-600/20 text-blue-400'
                : 'text-slate-400 hover:bg-slate-800 hover:text-slate-200'
            }`}
            title="Mostrar todas las pestañas"
          >
            <LayoutGrid className="h-4 w-4" />
          </button>

          {!isStartPage && (
            <a
              href={currentUrl}
              target="_blank"
              rel="noopener noreferrer"
              className="ml-1 inline-flex items-center gap-1 whitespace-nowrap shrink-0 rounded-md border border-slate-700 bg-slate-800 px-2.5 py-1 text-xs font-medium text-slate-200 hover:bg-slate-700"
              title="Abrir sitio fuera en pestaña externa"
            >
              Abrir fuera
              <ExternalLink className="h-3 w-3" />
            </a>
          )}
        </div>
      </div>

      {/* Safari Tab Bar (auto-hidden on single unpinned tab) */}
      {!showTabOverview && (tabs.length > 1 || tabs.some((t) => t.isPinned)) && (
        <div className="flex items-center gap-1 overflow-x-auto border-b border-slate-800 bg-slate-950 px-2 py-1">
          {orderedTabs.map((tab) => {
            const active = tab.id === activeTab.id;
            return (
              <div
                key={tab.id}
                onClick={() => setActiveTabId(tab.id)}
                className={`group flex min-w-[110px] flex-1 cursor-pointer items-center justify-between gap-2 rounded-md px-2.5 py-1 text-xs transition-colors ${
                  tab.isPinned ? 'max-w-[140px]' : 'max-w-[220px]'
                } ${
                  active
                    ? tab.isPrivate
                      ? 'border border-purple-700/70 bg-purple-950/40 font-medium text-slate-100'
                      : 'border border-slate-700 bg-slate-900 font-medium text-slate-100'
                    : 'text-slate-400 hover:bg-slate-900/60 hover:text-slate-200'
                }`}
              >
                <button
                  type="button"
                  onClick={(e) => {
                    e.stopPropagation();
                    togglePinTab(tab.id);
                  }}
                  title={tab.isPinned ? 'Desfijar pestaña' : 'Fijar pestaña'}
                  className="shrink-0"
                >
                  {tab.isPinned ? (
                    <Pin className="h-3 w-3 text-amber-400" />
                  ) : (
                    <Globe className="h-3.5 w-3.5 text-sky-400" />
                  )}
                </button>
                <span className="truncate text-center">{tab.title}</span>
                {!tab.isPinned ? (
                  <button
                    type="button"
                    onClick={(e) => {
                      e.stopPropagation();
                      closeTab(tab.id);
                    }}
                    className="shrink-0 rounded p-0.5 text-slate-500 opacity-0 group-hover:opacity-100 hover:bg-slate-800 hover:text-slate-200"
                    aria-label={`Cerrar ${tab.title}`}
                  >
                    <X className="h-3 w-3" />
                  </button>
                ) : (
                  <span className="w-3 shrink-0" />
                )}
              </div>
            );
          })}
        </div>
      )}

      {/* Favorites Bar */}
      {showBookmarksBar && !showTabOverview && (
        <div className="flex items-center gap-2 overflow-x-auto border-b border-slate-800 bg-slate-900/70 px-3 py-1">
          {bookmarks.map((bm) => (
            <div
              key={bm.id}
              className="group flex shrink-0 items-center gap-1 rounded bg-slate-800/70 px-2 py-0.5 text-[11px] text-slate-200 hover:bg-slate-800"
            >
              <button
                type="button"
                onClick={() => navigateActiveTab(bm.url)}
                className="flex items-center gap-1.5"
                title={bm.url}
              >
                <Star className="h-2.5 w-2.5 fill-amber-400 text-amber-400" />
                <span>{bm.title}</span>
              </button>
              <button
                type="button"
                onClick={() => setBookmarks((prev) => prev.filter((item) => item.id !== bm.id))}
                className="ml-1 rounded p-0.5 text-slate-500 opacity-0 transition-opacity hover:text-red-400 focus:opacity-100 group-hover:opacity-100"
                aria-label={`Eliminar favorito ${bm.title}`}
              >
                <X className="h-2.5 w-2.5" />
              </button>
            </div>
          ))}
        </div>
      )}

      {/* Main Split Area */}
      <div className="flex min-h-0 flex-1 overflow-hidden">
        {/* Safari Sidebar */}
        {showSidebar && !showTabOverview && (
          <aside className="flex w-64 shrink-0 flex-col border-r border-slate-800 bg-slate-900">
            <div className="grid grid-cols-3 gap-1 border-b border-slate-800 p-2">
              <button
                type="button"
                onClick={() => setSidebarSection('bookmarks')}
                className={`flex items-center justify-center gap-1 rounded px-2 py-1.5 text-[11px] font-medium ${
                  sidebarSection === 'bookmarks'
                    ? 'bg-slate-800 text-slate-100'
                    : 'text-slate-400 hover:text-slate-200'
                }`}
              >
                <Star className="h-3 w-3" />
                Favoritos
              </button>
              <button
                type="button"
                onClick={() => setSidebarSection('reading')}
                className={`flex items-center justify-center gap-1 rounded px-2 py-1.5 text-[11px] font-medium ${
                  sidebarSection === 'reading'
                    ? 'bg-slate-800 text-slate-100'
                    : 'text-slate-400 hover:text-slate-200'
                }`}
              >
                <BookOpen className="h-3 w-3" />
                Lectura
              </button>
              <button
                type="button"
                onClick={() => setSidebarSection('history')}
                className={`flex items-center justify-center gap-1 rounded px-2 py-1.5 text-[11px] font-medium ${
                  sidebarSection === 'history'
                    ? 'bg-slate-800 text-slate-100'
                    : 'text-slate-400 hover:text-slate-200'
                }`}
              >
                <History className="h-3 w-3" />
                Historial
              </button>
            </div>

            <div className="border-b border-slate-800 p-2">
              <input
                type="text"
                value={sidebarSearch}
                onChange={(e) => setSidebarSearch(e.target.value)}
                placeholder="Filtrar..."
                className="w-full rounded border border-slate-700 bg-slate-950 px-2.5 py-1.5 text-xs text-slate-100 placeholder:text-slate-500 focus:border-blue-500 focus:outline-none"
              />
            </div>

            <div className="flex-1 space-y-1.5 overflow-y-auto p-2">
              {sidebarSection === 'bookmarks' &&
                bookmarks
                  .filter(
                    (b) =>
                      !sidebarSearch ||
                      b.title.toLowerCase().includes(sidebarSearch.toLowerCase()) ||
                      b.url.toLowerCase().includes(sidebarSearch.toLowerCase()),
                  )
                  .map((bm) => (
                    <button
                      key={bm.id}
                      type="button"
                      onClick={() => navigateActiveTab(bm.url)}
                      className="flex w-full items-center gap-2 rounded-md bg-slate-950 px-2.5 py-2 text-left hover:bg-slate-800"
                    >
                      <Star className="h-3.5 w-3.5 shrink-0 fill-amber-400 text-amber-400" />
                      <div className="min-w-0">
                        <p className="truncate text-xs font-medium text-slate-200">{bm.title}</p>
                        <p className="truncate text-[10px] text-slate-400">{bm.url}</p>
                      </div>
                    </button>
                  ))}

              {sidebarSection === 'reading' &&
                (readingList.length === 0 ? (
                  <p className="p-4 text-center text-xs text-slate-500">
                    Lista de lectura vacía. Guarda páginas con el icono de libro.
                  </p>
                ) : (
                  readingList
                    .filter(
                      (r) =>
                        !sidebarSearch ||
                        r.title.toLowerCase().includes(sidebarSearch.toLowerCase()),
                    )
                    .map((item) => (
                      <div
                        key={item.id}
                        className="flex items-start justify-between gap-2 rounded-md bg-slate-950 px-2.5 py-2 hover:bg-slate-800"
                      >
                        <button
                          type="button"
                          onClick={() => navigateActiveTab(item.url)}
                          className="min-w-0 flex-1 text-left"
                        >
                          <p className="truncate text-xs font-medium text-slate-200">
                            {item.title}
                          </p>
                          <p className="truncate text-[10px] text-slate-400">{item.domain}</p>
                        </button>
                        <button
                          type="button"
                          onClick={() =>
                            setReadingList((prev) => prev.filter((x) => x.id !== item.id))
                          }
                          className="text-slate-500 hover:text-red-400"
                        >
                          <Trash2 className="h-3 w-3" />
                        </button>
                      </div>
                    ))
                ))}

              {sidebarSection === 'history' && (
                <>
                  {historyList.length > 0 && (
                    <button
                      type="button"
                      onClick={() => setHistoryList([])}
                      className="mb-1 flex w-full items-center justify-center gap-1 rounded border border-slate-800 py-1 text-[11px] text-slate-400 hover:text-red-400"
                    >
                      <Trash2 className="h-3 w-3" />
                      Borrar historial
                    </button>
                  )}
                  {historyList
                    .filter(
                      (h) =>
                        !sidebarSearch ||
                        h.title.toLowerCase().includes(sidebarSearch.toLowerCase()) ||
                        h.url.toLowerCase().includes(sidebarSearch.toLowerCase()),
                    )
                    .map((entry) => (
                      <button
                        key={entry.id}
                        type="button"
                        onClick={() => navigateActiveTab(entry.url)}
                        className="flex w-full items-center gap-2 rounded-md bg-slate-950 px-2.5 py-2 text-left hover:bg-slate-800"
                      >
                        <Clock className="h-3.5 w-3.5 shrink-0 text-slate-500" />
                        <div className="min-w-0">
                          <p className="truncate text-xs font-medium text-slate-200">
                            {entry.title}
                          </p>
                          <p className="truncate text-[10px] text-slate-400">{entry.url}</p>
                        </div>
                      </button>
                    ))}
                </>
              )}
            </div>
          </aside>
        )}

        {/* Viewport: Tab Overview / Safari Start Page / Iframe */}
        {showTabOverview ? (
          <div className="flex-1 overflow-y-auto p-6">
            <div className="mb-4 flex items-center justify-between">
              <h2 className="text-sm font-semibold text-slate-100">
                Pestañas abiertas ({tabs.length})
              </h2>
              <div className="flex items-center gap-2">
                <button
                  type="button"
                  onClick={() => openNewTab('organiza://start', true)}
                  className="rounded-md border border-purple-700/70 bg-purple-950/40 px-3 py-1.5 text-xs font-medium text-purple-200 hover:bg-purple-950/70"
                >
                  + Pestaña privada
                </button>
                <button
                  type="button"
                  onClick={() => openNewTab()}
                  className="rounded-md bg-blue-600 px-3 py-1.5 text-xs font-medium text-white hover:bg-blue-500"
                >
                  + Nueva pestaña
                </button>
              </div>
            </div>
            <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-3">
              {tabs.map((tab) => {
                const url = tab.history[tab.historyIndex];
                const active = tab.id === activeTab.id;
                return (
                  <div
                    key={tab.id}
                    onClick={() => {
                      setActiveTabId(tab.id);
                      setShowTabOverview(false);
                    }}
                    className={`cursor-pointer overflow-hidden rounded-lg border transition-colors ${
                      active
                        ? 'border-blue-500 bg-slate-900'
                        : 'border-slate-800 bg-slate-900/70 hover:border-slate-700'
                    }`}
                  >
                    <div className="flex items-center justify-between border-b border-slate-800 px-3 py-2">
                      <span className="truncate text-xs font-medium text-slate-100">
                        {tab.title}
                      </span>
                      <button
                        type="button"
                        onClick={(e) => {
                          e.stopPropagation();
                          closeTab(tab.id);
                        }}
                        className="rounded p-0.5 text-slate-400 hover:bg-slate-800 hover:text-slate-100"
                      >
                        <X className="h-3.5 w-3.5" />
                      </button>
                    </div>
                    <div className="flex h-32 flex-col items-center justify-center p-4 text-center">
                      <Compass className="mb-2 h-7 w-7 text-sky-400" />
                      <p className="max-w-full truncate text-xs text-slate-400">
                        {url === 'organiza://start' ? 'Página de inicio de Safari' : url}
                      </p>
                    </div>
                  </div>
                );
              })}
            </div>
          </div>
        ) : isStartPage ? (
          <div className="flex-1 overflow-y-auto p-8">
            <div className="mx-auto max-w-3xl space-y-8">
              <div className="space-y-3">
                <div className="flex items-center gap-3">
                  <Compass className="h-7 w-7 text-sky-400" />
                  <div>
                    <h2 className="text-xl font-semibold text-slate-100">
                      {activeTab.isPrivate ? 'Navegación privada' : 'Página de inicio'}
                    </h2>
                    <p className="text-xs text-slate-400">
                      {activeTab.isPrivate
                        ? 'Las búsquedas y sitios de esta pestaña no se guardan en el historial.'
                        : 'En macOS cuentas con Lector, Bloqueador de rastreadores, Imprimir, PDF y miniaturas reales.'}
                    </p>
                  </div>
                </div>

                <form
                  onSubmit={(e) => {
                    e.preventDefault();
                    if (addressInput.trim()) navigateActiveTab(addressInput);
                  }}
                  className="flex gap-2"
                >
                  <input
                    type="text"
                    value={addressInput}
                    onChange={(e) => setAddressInput(e.target.value)}
                    placeholder="Buscar en Google o escribir dirección web..."
                    className="flex-1 rounded-lg border border-slate-700 bg-slate-900 px-4 py-2.5 text-xs text-slate-100 placeholder:text-slate-500 focus:border-blue-500 focus:outline-none"
                  />
                  <button
                    type="submit"
                    className="rounded-lg bg-blue-600 px-5 py-2.5 text-xs font-medium text-white hover:bg-blue-500"
                  >
                    Ir
                  </button>
                </form>
              </div>

              <div>
                <h3 className="mb-3 text-sm font-semibold text-slate-100">Favoritos</h3>
                <div className="grid grid-cols-2 gap-3 sm:grid-cols-5">
                  {bookmarks.map((bm) => (
                    <button
                      key={bm.id}
                      type="button"
                      onClick={() => navigateActiveTab(bm.url)}
                      className="flex flex-col items-center gap-2 rounded-xl border border-slate-800 bg-slate-900 p-4 hover:border-slate-700 hover:bg-slate-800/70"
                    >
                      <div className="flex h-11 w-11 items-center justify-center rounded-xl border border-slate-800 bg-slate-950 text-base font-bold text-sky-400">
                        {bm.title.slice(0, 1).toUpperCase()}
                      </div>
                      <span className="max-w-full truncate text-xs font-medium text-slate-200">
                        {bm.title}
                      </span>
                    </button>
                  ))}
                </div>
              </div>
            </div>
          </div>
        ) : (
          <div className="relative flex min-w-0 flex-1 flex-col">
            <div className="flex items-center justify-between gap-3 border-b border-slate-800/80 bg-slate-900/50 px-4 py-1.5 text-[11px] text-slate-400">
              <span className="truncate">
                Vista previa de <strong className="text-slate-200">{currentUrl}</strong> (si un sitio bloquea iframes en web, usa &ldquo;Abrir fuera&rdquo;; en Mac carga directo en WebKit nativo).
              </span>
            </div>
            <iframe
              key={`${activeTab.id}_${activeTab.reloadKey}_${currentUrl}`}
              src={currentUrl}
              title={activeTab.title}
              className="h-full w-full flex-1 border-0 bg-white"
              sandbox="allow-same-origin allow-scripts allow-forms allow-popups allow-downloads"
            />
          </div>
        )}
      </div>
    </div>
  );
}
