# TRAVEL — SYSTEM DESIGN & ARCHITECTURE GUIDEBOOK

**Document ID:** `TRV-SYS-001`  
**Revision:** `1.0 (Baseline Pre-Implementation)`  
**Date:** `2026-12-25`  
**Status:** `DRAFT — Awaiting Owner Decision Gate (§13.0)`  
**Working Codename:** `Travel` (rename before store submission)  
**Target Platforms:** Android & iOS (optional lightweight Web viewer for link guests)

---

## TABLE OF CONTENTS (TREE)

```text
TRV-SYS-001
├── 1.0  Mission Statement & Hypothesis Verdict
│   ├── 1.1  Problem Statement (Restated)
│   ├── 1.2  Primary Disagreement: Do Not Use Telegram as Backend
│   └── 1.3  Assumptions & Conditions That Would Change This Verdict
├── 2.0  Domain Model & Canonical Glossary
│   ├── 2.1  Bounded Contexts
│   ├── 2.2  Entity Definitions (GLOSSARY)
│   └── 2.3  Entity-Relationship Diagram
├── 3.0  Requirements Specification
│   ├── 3.1  Functional Requirements (FR-01 .. FR-12)
│   ├── 3.2  Non-Functional Requirements (NFR-01 .. NFR-08)
│   └── 3.3  Store Policy & Compliance Gates (Apple 1.2 / Play UGC)
├── 4.0  Field Intelligence & Competitive Analysis
│   ├── 4.1  Reddit Community Findings (Verified Pain Points)
│   ├── 4.2  Prior Art Comparison Matrix
│   └── 4.3  Continuity Note: ValtSky vs. Vault Sky vs. Travel
├── 5.0  Architecture Trade Studies
│   ├── 5.1  Storage Subsystem (Telegram vs. R2 vs. B2 vs. Supabase)
│   ├── 5.2  Control Plane: Auth, Metadata & Realtime
│   ├── 5.3  Mobile Client Runtime (Flutter vs. React Native/Expo)
│   └── 5.4  Thumbnail & Video Delivery Pipeline
├── 6.0  System Architecture & Deep Modules
│   ├── 6.1  High-Level Architecture Diagram
│   ├── 6.2  Deep Module Inventory & Seams
│   └── 6.3  Canonical Module Interfaces
├── 7.0  State Machines & Sequence Flows
│   ├── 7.1  Upload Lifecycle State Machine
│   ├── 7.2  Presigned Direct-Upload Sequence
│   ├── 7.3  Multi-User Folder Invite & Role Flow
│   └── 7.4  In-App Media Viewing & Caching Pipeline
├── 8.0  Data Schema, Object Layout & Security Model
│   ├── 8.1  PostgreSQL Schema (Supabase)
│   ├── 8.2  Object Storage Key Hierarchy
│   ├── 8.3  Row-Level Security & Signed URL Rules
│   └── 8.4  Threat Model & Abuse Controls
├── 9.0  Unit Economics & Cost Envelope
│   ├── 9.1  Current Provider Quotas & Pricing (2026–2027)
│   └── 9.2  Scaling Cost Table (10 to 10,000 Trips)
├── 10.0 UX & Visual Direction ("Anti-Drive")
│   ├── 10.1 Core Screen Tree
│   └── 10.2 Design Tokens, Typography & Motion Rules
├── 11.0 Failure Mode & Effects Analysis (FMEA)
├── 12.0 Phased Implementation Roadmap (Ponytail MVP)
│   ├── 12.1 Phase 0–3 Gate Checklist
│   └── 12.2 Explicitly Out of Scope (YAGNI Cuts)
└── 13.0 Open Decisions & Owner Sign-Off
```

---

## 1.0 MISSION STATEMENT & HYPOTHESIS VERDICT

### 1.1 Problem Statement (Restated)
Build a cross-platform mobile application (**Android + iOS**) that replaces unstructured camera-roll dumping with **context-anchored collaborative trip folders**: each folder carries a banner, title, description, and optional trip metadata, and holds a shared collection of photos and videos viewable directly inside the app by all invited contributors.

### 1.2 Primary Disagreement: Do Not Use Telegram as Backend
Your proposal starts from **ValtSky's ideology** (using Telegram as zero-cost media storage) and adds in-app viewing plus multi-user folders. **Disagreement:** Telegram is architecturally, legally, and operationally unsuitable for a multi-user in-app gallery. Your own earlier **Vault Sky** rebuild plan (Nov 17, 2026) reached this same conclusion and dropped Telegram.

