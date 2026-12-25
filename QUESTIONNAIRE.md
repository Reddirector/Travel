# QUESTIONNAIRE.md — Production Standards & Open Owner Decisions

**Project:** `Travel`  
**Updated:** 2026-12-25  
**Purpose:** Separate issues already solved by proven production patterns (Part A) from genuine product/policy choices that need owner sign-off (Part B). We will walk through **Part B one question at a time**.

---

## Part A — Resolved by Production Standards (No Owner Decision Needed)

These gaps were researched and have standard, battle-tested solutions ready to implement in Phase 0/1:

| ID | Gap | Production Solution | Source / Basis |
|---|---|---|---|
| `S-01` | **RLS column-lock bug** (`media_update_owner_or_caption` allows editing `deleted_at`/`size_bytes`) | Add a `BEFORE UPDATE` trigger on `media_items` allowing non-owner uploaders to modify **only** `caption` (reject changes to `deleted_at`, `size_bytes`, `folder_id`, `uploader_id`, `sha256`). | Postgres RLS best practice (`ADR-010`) |
| `S-02` | **Incomplete R2 multipart uploads leaking cost** | Override R2's 7-day default with a **1–2 day Object Lifecycle Rule** (`Abort incomplete multipart uploads`) on `folders/`. Keep client resume window shorter than the abort rule. | Cloudflare R2 Lifecycle Docs |
| `S-03` | **Concurrent uploads racing `folders.used_bytes`** | Use a Postgres RPC (`reserve_upload_quota`) with **`SELECT ... FOR UPDATE`** row lock inside one transaction + compensating `release_upload_quota` RPC if upload fails. Reference `auth.uid()` inside the RPC. | Supabase / Postgres concurrency standard |
| `S-04` | **15-min signed URL expiring mid-video on slow 4G** | Issue **just-in-time part URLs** right before uploading each **8–10 MB chunk** (R2 minimum 5 MiB/part), rather than pre-signing all parts at `/upload/init`. | S3 / R2 Multipart standard |
| `S-05` | **Disk cache busting when signed URLs rotate** | Key Flutter `MediaCache` by **`(media_id, variant)`**, never by the full signed URL query string. | Mobile CDN caching standard |
| `S-06` | **Orphaned R2 objects (PUT succeeds, commit never arrives)** | Nightly sweep compares R2 object keys older than 24 h against `media_variants.object_key` and deletes unmatched blobs. | Object-storage hygiene |

---

## Part B — Open Questions for Owner Sign-Off (Cover One at a Time)

### `Q1` — Account Deletion & Shared Photos (Apple Guideline 5.1.1(v))
When a **contributor** deletes their Travel account, Apple requires removing their account and personal data (with zero lingering PII). What happens to photos/videos they uploaded to **someone else's** folder?
- **Decision:** **Option A — Anonymize & keep.** Delete auth account + profile + all PII; keep uploaded media in shared folders (`uploader_id = null` / "Deleted User") so the group archive stays alive. Disclose this explicitly on the deletion confirmation screen and Privacy Policy.
- **Status:** `ACCEPTED` · **Date:** 2026-12-25

---

### `Q2` — Folder Admin Deletes Account or Leaves
When the **folder `owner` (admin)** deletes their account, what happens to the shared folder?
- **Decision:** **Random admin succession** when other members exist; **delete the entire folder** (and its R2 objects) only when the departing admin is the **sole member**.
- **Long-term risks flagged:**
  1. **Quota liability:** If the folder's 1 GB now counts against the randomly promoted user's 2 GB/3-folder cap, they could unexpectedly hit their own limit. *Mitigation:* exempt inherited folders from the random successor's creation cap, or give them a 1-tap "Leave / Transfer" option.
  2. **Unconsenting admin / inactive user:** Picking a dead/inactive account locks deletion requests forever. *Mitigation:* pick randomly among **active** members (e.g., recently opened app or uploaded media), preferring `editor` over `viewer` (just like WhatsApp does).
  3. **Sole-member deletion timing:** Warn clearly before purging the whole folder and all R2 blobs.
- **Status:** `ACCEPTED` · **Date:** 2026-12-25

---

### `Q3` — Invite Link Defaults (`ADR-009`)
What should the **default** expiry and max uses be when an admin creates a new invite link (still editable per link)?
- **Decision:** **Option A — 7 days expiry, 20 max uses** (editable per link).
- **Status:** `ACCEPTED` · **Date:** 2026-12-25

---

### `Q4` — Soft-Delete Trash vs. Immediate Hard Delete
When an admin deletes a photo/video (or approves a `DeletionRequest`):
- **Decision:** **24-hour soft-delete trash + manual "Delete Permanently" (hard delete)** (Google Photos style).
  - Soft-deleted items stay hidden from the folder grid and auto-purge from Postgres + R2 after **24 hours** (via cleanup job), freeing folder quota only on permanent deletion.
  - Admin can immediately empty trash / hard-delete any trashed item to reclaim quota right away.
- **Status:** `ACCEPTED` · **Date:** 2026-12-25

---

### `Q5` — Per-Video Cap (After On-Device 1080p Compression)
At 4–6 Mbps (1080p compressed), 1 minute ≈ 30–45 MB. What max duration/size should we allow per single video?
- **Decision:** **Option B — Max 1 minute or 50 MB (compressed)** for the starter/free tier. Raise limits later once ad revenue / paid tiers cover Cloudflare R2 overages.
- **Status:** `ACCEPTED` · **Date:** 2026-12-25

---

### `Q6` — Global Memory Files Cleanup
You asked earlier to remove Megit, CUBE, and Pentagon from memory. Should I delete those entries from `C:\Users\Adi\.gemini\config\memory\` (outside this repo), or only exclude them from the `Travel` project?
- **Decision:** **Option A — Remove Megit, CUBE, and Pentagon from global memory files.**
- **Status:** `ACCEPTED` · **Date:** 2026-12-25
