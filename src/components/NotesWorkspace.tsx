import React, {useEffect, useMemo, useRef, useState} from 'react';
import {
  ArrowDown,
  ArrowUp,
  Bold,
  Check,
  CheckSquare,
  ChevronDown,
  ChevronRight,
  Code,
  Copy,
  Download,
  ExternalLink,
  Eye,
  FileText,
  Folder,
  FolderPlus,
  Globe,
  Hash,
  Highlighter,
  Info,
  Italic,
  LayoutGrid,
  Link2,
  List,
  ListOrdered,
  Lock,
  LockOpen,
  Maximize2,
  MoreHorizontal,
  PanelLeft,
  Paperclip,
  Pin,
  Plus,
  Quote,
  RotateCcw,
  Search,
  SplitSquareHorizontal,
  Strikethrough,
  Table,
  Trash2,
  Underline,
  Upload,
  Wrench,
  X,
} from 'lucide-react';
import {LIMITS} from '../firestoreSync';
import {NoteFolder, NoteFolderColor, NoteItem} from '../types';
import {
  addLocalAttachment,
  checklistStats,
  clearLocalAttachments,
  downloadTextFile,
  extractCollapsibleSections,
  extractTables,
  extractUrls,
  extractWikiLinks,
  fileToBoundedAttachment,
  getLocalAttachments,
  LocalNoteAttachment,
  MarkdownTable,
  mergedTags,
  moveCompletedChecklistsToBottom,
  plainPreview,
  printNoteAsPdf,
  removeLocalAttachment,
  replaceTableInContent,
  toggleChecklistLine,
  wordCount,
} from '../utils/notesMarkdown';

type NotesScope =
  | {type: 'all'}
  | {type: 'pinned'}
  | {type: 'checklists'}
  | {type: 'locked'}
  | {type: 'trash'}
  | {type: 'folder'; id: string}
  | {type: 'tag'; tag: string};

type SortOption = 'updatedDesc' | 'updatedAsc' | 'createdDesc' | 'titleAsc';
type EditorMode = 'split' | 'edit' | 'read';

const FOLDER_COLORS: {key: NoteFolderColor; label: string; dotClass: string; textClass: string}[] = [
  {key: 'blue', label: 'Azul', dotClass: 'bg-[#0A84FF]', textClass: 'text-[#0A84FF]'},
  {key: 'amber', label: 'Ámbar', dotClass: 'bg-amber-400', textClass: 'text-amber-400'},
  {key: 'emerald', label: 'Esmeralda', dotClass: 'bg-emerald-400', textClass: 'text-emerald-400'},
  {key: 'purple', label: 'Morado', dotClass: 'bg-purple-400', textClass: 'text-purple-400'},
  {key: 'rose', label: 'Rosa', dotClass: 'bg-rose-400', textClass: 'text-rose-400'},
  {key: 'slate', label: 'Grafito', dotClass: 'bg-slate-400', textClass: 'text-slate-400'},
];

function folderColorClass(color: NoteFolderColor): string {
  return FOLDER_COLORS.find((c) => c.key === color)?.textClass ?? 'text-[#0A84FF]';
}

interface NotesWorkspaceProps {
  notes: NoteItem[];
  folders: NoteFolder[];
  selectedNoteId: string | null;
  onSelectNote: (id: string | null) => void;
  onCreateNote: (input?: {
    title?: string;
    content?: string;
    folderId?: string;
    tags?: string[];
  }) => Promise<NoteItem | null>;
  onUpdateNote: (
    id: string,
    patch: Partial<
      Pick<
        NoteItem,
        'title' | 'content' | 'isPinned' | 'folderId' | 'tags' | 'isTrashed' | 'trashedAt' | 'isLocked'
      >
    >,
    immediate?: boolean,
  ) => void;
  onDeleteNotePermanently: (id: string) => Promise<void>;
  onCreateFolder: (input: {
    name: string;
    parentId: string;
    color: NoteFolderColor;
  }) => Promise<NoteFolder | null>;
  onUpdateFolder: (id: string, patch: Partial<Pick<NoteFolder, 'name' | 'color'>>) => Promise<void>;
  onDeleteFolder: (id: string) => Promise<void>;
  onCreateTaskFromNote: (title: string, details: string) => Promise<void>;
  onCreateMaintFromNote: (title: string, assetName: string, notes: string) => Promise<void>;
}

