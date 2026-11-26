export interface GmailMessageSummary {
  id: string;
  threadId: string;
  subject: string;
  from: string;
  to: string;
  date: string;
  snippet: string;
  bodyText: string;
  isUnread: boolean;
  labelIds: string[];
}

interface GmailHeader {
  name?: string;
  value?: string;
}

interface GmailPart {
  mimeType?: string;
  body?: {data?: string};
  parts?: GmailPart[];
}

interface GmailRawMessage {
  id: string;
  threadId: string;
  snippet?: string;
  labelIds?: string[];
  internalDate?: string;
  payload?: {
    mimeType?: string;
    headers?: GmailHeader[];
    body?: {data?: string};
    parts?: GmailPart[];
  };
}

function decodeBase64Url(encoded: string): string {
  try {
    const base64 = encoded.replace(/-/g, '+').replace(/_/g, '/');
    const pad = base64.length % 4 === 0 ? '' : '='.repeat(4 - (base64.length % 4));
    const binary = atob(base64 + pad);
    const bytes = Uint8Array.from(binary, (c) => c.charCodeAt(0));
    return new TextDecoder('utf-8', {fatal: false}).decode(bytes);
  } catch {
    return '';
  }
}

function encodeBase64Url(text: string): string {
  const bytes = new TextEncoder().encode(text);
  let binary = '';
  for (let i = 0; i < bytes.length; i += 1) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function stripHtmlSafely(html: string): string {
  try {
    const doc = new DOMParser().parseFromString(html, 'text/html');
    return (doc.body?.textContent ?? '').replace(/\n{3,}/g, '\n\n').trim();
  } catch {
    return html.replace(/<[^>]+>/g, ' ').trim();
  }
}

function extractBodyText(payload?: GmailRawMessage['payload']): string {
  if (!payload) return '';

  const findPart = (parts: GmailPart[] | undefined, targetMime: string): string | null => {
    if (!parts) return null;
    for (const part of parts) {
      if (part.mimeType === targetMime && part.body?.data) {
        return decodeBase64Url(part.body.data);
      }
      if (part.parts) {
        const nested = findPart(part.parts, targetMime);
        if (nested) return nested;
      }
    }
    return null;
  };

  if (payload.mimeType === 'text/plain' && payload.body?.data) {
    return decodeBase64Url(payload.body.data).trim();
  }

  const plain = findPart(payload.parts, 'text/plain');
  if (plain) return plain.trim();

  if (payload.mimeType === 'text/html' && payload.body?.data) {
    return stripHtmlSafely(decodeBase64Url(payload.body.data));
  }

  const html = findPart(payload.parts, 'text/html');
  if (html) return stripHtmlSafely(html);

  if (payload.body?.data) {
    return decodeBase64Url(payload.body.data).trim();
  }
  return '';
}

function getHeader(headers: GmailHeader[] | undefined, name: string): string {
  if (!headers) return '';
  const match = headers.find((h) => h.name?.toLowerCase() === name.toLowerCase());
  return match?.value ?? '';
}

function formatMessageDate(dateHeader: string, internalDate?: string): string {
  const parsed = dateHeader ? new Date(dateHeader) : internalDate ? new Date(Number(internalDate)) : null;
  if (!parsed || Number.isNaN(parsed.getTime())) return dateHeader;
  const now = new Date();
  const sameDay =
    parsed.getFullYear() === now.getFullYear() &&
    parsed.getMonth() === now.getMonth() &&
    parsed.getDate() === now.getDate();
  if (sameDay) {
    return parsed.toLocaleTimeString('es-ES', {hour: '2-digit', minute: '2-digit'});
  }
  return parsed.toLocaleDateString('es-ES', {day: '2-digit', month: 'short'});
}

async function gmailFetch<T>(
  accessToken: string,
  path: string,
  init?: RequestInit,
): Promise<T> {
  const res = await fetch(`https://gmail.googleapis.com/gmail/v1/users/me/${path}`, {
    ...init,
    headers: {
      Authorization: `Bearer ${accessToken}`,
      'Content-Type': 'application/json',
      ...(init?.headers ?? {}),
    },
  });
  if (!res.ok) {
    const errText = await res.text();
    const err = new Error(errText || `Error Gmail (${res.status})`) as Error & {status?: number};
    err.status = res.status;
    throw err;
  }
  if (res.status === 204) return undefined as T;
  return (await res.json()) as T;
}

export async function listGmailMessages(
  accessToken: string,
  options?: {query?: string; labelId?: string; maxResults?: number},
): Promise<{messages: GmailMessageSummary[]; unreadCount: number}> {
  const params = new URLSearchParams({
    maxResults: String(options?.maxResults ?? 20),
  });
  if (options?.labelId && options.labelId !== 'ALL') {
    params.set('labelIds', options.labelId);
  }
  if (options?.query?.trim()) {
    params.set('q', options.query.trim());
  }

  const listData = await gmailFetch<{messages?: Array<{id: string; threadId: string}>}>(
    accessToken,
    `messages?${params.toString()}`,
  );

  const ids = listData.messages ?? [];
  if (ids.length === 0) {
    return {messages: [], unreadCount: 0};
  }

  const rawList = await Promise.all(
    ids.map((item) =>
      gmailFetch<GmailRawMessage>(accessToken, `messages/${encodeURIComponent(item.id)}?format=full`),
    ),
  );

  const messages: GmailMessageSummary[] = rawList.map((raw) => {
    const headers = raw.payload?.headers;
    const labelIds = raw.labelIds ?? [];
    const bodyText = extractBodyText(raw.payload) || raw.snippet || '';
    return {
      id: raw.id,
      threadId: raw.threadId,
      subject: getHeader(headers, 'Subject') || '(Sin asunto)',
      from: getHeader(headers, 'From') || 'Remitente desconocido',
      to: getHeader(headers, 'To'),
      date: formatMessageDate(getHeader(headers, 'Date'), raw.internalDate),
      snippet: raw.snippet ?? '',
      bodyText,
      isUnread: labelIds.includes('UNREAD'),
      labelIds,
    };
  });

  const unreadCount = messages.filter((m) => m.isUnread).length;
  return {messages, unreadCount};
}

export async function markGmailReadState(
  accessToken: string,
  messageId: string,
  markAsRead: boolean,
): Promise<void> {
  await gmailFetch(accessToken, `messages/${encodeURIComponent(messageId)}/modify`, {
    method: 'POST',
    body: JSON.stringify(
      markAsRead ? {removeLabelIds: ['UNREAD']} : {addLabelIds: ['UNREAD']},
    ),
  });
}

export async function archiveGmailMessage(
  accessToken: string,
  messageId: string,
): Promise<void> {
  await gmailFetch(accessToken, `messages/${encodeURIComponent(messageId)}/modify`, {
    method: 'POST',
    body: JSON.stringify({removeLabelIds: ['INBOX']}),
  });
}

export async function trashGmailMessage(
  accessToken: string,
  messageId: string,
): Promise<void> {
  await gmailFetch(accessToken, `messages/${encodeURIComponent(messageId)}/trash`, {
    method: 'POST',
  });
}

export async function sendGmailMessage(
  accessToken: string,
  input: {to: string; subject: string; body: string; threadId?: string},
): Promise<void> {
  const sanitizedTo = input.to.replace(/[\r\n]+/g, ' ').trim();
  const sanitizedSubject = input.subject.replace(/[\r\n]+/g, ' ').trim();
  const encodedSubject = `=?UTF-8?B?${btoa(
    unescape(encodeURIComponent(sanitizedSubject)),
  )}?=`;

  const mimeLines = [
    `To: ${sanitizedTo}`,
    `Subject: ${encodedSubject}`,
    'MIME-Version: 1.0',
    'Content-Type: text/plain; charset="UTF-8"',
    '',
    input.body,
  ];
  const raw = encodeBase64Url(mimeLines.join('\r\n'));

  await gmailFetch(accessToken, 'messages/send', {
    method: 'POST',
    body: JSON.stringify(input.threadId ? {raw, threadId: input.threadId} : {raw}),
  });
}
