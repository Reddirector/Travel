// Canonical domain models matching REQUIREMENTS.md §1 glossary.

enum MemberRole { owner, editor, viewer }

enum MediaType { photo, video }

enum UploadState {
  queued,
  hashing,
  duplicateSkipped,
  preparing,
  signing,
  uploading,
  committing,
  completed,
  retryWait,
  failed,
  cancelled,
}

class Folder {
  const Folder({
    required this.id,
    required this.ownerId,
    required this.title,
    this.description,
    this.bannerKey,
    this.bannerAsset,
    this.tripStartDate,
    this.tripEndDate,
    required this.quotaBytes,
    required this.usedBytes,
    required this.role,
    required this.memberCount,
    required this.itemCount,
  });

  final String id;
  final String ownerId;
  final String title;
  final String? description;
  final String? bannerKey;
  final String? bannerAsset;
  final DateTime? tripStartDate;
  final DateTime? tripEndDate;
  final int quotaBytes;
  final int usedBytes;
  final MemberRole role;
  final int memberCount;
  final int itemCount;

  double get usedFraction => quotaBytes == 0 ? 0 : (usedBytes / quotaBytes).clamp(0.0, 1.0);
  bool get isOwner => role == MemberRole.owner;
  bool get canUpload => role == MemberRole.owner || role == MemberRole.editor;
}

class MediaItem {
  const MediaItem({
    required this.id,
    required this.folderId,
    this.uploaderId,
    required this.uploaderName,
    required this.mediaType,
    this.caption,
    this.assetPath,
    this.blurhash,
    this.durationMs,
    required this.sizeBytes,
    required this.createdAt,
    this.deletedAt,
    this.hasPendingDeleteRequest = false,
  });

  final String id;
  final String folderId;
  final String? uploaderId; // Nullable after Q1 account deletion anonymization
  final String uploaderName;
  final MediaType mediaType;
  final String? caption;
  final String? assetPath;
  final String? blurhash;
  final int? durationMs;
  final int sizeBytes;
  final DateTime createdAt;
  final DateTime? deletedAt;
  final bool hasPendingDeleteRequest;

  bool get isVideo => mediaType == MediaType.video;
  bool get isTrashed => deletedAt != null;
  String get displayAuthor => uploaderId == null ? 'Deleted User' : uploaderName;
}

class DeletionRequest {
  const DeletionRequest({
    required this.id,
    required this.folderId,
    required this.mediaId,
    required this.requestedByName,
    this.reason,
    required this.status,
  });

  final String id;
  final String folderId;
  final String mediaId;
  final String requestedByName;
  final String? reason;
  final String status; // 'pending' | 'approved' | 'ignored'
}

class UploadSession {
  const UploadSession({
    required this.id,
    required this.folderId,
    required this.localPath,
    required this.mediaType,
    required this.state,
    this.progress = 0.0,
    this.errorMessage,
  });

  final String id;
  final String folderId;
  final String localPath;
  final MediaType mediaType;
  final UploadState state;
  final double progress;
  final String? errorMessage;

  UploadSession copyWith({UploadState? state, double? progress, String? errorMessage}) =>
      UploadSession(
        id: id,
        folderId: folderId,
        localPath: localPath,
        mediaType: mediaType,
        state: state ?? this.state,
        progress: progress ?? this.progress,
        errorMessage: errorMessage ?? this.errorMessage,
      );
}
