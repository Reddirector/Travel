import 'package:flutter_test/flutter_test.dart';
import 'package:travel_app/core/ads/ad_service.dart';

void main() {
  test('App Open ad respects 4-hour cooldown and picker suppression', () async {
    final ads = AdService(appOpenCooldown: const Duration(hours: 4));

    // First cold open allows ad
    final t0 = DateTime(2026, 12, 25, 10, 0);
    expect(ads.shouldShowAppOpenAd(t0), isTrue);

    // Picker return suppresses once
    ads.suppressNextAppOpen();
    expect(ads.shouldShowAppOpenAd(t0), isFalse);
    expect(ads.shouldShowAppOpenAd(t0), isTrue);

    // Showing enforces cooldown
    expect(await ads.maybeShowAppOpenAd(), isTrue);
    expect(await ads.maybeShowAppOpenAd(), isFalse);
  });
}