| Criterion | Telegram Bot API (Public) | Telegram Local Bot API / TDLib | Object Storage (R2 / B2) |
|---|---|---|---|
| **Max Upload** | 50 MB | 2,000 MB | Effectively unlimited (multipart) |
| **Max Download (`getFile`)** | **20 MB hard cap** | Unlimited (you pay egress on your server) | Unlimited, direct from CDN |
| **In-App Video Streaming** | Broken (no HTTP byte-range CDN) | Requires self-hosted proxy server (you pay bandwidth) | Native HTTP `206 Partial Content` |
| **Multi-User Permissions** | Fragile (single bot/channel scope) | Fragile + account-ban risk | Standard Postgres RLS + signed URLs |
| **ToS Compliance** | **Violates Bot Developer ToS** ("cloud storage sites") | Same violation + flood-wait bans | Fully compliant |
| **Blast Radius on Ban** | Total irreversible data loss for all users | Total irreversible data loss | Durable (`99.999999999%` class) |
| **Cost at MVP (0–10 GB)** | $0 (until banned) | VPS cost ($5–15/mo) + ban risk | **$0 / month** |

**Non-obvious implication:** Even if you accept the ToS risk and self-host a Local Bot API server to bypass the 20 MB download cap, *you now have to pay for the server and bandwidth to stream videos from Telegram to phones*—which destroys the entire "free storage" premise while keeping 100% of the ban risk.

### 1.3 Assumptions & Conditions That Would Change This Verdict
- **Assumptions made:**
  1. Target users expect to play trip videos (1080p/4K, >20 MB) *inside the app* without leaving to Telegram.
  2. This app is intended for public/semi-public distribution (Play Store / App Store), not a private 2-person hack.
  3. Users value not losing trip memories.
- **What would change the verdict:** If the product pivots back to a *single-user personal CLI/backup tool* distributed outside app stores where users bring their own bot token and never expect in-app video streaming (i.e., ValtSky v2.0), Telegram becomes acceptable again.

---

## 2.0 DOMAIN MODEL & CANONICAL GLOSSARY

### 2.1 Bounded Contexts
1. **Archive Context (Core):** `Folder`, `MediaItem`, `Banner`.
2. **Collaboration Context:** `Member`, `InviteToken`, `Role`.
3. **Storage & Delivery Context:** `BlobObject`, `UploadSession`, `Variant` (thumbnail/preview/original).
4. **Trust & Safety Context:** `ModerationReport`, `UserBlock`, `AuditEvent`.

### 2.2 Entity Definitions (`GLOSSARY`)
Avoid overloaded terms like "album", "project", "space", or "file" in code and specs. Use these canonical terms:

- **Folder:** A named, collaborative container representing one trip or event. Owns exactly one `title`, optional `description`, optional `banner_media_id` (or external cover), date range, and `owner_id`.
- **MediaItem:** A single photo or video entry inside a `Folder`. Carries creator identity, optional caption/context note, capture timestamp, optional GPS coordinates, dimensions, duration (for video), and pointers to `BlobObject` variants.
- **BlobObject:** An immutable binary stored in object storage (`original`, `thumb_sm`, `preview_md`, or `video_poster`). Identified by storage key + SHA-256 checksum.
- **Contributor:** A `Member` with `role ∈ {owner, editor, viewer}` attached to a `Folder`.
- **InviteToken:** A revocable, time-bounded, role-scoped token (e.g., `role=editor`, `expires_at`, `max_uses`) enabling frictionless folder joining.
- **UploadSession:** Tracks a client-side media upload from local selection through multipart/presigned upload to final server commit.
- **ModerationReport:** A user-filed flag against a `MediaItem`, `Folder`, or `Member`, required for App Store Guideline 1.2 compliance.

### 2.3 Entity-Relationship Diagram

```mermaid
erDiagram
    USER ||--o{ FOLDER : owns
    USER ||--o{ FOLDER_MEMBER : joins
    FOLDER ||--o{ FOLDER_MEMBER : has
    FOLDER ||--o{ INVITE_TOKEN : issues
    FOLDER ||--o{ MEDIA_ITEM : contains
    USER ||--o{ MEDIA_ITEM : uploads
    MEDIA_ITEM ||--o{ MEDIA_VARIANT : stores
    USER ||--o{ USER_BLOCK : creates
    MEDIA_ITEM ||--o{ MODERATION_REPORT : flagged_by
```

---

## 3.0 REQUIREMENTS SPECIFICATION

