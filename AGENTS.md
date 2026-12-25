# AGENTS.md — Travel Repository Guide

Operating instructions for coding agents working in `Travel`. Keep edits minimal, verifiable, and strictly inside the active phase.

## Document Map (Read Only When Relevant)
- **Architecture & schema:** [SYSTEM_DESIGN_GUIDEBOOK.md](SYSTEM_DESIGN_GUIDEBOOK.md) — read before adding tables, Edge Functions, storage logic, or changing module seams.
- **Decisions & scope cuts:** [DECISION.md](DECISION.md) — read before introducing dependencies, picking frameworks, or touching deferred features (`ADR-008`).
- **Requirements & compliance:** [REQUIREMENTS.md](REQUIREMENTS.md) — read before building user-facing flows, auth, invites, deletion, or moderation.
- **Skill routing:** [SKILLS.md](SKILLS.md) — read when picking which installed skill applies to the active phase.

## Hard Guardrails
1. **Owner approval first:** Never push to GitHub, provision cloud resources, alter accounts, or flip `PENDING` decisions (`D1`–`D4`) in `DECISION.md` without explicit user go-ahead.
2. **Private object storage only:** Route every media read/write through `StorageAdapter` using short-lived presigned URLs (≤15 min TTL). Keep binary bytes off Supabase Edge Functions and Postgres.
3. **Telegram stays out:** Do not add Telegram Bot API or TDLib storage code in this repo (`ADR-001`).
4. **Canonical vocabulary:** Use `Folder`, `MediaItem`, `BlobObject`, `Contributor`, `InviteToken`, `UploadSession`, and `ModerationReport` consistently in code, SQL, and docs.
5. **Security & store compliance:** Enforce Postgres RLS (default deny), store only SHA-256 hashes of invite tokens, verify R2 `HEAD` size on commit, strip EXIF GPS from generated previews, and keep Report/Block actions ≤2 taps (`REQUIREMENTS.md §4`).
6. **Honest verification:** Distinguish automated/agent test runs from physical-device verification. Report what was skipped or unchecked at the end of every task.

## Coding Style
- **Smallest complete change:** Apply `ponytail` discipline — zero speculative abstractions, zero unrequested features.
- **Deep modules at real seams:** Keep `StorageAdapter`, `UploadEngine`, and `MediaCache` small at their interface and rich inside. Do not create single-implementation wrapper layers.
- **Idempotency by default:** Upload commits key on `(folder_id, client_upload_id)` and deduplicate on `(folder_id, sha256)`.
- **Edge cases stay tested:** Write focused tests for upload state transitions, deduplication, invite token expiry/revocation, and RLS ownership checks.
- **Environment quirk (Windows):** `python` is not on PATH; use `uv run python` when running Python scripts.
