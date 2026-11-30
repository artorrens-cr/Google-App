# Security Specification — WhatsApp + Firestore Rules

## 1. Data Invariants
1. Every document under `/users/{userId}` and `/users/{userId}/settings/{settingId}` belongs exclusively to the authenticated, email-verified user whose `request.auth.uid == userId`.
2. `WorkspaceSettings` stores `ownerId` matching both `userId` and `request.auth.uid`, and strictly restricts `settingId == 'workspace'`.
3. `ownerId` and `uid` are strictly immutable after creation.
4. `updatedAt` MUST equal server `request.time`.
5. All document IDs (`userId`, `settingId`) MUST satisfy `isValidId(id)` (`^[a-zA-Z0-9_\-]+$`, max 128 chars).
6. All writes enforce strict `keys().hasAll(...) && keys().hasOnly(...)` on create and explicit `affectedKeys().hasOnly(...)` on update—no shadow/ghost fields permitted.
7. All strings enforce strict `.size()` bounds matching `firebase-blueprint.json` (`displayName <= 120`, `whatsapp*Label <= 60`, `quickReply.title` 1..60, `quickReply.body` 1..2000), `whatsapp*Color` values must belong to `['green', 'blue', 'amber', 'purple', 'rose', 'cyan']`, `quickReply.scope` must belong to `['all', 'whatsapp1', 'whatsapp2', 'whatsapp3']`, and `whatsapp*Dnd` values must be strict `bool`.
8. Every `QuickReply` document under `/users/{userId}/quickReplies/{replyId}` belongs strictly to the verified `userId` (`ownerId == userId == request.auth.uid`), with `allow list` enforced via `existing().ownerId == request.auth.uid`.

## 2. Attack Payloads (Must Return PERMISSION_DENIED)
1. **Unauthenticated read/write:** Request without `request.auth` on `/users/u1/settings/workspace`.
2. **Unverified email write:** Authenticated user with `email_verified: false` updating `/users/u1/settings/workspace` or creating `/users/u1/quickReplies/qr1`.
3. **Cross-tenant read/list:** User `u2` reading `/users/u1`, `/users/u1/settings/workspace`, or listing `/users/u1/quickReplies`.
4. **Identity spoofing on create:** User `u1` creating `/users/u1/settings/workspace` or `/users/u1/quickReplies/qr1` with `ownerId: "u2"`.
5. **Shadow/ghost field injection on create:** Creating `settings/workspace` or `quickReplies/qr1` with extra field `isAdmin: true`.
6. **Shadow/ghost field injection on update:** Updating `settings/workspace` or `quickReplies/qr1` while adding `extraField: "hack"`.
7. **Immutable field tampering (`ownerId`):** Updating `ownerId` from `"u1"` to `"u2"`.
8. **Invalid settings document ID:** Writing `/users/u1/settings/other`.
9. **Client timestamp forgery:** Creating or updating `settings/workspace` or `quickReplies/qr1` with client-forged `updatedAt` instead of `request.time`.
10. **Oversized label, invalid color, non-bool DND, or invalid QuickReply poisoning:** Updating `whatsapp1Label` with 200 characters, `whatsapp1Color` with `"#123456"`, `whatsapp1Dnd` with `"true"`, or `quickReplies/qr1` with empty `body`, `body > 2000`, or `scope: "whatsapp9"`.
11. **Invalid user or quickReply ID poisoning:** Reading or writing `/users/bad$id!` or `/users/u1/quickReplies/bad$id!`.
12. **Blanket collection path bypass:** Reading or writing removed/undeclared paths like `/users/u1/tasks/t1` or `/admins/u1`.
