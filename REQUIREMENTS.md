# REQUIREMENTS.md — Product, System & Compliance Specification

**Project:** `Travel` (working codename)  
**Updated:** 2026-12-25  
**Source:** [SYSTEM_DESIGN_GUIDEBOOK.md](SYSTEM_DESIGN_GUIDEBOOK.md) · [DECISION.md](DECISION.md)

---

## 1. Canonical Terms (Domain Glossary)
- **Folder:** Collaborative trip/event container with `title`, optional `description`, optional cover `banner`, date range, and `owner_id`. Flat hierarchy (no nested subfolders in MVP).
- **MediaItem:** One photo or video inside a `Folder`, with uploader identity, optional caption, SHA-256 hash, capture metadata, and pointers to stored variants.
- **BlobObject / Variant:** Immutable object in private storage (`original`, `preview_md`, `thumb_sm`, or `video_poster`).
- **Contributor (`Member`):** User attached to a `Folder` with `role ∈ {owner, editor, viewer}`.
- **InviteToken:** Revocable, expiring, use-capped token granting `editor` or `viewer` access when accepted.
- **UploadSession:** Client-side state machine record tracking a single upload from selection to idempotent server commit.
- **ModerationReport:** User-submitted flag against a `MediaItem` or `Folder` for store compliance.

---

## 2. Functional Requirements

| ID | Priority | Requirement | Acceptance Criteria |
|---|---|---|---|
| `FR-01` | P0 | **Authentication** | Users sign in with Google OAuth; iOS build also provides Sign in with Apple (App Store requirement). |
| `FR-02` | P0 | **Folder CRUD** | Authenticated users create, edit, and delete a `Folder` with `title` (1–80 chars), `description` (≤500 chars), and cover `banner`. |
| `FR-03` | P0 | **Batch Media Upload** | `owner` and `editor` select multiple photos/videos, attach optional per-item captions (≤300 chars), and upload directly to object storage via presigned PUTs. |
| `FR-04` | P0 | **In-App Viewing & Playback** | Users view photos (pinch-to-zoom, swipe) and stream videos *inside the app* via byte-range requests without leaving to another app. |
| `FR-05` | P0 | **Deletion Permissions & Requests** | Only folder `owner` (admin) can delete any `MediaItem` from a folder; contributors acknowledge this at upload and can submit a `DeletionRequest` (`pending` → `approved` / `ignored`). *Compliance gate:* verify Apple Guideline 5.1.1(v) account/data-deletion compatibility before store launch (`ADR-010`). |
| `FR-06` | P0 | **Link-Only Invite Flow** | Folder `owner` creates a revocable `InviteToken` link/QR with `role` (`editor`/`viewer`), expiry, and `max_uses`; plaintext token is never stored in DB (SHA-256 hash only). `@tag` handles / friend graph deferred (`ADR-009`). |
| `FR-07` | P1 | **Resilient Background Queue** | Uploads persist in local SQLite, survive app kill/flaky 4G, retry with exponential backoff, show live progress, and support pause/resume/cancel. |
| `FR-08` | P1 | **Original Export** | Users can save an original-quality photo/video back to their device gallery. |
| `FR-09` | P1 | **Timeline & Filters** | Folder grid groups items chronologically by capture date and filters by `All | Photos | Videos | Contributor`. |
| `FR-10` | P2 | **Deduplication** | Client computes SHA-256 before upload; if matching hash already exists in the folder, upload is skipped cleanly (`DUPLICATE_SKIPPED`). |
| `FR-11` | P2 | **Guest Web Viewer** | Read-only web view for valid `viewer` `InviteToken` (no app install required). |
| `FR-12` | P1 | **Quotas, Abuse Limits & Soft-Delete** | Enforce server-side: **1 GB/folder**, **max 3 active folders / 2 GB total per free owner**, daily upload rate limit (100 photos / 10 videos), and global R2 free-tier circuit breaker (**alert 8 GB, pause 9.5 GB**). Optional 30-day soft-delete trash before permanent blob purge. |

---

## 3. Non-Functional Requirements

| ID | Category | Metric / Target |
|---|---|---|
| `NFR-01` | Grid Performance | ≥ 60 FPS thumbnail scrolling on mid-range Android devices. |
| `NFR-02` | Cache Speed | Cached thumbnail first-paint < 100 ms; LRU disk cache capped at 500 MB default. |
| `NFR-03` | Upload Durability | Zero silent data loss; failed uploads stay visible in retry queue until resolved or cancelled. |
| `NFR-04` | Privacy | Private bucket only; every read/write uses a signed URL with ≤ 15 min TTL; strip EXIF GPS from `thumb_sm` and `preview_md`. |
| `NFR-05` | Idempotency | Retrying `/upload/commit` with the same `client_upload_id` returns the existing row without duplicating storage or quota. |
| `NFR-06` | Video Latency | Video poster renders immediately; playback TTFF < 1.5 s on 4G via HTTP `206 Partial Content`. |
| `NFR-07` | Availability | Production control plane must never auto-pause (upgrade Supabase Free → Pro before public launch). |
| `NFR-08` | Cost Hygiene | Nightly/24 h orphan cleanup removes storage blobs with no matching `media_variants` DB row. |

---

## 4. App Store & Play Store Compliance Gates (Mandatory Before Launch)

Because users upload media visible to other users, Apple classifies **Travel** as **User-Generated Content (UGC)** under **Guideline 1.2**:

1. **Zero-Tolerance EULA:** Users accept Terms / Code of Conduct at sign-up.
2. **Content Filtering:** Automated moderation hook readiness + invite-only folder scoping.
3. **Report Flow:** Accessible `Report` action on every `MediaItem` and `Folder` (≤ 2 taps), writing to `moderation_reports`.
4. **Block Flow:** Accessible `Block Contributor` action that suppresses that user's uploads immediately in UI and server-side via `user_blocks`.
5. **Contact & Reviewer Access:** Published support/safety email in Settings and store listing, plus active demo credentials for App Review.
6. **Sign in with Apple:** Mandatory on iOS alongside Google OAuth.

---

## 5. Phased Gate Exit Criteria

- **Phase 0 (Design Lock):** `D1`–`D4` signed off in `DECISION.md`; repo initialized; schema + R2 bucket configured.
- **Phase 1 (Single-User Slice):** Auth, Folder CRUD + banner, multi-photo/video presigned upload, in-app viewer/player, delete. *Exit:* real photo + 50 MB video uploaded and played end-to-end on physical hardware.
- **Phase 2 (Multi-User & Resilience):** `InviteToken` link/QR, roles, Realtime updates, SQLite retry queue, SHA-256 dedupe. *Exit:* two devices upload simultaneously to one folder and see each other live.
- **Phase 3 (Store Readiness):** Guideline 1.2 UI, orphan cleanup job, quota checks, 500 MB LRU cap, 60 FPS device check. *Exit:* TestFlight + Play Internal Testing clean.