### 3.1 Functional Requirements
| ID | Requirement | Priority |
|---|---|---|
| `FR-01` | Users can authenticate via Google OAuth (and Apple Sign-In on iOS — mandatory if third-party login exists). | P0 |
| `FR-02` | Users can create, edit, and delete a `Folder` with `title`, `description`, and cover `banner`. | P0 |
| `FR-03` | Contributors can upload multiple photos and videos in one batch with optional per-item caption/context. | P0 |
| `FR-04` | Users can view photos (pinch-to-zoom, swipe gallery) and play videos **inside the app** with adaptive caching. | P0 |
| `FR-05` | Users can delete their own `MediaItem`; Folder `owner` can delete any `MediaItem` in that folder. | P0 |
| `FR-06` | Folder `owner` can generate a revocable `InviteToken` link/QR code with role (`editor` or `viewer`) and expiry. | P0 |
| `FR-07` | Uploads survive poor cellular connectivity: local queue, background retry, progress bar, resume/abort. | P1 |
| `FR-08` | Original-quality download/export back to device camera roll (bit-for-bit option). | P1 |
| `FR-09` | Per-folder timeline grouping (by capture date) and filter by contributor / media type. | P1 |
| `FR-10` | Duplicate detection via client-computed SHA-256 within a folder before uploading bytes. | P2 |
| `FR-11` | Guest read-only web viewer for an `InviteToken` (no app install required to view). | P2 |
| `FR-12` | Automated folder storage quota enforcement & optional soft-delete trash (30-day recovery). | P1 |

### 3.2 Non-Functional Requirements
| ID | Metric | Target |
|---|---|---|
| `NFR-01` | Thumbnail grid scroll frame rate | ≥ 60 FPS on mid-range Android (e.g., Snapdragon 7-series) |
| `NFR-02` | First thumbnail paint (cached) | < 100 ms |
| `NFR-03` | Upload durability | Zero silent data loss; failed uploads stay in local retry queue |
| `NFR-04` | Media privacy | Private bucket; all reads/writes via short-lived presigned URLs (≤ 15 min TTL) |
| `NFR-05` | Idempotency | Retried commit request with same `client_upload_id` never creates duplicate `MediaItem` rows |
| `NFR-06` | Video start-up latency (TTFF) | < 1.5 s on 4G via byte-range streaming + `video_poster` placeholder |
| `NFR-07` | Local storage footprint | App disk cache bounded (default 500 MB LRU) |
| `NFR-08` | Free-tier cold start | Zero auto-pause surprises in production (note: Supabase free tier pauses after 7 days idle) |

### 3.3 Store Policy & Compliance Gates (Apple Guideline 1.2)
Because any user can upload photos/videos visible to other users, Apple classifies **Travel** as **User-Generated Content (UGC)**. Submission will be **rejected** without all four controls visibly accessible:
1. **Content Filtering:** Automated pre/post-upload moderation hook (or explicit private-invite gating + automated scan queue) + EULA with zero-tolerance policy on signup.
2. **Report Mechanism:** One-tap `Report` action on every `MediaItem` and `Folder` (in `...` menu, max 2 taps).
3. **Block User Mechanism:** Instant `Block Contributor` action that hides all content from the blocked user client-side immediately and server-side via `user_blocks` table.
4. **Published Contact Information:** Visible support/safety email in Settings + App Store metadata, plus an active demo account for App Review.
5. **Sign in with Apple:** Mandatory on iOS if offering Google OAuth.

---

## 4.0 FIELD INTELLIGENCE & COMPETITIVE ANALYSIS

### 4.1 Reddit Community Findings (Synthesized Pain Points)
Across `r/googlephotos`, `r/travel`, `r/degoogle`, `r/selfhosted`, `r/immich`, `r/enteio`, and `r/DataHoarder`:
- **Google Photos storage friction:** When friends contribute to a shared album, saved/uploaded items eat into *personal* Google quotas, confusing non-technical travelers.
- **Account wall friction:** Requiring casual trip acquaintances to sign in before viewing or dropping 10 photos kills adoption.
- **Chronological chaos:** Shared albums flatten context—no editorial cover/banner, no trip narrative, no clear grouping of "why this photo matters."
- **Ente Photos praise:** Best-in-class E2EE privacy and collaborative link-based photo dumping. Trade-off: client-side encryption prevents plain browsable files and ties ML speed to phone hardware.
- **Immich praise:** Lightning-fast UI, map view, plain filesystem storage. Trade-off: self-hosting burden (NAS/server), not designed as a casual zero-setup multi-user consumer app.
- **Telegram storage consensus:** Universally regarded on `r/DataHoarder` and `r/developersIndia` as a "fun weekend hack, disastrous for primary storage" due to silent ban risk, `HTTP 429` throttling, lack of E2EE in channels, and zero native file-system semantics.

### 4.2 Prior Art Comparison Matrix
| Product | In-App Viewing | Multi-User Folders | Context / Banner | Zero Account Friction | Egress / Cost Model | Weakness Travel Exploits |
|---|---|---|---|---|---|---|
| **Google Photos** | Excellent | Good | Weak | Weak (Google acct) | Counts against quota | Flat UI; quota anxiety |
| **Google Drive** | Mediocre (video slow) | Good | None | Weak | Paid after 15 GB | Looks like work spreadsheets |
| **Ente Photos** | Good | Good | Weak | Good (link dump) | Paid subscription | E2EE complicates video preview/cost |
| **Immich** | Excellent | Moderate | Weak | Web view only | Self-hosted HW | Requires running a server |
| **ValtSky v2.0** | **None (Telegram)** | Single-user | None | N/A | Telegram Bot API | No in-app gallery; ToS risk |
| **Travel (Target)** | **Excellent** | **First-class** | **Core primitive** | **Tokenized invite** | **R2/B2 zero-egress** | Editorial trip archive UX |

