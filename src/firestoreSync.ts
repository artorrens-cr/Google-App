import {User} from 'firebase/auth';
import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  onSnapshot,
  query,
  serverTimestamp,
  setDoc,
  Unsubscribe,
  updateDoc,
  where,
} from 'firebase/firestore';
import {db, handleFirestoreError, OperationType} from './firebase';
import {
  isValidAccountColor,
  QuickReplyScope,
  QuickReplyTemplate,
  WorkspaceSettings,
} from './types';

// Blueprint-synchronized bounds (firebase-blueprint.json)
export const LIMITS = {
  DISPLAY_NAME_MAX: 120,
  LABEL_MAX: 60,
  QUICK_REPLY_TITLE_MAX: 60,
  QUICK_REPLY_BODY_MAX: 2000,
} as const;

function clamp(value: string, max: number): string {
  return value.slice(0, max);
}

function validScope(value: unknown): QuickReplyScope {
  if (
    value === 'all' ||
    value === 'whatsapp1' ||
    value === 'whatsapp2' ||
    value === 'whatsapp3'
  ) {
    return value;
  }
  return 'all';
}

export async function ensureUserBootstrap(
  user: User,
  fallbackSettings: WorkspaceSettings,
): Promise<void> {
  const userPath = `users/${user.uid}`;
  const settingsPath = `users/${user.uid}/settings/workspace`;

  try {
    const userRef = doc(db, 'users', user.uid);
    const userSnap = await getDoc(userRef);
    const displayName = clamp(user.displayName || 'Usuario', LIMITS.DISPLAY_NAME_MAX);
    if (!userSnap.exists()) {
      await setDoc(userRef, {
        uid: user.uid,
        displayName,
        updatedAt: serverTimestamp(),
      });
    }
  } catch (error) {
    handleFirestoreError(error, OperationType.WRITE, userPath);
  }

  try {
    const settingsRef = doc(db, 'users', user.uid, 'settings', 'workspace');
    const settingsSnap = await getDoc(settingsRef);
    if (!settingsSnap.exists()) {
      await setDoc(settingsRef, {
        ownerId: user.uid,
        whatsapp1Label: clamp(fallbackSettings.whatsapp1Label || 'WhatsApp 1', LIMITS.LABEL_MAX),
        whatsapp2Label: clamp(fallbackSettings.whatsapp2Label || 'WhatsApp 2', LIMITS.LABEL_MAX),
        whatsapp3Label: clamp(fallbackSettings.whatsapp3Label || 'WhatsApp 3', LIMITS.LABEL_MAX),
        whatsapp1Color: isValidAccountColor(fallbackSettings.whatsapp1Color)
          ? fallbackSettings.whatsapp1Color
          : 'green',
        whatsapp2Color: isValidAccountColor(fallbackSettings.whatsapp2Color)
          ? fallbackSettings.whatsapp2Color
          : 'blue',
        whatsapp3Color: isValidAccountColor(fallbackSettings.whatsapp3Color)
          ? fallbackSettings.whatsapp3Color
          : 'amber',
        whatsapp1Dnd: Boolean(fallbackSettings.whatsapp1Dnd),
        whatsapp2Dnd: Boolean(fallbackSettings.whatsapp2Dnd),
        whatsapp3Dnd: Boolean(fallbackSettings.whatsapp3Dnd),
        updatedAt: serverTimestamp(),
      });
    }
  } catch (error) {
    handleFirestoreError(error, OperationType.WRITE, settingsPath);
  }
}

