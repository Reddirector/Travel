import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Disk cache manager keyed by `(media_id, variant)` — NEVER by the rotating
/// signed R2 URL query string (S-05 / NFR-02).
class TravelMediaCache extends CacheManager {
  static const String _key = 'travel_media_cache_v1';
  static final TravelMediaCache instance = TravelMediaCache._();

  TravelMediaCache._()
      : super(
          Config(
            _key,
            stalePeriod: const Duration(days: 14),
            maxNrOfCacheObjects: 1500, // Bounded LRU (~500 MB typical)
          ),
        );

  /// Stable cache key decoupled from 15-min presigned URL signature rotation.
  static String stableKey(String mediaId, String variant) => '$mediaId:$variant';
}