### 4.3 Continuity Note: ValtSky vs. Vault Sky vs. Travel
- **ValtSky v2.0 (Shipped):** Single-user backup script/app via Telegram Bot API. Keep separate; never claim Telegram Bot API as production backend for Travel.
- **Vault Sky (Nov 17, 2026 plan):** Unbuilt multi-user photo-sharing plan (Supabase + R2, 3–7 member rooms, deletion timer). **Travel** supersedes or inherits Vault Sky's core stack while relaxing the "ephemeral time capsule" constraint into persistent editorial folders.

---

## 5.0 ARCHITECTURE TRADE STUDIES

### 5.1 Storage Subsystem Decision
| Option | Storage $/GB/mo | Egress $/GB | Free Tier | Best Fit | Verdict |
|---|---|---|---|---|---|
| **Telegram Bot API** | $0 | $0 (capped 20 MB!) | N/A | Personal hack | **REJECT** (ToS + 20 MB cap + ban risk) |
| **Cloudflare R2** | $0.015 (`$0.0185` Jan 2027*) | **$0.00** | **10 GB/mo** | Direct mobile uploads & heavy reads | **PRIMARY PICK** |
| **Backblaze B2 + CF CDN** | **$0.00695** | $0 via CF Alliance (3x direct) | **10 GB/mo** | Archival scale (>2 TB) | **BACKUP / TIER-2 PICK** |
| **Supabase Storage** | Included in tier | 5 GB free (then billed) | 1 GB (50 MB/file) | Avatars only | **REJECT** for trip videos |

*\*Note: Cloudflare R2 Standard is scheduled to move from `$0.015` to `$0.0185/GB/mo` for new subscriptions starting January 2027. Keep object operations behind a single `StorageAdapter` seam so migrating to Backblaze B2 at >2 TB is a config swap, not a rewrite.*

### 5.2 Control Plane: Auth, Metadata & Realtime
| Option | Pros | Cons | Verdict |
|---|---|---|---|
| **Supabase (Postgres + Auth + Edge Functions)** | SQL relational integrity (RLS for shared folders), Realtime updates, 50K MAU free, matches existing skills (Vault Sky/Arbiter) | Free tier pauses after 7 days idle; Pro is $25/mo | **PRIMARY PICK** |
| **Firebase (Firestore + Auth)** | No inactivity pause on Spark; great Flutter SDK | NoSQL sucks for relational permissions/joins; egress cost surprises | Reject |
| **Custom Go/FastAPI + Postgres** | Zero vendor lock-in | High ops overhead for solo builder; YAGNI | Reject for MVP |

### 5.3 Mobile Client Runtime & Core Packages (LOCKED)
- **Framework:** **Flutter (Dart + Impeller)** (`DECISION.md` `D2`, `ADR-005`)
- **Offline DB & Sync State:** **Drift** (SQLite) + **server UTC timestamps** (`Last-Write-Wins` via Postgres triggers) + field-level ownership. *PowerSync deferred for MVP.*
- **Background Resumable Uploads:** **`background_downloader`** (native iOS `URLSession` + Android `WorkManager`) using **R2 Multipart (8–10 MB chunks, ≥5 MiB part minimum)**.
- **On-Device Compression:** **`v_video_compressor`** (hardware-accelerated **Media3 Transformer** on Android + **AVFoundation** on iOS; target **4–6 Mbps @ 1080p**; zero FFmpeg bloat).
- **Caching:** `cached_network_image` / 500 MB LRU cap + BlurHash instant placeholders.

### 5.4 Thumbnail & Video Delivery Pipeline (Critical Design Choice)
Never load original 12 MB photos or 200 MB videos into a 3-column grid.
- **Client-side variant generation (MVP / zero server compute cost):**
  - Before uploading a photo, the phone generates:
    1. `thumb_sm` (400 px WebP, ~25–40 KB) + 20-byte `BlurHash`/`ThumbHash` string.
    2. `preview_md` (1440 px WebP/JPEG, ~200–350 KB) for full-screen swipe viewing.
    3. `original` (untouched bytes, uploaded optionally or always depending on user toggle: *Data Saver* vs *Original*).
  - Before uploading a video, the phone extracts:
    1. `video_poster` (480 px WebP keyframe) + `duration_ms` + `width/height`.
    2. `original` MP4/MOV uploaded directly to R2 via multipart presigned URLs.
