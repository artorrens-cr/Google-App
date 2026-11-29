import {useEffect, useRef, useState} from 'react';
import {
  ChevronDown,
  ChevronLeft,
  ChevronRight,
  Download,
  Folder,
  Globe,
  Lock,
  Plus,
  RotateCw,
  Search,
  Settings,
  Star,
  Trash2,
  Upload,
  X,
} from 'lucide-react';
import {BrowserBookmarkItem} from '../types';

type BookmarkItem = BrowserBookmarkItem;

interface SafariBrowserPreviewProps {
  cloudBookmarks?: BrowserBookmarkItem[];
  hasCloudBookmarksLoaded?: boolean;
  isSignedIn?: boolean;
  onSyncBookmarks?: (next: BrowserBookmarkItem[]) => void;
}

type TabLayoutMode = 'compact' | 'separate';
type SearchEngineId = 'google' | 'duckduckgo' | 'bing';

const SEARCH_ENGINES: Record<SearchEngineId, {label: string; buildUrl: (q: string) => string}> = {
  google: {
    label: 'Google',
    buildUrl: (q) => `https://www.google.com/search?q=${encodeURIComponent(q)}`,
  },
  duckduckgo: {
    label: 'DuckDuckGo',
    buildUrl: (q) => `https://duckduckgo.com/?q=${encodeURIComponent(q)}`,
  },
  bing: {
    label: 'Bing',
    buildUrl: (q) => `https://www.bing.com/search?q=${encodeURIComponent(q)}`,
  },
};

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

function resolveAddress(raw: string, searchEngine: SearchEngineId = 'google'): string {
  const trimmed = raw.trim();
  if (!trimmed) return '';
  const lower = trimmed.toLowerCase();
  if (lower.startsWith('http://') || lower.startsWith('https://')) {
    return trimmed;
  }
  if (!trimmed.includes(' ') && (trimmed.includes('.') || lower.startsWith('localhost'))) {
    return lower.startsWith('localhost') ? `http://${trimmed}` : `https://${trimmed}`;
  }
  return SEARCH_ENGINES[searchEngine].buildUrl(trimmed);
}

function getHost(url: string): string {
  try {
    const host = new URL(url).hostname;
    return host.startsWith('www.') ? host.slice(4) : host;
  } catch {
    return url;
  }
}

const BOOKMARKS_STORAGE_KEY = 'organiza_web_safari_bookmarks_v1';
const BOOKMARKS_SYNC_KEY = 'organiza_web_safari_sync_bookmarks_v1';
const BOOKMARKS_EDITED_KEY = 'organiza_web_safari_bookmarks_edited_v1';

function normalizeUrlKey(raw: string): string {
  return raw.trim().toLowerCase().replace(/\/+$/, '');
}

