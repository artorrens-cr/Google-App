import {NoteItem} from '../types';

export interface ChecklistItem {
  lineIndex: number;
  text: string;
  checked: boolean;
  indent: number;
}

export interface MarkdownTable {
  id: number;
  startLine: number;
  endLine: number;
  headers: string[];
  rows: string[][];
}

export interface CollapsibleSection {
  id: number;
  startLine: number;
  endLine: number;
  title: string;
  body: string;
}

export interface LocalNoteAttachment {
  id: string;
  name: string;
  dataUrl: string;
  mimeType: string;
  sizeBytes: number;
  addedAt: string;
}

const ATTACHMENTS_STORAGE_KEY = 'organiza_web_note_attachments_v1';

export function extractInlineTags(content: string): string[] {
  const matches = content.matchAll(/(?:^|\s)#([a-zA-Z0-9_áéíóúÁÉÍÓÚñÑ-]{2,32})/g);
  const seen = new Set<string>();
  const out: string[] = [];
  for (const m of matches) {
    const t = m[1].toLowerCase();
    if (!seen.has(t)) {
      seen.add(t);
      out.push(t);
    }
  }
  return out;
}

export function mergedTags(note: NoteItem): string[] {
  const seen = new Set<string>();
  const out: string[] = [];
  for (const raw of [...note.tags, ...extractInlineTags(note.content)]) {
    const clean = raw.trim().toLowerCase();
    if (clean && !seen.has(clean)) {
      seen.add(clean);
      out.push(clean);
    }
  }
  return out;
}

export function extractWikiLinks(content: string): string[] {
  const matches = content.matchAll(/\[\[([^\]\n]{1,120})\]\]/g);
  const seen = new Set<string>();
  const out: string[] = [];
  for (const m of matches) {
    const title = m[1].trim();
    if (title && !seen.has(title.toLowerCase())) {
      seen.add(title.toLowerCase());
      out.push(title);
    }
  }
  return out;
}

export function extractUrls(content: string): string[] {
  const matches = content.match(/https?:\/\/[^\s)>\]"']+/g) ?? [];
  const seen = new Set<string>();
  const out: string[] = [];
  for (const u of matches) {
    if (!seen.has(u)) {
      seen.add(u);
      out.push(u);
      if (out.length >= 6) break;
    }
  }
  return out;
}

export function extractChecklists(content: string): ChecklistItem[] {
  const lines = content.split('\n');
  const items: ChecklistItem[] = [];
  lines.forEach((line, idx) => {
    const m = line.match(/^(\s*)- \[([ xX])\] ?(.*)$/);
    if (m) {
      items.push({
        lineIndex: idx,
        indent: Math.floor(m[1].length / 2),
        checked: m[2].toLowerCase() === 'x',
        text: m[3] ?? '',
      });
    }
  });
  return items;
}

export function checklistStats(content: string): {done: number; total: number} {
  const items = extractChecklists(content);
  return {
    done: items.filter((i) => i.checked).length,
    total: items.length,
  };
}

export function toggleChecklistLine(content: string, lineIndex: number): string {
  const lines = content.split('\n');
  if (lineIndex < 0 || lineIndex >= lines.length) return content;
  const line = lines[lineIndex];
  if (line.includes('- [ ]')) {
    lines[lineIndex] = line.replace('- [ ]', '- [x]');
  } else if (/- \[[xX]\]/.test(line)) {
    lines[lineIndex] = line.replace(/- \[[xX]\]/, '- [ ]');
  }
  return lines.join('\n');
}

export function moveCompletedChecklistsToBottom(content: string): string {
  const lines = content.split('\n');
  const out: string[] = [];
  let i = 0;
  const isCheck = (l: string) => /^\s*- \[[ xX]\]/.test(l);
  while (i < lines.length) {
    if (isCheck(lines[i])) {
      const unchecked: string[] = [];
      const checked: string[] = [];
      while (i < lines.length && isCheck(lines[i])) {
        if (/^\s*- \[[xX]\]/.test(lines[i])) {
          checked.push(lines[i]);
        } else {
          unchecked.push(lines[i]);
        }
        i++;
      }
      out.push(...unchecked, ...checked);
    } else {
      out.push(lines[i]);
      i++;
    }
  }
  return out.join('\n');
}

function isTableSeparator(line: string): boolean {
  const trimmed = line.trim();
  return trimmed.includes('|') && trimmed.includes('-') && /^[|\s:-]+$/.test(trimmed);
}

