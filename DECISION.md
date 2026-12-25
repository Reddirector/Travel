# DECISION.md — Problem Statements & Architecture Decisions

**Project:** `Travel` (working codename)  
**Source Guidebook:** [SYSTEM_DESIGN_GUIDEBOOK.md](SYSTEM_DESIGN_GUIDEBOOK.md)  
**Updated:** 2026-12-25  
**Status legend:** `PROPOSED` (awaiting owner sign-off) · `ACCEPTED` · `REJECTED` · `SUPERSEDED`

---

## 1. Problem Statements

| ID | Problem Statement | Why Naive Builds Fail |
|---|---|---|
| `PS-01` | People capture lots of travel photos and videos that vanish inside unstructured camera rolls with no narrative context. | Raw galleries sort only by timestamp; no folder banner, title, or trip description anchors the memory. |
| `PS-02` | Sharing trip albums across multiple people hits quota anxiety (Google Photos eats contributor storage), login friction, and flat UI (Google Drive looks like spreadsheets). | Solutions optimize for solo backup or file sync rather than collaborative, editorial trip folders. |
| `PS-03` | ValtSky's Telegram-backup model cannot support in-app photo/video viewing or multi-user collaborative folders reliably. | Public Telegram Bot API caps `getFile` downloads at 20 MB, lacks HTTP byte-range video streaming, violates Bot Developer ToS ("cloud storage sites"), and risks total data loss on ban. |
| `PS-04` | Mobile uploads fail silently on spotty travel networks, while loading raw media in grids causes OOM crashes and janky scrolling. | Without local retry queues, idempotent commits, and on-device thumbnail/BlurHash generation, mobile media apps feel broken in real travel conditions. |
| `PS-05` | Multi-user media apps face App Store Guideline 1.2 rejection and storage-cost abuse if shipped without moderation and quota controls. | Private URLs leak if buckets are public; aborted uploads orphan billable blobs; UGC apps without Report/Block are rejected on iOS. |

---

## 2. Decision Log