function renderInlineFormatted(
  text: string,
  findQuery: string,
  onOpenWiki: (title: string) => void,
  onSelectTag: (tag: string) => void,
): React.ReactNode[] {
  const tokenRegex =
    /(\[\[[^\]\n]+\]\]|\*\*[^*\n]+\*\*|\*[^*\n]+\*|<u>[^<\n]+<\/u>|~~[^~\n]+~~|==[^=\n]+==|`[^`\n]+`|https?:\/\/[^\s)>\]"']+|(?:^|\s)#[a-zA-Z0-9_áéíóúÁÉÍÓÚñÑ-]{2,32})/g;

  const nodes: React.ReactNode[] = [];
  let lastIndex = 0;
  let keyCounter = 0;

  const pushHighlightedPlain = (plain: string) => {
    if (!plain) return;
    const q = findQuery.trim();
    if (!q) {
      nodes.push(<React.Fragment key={`p-${keyCounter++}`}>{plain}</React.Fragment>);
      return;
    }
    const lower = plain.toLowerCase();
    const qLower = q.toLowerCase();
    let idx = 0;
    while (idx < plain.length) {
      const hit = lower.indexOf(qLower, idx);
      if (hit === -1) {
        nodes.push(<React.Fragment key={`p-${keyCounter++}`}>{plain.slice(idx)}</React.Fragment>);
        break;
      }
      if (hit > idx) {
        nodes.push(
          <React.Fragment key={`p-${keyCounter++}`}>{plain.slice(idx, hit)}</React.Fragment>,
        );
      }
      nodes.push(
        <mark
          key={`m-${keyCounter++}`}
          className="rounded-sm bg-amber-400/75 px-0.5 text-black"
        >
          {plain.slice(hit, hit + q.length)}
        </mark>,
      );
      idx = hit + q.length;
    }
  };

  for (const match of text.matchAll(tokenRegex)) {
    const raw = match[0];
    const start = match.index ?? 0;
    if (start > lastIndex) {
      pushHighlightedPlain(text.slice(lastIndex, start));
    }

    if (raw.startsWith('[[') && raw.endsWith(']]')) {
      const target = raw.slice(2, -2).trim();
      nodes.push(
        <button
          key={`w-${keyCounter++}`}
          type="button"
          onClick={() => onOpenWiki(target)}
          className="text-[#0A84FF] underline decoration-[#0A84FF]/50 underline-offset-2 hover:text-blue-400"
        >
          {raw}
        </button>,
      );
    } else if (raw.startsWith('**') && raw.endsWith('**')) {
      nodes.push(
        <strong key={`b-${keyCounter++}`} className="font-semibold text-[#f5f5f7]">
          {raw.slice(2, -2)}
        </strong>,
      );
    } else if (raw.startsWith('*') && raw.endsWith('*')) {
      nodes.push(
        <em key={`i-${keyCounter++}`} className="italic text-slate-200">
          {raw.slice(1, -1)}
        </em>,
      );
    } else if (raw.startsWith('<u>') && raw.endsWith('</u>')) {
      nodes.push(
        <span key={`u-${keyCounter++}`} className="underline underline-offset-2">
          {raw.slice(3, -4)}
        </span>,
      );
    } else if (raw.startsWith('~~') && raw.endsWith('~~')) {
      nodes.push(
        <span key={`s-${keyCounter++}`} className="text-[#98989f] line-through">
          {raw.slice(2, -2)}
        </span>,
      );
    } else if (raw.startsWith('==') && raw.endsWith('==')) {
      nodes.push(
        <mark
          key={`h-${keyCounter++}`}
          className="rounded-sm bg-amber-400/25 px-1 text-[#f5f5f7]"
        >
          {raw.slice(2, -2)}
        </mark>,
      );
    } else if (raw.startsWith('`') && raw.endsWith('`')) {
      nodes.push(
        <code
          key={`c-${keyCounter++}`}
          className="rounded bg-white/[0.08] px-1.5 py-0.5 font-mono text-[12px] text-sky-200"
        >
          {raw.slice(1, -1)}
        </code>,
      );
    } else if (raw.startsWith('http://') || raw.startsWith('https://')) {
      nodes.push(
        <a
          key={`url-${keyCounter++}`}
          href={raw}
          target="_blank"
          rel="noopener noreferrer"
          className="text-[#0A84FF] underline underline-offset-2 hover:text-blue-400"
        >
          {raw}
        </a>,
      );
    } else if (raw.trimStart().startsWith('#')) {
      const lead = raw.slice(0, raw.indexOf('#'));
      const tagToken = raw.slice(raw.indexOf('#') + 1);
      if (lead) nodes.push(<React.Fragment key={`tl-${keyCounter++}`}>{lead}</React.Fragment>);
      nodes.push(
        <button
          key={`t-${keyCounter++}`}
          type="button"
          onClick={() => onSelectTag(tagToken.toLowerCase())}
          className="font-medium text-amber-400 hover:underline"
        >
          #{tagToken}
        </button>,
      );
    } else {
      pushHighlightedPlain(raw);
    }

    lastIndex = start + raw.length;
  }

  if (lastIndex < text.length) {
    pushHighlightedPlain(text.slice(lastIndex));
  }

  return nodes;
}

export function NotesWorkspace({
  notes,
  folders,
  selectedNoteId,
  onSelectNote,
  onCreateNote,
  onUpdateNote,
  onDeleteNotePermanently,
  onCreateFolder,
  onUpdateFolder,
  onDeleteFolder,
  onCreateTaskFromNote,
  onCreateMaintFromNote,
}: NotesWorkspaceProps) {
  const [scope, setScope] = useState<NotesScope>({type: 'all'});
  const [sidebarOpen, setSidebarOpen] = useState(true);
  const [viewMode, setViewMode] = useState<'list' | 'gallery'>('list');
  const [sortOption, setSortOption] = useState<SortOption>('updatedDesc');
  const [editorMode, setEditorMode] = useState<EditorMode>('split');
  const [showFormatBar, setShowFormatBar] = useState(true);
  const [searchText, setSearchText] = useState('');
  const [unlockedIds, setUnlockedIds] = useState<Record<string, boolean>>({});

  // In-note find
  const [findOpen, setFindOpen] = useState(false);
  const [findQuery, setFindQuery] = useState('');
  const [activeFindIdx, setActiveFindIdx] = useState(0);

  // Popovers & Modals
  const [tagMenuOpen, setTagMenuOpen] = useState(false);
  const [newTagInput, setNewTagInput] = useState('');
  const [infoOpen, setInfoOpen] = useState(false);
  const [actionsMenuOpen, setActionsMenuOpen] = useState(false);
  const [folderModal, setFolderModal] = useState<{
    open: boolean;
    editing: NoteFolder | null;
    parentId: string;
    name: string;
    color: NoteFolderColor;
  }>({open: false, editing: null, parentId: '', name: '', color: 'blue'});

  const [editingTable, setEditingTable] = useState<MarkdownTable | null>(null);
  const [focusModalOpen, setFocusModalOpen] = useState(false);
  const [taskModal, setTaskModal] = useState<{open: boolean; title: string; details: string}>({
    open: false,
    title: '',
    details: '',
  });
  const [maintModal, setMaintModal] = useState<{
    open: boolean;
    title: string;
    assetName: string;
    notes: string;
  }>({open: false, title: '', assetName: '', notes: ''});

  const [attachments, setAttachments] = useState<LocalNoteAttachment[]>([]);
  const [bannerMsg, setBannerMsg] = useState<string | null>(null);

  const textareaRef = useRef<HTMLTextAreaElement | null>(null);
  const importInputRef = useRef<HTMLInputElement | null>(null);
  const attachInputRef = useRef<HTMLInputElement | null>(null);

  const showBanner = (msg: string) => {
    setBannerMsg(msg);
    setTimeout(() => {
      setBannerMsg((prev) => (prev === msg ? null : prev));
    }, 2400);
  };

  const activeNotes = useMemo(() => notes.filter((n) => !n.isTrashed), [notes]);
  const trashedNotes = useMemo(() => notes.filter((n) => n.isTrashed), [notes]);

  const allTags = useMemo(() => {
    const counts = new Map<string, number>();
    for (const n of activeNotes) {
      for (const t of mergedTags(n)) {
        counts.set(t, (counts.get(t) ?? 0) + 1);
      }
    }
    return [...counts.entries()].sort((a, b) => a[0].localeCompare(b[0]));
  }, [activeNotes]);

  const scopedNotes = useMemo(() => {
    let base: NoteItem[] = [];
    if (scope.type === 'all') base = activeNotes;
    else if (scope.type === 'pinned') base = activeNotes.filter((n) => n.isPinned);
    else if (scope.type === 'checklists')
      base = activeNotes.filter((n) => checklistStats(n.content).total > 0);
    else if (scope.type === 'locked') base = activeNotes.filter((n) => n.isLocked);
    else if (scope.type === 'trash') base = trashedNotes;
    else if (scope.type === 'folder') {
      const childIds = new Set(folders.filter((f) => f.parentId === scope.id).map((f) => f.id));
      base = activeNotes.filter((n) => n.folderId === scope.id || childIds.has(n.folderId));
    } else if (scope.type === 'tag') {
      base = activeNotes.filter((n) => mergedTags(n).includes(scope.tag.toLowerCase()));
    }

    const q = searchText.trim().toLowerCase();
    const filtered = !q
      ? base
      : base.filter(
          (n) =>
            n.title.toLowerCase().includes(q) ||
            n.content.toLowerCase().includes(q) ||
            mergedTags(n).some((t) => t.includes(q)),
        );

    return [...filtered].sort((a, b) => {
      if (scope.type !== 'trash' && a.isPinned !== b.isPinned) {
        return a.isPinned ? -1 : 1;
      }
      if (sortOption === 'updatedDesc') return b.updatedAt.localeCompare(a.updatedAt);
      if (sortOption === 'updatedAsc') return a.updatedAt.localeCompare(b.updatedAt);
      if (sortOption === 'createdDesc') return b.createdAt.localeCompare(a.createdAt);
      return (a.title || 'Sin título').localeCompare(b.title || 'Sin título');
    });
  }, [activeNotes, trashedNotes, folders, scope, searchText, sortOption]);

  const groupedNotes = useMemo(() => {
    if (scope.type === 'trash' || sortOption !== 'updatedDesc') {
      return scopedNotes.length
        ? [{label: scope.type === 'trash' ? 'Papelera' : 'Notas', items: scopedNotes}]
        : [];
    }
    const now = new Date();
    const startOfToday = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
    const sevenDaysAgo = startOfToday - 7 * 86400 * 1000;

    const pinned: NoteItem[] = [];
    const today: NoteItem[] = [];
    const week: NoteItem[] = [];
    const older: NoteItem[] = [];

    for (const n of scopedNotes) {
      const ts = new Date(n.updatedAt).getTime();
      if (n.isPinned) pinned.push(n);
      else if (ts >= startOfToday) today.push(n);
      else if (ts >= sevenDaysAgo) week.push(n);
      else older.push(n);
    }
    const out: {label: string; items: NoteItem[]}[] = [];
    if (pinned.length) out.push({label: 'Fijadas', items: pinned});
    if (today.length) out.push({label: 'Hoy', items: today});
    if (week.length) out.push({label: 'Últimos 7 días', items: week});
    if (older.length) out.push({label: 'Anteriores', items: older});
    return out;
  }, [scopedNotes, scope.type, sortOption]);

  const selectedNote = useMemo(() => {
    if (!selectedNoteId) return null;
    return scopedNotes.find((n) => n.id === selectedNoteId) ?? notes.find((n) => n.id === selectedNoteId) ?? null;
  }, [selectedNoteId, scopedNotes, notes]);

  useEffect(() => {
    if (selectedNote) {
      setAttachments(getLocalAttachments(selectedNote.id));
    } else {
      setAttachments([]);
    }
  }, [selectedNote?.id]);

  // In-Note Search Matches
  const findMatches = useMemo(() => {
    if (!selectedNote || !findQuery.trim()) return [] as number[];
    const q = findQuery.toLowerCase();
    const text = selectedNote.content.toLowerCase();
    const hits: number[] = [];
    let pos = 0;
    while (pos < text.length) {
      const hit = text.indexOf(q, pos);
      if (hit === -1) break;
      hits.push(hit);
      pos = hit + Math.max(1, q.length);
    }
    return hits;
  }, [selectedNote?.content, findQuery]);

  const jumpToMatch = (index: number) => {
    if (!findMatches.length || !textareaRef.current) return;
    const norm = ((index % findMatches.length) + findMatches.length) % findMatches.length;
    setActiveFindIdx(norm);
    const pos = findMatches[norm];
    textareaRef.current.focus();
    textareaRef.current.setSelectionRange(pos, pos + findQuery.trim().length);
  };

  // Textarea Editing Helpers
  const applyTextEdit = (
    transform: (
      value: string,
      selStart: number,
      selEnd: number,
    ) => {nextValue: string; nextSelStart: number; nextSelEnd: number},
  ) => {
    if (!selectedNote || selectedNote.isTrashed) return;
    const el = textareaRef.current;
    const val = selectedNote.content;
    const start = el ? el.selectionStart : val.length;
    const end = el ? el.selectionEnd : val.length;
    const {nextValue, nextSelStart, nextSelEnd} = transform(val, start, end);
    onUpdateNote(selectedNote.id, {content: nextValue});
    requestAnimationFrame(() => {
      if (textareaRef.current) {
        textareaRef.current.focus();
        textareaRef.current.setSelectionRange(nextSelStart, nextSelEnd);
      }
    });
  };

  const wrapSelection = (prefix: string, suffix: string) => {
    applyTextEdit((val, start, end) => {
      const sel = val.slice(start, end);
      if (sel.startsWith(prefix) && sel.endsWith(suffix) && sel.length >= prefix.length + suffix.length) {
        const inner = sel.slice(prefix.length, sel.length - suffix.length);
        const nextValue = val.slice(0, start) + inner + val.slice(end);
        return {nextValue, nextSelStart: start, nextSelEnd: start + inner.length};
      }
      const nextValue = val.slice(0, start) + prefix + sel + suffix + val.slice(end);
      if (start === end) {
        return {
          nextValue,
          nextSelStart: start + prefix.length,
          nextSelEnd: start + prefix.length,
        };
      }
      return {
        nextValue,
        nextSelStart: start + prefix.length,
        nextSelEnd: start + prefix.length + sel.length,
      };
    });
  };

  const toggleLinePrefix = (prefix: string, alternatives: string[] = []) => {
    applyTextEdit((val, start, end) => {
      const lineStart = val.lastIndexOf('\n', Math.max(0, start - 1)) + 1;
      const lineEndIdx = val.indexOf('\n', end);
      const lineEnd = lineEndIdx === -1 ? val.length : lineEndIdx;
      const block = val.slice(lineStart, lineEnd);
      const lines = block.split('\n');
      const allHave = lines.every((l) => l.startsWith(prefix));
      const updated = lines
        .map((l) => {
          if (allHave) return l.slice(prefix.length);
          let clean = l;
          for (const alt of alternatives) {
            if (clean.startsWith(alt)) {
              clean = clean.slice(alt.length);
              break;
            }
          }
          return prefix + clean;
        })
        .join('\n');
      const nextValue = val.slice(0, lineStart) + updated + val.slice(lineEnd);
      return {
        nextValue,
        nextSelStart: lineStart + updated.length,
        nextSelEnd: lineStart + updated.length,
      };
    });
  };

  const applyHeading = (level: 0 | 1 | 2 | 3) => {
    applyTextEdit((val, start) => {
      const lineStart = val.lastIndexOf('\n', Math.max(0, start - 1)) + 1;
      const lineEndIdx = val.indexOf('\n', start);
      const lineEnd = lineEndIdx === -1 ? val.length : lineEndIdx;
      let line = val.slice(lineStart, lineEnd);
      line = line.replace(/^#{1,3}\s/, '');
      const prefix = level === 1 ? '# ' : level === 2 ? '## ' : level === 3 ? '### ' : '';
      const updated = prefix + line;
      return {
        nextValue: val.slice(0, lineStart) + updated + val.slice(lineEnd),
        nextSelStart: lineStart + updated.length,
        nextSelEnd: lineStart + updated.length,
      };
    });
  };

  const insertSnippet = (snippet: string) => {
    applyTextEdit((val, start, end) => ({
      nextValue: val.slice(0, start) + snippet + val.slice(end),
      nextSelStart: start + snippet.length,
      nextSelEnd: start + snippet.length,
    }));
  };

  const handleTextareaKeyDown = (e: React.KeyboardEvent<HTMLTextAreaElement>) => {
    const mod = e.metaKey || e.ctrlKey;
    if (mod && e.key.toLowerCase() === 'b') {
      e.preventDefault();
      wrapSelection('**', '**');
      return;
    }
    if (mod && e.key.toLowerCase() === 'i') {
      e.preventDefault();
      wrapSelection('*', '*');
      return;
    }
    if (mod && e.key.toLowerCase() === 'u') {
      e.preventDefault();
      wrapSelection('<u>', '</u>');
      return;
    }
    if (mod && e.key.toLowerCase() === 'f') {
      e.preventDefault();
      setFindOpen(true);
      return;
    }
    if (e.key === 'Tab' && selectedNote) {
      e.preventDefault();
      insertSnippet('  ');
      return;
    }
    if (e.key === 'Enter' && selectedNote && !selectedNote.isTrashed) {
      const el = e.currentTarget;
      const start = el.selectionStart;
      if (start === el.selectionEnd) {
        const val = selectedNote.content;
        const lineStart = val.lastIndexOf('\n', Math.max(0, start - 1)) + 1;
        const line = val.slice(lineStart, start);
        const matchCheck = line.match(/^(\s*)- \[[ xX]\] (.*)$/);
        const matchBullet = line.match(/^(\s*)([-*]) (.*)$/);
        const matchNum = line.match(/^(\s*)(\d+)\. (.*)$/);
        const matchQuote = line.match(/^(\s*)> (.*)$/);

        if (matchCheck) {
          e.preventDefault();
          if (!matchCheck[2].trim()) {
            applyTextEdit((v) => ({
              nextValue: v.slice(0, lineStart) + v.slice(start),
              nextSelStart: lineStart,
              nextSelEnd: lineStart,
            }));
          } else {
            insertSnippet(`\n${matchCheck[1]}- [ ] `);
          }
        } else if (matchBullet) {
          e.preventDefault();
          if (!matchBullet[3].trim()) {
            applyTextEdit((v) => ({
              nextValue: v.slice(0, lineStart) + v.slice(start),
              nextSelStart: lineStart,
              nextSelEnd: lineStart,
            }));
          } else {
            insertSnippet(`\n${matchBullet[1]}${matchBullet[2]} `);
          }
        } else if (matchNum) {
          e.preventDefault();
          if (!matchNum[3].trim()) {
            applyTextEdit((v) => ({
              nextValue: v.slice(0, lineStart) + v.slice(start),
              nextSelStart: lineStart,
              nextSelEnd: lineStart,
            }));
          } else {
            insertSnippet(`\n${matchNum[1]}${Number(matchNum[2]) + 1}. `);
          }
        } else if (matchQuote) {
          e.preventDefault();
          if (!matchQuote[2].trim()) {
            applyTextEdit((v) => ({
              nextValue: v.slice(0, lineStart) + v.slice(start),
              nextSelStart: lineStart,
              nextSelEnd: lineStart,
            }));
          } else {
            insertSnippet(`\n${matchQuote[1]}> `);
          }
        }
      }
    }
  };

  const handleOpenOrCreateWikiNote = async (title: string) => {
    const clean = title.trim();
    if (!clean) return;
    const hit = activeNotes.find((n) => n.title.toLowerCase() === clean.toLowerCase());
    if (hit) {
      onSelectNote(hit.id);
      return;
    }
    const created = await onCreateNote({
      title: clean,
      content: '',
      folderId: selectedNote?.folderId ?? '',
    });
    if (created) onSelectNote(created.id);
  };

  const handleImportFiles = async (files: FileList | null) => {
    if (!files || !files.length) return;
    for (const file of Array.from(files)) {
      const raw = await file.text();
      let title = file.name.replace(/\.(md|txt)$/i, '');
      let content = raw;
      const lines = raw.split('\n');
      if (lines[0]?.startsWith('# ')) {
        title = lines[0].slice(2).trim() || title;
        content = lines.slice(1).join('\n').trimStart();
      }
      const created = await onCreateNote({
        title: title.slice(0, LIMITS.TITLE_MAX),
        content: content.slice(0, LIMITS.CONTENT_MAX),
        folderId: scope.type === 'folder' ? scope.id : '',
      });
      if (created) onSelectNote(created.id);
    }
  };

  const handleAttachFiles = async (files: FileList | null) => {
    if (!files || !selectedNote) return;
    let added = 0;
    for (const file of Array.from(files)) {
      const att = await fileToBoundedAttachment(file);
      if (att) {
        const next = addLocalAttachment(selectedNote.id, att);
        setAttachments(next);
        added++;
      }
    }
    if (added > 0) {
      showBanner(`${added} adjunto(s) guardado(s) localmente`);
    } else {
      showBanner('Archivo demasiado grande (máx. 1.5 MB por adjunto local)');
    }
  };

  const handlePasteInEditor = async (e: React.ClipboardEvent<HTMLTextAreaElement>) => {
    if (!selectedNote || selectedNote.isTrashed) return;
    const items = Array.from(e.clipboardData.items);
    const imgItem = items.find((it) => it.type.startsWith('image/'));
    if (imgItem) {
      const file = imgItem.getAsFile();
      if (file) {
        e.preventDefault();
        const att = await fileToBoundedAttachment(file);
        if (att) {
          setAttachments(addLocalAttachment(selectedNote.id, att));
          showBanner('Imagen pegada y adjuntada localmente');
        }
      }
    }
  };

  const scopeTitle = useMemo(() => {
    if (scope.type === 'all') return 'Todas las notas';
    if (scope.type === 'pinned') return 'Fijadas';
    if (scope.type === 'checklists') return 'Con pendientes';
    if (scope.type === 'locked') return 'Bloqueadas';
    if (scope.type === 'trash') return 'Eliminadas';
    if (scope.type === 'tag') return `#${scope.tag}`;
    return folders.find((f) => f.id === scope.id)?.name ?? 'Carpeta';
  }, [scope, folders]);

  const creationFolderId = scope.type === 'folder' ? scope.id : '';

  const renderMarkdownPreview = (note: NoteItem) => {
    const lines = note.content.split('\n');
    const blocks: React.ReactNode[] = [];
    let i = 0;

    while (i < lines.length) {
      const line = lines[i];
      const trimmed = line.trim();

      // Fenced code block
      if (trimmed.startsWith('```')) {
        const codeLines: string[] = [];
        const start = i;
        i++;
        while (i < lines.length && !lines[i].trim().startsWith('```')) {
          codeLines.push(lines[i]);
          i++;
        }
        blocks.push(
          <pre
            key={`code-${start}`}
            className="my-2 overflow-x-auto rounded-md border border-white/[0.08] bg-[#16171a] p-3 font-mono text-xs text-sky-200"
          >
            <code>{codeLines.join('\n')}</code>
          </pre>,
        );
        i++;
        continue;
      }

      // Collapsible <details>
      if (trimmed.toLowerCase().startsWith('<details>')) {
        const start = i;
        let summary = 'Sección desplegable';
        const bodyLines: string[] = [];
        i++;
        while (i < lines.length && !lines[i].trim().toLowerCase().startsWith('</details>')) {
          const cur = lines[i].trim();
          if (cur.toLowerCase().startsWith('<summary>')) {
            summary = cur.replace(/<\/?summary>/gi, '').trim() || 'Sección desplegable';
          } else {
            bodyLines.push(lines[i]);
          }
          i++;
        }
        blocks.push(
          <details
            key={`det-${start}`}
            className="my-2 rounded-md border border-white/[0.08] bg-[#1d1f23] px-3 py-2 text-xs"
          >
            <summary className="cursor-pointer font-medium text-[#f5f5f7] select-none">
              {summary}
            </summary>
            <div className="mt-2 whitespace-pre-wrap text-slate-300">
              {bodyLines.join('\n').trim() || 'Sin contenido'}
            </div>
          </details>,
        );
        i++;
        continue;
      }

      // Markdown table
      const matchedTable = extractTables(note.content).find((t) => t.startLine === i);
      if (matchedTable) {
        blocks.push(
          <div
            key={`tbl-${matchedTable.id}`}
            className="my-2 overflow-x-auto rounded-md border border-white/[0.08] bg-[#1d1f23]"
          >
            <div className="flex items-center justify-between border-b border-white/[0.08] px-3 py-1.5 text-[11px] text-[#98989f]">
              <span className="tabular-nums">
                Tabla · {matchedTable.headers.length} cols · {matchedTable.rows.length} filas
              </span>
              {!note.isTrashed && (
                <button
                  type="button"
                  onClick={() => setEditingTable(matchedTable)}
                  className="font-medium text-[#0A84FF] hover:underline"
                >
                  Editar tabla
                </button>
              )}
            </div>
            <table className="w-full border-collapse text-left text-xs">
              <thead>
                <tr className="border-b border-white/[0.08] bg-white/[0.03]">
                  {matchedTable.headers.map((h, ci) => (
                    <th key={ci} className="px-3 py-1.5 font-semibold text-[#f5f5f7]">
                      {h}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody className="divide-y divide-white/[0.06]">
                {matchedTable.rows.map((r, ri) => (
                  <tr key={ri}>
                    {matchedTable.headers.map((_, ci) => (
                      <td key={ci} className="px-3 py-1.5 text-slate-300">
                        {r[ci] ?? ''}
                      </td>
                    ))}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>,
        );
        i = matchedTable.endLine + 1;
        continue;
      }

      // Checklist item
      const checkMatch = line.match(/^(\s*)- \[([ xX])\] ?(.*)$/);
      if (checkMatch) {
        const lineIdx = i;
        const checked = checkMatch[2].toLowerCase() === 'x';
        const indentPx = Math.floor(checkMatch[1].length / 2) * 16;
        const itemText = checkMatch[3] ?? '';
        blocks.push(
          <div
            key={`chk-${lineIdx}`}
            style={{paddingLeft: indentPx}}
            className="group flex items-start gap-2 py-0.5 text-sm"
          >
            <button
              type="button"
              disabled={note.isTrashed}
              onClick={() =>
                onUpdateNote(note.id, {
                  content: toggleChecklistLine(note.content, lineIdx),
                })
              }
              className={`mt-0.5 h-4 w-4 shrink-0 rounded border flex items-center justify-center transition-colors ${
                checked
                  ? 'border-emerald-500 bg-emerald-500/20 text-emerald-400'
                  : 'border-slate-600 text-transparent hover:border-[#0A84FF]'
              }`}
              aria-label="Marcar pendiente"
            >
              <Check className="h-3 w-3" />
            </button>
            <span
              className={`flex-1 ${checked ? 'text-[#98989f] line-through' : 'text-[#f5f5f7]'}`}
            >
              {itemText
                ? renderInlineFormatted(itemText, findQuery, handleOpenOrCreateWikiNote, (t) =>
                    setScope({type: 'tag', tag: t}),
                  )
                : 'Elemento sin texto'}
            </span>
            {!note.isTrashed && itemText.trim() && (
              <button
                type="button"
                onClick={() =>
                  setTaskModal({
                    open: true,
                    title: itemText.trim().slice(0, LIMITS.TITLE_MAX),
                    details: `Creada desde nota: ${note.title || 'Sin título'}`,
                  })
                }
                title="Convertir en tarea"
                className="opacity-0 group-hover:opacity-100 text-[11px] text-[#98989f] hover:text-[#0A84FF]"
              >
                → Tarea
              </button>
            )}
          </div>,
        );
        i++;
        continue;
      }

      // Headings
      if (line.startsWith('# ')) {
        blocks.push(
          <h2 key={`h1-${i}`} className="mt-3 mb-1 text-xl font-bold text-[#f5f5f7]">
            {renderInlineFormatted(line.slice(2), findQuery, handleOpenOrCreateWikiNote, (t) =>
              setScope({type: 'tag', tag: t}),
            )}
          </h2>,
        );
      } else if (line.startsWith('## ')) {
        blocks.push(
          <h3 key={`h2-${i}`} className="mt-2.5 mb-1 text-base font-semibold text-[#f5f5f7]">
            {renderInlineFormatted(line.slice(3), findQuery, handleOpenOrCreateWikiNote, (t) =>
              setScope({type: 'tag', tag: t}),
            )}
          </h3>,
        );
      } else if (line.startsWith('### ')) {
        blocks.push(
          <h4 key={`h3-${i}`} className="mt-2 mb-0.5 text-sm font-semibold text-slate-200">
            {renderInlineFormatted(line.slice(4), findQuery, handleOpenOrCreateWikiNote, (t) =>
              setScope({type: 'tag', tag: t}),
            )}
          </h4>,
        );
      } else if (line.startsWith('> ')) {
        blocks.push(
          <blockquote
            key={`q-${i}`}
            className="my-1 border-l-2 border-[#0A84FF] pl-3 text-sm italic text-slate-300"
          >
            {renderInlineFormatted(line.slice(2), findQuery, handleOpenOrCreateWikiNote, (t) =>
              setScope({type: 'tag', tag: t}),
            )}
          </blockquote>,
        );
      } else if (/^\s*[-*] /.test(line)) {
        const m = line.match(/^(\s*)[-*] (.*)$/);
        blocks.push(
          <div
            key={`ul-${i}`}
            style={{paddingLeft: Math.floor((m?.[1].length ?? 0) / 2) * 16}}
            className="flex items-start gap-2 py-0.5 text-sm text-slate-200"
          >
            <span className="mt-2 h-1.5 w-1.5 shrink-0 rounded-full bg-[#98989f]" />
            <span>
              {renderInlineFormatted(m?.[2] ?? '', findQuery, handleOpenOrCreateWikiNote, (t) =>
                setScope({type: 'tag', tag: t}),
              )}
            </span>
          </div>,
        );
      } else if (/^\s*\d+\. /.test(line)) {
        const m = line.match(/^(\s*)(\d+)\. (.*)$/);
        blocks.push(
          <div
            key={`ol-${i}`}
            style={{paddingLeft: Math.floor((m?.[1].length ?? 0) / 2) * 16}}
            className="flex items-start gap-2 py-0.5 text-sm text-slate-200"
          >
            <span className="font-mono text-xs text-[#98989f] tabular-nums pt-0.5">
              {m?.[2]}.
            </span>
            <span>
              {renderInlineFormatted(m?.[3] ?? '', findQuery, handleOpenOrCreateWikiNote, (t) =>
                setScope({type: 'tag', tag: t}),
              )}
            </span>
          </div>,
        );
      } else if (!trimmed) {
        blocks.push(<div key={`sp-${i}`} className="h-2.5" />);
      } else {
        blocks.push(
          <p key={`p-${i}`} className="py-0.5 text-sm leading-relaxed text-slate-200">
            {renderInlineFormatted(line, findQuery, handleOpenOrCreateWikiNote, (t) =>
              setScope({type: 'tag', tag: t}),
            )}
          </p>,
        );
      }
      i++;
    }

    const sections = extractCollapsibleSections(note.content);
    void sections;

    return <div className="space-y-0.5">{blocks}</div>;
  };

  const backlinks = useMemo(() => {
    if (!selectedNote || !selectedNote.title.trim()) return [];
    const target = selectedNote.title.trim().toLowerCase();
    return activeNotes.filter(
      (n) =>
        n.id !== selectedNote.id &&
        extractWikiLinks(n.content).some((w) => w.toLowerCase() === target),
    );
  }, [selectedNote, activeNotes]);

  const isLockedHidden = Boolean(selectedNote?.isLocked && !unlockedIds[selectedNote.id]);

  return (
    <div className="flex h-full min-h-[540px] w-full bg-[#16171a] text-[#f5f5f7]">
      <input
        ref={importInputRef}
        type="file"
        accept=".md,.txt,text/markdown,text/plain"
        multiple
        className="hidden"
        onChange={(e) => {
          void handleImportFiles(e.target.files);
          e.target.value = '';
        }}
      />
      <input
        ref={attachInputRef}
        type="file"
        accept="image/*,.pdf,.txt,.md,.csv"
        multiple
        className="hidden"
        onChange={(e) => {
          void handleAttachFiles(e.target.files);
          e.target.value = '';
        }}
      />

      {/* Column 1: Folders, Smart Views & Tags */}
      {sidebarOpen && (
        <aside className="flex w-56 shrink-0 flex-col border-r border-white/[0.08] bg-[#1d1f23]">
          <div className="flex items-center justify-between border-b border-white/[0.08] px-3.5 py-2.5">
            <span className="text-xs font-semibold tracking-tight text-[#f5f5f7]">Carpetas</span>
            <button
              type="button"
              onClick={() =>
                setFolderModal({open: true, editing: null, parentId: '', name: '', color: 'blue'})
              }
              title="Nueva carpeta"
              className="rounded p-1 text-[#98989f] hover:bg-white/[0.07] hover:text-[#f5f5f7]"
            >
              <FolderPlus className="h-3.5 w-3.5" />
            </button>
          </div>

          <div className="flex-1 space-y-4 overflow-y-auto px-2 py-3">
            <div>
              <p className="mb-1 px-2 text-[10.5px] font-semibold tracking-wide text-[#98989f] uppercase">
                Vistas inteligentes
              </p>
              <SidebarItem
                active={scope.type === 'all'}
                icon={<FileText className="h-3.5 w-3.5 text-[#0A84FF]" />}
                label="Todas las notas"
                count={activeNotes.length}
                onClick={() => setScope({type: 'all'})}
              />
              <SidebarItem
                active={scope.type === 'pinned'}
                icon={<Pin className="h-3.5 w-3.5 text-amber-400" />}
                label="Fijadas"
                count={activeNotes.filter((n) => n.isPinned).length}
                onClick={() => setScope({type: 'pinned'})}
              />
              <SidebarItem
                active={scope.type === 'checklists'}
                icon={<CheckSquare className="h-3.5 w-3.5 text-emerald-400" />}
                label="Con pendientes"
                count={activeNotes.filter((n) => checklistStats(n.content).total > 0).length}
                onClick={() => setScope({type: 'checklists'})}
              />
              <SidebarItem
                active={scope.type === 'locked'}
                icon={<Lock className="h-3.5 w-3.5 text-amber-400" />}
                label="Bloqueadas"
                count={activeNotes.filter((n) => n.isLocked).length}
                onClick={() => setScope({type: 'locked'})}
              />
              <SidebarItem
                active={scope.type === 'trash'}
                icon={<Trash2 className="h-3.5 w-3.5 text-[#98989f]" />}
                label="Eliminadas"
                count={trashedNotes.length}
                onClick={() => setScope({type: 'trash'})}
              />
            </div>

            <div>
              <p className="mb-1 px-2 text-[10.5px] font-semibold tracking-wide text-[#98989f] uppercase">
                Mis carpetas
              </p>
              {folders.length === 0 ? (
                <button
                  type="button"
                  onClick={() =>
                    setFolderModal({
                      open: true,
                      editing: null,
                      parentId: '',
                      name: '',
                      color: 'blue',
                    })
                  }
                  className="w-full px-2 py-1.5 text-left text-xs text-[#98989f] hover:text-[#f5f5f7]"
                >
                  + Crear carpeta
                </button>
              ) : (
                folders
                  .filter((f) => !f.parentId)
                  .map((folder) => {
                    const children = folders.filter((c) => c.parentId === folder.id);
                    return (
                      <div key={folder.id}>
                        <FolderRow
                          folder={folder}
                          active={scope.type === 'folder' && scope.id === folder.id}
                          count={activeNotes.filter((n) => n.folderId === folder.id).length}
                          indent={0}
                          onSelect={() => setScope({type: 'folder', id: folder.id})}
                          onEdit={() =>
                            setFolderModal({
                              open: true,
                              editing: folder,
                              parentId: folder.parentId,
                              name: folder.name,
                              color: folder.color,
                            })
                          }
                          onAddSub={() =>
                            setFolderModal({
                              open: true,
                              editing: null,
                              parentId: folder.id,
                              name: '',
                              color: folder.color,
                            })
                          }
                          onDelete={() => {
                            if (scope.type === 'folder' && scope.id === folder.id) {
                              setScope({type: 'all'});
                            }
                            void onDeleteFolder(folder.id);
                          }}
                        />
                        {children.map((child) => (
                          <FolderRow
                            key={child.id}
                            folder={child}
                            active={scope.type === 'folder' && scope.id === child.id}
                            count={activeNotes.filter((n) => n.folderId === child.id).length}
                            indent={14}
                            onSelect={() => setScope({type: 'folder', id: child.id})}
                            onEdit={() =>
                              setFolderModal({
                                open: true,
                                editing: child,
                                parentId: child.parentId,
                                name: child.name,
                                color: child.color,
                              })
                            }
                            onDelete={() => {
                              if (scope.type === 'folder' && scope.id === child.id) {
                                setScope({type: 'all'});
                              }
                              void onDeleteFolder(child.id);
                            }}
                          />
                        ))}
                      </div>
                    );
                  })
              )}
            </div>

            {allTags.length > 0 && (
              <div>
                <p className="mb-1 px-2 text-[10.5px] font-semibold tracking-wide text-[#98989f] uppercase">
                  Etiquetas
                </p>
                {allTags.map(([tag, count]) => (
                  <SidebarItem
                    key={tag}
                    active={scope.type === 'tag' && scope.tag === tag}
                    icon={<Hash className="h-3.5 w-3.5 text-amber-400" />}
                    label={tag}
                    count={count}
                    onClick={() => setScope({type: 'tag', tag})}
                  />
                ))}
              </div>
            )}
          </div>
        </aside>
      )}

      {/* Gallery Grid Full View OR List + Editor */}
      {viewMode === 'gallery' && !selectedNoteId ? (
        <div className="flex flex-1 flex-col bg-[#16171a]">
          <div className="flex flex-wrap items-center justify-between gap-3 border-b border-white/[0.08] px-5 py-3">
            <div className="flex items-center gap-3">
              {!sidebarOpen && (
                <button
                  type="button"
                  onClick={() => setSidebarOpen(true)}
                  className="rounded p-1.5 text-[#98989f] hover:bg-white/[0.06] hover:text-[#f5f5f7]"
                  title="Mostrar carpetas"
                >
                  <PanelLeft className="h-4 w-4" />
                </button>
              )}
              <h1 className="text-base font-semibold text-[#f5f5f7]">{scopeTitle}</h1>
              <span className="font-mono text-xs text-[#98989f] tabular-nums">
                {scopedNotes.length} notas
              </span>
            </div>
            <div className="flex items-center gap-2">
              <div className="relative w-52">
                <Search className="pointer-events-none absolute top-1/2 left-2.5 h-3.5 w-3.5 -translate-y-1/2 text-[#98989f]" />
                <input
                  type="text"
                  value={searchText}
                  onChange={(e) => setSearchText(e.target.value)}
                  placeholder="Buscar notas..."
                  className="w-full rounded-md border border-white/[0.08] bg-[#1d1f23] py-1.5 pr-2.5 pl-8 text-xs text-[#f5f5f7] placeholder:text-[#98989f] focus:border-white/20 focus:outline-none"
                />
              </div>
              <button
                type="button"
                onClick={() => {
                  setViewMode('list');
                  onSelectNote(scopedNotes[0]?.id ?? null);
                }}
                className="inline-flex items-center gap-1.5 whitespace-nowrap shrink-0 rounded-md border border-white/[0.08] bg-[#1d1f23] px-3 py-1.5 text-xs text-[#f5f5f7] hover:bg-[#2a2d33]"
              >
                <List className="h-3.5 w-3.5" />
                Lista
              </button>
              {scope.type !== 'trash' && (
                <button
                  type="button"
                  onClick={async () => {
                    const created = await onCreateNote({folderId: creationFolderId});
                    if (created) {
                      setViewMode('list');
                      onSelectNote(created.id);
                    }
                  }}
                  className="inline-flex items-center gap-1 whitespace-nowrap shrink-0 rounded-md bg-[#0A84FF] px-3 py-1.5 text-xs font-medium text-white hover:bg-blue-500"
                >
                  <Plus className="h-3.5 w-3.5" />
                  Nueva nota
                </button>
              )}
            </div>
          </div>
          <div className="flex-1 overflow-y-auto p-5">
            {scopedNotes.length === 0 ? (
              <div className="py-16 text-center text-xs text-[#98989f]">Sin notas en esta vista.</div>
            ) : (
              <div className="grid grid-cols-1 gap-3.5 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4">
                {scopedNotes.map((note) => {
                  const locked = note.isLocked && !unlockedIds[note.id];
                  const preview = locked
                    ? 'Nota protegida — haz clic para desbloquear'
                    : plainPreview(note.content);
                  return (
                    <button
                      key={note.id}
                      type="button"
                      onClick={() => {
                        onSelectNote(note.id);
                        setViewMode('list');
                      }}
                      className="flex h-40 flex-col justify-between rounded-lg border border-white/[0.08] bg-[#1d1f23] p-4 text-left transition-colors hover:border-white/20 hover:bg-[#24272d]"
                    >
                      <div>
                        <div className="flex items-center gap-1.5">
                          {note.isPinned && <Pin className="h-3 w-3 shrink-0 text-amber-400" />}
                          {note.isLocked && <Lock className="h-3 w-3 shrink-0 text-amber-400" />}
                          <span className="truncate text-sm font-semibold text-[#f5f5f7]">
                            {note.title || 'Sin título'}
                          </span>
                        </div>
                        <p className="mt-2 line-clamp-4 text-xs leading-relaxed text-[#98989f]">
                          {preview || 'Nota vacía'}
                        </p>
                      </div>
                      <span className="font-mono text-[10.5px] text-[#98989f] tabular-nums">
                        {new Date(note.updatedAt).toLocaleDateString()}
                      </span>
                    </button>
                  );
                })}
              </div>
            )}
          </div>
        </div>
      ) : (
        <>
          {/* Column 2: Notes List */}
          <div className="flex w-72 shrink-0 flex-col border-r border-white/[0.08] bg-[#1d1f23]">
            <div className="flex items-center justify-between gap-2 border-b border-white/[0.08] px-3.5 py-2.5">
              <div className="flex min-w-0 items-center gap-1.5">
                {!sidebarOpen && (
                  <button
                    type="button"
                    onClick={() => setSidebarOpen(true)}
                    className="rounded p-1 text-[#98989f] hover:bg-white/[0.06] hover:text-[#f5f5f7]"
                    title="Mostrar carpetas"
                  >
                    <PanelLeft className="h-3.5 w-3.5" />
                  </button>
                )}
                <h1 className="truncate text-xs font-semibold text-[#f5f5f7]">{scopeTitle}</h1>
              </div>

              <div className="flex shrink-0 items-center gap-1">
                <button
                  type="button"
                  onClick={() => {
                    setViewMode('gallery');
                    onSelectNote(null);
                  }}
                  title="Vista de galería"
                  className="rounded p-1.5 text-[#98989f] hover:bg-white/[0.06] hover:text-[#f5f5f7]"
                >
                  <LayoutGrid className="h-3.5 w-3.5" />
                </button>
                <button
                  type="button"
                  onClick={() => importInputRef.current?.click()}
                  title="Importar .md / .txt"
                  className="rounded p-1.5 text-[#98989f] hover:bg-white/[0.06] hover:text-[#f5f5f7]"
                >
                  <Upload className="h-3.5 w-3.5" />
                </button>
                {scope.type === 'trash' ? (
                  trashedNotes.length > 0 && (
                    <button
                      type="button"
                      onClick={async () => {
                        for (const n of trashedNotes) {
                          clearLocalAttachments(n.id);
                          await onDeleteNotePermanently(n.id);
                        }
                        onSelectNote(null);
                      }}
                      className="whitespace-nowrap shrink-0 rounded px-2 py-1 text-[11px] font-medium text-red-400 hover:bg-red-950/50"
                    >
                      Vaciar
                    </button>
                  )
                ) : (
                  <button
                    type="button"
                    onClick={async () => {
                      const created = await onCreateNote({folderId: creationFolderId});
                      if (created) onSelectNote(created.id);
                    }}
                    className="inline-flex items-center gap-1 whitespace-nowrap shrink-0 rounded-md bg-[#0A84FF] px-2.5 py-1 text-xs font-medium text-white hover:bg-blue-500"
                  >
                    <Plus className="h-3.5 w-3.5" />
                    Nueva
                  </button>
                )}
              </div>
            </div>

            <div className="space-y-2 border-b border-white/[0.08] p-2.5">
              <div className="relative">
                <Search className="pointer-events-none absolute top-1/2 left-2.5 h-3.5 w-3.5 -translate-y-1/2 text-[#98989f]" />
                <input
                  type="text"
                  value={searchText}
                  onChange={(e) => setSearchText(e.target.value)}
                  placeholder="Buscar notas o #etiquetas..."
                  className="w-full rounded-md border border-white/[0.08] bg-[#16171a] py-1.5 pr-7 pl-8 text-xs text-[#f5f5f7] placeholder:text-[#98989f] focus:border-white/20 focus:outline-none"
                />
                {searchText && (
                  <button
                    type="button"
                    onClick={() => setSearchText('')}
                    className="absolute top-1/2 right-2 -translate-y-1/2 text-[#98989f] hover:text-[#f5f5f7]"
                  >
                    <X className="h-3 w-3" />
                  </button>
                )}
              </div>

              <div className="flex items-center justify-between text-[11px] text-[#98989f]">
                <span className="tabular-nums">{scopedNotes.length} notas</span>
                <select
                  value={sortOption}
                  onChange={(e) => setSortOption(e.target.value as SortOption)}
                  aria-label="Ordenar notas"
                  className="rounded border border-white/[0.08] bg-[#16171a] px-2 py-0.5 text-[11px] text-slate-300 focus:outline-none"
                >
                  <option value="updatedDesc">Editadas recientemente</option>
                  <option value="updatedAsc">Más antiguas</option>
                  <option value="createdDesc">Creación reciente</option>
                  <option value="titleAsc">Título (A–Z)</option>
                </select>
              </div>
            </div>

            <div className="flex-1 overflow-y-auto p-2">
              {groupedNotes.length === 0 ? (
                <div className="p-8 text-center text-xs text-[#98989f]">
                  {scope.type === 'trash' ? 'Papelera vacía.' : 'Sin notas en esta vista.'}
                </div>
              ) : (
                groupedNotes.map((group) => (
                  <div key={group.label} className="mb-3">
                    <p className="px-2 py-1 text-[10px] font-semibold tracking-wider text-[#98989f] uppercase">
                      {group.label}
                    </p>
                    <div className="space-y-0.5">
                      {group.items.map((note) => {
                        const isSelected = selectedNote?.id === note.id;
                        const locked = note.isLocked && !unlockedIds[note.id];
                        const stats = checklistStats(note.content);
                        const folderName = folders.find((f) => f.id === note.folderId)?.name;
                        const snippet = locked ? 'Nota bloqueada' : plainPreview(note.content);
                        return (
                          <button
                            key={note.id}
                            type="button"
                            onClick={() => onSelectNote(note.id)}
                            className={`w-full rounded-md px-2.5 py-2 text-left transition-colors ${
                              isSelected ? 'bg-white/[0.11]' : 'hover:bg-white/[0.05]'
                            }`}
                          >
                            <div className="flex items-center gap-1.5">
                              {note.isPinned && (
                                <Pin className="h-3 w-3 shrink-0 text-amber-400" />
                              )}
                              {note.isLocked && (
                                <Lock className="h-3 w-3 shrink-0 text-amber-400" />
                              )}
                              <span className="truncate text-[13px] font-medium text-[#f5f5f7]">
                                {note.title || 'Sin título'}
                              </span>
                            </div>
                            <p className="mt-0.5 line-clamp-2 text-[11.5px] text-[#98989f]">
                              {snippet || 'Nota vacía'}
                            </p>
                            <div className="mt-1 flex flex-wrap items-center gap-1.5 text-[10.5px] text-[#98989f] tabular-nums">
                              <span>{new Date(note.updatedAt).toLocaleDateString()}</span>
                              {stats.total > 0 && !locked && (
                                <>
                                  <span>·</span>
                                  <span className="text-emerald-400">
                                    {stats.done}/{stats.total}
                                  </span>
                                </>
                              )}
                              {folderName && (
                                <>
                                  <span>·</span>
                                  <span className="truncate max-w-[95px]">{folderName}</span>
                                </>
                              )}
                            </div>
                          </button>
                        );
                      })}
                    </div>
                  </div>
                ))
              )}
            </div>
          </div>

          {/* Column 3: Active Note Editor */}
          <div className="flex min-w-0 flex-1 flex-col bg-[#16171a]">
            {!selectedNote ? (
              <div className="flex flex-1 flex-col items-center justify-center p-8 text-center">
                <p className="text-sm font-medium text-[#f5f5f7]">Selecciona o crea una nota</p>
                <p className="mt-1 text-xs text-[#98989f]">
                  Soporta formato enriquecido, checklists, tablas, etiquetas y sincronización con tu Mac.
                </p>
                {scope.type !== 'trash' && (
                  <button
                    type="button"
                    onClick={async () => {
                      const created = await onCreateNote({folderId: creationFolderId});
                      if (created) onSelectNote(created.id);
                    }}
                    className="mt-4 inline-flex items-center gap-1.5 rounded-md bg-[#0A84FF] px-4 py-2 text-xs font-medium text-white hover:bg-blue-500"
                  >
                    <Plus className="h-3.5 w-3.5" />
                    Nueva nota
                  </button>
                )}
              </div>
            ) : isLockedHidden ? (
              <div className="flex flex-1 flex-col items-center justify-center p-8 text-center">
                <Lock className="h-9 w-9 text-amber-400" />
                <h2 className="mt-3 text-base font-semibold text-[#f5f5f7]">
                  Esta nota está bloqueada
                </h2>
                <p className="mt-1 max-w-xs text-xs text-[#98989f]">
                  Desbloquéala para ver o editar su contenido en esta sesión.
                </p>
                <button
                  type="button"
                  onClick={() =>
                    setUnlockedIds((prev) => ({...prev, [selectedNote.id]: true}))
                  }
                  className="mt-4 inline-flex items-center gap-1.5 rounded-md bg-[#0A84FF] px-4 py-2 text-xs font-medium text-white hover:bg-blue-500"
                >
                  <LockOpen className="h-3.5 w-3.5" />
                  Desbloquear nota
                </button>
              </div>
            ) : (
              <>
                {/* Top Action Bar */}
                <div className="border-b border-white/[0.08] px-5 py-3">
                  <div className="flex flex-wrap items-center justify-between gap-3">
                    <input
                      type="text"
                      maxLength={LIMITS.TITLE_MAX}
                      disabled={selectedNote.isTrashed}
                      value={selectedNote.title}
                      onChange={(e) =>
                        onUpdateNote(selectedNote.id, {title: e.target.value})
                      }
                      placeholder="Título de la nota"
                      className="min-w-[200px] flex-1 bg-transparent text-lg font-semibold text-[#f5f5f7] placeholder:text-[#98989f] focus:outline-none"
                    />

                    <div className="relative flex flex-wrap items-center gap-1.5">
                      {/* Folder Assigner */}
                      <select
                        value={selectedNote.folderId}
                        disabled={selectedNote.isTrashed}
                        onChange={(e) =>
                          onUpdateNote(selectedNote.id, {folderId: e.target.value}, true)
                        }
                        aria-label="Carpeta de la nota"
                        className="max-w-[140px] rounded-md border border-white/[0.08] bg-[#1d1f23] px-2 py-1 text-xs text-slate-300 focus:outline-none"
                      >
                        <option value="">Sin carpeta</option>
                        {folders.map((f) => (
                          <option key={f.id} value={f.id}>
                            {f.name}
                          </option>
                        ))}
                      </select>

                      {/* Editor Mode Switcher */}
                      <div className="flex items-center rounded-md border border-white/[0.08] bg-[#1d1f23] p-0.5">
                        <button
                          type="button"
                          onClick={() => setEditorMode('edit')}
                          className={`rounded px-2 py-1 text-[11px] font-medium ${
                            editorMode === 'edit'
                              ? 'bg-[#2a2d33] text-[#f5f5f7]'
                              : 'text-[#98989f] hover:text-[#f5f5f7]'
                          }`}
                        >
                          Editar
                        </button>
                        <button
                          type="button"
                          onClick={() => setEditorMode('split')}
                          title="Vista dividida"
                          className={`inline-flex items-center gap-1 rounded px-2 py-1 text-[11px] font-medium ${
                            editorMode === 'split'
                              ? 'bg-[#2a2d33] text-[#f5f5f7]'
                              : 'text-[#98989f] hover:text-[#f5f5f7]'
                          }`}
                        >
                          <SplitSquareHorizontal className="h-3 w-3" />
                          Dividido
                        </button>
                        <button
                          type="button"
                          onClick={() => setEditorMode('read')}
                          title="Solo lectura interactiva"
                          className={`inline-flex items-center gap-1 rounded px-2 py-1 text-[11px] font-medium ${
                            editorMode === 'read'
                              ? 'bg-[#2a2d33] text-[#f5f5f7]'
                              : 'text-[#98989f] hover:text-[#f5f5f7]'
                          }`}
                        >
                          <Eye className="h-3 w-3" />
                          Lectura
                        </button>
                      </div>

                      {/* Tags Popover */}
                      <button
                        type="button"
                        onClick={() => {
                          setTagMenuOpen((v) => !v);
                          setInfoOpen(false);
                          setActionsMenuOpen(false);
                        }}
                        title="Etiquetas"
                        className={`rounded-md p-1.5 ${
                          selectedNote.tags.length > 0
                            ? 'text-amber-400 hover:bg-white/[0.07]'
                            : 'text-[#98989f] hover:bg-white/[0.07] hover:text-[#f5f5f7]'
                        }`}
                      >
                        <Hash className="h-4 w-4" />
                      </button>

                      {/* Find in Note */}
                      <button
                        type="button"
                        onClick={() => {
                          setFindOpen((v) => !v);
                          if (findOpen) setFindQuery('');
                        }}
                        title="Buscar en la nota (Ctrl/Cmd+F)"
                        className={`rounded-md p-1.5 ${
                          findOpen
                            ? 'bg-[#0A84FF]/15 text-[#0A84FF]'
                            : 'text-[#98989f] hover:bg-white/[0.07] hover:text-[#f5f5f7]'
                        }`}
                      >
                        <Search className="h-4 w-4" />
                      </button>

                      {/* Lock Toggle */}
                      <button
                        type="button"
                        onClick={() => {
                          if (selectedNote.isLocked) {
                            onUpdateNote(selectedNote.id, {isLocked: false}, true);
                          } else {
                            setUnlockedIds((prev) => ({...prev, [selectedNote.id]: true}));
                            onUpdateNote(selectedNote.id, {isLocked: true}, true);
                            showBanner('Nota marcada como bloqueada');
                          }
                        }}
                        title={selectedNote.isLocked ? 'Quitar bloqueo' : 'Bloquear nota'}
                        className={`rounded-md p-1.5 ${
                          selectedNote.isLocked
                            ? 'text-amber-400 hover:bg-white/[0.07]'
                            : 'text-[#98989f] hover:bg-white/[0.07] hover:text-[#f5f5f7]'
                        }`}
                      >
                        {selectedNote.isLocked ? (
                          <LockOpen className="h-4 w-4" />
                        ) : (
                          <Lock className="h-4 w-4" />
                        )}
                      </button>

                      {/* Pin */}
                      <button
                        type="button"
                        disabled={selectedNote.isTrashed}
                        onClick={() =>
                          onUpdateNote(selectedNote.id, {isPinned: !selectedNote.isPinned}, true)
                        }
                        title={selectedNote.isPinned ? 'Desfijar' : 'Fijar'}
                        className={`rounded-md p-1.5 ${
                          selectedNote.isPinned
                            ? 'bg-amber-500/15 text-amber-400'
                            : 'text-[#98989f] hover:bg-white/[0.07] hover:text-[#f5f5f7]'
                        }`}
                      >
                        <Pin className="h-4 w-4" />
                      </button>

                      {/* Focus Pop-out Modal */}
                      <button
                        type="button"
                        onClick={() => setFocusModalOpen(true)}
                        title="Abrir vista enfocada"
                        className="rounded-md p-1.5 text-[#98989f] hover:bg-white/[0.07] hover:text-[#f5f5f7]"
                      >
                        <Maximize2 className="h-4 w-4" />
                      </button>

                      {/* Info */}
                      <button
                        type="button"
                        onClick={() => {
                          setInfoOpen((v) => !v);
                          setTagMenuOpen(false);
                          setActionsMenuOpen(false);
                        }}
                        title="Información de la nota"
                        className="rounded-md p-1.5 text-[#98989f] hover:bg-white/[0.07] hover:text-[#f5f5f7]"
                      >
                        <Info className="h-4 w-4" />
                      </button>

                      {/* More Menu (Organiza & Export) */}
                      <button
                        type="button"
                        onClick={() => {
                          setActionsMenuOpen((v) => !v);
                          setTagMenuOpen(false);
                          setInfoOpen(false);
                        }}
                        title="Exportar y acciones de Organiza"
                        className="rounded-md p-1.5 text-[#98989f] hover:bg-white/[0.07] hover:text-[#f5f5f7]"
                      >
                        <MoreHorizontal className="h-4 w-4" />
                      </button>

                      {/* Trash / Permanent Delete */}
                      <button
                        type="button"
                        onClick={async () => {
                          if (selectedNote.isTrashed) {
                            clearLocalAttachments(selectedNote.id);
                            await onDeleteNotePermanently(selectedNote.id);
                            onSelectNote(null);
                          } else {
                            onUpdateNote(
                              selectedNote.id,
                              {
                                isTrashed: true,
                                isPinned: false,
                                trashedAt: new Date().toISOString(),
                              },
                              true,
                            );
                            onSelectNote(null);
                          }
                        }}
                        title={
                          selectedNote.isTrashed
                            ? 'Eliminar definitivamente'
                            : 'Mover a Eliminadas'
                        }
                        className="rounded-md p-1.5 text-[#98989f] hover:bg-red-950/50 hover:text-red-400"
                      >
                        <Trash2 className="h-4 w-4" />
                      </button>

                      {/* Tag Popover */}
                      {tagMenuOpen && (
                        <div className="absolute top-9 right-16 z-30 w-60 rounded-lg border border-white/[0.12] bg-[#1d1f23] p-3 shadow-2xl">
                          <div className="mb-2 flex items-center justify-between">
                            <span className="text-xs font-semibold text-[#f5f5f7]">Etiquetas</span>
                            <button
                              type="button"
                              onClick={() => setTagMenuOpen(false)}
                              className="text-[#98989f] hover:text-[#f5f5f7]"
                            >
                              <X className="h-3.5 w-3.5" />
                            </button>
                          </div>
                          <form
                            onSubmit={(e) => {
                              e.preventDefault();
                              const clean = newTagInput
                                .trim()
                                .replace(/^#+/, '')
                                .toLowerCase()
                                .slice(0, LIMITS.TAG_MAX);
                              if (clean && !selectedNote.tags.includes(clean)) {
                                onUpdateNote(
                                  selectedNote.id,
                                  {tags: [...selectedNote.tags, clean].slice(0, LIMITS.TAGS_MAX_COUNT)},
                                  true,
                                );
                              }
                              setNewTagInput('');
                            }}
                            className="flex gap-1.5"
                          >
                            <input
                              type="text"
                              value={newTagInput}
                              onChange={(e) => setNewTagInput(e.target.value)}
                              placeholder="Nueva etiqueta..."
                              className="flex-1 rounded border border-white/[0.1] bg-[#16171a] px-2 py-1 text-xs text-[#f5f5f7] focus:outline-none"
                            />
                            <button
                              type="submit"
                              className="rounded bg-[#0A84FF] px-2.5 py-1 text-xs font-medium text-white"
                            >
                              +
                            </button>
                          </form>
                          {selectedNote.tags.length > 0 && (
                            <div className="mt-2.5 space-y-1">
                              {selectedNote.tags.map((t) => (
                                <div
                                  key={t}
                                  className="flex items-center justify-between text-xs text-amber-400"
                                >
                                  <span>#{t}</span>
                                  <button
                                    type="button"
                                    onClick={() =>
                                      onUpdateNote(
                                        selectedNote.id,
                                        {tags: selectedNote.tags.filter((x) => x !== t)},
                                        true,
                                      )
                                    }
                                    className="text-[#98989f] hover:text-red-400"
                                  >
                                    <X className="h-3 w-3" />
                                  </button>
                                </div>
                              ))}
                            </div>
                          )}
                        </div>
                      )}

                      {/* Info Popover */}
                      {infoOpen && (
                        <div className="absolute top-9 right-8 z-30 w-64 rounded-lg border border-white/[0.12] bg-[#1d1f23] p-3.5 text-xs shadow-2xl">
                          <div className="mb-2 flex items-center justify-between">
                            <span className="font-semibold text-[#f5f5f7]">Detalles</span>
                            <button
                              type="button"
                              onClick={() => setInfoOpen(false)}
                              className="text-[#98989f] hover:text-[#f5f5f7]"
                            >
                              <X className="h-3.5 w-3.5" />
                            </button>
                          </div>
                          <div className="space-y-1.5 text-[#98989f] tabular-nums">
                            <div className="flex justify-between">
                              <span>Creada</span>
                              <span className="text-[#f5f5f7]">
                                {new Date(selectedNote.createdAt).toLocaleString()}
                              </span>
                            </div>
                            <div className="flex justify-between">
                              <span>Modificada</span>
                              <span className="text-[#f5f5f7]">
                                {new Date(selectedNote.updatedAt).toLocaleString()}
                              </span>
                            </div>
                            <div className="flex justify-between">
                              <span>Palabras</span>
                              <span className="text-[#f5f5f7]">
                                {wordCount(selectedNote.content)}
                              </span>
                            </div>
                            <div className="flex justify-between">
                              <span>Caracteres</span>
                              <span className="text-[#f5f5f7]">{selectedNote.content.length}</span>
                            </div>
                          </div>
                        </div>
                      )}

                      {/* Actions & Export Popover */}
                      {actionsMenuOpen && (
                        <div className="absolute top-9 right-0 z-30 w-60 rounded-lg border border-white/[0.12] bg-[#1d1f23] p-1.5 text-xs shadow-2xl">
                          <button
                            type="button"
                            onClick={() => {
                              setActionsMenuOpen(false);
                              const el = textareaRef.current;
                              const sel =
                                el && el.selectionEnd > el.selectionStart
                                  ? selectedNote.content.slice(el.selectionStart, el.selectionEnd)
                                  : '';
                              setTaskModal({
                                open: true,
                                title: (sel || selectedNote.title || 'Tarea desde nota').slice(
                                  0,
                                  LIMITS.TITLE_MAX,
                                ),
                                details: sel
                                  ? `Desde nota: ${selectedNote.title}`
                                  : selectedNote.content.slice(0, LIMITS.DETAILS_MAX),
                              });
                            }}
                            className="flex w-full items-center gap-2 rounded px-2.5 py-1.5 text-left text-[#f5f5f7] hover:bg-white/[0.08]"
                          >
                            <CheckSquare className="h-3.5 w-3.5 text-emerald-400" />
                            Enviar a Tareas
                          </button>
                          <button
                            type="button"
                            onClick={() => {
                              setActionsMenuOpen(false);
                              setMaintModal({
                                open: true,
                                title: (selectedNote.title || 'Mantenimiento desde nota').slice(
                                  0,
                                  LIMITS.TITLE_MAX,
                                ),
                                assetName: '',
                                notes: selectedNote.content.slice(0, LIMITS.DETAILS_MAX),
                              });
                            }}
                            className="flex w-full items-center gap-2 rounded px-2.5 py-1.5 text-left text-[#f5f5f7] hover:bg-white/[0.08]"
                          >
                            <Wrench className="h-3.5 w-3.5 text-amber-400" />
                            Crear trabajo en Mantenimiento
                          </button>
                          <div className="my-1 border-t border-white/[0.08]" />
                          <button
                            type="button"
                            onClick={() => {
                              setActionsMenuOpen(false);
                              printNoteAsPdf(selectedNote);
                            }}
                            className="flex w-full items-center gap-2 rounded px-2.5 py-1.5 text-left text-[#f5f5f7] hover:bg-white/[0.08]"
                          >
                            <Download className="h-3.5 w-3.5 text-[#0A84FF]" />
                            Exportar / Imprimir PDF
                          </button>
                          <button
                            type="button"
                            onClick={() => {
                              setActionsMenuOpen(false);
                              const header = selectedNote.title
                                ? `# ${selectedNote.title}\n\n`
                                : '';
                              downloadTextFile(
                                `${selectedNote.title || 'nota'}.md`,
                                header + selectedNote.content,
                                'text/markdown;charset=utf-8',
                              );
                            }}
                            className="flex w-full items-center gap-2 rounded px-2.5 py-1.5 text-left text-[#f5f5f7] hover:bg-white/[0.08]"
                          >
                            <Download className="h-3.5 w-3.5 text-[#98989f]" />
                            Exportar Markdown (.md)
                          </button>
                          <button
                            type="button"
                            onClick={() => {
                              setActionsMenuOpen(false);
                              downloadTextFile(
                                `${selectedNote.title || 'nota'}.txt`,
                                `${selectedNote.title}\n\n${selectedNote.content}`,
                              );
                            }}
                            className="flex w-full items-center gap-2 rounded px-2.5 py-1.5 text-left text-[#f5f5f7] hover:bg-white/[0.08]"
                          >
                            <Download className="h-3.5 w-3.5 text-[#98989f]" />
                            Exportar Texto (.txt)
                          </button>
                          <div className="my-1 border-t border-white/[0.08]" />
                          <button
                            type="button"
                            onClick={async () => {
                              setActionsMenuOpen(false);
                              const copy = await onCreateNote({
                                title: `${selectedNote.title || 'Nota'} (copia)`,
                                content: selectedNote.content,
                                folderId: selectedNote.folderId,
                                tags: selectedNote.tags,
                              });
                              if (copy) onSelectNote(copy.id);
                            }}
                            className="flex w-full items-center gap-2 rounded px-2.5 py-1.5 text-left text-[#f5f5f7] hover:bg-white/[0.08]"
                          >
                            <Copy className="h-3.5 w-3.5 text-[#98989f]" />
                            Duplicar nota
                          </button>
                          {selectedNote.isLocked && (
                            <button
                              type="button"
                              onClick={() => {
                                setActionsMenuOpen(false);
                                setUnlockedIds((prev) => {
                                  const next = {...prev};
                                  delete next[selectedNote.id];
                                  return next;
                                });
                              }}
                              className="flex w-full items-center gap-2 rounded px-2.5 py-1.5 text-left text-amber-400 hover:bg-white/[0.08]"
                            >
                              <Lock className="h-3.5 w-3.5" />
                              Volver a ocultar ahora
                            </button>
                          )}
                        </div>
                      )}
                    </div>
                  </div>

                  {/* Quiet Metadata Line (Zero-pill discipline) */}
                  <div className="mt-1.5 flex flex-wrap items-center gap-2 text-[11px] text-[#98989f] tabular-nums">
                    <span>Editada {new Date(selectedNote.updatedAt).toLocaleString()}</span>
                    <span>·</span>
                    <span>{wordCount(selectedNote.content)} palabras</span>
                    {checklistStats(selectedNote.content).total > 0 && (
                      <>
                        <span>·</span>
                        <span className="text-emerald-400">
                          {checklistStats(selectedNote.content).done}/
                          {checklistStats(selectedNote.content).total} pendientes
                        </span>
                      </>
                    )}
                    {mergedTags(selectedNote).map((tag) => (
                      <React.Fragment key={tag}>
                        <span>·</span>
                        <button
                          type="button"
                          onClick={() => setScope({type: 'tag', tag})}
                          className="text-amber-400 hover:underline"
                        >
                          #{tag}
                        </button>
                      </React.Fragment>
                    ))}
                  </div>
                </div>

                {/* Formatting Bar */}
                {showFormatBar && editorMode !== 'read' && !selectedNote.isTrashed && (
                  <div className="flex flex-wrap items-center gap-1 border-b border-white/[0.08] bg-[#1d1f23]/60 px-4 py-1.5">
                    <select
                      defaultValue=""
                      onChange={(e) => {
                        const v = e.target.value;
                        if (v === '1' || v === '2' || v === '3' || v === '0') {
                          applyHeading(Number(v) as 0 | 1 | 2 | 3);
                        }
                        e.target.value = '';
                      }}
                      aria-label="Estilo de título"
                      className="rounded border border-white/[0.08] bg-[#16171a] px-2 py-1 text-[11px] text-[#f5f5f7] focus:outline-none"
                    >
                      <option value="" disabled>
                        Aa Estilo
                      </option>
                      <option value="1">Título (#)</option>
                      <option value="2">Encabezado (##)</option>
                      <option value="3">Subtítulo (###)</option>
                      <option value="0">Cuerpo normal</option>
                    </select>

                    <span className="mx-1 h-4 w-px bg-white/[0.08]" />
                    <FmtBtn title="Negrita (Ctrl/Cmd+B)" onClick={() => wrapSelection('**', '**')}>
                      <Bold className="h-3.5 w-3.5" />
                    </FmtBtn>
                    <FmtBtn title="Cursiva (Ctrl/Cmd+I)" onClick={() => wrapSelection('*', '*')}>
                      <Italic className="h-3.5 w-3.5" />
                    </FmtBtn>
                    <FmtBtn
                      title="Subrayado (Ctrl/Cmd+U)"
                      onClick={() => wrapSelection('<u>', '</u>')}
                    >
                      <Underline className="h-3.5 w-3.5" />
                    </FmtBtn>
                    <FmtBtn title="Tachado" onClick={() => wrapSelection('~~', '~~')}>
                      <Strikethrough className="h-3.5 w-3.5" />
                    </FmtBtn>
                    <FmtBtn title="Resaltar" onClick={() => wrapSelection('==', '==')}>
                      <Highlighter className="h-3.5 w-3.5" />
                    </FmtBtn>
                    <FmtBtn title="Código en línea" onClick={() => wrapSelection('`', '`')}>
                      <Code className="h-3.5 w-3.5" />
                    </FmtBtn>

                    <span className="mx-1 h-4 w-px bg-white/[0.08]" />
                    <FmtBtn
                      title="Lista de verificación"
                      onClick={() => toggleLinePrefix('- [ ] ', ['- [x] ', '- ', '* '])}
                    >
                      <CheckSquare className="h-3.5 w-3.5" />
                    </FmtBtn>
                    <FmtBtn
                      title="Lista con viñetas"
                      onClick={() => toggleLinePrefix('- ', ['- [ ] ', '- [x] ', '* '])}
                    >
                      <List className="h-3.5 w-3.5" />
                    </FmtBtn>
                    <FmtBtn title="Lista numerada" onClick={() => toggleLinePrefix('1. ', [])}>
                      <ListOrdered className="h-3.5 w-3.5" />
                    </FmtBtn>
                    <FmtBtn title="Cita" onClick={() => toggleLinePrefix('> ', [])}>
                      <Quote className="h-3.5 w-3.5" />
                    </FmtBtn>

                    <span className="mx-1 h-4 w-px bg-white/[0.08]" />
                    <FmtBtn
                      title="Insertar tabla"
                      onClick={() =>
                        insertSnippet(
                          '\n| Columna 1 | Columna 2 | Columna 3 |\n| --- | --- | --- |\n| Dato | Dato | Dato |\n',
                        )
                      }
                    >
                      <Table className="h-3.5 w-3.5" />
                    </FmtBtn>
                    <FmtBtn
                      title="Sección desplegable"
                      onClick={() =>
                        insertSnippet(
                          '\n<details>\n<summary>Sección desplegable</summary>\n\nContenido aquí...\n</details>\n',
                        )
                      }
                    >
                      <ChevronDown className="h-3.5 w-3.5" />
                    </FmtBtn>
                    <FmtBtn
                      title="Enlazar otra nota [[Título]]"
                      onClick={() => {
                        const other = activeNotes.find((n) => n.id !== selectedNote.id);
                        insertSnippet(`[[${other?.title || 'Título de nota'}]]`);
                      }}
                    >
                      <Link2 className="h-3.5 w-3.5" />
                    </FmtBtn>
                    <FmtBtn
                      title="Adjuntar imagen o archivo local"
                      onClick={() => attachInputRef.current?.click()}
                    >
                      <Paperclip className="h-3.5 w-3.5" />
                    </FmtBtn>

                    {checklistStats(selectedNote.content).done > 0 && (
                      <button
                        type="button"
                        onClick={() =>
                          onUpdateNote(selectedNote.id, {
                            content: moveCompletedChecklistsToBottom(selectedNote.content),
                          })
                        }
                        className="ml-auto text-[11px] font-medium text-[#0A84FF] hover:underline"
                      >
                        Mover completados abajo
                      </button>
                    )}
                  </div>
                )}

                {/* Find Bar */}
                {findOpen && (
                  <div className="flex items-center gap-2 border-b border-white/[0.08] bg-[#1d1f23] px-5 py-2">
                    <Search className="h-3.5 w-3.5 text-[#98989f]" />
                    <input
                      type="text"
                      value={findQuery}
                      onChange={(e) => {
                        setFindQuery(e.target.value);
                        setActiveFindIdx(0);
                      }}
                      onKeyDown={(e) => {
                        if (e.key === 'Enter') {
                          e.preventDefault();
                          jumpToMatch(e.shiftKey ? activeFindIdx - 1 : activeFindIdx + 1);
                        } else if (e.key === 'Escape') {
                          setFindOpen(false);
                          setFindQuery('');
                        }
                      }}
                      placeholder="Buscar dentro de esta nota..."
                      className="flex-1 bg-transparent text-xs text-[#f5f5f7] placeholder:text-[#98989f] focus:outline-none"
                      autoFocus
                    />
                    {findQuery && (
                      <span className="font-mono text-[11px] text-[#98989f] tabular-nums">
                        {findMatches.length === 0
                          ? '0 / 0'
                          : `${activeFindIdx + 1} / ${findMatches.length}`}
                      </span>
                    )}
                    <button
                      type="button"
                      disabled={!findMatches.length}
                      onClick={() => jumpToMatch(activeFindIdx - 1)}
                      className="rounded p-1 text-[#98989f] hover:bg-white/[0.08] disabled:opacity-40"
                    >
                      <ArrowUp className="h-3.5 w-3.5" />
                    </button>
                    <button
                      type="button"
                      disabled={!findMatches.length}
                      onClick={() => jumpToMatch(activeFindIdx + 1)}
                      className="rounded p-1 text-[#98989f] hover:bg-white/[0.08] disabled:opacity-40"
                    >
                      <ArrowDown className="h-3.5 w-3.5" />
                    </button>
                    <button
                      type="button"
                      onClick={() => {
                        setFindOpen(false);
                        setFindQuery('');
                      }}
                      className="rounded p-1 text-[#98989f] hover:bg-white/[0.08]"
                    >
                      <X className="h-3.5 w-3.5" />
                    </button>
                  </div>
                )}

                {selectedNote.isTrashed && (
                  <div className="flex items-center justify-between border-b border-white/[0.08] bg-[#1d1f23] px-5 py-2 text-xs">
                    <span className="text-[#98989f]">
                      Esta nota está en Eliminadas (solo lectura).
                    </span>
                    <div className="flex items-center gap-2">
                      <button
                        type="button"
                        onClick={() =>
                          onUpdateNote(
                            selectedNote.id,
                            {isTrashed: false, trashedAt: ''},
                            true,
                          )
                        }
                        className="inline-flex items-center gap-1 rounded bg-[#0A84FF] px-2.5 py-1 font-medium text-white"
                      >
                        <RotateCcw className="h-3 w-3" />
                        Restaurar
                      </button>
                    </div>
                  </div>
                )}

                {bannerMsg && (
                  <div className="border-b border-emerald-500/20 bg-emerald-500/10 px-5 py-1.5 text-xs text-emerald-300">
                    {bannerMsg}
                  </div>
                )}

                {/* Main Split / Edit / Read Surface */}
                <div className="flex min-h-0 flex-1 overflow-hidden">
                  {editorMode !== 'read' && (
                    <textarea
                      ref={textareaRef}
                      maxLength={LIMITS.CONTENT_MAX}
                      disabled={selectedNote.isTrashed}
                      value={selectedNote.content}
                      onChange={(e) =>
                        onUpdateNote(selectedNote.id, {content: e.target.value})
                      }
                      onKeyDown={handleTextareaKeyDown}
                      onPaste={handlePasteInEditor}
                      placeholder="Escribe tus notas en Markdown enriquecido (# título, - [ ] pendiente, **negrita**, [[Nota]], #etiqueta)..."
                      className={`h-full flex-1 resize-none bg-transparent p-5 font-sans text-sm leading-relaxed text-[#f5f5f7] placeholder:text-[#98989f]/60 focus:outline-none ${
                        editorMode === 'split' ? 'border-r border-white/[0.08]' : ''
                      }`}
                    />
                  )}

                  {editorMode !== 'edit' && (
                    <div className="h-full flex-1 overflow-y-auto p-5">
                      {selectedNote.content.trim() ? (
                        renderMarkdownPreview(selectedNote)
                      ) : (
                        <p className="text-xs text-[#98989f]">Sin contenido todavía.</p>
                      )}

                      {/* Attachments Strip */}
                      {attachments.length > 0 && (
                        <div className="mt-6 border-t border-white/[0.08] pt-4">
                          <p className="mb-2 text-[11px] font-semibold text-[#98989f] uppercase">
                            Adjuntos locales ({attachments.length})
                          </p>
                          <div className="flex flex-wrap gap-2.5">
                            {attachments.map((att) => (
                              <div
                                key={att.id}
                                className="flex items-center gap-2.5 rounded-md border border-white/[0.08] bg-[#1d1f23] p-2 text-xs"
                              >
                                {att.mimeType.startsWith('image/') ? (
                                  <img
                                    src={att.dataUrl}
                                    alt={att.name}
                                    className="h-10 w-10 rounded object-cover"
                                  />
                                ) : (
                                  <FileText className="h-5 w-5 text-[#0A84FF]" />
                                )}
                                <div className="max-w-[140px]">
                                  <p className="truncate font-medium text-[#f5f5f7]">{att.name}</p>
                                  <p className="font-mono text-[10px] text-[#98989f] tabular-nums">
                                    {Math.max(1, Math.round(att.sizeBytes / 1024))} KB
                                  </p>
                                </div>
                                <button
                                  type="button"
                                  onClick={() =>
                                    setAttachments(removeLocalAttachment(selectedNote.id, att.id))
                                  }
                                  className="text-[#98989f] hover:text-red-400"
                                >
                                  <X className="h-3.5 w-3.5" />
                                </button>
                              </div>
                            ))}
                          </div>
                        </div>
                      )}

                      {/* Link Preview Cards & Backlinks */}
                      {(extractUrls(selectedNote.content).length > 0 || backlinks.length > 0) && (
                        <div className="mt-6 space-y-3 border-t border-white/[0.08] pt-4">
                          {extractUrls(selectedNote.content).length > 0 && (
                            <div className="flex flex-wrap gap-2">
                              {extractUrls(selectedNote.content).map((url) => {
                                let host = url;
                                try {
                                  host = new URL(url).hostname;
                                } catch {
                                  // keep raw
                                }
                                return (
                                  <a
                                    key={url}
                                    href={url}
                                    target="_blank"
                                    rel="noopener noreferrer"
                                    className="flex max-w-[230px] items-center gap-2 rounded-md border border-white/[0.08] bg-[#1d1f23] px-3 py-2 text-xs hover:border-white/20"
                                  >
                                    <Globe className="h-3.5 w-3.5 shrink-0 text-[#0A84FF]" />
                                    <div className="min-w-0">
                                      <p className="truncate font-medium text-[#f5f5f7]">{host}</p>
                                      <p className="truncate text-[10.5px] text-[#98989f]">{url}</p>
                                    </div>
                                    <ExternalLink className="h-3 w-3 shrink-0 text-[#98989f]" />
                                  </a>
                                );
                              })}
                            </div>
                          )}

                          {backlinks.length > 0 && (
                            <div className="flex flex-wrap items-center gap-2 text-xs text-[#98989f]">
                              <span>Citada en:</span>
                              {backlinks.map((ref) => (
                                <button
                                  key={ref.id}
                                  type="button"
                                  onClick={() => onSelectNote(ref.id)}
                                  className="text-emerald-400 hover:underline"
                                >
                                  {ref.title || 'Sin título'}
                                </button>
                              ))}
                            </div>
                          )}
                        </div>
                      )}
                    </div>
                  )}
                </div>
              </>
            )}
          </div>
        </>
      )}

      {/* Folder Create/Edit Modal */}
      {folderModal.open && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/65 p-4">
          <form
            onSubmit={async (e) => {
              e.preventDefault();
              const clean = folderModal.name.trim();
              if (!clean) return;
              if (folderModal.editing) {
                await onUpdateFolder(folderModal.editing.id, {
                  name: clean,
                  color: folderModal.color,
                });
              } else {
                const created = await onCreateFolder({
                  name: clean,
                  parentId: folderModal.parentId,
                  color: folderModal.color,
                });
                if (created) setScope({type: 'folder', id: created.id});
              }
              setFolderModal({...folderModal, open: false});
            }}
            className="w-full max-w-sm rounded-lg border border-white/[0.12] bg-[#1d1f23] p-5 shadow-2xl"
          >
            <h2 className="text-sm font-semibold text-[#f5f5f7]">
              {folderModal.editing ? 'Editar carpeta' : 'Nueva carpeta'}
            </h2>
            <input
              type="text"
              maxLength={LIMITS.FOLDER_NAME_MAX}
              value={folderModal.name}
              onChange={(e) => setFolderModal({...folderModal, name: e.target.value})}
              placeholder="Nombre de la carpeta"
              className="mt-3 w-full rounded-md border border-white/[0.12] bg-[#16171a] px-3 py-2 text-xs text-[#f5f5f7] focus:border-[#0A84FF] focus:outline-none"
              autoFocus
            />
            <div className="mt-3 flex items-center gap-2">
              <span className="text-xs text-[#98989f]">Color:</span>
              {FOLDER_COLORS.map((c) => (
                <button
                  key={c.key}
                  type="button"
                  onClick={() => setFolderModal({...folderModal, color: c.key})}
                  className={`h-5 w-5 rounded-full ${c.dotClass} ${
                    folderModal.color === c.key ? 'ring-2 ring-white ring-offset-2 ring-offset-[#1d1f23]' : ''
                  }`}
                  title={c.label}
                />
              ))}
            </div>
            <div className="mt-5 flex justify-end gap-2">
              <button
                type="button"
                onClick={() => setFolderModal({...folderModal, open: false})}
                className="rounded-md border border-white/[0.12] px-3 py-1.5 text-xs text-slate-300 hover:bg-white/[0.06]"
              >
                Cancelar
              </button>
              <button
                type="submit"
                className="rounded-md bg-[#0A84FF] px-3.5 py-1.5 text-xs font-medium text-white hover:bg-blue-500"
              >
                {folderModal.editing ? 'Guardar' : 'Crear'}
              </button>
            </div>
          </form>
        </div>
      )}

      {/* Visual Table Editor Modal */}
      {editingTable && selectedNote && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/65 p-4">
          <div className="w-full max-w-2xl rounded-lg border border-white/[0.12] bg-[#1d1f23] p-5 shadow-2xl">
            <div className="mb-3 flex items-center justify-between">
              <h2 className="text-sm font-semibold text-[#f5f5f7]">Editar tabla</h2>
              <div className="flex items-center gap-2">
                <button
                  type="button"
                  onClick={() =>
                    setEditingTable({
                      ...editingTable,
                      headers: [...editingTable.headers, `Col ${editingTable.headers.length + 1}`],
                      rows: editingTable.rows.map((r) => [...r, '']),
                    })
                  }
                  className="rounded border border-white/[0.12] px-2.5 py-1 text-xs text-slate-200 hover:bg-white/[0.06]"
                >
                  + Columna
                </button>
                <button
                  type="button"
                  onClick={() =>
                    setEditingTable({
                      ...editingTable,
                      rows: [
                        ...editingTable.rows,
                        Array(editingTable.headers.length).fill(''),
                      ],
                    })
                  }
                  className="rounded border border-white/[0.12] px-2.5 py-1 text-xs text-slate-200 hover:bg-white/[0.06]"
                >
                  + Fila
                </button>
              </div>
            </div>
            <div className="max-h-72 overflow-auto">
              <table className="w-full border-collapse text-xs">
                <thead>
                  <tr>
                    {editingTable.headers.map((h, ci) => (
                      <th key={ci} className="p-1">
                        <input
                          type="text"
                          value={h}
                          onChange={(e) => {
                            const nextH = [...editingTable.headers];
                            nextH[ci] = e.target.value;
                            setEditingTable({...editingTable, headers: nextH});
                          }}
                          className="w-full rounded border border-white/[0.12] bg-[#16171a] px-2 py-1 font-semibold text-[#f5f5f7]"
                        />
                      </th>
                    ))}
                  </tr>
                </thead>
                <tbody>
                  {editingTable.rows.map((row, ri) => (
                    <tr key={ri}>
                      {editingTable.headers.map((_, ci) => (
                        <td key={ci} className="p-1">
                          <input
                            type="text"
                            value={row[ci] ?? ''}
                            onChange={(e) => {
                              const nextRows = editingTable.rows.map((r, idx) =>
                                idx === ri
                                  ? editingTable.headers.map((__, cidx) =>
                                      cidx === ci ? e.target.value : r[cidx] ?? '',
                                    )
                                  : r,
                              );
                              setEditingTable({...editingTable, rows: nextRows});
                            }}
                            className="w-full rounded border border-white/[0.08] bg-[#16171a] px-2 py-1 text-slate-200"
                          />
                        </td>
                      ))}
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
            <div className="mt-4 flex justify-end gap-2">
              <button
                type="button"
                onClick={() => setEditingTable(null)}
                className="rounded-md border border-white/[0.12] px-3 py-1.5 text-xs text-slate-300"
              >
                Cancelar
              </button>
              <button
                type="button"
                onClick={() => {
                  onUpdateNote(selectedNote.id, {
                    content: replaceTableInContent(selectedNote.content, editingTable),
                  });
                  setEditingTable(null);
                }}
                className="rounded-md bg-[#0A84FF] px-3.5 py-1.5 text-xs font-medium text-white"
              >
                Aplicar cambios
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Standalone Focus Modal */}
      {focusModalOpen && selectedNote && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-6">
          <div className="flex h-[85vh] w-full max-w-4xl flex-col rounded-xl border border-white/[0.12] bg-[#16171a] shadow-2xl">
            <div className="flex items-center justify-between border-b border-white/[0.08] px-6 py-4">
              <h2 className="text-lg font-semibold text-[#f5f5f7]">
                {selectedNote.title || 'Sin título'}
              </h2>
              <button
                type="button"
                onClick={() => setFocusModalOpen(false)}
                className="rounded p-1.5 text-[#98989f] hover:bg-white/[0.08] hover:text-[#f5f5f7]"
              >
                <X className="h-4 w-4" />
              </button>
            </div>
            <div className="flex-1 overflow-y-auto p-6">{renderMarkdownPreview(selectedNote)}</div>
          </div>
        </div>
      )}

      {/* Send to Task Modal */}
      {taskModal.open && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/65 p-4">
          <form
            onSubmit={async (e) => {
              e.preventDefault();
              if (!taskModal.title.trim()) return;
              await onCreateTaskFromNote(taskModal.title.trim(), taskModal.details.trim());
              setTaskModal({open: false, title: '', details: ''});
              showBanner('Tarea creada en el módulo Tareas');
            }}
            className="w-full max-w-md rounded-lg border border-white/[0.12] bg-[#1d1f23] p-5 shadow-2xl"
          >
            <h2 className="text-sm font-semibold text-[#f5f5f7]">Crear tarea desde nota</h2>
            <input
              type="text"
              maxLength={LIMITS.TITLE_MAX}
              value={taskModal.title}
              onChange={(e) => setTaskModal({...taskModal, title: e.target.value})}
              placeholder="Título de la tarea"
              className="mt-3 w-full rounded-md border border-white/[0.12] bg-[#16171a] px-3 py-2 text-xs text-[#f5f5f7]"
              autoFocus
            />
            <textarea
              rows={3}
              maxLength={LIMITS.DETAILS_MAX}
              value={taskModal.details}
              onChange={(e) => setTaskModal({...taskModal, details: e.target.value})}
              placeholder="Detalles..."
              className="mt-2.5 w-full rounded-md border border-white/[0.12] bg-[#16171a] px-3 py-2 text-xs text-[#f5f5f7]"
            />
            <div className="mt-4 flex justify-end gap-2">
              <button
                type="button"
                onClick={() => setTaskModal({open: false, title: '', details: ''})}
                className="rounded-md border border-white/[0.12] px-3 py-1.5 text-xs text-slate-300"
              >
                Cancelar
              </button>
              <button
                type="submit"
                className="rounded-md bg-[#0A84FF] px-3.5 py-1.5 text-xs font-medium text-white"
              >
                Crear en Tareas
              </button>
            </div>
          </form>
        </div>
      )}

      {/* Send to Maintenance Modal */}
      {maintModal.open && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/65 p-4">
          <form
            onSubmit={async (e) => {
              e.preventDefault();
              if (!maintModal.title.trim()) return;
              await onCreateMaintFromNote(
                maintModal.title.trim(),
                maintModal.assetName.trim() || 'General',
                maintModal.notes.trim(),
              );
              setMaintModal({open: false, title: '', assetName: '', notes: ''});
              showBanner('Trabajo creado en Mantenimiento');
            }}
            className="w-full max-w-md rounded-lg border border-white/[0.12] bg-[#1d1f23] p-5 shadow-2xl"
          >
            <h2 className="text-sm font-semibold text-[#f5f5f7]">
              Crear trabajo de mantenimiento
            </h2>
            <input
              type="text"
              maxLength={LIMITS.TITLE_MAX}
              value={maintModal.title}
              onChange={(e) => setMaintModal({...maintModal, title: e.target.value})}
              placeholder="Título del trabajo"
              className="mt-3 w-full rounded-md border border-white/[0.12] bg-[#16171a] px-3 py-2 text-xs text-[#f5f5f7]"
              autoFocus
            />
            <input
              type="text"
              maxLength={LIMITS.ASSET_MAX}
              value={maintModal.assetName}
              onChange={(e) => setMaintModal({...maintModal, assetName: e.target.value})}
              placeholder="Equipo o área"
              className="mt-2.5 w-full rounded-md border border-white/[0.12] bg-[#16171a] px-3 py-2 text-xs text-[#f5f5f7]"
            />
            <textarea
              rows={3}
              maxLength={LIMITS.DETAILS_MAX}
              value={maintModal.notes}
              onChange={(e) => setMaintModal({...maintModal, notes: e.target.value})}
              placeholder="Notas técnicas..."
              className="mt-2.5 w-full rounded-md border border-white/[0.12] bg-[#16171a] px-3 py-2 text-xs text-[#f5f5f7]"
            />
            <div className="mt-4 flex justify-end gap-2">
              <button
                type="button"
                onClick={() =>
                  setMaintModal({open: false, title: '', assetName: '', notes: ''})
                }
                className="rounded-md border border-white/[0.12] px-3 py-1.5 text-xs text-slate-300"
              >
                Cancelar
              </button>
              <button
                type="submit"
                className="rounded-md bg-[#0A84FF] px-3.5 py-1.5 text-xs font-medium text-white"
              >
                Crear en Mantenimiento
              </button>
            </div>
          </form>
        </div>
      )}
    </div>
  );
}

function SidebarItem({
  active,
  icon,
  label,
  count,
  onClick,
}: {
  active: boolean;
  icon: React.ReactNode;
  label: string;
  count: number;
  onClick: () => void;
}) {
  return (
    <button
      type="button"
      onClick={onClick}
      className={`flex w-full items-center justify-between gap-2 rounded-md px-2 py-1.5 text-xs transition-colors ${
        active
          ? 'bg-white/[0.10] font-medium text-[#f5f5f7]'
          : 'text-[#98989f] hover:bg-white/[0.05] hover:text-[#f5f5f7]'
      }`}
    >
      <span className="flex min-w-0 items-center gap-2">
        {icon}
        <span className="truncate">{label}</span>
      </span>
      <span className="font-mono text-[11px] text-[#98989f] tabular-nums">{count}</span>
    </button>
  );
}

function FolderRow({
  folder,
  active,
  count,
  indent,
  onSelect,
  onEdit,
  onAddSub,
  onDelete,
}: {
  folder: NoteFolder;
  active: boolean;
  count: number;
  indent: number;
  onSelect: () => void;
  onEdit: () => void;
  onAddSub?: () => void;
  onDelete: () => void;
}) {
  return (
    <div
      style={{paddingLeft: indent}}
      className={`group flex items-center justify-between rounded-md pr-1.5 transition-colors ${
        active ? 'bg-white/[0.10] text-[#f5f5f7]' : 'text-[#98989f] hover:bg-white/[0.05]'
      }`}
    >
      <button
        type="button"
        onClick={onSelect}
        className="flex min-w-0 flex-1 items-center gap-2 px-2 py-1.5 text-left text-xs"
      >
        {indent > 0 && <ChevronRight className="h-3 w-3 shrink-0 opacity-50" />}
        <Folder className={`h-3.5 w-3.5 shrink-0 ${folderColorClass(folder.color)}`} />
        <span className="truncate font-medium">{folder.name}</span>
      </button>
      <div className="flex items-center gap-1">
        <div className="hidden items-center gap-0.5 group-hover:flex">
          {onAddSub && (
            <button
              type="button"
              onClick={onAddSub}
              title="Nueva subcarpeta"
              className="rounded p-0.5 text-[#98989f] hover:text-[#f5f5f7]"
            >
              <Plus className="h-3 w-3" />
            </button>
          )}
          <button
            type="button"
            onClick={onEdit}
            title="Renombrar carpeta"
            className="rounded p-0.5 text-[#98989f] hover:text-[#f5f5f7]"
          >
            <MoreHorizontal className="h-3 w-3" />
          </button>
          <button
            type="button"
            onClick={onDelete}
            title="Eliminar carpeta"
            className="rounded p-0.5 text-[#98989f] hover:text-red-400"
          >
            <Trash2 className="h-3 w-3" />
          </button>
        </div>
        <span className="font-mono text-[11px] text-[#98989f] tabular-nums group-hover:hidden">
          {count}
        </span>
      </div>
    </div>
  );
}

function FmtBtn({
  title,
  onClick,
  children,
}: {
  title: string;
  onClick: () => void;
  children: React.ReactNode;
}) {
  return (
    <button
      type="button"
      title={title}
      onClick={onClick}
      className="rounded p-1.5 text-[#98989f] hover:bg-white/[0.08] hover:text-[#f5f5f7]"
    >
      {children}
    </button>
  );
}
