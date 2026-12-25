import 'package:flutter/material.dart';
import '../../core/models/domain.dart';
import '../../core/theme/travel_theme.dart';

class MediaViewerScreen extends StatelessWidget {
  const MediaViewerScreen({
    super.key,
    required this.item,
    required this.isOwner,
  });

  final MediaItem item;
  final bool isOwner;

  @override
  Widget build(BuildContext context) {
    final sizeMb = (item.sizeBytes / (1024 * 1024)).toStringAsFixed(1);
    return Scaffold(
      backgroundColor: TravelTheme.viewerBg,
      appBar: AppBar(
        backgroundColor: TravelTheme.viewerBg,
        foregroundColor: Colors.white,
        actions: [
          // Apple Guideline 1.2: Report & Block accessible within 2 taps.
          IconButton(
            tooltip: 'Report media',
            icon: const Icon(Icons.flag_outlined),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Submitted ModerationReport.')),
              );
            },
          ),
          IconButton(
            tooltip: 'Block contributor',
            icon: const Icon(Icons.block),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Blocked ${item.displayAuthor}.')),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: InteractiveViewer(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: item.isVideo
                        ? const [Color(0xFF1F2F38), Color(0xFF58798A)]
                        : const [Color(0xFF304352), Color(0xFFD7A671)],
                  ),
                ),
                child: item.isVideo
                    ? const Center(child: Icon(Icons.play_circle_outline, color: Colors.white, size: 68))
                    : null,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.caption ?? 'Shared trip moment',
                  style: const TextStyle(color: Colors.white, fontSize: 18),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(item.displayAuthor, style: const TextStyle(color: Color(0xFFAAA49B), fontSize: 12)),
                    Text('$sizeMb MB', style: const TextStyle(color: Color(0xFFAAA49B), fontSize: 12)),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Color(0x33FFFFFF)),
                        ),
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Queued original download to device gallery.')),
                          );
                        },
                        child: const Text('Save to Phone'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: TravelTheme.accent),
                        onPressed: () {
                          final msg = isOwner
                              ? 'Moved to 24h Trash (auto-purges after 24h).'
                              : 'DeletionRequest sent to folder admin (ADR-010).';
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                        },
                        child: Text(isOwner ? 'Move to 24h Trash' : 'Request Deletion'),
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
  }
}
