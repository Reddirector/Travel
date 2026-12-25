# SETUP.md — Bringing Travel Online (Phase 0 → Phase 1)

This guide covers the exact steps to connect the scaffolded **Supabase Edge Functions**, **Postgres Migration**, **Cloudflare R2 Bucket**, and **Flutter App**.

## 1. Prerequisites
- Install **Flutter SDK** (`>= 3.4`): https://docs.flutter.dev/get-started/install/windows
- Install **Supabase CLI**: `npm i -g supabase` (or Scoop)
- Create a **Cloudflare R2** bucket (private, public access **disabled**) and generate an API token with Object Read & Write scope.
- Create a **Supabase** project (enable Google OAuth; enable Apple Sign-In before iOS launch).

## 2. Configure Cloudflare R2
1. Apply CORS from [supabase/config/r2-cors.json](supabase/config/r2-cors.json) in **R2 → Bucket → Settings → CORS Policy** (exposes `ETag` for multipart uploads).
2. Add **Object Lifecycle Rule**: **Abort incomplete multipart uploads** after **2 days** on prefix `folders/` (`S-02`).

## 3. Apply Database Migration & Deploy Edge Functions
```powershell
supabase login
supabase link --project-ref <YOUR_PROJECT_REF>
supabase db push

supabase secrets set `
  R2_ACCOUNT_ID=<YOUR_ACCOUNT_ID> `
  R2_ACCESS_KEY_ID=<YOUR_ACCESS_KEY_ID> `
  R2_SECRET_ACCESS_KEY=<YOUR_SECRET_ACCESS_KEY> `
  R2_BUCKET=<YOUR_BUCKET_NAME>

supabase functions deploy upload-init
supabase functions deploy upload-commit
supabase functions deploy invites-accept
supabase functions deploy media-sign
```

## 4. Run the Flutter App
```powershell
cd app
flutter pub get
flutter run --dart-define=SUPABASE_URL=<URL> --dart-define=SUPABASE_ANON_KEY=<ANON_KEY>
```

## 5. Next Wiring Tasks (Phase 1 Completion)
- Replace `_seedFolders` and `_items` with Riverpod + Supabase queries backed by `Drift` local SQLite.
- Wire `LocalUploadEngine.enqueue` to `v_video_compressor` (1080p @ 4–6 Mbps), `flutter_image_compress` (WebP), `background_downloader` (8–10 MB multipart PUTs), and the `upload-init` / `upload-commit` Edge Functions.
- Add an **Invite QR generator** and **Export Manifest** screen.
- Wire `user_blocks` and `moderation_reports` inserts to Supabase + in-app support email (`REQUIREMENTS.md §4`).
