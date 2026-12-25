import 'package:flutter/material.dart';
import '../../core/models/domain.dart';
import '../../core/storage/local_travel_store.dart';
import '../../core/theme/travel_theme.dart';
import '../../core/widgets/transitions.dart';
import '../folder/folder_detail_screen.dart';
import '../settings/settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store});

  final LocalTravelStore store;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _navIndex = 0; // 0 = Trips, 1 = Activity, 2 = Settings
  String _searchQuery = '';

  String _fmtBytes(int bytes) {
    final mb = bytes / (1024 * 1024);
    if (mb < 1) return '${(bytes / 1024).round()} KB';
    return '${mb.toStringAsFixed(1)} MB';
  }

  void _toast(String msg, {bool ok = true}) => TravelTheme.showMessage(context, msg, ok: ok);

  void _openCreateFolder() {
    final store = widget.store;
    if (store.folders.length >= kMaxActiveFolders) {
      _toast('Free tier allows up to $kMaxActiveFolders active folders.', ok: false);
      return;
    }
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String selectedBanner = LocalTravelStore.availableBanners.first;
    String? titleError;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('New trip folder', style: Theme.of(ctx).textTheme.headlineMedium),
              const SizedBox(height: 12),
              TextField(
                controller: titleCtrl,
                maxLength: 50,
                decoration: InputDecoration(
                  labelText: 'Title (max 50 chars)',
                  errorText: titleError,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (_) {
                  if (titleError != null) setSheet(() => titleError = null);
                },
              ),
              const SizedBox(height: 8),
              TextField(
                controller: descCtrl,
                maxLength: 160,
                decoration: const InputDecoration(labelText: 'Description', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 58,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: LocalTravelStore.availableBanners.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final asset = LocalTravelStore.availableBanners[i];
                    final selected = asset == selectedBanner;
                    return GestureDetector(
                      onTap: () => setSheet(() => selectedBanner = asset),
                      child: Container(
                        width: 82,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: selected ? TravelTheme.accent : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Image.asset(asset, fit: BoxFit.cover),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: TravelTheme.accent, padding: const EdgeInsets.all(14)),
                onPressed: () async {
                  if (titleCtrl.text.trim().isEmpty) {
                    setSheet(() => titleError = 'Enter a folder title');
                    return;
                  }
                  final res = await store.createFolder(
                    title: titleCtrl.text,
                    description: descCtrl.text,
                    bannerAsset: selectedBanner,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) _toast(res.message, ok: res.ok);
                },
                child: const Text('Create', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTripsTab(BuildContext context, bool isDark) {
    final store = widget.store;
    final lineColor = isDark ? TravelTheme.darkLine : TravelTheme.line;
    final muted = isDark ? TravelTheme.darkInkMuted : TravelTheme.inkMuted;
    final surface = isDark ? TravelTheme.darkSurface : TravelTheme.surface;
    final usedBytes = store.totalUsedBytes();
    final filtered = store.folders.where((f) {
      if (_searchQuery.trim().isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return f.title.toLowerCase().contains(q) || (f.description ?? '').toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: _openCreateFolder,
        backgroundColor: TravelTheme.accent,
        foregroundColor: Colors.white,
        tooltip: 'New Trip Folder',
        child: const Icon(Icons.add),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Bluesky/WhatsApp crisp top bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text('HUI', style: Theme.of(context).textTheme.displaySmall),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(999)),
                    child: Text(
                      '${_fmtBytes(usedBytes)} / 500 MB',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: muted),
                    ),
                  ),
                ],
              ),
            ),
            // Search bar (WhatsApp-style pill)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
              child: TextField(
                onChanged: (v) => setState(() => _searchQuery = v),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Search trip folders',
                  hintStyle: TextStyle(fontSize: 13.5, color: muted),
                  prefixIcon: Icon(Icons.search, size: 19, color: muted),
                  filled: true,
                  fillColor: surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            Divider(height: 1, color: lineColor),
            // Flat WhatsApp-style folder list
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.folder_open_rounded, size: 44, color: muted),
                            const SizedBox(height: 10),
                            Text(
                              _searchQuery.trim().isEmpty
                                  ? 'No trip folders yet.'
                                  : 'No folders match "$_searchQuery".',
                              style: TextStyle(color: muted, fontSize: 14),
                            ),
                            if (_searchQuery.trim().isEmpty) ...[
                              const SizedBox(height: 14),
                              FilledButton.icon(
                                style: FilledButton.styleFrom(backgroundColor: TravelTheme.accent),
                                onPressed: _openCreateFolder,
                                icon: const Icon(Icons.add, size: 18),
                                label: const Text('Create your first folder'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => Divider(height: 1, indent: 82, color: lineColor),
                      itemBuilder: (context, index) {
                        final folder = filtered[index];
                        final members = store.membersOf(folder.id);
                        return InkWell(
                          onTap: () => Navigator.of(context).push(
                            TravelPageRoute(
                              builder: (_) => FolderDetailScreen(store: store, folderId: folder.id),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: SizedBox(
                                    width: 56,
                                    height: 56,
                                    child: folder.bannerAsset != null
                                        ? Image.asset(folder.bannerAsset!, fit: BoxFit.cover)
                                        : const ColoredBox(color: TravelTheme.accent),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              folder.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context).textTheme.titleLarge,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            _fmtBytes(folder.usedBytes),
                                            style: TextStyle(fontSize: 11.5, color: muted, fontWeight: FontWeight.w500),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        folder.description ?? 'Shared trip folder',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 13, color: muted),
                                      ),
                                      const SizedBox(height: 6),
                                      Row(
                                        children: [
                                          ...members.take(3).map(
                                                (m) => Padding(
                                                  padding: const EdgeInsets.only(right: 5),
                                                  child: Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: m.role == MemberRole.owner
                                                          ? TravelTheme.accent.withValues(alpha: 0.14)
                                                          : surface,
                                                      borderRadius: BorderRadius.circular(999),
                                                    ),
                                                    child: Text(
                                                      m.name,
                                                      style: TextStyle(
                                                        fontSize: 10.5,
                                                        fontWeight: FontWeight.w600,
                                                        color: m.role == MemberRole.owner
                                                            ? TravelTheme.accent
                                                            : muted,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                          if (members.length > 3)
                                            Text('+${members.length - 3}',
                                                style: TextStyle(fontSize: 10.5, color: muted)),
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
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActivityTab(BuildContext context, bool isDark) {
    final store = widget.store;
    final lineColor = isDark ? TravelTheme.darkLine : TravelTheme.line;
    final muted = isDark ? TravelTheme.darkInkMuted : TravelTheme.inkMuted;
    final pending = store.deletionRequests.where((r) => r.status == 'pending').toList();

    return Scaffold(
      appBar: AppBar(
        title: Text('Activity', style: Theme.of(context).textTheme.headlineMedium),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: pending.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.notifications_none_rounded, size: 44, color: muted),
                  const SizedBox(height: 8),
                  Text('You\'re all caught up.', style: TextStyle(color: muted, fontSize: 14)),
                ],
              ),
            )
          : ListView.separated(
              itemCount: pending.length,
              separatorBuilder: (_, __) => Divider(height: 1, color: lineColor),
              itemBuilder: (context, i) {
                final r = pending[i];
                final item = store.media.where((m) => m.id == r.mediaId).firstOrNull;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: item?.assetPath != null
                              ? Image.asset(item!.assetPath!, fit: BoxFit.cover)
                              : const ColoredBox(color: TravelTheme.accent),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${r.requestedByName} requested deletion',
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                            if (r.reason != null)
                              Text(r.reason!, style: TextStyle(fontSize: 12.5, color: muted)),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: TravelTheme.danger,
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                    minimumSize: Size.zero,
                                  ),
                                  onPressed: () {
                                    store.approveRequest(r.id);
                                    _toast('Moved to 24h Trash.');
                                  },
                                  child: const Text('Approve', style: TextStyle(fontSize: 12)),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                    minimumSize: Size.zero,
                                  ),
                                  onPressed: () {
                                    store.ignoreRequest(r.id);
                                    _toast('Request ignored.');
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
                );
              },
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lineColor = isDark ? TravelTheme.darkLine : TravelTheme.line;

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final pendingCount = store.deletionRequests.where((r) => r.status == 'pending').length;
        return Scaffold(
          body: IndexedStack(
            index: _navIndex,
            children: [
              _buildTripsTab(context, isDark),
              _buildActivityTab(context, isDark),
              SettingsScreen(store: store),
            ],
          ),
          bottomNavigationBar: Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: lineColor))),
            child: NavigationBar(
              selectedIndex: _navIndex,
              onDestinationSelected: (i) => setState(() => _navIndex = i),
              indicatorColor: TravelTheme.accent.withValues(alpha: 0.14),
              backgroundColor: isDark ? TravelTheme.darkPaper : TravelTheme.paper,
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.folder_outlined),
                  selectedIcon: Icon(Icons.folder, color: TravelTheme.accent),
                  label: 'Trips',
                ),
                NavigationDestination(
                  icon: Badge(
                    isLabelVisible: pendingCount > 0,
                    label: Text('$pendingCount'),
                    child: const Icon(Icons.notifications_outlined),
                  ),
                  selectedIcon: Badge(
                    isLabelVisible: pendingCount > 0,
                    label: Text('$pendingCount'),
                    child: const Icon(Icons.notifications, color: TravelTheme.accent),
                  ),
                  label: 'Activity',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.settings_outlined),
                  selectedIcon: Icon(Icons.settings, color: TravelTheme.accent),
                  label: 'Settings',
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
