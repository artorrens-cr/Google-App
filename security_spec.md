# Security Specification — Organiza Firestore Rules

## 1. Data Invariants
1. Every document under `/users/{userId}` and its subcollections (`settings`, `tasks`, `notes`, `maintenanceJobs`, `browserBookmarks`) belongs exclusively to the authenticated, email-verified user whose `request.auth.uid == userId`.
2. Every subcollection document stores `ownerId` matching both `userId` (the path owner) and `request.auth.uid`.
3. `ownerId` and `createdAt` are strictly immutable after creation.
4. `createdAt` (on create) and `updatedAt` (on create and update) MUST equal server `request.time`.
5. All document IDs (`userId`, `settingId`, `taskId`, `noteId`, `jobId`, `bookmarkId`) MUST satisfy `isValidId(id)` (`^[a-zA-Z0-9_\-]+$`, max 128 chars).
6. All writes enforce strict `keys().hasAll(...) && keys().hasOnly(...)` on create and `affectedKeys().hasOnly(...)` on update—no shadow/ghost fields permitted.
7. All strings enforce strict `.size()` bounds matching `firebase-blueprint.json` (and `browserBookmarks.order` must be an integer between `0` and `100000`, with `parentId` either `""` or matching `isValidId`).

## 2. The "Dirty Dozen" Attack Payloads (Must Return PERMISSION_DENIED)
1. **Unauthenticated read/write:** Request without `request.auth` on `/users/u1/tasks/t1`.
2. **Unverified email write:** Authenticated user with `email_verified: false` creating a task or bookmark.
3. **Cross-tenant read/list:** User `u2` reading or listing `/users/u1/tasks` or `/users/u1/browserBookmarks`.
4. **Identity spoofing on create:** User `u1` creating `/users/u1/tasks/t1` with `ownerId: "u2"`.
5. **Shadow/ghost field injection on create:** Creating a task or bookmark with extra field `isAdmin: true` or `role: "owner"`.
6. **Shadow/ghost field injection on update:** Updating a task's status while adding `extraField: "hack"`.
7. **Immutable field tampering (`ownerId`):** Updating `ownerId` from `"u1"` to `"u2"`.
8. **Immutable field tampering (`createdAt`):** Modifying `createdAt` during an update.
9. **Client timestamp forgery:** Creating or updating a task or bookmark with client-forged `updatedAt` instead of `request.time`.
10. **Invalid enum / order poisoning:** Creating/updating a task with `priority: "SuperUrgente"` or a bookmark with `order: -5` / `parentId: "../bad"`.
11. **Denial-of-Wallet oversized payload:** Creating a task with a 10,000-character `title` (`> 200` maxLength) or invalid `taskId`/`bookmarkId` (`"bad/id$123"` or 500 chars).
12. **Blanket collection path bypass:** Reading or writing an undeclared path like `/admins/u1` or `/users/u1/other/doc1`.