- **Why this beats server transcoding for MVP:** $0 transcoding bill, zero worker queue to maintain, instant grid previews on weak hotel Wi-Fi.

---

## 6.0 SYSTEM ARCHITECTURE & DEEP MODULES

### 6.1 High-Level Architecture Diagram

```mermaid
flowchart LR
    subgraph Client["Mobile App (Android / iOS)"]
        UI["UI Layer (Folders / Grid / Viewer)"]
        OQ["Upload Queue (SQLite)"]
        MC["Media Cache (LRU 500MB)"]
        TP["Local Thumb & Hash Gen"]
    end

    subgraph Control["Supabase Control Plane"]
        AUTH["Auth (Google / Apple)"]
        DB["Postgres + RLS"]
        EF["Edge Functions (Signer / Invites / Reports)"]
        RT["Realtime Channel"]
    end

    subgraph Data["Cloudflare R2 (Private Bucket)"]
        OBJ["Objects: original / preview_md / thumb_sm"]
    end

    UI --> AUTH
    UI --> DB
    UI <--> RT
    UI --> MC
    UI --> OQ
    OQ --> TP
    OQ -->|"1. Request presigned PUT"| EF
    OQ -->|"2. Direct upload (bytes bypass server)"| OBJ
    OQ -->|"3. Commit metadata + SHA-256"| DB
    MC -->|"Signed GET (15m TTL)"| OBJ
    EF -->|"S3 SigV4 sign"| OBJ
```

**Key architectural property:** **Binary media bytes never flow through Supabase Edge Functions or database.** Only small JSON metadata and presigned URLs touch the control plane.

### 6.2 Deep Module Inventory & Seams
Following `codebase-design` principles (small interface, deep implementation, real seams only):

| Module | Seam / Location | What It Hides |
|---|---|---|
| `StorageAdapter` | Edge Function (`_shared/storage.ts`) | S3 SigV4 presigning, multipart init/complete/abort, bucket key layout, future R2→B2 swap |
| `UploadEngine` | Client (`core/upload/`) | SQLite persistence, retry backoff, SHA-256 hashing, thumbnail generation, concurrency cap (2 parallel), Wi-Fi-only guard |
| `MediaCache` | Client (`core/cache/`) | Signed-URL refresh before expiry, LRU eviction (500 MB), BlurHash fallback |
| `FolderRepository` | Client + RLS | Folder CRUD, role checks, blocked-user filtering, paginated cursor feeds |
| `InviteService` | Edge Function | Cryptographic token generation, expiry/max-use check, atomic membership upsert |
| `ModerationGate` | Edge Function + UI | Report submission, user blocking, instant feed suppression |

### 6.3 Canonical Module Interfaces

```typescript
// Seam 1: Edge Function StorageAdapter (allows R2 -> B2 swap with 0 client changes)
interface StorageAdapter {
  signUpload(key: string, contentType: string, sizeBytes: number): Promise<{ url: string; expiresAt: string }>;
  signDownload(key: string, ttlSeconds?: number): Promise<{ url: string; expiresAt: string }>;
  deleteObjects(keys: string[]): Promise<void>;
}

// Seam 2: Client UploadEngine (caller submits files and observes state)
interface UploadEngine {
  enqueue(folderId: string, assets: LocalAsset[], opts?: { caption?: string; originalQuality?: boolean }): Promise<string[]>;
  pause(sessionId: string): Promise<void>;
  resume(sessionId: string): Promise<void>;
  cancel(sessionId: string): Promise<void>;
  watchFolder(folderId: string): Stream<UploadSession[]>;
}
```

---

## 7.0 STATE MACHINES & SEQUENCE FLOWS

### 7.1 Upload Lifecycle State Machine

```mermaid
stateDiagram-v2
    [*] --> QUEUED
    QUEUED --> HASHING : worker picks up
    HASHING --> DUPLICATE_SKIPPED : sha256 exists in folder
    HASHING --> PREPARING : unique in folder
    PREPARING --> SIGNING : thumbs & poster ready
    SIGNING --> UPLOADING : presigned URLs issued
    UPLOADING --> COMMITTING : all variants 200 OK
    UPLOADING --> RETRY_WAIT : network / 5xx error
    RETRY_WAIT --> UPLOADING : backoff elapsed
    COMMITTING --> COMPLETED : DB row inserted (idempotent)
    COMMITTING --> FAILED : quota exceeded / revoked role
    UPLOADING --> CANCELLED : user cancels
    DUPLICATE_SKIPPED --> [*]
    COMPLETED --> [*]
    CANCELLED --> [*]
    FAILED --> QUEUED : manual retry
```

### 7.2 Presigned Direct-Upload Sequence

