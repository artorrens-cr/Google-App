import {useEffect, useState} from 'react';
import {
  ArrowLeft,
  ArrowRight,
  Bookmark,
  ExternalLink,
  Globe,
  Home,
  Lock,
  Plus,
  RotateCw,
  Search,
  Star,
  X,
} from 'lucide-react';

interface BrowserBookmark {
  id: string;
  title: string;
  url: string;
}

interface BrowserTabItem {
  id: string;
  title: string;
  history: string[];
  historyIndex: number;
  reloadKey: number;
}

const BOOKMARKS_KEY = 'organiza_browser_bookmarks';
const HOME_URL_KEY = 'organiza_browser_home_url';

const DEFAULT_BOOKMARKS: BrowserBookmark[] = [
  {id: 'bm_google', title: 'Google', url: 'https://www.google.com'},
  {id: 'bm_drive', title: 'Google Drive', url: 'https://drive.google.com'},
  {id: 'bm_docs', title: 'Google Docs', url: 'https://docs.google.com'},
  {id: 'bm_calendar', title: 'Calendar', url: 'https://calendar.google.com'},
];

function normalizeBrowserInput(raw: string): string {
  const trimmed = raw.trim();
  if (!trimmed) return 'https://www.google.com';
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
  try {
    const parsed = new URL(url);
    return parsed.hostname.replace(/^www\./, '') || url;
  } catch {
    return 'Nueva pestaña';
  }
}

