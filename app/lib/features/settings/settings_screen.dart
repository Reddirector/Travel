import 'package:flutter/material.dart';
import '../../core/storage/local_travel_store.dart';
import '../../core/theme/travel_theme.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.store});

  final LocalTravelStore store;

  String _fmtBytes(int bytes) {
    final mb = bytes / (1024 * 1024);
    if (mb < 1) return '${(bytes / 1024).round()} KB';
    return '${mb.toStringAsFixed(1)} MB';
  }

  void _snack(BuildContext context, String msg, {bool ok = true}) =>
      TravelTheme.showMessage(context, msg, ok: ok);

  void _openEditProfile(BuildContext context) {
    final nameCtrl = TextEditingController(text: store.userName);
    final emailCtrl = TextEditingController(text: store.userEmail);
    final bioCtrl = TextEditingController(text: store.userBio);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 18, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Edit Profile', style: Theme.of(ctx).textTheme.headlineMedium),
            const SizedBox(height: 14),
            TextField(
              controller: nameCtrl,
              maxLength: 50,
              decoration: const InputDecoration(labelText: 'Display name', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: bioCtrl,
              maxLength: 140,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Short bio (optional)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: TravelTheme.accent, padding: const EdgeInsets.all(14)),
              onPressed: () async {
                final res = await store.updateProfile(
                  name: nameCtrl.text,
                  email: emailCtrl.text,
                  bio: bioCtrl.text,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                if (context.mounted) _snack(context, res.message, ok: res.ok);
              },
              child: const Text('Save Profile'),
            ),
          ],
        ),
      ),
    );
  }

  void _showLegalSheet(BuildContext context, String title, String body) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        builder: (ctx, ctrl) => ListView(
          controller: ctrl,
          padding: const EdgeInsets.all(20),
          children: [
            Text(title, style: Theme.of(ctx).textTheme.headlineMedium),
            const SizedBox(height: 12),
            Text(body, style: const TextStyle(fontSize: 13.5, height: 1.55)),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteAccount(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Account?'),
        content: const Text(
          'Your profile and email will be permanently removed.\n\n'
          'Photos you uploaded to shared folders will stay anonymized as "Deleted User". '
          'Sole-member folders will be deleted.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: TravelTheme.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete Account'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final res = await store.deleteAccountAndAnonymize();
    if (context.mounted) {
      Navigator.popUntil(context, (route) => route.isFirst);
      _snack(context, res.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? TravelTheme.darkSurface : Colors.white;
    final lineColor = isDark ? TravelTheme.darkLine : TravelTheme.line;
    final muted = isDark ? TravelTheme.darkInkMuted : TravelTheme.inkMuted;

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: Text('Settings', style: text.titleLarge),
          backgroundColor: Colors.transparent,
          elevation: 0,
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
          children: [
            // Profile Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: lineColor),
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 26,
                    backgroundColor: TravelTheme.accent,
                    child: Icon(Icons.person, color: Colors.white, size: 26),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(store.userName, style: text.titleLarge),
                        Text(store.userEmail, style: text.bodySmall),
                        if (store.userBio.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(store.userBio, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: muted)),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Edit Profile',
                    icon: const Icon(Icons.edit_outlined, size: 20),
                    onPressed: () => _openEditProfile(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _SectionCard(
              title: 'Account & Storage',
              color: cardColor,
              lineColor: lineColor,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.verified_user_outlined, size: 20),
                  title: const Text('Connected Sign-In', style: TextStyle(fontSize: 14)),
                  trailing: Text(store.authProvider, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: muted)),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.cloud_outlined, size: 20),
                  title: const Text('Storage Usage', style: TextStyle(fontSize: 14)),
                  trailing: Text(
                    '${_fmtBytes(store.totalUsedBytes())} / 500 MB',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.download_outlined, size: 20),
                  title: const Text('Export My Data', style: TextStyle(fontSize: 14)),
                  onTap: () => _snack(context, 'Prepared account data export request.'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _SectionCard(
              title: 'Appearance',
              color: cardColor,
              lineColor: lineColor,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(isDark ? Icons.dark_mode_outlined : Icons.light_mode_outlined, size: 20),
                  title: const Text('Dark Mode', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  value: store.isDarkMode,
                  onChanged: store.setDarkMode,
                ),
              ],
            ),
            const SizedBox(height: 14),
            _SectionCard(
              title: 'Legal & Safety (Google Auth)',
              color: cardColor,
              lineColor: lineColor,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.description_outlined, size: 20),
                  title: const Text('Terms & Conditions (EULA)', style: TextStyle(fontSize: 14)),
                  trailing: const Icon(Icons.chevron_right, size: 18),
                  onTap: () => _showLegalSheet(
                    context,
                    'Terms & Conditions',
                    '1. Zero-Tolerance Policy: Abusive, illegal, explicit, or copyrighted uploads are prohibited.\n\n'
                    '2. Shared Folders: Admins manage routine folder deletion; contributors may request deletion at any time.\n\n'
                    '3. Trash: Deleted items stay recoverable for 24 hours before permanent removal.\n\n'
                    '4. Quotas: Free tier provides 250 MB/folder, max 2 active folders, and 15s/15 MB compressed video caps.\n\n'
                    'Full Terms: https://reddirector.github.io/Travel/terms.html',
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.privacy_tip_outlined, size: 20),
                  title: const Text('Privacy Policy', style: TextStyle(fontSize: 14)),
                  trailing: const Icon(Icons.chevron_right, size: 18),
                  onTap: () => _showLegalSheet(
                    context,
                    'Privacy Policy',
                    '1. Google & Apple Sign-In: We collect only your name, email, and authentication ID.\n\n'
                    '2. Media Storage: Stored privately in Cloudflare R2 with short-lived signed URLs (≤15 min). EXIF GPS is stripped from previews.\n\n'
                    '3. Account Deletion: Removes your profile and PII; shared folder uploads are anonymized as "Deleted User".\n\n'
                    'Full Policy: https://reddirector.github.io/Travel/privacy.html',
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.block, size: 20),
                  title: const Text('Blocked Contributors', style: TextStyle(fontSize: 14)),
                  trailing: store.blockedAuthors.isEmpty
                      ? Text('None', style: TextStyle(fontSize: 12, color: muted))
                      : TextButton(
                          onPressed: () async {
                            await store.clearBlocked();
                            if (context.mounted) _snack(context, 'Unblocked all contributors.');
                          },
                          child: Text('Clear (${store.blockedAuthors.length})'),
                        ),
                ),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.mail_outline, size: 20),
                  title: Text('Support & Safety Contact', style: TextStyle(fontSize: 14)),
                  subtitle: Text('support@travel-app.invalid', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 13)),
              icon: const Icon(Icons.logout, size: 18),
              label: const Text('Sign Out'),
              onPressed: () async {
                await store.signOut();
                if (context.mounted) Navigator.popUntil(context, (r) => r.isFirst);
              },
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: TravelTheme.danger),
              icon: const Icon(Icons.delete_forever_outlined, size: 18),
              label: const Text('Delete Account'),
              onPressed: () => _confirmDeleteAccount(context),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.color,
    required this.lineColor,
    required this.children,
  });

  final String title;
  final Color color;
  final Color lineColor;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: lineColor),
      ),
      child: Material(
        color: Colors.transparent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title.toUpperCase(),
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: 4),
            ...children,
          ],
        ),
      ),
    );
  }
}