function escapeHtml(text: string): string {
  return text
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

function decodeHtmlEntities(text: string): string {
  return text
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'")
    .replace(/&apos;/g, "'");
}

function countLeafBookmarks(items: BookmarkItem[]): number {
  return items.reduce((acc, item) => {
    if (item.isFolder) return acc + countLeafBookmarks(item.children ?? []);
    return acc + 1;
  }, 0);
}

function collectAllLeafUrls(items: BookmarkItem[]): string[] {
  const urls: string[] = [];
  for (const item of items) {
    if (item.isFolder) {
      urls.push(...collectAllLeafUrls(item.children ?? []));
    } else if (item.url) {
      urls.push(normalizeUrlKey(item.url));
    }
  }
  return urls;
}

function parseBookmarksHtmlHierarchy(html: string): BookmarkItem[] {
  const palette = ['#0A84FF', '#5856D6', '#30D158', '#FF9F0A', '#FF453A', '#30B0C7', '#AF52DE'];
  const tokenRegex = /<dl\b[^>]*>|<\/dl\b[^>]*>|<h3\b[^>]*>([\s\S]*?)<\/h3>|<a\b[^>]*\bhref\s*=\s*["']([^"']+)["'][^>]*>([\s\S]*?)<\/a>/gi;
  const rootItems: BookmarkItem[] = [];
  const stack: Array<{title: string; items: BookmarkItem[]}> = [];
  let pendingFolderTitle: string | null = null;
  let counter = 0;

  let match: RegExpExecArray | null;
  while ((match = tokenRegex.exec(html)) !== null) {
    const token = match[0];
    const lower = token.toLowerCase();

    if (lower.startsWith('<dl')) {
      stack.push({title: pendingFolderTitle ?? '', items: []});
      pendingFolderTitle = null;
    } else if (lower.startsWith('</dl')) {
      pendingFolderTitle = null;
      const popped = stack.pop();
      if (!popped) continue;
      if (!popped.title) {
        if (stack.length > 0) {
          stack[stack.length - 1].items.push(...popped.items);
        } else {
          rootItems.push(...popped.items);
        }
      } else if (popped.items.length > 0) {
        const folderNode: BookmarkItem = {
          id: `folder-${Date.now()}-${counter++}`,
          title: popped.title,
          url: '',
          color: palette[counter % palette.length],
          isFolder: true,
          children: popped.items,
        };
        if (stack.length > 0) {
          stack[stack.length - 1].items.push(folderNode);
        } else {
          rootItems.push(folderNode);
        }
      }
    } else if (lower.startsWith('<h3')) {
      const cleaned = decodeHtmlEntities((match[1] || '').replace(/<[^>]+>/g, '')).trim();
      pendingFolderTitle = (cleaned || 'Carpeta').slice(0, 80);
    } else if (lower.startsWith('<a')) {
      pendingFolderTitle = null;
      const href = decodeHtmlEntities(match[2] || '').trim();
      if (!/^https?:\/\//i.test(href)) continue;
      const rawTitle = decodeHtmlEntities((match[3] || '').replace(/<[^>]+>/g, '')).trim();
      const bm: BookmarkItem = {
        id: `bm-${Date.now()}-${counter++}`,
        title: (rawTitle || getHost(href)).slice(0, 80),
        url: href,
        color: palette[counter % palette.length],
      };
      if (stack.length > 0) {
        stack[stack.length - 1].items.push(bm);
      } else {
        rootItems.push(bm);
      }
    }
  }

  while (stack.length > 0) {
    const popped = stack.pop()!;
    if (!popped.title) {
      rootItems.push(...popped.items);
    } else if (popped.items.length > 0) {
      rootItems.push({
        id: `folder-${Date.now()}-${counter++}`,
        title: popped.title,
        url: '',
        color: palette[counter % palette.length],
        isFolder: true,
        children: popped.items,
      });
    }
  }

  const rootFavoritesNames = new Set([
    'favoritos',
    'favorites',
    'favorites bar',
    'barra de favoritos',
    'bookmarks bar',
    'barra de marcadores',
  ]);
  const unwrapped: BookmarkItem[] = [];
  for (const item of rootItems) {
    if (item.isFolder && rootFavoritesNames.has(item.title.trim().toLowerCase())) {
      unwrapped.push(...(item.children ?? []));
    } else {
      unwrapped.push(item);
    }
  }
  if (
    unwrapped.length === 1 &&
    unwrapped[0].isFolder &&
    ['marcadores', 'bookmarks'].includes(unwrapped[0].title.trim().toLowerCase())
  ) {
    return unwrapped[0].children ?? [];
  }
  return unwrapped;
}

function mergeBookmarkTrees(
  incoming: BookmarkItem[],
  destination: BookmarkItem[],
  seenUrls: Set<string>,
): {next: BookmarkItem[]; added: number} {
  const result = destination.map((item) =>
    item.isFolder ? {...item, children: [...(item.children ?? [])]} : item,
  );
  let added = 0;

  for (const item of incoming) {
    if (item.isFolder) {
      const titleKey = item.title.trim().toLowerCase();
      const existingIdx = result.findIndex(
        (d) => d.isFolder && d.title.trim().toLowerCase() === titleKey,
      );
      if (existingIdx >= 0) {
        const merged = mergeBookmarkTrees(
          item.children ?? [],
          result[existingIdx].children ?? [],
          seenUrls,
        );
        result[existingIdx] = {...result[existingIdx], children: merged.next};
        added += merged.added;
      } else {
        const merged = mergeBookmarkTrees(item.children ?? [], [], seenUrls);
        if (merged.next.length > 0) {
          result.push({...item, children: merged.next});
          added += merged.added;
        }
      }
    } else {
      const key = normalizeUrlKey(item.url);
      if (key && !seenUrls.has(key)) {
        seenUrls.add(key);
        result.push(item);
        added += 1;
      }
    }
  }
  return {next: result, added};
}

function removeBookmarkFromTree(items: BookmarkItem[], id: string): BookmarkItem[] {
  return items
    .filter((item) => item.id !== id)
    .map((item) =>
      item.isFolder ? {...item, children: removeBookmarkFromTree(item.children ?? [], id)} : item,
    );
}

function findFolderBreadcrumbs(
  items: BookmarkItem[],
  targetId: string,
  trail: BookmarkItem[] = [],
): BookmarkItem[] {
  for (const item of items) {
    if (!item.isFolder) continue;
    const nextTrail = [...trail, item];
    if (item.id === targetId) return nextTrail;
    const nested = findFolderBreadcrumbs(item.children ?? [], targetId, nextTrail);
    if (nested.length > 0) return nested;
  }
  return [];
}

export function SafariBrowserPreview({
  cloudBookmarks,
  hasCloudBookmarksLoaded = false,
  isSignedIn = false,
  onSyncBookmarks,
}: SafariBrowserPreviewProps = {}) {
  const [bookmarks, setBookmarks] = useState<BookmarkItem[]>(() => {
    try {
      const saved = localStorage.getItem(BOOKMARKS_STORAGE_KEY);
      if (saved) {
        const parsed = JSON.parse(saved) as BookmarkItem[];
        if (Array.isArray(parsed) && parsed.length > 0) return parsed;
      }
    } catch {
      // ignore storage errors
    }
    return DEFAULT_BOOKMARKS;
  });
  const [syncWithCloud, setSyncWithCloud] = useState<boolean>(() => {
    try {
      return localStorage.getItem(BOOKMARKS_SYNC_KEY) !== 'false';
    } catch {
      return true;
    }
  });
  const [tabs, setTabs] = useState<Array<{id: string; title: string; url: string}>>([
    {id: 'tab-1', title: 'Página de inicio', url: ''},
  ]);
  const [activeTabId, setActiveTabId] = useState('tab-1');
  const [addressDraft, setAddressDraft] = useState('');
  const [isEditingAddress, setIsEditingAddress] = useState(false);
  const [tabLayout, setTabLayout] = useState<TabLayoutMode>('compact');
  const [showFavoritesBar, setShowFavoritesBar] = useState(false);
  const [alwaysShowTabStripInSeparate, setAlwaysShowTabStripInSeparate] = useState(false);
  const [searchEngine, setSearchEngine] = useState<SearchEngineId>('google');
  const [showingSettings, setShowingSettings] = useState(false);
  const [bookmarkFeedback, setBookmarkFeedback] = useState<string | null>(null);
  const [openBarFolderId, setOpenBarFolderId] = useState<string | null>(null);
  const [currentStartFolderId, setCurrentStartFolderId] = useState<string | null>(null);
  const importInputRef = useRef<HTMLInputElement | null>(null);
  const [newFavTitle, setNewFavTitle] = useState('');
  const [newFavUrl, setNewFavUrl] = useState('');
  const [addingFav, setAddingFav] = useState(false);
  const pushedInitialRef = useRef(false);

  const totalBookmarksCount = countLeafBookmarks(bookmarks);

  useEffect(() => {
    try {
      localStorage.setItem(BOOKMARKS_STORAGE_KEY, JSON.stringify(bookmarks));
    } catch {
      // ignore storage errors
    }
  }, [bookmarks]);

  useEffect(() => {
    if (!isSignedIn || !syncWithCloud || !hasCloudBookmarksLoaded || !cloudBookmarks) return;
    if (cloudBookmarks.length > 0) {
      if (JSON.stringify(cloudBookmarks) !== JSON.stringify(bookmarks)) {
        setBookmarks(cloudBookmarks);
      }
    } else if (!pushedInitialRef.current) {
      try {
        if (localStorage.getItem(BOOKMARKS_EDITED_KEY) === 'true' && bookmarks.length > 0) {
          pushedInitialRef.current = true;
          onSyncBookmarks?.(bookmarks);
        }
      } catch {
        // ignore
      }
    }
  }, [isSignedIn, syncWithCloud, hasCloudBookmarksLoaded, cloudBookmarks]);

  const commitBookmarks = (next: BookmarkItem[]) => {
    setBookmarks(next);
    try {
      localStorage.setItem(BOOKMARKS_STORAGE_KEY, JSON.stringify(next));
      localStorage.setItem(BOOKMARKS_EDITED_KEY, 'true');
    } catch {
      // ignore storage errors
    }
    if (isSignedIn && syncWithCloud) {
      onSyncBookmarks?.(next);
    }
  };

  const toggleSyncWithCloud = (enabled: boolean) => {
    setSyncWithCloud(enabled);
    try {
      localStorage.setItem(BOOKMARKS_SYNC_KEY, String(enabled));
    } catch {
      // ignore
    }
    if (enabled && isSignedIn) {
      if (cloudBookmarks && cloudBookmarks.length > 0) {
        setBookmarks(cloudBookmarks);
      } else if (bookmarks.length > 0) {
        onSyncBookmarks?.(bookmarks);
      }
    }
  };

  const showTempFeedback = (msg: string) => {
    setBookmarkFeedback(msg);
    setTimeout(() => {
      setBookmarkFeedback((curr) => (curr === msg ? null : curr));
    }, 2600);
  };

  const handleExportBookmarks = () => {
    if (totalBookmarksCount === 0) {
      showTempFeedback('No hay favoritos para exportar');
      return;
    }
    const ts = Math.floor(Date.now() / 1000);
    const lines = [
      '<!DOCTYPE NETSCAPE-Bookmark-file-1>',
      '<META HTTP-EQUIV="Content-Type" CONTENT="text/html; charset=UTF-8">',
      '<TITLE>Favoritos de Organiza</TITLE>',
      '<H1>Favoritos</H1>',
      '<DL><p>',
      `    <DT><H3 ADD_DATE="${ts}" LAST_MODIFIED="${ts}">Favoritos</H3>`,
      '    <DL><p>',
    ];
    const appendNodes = (items: BookmarkItem[], indent: string) => {
      for (const bm of items) {
        if (bm.isFolder) {
          lines.push(`${indent}<DT><H3 ADD_DATE="${ts}" LAST_MODIFIED="${ts}">${escapeHtml(bm.title)}</H3>`);
          lines.push(`${indent}<DL><p>`);
          appendNodes(bm.children ?? [], indent + '    ');
          lines.push(`${indent}</DL><p>`);
        } else {
          lines.push(`${indent}<DT><A HREF="${escapeHtml(bm.url)}" ADD_DATE="${ts}">${escapeHtml(bm.title)}</A>`);
        }
      }
    };
    appendNodes(bookmarks, '        ');
    lines.push('    </DL><p>', '</DL><p>');
    const blob = new Blob([lines.join('\n')], {type: 'text/html;charset=utf-8'});
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = 'Favoritos-Organiza.html';
    document.body.appendChild(link);
    link.click();
    link.remove();
    URL.revokeObjectURL(url);
    showTempFeedback(`${totalBookmarksCount} favoritos exportados`);
  };

  const handleImportBookmarksFile = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    e.target.value = '';
    if (!file) return;
    try {
      const text = await file.text();
      const palette = ['#0A84FF', '#5856D6', '#30D158', '#FF9F0A', '#FF453A', '#30B0C7', '#AF52DE'];
      let imported: BookmarkItem[] = [];

      if (file.name.toLowerCase().endsWith('.json')) {
        const parsed = JSON.parse(text) as Array<{
          title?: string;
          name?: string;
          url?: string;
          urlString?: string;
          isFolder?: boolean;
          children?: unknown[];
        }>;
        if (Array.isArray(parsed)) {
          const mapJson = (arr: typeof parsed): BookmarkItem[] =>
            arr.flatMap((entry, idx): BookmarkItem[] => {
              if (entry.isFolder || Array.isArray(entry.children)) {
                const kids = mapJson((entry.children as typeof parsed) ?? []);
                if (kids.length === 0) return [];
                return [
                  {
                    id: `folder-${Date.now()}-${idx}`,
                    title: (entry.title || entry.name || 'Carpeta').trim().slice(0, 80),
                    url: '',
                    color: palette[idx % palette.length],
                    isFolder: true,
                    children: kids,
                  },
                ];
              }
              const rawUrl = (entry.url || entry.urlString || '').trim();
              if (!/^https?:\/\//i.test(rawUrl)) return [];
              const title = (entry.title || entry.name || getHost(rawUrl)).trim().slice(0, 80);
              return [
                {
                  id: `bm-${Date.now()}-${idx}`,
                  title,
                  url: rawUrl,
                  color: palette[idx % palette.length],
                },
              ];
            });
          imported = mapJson(parsed);
        }
      } else {
        imported = parseBookmarksHtmlHierarchy(text);
      }

      if (countLeafBookmarks(imported) === 0) {
        showTempFeedback('No se encontraron favoritos válidos');
        return;
      }

      const incomingFolderUrls = new Set(
        imported
          .filter((item) => item.isFolder)
          .flatMap((item) => collectAllLeafUrls(item.children ?? [])),
      );
      const cleanedExisting = bookmarks.filter(
        (item) => item.isFolder || !incomingFolderUrls.has(normalizeUrlKey(item.url)),
      );
      const existingSet = new Set(collectAllLeafUrls(cleanedExisting));
      const merged = mergeBookmarkTrees(imported, cleanedExisting, existingSet);

      if (merged.added === 0 && cleanedExisting.length === bookmarks.length) {
        showTempFeedback('Todos esos favoritos ya existían');
        return;
      }

      commitBookmarks(merged.next);
      showTempFeedback(
        merged.added > 0
          ? `${merged.added} favoritos importados con sus carpetas`
          : 'Favoritos organizados en sus carpetas',
      );
    } catch {
      showTempFeedback('No se pudo leer el archivo');
    }
  };

  const activeTab = tabs.find((t) => t.id === activeTabId) ?? tabs[0];
  const showSeparateStrip =
    tabLayout === 'separate' && (alwaysShowTabStripInSeparate || tabs.length > 1);

  const navigateTab = (rawInput: string) => {
    const resolved = resolveAddress(rawInput, searchEngine);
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
    const resolved = resolveAddress(newFavUrl, searchEngine);
    if (!resolved) return;
    const host = getHost(resolved);
    commitBookmarks([
      ...bookmarks,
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

  const renderSmartAddressForm = (compactMultiTab: boolean) => (
    <form
      onSubmit={(e) => {
        e.preventDefault();
        navigateTab(addressDraft);
      }}
      className={`group relative flex h-7 items-center rounded-lg border border-white/[0.14] bg-[#2a2d33]/80 px-2.5 focus-within:border-[#0A84FF] focus-within:bg-[#191b1f] ${
        compactMultiTab ? 'min-w-[240px] flex-[1.6] max-w-[460px]' : 'w-full max-w-xl'
      }`}
    >
      {compactMultiTab && tabs.length > 1 && !isEditingAddress && (
        <button
          type="button"
          onClick={() => handleCloseTab(activeTab.id)}
          title="Cerrar pestaña"
          className="mr-1.5 hidden h-4 w-4 shrink-0 items-center justify-center rounded-full text-[#98989f] group-hover:flex hover:bg-white/[0.12] hover:text-white"
        >
          <X className="h-2.5 w-2.5" />
        </button>
      )}
      {activeTab.url && !isEditingAddress ? (
        <button
          type="button"
          onClick={() => {
            setAddressDraft(activeTab.url);
            setIsEditingAddress(true);
          }}
          className="flex w-full items-center justify-center gap-1.5 text-xs font-medium text-[#f5f5f7]"
        >
          <Lock className="h-3 w-3 shrink-0 text-[#98989f]" />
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
  );

  return (
    <div className="relative flex h-full flex-col bg-[#16171a] text-[#f5f5f7]">
      {/* Safari Toolbar */}
      <div className="flex h-[42px] shrink-0 items-center justify-between gap-2.5 border-b border-white/[0.08] bg-[#1d1f23] px-3">
        <div className="flex shrink-0 items-center gap-1">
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

        {/* Center: Compact inline tabs + active URL bar OR Separate centered URL bar */}
        {tabLayout === 'compact' && tabs.length > 1 ? (
          <div className="flex min-w-0 flex-1 items-center overflow-x-auto px-1">
            <div className="mx-auto flex items-center gap-1">
              {tabs.map((tab) => {
                if (tab.id === activeTab.id) {
                  return <div key={tab.id} className="contents">{renderSmartAddressForm(true)}</div>;
                }
                return (
                  <div
                    key={tab.id}
                    onClick={() => setActiveTabId(tab.id)}
                    className="group flex h-7 w-[140px] shrink-0 cursor-pointer items-center gap-1.5 rounded-lg border border-white/[0.08] bg-white/[0.03] px-2 text-[11.5px] text-[#98989f] hover:bg-white/[0.07]"
                  >
                    <button
                      type="button"
                      onClick={(e) => {
                        e.stopPropagation();
                        handleCloseTab(tab.id);
                      }}
                      aria-label="Cerrar pestaña"
                      className="hidden h-4 w-4 shrink-0 items-center justify-center rounded-full hover:bg-white/[0.14] hover:text-white group-hover:flex"
                    >
                      <X className="h-2.5 w-2.5" />
                    </button>
                    <Globe className="h-3 w-3 shrink-0 text-[#98989f] group-hover:hidden" />
                    <span className="truncate">{tab.title}</span>
                  </div>
                );
              })}
            </div>
          </div>
        ) : (
          <div className="flex min-w-0 flex-1 justify-center">{renderSmartAddressForm(false)}</div>
        )}

        <div className="relative flex shrink-0 items-center gap-1">
          <button
            type="button"
            onClick={() => setShowFavoritesBar((v) => !v)}
            title="Mostrar barra de favoritos"
            className={`flex h-7 w-7 items-center justify-center rounded-md transition-colors ${
              showFavoritesBar
                ? 'bg-[#0A84FF]/15 text-[#0A84FF]'
                : 'text-[#f5f5f7]/75 hover:bg-white/[0.08]'
            }`}
          >
            <Star className="h-3.5 w-3.5" />
          </button>

          <button
            type="button"
            onClick={handleAddTab}
            title="Nueva pestaña"
            className="flex h-7 w-7 items-center justify-center rounded-md text-[#f5f5f7]/85 hover:bg-white/[0.08]"
          >
            <Plus className="h-4 w-4" />
          </button>

          <button
            type="button"
            onClick={() => setShowingSettings((v) => !v)}
            title="Ajustes del navegador"
            className={`flex h-7 w-7 items-center justify-center rounded-md transition-colors ${
              showingSettings
                ? 'bg-[#0A84FF]/15 text-[#0A84FF]'
                : 'text-[#f5f5f7]/75 hover:bg-white/[0.08]'
            }`}
          >
            <Settings className="h-3.5 w-3.5" />
          </button>

          {showingSettings && (
            <div className="absolute top-9 right-0 z-30 w-72 rounded-xl border border-white/[0.14] bg-[#202227] p-3.5 shadow-2xl">
              <div className="mb-3 flex items-center justify-between">
                <span className="text-xs font-semibold text-[#f5f5f7]">Ajustes del navegador</span>
                <button
                  type="button"
                  onClick={() => setShowingSettings(false)}
                  className="text-[#98989f] hover:text-white"
                >
                  <X className="h-3.5 w-3.5" />
                </button>
              </div>

              <div className="space-y-3 text-xs">
                <div>
                  <p className="mb-1.5 text-[11px] font-medium text-[#98989f]">
                    Disposición de pestañas
                  </p>
                  <div className="grid grid-cols-2 gap-2">
                    <button
                      type="button"
                      onClick={() => setTabLayout('compact')}
                      className={`rounded-lg border p-2 text-center transition-colors ${
                        tabLayout === 'compact'
                          ? 'border-[#0A84FF] bg-[#0A84FF]/10 text-[#0A84FF]'
                          : 'border-white/[0.1] bg-white/[0.02] text-[#f5f5f7] hover:bg-white/[0.05]'
                      }`}
                    >
                      <div className="mb-1.5 flex h-7 flex-col justify-between rounded bg-[#15171a] p-1">
                        <div className="flex items-center gap-1">
                          <span className="h-1.5 w-4 rounded-sm bg-white/15" />
                          <span className="h-1.5 flex-1 rounded-sm bg-[#0A84FF]/70" />
                          <span className="h-1.5 w-4 rounded-sm bg-white/15" />
                        </div>
                        <span className="h-2.5 w-full rounded-sm bg-white/5" />
                      </div>
                      <span className="text-[11px] font-medium">Compacta</span>
                    </button>

                    <button
                      type="button"
                      onClick={() => setTabLayout('separate')}
                      className={`rounded-lg border p-2 text-center transition-colors ${
                        tabLayout === 'separate'
                          ? 'border-[#0A84FF] bg-[#0A84FF]/10 text-[#0A84FF]'
                          : 'border-white/[0.1] bg-white/[0.02] text-[#f5f5f7] hover:bg-white/[0.05]'
                      }`}
                    >
                      <div className="mb-1.5 flex h-7 flex-col justify-between rounded bg-[#15171a] p-1">
                        <span className="mx-auto h-1.5 w-10 rounded-sm bg-white/30" />
                        <div className="flex gap-1">
                          <span className="h-1.5 flex-1 rounded-sm bg-white/15" />
                          <span className="h-1.5 flex-1 rounded-sm bg-[#0A84FF]/70" />
                        </div>
                      </div>
                      <span className="text-[11px] font-medium">Separada</span>
                    </button>
                  </div>
                </div>

                <label className="flex cursor-pointer items-center justify-between border-t border-white/[0.08] pt-2.5">
                  <span className="text-[#f5f5f7]">Barra de favoritos</span>
                  <input
                    type="checkbox"
                    checked={showFavoritesBar}
                    onChange={(e) => setShowFavoritesBar(e.target.checked)}
                    className="accent-[#0A84FF]"
                  />
                </label>

                {tabLayout === 'separate' && (
                  <label className="flex cursor-pointer items-center justify-between">
                    <span className="text-[#f5f5f7]">Mostrar siempre barra de pestañas</span>
                    <input
                      type="checkbox"
                      checked={alwaysShowTabStripInSeparate}
                      onChange={(e) => setAlwaysShowTabStripInSeparate(e.target.checked)}
                      className="accent-[#0A84FF]"
                    />
                  </label>
                )}

                <div className="flex items-center justify-between border-t border-white/[0.08] pt-2.5">
                  <span className="text-[#f5f5f7]">Buscador</span>
                  <select
                    value={searchEngine}
                    onChange={(e) => setSearchEngine(e.target.value as SearchEngineId)}
                    className="rounded-md border border-white/[0.12] bg-[#16171a] px-2 py-1 text-[11px] text-[#f5f5f7] focus:outline-none"
                  >
                    <option value="google">Google</option>
                    <option value="duckduckgo">DuckDuckGo</option>
                    <option value="bing">Bing</option>
                  </select>
                </div>

                <div className="space-y-2 border-t border-white/[0.08] pt-2.5">
                  <div className="flex items-center justify-between">
                    <span className="text-[11px] font-medium text-[#98989f]">Favoritos</span>
                    <span className="font-mono text-[10px] text-[#98989f]">{totalBookmarksCount}</span>
                  </div>
                  <label className="flex cursor-pointer items-center justify-between">
                    <span className="text-[11.5px] text-[#f5f5f7]">Sincronizar con Firebase</span>
                    <input
                      type="checkbox"
                      checked={syncWithCloud}
                      onChange={(e) => toggleSyncWithCloud(e.target.checked)}
                      className="accent-[#0A84FF]"
                    />
                  </label>
                  <input
                    ref={importInputRef}
                    type="file"
                    accept=".html,.htm,.json"
                    onChange={handleImportBookmarksFile}
                    className="hidden"
                  />
                  <div className="grid grid-cols-2 gap-2">
                    <button
                      type="button"
                      onClick={() => importInputRef.current?.click()}
                      className="inline-flex items-center justify-center gap-1.5 rounded-md border border-white/[0.12] bg-white/[0.03] px-2.5 py-1.5 text-[11px] font-medium text-[#f5f5f7] hover:bg-white/[0.08]"
                    >
                      <Upload className="h-3 w-3" />
                      Importar
                    </button>
                    <button
                      type="button"
                      onClick={handleExportBookmarks}
                      disabled={totalBookmarksCount === 0}
                      className="inline-flex items-center justify-center gap-1.5 rounded-md border border-white/[0.12] bg-white/[0.03] px-2.5 py-1.5 text-[11px] font-medium text-[#f5f5f7] hover:bg-white/[0.08] disabled:opacity-40"
                    >
                      <Download className="h-3 w-3" />
                      Exportar
                    </button>
                  </div>
                  {bookmarkFeedback && (
                    <p className="text-[10.5px] font-medium text-emerald-400">{bookmarkFeedback}</p>
                  )}
                </div>

                <div className="space-y-1 border-t border-white/[0.08] pt-2.5">
                  <span className="text-[11px] font-medium text-[#98989f]">
                    Contraseñas (macOS)
                  </span>
                  <p className="text-[10.5px] leading-relaxed text-[#98989f]">
                    Llavero de macOS + Touch ID, autocompletado e importación CSV desde Safari disponibles en la app nativa Organiza.app.
                  </p>
                </div>
              </div>
            </div>
          )}
        </div>
      </div>

      {/* Optional Favorites Bar */}
      {showFavoritesBar && bookmarks.length > 0 && (
        <div className="relative flex h-[26px] shrink-0 items-center border-b border-white/[0.08] bg-[#1b1d21] px-3">
          <div className="mx-auto flex items-center gap-1.5 overflow-x-auto">
            {bookmarks.map((bm) =>
              bm.isFolder ? (
                <div key={bm.id} className="relative shrink-0">
                  <button
                    type="button"
                    onClick={() => setOpenBarFolderId((curr) => (curr === bm.id ? null : bm.id))}
                    className="flex items-center gap-1.5 rounded bg-white/[0.05] px-2 py-0.5 text-[11px] text-[#f5f5f7]/90 hover:bg-white/[0.1]"
                  >
                    <Folder className="h-3 w-3 shrink-0" style={{color: bm.color}} />
                    <span>{bm.title}</span>
                    <ChevronDown className="h-2.5 w-2.5 text-[#98989f]" />
                  </button>
                  {openBarFolderId === bm.id && (
                    <div className="absolute top-6 left-0 z-30 min-w-[180px] rounded-lg border border-white/[0.14] bg-[#202227] p-1 shadow-xl">
                      {(bm.children ?? []).map((child) =>
                        child.isFolder ? (
                          <button
                            key={child.id}
                            type="button"
                            onClick={() => {
                              setOpenBarFolderId(null);
                              setCurrentStartFolderId(child.id);
                              navigateTab('');
                            }}
                            className="flex w-full items-center justify-between gap-2 rounded px-2 py-1 text-left text-[11px] text-[#f5f5f7] hover:bg-white/[0.08]"
                          >
                            <span className="flex items-center gap-1.5 truncate">
                              <Folder className="h-3 w-3 shrink-0" style={{color: child.color}} />
                              <span className="truncate">{child.title}</span>
                            </span>
                            <ChevronRight className="h-3 w-3 text-[#98989f]" />
                          </button>
                        ) : (
                          <button
                            key={child.id}
                            type="button"
                            onClick={() => {
                              setOpenBarFolderId(null);
                              navigateTab(child.url);
                            }}
                            className="flex w-full items-center gap-2 rounded px-2 py-1 text-left text-[11px] text-[#f5f5f7] hover:bg-white/[0.08]"
                          >
                            <Globe className="h-3 w-3 shrink-0 text-[#98989f]" />
                            <span className="truncate">{child.title}</span>
                          </button>
                        ),
                      )}
                    </div>
                  )}
                </div>
              ) : (
                <button
                  key={bm.id}
                  type="button"
                  onClick={() => navigateTab(bm.url)}
                  className="flex shrink-0 items-center gap-1.5 rounded bg-white/[0.04] px-2 py-0.5 text-[11px] text-[#f5f5f7]/90 hover:bg-white/[0.09]"
                >
                  <span
                    className="flex h-3 w-3 items-center justify-center rounded-[3px] text-[8px] font-bold text-white"
                    style={{backgroundColor: bm.color}}
                  >
                    {bm.title.slice(0, 1).toUpperCase()}
                  </span>
                  <span>{bm.title}</span>
                </button>
              ),
            )}
          </div>
        </div>
      )}

      {/* Conditional Tab Strip (shown in Separate mode) */}
      {showSeparateStrip && (
        <div className="flex h-[30px] shrink-0 items-center overflow-x-auto border-b border-white/[0.08] bg-[#181a1e] px-2">
          <div className="mx-auto flex items-center gap-1">
            {tabs.map((tab) => {
              const selected = tab.id === activeTab.id;
              return (
                <div
                  key={tab.id}
                  onClick={() => setActiveTabId(tab.id)}
                  className={`group flex h-6 w-[170px] shrink-0 cursor-pointer items-center justify-between gap-2 rounded-md px-2 text-[11.5px] ${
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
              {(() => {
                const breadcrumbs = currentStartFolderId
                  ? findFolderBreadcrumbs(bookmarks, currentStartFolderId)
                  : [];
                const activeFolder =
                  breadcrumbs.length > 0 ? breadcrumbs[breadcrumbs.length - 1] : null;
                const visibleBookmarks = activeFolder?.children ?? bookmarks;

                return (
                  <>
                    <div className="mb-4 flex items-center justify-between">
                      <div className="flex flex-wrap items-center gap-1.5">
                        <button
                          type="button"
                          onClick={() => setCurrentStartFolderId(null)}
                          className={`text-lg font-bold tracking-tight ${
                            activeFolder
                              ? 'text-[#98989f] hover:text-white'
                              : 'text-[#f5f5f7]'
                          }`}
                        >
                          Favoritos
                        </button>
                        {breadcrumbs.map((crumb) => (
                          <span key={crumb.id} className="flex items-center gap-1.5">
                            <ChevronRight className="h-4 w-4 text-[#98989f]" />
                            <button
                              type="button"
                              onClick={() => setCurrentStartFolderId(crumb.id)}
                              className={`text-lg font-bold tracking-tight ${
                                crumb.id === activeFolder?.id
                                  ? 'text-[#f5f5f7]'
                                  : 'text-[#98989f] hover:text-white'
                              }`}
                            >
                              {crumb.title}
                            </button>
                          </span>
                        ))}
                      </div>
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
                      {visibleBookmarks.map((bm) =>
                        bm.isFolder ? (
                          <div key={bm.id} className="group relative flex flex-col items-center gap-2">
                            <button
                              type="button"
                              onClick={() => setCurrentStartFolderId(bm.id)}
                              className="grid h-16 w-16 grid-cols-2 place-items-center gap-1 rounded-[15px] border border-white/20 bg-white/[0.07] p-2 shadow-md transition-transform hover:scale-[1.03]"
                            >
                              {(bm.children ?? []).slice(0, 4).map((child) => (
                                <span
                                  key={child.id}
                                  className="flex h-5 w-5 items-center justify-center rounded-[5px] text-[9px] font-bold text-white"
                                  style={{backgroundColor: child.color}}
                                >
                                  {child.isFolder ? (
                                    <Folder className="h-2.5 w-2.5" />
                                  ) : (
                                    child.title.slice(0, 1).toUpperCase()
                                  )}
                                </span>
                              ))}
                            </button>
                            <span className="max-w-full truncate text-xs font-medium text-[#f5f5f7]/90">
                              {bm.title}
                            </span>
                            <button
                              type="button"
                              onClick={() => {
                                if (currentStartFolderId === bm.id) setCurrentStartFolderId(null);
                                commitBookmarks(removeBookmarkFromTree(bookmarks, bm.id));
                              }}
                              title="Eliminar carpeta"
                              className="absolute -top-1.5 right-1 hidden rounded-full bg-[#1d1f23] p-1 text-[#98989f] shadow group-hover:flex hover:text-red-400"
                            >
                              <Trash2 className="h-3 w-3" />
                            </button>
                          </div>
                        ) : (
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
                              onClick={() =>
                                commitBookmarks(removeBookmarkFromTree(bookmarks, bm.id))
                              }
                              title="Quitar favorito"
                              className="absolute -top-1.5 right-1 hidden rounded-full bg-[#1d1f23] p-1 text-[#98989f] shadow group-hover:flex hover:text-red-400"
                            >
                              <Trash2 className="h-3 w-3" />
                            </button>
                          </div>
                        ),
                      )}
                    </div>
                  </>
                );
              })()}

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