function parseTableRow(line: string): string[] {
  let t = line.trim();
  if (t.startsWith('|')) t = t.slice(1);
  if (t.endsWith('|')) t = t.slice(0, -1);
  return t.split('|').map((c) => c.trim());
}

export function extractTables(content: string): MarkdownTable[] {
  const lines = content.split('\n');
  const tables: MarkdownTable[] = [];
  let i = 0;
  while (i + 1 < lines.length) {
    if (lines[i].includes('|') && isTableSeparator(lines[i + 1])) {
      const headers = parseTableRow(lines[i]);
      const rows: string[][] = [];
      let end = i + 1;
      let j = i + 2;
      while (j < lines.length && lines[j].includes('|') && lines[j].trim() !== '') {
        rows.push(parseTableRow(lines[j]));
        end = j;
        j++;
      }
      tables.push({id: i, startLine: i, endLine: end, headers, rows});
      i = end + 1;
    } else {
      i++;
    }
  }
  return tables;
}

export function serializeTable(table: MarkdownTable): string {
  const colCount = Math.max(table.headers.length, ...table.rows.map((r) => r.length), 1);
  const normHeaders = Array.from({length: colCount}, (_, idx) => {
    const val = (table.headers[idx] ?? '').trim().replace(/\|/g, '\\|');
    return val || `Col ${idx + 1}`;
  });
  const headerLine = `| ${normHeaders.join(' | ')} |`;
  const sepLine = `| ${Array(colCount).fill('---').join(' | ')} |`;
  const rowLines = table.rows.map((row) => {
    const cells = Array.from({length: colCount}, (_, idx) =>
      (row[idx] ?? '').replace(/\n/g, ' ').replace(/\|/g, '\\|'),
    );
    return `| ${cells.join(' | ')} |`;
  });
  return [headerLine, sepLine, ...rowLines].join('\n');
}

export function replaceTableInContent(content: string, table: MarkdownTable): string {
  const lines = content.split('\n');
  if (table.startLine < 0 || table.endLine >= lines.length) return content;
  const rep = serializeTable(table).split('\n');
  lines.splice(table.startLine, table.endLine - table.startLine + 1, ...rep);
  return lines.join('\n');
}

export function extractCollapsibleSections(content: string): CollapsibleSection[] {
  const lines = content.split('\n');
  const sections: CollapsibleSection[] = [];
  let i = 0;
  while (i < lines.length) {
    if (lines[i].trim().toLowerCase().startsWith('<details>')) {
      const start = i;
      let title = 'Sección desplegable';
      const body: string[] = [];
      i++;
      while (i < lines.length) {
        const cur = lines[i].trim();
        if (cur.toLowerCase().startsWith('<summary>')) {
          title = cur.replace(/<\/?summary>/gi, '').trim() || 'Sección desplegable';
        } else if (cur.toLowerCase().startsWith('</details>')) {
          sections.push({
            id: start,
            startLine: start,
            endLine: i,
            title,
            body: body.join('\n').trim(),
          });
          break;
        } else {
          body.push(lines[i]);
        }
        i++;
      }
    }
    i++;
  }
  return sections;
}

