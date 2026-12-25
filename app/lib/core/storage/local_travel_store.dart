import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../models/domain.dart';

/// Free-tier constants locked in DECISION.md (ADR-006).
const int kMaxActiveFolders = 2;
const int kFolderQuotaBytes = 250 * 1024 * 1024; // 250 MB / folder
const int kOwnerPoolBytes = kMaxActiveFolders * kFolderQuotaBytes; // 500 MB
const int kMaxVideoBytes = 15 * 1024 * 1024; // 15 MB compressed
const int kMaxVideoDurationMs = 15000; // 15 s
const Duration kTrashRetention = Duration(hours: 24);

class InviteInfo {
  InviteInfo({
    required this.tokenHash,
    required this.expiresAt,
    this.usesCount = 0,
    this.maxUses = 20,
  });

  final String tokenHash;
  final DateTime expiresAt;
  int usesCount;
  final int maxUses;

  Map<String, dynamic> toJson() => {
        'tokenHash': tokenHash,
        'expiresAt': expiresAt.toIso8601String(),
        'usesCount': usesCount,
        'maxUses': maxUses,
      };

  factory InviteInfo.fromJson(Map<String, dynamic> j) => InviteInfo(
        tokenHash: j['tokenHash'] as String,
        expiresAt: DateTime.parse(j['expiresAt'] as String),
        usesCount: (j['usesCount'] as int?) ?? 0,
        maxUses: (j['maxUses'] as int?) ?? 20,
      );
}

class FolderMember {
  const FolderMember({required this.name, required this.role});
  final String name;
  final MemberRole role;

  Map<String, dynamic> toJson() => {'name': name, 'role': role.name};
  factory FolderMember.fromJson(Map<String, dynamic> j) => FolderMember(
        name: j['name'] as String,
        role: MemberRole.values.firstWhere(
          (r) => r.name == j['role'],
          orElse: () => MemberRole.editor,
        ),
      );
}

class LocalStoreResult {
  const LocalStoreResult({required this.ok, required this.message});
  final bool ok;
  final String message;
}

/// Offline-first local repository persisted with SharedPreferences.
/// Mirrors the Supabase Postgres schema & RLS rules (ADR-006, ADR-009, ADR-010, Q4)
/// so the full app works today without enabling Cloudflare R2 yet.
class LocalTravelStore extends ChangeNotifier {
  LocalTravelStore() {
    _seed();
  }

  static const _prefsKey = 'travel_local_store_v1';
  final _uuid = const Uuid();

  MemberRole activeRole = MemberRole.owner;
  bool isDarkMode = false;
  bool isSignedIn = false;
  String userName = 'Adi';
  String userEmail = 'adi@travel.local';
  String userBio = '';
  String authProvider = 'Google';
  bool acceptedTerms = false;
  final List<Folder> folders = [];
  final List<MediaItem> media = [];
  final List<DeletionRequest> deletionRequests = [];
  final Set<String> blockedAuthors = {};
  final Map<String, InviteInfo> invites = {};
  final Map<String, List<FolderMember>> folderMembers = {};
  final Map<String, String> localImagePaths = {}; // mediaId -> local path (mobile)
  final Map<String, String> localImageBase64 = {}; // mediaId -> base64 thumb (web/demo)
  final List<String> reportLogs = [];
  int reportCount = 0;

  bool get isOwner => activeRole == MemberRole.owner;

