import 'package:flutter/material.dart';
import '../../core/models/domain.dart';
import '../../core/theme/travel_theme.dart';
import '../viewer/media_viewer_screen.dart';

class FolderDetailScreen extends StatefulWidget {
  const FolderDetailScreen({super.key, required this.folder});

  final Folder folder;

  @override
  State<FolderDetailScreen> createState() => _FolderDetailScreenState();
}

class _FolderDetailScreenState extends State<FolderDetailScreen> {
  String _activeTab = 'all';

  late final List<MediaItem> _items = [
    MediaItem(
      id: 'm1',
      folderId: widget.folder.id,
      uploaderId: 'u1',
      uploaderName: 'Adi',
      mediaType: MediaType.photo,
      caption: 'Sunrise over Key Monastery before the buses arrived.',
      sizeBytes: 420000,
      createdAt: DateTime(2026, 10, 13),
    ),
    MediaItem(
      id: 'm2',
      folderId: widget.folder.id,
      uploaderId: 'u2',
      uploaderName: 'Rohan',
      mediaType: MediaType.video,
      caption: 'Wind howling near Kunzum Pass.',
      durationMs: 42000,
      sizeBytes: 34000000,
      createdAt: DateTime(2026, 10, 14),
    ),
    MediaItem(
      id: 'm3',
      folderId: widget.folder.id,
      uploaderId: 'u3',
      uploaderName: 'Meera',
      mediaType: MediaType.photo,
      caption: 'Chandratal reflection at 6:10 AM.',
      sizeBytes: 360000,
      createdAt: DateTime(2026, 10, 15),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final visible = _items.where((m) {
      if (_activeTab == 'photo') return m.mediaType == MediaType.photo;
      if (_activeTab == 'video') return m.mediaType == MediaType.video;
      if (_activeTab == 'trash') return m.isTrashed;
      return !m.isTrashed;
    }).toList();

    final usedMb = (widget.folder.usedBytes / (1024 * 1024)).round();

    return Scaffold(
      floatingActionButton: widget.folder.canUpload
          ? FloatingActionButton.extended(
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Upload queue uses background_downloader + R2 multipart (max 1 min / 50 MB).'),
                  ),
                );
              },
              backgroundColor: TravelTheme.accent,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: const Text('Upload'),
            )
          : null,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 210,
            pinned: true,
            backgroundColor: const Color(0xFF2D4C5B),
            foregroundColor: Colors.white,
            actions: [
              IconButton(
                tooltip: 'Invite Link (7d / 20 uses)',
                icon: const Icon(Icons.link),
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Link-only invite generated (SHA-256 hash stored in DB).')),
                  );
                },
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              title: Text(widget.folder.title, style: const TextStyle(fontSize: 18)),
              background: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF2D4C5B), Color(0xFF7D5B49), Color(0xFFD19B66)],
                  ),
                ),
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
                  if (widget.folder.description != null)
                    Text(widget.folder.description!, style: const TextStyle(fontSize: 13, color: TravelTheme.inkMuted)),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('${widget.folder.memberCount} contributors · ${visible.length} items',
                          style: const TextStyle(fontSize: 12, color: TravelTheme.inkMuted)),
                      Text('Quota: $usedMb MB / 1 GB',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: widget.folder.usedFraction,
                      minHeight: 6,
                      backgroundColor: const Color(0xFFE8E3DA),
                      color: TravelTheme.accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  _chip('all', 'All'),
                  _chip('photo', 'Photos'),
                  _chip('video', 'Videos'),
                  if (widget.folder.isOwner) ...[
                    _chip('requests', 'Requests'),
                    _chip('trash', '24h Trash'),
                  ],
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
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
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => MediaViewerScreen(
                          item: item,
                          isOwner: widget.folder.isOwner,
                        ),
                      ),
                    );
                  },
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: item.isVideo
                            ? const [Color(0xFF1F2F38), Color(0xFF58798A)]
                            : const [Color(0xFF304352), Color(0xFFD7A671)],
                      ),
                    ),
                    child: item.isVideo
                        ? Align(
                            alignment: Alignment.bottomRight,
                            child: Container(
                              margin: const EdgeInsets.all(6),
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xB00C0C0E),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '▶ 0:${((item.durationMs ?? 0) ~/ 1000).toString().padLeft(2, '0')}',
                                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                              ),
                            ),
                          )
                        : null,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String key, String label) {
    final active = _activeTab == key;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: active,
        selectedColor: TravelTheme.ink,
        labelStyle: TextStyle(color: active ? Colors.white : TravelTheme.inkMuted, fontSize: 12),
        onSelected: (_) => setState(() => _activeTab = key),
      ),
    );
  }
}