export function plainPreview(content: string): string {
  return content
    .replace(/<\/?(details|summary|u)>/gi, ' ')
    .replace(/- \[[ xX]\] /g, '')
    .replace(/^#{1,3} /gm, '')
    .replace(/^> /gm, '')
    .replace(/(\*\*|~~|==|`)/g, '')
    .replace(/\s+/g, ' ')
    .trim();
}

export function wordCount(content: string): number {
  const t = content.trim();
  return t ? t.split(/\s+/).length : 0;
}

export function downloadTextFile(filename: string, content: string, mime = 'text/plain;charset=utf-8'): void {
  const blob = new Blob([content], {type: mime});
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = filename;
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}

function escapeHtml(text: string): string {
  return text
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;');
}

export function printNoteAsPdf(note: NoteItem): void {
  const iframe = document.createElement('iframe');
  iframe.style.position = 'fixed';
  iframe.style.right = '0';
  iframe.style.bottom = '0';
  iframe.style.width = '0';
  iframe.style.height = '0';
  iframe.style.border = '0';
  document.body.appendChild(iframe);

  const linesHtml = note.content
    .split('\n')
    .map((line) => {
      const esc = escapeHtml(line);
      if (line.startsWith('# ')) return `<h2>${escapeHtml(line.slice(2))}</h2>`;
      if (line.startsWith('## ')) return `<h3>${escapeHtml(line.slice(3))}</h3>`;
      if (line.startsWith('### ')) return `<h4>${escapeHtml(line.slice(4))}</h4>`;
      if (line.startsWith('> ')) return `<blockquote>${escapeHtml(line.slice(2))}</blockquote>`;
      if (/^\s*- \[[xX]\]/.test(line)) {
        return `<p>☑ ${escapeHtml(line.replace(/^\s*- \[[xX]\]\s*/, ''))}</p>`;
      }
      if (/^\s*- \[ \]/.test(line)) {
        return `<p>☐ ${escapeHtml(line.replace(/^\s*- \[ \]\s*/, ''))}</p>`;
      }
      return esc ? `<p>${esc}</p>` : '<div style="height:8px"></div>';
    })
    .join('\n');

  const doc = iframe.contentDocument;
  if (!doc) {
    iframe.remove();
    return;
  }

  doc.open();
  doc.write(`<!doctype html>
  <html lang="es">
    <head>
      <meta charset="utf-8" />
      <title>${escapeHtml(note.title || 'Nota')}</title>
      <style>
        body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif; color: #111827; padding: 36px; line-height: 1.55; }
        h1 { font-size: 24px; margin: 0 0 6px; }
        .meta { color: #6b7280; font-size: 12px; margin-bottom: 24px; border-bottom: 1px solid #e5e7eb; padding-bottom: 12px; }
        h2 { font-size: 19px; margin: 18px 0 6px; }
        h3 { font-size: 16px; margin: 14px 0 4px; }
        h4 { font-size: 14px; margin: 12px 0 4px; }
        p { margin: 4px 0; font-size: 13.5px; }
        blockquote { margin: 8px 0; padding-left: 12px; border-left: 3px solid #9ca3af; color: #374151; font-style: italic; }
      </style>
    </head>
    <body>
      <h1>${escapeHtml(note.title || 'Sin título')}</h1>
      <div class="meta">Actualizada: ${escapeHtml(new Date(note.updatedAt).toLocaleString())}</div>
      ${linesHtml}
    </body>
  </html>`);
  doc.close();

  setTimeout(() => {
    try {
      iframe.contentWindow?.focus();
      iframe.contentWindow?.print();
    } finally {
      setTimeout(() => iframe.remove(), 1500);
    }
  }, 150);
}

// Local Web Attachment Store (bounded in localStorage so Firestore stays clean)

function loadAllAttachmentsMap(): Record<string, LocalNoteAttachment[]> {
  try {
    const raw = localStorage.getItem(ATTACHMENTS_STORAGE_KEY);
    if (!raw) return {};
    return JSON.parse(raw) as Record<string, LocalNoteAttachment[]>;
  } catch {
    return {};
  }
}

function saveAllAttachmentsMap(map: Record<string, LocalNoteAttachment[]>): void {
  try {
    localStorage.setItem(ATTACHMENTS_STORAGE_KEY, JSON.stringify(map));
  } catch {
    // Ignore storage quota overflow
  }
}

export function getLocalAttachments(noteId: string): LocalNoteAttachment[] {
  const map = loadAllAttachmentsMap();
  return Array.isArray(map[noteId]) ? map[noteId] : [];
}

export function addLocalAttachment(noteId: string, att: LocalNoteAttachment): LocalNoteAttachment[] {
  const map = loadAllAttachmentsMap();
  const existing = Array.isArray(map[noteId]) ? map[noteId] : [];
  const next = [...existing, att].slice(0, 12);
  map[noteId] = next;
  saveAllAttachmentsMap(map);
  return next;
}

export function removeLocalAttachment(noteId: string, attId: string): LocalNoteAttachment[] {
  const map = loadAllAttachmentsMap();
  const existing = Array.isArray(map[noteId]) ? map[noteId] : [];
  const next = existing.filter((a) => a.id !== attId);
  map[noteId] = next;
  saveAllAttachmentsMap(map);
  return next;
}

export function clearLocalAttachments(noteId: string): void {
  const map = loadAllAttachmentsMap();
  delete map[noteId];
  saveAllAttachmentsMap(map);
}

export async function fileToBoundedAttachment(file: File): Promise<LocalNoteAttachment | null> {
  if (file.size > 1_500_000) return null;
  const dataUrl = await new Promise<string>((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result ?? ''));
    reader.onerror = () => reject(new Error('read error'));
    reader.readAsDataURL(file);
  });
  return {
    id: `att_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`,
    name: file.name,
    dataUrl,
    mimeType: file.type || 'application/octet-stream',
    sizeBytes: file.size,
    addedAt: new Date().toISOString(),
  };
}
