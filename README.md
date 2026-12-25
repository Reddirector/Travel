# Travel

> Collaborative trip photo and video archive for Android and iOS. *(Working codename — rename before store launch.)*

**Status:** Pre-alpha scaffold (`Phase 0` backend + `Phase 1` Flutter starter + interactive web prototype).  
Not yet compiled into Android/iOS store binaries — see [Verification Status](#verification-status) below.

---

## Why This Exists

Most trip photos vanish into unstructured camera rolls or get dumped into group chats where compression ruins them and context disappears. **Travel** organizes each trip into a shared **Folder** with a cover banner, title, description, and a chronological media grid that invited contributors can upload to and view directly inside the app.

## Architecture

| Layer | Choice | Notes |
|---|---|---|
| **Mobile Client** | Flutter (Dart + Impeller) | Offline SQLite (`Drift`), `background_downloader`, `v_video_compressor` (1080p @ 4–6 Mbps) |
| **Control Plane** | Supabase | Google/Apple Auth, PostgreSQL + default-deny RLS, Realtime, Edge Functions |
| **Object Storage** | Cloudflare R2 (private bucket) | Behind `StorageAdapter` seam; short-lived presigned URLs (≤15 min TTL), $0 egress |
| **Invites** | Link-only (`ADR-009`) | SHA-256 token hashes only; defaults: 7 days expiry, 20 max uses |
| **Deletion** | Admin-only + 24h Trash (`ADR-010`, `Q4`) | Contributors submit `DeletionRequest`; account deletion anonymizes shared media (`Q1`) |
| **Starter Quotas** | Deterministic server caps (`ADR-006`, `Q5`) | 1 GB/folder, max 3 active folders / 2 GB per free owner, max 1 min / 50 MB video, 9.5 GB global R2 breaker |

Binary media bytes never flow through Postgres or Edge Functions — clients upload directly to private R2 storage via short-lived presigned PUT / multipart URLs.

## Repository Layout

```text
.
├── app/                          # Flutter Phase 1 scaffold (theme, models, UploadEngine, MediaCache, 3 screens)
├── docs/                         # GitHub Pages site (index.html, privacy.html, terms.html, prototype.html)
├── prototype/                    # Interactive browser prototype (warm editorial UI + rule simulator)
├── supabase/
│   ├── config/r2-cors.json       # R2 CORS policy (exposes ETag for multipart uploads)
│   ├── functions/
│   │   ├── _shared/storage_adapter.ts
│   │   ├── upload-init/index.ts
│   │   ├── upload-commit/index.ts
│   │   ├── invites-accept/index.ts
│   │   └── media-sign/index.ts
│   └── migrations/
│       └── 20261225000001_initial_schema.sql
├── SYSTEM_DESIGN_GUIDEBOOK.md    # Full architecture guide (TRV-SYS-001)
├── DECISION.md                   # Problem statements & ADRs (D1–D7)
├── REQUIREMENTS.md               # FR/NFR & Apple Guideline 1.2 compliance
├── QUESTIONNAIRE.md              # Resolved production standards (S-01..S-06) & owner decisions (Q1..Q6)
├── SETUP.md                      # Step-by-step cloud & Flutter setup instructions
├── AGENTS.md                     # Repository operating rules for coding agents
└── SKILLS.md                     # Phase-by-phase skill routing map
```

## Quick Start

Follow [SETUP.md](SETUP.md) to configure Cloudflare R2, push the Supabase migration, deploy the Edge Functions, and run the Flutter client.

To preview the interactive UI prototype locally with no build tools:

```powershell
# Open directly in any browser:
start prototype/index.html
```

## Verification Status

- **Verified:** Interactive web prototype (`prototype/index.html`) tested in browser with zero console errors; repository docs, Postgres migration, Edge Functions, and Flutter source files created.
- **Not yet run locally:** `flutter pub get` / Android & iOS builds (Flutter SDK not installed on dev machine), `deno check` on Edge Functions, and `supabase db push` against a live Postgres project.

## Authorship

Built by **Aditya Kumar Singh (`Reddirector`)** using AI-assisted development with human design decisions, architecture reviews, and scope control.

## License

MIT — replace or add licensing terms before commercial launch.
