import 'dart:async';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';
import '../models/domain.dart';

/// Starter tier caps (Q5 & ADR-006)
const int kMaxVideoBytes = 50 * 1024 * 1024; // 50 MB compressed
const int kMaxVideoDurationMs = 60000;       // 60 s

/// Deep module seam for resilient background uploads (SYSTEM_DESIGN_GUIDEBOOK.md §6.2).
/// Hides SHA-256 hashing, on-device compression, presigned PUT / multipart uploads,
/// retries, and idempotent commit behind a small interface.
abstract interface class UploadEngine {
  Future<String> enqueue({
    required String folderId,
    required String localPath,
    required MediaType mediaType,
    String? caption,
    int? durationMs,
  });

  Future<void> pause(String sessionId);
  Future<void> resume(String sessionId);
  Future<void> cancel(String sessionId);
  Stream<List<UploadSession>> watchFolder(String folderId);
}

/// Concrete starter implementation that enforces caps, SHA-256 hashing,
/// and the canonical state machine. Swap transport calls to Supabase +
/// `background_downloader` once credentials and native SDK are configured.
class LocalUploadEngine implements UploadEngine {
  final _uuid = const Uuid();
  final _sessions = <String, UploadSession>{};
  final _controller = StreamController<List<UploadSession>>.broadcast();

  void _emit(String folderId) {
    final list = _sessions.values.where((s) => s.folderId == folderId).toList();
    _controller.add(list);
  }

  void _transition(String id, UploadState state, {double? progress, String? error}) {
    final current = _sessions[id];
    if (current == null) return;
    _sessions[id] = current.copyWith(state: state, progress: progress, errorMessage: error);
    _emit(current.folderId);
  }

  @override
  Future<String> enqueue({
    required String folderId,
    required String localPath,
    required MediaType mediaType,
    String? caption,
    int? durationMs,
  }) async {
    final id = _uuid.v4();
    _sessions[id] = UploadSession(
      id: id,
      folderId: folderId,
      localPath: localPath,
      mediaType: mediaType,
      state: UploadState.queued,
    );
    _emit(folderId);

    // Enforce Q5 video duration cap early before hashing/compressing.
    if (mediaType == MediaType.video && (durationMs ?? 0) > kMaxVideoDurationMs) {
      _transition(id, UploadState.failed, error: 'Starter tier caps videos at 1 minute.');
      return id;
    }

    _transition(id, UploadState.hashing, progress: 0.1);
    final file = File(localPath);
    if (!await file.exists()) {
      _transition(id, UploadState.failed, error: 'Local file not found.');
      return id;
    }

    final sizeBytes = await file.length();
    if (mediaType == MediaType.video && sizeBytes > kMaxVideoBytes) {
      _transition(id, UploadState.failed, error: 'Compressed video exceeds 50 MB starter cap.');
      return id;
    }

    // Stream SHA-256 without loading entire file into RAM.
    await sha256.bind(file.openRead()).first;

    // Next pipeline hooks:
    // 1. Compress photo (WebP) or video (v_video_compressor @ 4-6 Mbps 1080p)
    // 2. POST /functions/v1/upload-init (atomic reserve_upload_quota RPC)
    // 3. Direct PUT via background_downloader (8-10 MB multipart chunks > 10 MB)
    // 4. POST /functions/v1/upload-commit (idempotent, verifies R2 HEAD size)
    _transition(id, UploadState.preparing, progress: 0.35);
    return id;
  }

  @override
  Future<void> pause(String sessionId) async {
    _transition(sessionId, UploadState.retryWait);
  }

  @override
  Future<void> resume(String sessionId) async {
    _transition(sessionId, UploadState.queued);
  }

  @override
  Future<void> cancel(String sessionId) async {
    _transition(sessionId, UploadState.cancelled);
  }

  @override
  Stream<List<UploadSession>> watchFolder(String folderId) =>
      _controller.stream.map((items) => items.where((s) => s.folderId == folderId).toList());

  void dispose() => _controller.close();
}