  void _seed() {
    if (folders.isNotEmpty) return;
    folders.addAll([
      Folder(
        id: 'spiti',
        ownerId: 'adi',
        title: 'Valley of Flowers',
        description: 'Morning mist, wild meadow trails, and late-summer blooms.',
        bannerAsset: 'assets/images/flower_banner.jpg',
        quotaBytes: kFolderQuotaBytes,
        usedBytes: 0,
        role: activeRole,
        memberCount: 3,
        itemCount: 4,
      ),
    ]);
    invites['spiti'] = _generateInviteInfo();
    folderMembers['spiti'] = const [
      FolderMember(name: 'Adi', role: MemberRole.owner),
      FolderMember(name: 'Rohan', role: MemberRole.editor),
      FolderMember(name: 'Meera', role: MemberRole.editor),
    ];

    media.addAll([
      MediaItem(
        id: 'm1',
        folderId: 'spiti',
        uploaderId: 'u-adi',
        uploaderName: 'Adi',
        mediaType: MediaType.photo,
        caption: 'Morning dew on wild orange ranunculus along the ridge.',
        assetPath: 'assets/images/flower_1.jpg',
        sizeBytes: 380 * 1024,
        createdAt: DateTime(2026, 10, 13),
      ),
      MediaItem(
        id: 'm2',
        folderId: 'spiti',
        uploaderId: 'u-rohan',
        uploaderName: 'Rohan',
        mediaType: MediaType.video,
        caption: 'Breeze sweeping through the sunflower valley at golden hour.',
        assetPath: 'assets/images/flower_4.jpg',
        durationMs: 12000,
        sizeBytes: 9 * 1024 * 1024,
        createdAt: DateTime(2026, 10, 14),
      ),
      MediaItem(
        id: 'm3',
        folderId: 'spiti',
        uploaderId: 'u-meera',
        uploaderName: 'Meera',
        mediaType: MediaType.photo,
        caption: 'White jasmine blossoms resting by the trail cabin.',
        assetPath: 'assets/images/flower_2.jpg',
        sizeBytes: 340 * 1024,
        createdAt: DateTime(2026, 10, 15),
      ),
      MediaItem(
        id: 'm4',
        folderId: 'spiti',
        uploaderId: 'u-adi',
        uploaderName: 'Adi',
        mediaType: MediaType.photo,
        caption: 'Lavender rows catching the last warm light.',
        assetPath: 'assets/images/flower_3.jpg',
        sizeBytes: 310 * 1024,
        createdAt: DateTime(2026, 10, 16),
      ),
    ]);
    deletionRequests.add(
      const DeletionRequest(
        id: 'r1',
        folderId: 'spiti',
        mediaId: 'm2',
        requestedByName: 'Rohan',
        reason: 'Wind noise too loud; uploading cleaner clip.',
        status: 'pending',
      ),
    );
    _recomputeFolderStats();
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null) return;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      folders
        ..clear()
        ..addAll((data['folders'] as List).map((e) => _folderFromJson(e as Map<String, dynamic>)));
      media
        ..clear()
        ..addAll((data['media'] as List).map((e) => _mediaFromJson(e as Map<String, dynamic>)));
      deletionRequests
        ..clear()
        ..addAll((data['requests'] as List).map((e) => _reqFromJson(e as Map<String, dynamic>)));
      blockedAuthors
        ..clear()
        ..addAll((data['blocked'] as List).cast<String>());
      invites
        ..clear()
        ..addAll((data['invites'] as Map<String, dynamic>).map(
          (k, v) => MapEntry(k, InviteInfo.fromJson(v as Map<String, dynamic>)),
        ));
      final rawMembers = data['members'] as Map<String, dynamic>?;
      if (rawMembers != null) {
        folderMembers
          ..clear()
          ..addAll(rawMembers.map(
            (k, v) => MapEntry(
              k,
              (v as List).map((e) => FolderMember.fromJson(e as Map<String, dynamic>)).toList(),
            ),
          ));
      }
      localImagePaths
        ..clear()
        ..addAll((data['paths'] as Map<String, dynamic>?)?.cast<String, String>() ?? {});
      reportCount = (data['reportCount'] as int?) ?? 0;
      isDarkMode = (data['isDarkMode'] as bool?) ?? false;
      isSignedIn = (data['isSignedIn'] as bool?) ?? false;
      userName = (data['userName'] as String?) ?? 'Adi';
      userEmail = (data['userEmail'] as String?) ?? 'adi@travel.local';
      userBio = (data['userBio'] as String?) ?? '';
      authProvider = (data['authProvider'] as String?) ?? 'Google';
      acceptedTerms = (data['acceptedTerms'] as bool?) ?? false;
      reportLogs
        ..clear()
        ..addAll((data['reportLogs'] as List?)?.cast<String>() ?? []);
      purgeExpiredTrash();
      _recomputeFolderStats();
      notifyListeners();
    } catch (_) {
      // Corrupt local cache falls back cleanly to seeded state.
    }
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    final payload = {
      'folders': folders.map(_folderToJson).toList(),
      'media': media.map(_mediaToJson).toList(),
      'requests': deletionRequests.map(_reqToJson).toList(),
      'blocked': blockedAuthors.toList(),
      'invites': invites.map((k, v) => MapEntry(k, v.toJson())),
      'members': folderMembers.map((k, v) => MapEntry(k, v.map((m) => m.toJson()).toList())),
      'paths': localImagePaths,
      'reportCount': reportCount,
      'isDarkMode': isDarkMode,
      'isSignedIn': isSignedIn,
      'userName': userName,
      'userEmail': userEmail,
      'userBio': userBio,
      'authProvider': authProvider,
      'acceptedTerms': acceptedTerms,
      'reportLogs': reportLogs,
    };
    await prefs.setString(_prefsKey, jsonEncode(payload));
  }

  Future<void> setDarkMode(bool value) async {
    isDarkMode = value;
    notifyListeners();
    await _save();
  }

  void setRole(MemberRole role) {
    activeRole = role;
    _recomputeFolderStats();
    notifyListeners();
  }

  int totalUsedBytes() => folders.fold(0, (sum, f) => sum + f.usedBytes);

  int folderUsedBytes(String folderId) =>
      media.where((m) => m.folderId == folderId).fold(0, (sum, m) => sum + m.sizeBytes);

  List<MediaItem> visibleMedia(String folderId, {String filter = 'all'}) {
    return media.where((m) {
      if (m.folderId != folderId) return false;
      if (filter == 'trash') return m.isTrashed;
      if (m.isTrashed) return false;
      if (blockedAuthors.contains(m.uploaderName)) return false;
      if (filter == 'photo') return m.mediaType == MediaType.photo;
      if (filter == 'video') return m.mediaType == MediaType.video;
      return true;
    }).toList();
  }

  List<DeletionRequest> pendingRequests(String folderId) => deletionRequests
      .where((r) => r.folderId == folderId && r.status == 'pending')
      .toList();

  static const List<String> availableBanners = [
    'assets/images/flower_banner.jpg',
    'assets/images/flower_1.jpg',
    'assets/images/flower_2.jpg',
    'assets/images/flower_3.jpg',
    'assets/images/flower_4.jpg',
  ];

  Future<LocalStoreResult> createFolder({
    required String title,
    String? description,
    String? bannerAsset,
  }) async {
    if (folders.length >= kMaxActiveFolders) {
      return const LocalStoreResult(
        ok: false,
        message: 'Free tier allows max $kMaxActiveFolders active folders (ADR-006).',
      );
    }
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      return const LocalStoreResult(ok: false, message: 'Folder title is required.');
    }
    final id = _uuid.v4().substring(0, 8);
    folders.insert(
      0,
      Folder(
        id: id,
        ownerId: 'adi',
        title: cleanTitle,
        description: description?.trim().isEmpty == true ? null : description?.trim(),
        bannerAsset: bannerAsset ?? availableBanners[folders.length % availableBanners.length],
        quotaBytes: kFolderQuotaBytes,
        usedBytes: 0,
        role: activeRole,
        memberCount: 1,
        itemCount: 0,
      ),
    );
    invites[id] = _generateInviteInfo();
    folderMembers[id] = const [FolderMember(name: 'Adi', role: MemberRole.owner)];
    _recomputeFolderStats();
    notifyListeners();
    await _save();
    return LocalStoreResult(ok: true, message: 'Created "$cleanTitle".');
  }

  List<FolderMember> membersOf(String folderId) =>
      folderMembers[folderId] ?? const [FolderMember(name: 'Adi', role: MemberRole.owner)];

  Future<LocalStoreResult> updateFolderDetails({
    required String folderId,
    required String title,
    String? description,
  }) async {
    if (!isOwner) return const LocalStoreResult(ok: false, message: 'Only folder admin can edit settings.');
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return const LocalStoreResult(ok: false, message: 'Folder title cannot be empty.');
    final idx = folders.indexWhere((f) => f.id == folderId);
    if (idx == -1) return const LocalStoreResult(ok: false, message: 'Folder not found.');
    final f = folders[idx];
    folders[idx] = Folder(
      id: f.id,
      ownerId: f.ownerId,
      title: cleanTitle,
      description: description?.trim().isEmpty == true ? null : description?.trim(),
      bannerKey: f.bannerKey,
      bannerAsset: f.bannerAsset,
      tripStartDate: f.tripStartDate,
      tripEndDate: f.tripEndDate,
      quotaBytes: f.quotaBytes,
      usedBytes: f.usedBytes,
      role: f.role,
      memberCount: f.memberCount,
      itemCount: f.itemCount,
    );
    notifyListeners();
    await _save();
    return const LocalStoreResult(ok: true, message: 'Folder details updated.');
  }

  Future<LocalStoreResult> addMember({
    required String folderId,
    required String name,
    MemberRole role = MemberRole.editor,
  }) async {
    if (!isOwner) return const LocalStoreResult(ok: false, message: 'Only folder admin can add members.');
    final clean = name.trim();
    if (clean.isEmpty) return const LocalStoreResult(ok: false, message: 'Member name is required.');
    final list = List<FolderMember>.from(membersOf(folderId));
    if (list.any((m) => m.name.toLowerCase() == clean.toLowerCase())) {
      return LocalStoreResult(ok: false, message: '"$clean" is already in this folder.');
    }
    list.add(FolderMember(name: clean, role: role));
    folderMembers[folderId] = list;
    _recomputeFolderStats();
    notifyListeners();
    await _save();
    return LocalStoreResult(ok: true, message: 'Added $clean as ${role.name}.');
  }

  Future<LocalStoreResult> removeMember({
    required String folderId,
    required String name,
  }) async {
    if (!isOwner) return const LocalStoreResult(ok: false, message: 'Only folder admin can remove members.');
    final list = List<FolderMember>.from(membersOf(folderId));
    final target = list.where((m) => m.name == name).firstOrNull;
    if (target == null) return const LocalStoreResult(ok: false, message: 'Member not found.');
    if (target.role == MemberRole.owner) {
      return const LocalStoreResult(ok: false, message: 'Cannot remove folder owner.');
    }
    list.removeWhere((m) => m.name == name);
    folderMembers[folderId] = list;
    _recomputeFolderStats();
    notifyListeners();
    await _save();
    return LocalStoreResult(ok: true, message: 'Removed $name.');
  }

  Future<LocalStoreResult> deleteFolder(String folderId) async {
    if (!isOwner) return const LocalStoreResult(ok: false, message: 'Only folder admin can delete a folder.');
    folders.removeWhere((f) => f.id == folderId);
    media.removeWhere((m) => m.folderId == folderId);
    deletionRequests.removeWhere((r) => r.folderId == folderId);
    invites.remove(folderId);
    folderMembers.remove(folderId);
    notifyListeners();
    await _save();
    return const LocalStoreResult(ok: true, message: 'Folder deleted.');
  }

  Future<void> resetLocalData() async {
    folders.clear();
    media.clear();
    deletionRequests.clear();
    blockedAuthors.clear();
    invites.clear();
    folderMembers.clear();
    localImagePaths.clear();
    reportCount = 0;
    activeRole = MemberRole.owner;
    _seed();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
  }

  Future<LocalStoreResult> updateFolderBanner(String folderId, String bannerAsset) async {
    final idx = folders.indexWhere((f) => f.id == folderId);
    if (idx == -1) return const LocalStoreResult(ok: false, message: 'Folder not found.');
    final f = folders[idx];
    folders[idx] = Folder(
      id: f.id,
      ownerId: f.ownerId,
      title: f.title,
      description: f.description,
      bannerKey: f.bannerKey,
      bannerAsset: bannerAsset,
      tripStartDate: f.tripStartDate,
      tripEndDate: f.tripEndDate,
      quotaBytes: f.quotaBytes,
      usedBytes: f.usedBytes,
      role: f.role,
      memberCount: f.memberCount,
      itemCount: f.itemCount,
    );
    notifyListeners();
    await _save();
    return const LocalStoreResult(ok: true, message: 'Group banner updated.');
  }

  Future<LocalStoreResult> addMedia({
    required String folderId,
    required MediaType mediaType,
    required int sizeBytes,
    int? durationMs,
    String? caption,
    String? localPath,
  }) async {
    if (mediaType == MediaType.video) {
      if ((durationMs ?? 0) > kMaxVideoDurationMs) {
        return const LocalStoreResult(
          ok: false,
          message: 'Free tier caps videos at 15 seconds (ADR-006).',
        );
      }
      if (sizeBytes > kMaxVideoBytes) {
        return const LocalStoreResult(
          ok: false,
          message: 'Compressed video exceeds 15 MB free cap (ADR-006).',
        );
      }
    }
    final currentUsed = folderUsedBytes(folderId);
    if (currentUsed + sizeBytes > kFolderQuotaBytes) {
      return const LocalStoreResult(
        ok: false,
        message: '409 QUOTA_EXCEEDED: folder reached 250 MB free cap.',
      );
    }
    final id = _uuid.v4().substring(0, 8);
    const galleryAssets = [
      'assets/images/flower_1.jpg',
      'assets/images/flower_2.jpg',
      'assets/images/flower_3.jpg',
      'assets/images/flower_4.jpg',
      'assets/images/flower_banner.jpg',
    ];
    media.insert(
      0,
      MediaItem(
        id: id,
        folderId: folderId,
        uploaderId: isOwner ? 'u-adi' : 'u-rohan',
        uploaderName: isOwner ? 'Adi' : 'Rohan',
        mediaType: mediaType,
        caption: caption?.trim().isEmpty == true ? 'Shared trip moment.' : caption?.trim(),
        assetPath: galleryAssets[media.length % galleryAssets.length],
        durationMs: durationMs,
        sizeBytes: sizeBytes,
        createdAt: DateTime.now(),
      ),
    );
    if (localPath != null) localImagePaths[id] = localPath;
    _recomputeFolderStats();
    notifyListeners();
    await _save();
    return LocalStoreResult(
      ok: true,
      message: mediaType == MediaType.video ? 'Saved compressed video locally.' : 'Saved photo locally.',
    );
  }

  Future<LocalStoreResult> moveToTrash(String mediaId) async {
    if (!isOwner) {
      return const LocalStoreResult(ok: false, message: 'Only folder admin can delete (ADR-010).');
    }
    final idx = media.indexWhere((m) => m.id == mediaId);
    if (idx == -1) return const LocalStoreResult(ok: false, message: 'Item not found.');
    final item = media[idx];
    media[idx] = MediaItem(
      id: item.id,
      folderId: item.folderId,
      uploaderId: item.uploaderId,
      uploaderName: item.uploaderName,
      mediaType: item.mediaType,
      caption: item.caption,
      assetPath: item.assetPath,
      blurhash: item.blurhash,
      durationMs: item.durationMs,
      sizeBytes: item.sizeBytes,
      createdAt: item.createdAt,
      deletedAt: DateTime.now(),
    );
    deletionRequests.removeWhere((r) => r.mediaId == mediaId);
    _recomputeFolderStats();
    notifyListeners();
    await _save();
    return const LocalStoreResult(ok: true, message: 'Moved to 24h Trash.');
  }

  Future<LocalStoreResult> restoreFromTrash(String mediaId) async {
    final idx = media.indexWhere((m) => m.id == mediaId);
    if (idx == -1) return const LocalStoreResult(ok: false, message: 'Item not found.');
    final item = media[idx];
    media[idx] = MediaItem(
      id: item.id,
      folderId: item.folderId,
      uploaderId: item.uploaderId,
      uploaderName: item.uploaderName,
      mediaType: item.mediaType,
      caption: item.caption,
      assetPath: item.assetPath,
      blurhash: item.blurhash,
      durationMs: item.durationMs,
      sizeBytes: item.sizeBytes,
      createdAt: item.createdAt,
    );
    _recomputeFolderStats();
    notifyListeners();
    await _save();
    return const LocalStoreResult(ok: true, message: 'Restored to folder.');
  }

  Future<LocalStoreResult> hardDelete(String mediaId) async {
    if (!isOwner) {
      return const LocalStoreResult(ok: false, message: 'Only folder admin can permanently delete.');
    }
    media.removeWhere((m) => m.id == mediaId);
    localImagePaths.remove(mediaId);
    deletionRequests.removeWhere((r) => r.mediaId == mediaId);
    _recomputeFolderStats();
    notifyListeners();
    await _save();
    return const LocalStoreResult(ok: true, message: 'Deleted permanently. Quota freed.');
  }

  Future<LocalStoreResult> requestDeletion(String mediaId, {String? reason}) async {
    final item = media.where((m) => m.id == mediaId).firstOrNull;
    if (item == null) return const LocalStoreResult(ok: false, message: 'Item not found.');
    final exists = deletionRequests.any((r) => r.mediaId == mediaId && r.status == 'pending');
    if (exists) return const LocalStoreResult(ok: false, message: 'Request already pending.');
    deletionRequests.add(
      DeletionRequest(
        id: _uuid.v4().substring(0, 8),
        folderId: item.folderId,
        mediaId: item.id,
        requestedByName: isOwner ? 'Adi' : 'Rohan',
        reason: reason ?? 'Requested removal from viewer',
        status: 'pending',
      ),
    );
    _recomputeFolderStats();
    notifyListeners();
    await _save();
    return const LocalStoreResult(ok: true, message: 'DeletionRequest sent to folder admin.');
  }

  Future<void> approveRequest(String requestId) async {
    final req = deletionRequests.where((r) => r.id == requestId).firstOrNull;
    if (req == null) return;
    await moveToTrash(req.mediaId);
  }

  Future<void> ignoreRequest(String requestId) async {
    deletionRequests.removeWhere((r) => r.id == requestId);
    _recomputeFolderStats();
    notifyListeners();
    await _save();
  }

  Future<LocalStoreResult> signIn({
    required String name,
    required String email,
    String provider = 'Google',
    required bool acceptedEula,
  }) async {
    if (!acceptedEula) {
      return const LocalStoreResult(ok: false, message: 'Accept Terms & Zero-Tolerance Policy to continue.');
    }
    final cleanName = name.trim().isEmpty ? 'Traveler' : name.trim();
    final cleanEmail = email.trim().isEmpty ? 'traveler@travel.local' : email.trim();
    userName = cleanName;
    userEmail = cleanEmail;
    authProvider = provider;
    acceptedTerms = true;
    isSignedIn = true;
    notifyListeners();
    await _save();
    return LocalStoreResult(ok: true, message: 'Welcome, $cleanName.');
  }

  Future<LocalStoreResult> updateProfile({
    required String name,
    required String email,
    String? bio,
  }) async {
    final cleanName = name.trim();
    final cleanEmail = email.trim();
    if (cleanName.isEmpty) {
      return const LocalStoreResult(ok: false, message: 'Display name cannot be empty.');
    }
    if (!cleanEmail.contains('@')) {
      return const LocalStoreResult(ok: false, message: 'Enter a valid email address.');
    }
    userName = cleanName.length > 50 ? cleanName.substring(0, 50) : cleanName;
    userEmail = cleanEmail;
    userBio = (bio ?? '').trim();
    notifyListeners();
    await _save();
    return const LocalStoreResult(ok: true, message: 'Profile updated.');
  }

  Future<void> signOut() async {
    isSignedIn = false;
    notifyListeners();
    await _save();
  }

  /// Implements Q1 & Q2: anonymizes user's uploads in shared folders,
  /// deletes sole-member folders, clears PII, and signs out.
  Future<LocalStoreResult> deleteAccountAndAnonymize() async {
    final uidToDrop = 'u-${userName.toLowerCase()}';
    for (var i = 0; i < media.length; i++) {
      final m = media[i];
      if (m.uploaderId == uidToDrop || m.uploaderName.toLowerCase() == userName.toLowerCase()) {
        media[i] = MediaItem(
          id: m.id,
          folderId: m.folderId,
          uploaderId: null, // Q1: anonymized
          uploaderName: 'Deleted User',
          mediaType: m.mediaType,
          caption: m.caption,
          assetPath: m.assetPath,
          blurhash: m.blurhash,
          durationMs: m.durationMs,
          sizeBytes: m.sizeBytes,
          createdAt: m.createdAt,
          deletedAt: m.deletedAt,
        );
      }
    }
    final soleIds = folders
        .where((f) => membersOf(f.id).length <= 1)
        .map((f) => f.id)
        .toList();
    for (final fid in soleIds) {
      folders.removeWhere((f) => f.id == fid);
      media.removeWhere((m) => m.folderId == fid);
      invites.remove(fid);
      folderMembers.remove(fid);
    }
    isSignedIn = false;
    acceptedTerms = false;
    userName = 'Traveler';
    userEmail = '';
    _recomputeFolderStats();
    notifyListeners();
    await _save();
    return const LocalStoreResult(
      ok: true,
      message: 'Account deleted. Shared uploads anonymized (Q1).',
    );
  }

  Future<LocalStoreResult> updateCaption(String mediaId, String caption) async {
    final idx = media.indexWhere((m) => m.id == mediaId);
    if (idx == -1) return const LocalStoreResult(ok: false, message: 'Item not found.');
    final m = media[idx];
    media[idx] = MediaItem(
      id: m.id,
      folderId: m.folderId,
      uploaderId: m.uploaderId,
      uploaderName: m.uploaderName,
      mediaType: m.mediaType,
      caption: caption.trim().isEmpty ? null : caption.trim(),
      assetPath: m.assetPath,
      blurhash: m.blurhash,
      durationMs: m.durationMs,
      sizeBytes: m.sizeBytes,
      createdAt: m.createdAt,
      deletedAt: m.deletedAt,
      hasPendingDeleteRequest: m.hasPendingDeleteRequest,
    );
    notifyListeners();
    await _save();
    return const LocalStoreResult(ok: true, message: 'Caption updated.');
  }

  Future<void> reportMedia(String mediaId, {String reason = 'other'}) async {
    reportCount++;
    reportLogs.insert(0, '$reason · item $mediaId');
    notifyListeners();
    await _save();
  }

  Future<void> blockAuthor(String authorName) async {
    blockedAuthors.add(authorName);
    notifyListeners();
    await _save();
  }

  Future<void> clearBlocked() async {
    blockedAuthors.clear();
    notifyListeners();
    await _save();
  }

  Future<InviteInfo> regenerateInvite(String folderId) async {
    final info = _generateInviteInfo();
    invites[folderId] = info;
    notifyListeners();
    await _save();
    return info;
  }

  void purgeExpiredTrash() {
    final cutoff = DateTime.now().subtract(kTrashRetention);
    media.removeWhere((m) => m.deletedAt != null && m.deletedAt!.isBefore(cutoff));
  }

  InviteInfo _generateInviteInfo() {
    final rng = Random.secure();
    final raw = List.generate(16, (_) => rng.nextInt(256));
    final hash = sha256.convert(raw).toString().substring(0, 12);
    return InviteInfo(
      tokenHash: '$hash…',
      expiresAt: DateTime.now().add(const Duration(days: 7)),
      usesCount: 0,
      maxUses: 20,
    );
  }

  void _recomputeFolderStats() {
    for (var i = 0; i < folders.length; i++) {
      final f = folders[i];
      final used = folderUsedBytes(f.id);
      final count = media.where((m) => m.folderId == f.id && !m.isTrashed).length;
      final reqIds = deletionRequests.where((r) => r.status == 'pending').map((r) => r.mediaId).toSet();
      for (var j = 0; j < media.length; j++) {
        final m = media[j];
        final pending = reqIds.contains(m.id);
        if (m.hasPendingDeleteRequest != pending) {
          media[j] = MediaItem(
            id: m.id,
            folderId: m.folderId,
            uploaderId: m.uploaderId,
            uploaderName: m.uploaderName,
            mediaType: m.mediaType,
            caption: m.caption,
            assetPath: m.assetPath,
            blurhash: m.blurhash,
            durationMs: m.durationMs,
            sizeBytes: m.sizeBytes,
            createdAt: m.createdAt,
            deletedAt: m.deletedAt,
            hasPendingDeleteRequest: pending,
          );
        }
      }
      folders[i] = Folder(
        id: f.id,
        ownerId: f.ownerId,
        title: f.title,
        description: f.description,
        bannerKey: f.bannerKey,
        bannerAsset: f.bannerAsset,
        tripStartDate: f.tripStartDate,
        tripEndDate: f.tripEndDate,
        quotaBytes: f.quotaBytes,
        usedBytes: used,
        role: activeRole,
        memberCount: membersOf(f.id).length,
        itemCount: count,
      );
    }
  }

  Map<String, dynamic> _folderToJson(Folder f) => {
        'id': f.id,
        'ownerId': f.ownerId,
        'title': f.title,
        'description': f.description,
        'bannerAsset': f.bannerAsset,
        'quotaBytes': f.quotaBytes,
        'usedBytes': f.usedBytes,
        'memberCount': f.memberCount,
        'itemCount': f.itemCount,
      };

  Folder _folderFromJson(Map<String, dynamic> j) => Folder(
        id: j['id'] as String,
        ownerId: j['ownerId'] as String,
        title: j['title'] as String,
        description: j['description'] as String?,
        bannerAsset: j['bannerAsset'] as String?,
        quotaBytes: j['quotaBytes'] as int,
        usedBytes: j['usedBytes'] as int,
        role: activeRole,
        memberCount: (j['memberCount'] as int?) ?? 1,
        itemCount: (j['itemCount'] as int?) ?? 0,
      );

  Map<String, dynamic> _mediaToJson(MediaItem m) => {
        'id': m.id,
        'folderId': m.folderId,
        'uploaderId': m.uploaderId,
        'uploaderName': m.uploaderName,
        'mediaType': m.mediaType.name,
        'caption': m.caption,
        'assetPath': m.assetPath,
        'durationMs': m.durationMs,
        'sizeBytes': m.sizeBytes,
        'createdAt': m.createdAt.toIso8601String(),
        'deletedAt': m.deletedAt?.toIso8601String(),
      };

  MediaItem _mediaFromJson(Map<String, dynamic> j) => MediaItem(
        id: j['id'] as String,
        folderId: j['folderId'] as String,
        uploaderId: j['uploaderId'] as String?,
        uploaderName: j['uploaderName'] as String,
        mediaType: j['mediaType'] == 'video' ? MediaType.video : MediaType.photo,
        caption: j['caption'] as String?,
        assetPath: j['assetPath'] as String?,
        durationMs: j['durationMs'] as int?,
        sizeBytes: j['sizeBytes'] as int,
        createdAt: DateTime.parse(j['createdAt'] as String),
        deletedAt: j['deletedAt'] == null ? null : DateTime.parse(j['deletedAt'] as String),
      );

  Map<String, dynamic> _reqToJson(DeletionRequest r) => {
        'id': r.id,
        'folderId': r.folderId,
        'mediaId': r.mediaId,
        'requestedByName': r.requestedByName,
        'reason': r.reason,
        'status': r.status,
      };

  DeletionRequest _reqFromJson(Map<String, dynamic> j) => DeletionRequest(
        id: j['id'] as String,
        folderId: j['folderId'] as String,
        mediaId: j['mediaId'] as String,
        requestedByName: j['requestedByName'] as String,
        reason: j['reason'] as String?,
        status: j['status'] as String,
      );
}
