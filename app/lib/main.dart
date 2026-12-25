import 'package:flutter/material.dart';
import 'core/storage/local_travel_store.dart';
import 'core/theme/travel_theme.dart';
import 'features/auth/login_screen.dart';
import 'features/home/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final store = LocalTravelStore();
  store.load();
  runApp(TravelApp(store: store));
}

class TravelApp extends StatefulWidget {
  const TravelApp({super.key, this.store, this.startSignedIn = false});

  final LocalTravelStore? store;
  final bool startSignedIn;

  @override
  State<TravelApp> createState() => _TravelAppState();
}

class _TravelAppState extends State<TravelApp> {
  late final LocalTravelStore _store;

  @override
  void initState() {
    super.initState();
    _store = widget.store ?? LocalTravelStore();
    if (widget.startSignedIn) {
      _store.isSignedIn = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) => MaterialApp(
        title: 'HUI',
        debugShowCheckedModeBanner: false,
        theme: TravelTheme.light(),
        darkTheme: TravelTheme.dark(),
        themeMode: _store.isDarkMode ? ThemeMode.dark : ThemeMode.light,
        builder: (context, child) => _PhoneFrameShell(child: child ?? const SizedBox.shrink()),
        home: AnimatedSwitcher(
          duration: const Duration(milliseconds: 320),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: _store.isSignedIn
              ? HomeScreen(key: const ValueKey('home'), store: _store)
              : LoginScreen(key: const ValueKey('login'), store: _store),
        ),
      ),
    );
  }
}

/// Edge-to-edge on real phones; crisp 390×844 phone frame on desktop browsers.
class _PhoneFrameShell extends StatelessWidget {
  const _PhoneFrameShell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth <= 500) return child;
        final double frameH = (constraints.maxHeight - 36).clamp(580.0, 844.0);
        return ColoredBox(
          color: const Color(0xFF0E1513),
          child: Center(
            child: Container(
              width: 390,
              height: frameH,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(42),
                border: Border.all(color: const Color(0xFF2B2A28), width: 10),
                boxShadow: const [
                  BoxShadow(color: Color(0x99000000), blurRadius: 72, offset: Offset(0, 28)),
                  BoxShadow(color: Color(0x18FFFFFF), spreadRadius: 1),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(32),
                child: MediaQuery(
                  data: MediaQuery.of(context).copyWith(size: Size(370, frameH - 20)),
                  child: child,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
