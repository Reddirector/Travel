import 'package:flutter/material.dart';
import '../../core/storage/local_travel_store.dart';
import '../../core/theme/travel_theme.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.store});

  final LocalTravelStore store;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _nameCtrl = TextEditingController(text: 'Adi');
  final _emailCtrl = TextEditingController(text: 'adi@travel.local');
  bool _acceptedEula = true;
  bool _signingIn = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit(String provider) async {
    if (!_acceptedEula) {
      TravelTheme.showMessage(context, 'Please accept Terms & Privacy Policy to continue.', ok: false);
      return;
    }
    setState(() => _signingIn = true);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final res = await widget.store.signIn(
      name: _nameCtrl.text,
      email: _emailCtrl.text,
      provider: provider,
      acceptedEula: _acceptedEula,
    );
    if (!mounted) return;
    setState(() => _signingIn = false);
    if (!res.ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(behavior: SnackBarBehavior.floating, content: Text(res.message)),
      );
    }
  }

  void _showLegalSheet(String title, String body) {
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

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? TravelTheme.darkSurface : Colors.white;
    final lineCol = isDark ? TravelTheme.darkLine : TravelTheme.line;
    final muted = isDark ? TravelTheme.darkInkMuted : TravelTheme.inkMuted;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'HUI',
                  style: text.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2.0,
                  ),
                ),
                const SizedBox(height: 10),
                Text('Shared trip folders,\nwithout the clutter.', style: text.displaySmall),
                const SizedBox(height: 8),
                Text(
                  'Organize photos and short videos with context in private folders.',
                  style: text.bodyMedium?.copyWith(color: muted, height: 1.45),
                ),
                const SizedBox(height: 28),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: lineCol),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _nameCtrl,
                          maxLength: 50,
                          decoration: const InputDecoration(
                            isDense: true,
                            counterText: '',
                            labelText: 'Display name',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            isDense: true,
                            labelText: 'Email',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        CheckboxListTile(
                          value: _acceptedEula,
                          onChanged: (v) => setState(() => _acceptedEula = v ?? false),
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          activeColor: TravelTheme.accent,
                          title: Text(
                            'I agree to the Terms & Conditions and Privacy Policy.',
                            style: TextStyle(fontSize: 11.5, color: muted),
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: () => _showLegalSheet(
                                'Terms & Conditions',
                                'Zero-tolerance policy for abusive or illegal content. '
                                'Users can report media and block contributors. '
                                'Folder admins manage routine deletions; contributors may request deletion. '
                                'Full terms: https://reddirector.github.io/Travel/terms.html',
                              ),
                              child: const Text('Terms', style: TextStyle(fontSize: 11.5)),
                            ),
                            TextButton(
                              onPressed: () => _showLegalSheet(
                                'Privacy Policy',
                                'HUI stores only your name, email, and folder metadata for Google/Apple authentication. '
                                'Media is kept private with short-lived signed URLs and EXIF GPS stripped on previews. '
                                'Full policy: https://reddirector.github.io/Travel/privacy.html',
                              ),
                              child: const Text('Privacy', style: TextStyle(fontSize: 11.5)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: TravelTheme.accent,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          onPressed: _signingIn ? null : () => _submit('Google'),
                          icon: _signingIn
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.login_rounded, size: 18),
                          label: const Text('Continue with Google', style: TextStyle(fontWeight: FontWeight.w600)),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          onPressed: _signingIn ? null : () => _submit('Apple'),
                          icon: const Icon(Icons.apple, size: 20),
                          label: const Text('Continue with Apple', style: TextStyle(fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
