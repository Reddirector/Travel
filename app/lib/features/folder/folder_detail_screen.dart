import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/models/domain.dart';
import '../../core/storage/local_travel_store.dart';
import '../../core/theme/travel_theme.dart';
import '../viewer/media_viewer_screen.dart';

class FolderDetailScreen extends StatefulWidget {
  const FolderDetailScreen({super.key, required this.store, required this.folderId});

  final LocalTravelStore store;
  final String folderId;

  @override
  State<FolderDetailScreen> createState() => _FolderDetailScreenState();
}

class _FolderDetailScreenState extends State<FolderDetailScreen> {
  String _activeTab = 'all';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    // Brief skeleton shimmer so loading state is visibly polished.
    Timer(const Duration(milliseconds: 280), () {
      if (mounted) setState(() => _loading = false);
    });
  }

  String _fmtBytes(int bytes) {
    final mb = bytes / (1024 * 1024);
    if (mb < 1) return '${(bytes / 1024).round()} KB';
    return '${mb.toStringAsFixed(1)} MB';
  }

  void _toast(String msg, {required bool ok}) => TravelTheme.showMessage(context, msg, ok: ok);

  void _openUploadSheet(BuildContext context, Folder folder) {
    final captionCtrl = TextEditingController();
    String selected = 'photo';
    String stage = 'idle'; // idle | compressing | uploading | success | error
    String statusMsg = '';
    double progress = 0;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: TravelTheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          Future<void> startUpload() async {
            setSheet(() {
              stage = 'compressing';
              progress = 0.28;
              statusMsg = selected == 'photo' ? 'Compressing to 1440px WebP…' : 'Transcoding 1080p @ 4 Mbps…';
            });
            await Future<void>.delayed(const Duration(milliseconds: 420));

            setSheet(() {
              stage = 'uploading';
              progress = 0.72;
              statusMsg = 'Checking quota & saving locally…';
            });
            await Future<void>.delayed(const Duration(milliseconds: 350));

            final res = await widget.store.addMedia(
              folderId: folder.id,
              mediaType: selected == 'photo' ? MediaType.photo : MediaType.video,
              sizeBytes: selected == 'photo'
                  ? 350 * 1024
                  : selected == 'video_ok'
                      ? 9 * 1024 * 1024
                      : 22 * 1024 * 1024,
              durationMs: selected == 'photo'
                  ? null
                  : selected == 'video_ok'
                      ? 12000
                      : 25000,
              caption: captionCtrl.text,
            );

            setSheet(() {
              progress = res.ok ? 1.0 : 0.0;
              stage = res.ok ? 'success' : 'error';
              statusMsg = res.message;
            });

            if (res.ok) {
              await Future<void>.delayed(const Duration(milliseconds: 650));
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) _toast(res.message, ok: true);
            }
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(20, 14, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(color: const Color(0xFFD1D5D1), borderRadius: BorderRadius.circular(999)),
                  ),
                ),
                Text('Upload to ${folder.title}', style: Theme.of(ctx).textTheme.headlineMedium),
                const SizedBox(height: 6),
                const Text(
                  'Free caps: 250 MB/folder, max 15 s / 15 MB compressed video.',
                  style: TextStyle(fontSize: 12, color: TravelTheme.inkMuted),
                ),
                const SizedBox(height: 14),
                if (stage == 'idle') ...[
                  DropdownButtonFormField<String>(
                    initialValue: selected,
                    decoration: const InputDecoration(labelText: 'Media sample', border: OutlineInputBorder()),
                    items: const [
                      DropdownMenuItem(value: 'photo', child: Text('Photo (WebP ~350 KB)')),
                      DropdownMenuItem(value: 'video_ok', child: Text('Short Video — 12s (9 MB)')),
                      DropdownMenuItem(value: 'video_big', child: Text('Video — 25s (22 MB, over cap)')),
                    ],
                    onChanged: (v) => setSheet(() => selected = v ?? 'photo'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: captionCtrl,
                    decoration: const InputDecoration(labelText: 'Caption / context', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: TravelTheme.accent, padding: const EdgeInsets.all(14)),
                    onPressed: startUpload,
                    child: const Text('Compress & Save'),
                  ),
                ] else if (stage == 'compressing' || stage == 'uploading') ...[
                  const SizedBox(height: 8),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: progress),
                    duration: const Duration(milliseconds: 350),
                    builder: (_, val, __) => ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: val,
                        minHeight: 8,
                        backgroundColor: const Color(0xFFE3E7E4),
                        color: TravelTheme.accent,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                      const SizedBox(width: 10),
                      Text(statusMsg, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                    ],
                  ),
                  const SizedBox(height: 12),
                ] else if (stage == 'success') ...[
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Column(
                      children: [
                        Icon(Icons.check_circle, color: TravelTheme.ok, size: 52),
                        SizedBox(height: 8),
                        Text('Saved successfully!', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                      ],
                    ),
                  ),
                ] else ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: TravelTheme.danger.withValues(alpha: 0.45)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline, color: TravelTheme.danger),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            statusMsg,
                            style: const TextStyle(color: TravelTheme.danger, fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => setSheet(() => stage = 'idle'),
                    child: const Text('Try Different File'),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  void _openBannerPicker(BuildContext context, Folder folder) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: TravelTheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(color: const Color(0xFFD1D5D1), borderRadius: BorderRadius.circular(999)),
              ),
            ),
            Text('Change Group Banner', style: Theme.of(ctx).textTheme.headlineMedium),
            const SizedBox(height: 6),
            const Text(
              'Pick a cover photo for this group folder.',
              style: TextStyle(fontSize: 12, color: TravelTheme.inkMuted),
            ),
            const SizedBox(height: 14),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: LocalTravelStore.availableBanners.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 1.25,
              ),
              itemBuilder: (_, i) {
                final asset = LocalTravelStore.availableBanners[i];
                final active = asset == folder.bannerAsset;
                return GestureDetector(
                  onTap: () async {
                    final res = await widget.store.updateFolderBanner(folder.id, asset);
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (mounted) _toast(res.message, ok: res.ok);
                  },
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: active ? TravelTheme.accent : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(asset, fit: BoxFit.cover),
                        if (active)
                          const Positioned(
                            top: 4,
                            right: 4,
                            child: CircleAvatar(
                              radius: 10,
                              backgroundColor: TravelTheme.accent,
                              child: Icon(Icons.check, color: Colors.white, size: 12),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openFolderSettings(BuildContext context, Folder folder) {
    final titleCtrl = TextEditingController(text: folder.title);
    final descCtrl = TextEditingController(text: folder.description ?? '');
    final memberCtrl = TextEditingController();
    MemberRole memberRole = MemberRole.editor;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: TravelTheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => ListenableBuilder(
          listenable: widget.store,
          builder: (ctx, _) {
            final members = widget.store.membersOf(folder.id);
            return Padding(
              padding: EdgeInsets.fromLTRB(20, 14, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(color: const Color(0xFFD1D5D1), borderRadius: BorderRadius.circular(999)),
                      ),
                    ),
                    Text('Folder Settings', style: Theme.of(ctx).textTheme.headlineMedium),
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleCtrl,
                      enabled: widget.store.isOwner,
                      maxLength: 50,
                      decoration: const InputDecoration(labelText: 'Title (max 50 chars)', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: descCtrl,
                      enabled: widget.store.isOwner,
                      maxLength: 200,
                      decoration: const InputDecoration(labelText: 'Description', border: OutlineInputBorder()),
                    ),
                    if (widget.store.isOwner) ...[
                      const SizedBox(height: 8),
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: TravelTheme.ink),
                        onPressed: () async {
                          final res = await widget.store.updateFolderDetails(
                            folderId: folder.id,
                            title: titleCtrl.text,
                            description: descCtrl.text,
                          );
                          if (mounted) _toast(res.message, ok: res.ok);
                        },
                        child: const Text('Save Changes'),
                      ),
                    ],
                    const Divider(height: 28),
                    Text('Members (${members.length})',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    ...members.map(
                      (m) => ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          radius: 15,
                          backgroundColor: m.role == MemberRole.owner ? TravelTheme.accent : TravelTheme.paper,
                          child: Text(m.name[0].toUpperCase(),
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                        ),
                        title: Text(m.name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
                        subtitle: Text(m.role.name, style: const TextStyle(fontSize: 11, color: TravelTheme.inkMuted)),
                        trailing: (widget.store.isOwner && m.role != MemberRole.owner)
                            ? IconButton(
                                icon: const Icon(Icons.person_remove_outlined, size: 18),
                                onPressed: () async {
                                  final res = await widget.store.removeMember(folderId: folder.id, name: m.name);
                                  if (mounted) _toast(res.message, ok: res.ok);
                                },
                              )
                            : null,
                      ),
                    ),
                    if (widget.store.isOwner) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: memberCtrl,
                              decoration: const InputDecoration(
                                isDense: true,
                                labelText: 'Add member name',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          DropdownButton<MemberRole>(
                            value: memberRole,
                            items: const [
                              DropdownMenuItem(value: MemberRole.editor, child: Text('editor')),
                              DropdownMenuItem(value: MemberRole.viewer, child: Text('viewer')),
                            ],
                            onChanged: (v) => setSheet(() => memberRole = v ?? MemberRole.editor),
                          ),
                          IconButton.filled(
                            style: IconButton.styleFrom(backgroundColor: TravelTheme.accent),
                            icon: const Icon(Icons.person_add, color: Colors.white, size: 18),
                            onPressed: () async {
                              final res = await widget.store.addMember(
                                folderId: folder.id,
                                name: memberCtrl.text,
                                role: memberRole,
                              );
                              if (res.ok) memberCtrl.clear();
                              if (mounted) _toast(res.message, ok: res.ok);
                            },
                          ),
                        ],
                      ),
                      const Divider(height: 28),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: TravelTheme.accent,
                          side: const BorderSide(color: TravelTheme.accent),
                        ),
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text('Delete Folder'),
                        onPressed: () async {
                          final res = await widget.store.deleteFolder(folder.id);
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted && res.ok) {
                            Navigator.pop(context);
                            _toast(res.message, ok: true);
                          }
                        },
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _openInviteSheet(BuildContext context, Folder folder) {
    final invite = widget.store.invites[folder.id];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: TravelTheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(color: const Color(0xFFD1D5D1), borderRadius: BorderRadius.circular(999)),
              ),
            ),
            Text('Invite via Link', style: Theme.of(ctx).textTheme.headlineMedium),
            const SizedBox(height: 6),
            Text(
              'Link-only MVP (ADR-009). DB stores SHA-256 hash: ${invite?.tokenHash ?? "—"}',
              style: const TextStyle(fontSize: 12, color: TravelTheme.inkMuted),
            ),
            const SizedBox(height: 8),
            Text(
              'Expires in 7 days · ${invite?.usesCount ?? 0} / ${invite?.maxUses ?? 20} uses',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 14),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: TravelTheme.accent, padding: const EdgeInsets.all(14)),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: 'https://reddirector.github.io/Travel/?join=${folder.id}'));
                Navigator.pop(ctx);
                _toast('Invite link copied to clipboard.', ok: true);
              },
              child: const Text('Copy Invite Link'),
            ),
            if (widget.store.isOwner) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () async {
                  await widget.store.regenerateInvite(folder.id);
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) _toast('Old link revoked; new hash generated.', ok: true);
                },
                child: const Text('Revoke & Regenerate'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final folder = widget.store.folders.where((f) => f.id == widget.folderId).firstOrNull;
        if (folder == null) return const Scaffold(body: Center(child: Text('Folder not found.')));

        final visible = widget.store.visibleMedia(folder.id, filter: _activeTab);
        final requests = widget.store.pendingRequests(folder.id);
        final trash = widget.store.visibleMedia(folder.id, filter: 'trash');

        return Scaffold(
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _openUploadSheet(context, folder),
            backgroundColor: TravelTheme.accent,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: const Text('Upload'),
          ),
          body: CustomScrollView(
            slivers: [
              SliverAppBar(
                expandedHeight: 204,
                pinned: true,
                backgroundColor: const Color(0xFF153B30),
                foregroundColor: Colors.white,
                actions: [
                  IconButton(
                    tooltip: 'Change Banner',
                    icon: const Icon(Icons.wallpaper_outlined),
                    onPressed: () => _openBannerPicker(context, folder),
                  ),
                  IconButton(
                    tooltip: 'Invite Link',
                    icon: const Icon(Icons.link),
                    onPressed: () => _openInviteSheet(context, folder),
                  ),
                  IconButton(
                    tooltip: 'Folder Settings & Members',
                    icon: const Icon(Icons.settings_outlined),
                    onPressed: () => _openFolderSettings(context, folder),
                  ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  title: Text(
                    folder.title,
                    style: const TextStyle(fontSize: 18, color: Colors.white, fontWeight: FontWeight.w600),
                  ),
                  background: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (folder.bannerAsset != null)
                        Image.asset(
                          folder.bannerAsset!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF153B30)),
                        ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x550C0C0E), Color(0x180C0C0E), Color(0xDD0C0C0E)],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Container(
                  color: TravelTheme.surface,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (folder.description != null)
                        Text(folder.description!, style: const TextStyle(fontSize: 13, color: TravelTheme.inkMuted)),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${folder.memberCount} members · ${folder.itemCount} items',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, color: TravelTheme.inkMuted),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              '${_fmtBytes(folder.usedBytes)} / 250 MB',
                              textAlign: TextAlign.right,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: folder.usedFraction),
                        duration: const Duration(milliseconds: 360),
                        builder: (_, val, __) => ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: val,
                            minHeight: 6,
                            backgroundColor: const Color(0xFFE3E7E4),
                            color: folder.usedFraction > 0.85 ? TravelTheme.warn : TravelTheme.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      _chip('all', 'All'),
                      _chip('photo', 'Photos'),
                      _chip('video', 'Videos'),
                      if (widget.store.isOwner) ...[
                        _chip('requests', requests.isEmpty ? 'Requests' : 'Requests (${requests.length})'),
                        _chip('trash', trash.isEmpty ? '24h Trash' : 'Trash (${trash.length})'),
                      ],
                    ],
                  ),
                ),
              ),
              if (_loading)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  sliver: SliverGrid.builder(
                    itemCount: 6,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 2,
                      mainAxisSpacing: 2,
                    ),
                    itemBuilder: (_, __) => const ColoredBox(color: Color(0xFFE6E4DE)),
                  ),
                )
              else if (_activeTab == 'requests')
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
                  sliver: SliverList.separated(
                    itemCount: requests.isEmpty ? 1 : requests.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      if (requests.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.all(28),
                          child: Center(
                            child: Text(
                              'No pending deletion requests.',
                              style: TextStyle(color: TravelTheme.inkMuted),
                            ),
                          ),
                        );
                      }
                      final r = requests[i];
                      final item = widget.store.media.where((m) => m.id == r.mediaId).firstOrNull;
                      return Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: const BorderSide(color: TravelTheme.line),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              if (item?.assetPath != null)
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.asset(item!.assetPath!, width: 56, height: 56, fit: BoxFit.cover),
                                ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${r.requestedByName} requested deletion',
                                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                    if (r.reason != null)
                                      Text(r.reason!, style: const TextStyle(fontSize: 12, color: TravelTheme.inkMuted)),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        FilledButton(
                                          style: FilledButton.styleFrom(
                                            backgroundColor: TravelTheme.accent,
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                            minimumSize: Size.zero,
                                          ),
                                          onPressed: () {
                                            widget.store.approveRequest(r.id);
                                            _toast('Approved → moved to 24h Trash.', ok: true);
                                          },
                                          child: const Text('Approve', style: TextStyle(fontSize: 12)),
                                        ),
                                        const SizedBox(width: 8),
                                        OutlinedButton(
                                          style: OutlinedButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                            minimumSize: Size.zero,
                                          ),
                                          onPressed: () {
                                            widget.store.ignoreRequest(r.id);
                                            _toast('Request ignored.', ok: true);
                                          },
                                          child: const Text('Ignore', style: TextStyle(fontSize: 12)),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                )
              else if (_activeTab == 'trash')
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
                  sliver: SliverList.separated(
                    itemCount: trash.isEmpty ? 1 : trash.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      if (trash.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.all(28),
                          child: Center(
                            child: Text(
                              'Trash is empty. Soft-deleted items auto-purge after 24h.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: TravelTheme.inkMuted),
                            ),
                          ),
                        );
                      }
                      final item = trash[i];
                      return Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: const BorderSide(color: TravelTheme.line),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              if (item.assetPath != null)
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.asset(item.assetPath!, width: 56, height: 56, fit: BoxFit.cover),
                                ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(item.caption ?? 'Media item',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                    Text('${_fmtBytes(item.sizeBytes)} · auto-purges in 24h',
                                        style: const TextStyle(fontSize: 11.5, color: TravelTheme.inkMuted)),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        FilledButton(
                                          style: FilledButton.styleFrom(
                                            backgroundColor: TravelTheme.ok,
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            minimumSize: Size.zero,
                                          ),
                                          onPressed: () {
                                            widget.store.restoreFromTrash(item.id);
                                            _toast('Restored to folder.', ok: true);
                                          },
                                          child: const Text('Restore', style: TextStyle(fontSize: 12)),
                                        ),
                                        const SizedBox(width: 8),
                                        OutlinedButton(
                                          style: OutlinedButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            minimumSize: Size.zero,
                                          ),
                                          onPressed: () {
                                            widget.store.hardDelete(item.id);
                                            _toast('Deleted permanently. Quota freed.', ok: true);
                                          },
                                          child: const Text('Delete', style: TextStyle(fontSize: 12)),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(2, 0, 2, 90),
                  sliver: SliverGrid.builder(
                    itemCount: visible.length,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 2,
                      mainAxisSpacing: 2,
                    ),
                    itemBuilder: (context, index) {
                      final item = visible[index];
                      return InkWell(
                        onTap: () => Navigator.of(context).push(
                          PageRouteBuilder(
                            transitionDuration: const Duration(milliseconds: 240),
                            pageBuilder: (_, __, ___) => MediaViewerScreen(store: widget.store, mediaId: item.id),
                            transitionsBuilder: (_, anim, __, child) => FadeTransition(opacity: anim, child: child),
                          ),
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Hero(
                              tag: 'media-${item.id}',
                              child: item.assetPath != null
                                  ? Image.asset(
                                      item.assetPath!,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF153B30)),
                                    )
                                  : const ColoredBox(color: Color(0xFF153B30)),
                            ),
                            if (item.hasPendingDeleteRequest)
                              Positioned(
                                top: 6,
                                left: 6,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: TravelTheme.warn,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    'DEL REQ',
                                    style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ),
                            if (item.isVideo)
                              Positioned(
                                right: 6,
                                bottom: 6,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xB80C0C0E),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '▶ 0:${((item.durationMs ?? 0) ~/ 1000).toString().padLeft(2, '0')}',
                                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _chip(String key, String label) {
    final active = _activeTab == key;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: active,
        checkmarkColor: Colors.white,
        selectedColor: TravelTheme.accent,
        backgroundColor: TravelTheme.surface,
        labelStyle: TextStyle(color: active ? Colors.white : TravelTheme.ink, fontSize: 12, fontWeight: FontWeight.w500),
        onSelected: (_) => setState(() => _activeTab = key),
      ),
    );
  }
}
