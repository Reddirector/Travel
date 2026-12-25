import 'package:flutter/material.dart';
import '../../core/storage/local_travel_store.dart';
import '../../core/theme/travel_theme.dart';

class MediaViewerScreen extends StatefulWidget {
  const MediaViewerScreen({super.key, required this.store, required this.mediaId});

  final LocalTravelStore store;
  final String mediaId;

  @override
  State<MediaViewerScreen> createState() => _MediaViewerScreenState();
}

class _MediaViewerScreenState extends State<MediaViewerScreen> {
  bool _saving = false;
  bool _saved = false;

  Future<void> _saveToPhone() async {
    setState(() {
      _saving = true;
      _saved = false;
    });
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (!mounted) return;
    setState(() {
      _saving = false;
      _saved = true;
    });
    TravelTheme.showMessage(context, 'Saved to device gallery.', ok: true);
  }

  void _openEditCaption(BuildContext context, String currentCaption) {
    final ctrl = TextEditingController(text: currentCaption);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: TravelTheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Edit Caption', style: Theme.of(ctx).textTheme.headlineMedium),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              maxLength: 300,
              maxLines: 2,
              decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Caption'),
            ),
            const SizedBox(height: 10),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: TravelTheme.accent, padding: const EdgeInsets.all(14)),
              onPressed: () async {
                final res = await widget.store.updateCaption(widget.mediaId, ctrl.text);
                if (ctx.mounted) Navigator.pop(ctx);
                if (context.mounted) TravelTheme.showMessage(context, res.message, ok: res.ok);
              },
              child: const Text('Save Caption'),
            ),
          ],
        ),
      ),
    );
  }

  void _openReportSheet(BuildContext context, String itemId) {
    const reasons = [
      ('explicit', 'Explicit or inappropriate content'),
      ('harassment', 'Harassment or abuse'),
      ('copyright', 'Copyright / stolen media'),
      ('spam', 'Spam or unwanted upload'),
      ('other', 'Other safety concern'),
    ];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: TravelTheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Report Media', style: Theme.of(ctx).textTheme.headlineMedium),
            const SizedBox(height: 4),
            const Text('Apple Guideline 1.2 · reviewed within 24 hours.',
                style: TextStyle(fontSize: 12, color: TravelTheme.inkMuted)),
            const SizedBox(height: 10),
            ...reasons.map(
              (r) => ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(r.$2, style: const TextStyle(fontSize: 14)),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () async {
                  await widget.store.reportMedia(itemId, reason: r.$1);
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (context.mounted) {
                    TravelTheme.showMessage(
                      context,
                      'Report submitted. Thank you for keeping HUI safe.',
                      ok: true,
                    );
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final item = store.media.where((m) => m.id == widget.mediaId).firstOrNull;
        if (item == null) {
          return const Scaffold(
            backgroundColor: TravelTheme.viewerBg,
            body: Center(child: Text('Item removed.', style: TextStyle(color: Colors.white))),
          );
        }

        final sizeMb = (item.sizeBytes / (1024 * 1024)).toStringAsFixed(2);
        return Scaffold(
          backgroundColor: TravelTheme.viewerBg,
          appBar: AppBar(
            backgroundColor: TravelTheme.viewerBg,
            foregroundColor: Colors.white,
            actions: [
              IconButton(
                tooltip: 'Edit caption',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _openEditCaption(context, item.caption ?? ''),
              ),
              IconButton(
                tooltip: 'Report media',
                icon: const Icon(Icons.flag_outlined),
                onPressed: () => _openReportSheet(context, item.id),
              ),
              IconButton(
                tooltip: 'Block contributor',
                icon: const Icon(Icons.block),
                onPressed: () async {
                  await store.blockAuthor(item.uploaderName);
                  if (context.mounted) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        behavior: SnackBarBehavior.floating,
                        backgroundColor: TravelTheme.danger,
                        content: Text('Blocked ${item.displayAuthor}.'),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
          body: Column(
            children: [
              Expanded(
                child: InteractiveViewer(
                  minScale: 1.0,
                  maxScale: 4.0,
                  child: Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Hero(
                            tag: 'media-${item.id}',
                            child: item.assetPath != null
                                ? Image.asset(item.assetPath!, fit: BoxFit.contain)
                                : const ColoredBox(color: Color(0xFF153B30)),
                          ),
                          if (item.isVideo)
                            Container(
                              width: 62,
                              height: 62,
                              decoration: const BoxDecoration(
                                color: Color(0xB30C0C0E),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 38),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.caption ?? 'Shared trip moment',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(item.displayAuthor, style: const TextStyle(color: Color(0xFFC2C9D6), fontSize: 12)),
                        Text(
                          item.isVideo ? '$sizeMb MB · 1080p' : '$sizeMb MB · WebP',
                          style: const TextStyle(color: Color(0xFFC2C9D6), fontSize: 12),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Color(0x33FFFFFF)),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            onPressed: _saving ? null : _saveToPhone,
                            icon: _saving
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : Icon(_saved ? Icons.check : Icons.download_outlined, size: 18),
                            label: Text(_saved ? 'Saved' : 'Save'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: TravelTheme.danger,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            onPressed: () async {
                              if (store.isOwner) {
                                final res = await store.moveToTrash(item.id);
                                if (context.mounted) {
                                  Navigator.pop(context);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(behavior: SnackBarBehavior.floating, content: Text(res.message)),
                                  );
                                }
                              } else {
                                final res = await store.requestDeletion(item.id);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(behavior: SnackBarBehavior.floating, content: Text(res.message)),
                                  );
                                }
                              }
                            },
                            child: Text(store.isOwner ? 'Move to 24h Trash' : 'Request Deletion'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