```mermaid
sequenceDiagram
    participant App as Mobile Client
    participant EF as Supabase Edge Fn
    participant DB as Postgres (RLS)
    participant R2 as Cloudflare R2

    App->>App: Compute SHA-256 + generate thumb_sm + preview_md + BlurHash
    App->>EF: POST /upload/init {folder_id, sha256, mime, sizes, client_upload_id}
    EF->>DB: Verify user is owner/editor + folder quota OK + dedupe check
    EF-->>App: 200 {upload_id, keys, presigned PUT URLs (TTL 15m)}
    par Parallel PUT
        App->>R2: PUT thumb_sm
        App->>R2: PUT preview_md
        App->>R2: PUT original (multipart if >10MB)
    end
    App->>EF: POST /upload/commit {upload_id, client_upload_id, meta, blurhash}
    EF->>DB: Verify HEAD size on R2, insert media_items + media_variants
    DB-->>App: Realtime broadcast -> folder grid updates for all members
```

### 7.3 Multi-User Folder Invite & Role Flow
1. Folder `owner` calls `POST /invites` with `{folder_id, role: "editor" | "viewer", ttl_hours, max_uses}`.
2. Server generates a 128-bit random token, stores **only its SHA-256 hash** in `invite_tokens`, returns plaintext URL `https://<app>/j/<token>` (and QR code).
3. Recipient opens link → app deep-links → prompts sign-in (Google/Apple) → `POST /invites/accept`.
4. Atomic transaction validates `revoked_at IS NULL`, `expires_at > now()`, `uses < max_uses`, increments `uses`, upserts `folder_members`.

---

## 8.0 DATA SCHEMA, OBJECT LAYOUT & SECURITY MODEL

### 8.1 PostgreSQL Schema (Core Tables)

```sql
create table folders (
  id              uuid primary key default gen_random_uuid(),
  owner_id        uuid not null references auth.users(id),
  title           text not null check (char_length(title) between 1 and 80),
  description     text check (char_length(description) <= 500),
  banner_key      text,
  trip_start_date date,
  trip_end_date   date,
  quota_bytes     bigint not null default 5368709120, -- 5 GB default per folder
  used_bytes      bigint not null default 0,
  created_at      timestamptz not null default now(),
  deleted_at      timestamptz
);

create table folder_members (
  folder_id  uuid not null references folders(id) on delete cascade,
  user_id    uuid not null references auth.users(id) on delete cascade,
  role       text not null check (role in ('owner', 'editor', 'viewer')),
  joined_at  timestamptz not null default now(),
  primary key (folder_id, user_id)
);

create table invite_tokens (
  id          uuid primary key default gen_random_uuid(),
  folder_id   uuid not null references folders(id) on delete cascade,
  token_hash  text not null unique,
  role        text not null check (role in ('editor', 'viewer')),
  max_uses    int not null default 20,
  uses_count  int not null default 0,
  expires_at  timestamptz not null,
  revoked_at  timestamptz,
  created_by  uuid not null references auth.users(id)
);

create table media_items (
  id               uuid primary key default gen_random_uuid(),
  folder_id        uuid not null references folders(id) on delete cascade,
  uploader_id      uuid not null references auth.users(id),
  client_upload_id uuid not null,
  media_type       text not null check (media_type in ('photo', 'video')),
  caption          text check (char_length(caption) <= 300),
  sha256           text not null,
  blurhash         text,
  width            int,
  height           int,
  duration_ms      int,
  captured_at      timestamptz,
  size_bytes       bigint not null check (size_bytes > 0),
  created_at       timestamptz not null default now(),
  deleted_at       timestamptz,
  unique (folder_id, client_upload_id),
  unique (folder_id, sha256)
);

create table media_variants (
  media_id     uuid not null references media_items(id) on delete cascade,
  variant      text not null check (variant in ('original', 'preview_md', 'thumb_sm', 'video_poster')),
  object_key   text not null unique,
  content_type text not null,
  size_bytes   bigint not null,
  primary key (media_id, variant)
);

create table user_blocks (
  blocker_id uuid not null references auth.users(id) on delete cascade,
  blocked_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id)
);

create table moderation_reports (
  id          uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references auth.users(id),
  media_id    uuid references media_items(id) on delete set null,
  folder_id   uuid references folders(id) on delete set null,
  reason      text not null check (reason in ('explicit', 'harassment', 'copyright', 'spam', 'other')),
  notes       text,
  status      text not null default 'open' check (status in ('open', 'reviewed', 'actioned', 'dismissed')),
  created_at  timestamptz not null default now()
);

create index idx_media_folder_created on media_items (folder_id, created_at desc) where deleted_at is null;
```