export function subscribeWorkspace(
  uid: string,
  callbacks: {
    onSettings: (settings: WorkspaceSettings) => void;
    onQuickReplies?: (replies: QuickReplyTemplate[]) => void;
  },
): () => void {
  const unsubs: Unsubscribe[] = [];

  const settingsPath = `users/${uid}/settings/workspace`;
  unsubs.push(
    onSnapshot(
      doc(db, 'users', uid, 'settings', 'workspace'),
      (snap) => {
        if (!snap.exists()) return;
        const d = snap.data();
        callbacks.onSettings({
          whatsapp1Label:
            typeof d.whatsapp1Label === 'string' && d.whatsapp1Label.trim()
              ? d.whatsapp1Label
              : 'WhatsApp 1',
          whatsapp2Label:
            typeof d.whatsapp2Label === 'string' && d.whatsapp2Label.trim()
              ? d.whatsapp2Label
              : 'WhatsApp 2',
          whatsapp3Label:
            typeof d.whatsapp3Label === 'string' && d.whatsapp3Label.trim()
              ? d.whatsapp3Label
              : 'WhatsApp 3',
          whatsapp1Color: isValidAccountColor(d.whatsapp1Color)
            ? d.whatsapp1Color
            : 'green',
          whatsapp2Color: isValidAccountColor(d.whatsapp2Color)
            ? d.whatsapp2Color
            : 'blue',
          whatsapp3Color: isValidAccountColor(d.whatsapp3Color)
            ? d.whatsapp3Color
            : 'amber',
          whatsapp1Dnd: Boolean(d.whatsapp1Dnd),
          whatsapp2Dnd: Boolean(d.whatsapp2Dnd),
          whatsapp3Dnd: Boolean(d.whatsapp3Dnd),
        });
      },
      (error) => handleFirestoreError(error, OperationType.GET, settingsPath),
    ),
  );

  if (callbacks.onQuickReplies) {
    const repliesPath = `users/${uid}/quickReplies`;
    const q = query(
      collection(db, 'users', uid, 'quickReplies'),
      where('ownerId', '==', uid),
    );
    unsubs.push(
      onSnapshot(
        q,
        (snapshot) => {
          const items: QuickReplyTemplate[] = [];
          snapshot.forEach((docSnap) => {
            const d = docSnap.data();
            const title = typeof d.title === 'string' ? d.title.trim() : '';
            const body = typeof d.body === 'string' ? d.body.trim() : '';
            if (!title || !body) return;
            items.push({
              id: docSnap.id,
              title: clamp(title, LIMITS.QUICK_REPLY_TITLE_MAX),
              body: clamp(body, LIMITS.QUICK_REPLY_BODY_MAX),
              scope: validScope(d.scope),
            });
          });
          items.sort((a, b) => a.title.localeCompare(b.title));
          callbacks.onQuickReplies?.(items);
        },
        (error) => handleFirestoreError(error, OperationType.LIST, repliesPath),
      ),
    );
  }

  return () => {
    unsubs.forEach((fn) => fn());
  };
}

export async function saveSettingsRemote(
  uid: string,
  settings: WorkspaceSettings,
): Promise<void> {
  const path = `users/${uid}/settings/workspace`;
  try {
    await updateDoc(doc(db, 'users', uid, 'settings', 'workspace'), {
      whatsapp1Label: clamp(settings.whatsapp1Label.trim() || 'WhatsApp 1', LIMITS.LABEL_MAX),
      whatsapp2Label: clamp(settings.whatsapp2Label.trim() || 'WhatsApp 2', LIMITS.LABEL_MAX),
      whatsapp3Label: clamp(settings.whatsapp3Label.trim() || 'WhatsApp 3', LIMITS.LABEL_MAX),
      whatsapp1Color: isValidAccountColor(settings.whatsapp1Color)
        ? settings.whatsapp1Color
        : 'green',
      whatsapp2Color: isValidAccountColor(settings.whatsapp2Color)
        ? settings.whatsapp2Color
        : 'blue',
      whatsapp3Color: isValidAccountColor(settings.whatsapp3Color)
        ? settings.whatsapp3Color
        : 'amber',
      whatsapp1Dnd: Boolean(settings.whatsapp1Dnd),
      whatsapp2Dnd: Boolean(settings.whatsapp2Dnd),
      whatsapp3Dnd: Boolean(settings.whatsapp3Dnd),
      updatedAt: serverTimestamp(),
    });
  } catch (error) {
    handleFirestoreError(error, OperationType.UPDATE, path);
  }
}

export async function saveQuickReplyRemote(
  uid: string,
  reply: QuickReplyTemplate,
): Promise<void> {
  const safeId = /^[a-zA-Z0-9_-]{1,128}$/.test(reply.id)
    ? reply.id
    : `qr_${Date.now()}`;
  const path = `users/${uid}/quickReplies/${safeId}`;
  const ref = doc(db, 'users', uid, 'quickReplies', safeId);
  const title = clamp(reply.title.trim() || 'Plantilla', LIMITS.QUICK_REPLY_TITLE_MAX);
  const body = clamp(reply.body.trim() || ' ', LIMITS.QUICK_REPLY_BODY_MAX);
  const scope = validScope(reply.scope);

  try {
    const snap = await getDoc(ref);
    if (snap.exists()) {
      await updateDoc(ref, {
        title,
        body,
        scope,
        updatedAt: serverTimestamp(),
      });
    } else {
      await setDoc(ref, {
        ownerId: uid,
        title,
        body,
        scope,
        updatedAt: serverTimestamp(),
      });
    }
  } catch (error) {
    handleFirestoreError(error, OperationType.WRITE, path);
  }
}

export async function deleteQuickReplyRemote(
  uid: string,
  replyId: string,
): Promise<void> {
  const safeId = /^[a-zA-Z0-9_-]{1,128}$/.test(replyId) ? replyId : '';
  if (!safeId) return;
  const path = `users/${uid}/quickReplies/${safeId}`;
  try {
    await deleteDoc(doc(db, 'users', uid, 'quickReplies', safeId));
  } catch (error) {
    handleFirestoreError(error, OperationType.DELETE, path);
  }
}