export function BrowserWorkspace() {
  const [homeURL] = useState<string>(() => {
    try {
      return localStorage.getItem(HOME_URL_KEY) || 'https://www.google.com';
    } catch {
      return 'https://www.google.com';
    }
  });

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

  const [showBookmarksBar, setShowBookmarksBar] = useState(true);
  const [tabs, setTabs] = useState<BrowserTabItem[]>(() => [
    {
      id: 'tab_1',
      title: 'Nueva pestaña',
      history: ['about:launchpad'],
      historyIndex: 0,
      reloadKey: 0,
    },
  ]);
  const [activeTabId, setActiveTabId] = useState('tab_1');

  const activeTab = tabs.find((t) => t.id === activeTabId) ?? tabs[0];
  const currentUrl = activeTab.history[activeTab.historyIndex] ?? 'about:launchpad';
  const isLaunchpad = currentUrl === 'about:launchpad';

  const [addressInput, setAddressInput] = useState(isLaunchpad ? '' : currentUrl);

  useEffect(() => {
    setAddressInput(currentUrl === 'about:launchpad' ? '' : currentUrl);
  }, [activeTab.id, currentUrl]);

  useEffect(() => {
    try {
      localStorage.setItem(BOOKMARKS_KEY, JSON.stringify(bookmarks));
    } catch {
      // Ignore storage quota errors
    }
  }, [bookmarks]);

  const navigateActiveTab = (rawInput: string) => {
    const targetUrl = normalizeBrowserInput(rawInput);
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
  };

  const openNewTab = (initialUrl = 'about:launchpad') => {
    const id = `tab_${Date.now()}_${Math.random().toString(36).slice(2, 6)}`;
    const nextTab: BrowserTabItem = {
      id,
      title: initialUrl === 'about:launchpad' ? 'Nueva pestaña' : getTitleFromUrl(initialUrl),
      history: [initialUrl],
      historyIndex: 0,
      reloadKey: 0,
    };
    setTabs((prev) => [...prev, nextTab]);
    setActiveTabId(id);
  };

  const closeTab = (id: string) => {
    setTabs((prev) => {
      if (prev.length <= 1) {
        return [
          {
            id: prev[0].id,
            title: 'Nueva pestaña',
            history: ['about:launchpad'],
            historyIndex: 0,
            reloadKey: prev[0].reloadKey + 1,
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
          title: nextUrl === 'about:launchpad' ? 'Nueva pestaña' : getTitleFromUrl(nextUrl),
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
          title: nextUrl === 'about:launchpad' ? 'Nueva pestaña' : getTitleFromUrl(nextUrl),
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
    !isLaunchpad && bookmarks.some((b) => b.url.toLowerCase() === currentUrl.toLowerCase());

  const toggleBookmarkCurrent = () => {
    if (isLaunchpad) return;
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

  return (
    <div className="flex h-full min-h-[540px] flex-col bg-slate-950 text-slate-100">
      {/* Tab Strip */}
      <div className="flex items-center gap-1 border-b border-slate-800 bg-slate-950 px-3 py-1.5">
        <div className="flex min-w-0 flex-1 items-center gap-1 overflow-x-auto">
          {tabs.map((tab) => {
            const active = tab.id === activeTab.id;
            return (
              <div
                key={tab.id}
                onClick={() => setActiveTabId(tab.id)}
                className={`group flex max-w-[190px] shrink-0 cursor-pointer items-center gap-2 rounded-md px-2.5 py-1.5 text-xs transition-colors ${
                  active
                    ? 'border border-slate-700 bg-slate-900 font-medium text-slate-100'
                    : 'text-slate-400 hover:bg-slate-900/60 hover:text-slate-200'
                }`}
              >
                <Globe className="h-3.5 w-3.5 shrink-0 text-sky-400" />
                <span className="truncate">{tab.title}</span>
                <button
                  type="button"
                  onClick={(e) => {
                    e.stopPropagation();
                    closeTab(tab.id);
                  }}
                  className="ml-auto rounded p-0.5 text-slate-500 hover:bg-slate-800 hover:text-slate-200"
                  aria-label={`Cerrar ${tab.title}`}
                >
                  <X className="h-3 w-3" />
                </button>
              </div>
            );
          })}
        </div>

        <button
          type="button"
          onClick={() => openNewTab()}
          className="flex h-7 w-7 shrink-0 items-center justify-center rounded-md border border-slate-800 bg-slate-900 text-slate-300 hover:bg-slate-800 hover:text-white"
          title="Nueva pestaña"
          aria-label="Nueva pestaña"
        >
          <Plus className="h-3.5 w-3.5" />
        </button>
      </div>

      {/* Navigation + Omnibox Toolbar */}
      <div className="flex items-center gap-2 border-b border-slate-800 bg-slate-900 px-3 py-2">
        <div className="flex items-center gap-1">
          <button
            type="button"
            disabled={activeTab.historyIndex <= 0}
            onClick={goBack}
            className="rounded p-1.5 text-slate-300 hover:bg-slate-800 disabled:opacity-35"
            title="Atrás"
            aria-label="Atrás"
          >
            <ArrowLeft className="h-3.5 w-3.5" />
          </button>
          <button
            type="button"
            disabled={activeTab.historyIndex >= activeTab.history.length - 1}
            onClick={goForward}
            className="rounded p-1.5 text-slate-300 hover:bg-slate-800 disabled:opacity-35"
            title="Adelante"
            aria-label="Adelante"
          >
            <ArrowRight className="h-3.5 w-3.5" />
          </button>
          <button
            type="button"
            onClick={reloadActive}
            className="rounded p-1.5 text-slate-300 hover:bg-slate-800"
            title="Recargar"
            aria-label="Recargar"
          >
            <RotateCw className="h-3.5 w-3.5" />
          </button>
          <button
            type="button"
            onClick={() => navigateActiveTab(homeURL)}
            className="rounded p-1.5 text-slate-300 hover:bg-slate-800"
            title="Inicio"
            aria-label="Inicio"
          >
            <Home className="h-3.5 w-3.5" />
          </button>
        </div>

        <form
          onSubmit={(e) => {
            e.preventDefault();
            navigateActiveTab(addressInput);
          }}
          className="flex min-w-0 flex-1 items-center gap-2 rounded-md border border-slate-700 bg-slate-950 px-3 py-1.5 focus-within:border-blue-500"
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
            placeholder="Escribe una URL o busca en Google..."
            className="min-w-0 flex-1 bg-transparent text-xs text-slate-100 placeholder:text-slate-500 focus:outline-none"
          />
          {!isLaunchpad && (
            <button
              type="button"
              onClick={toggleBookmarkCurrent}
              className="shrink-0 rounded p-0.5 text-slate-400 hover:text-amber-400"
              title={isBookmarked ? 'Quitar de marcadores' : 'Guardar marcador'}
            >
              <Star className={`h-3.5 w-3.5 ${isBookmarked ? 'fill-amber-400 text-amber-400' : ''}`} />
            </button>
          )}
        </form>

        <button
          type="button"
          onClick={() => setShowBookmarksBar((v) => !v)}
          className={`rounded-md border p-1.5 transition-colors ${
            showBookmarksBar
              ? 'border-blue-600/60 bg-blue-600/20 text-blue-400'
              : 'border-slate-800 bg-slate-800/70 text-slate-400 hover:text-slate-200'
          }`}
          title="Mostrar u ocultar marcadores"
          aria-label="Marcadores"
        >
          <Bookmark className="h-3.5 w-3.5" />
        </button>

        {!isLaunchpad && (
          <a
            href={currentUrl}
            target="_blank"
            rel="noopener noreferrer"
            className="inline-flex items-center gap-1 whitespace-nowrap shrink-0 rounded-md border border-slate-700 bg-slate-800 px-2.5 py-1.5 text-xs font-medium text-slate-200 hover:bg-slate-700"
            title="Abrir sitio en pestaña externa del navegador"
          >
            Abrir fuera
            <ExternalLink className="h-3 w-3" />
          </a>
        )}
      </div>

      {/* Bookmarks Bar */}
      {showBookmarksBar && (
        <div className="flex items-center gap-2 overflow-x-auto border-b border-slate-800 bg-slate-900/70 px-3 py-1.5">
          {bookmarks.map((bm) => (
            <div
              key={bm.id}
              className="group flex shrink-0 items-center gap-1 rounded bg-slate-800/80 px-2 py-1 text-[11px] text-slate-200 hover:bg-slate-800"
            >
              <button
                type="button"
                onClick={() => navigateActiveTab(bm.url)}
                className="flex items-center gap-1.5"
                title={bm.url}
              >
                <Globe className="h-3 w-3 text-sky-400" />
                <span>{bm.title}</span>
              </button>
              <button
                type="button"
                onClick={() => setBookmarks((prev) => prev.filter((item) => item.id !== bm.id))}
                className="ml-1 hidden rounded p-0.5 text-slate-500 hover:text-red-400 group-hover:inline-flex"
                aria-label={`Eliminar marcador ${bm.title}`}
              >
                <X className="h-2.5 w-2.5" />
              </button>
            </div>
          ))}
        </div>
      )}

      {/* Viewport */}
      {isLaunchpad ? (
        <div className="flex flex-1 flex-col items-center justify-center p-8">
          <div className="w-full max-w-xl rounded-lg border border-slate-800 bg-slate-900 p-7">
            <div className="flex items-center gap-3">
              <div className="flex h-10 w-10 items-center justify-center rounded-lg border border-slate-800 bg-slate-950">
                <Globe className="h-5 w-5 text-sky-400" />
              </div>
              <div>
                <h2 className="text-base font-semibold text-slate-100">Navegador Organiza</h2>
                <p className="text-xs text-slate-400">
                  En macOS usa WKWebView nativo con pestañas reales, descargas a Descargas y
                  sesión persistente.
                </p>
              </div>
            </div>

            <form
              onSubmit={(e) => {
                e.preventDefault();
                navigateActiveTab(addressInput || homeURL);
              }}
              className="mt-5 flex gap-2"
            >
              <input
                type="text"
                value={addressInput}
                onChange={(e) => setAddressInput(e.target.value)}
                placeholder="Buscar en Google o pegar URL (ej. docs.google.com)..."
                className="flex-1 rounded-md border border-slate-700 bg-slate-950 px-3.5 py-2.5 text-xs text-slate-100 placeholder:text-slate-500 focus:border-blue-500 focus:outline-none"
              />
              <button
                type="submit"
                className="whitespace-nowrap shrink-0 rounded-md bg-blue-600 px-4 py-2 text-xs font-medium text-white hover:bg-blue-500"
              >
                Ir
              </button>
            </form>

            <div className="mt-5 grid grid-cols-2 gap-2.5 sm:grid-cols-4">
              {bookmarks.map((bm) => (
                <button
                  key={bm.id}
                  type="button"
                  onClick={() => navigateActiveTab(bm.url)}
                  className="flex items-center gap-2 rounded-md border border-slate-800 bg-slate-950 px-3 py-2.5 text-left text-xs font-medium text-slate-200 hover:border-slate-700 hover:bg-slate-800/70"
                >
                  <Globe className="h-3.5 w-3.5 shrink-0 text-sky-400" />
                  <span className="truncate">{bm.title}</span>
                </button>
              ))}
            </div>
          </div>
        </div>
      ) : (
        <div className="relative flex min-h-0 flex-1 flex-col">
          <div className="flex items-center justify-between gap-3 border-b border-slate-800/80 bg-slate-900/50 px-4 py-1.5 text-[11px] text-slate-400">
            <span className="truncate">
              Mostrando vista previa integrada de <strong className="text-slate-200">{currentUrl}</strong> (si un sitio bloquea iframes en web, usa el botón &ldquo;Abrir fuera&rdquo;; en Mac carga directo).
            </span>
          </div>
          <iframe
            key={`${activeTab.id}_${activeTab.reloadKey}_${currentUrl}`}
            src={currentUrl}
            title={activeTab.title}
            className="h-full w-full flex-1 border-0 bg-white"
            sandbox="allow-same-origin allow-scripts allow-forms allow-popups"
          />
        </div>
      )}
    </div>
  );
}