### ADR-001: Reject Telegram as Storage Backend; Use Private Object Storage (`StorageAdapter` Seam)
- **Status:** `ACCEPTED` (Owner finalized 2026-12-25; replaces ValtSky's backend ideology for this app and aligns with Nov 17 Vault Sky plan)
- **Decision:** Store all media in **Cloudflare R2** (private bucket, **10 GB/mo shared per account**, $0 egress forever) behind a single Edge Function `StorageAdapter` interface so storage can swap to **Backblaze B2 + Cloudflare CDN** at >2 TB with zero client changes.
- **Telegram Failure Modes (Why Telegram Is Rejected):**

| Failure Mode | Technical / Policy Reality | Impact on Travel |
|---|---|---|
| **Account / Bot Bans** | Telegram Bot Developer ToS explicitly bans using bots for "cloud storage sites." Anti-abuse heuristics flag bulk automated uploads/downloads. | Single ban = **total, irreversible loss** of every user's trip photos and videos with zero support recourse. |
| **Hard File-Size Caps** | Public Bot API caps uploads at **50 MB** and `getFile` downloads at **20 MB** (even if the file in chat is larger). | Most 1080p/4K trip videos cannot even be downloaded back into the app. |
| **No In-App Video Streaming** | Telegram does not expose direct HTTP `206 Partial Content` byte-range URLs for bot files. | Videos stall or must be fully downloaded first; Local Bot API workaround forces *you* to pay VPS + egress bandwidth to proxy every stream. |
| **Rate Limiting (`HTTP 429`)** | Aggressive anti-spam flood waits throttle bulk uploads and reads inside one channel. | Batch trip uploads of 50–200 items stall for minutes or hours. |
| **No File-System Semantics** | Telegram only returns opaque `file_id`s; no folders, quotas, or checksums. | Requires a full external DB index anyway, with zero durability SLA. |
| **No E2EE in Channels** | Regular groups/channels are encrypted only server-side (not E2EE). | Telegram servers can scan/purge flagged content unilaterally. |

- **Storage Economics Reality Check (No Free Infinite Storage Exists):**
  - Provider free tiers are **per developer account**, not per app user (10 users share 10 GB on R2, *not* 100 GB).
  - **Cloudflare R2:** 10 GB/mo free, then `$0.015/GB/mo` (`$0.0185/GB/mo` for new subs starting Jan 2027 ≈ ₹1.6/GB/mo), `$0` egress.
  - **Backblaze B2 + Cloudflare CDN:** 10 GB free, then `$0.00695/GB/mo` (~₹0.6/GB/mo), `$0` egress via Cloudflare Bandwidth Alliance.
  - **Supabase Storage:** 1 GB free (50 MB max/file), 5 GB egress — suitable only for avatars.
  - **Only zero-bill way to give each user "10–15 GB free":** **BYOS (Bring Your Own Storage)** — e.g. connecting each user's own Google Drive (15 GB free per user) or personal R2 bucket via OAuth. Trade-off: each user now manages their own quota and Drive permission prompts.
- **Rejected:**
  - *Telegram Bot API (Public)* and *Telegram Local Bot API / TDLib* (same ToS/ban risk + VPS proxy cost).
  - *Supabase Storage* for trip media (50 MB cap + egress limits).
  - *IPFS / multi-account free-tier juggling* (pinning costs, API bans, fragile reliability).

### ADR-002: Use Supabase as Control Plane (Auth, Postgres + RLS, Realtime, Edge Functions)
- **Status:** `PROPOSED`
- **Decision:** Keep binary bytes off the control plane. Use Supabase solely for Google/Apple Auth, relational metadata (`folders`, `folder_members`, `media_items`, `invite_tokens`, `user_blocks`, `moderation_reports`), RLS enforcement, Realtime updates, and presigned URL issuing.
- **Rejected:**
  - *Firebase Firestore:* NoSQL makes relational folder membership, role checks, and blocked-user exclusion awkward; egress pricing surprises.
  - *Custom backend server (Go/FastAPI + Postgres):* Unnecessary ops burden for an MVP.
- **Caveat:** Supabase Free pauses after 7 days of inactivity. Upgrade to Pro (`$25/mo`) before inviting public users.

### ADR-003: Client-Side Media Variant Generation (Zero Server Transcoding for MVP)
- **Status:** `PROPOSED`
- **Decision:** On the phone, before uploading: generate `thumb_sm` (400 px WebP), `preview_md` (1440 px WebP/JPEG), 20-byte `BlurHash`, and for videos a `video_poster` keyframe. Upload directly to R2 via short-lived presigned PUT URLs (≤15 min TTL).
- **Why:** $0 server compute, zero worker queues, instant grid loads on weak hotel Wi-Fi.
- **Trade-off:** Slightly higher client CPU during upload; acceptable with a 2-upload concurrency cap.

### ADR-004: Defer End-to-End Encryption (E2EE) in MVP
- **Status:** `PROPOSED`
- **Decision:** Rely on TLS in transit, private R2 bucket, Postgres RLS, and 15-minute signed URLs. Do **not** build client-side E2EE for Phases 0–3.
- **Why:** E2EE complicates video range streaming, prevents zero-install web guest previews, and adds heavy key-recovery complexity (same trade-off noted in Reddit Ente vs. Immich analyses).
- **Reversal trigger:** If users explicitly demand zero-knowledge privacy over share-link convenience.

### ADR-005: Mobile Framework Selection
- **Status:** `ACCEPTED` (Owner finalized 2026-12-25)
- **Decision:** **Flutter (Dart + Impeller)** — single rendering engine with deterministic 60–120 FPS gallery scrolling across Android and iOS.
- **Rejected:** React Native (Expo) — strong `expo-image` caching + EAS OTA updates, but adds a separate mobile toolchain.

### ADR-006: Video Quality, On-Device Compression & Per-Folder / Per-Owner Quotas
- **Status:** `ACCEPTED` (Owner finalized 2026-12-25)
- **Decision:** Apply **on-device compression** (photos to WebP/JPEG variants; videos compressed to 1080p before upload) and enforce deterministic server-side quotas to prevent folder-spam abuse and stay within Cloudflare R2's 10 GB/mo free tier:
  - **1 GB max per folder** (prevents individual contributors getting trapped under admin-only deletion `ADR-010`).
  - **Max 3 active folders per free `owner_id`**.
  - **2 GB total cap per free `owner_id`** across all owned folders.
  - **Daily rate limit** on `/upload/init` (e.g., 100 photos / 10 videos per user per day).
  - **Global R2 circuit breaker:** alert at **8 GB**, pause new free uploads at **9.5 GB** until upgraded or covered by ad revenue (`ADR-011`).

### ADR-007: Relationship to Vault Sky
- **Status:** `ACCEPTED` (Owner finalized 2026-12-25)
- **Decision:** **Separate product.** `Travel` does **not** replace or supersede `ValtSky` or `Vault Sky`; keep repos, specs, and branding independent.

### ADR-008: Minimal MVP Boundaries (YAGNI Cuts)
- **Status:** `PROPOSED`
- **Explicitly excluded from Phases 0–3:** AI face recognition/semantic search, server-side HLS transcoding, nested subfolders, comments/likes/social feed, Telegram fallback backend, phone-number `@tag` handles & friend graph.

### ADR-009: Link-Only Invites for MVP (Defer `@tag` Handles & Friend Graph)
- **Status:** `ACCEPTED` (Owner decision, 2026-12-25)
- **Decision:** Folder `owner` (admin) invites contributors **only via invite link** in MVP. Defer Instagram-style unique `@tag` handles (bound to mobile numbers) and a friends list.
- **Fact check:** Supabase Postgres Free (500 MB) *can* easily hold millions of text rows for `@tag` handles and friendships — storage isn't the blocker. The real win of deferring it is avoiding SMS OTP costs, phone-number privacy exposure, and extra UI/graph complexity during MVP.

### ADR-010: Admin-Only Deletion + Contributor Deletion Requests
- **Status:** `ACCEPTED — COMPLIANCE RISK FLAGGED` (Owner decision, 2026-12-25)
- **Decision:** Only the folder `owner` (admin) can delete any `MediaItem` from a folder. Contributors can only upload and submit a `DeletionRequest` (`pending` → `approved` or `ignored` by admin), with an upfront upload agreement disclosing this policy.
- **Compliance warning (must resolve before store launch):**
  1. **Apple Guideline 5.1.1(v):** Apps supporting account creation *must* let users delete their account and associated personal data inside the app. A "no delete without admin approval" waiver does **not** override Apple's account-deletion rule or statutory privacy laws (GDPR / India DPDP Act 2023).
  2. **Mitigation option before launch:** Keep admin-only deletion for *routine folder moderation*, while giving uploaders a separate "Remove from app / Delete account" escape hatch or automatic legal takedown path for non-consensual/personal imagery.

### ADR-011: Short Ad Integration for Cost Recovery (Non-Blocking Placements)
- **Status:** `ACCEPTED` (Owner decision, 2026-12-25; deferred to Phase 3 — Store Readiness)
- **Decision:** Integrate lightweight ads (e.g., Google AdMob) at natural, non-destructive pause points (e.g., after batch upload completes or between folder switches) to help offset Cloudflare R2 and Supabase costs while keeping the app free to use.
- **Guardrails:**
  - Never trigger interstitial ads during active upload commits, inside the `Report`/`Block` moderation flow, or mid-video playback.
  - Include required privacy consent disclosures (ATT prompt on iOS, Google UMP consent in EEA/applicable regions) and Data Safety declarations.
  - **Economics caveat:** Low early-stage traffic / India eCPM (~₹40–₹120 per 1,000 interstitial impressions) offsets variable R2 costs per user, not fixed Supabase Pro (`$25/mo`) bills at launch.

---

## 3. Open Decision Sign-Off Checklist

| ID | Decision | Owner Choice | Date |
|---|---|---|---|
| `D1` | Confirm Cloudflare R2 (drop Telegram permanently) | `ACCEPTED` | 2026-12-25 |
| `D2` | Confirm Flutter (Dart + Impeller) | `ACCEPTED` | 2026-12-25 |
| `D3` | Confirm on-device compression + tight per-user quota | `ACCEPTED` | 2026-12-25 |
| `D4` | Keep Travel completely separate from ValtSky / Vault Sky | `ACCEPTED` | 2026-12-25 |
| `D5` | Invite mechanism: link-only MVP (`ADR-009`) | `ACCEPTED` | 2026-12-25 |
| `D6` | Deletion policy: admin-only + requests (`ADR-010`) | `ACCEPTED (with compliance flag)` | 2026-12-25 |
| `D7` | Cost recovery via short ads in Phase 3 (`ADR-011`) | `ACCEPTED` | 2026-12-25 |
