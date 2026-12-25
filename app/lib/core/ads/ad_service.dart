/// AdMob integration seam implementing ADR-011:
/// - Frequency-capped App Open ad (max 1 per 4 hours, skippable after 5s)
/// - Never fires when returning from camera/photo picker (suppressNextAppOpen)
/// - Optional post-upload interstitial at natural pause points
///
/// NOTE: Add `google_mobile_ads` + real AdMob App IDs in AndroidManifest.xml
/// and Info.plist before calling `initialize()` in production.
class AdService {
  AdService({Duration appOpenCooldown = const Duration(hours: 4)})
      : _appOpenCooldown = appOpenCooldown;

  final Duration _appOpenCooldown;
  DateTime? _lastAppOpenShownAt;
  bool _suppressNextAppOpen = false;

  /// Call right before launching camera / gallery picker so returning doesn't show an ad.
  void suppressNextAppOpen() {
    _suppressNextAppOpen = true;
  }

  /// Returns true only when cooldown elapsed and picker suppression is off.
  bool shouldShowAppOpenAd([DateTime? now]) {
    if (_suppressNextAppOpen) {
      _suppressNextAppOpen = false;
      return false;
    }
    final current = now ?? DateTime.now();
    if (_lastAppOpenShownAt == null) return true;
    return current.difference(_lastAppOpenShownAt!) >= _appOpenCooldown;
  }

  /// Shows frequency-capped App Open ad (stub until AdMob IDs are configured).
  Future<bool> maybeShowAppOpenAd() async {
    if (!shouldShowAppOpenAd()) return false;
    _lastAppOpenShownAt = DateTime.now();
    // Wire google_mobile_ads AppOpenAd.load(...) here using real ad unit ID.
    return true;
  }

  /// Shows post-upload interstitial at a natural pause (never mid-upload).
  Future<void> showPostUploadInterstitial() async {
    // Wire google_mobile_ads InterstitialAd.load(...) here using real ad unit ID.
  }
}