### 8.2 Object Storage Key Hierarchy
```text
folders/{folder_id}/banners/{uuid}.webp
folders/{folder_id}/media/{media_id}/thumb_sm.webp
folders/{folder_id}/media/{media_id}/preview_md.webp
folders/{folder_id}/media/{media_id}/video_poster.webp
folders/{folder_id}/media/{media_id}/original.{ext}
```
No user-supplied filenames are ever used in object keys (prevents path traversal and MIME confusion).

### 8.3 Row-Level Security & Signed URL Rules
- **RLS enabled on every table.** Default deny.
- `folders`: readable only if `exists (select 1 from folder_members where folder_id = id and user_id = auth.uid())`.
- `media_items`: readable by folder members **excluding** `uploader_id` present in `user_blocks` for `auth.uid()`.
- `media_items` delete: allowed only if `uploader_id = auth.uid()` OR caller is `folder_members.role = 'owner'`.
- **Signed URLs:** Never expose permanent public R2 bucket URLs. `thumb_sm` / `preview_md` / `original` signed URLs expire in 15 minutes (`Cache-Control: private, max-age=600`).

### 8.4 Threat Model & Abuse Controls
| Threat | Mitigation |
|---|---|
| Storage exhaustion / griefing | Enforce `folders.quota_bytes` + per-file max size (e.g., 250 MB video MVP) + check actual `Content-Length` via R2 `HEAD` on commit |
| Orphaned R2 objects (client uploads, never commits) | R2 Lifecycle Rule on staging prefix OR nightly sweep deleting objects with no `media_variants` row older than 24 h |
| Leaked invite link | Tokens stored hashed; one-tap revoke; `max_uses` + expiry enforced |
| EXIF GPS privacy leak | Strip GPS EXIF before generating `thumb_sm`/`preview_md`; store optional coarse location only with user opt-in |
| Unwanted explicit content (App Store risk) | EULA + Report + Block + Owner kick + automated moderation webhook ready |

---

## 9.0 UNIT ECONOMICS & COST ENVELOPE

### 9.1 Current Verified Provider Quotas & Pricing
- **Cloudflare R2:** 10 GB/mo free, 1M Class A ops/mo free, 100M Class B ops/mo free, **$0 egress forever**. Beyond free: `$0.015/GB/mo` (`$0.0185/GB/mo` for new subs starting Jan 2027).
- **Backblaze B2 (via Cloudflare CDN):** 10 GB free, **$0.00695/GB/mo**, $0 egress via Cloudflare Bandwidth Alliance.
- **Supabase:** Free tier = 500 MB DB, 50K MAU, 5 GB egress, **pauses after 7 days idle**. Pro = `$25/mo` (removes pause, adds daily backups + 8 GB DB).

### 9.2 Scaling Cost Table (Estimate)
*Assumption: Average trip folder = 1.5 GB (mixed photos + short 1080p videos).*

| Active Trips | Total Storage | Supabase Tier | R2 Monthly Cost (2027 rate) | B2 Monthly Cost | Total Est. / mo |
|---|---|---|---|---|---|
| **5 trips (MVP)** | 7.5 GB | Free (`$0`)* | **$0.00** (in free tier) | $0.00 | **$0.00** |
| **50 trips** | 75 GB | Pro (`$25`) | `$1.20` | `$0.45` | **~$26.20** |
| **500 trips** | 750 GB | Pro (`$25`) | `$13.69` | `$5.14` | **~$38.69** |
| **5,000 trips** | 7.5 TB | Pro + compute (`~$60`) | `$138.57` | `$52.06` | **~$112–$199** |

*\*Before public launch, upgrade Supabase to Pro ($25/mo) so the database never pauses during low-traffic weeks.*

---

## 10.0 UX & VISUAL DIRECTION ("ANTI-DRIVE")

### 10.1 Core Screen Tree
Avoid the sterile Google Drive folder list. Treat each folder as a **tactile travel dossier**:
```text
App Shell
├── Home (Editorial Trip Covers: full-bleed banner, title, date range, contributor avatars, item count)
├── Folder Detail
│   ├── Parallax Banner Header (title, description, contributor pills, Share/Invite QR, Upload FAB)
│   ├── Filter Strip (All | Photos | Videos | By Contributor)
│   └── Chronological Media Grid (3-column tight gap, BlurHash instant fade-in, video duration badge)
├── Media Viewer (Immersive dark canvas)
│   ├── Pinch-to-Zoom Photo / Streaming Video Player
│   ├── Context Drawer (caption, contributor, date, save original, delete, Report/Block)
│   └── Swipe Next/Prev (preloads adjacent preview_md)
├── Upload Sheet (Multi-select gallery picker, optional caption, Data Saver vs Original toggle)
├── Upload Queue Modal (Live progress, retry failed, Wi-Fi-only switch)
└── Settings (Account, Cache usage & clear, Blocked users, Support email, Terms/Privacy)
```

