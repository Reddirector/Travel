import 'package:flutter/material.dart';
import '../../core/models/domain.dart';
import '../../core/theme/travel_theme.dart';
import '../folder/folder_detail_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  // Replace with Supabase Riverpod provider once project credentials are linked.
  static final List<Folder> _seedFolders = [
    Folder(
      id: 'spiti',
      ownerId: 'demo-owner',
      title: 'Spiti Valley',
      description: 'Six days across Kunzum Pass, Chandratal nights, and cold mountain tea.',
      quotaBytes: 1024 * 1024 * 1024,
      usedBytes: 79 * 1024 * 1024,
      role: MemberRole.owner,
      memberCount: 3,
      itemCount: 6,
    ),
    Folder(
      id: 'goa',
      ownerId: 'demo-owner',
      title: 'South Goa',
      description: 'Monsoon scooter loops, quiet beaches, and late seafood dinners.',
      quotaBytes: 1024 * 1024 * 1024,
      usedBytes: 29 * 1024 * 1024,
      role: MemberRole.owner,
      memberCount: 2,
      itemCount: 2,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'SHARED ARCHIVE',
                          style: text.labelSmall?.copyWith(
                            color: TravelTheme.accent,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text('Trips', style: text.displaySmall),
                      ],
                    ),
                    IconButton.filledTonal(
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Free tier: up to 3 active folders (ADR-006).')),
                        );
                      },
                      icon: const Icon(Icons.add),
                      style: IconButton.styleFrom(
                        backgroundColor: TravelTheme.surface,
                        foregroundColor: TravelTheme.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Container(
                margin: const EdgeInsets.fromLTRB(20, 0, 20, 18),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: TravelTheme.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: TravelTheme.line),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Active folders: ${_seedFolders.length} / 3', style: text.bodySmall),
                        Text('Pool: 108 MB / 2.0 GB', style: text.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: const LinearProgressIndicator(
                        value: 0.054,
                        minHeight: 6,
                        backgroundColor: Color(0xFFE8E3DA),
                        color: TravelTheme.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverList.separated(
                itemCount: _seedFolders.length,
                separatorBuilder: (_, __) => const SizedBox(height: 16),
                itemBuilder: (context, index) {
                  final folder = _seedFolders[index];
                  return _TripCoverCard(
                    folder: folder,
                    gradient: index.isEven
                        ? const [Color(0xFF2D4C5B), Color(0xFF7D5B49), Color(0xFFD19B66)]
                        : const [Color(0xFF1D3C47), Color(0xFF3D7570), Color(0xFFD6B27C)],
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => FolderDetailScreen(folder: folder)),
                      );
                    },
                  );
                },
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      ),
    );
  }
}

class _TripCoverCard extends StatelessWidget {
  const _TripCoverCard({
    required this.folder,
    required this.gradient,
    required this.onTap,
  });

  final Folder folder;
  final List<Color> gradient;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final usedMb = (folder.usedBytes / (1024 * 1024)).round();
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        height: 200,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradient,
          ),
          boxShadow: const [
            BoxShadow(color: Color(0x1A171614), blurRadius: 24, offset: Offset(0, 10)),
          ],
        ),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x1A0C0C0E), Color(0xD80C0C0E)],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0x7A0C0C0E),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$usedMb MB / 1 GB',
                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    folder.title,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${folder.memberCount} contributors · ${folder.itemCount} items',
                    style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