### 10.2 Design Tokens, Typography & Motion Rules
- **Tone:** Warm archival editorial (dark charcoal viewer `#0C0C0E`, off-white canvas `#F7F5F2` in light mode / `#111113` in dark mode). No generic neon gradients or cluttered SaaS blue.
- **Typography:** High-legibility sans for UI (`Inter` / system SF/Roboto) + crisp tabular numerals (`font-variant-numeric: tabular-nums`) for counts, dates, and video durations.
- **Spacing & Radius:** 4 pt grid, 2 pt inner photo grid gap, 16 pt outer margin, 16 pt card radius on folder covers (optical nesting: inner pills 8 pt).
- **Motion:** Hero transition from grid thumbnail → full-screen viewer (220 ms ease-out); subtle parallax collapse on folder banner (respect `prefers-reduced-motion`).
- **Accessibility:** Minimum 44×44 pt tap targets, VoiceOver/TalkBack labels on icons (`Report`, `Share Invite`, `Upload`), contrast ≥ 4.5:1 on banner scrim text.

---

## 11.0 FAILURE MODE & EFFECTS ANALYSIS (FMEA)

| ID | Failure Mode | Effect | Severity | Detection | Mitigation |
|---|---|---|---|---|---|
| `FM-01` | App killed mid-upload | Partial transfer, user loses track | High | SQLite `UPLOADING` state on cold start | Auto-resume or reset to `QUEUED` on launch |
| `FM-02` | Orphaned objects in R2 | Silent storage cost leak | Medium | Weekly bucket size vs `sum(media_variants.size_bytes)` | 24 h cleanup job comparing R2 keys vs Postgres |
| `FM-03` | Signed URL expires while scrolling | Broken images / playback error | Medium | HTTP `403` from R2 | Transparent batch re-sign interceptor (refresh once, retry) |
| `FM-04` | Supabase Free pauses after 7 days | Total app outage | Critical | Uptime ping / user report | Upgrade to Pro before public users arrive |
| `FM-05` | Contributor uploads abusive content | Apple/Google store takedown | Critical | `moderation_reports` table | Instant block + owner delete + 24 h review SLA |
| `FM-06` | Duplicate upload on flaky retry | Double quota burn & cluttered grid | Low | `unique(folder_id, sha256)` + `client_upload_id` | Idempotent commit returns existing row |

---

## 12.0 PHASED IMPLEMENTATION ROADMAP (PONYTAIL MVP)

### 12.1 Phase Gates
- **Phase 0 — Design Lock (Current):** Lock open decisions in §13.0. Initialize repo, `GLOSSARY.md`, Supabase schema migration, and R2 bucket with CORS + private policy.
- **Phase 1 — Vertical Slice (Single-User):** Auth (Google + Apple), Folder CRUD with banner, multi-photo/video upload via presigned PUT, in-app grid + swipe viewer + video playback, delete. *Gate: real photo & 50 MB video upload/play end-to-end on physical phone.*
- **Phase 2 — Multi-User & Resilience:** `InviteToken` deep link/QR, `editor`/`viewer` permissions, Realtime grid updates, offline SQLite upload retry queue, SHA-256 deduplication. *Gate: two devices upload simultaneously to one folder and see each other's items live.*
- **Phase 3 — Store Readiness & Hardening:** Guideline 1.2 UI (`Report`, `Block`, EULA, support email), orphan cleanup cron, quota enforcement, LRU cache cap, physical device perf check (60 FPS grid). *Gate: TestFlight + Play Internal Testing pass.*

### 12.2 Explicitly Out of Scope (YAGNI Cuts for MVP)
Do **not** build any of these in Phases 0–3:
- AI face recognition or semantic photo search
- Server-side HLS video transcoding pipeline
- Nested subfolders (keep flat `Folder -> MediaItem`)
- E2EE (breaks instant web guest links and increases complexity 5×)
- Live comments, likes, or social feed
- Telegram fallback backend

---

## 13.0 OPEN DECISIONS & OWNER SIGN-OFF

Before writing Phase 1 code, decide these four items:

| # | Decision | Options | Recommendation |
|---|---|---|---|
| **D1** | **Storage backend** | (a) Cloudflare R2 / (b) Backblaze B2 + CF / (c) Telegram | **(a) Cloudflare R2** (accept `$0.0185/GB` post-10 GB in 2027) |
| **D2** | **Mobile framework** | (a) Flutter / (b) React Native (Expo) | **(a) Flutter** (reuses your Megit/ValtSky experience) |
| **D3** | **Video size & quality policy** | (a) Original untouched (max 250 MB MVP) / (b) Client-compressed 1080p default | **(a) Original untouched + 250 MB cap** (matches lossless ValtSky ethos) |
| **D4** | **Relationship to Vault Sky** | (a) Replace Vault Sky / (b) Separate product | **(a) Supersede Vault Sky** (same stack, cleaner scope) |
