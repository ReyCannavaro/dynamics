import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

import 'theme.dart';

/// Pure-Dart offline color extractor that derives a darkened, contrast-safe
/// backdrop color from embedded album artwork bytes without external packages.
class AlbumColorExtractor {
  static final Map<String, Color> _cache = {};

  /// Returns a previously cached backdrop color for [songId], if available.
  static Color? getCachedColor(String songId) => _cache[songId];

  /// Clears the in-memory color cache (useful for tests).
  static void clearCache() => _cache.clear();

  /// Extracts a vibrant, darkened backdrop color suitable behind white text
  /// from [coverArtBytes], caching the result keyed by [songId].
  static Future<Color> extractDominantColor(
    String songId,
    Uint8List? coverArtBytes,
  ) async {
    final cached = _cache[songId];
    if (cached != null) return cached;

    if (coverArtBytes == null || coverArtBytes.isEmpty) {
      _cache[songId] = DynamicsTheme.darkSurface;
      return DynamicsTheme.darkSurface;
    }

    try {
      // Downscale directly in the native codec to 24x24 for sub-millisecond sampling.
      final codec = await ui.instantiateImageCodec(
        coverArtBytes,
        targetWidth: 24,
        targetHeight: 24,
      );
      final frame = await codec.getNextFrame();
      final byteData = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      frame.image.dispose();
      codec.dispose();

      if (byteData == null) {
        return DynamicsTheme.darkSurface;
      }

      final result = computeDominantColorFromRgba(byteData.buffer.asUint8List());
      if (_cache.length > 500) {
        _cache.clear();
      }
      _cache[songId] = result;
      return result;
    } catch (_) {
      return DynamicsTheme.darkSurface;
    }
  }

  /// Computes a contrast-safe darkened color from raw RGBA pixel bytes.
  /// Exposed cleanly for unit testing without image codecs.
  static Color computeDominantColorFromRgba(Uint8List rgba) {
    if (rgba.length < 4) return DynamicsTheme.darkSurface;

    double vibrantR = 0, vibrantG = 0, vibrantB = 0, vibrantWeight = 0;
    double fallbackR = 0, fallbackG = 0, fallbackB = 0;
    int totalCount = 0;

    for (int i = 0; i + 3 < rgba.length; i += 4) {
      final a = rgba[i + 3];
      if (a < 128) continue;

      final r = rgba[i];
      final g = rgba[i + 1];
      final b = rgba[i + 2];

      fallbackR += r;
      fallbackG += g;
      fallbackB += b;
      totalCount++;

      final hsl = HSLColor.fromColor(Color.fromARGB(255, r, g, b));
      // Prefer saturated, mid-tone pixels over pure black/white backgrounds
      if (hsl.saturation >= 0.18 && hsl.lightness >= 0.10 && hsl.lightness <= 0.88) {
        final weight = hsl.saturation * (1.0 - (hsl.lightness - 0.5).abs());
        vibrantR += r * weight;
        vibrantG += g * weight;
        vibrantB += b * weight;
        vibrantWeight += weight;
      }
    }

    if (totalCount == 0) return DynamicsTheme.darkSurface;

    final Color rawColor;
    if (vibrantWeight > 0) {
      rawColor = Color.fromARGB(
        255,
        (vibrantR / vibrantWeight).round().clamp(0, 255),
        (vibrantG / vibrantWeight).round().clamp(0, 255),
        (vibrantB / vibrantWeight).round().clamp(0, 255),
      );
    } else {
      rawColor = Color.fromARGB(
        255,
        (fallbackR / totalCount).round().clamp(0, 255),
        (fallbackG / totalCount).round().clamp(0, 255),
        (fallbackB / totalCount).round().clamp(0, 255),
      );
    }

    return normalizeForDarkUi(rawColor);
  }

  /// Clamps HSL lightness and saturation so white text remains clearly legible.
  static Color normalizeForDarkUi(Color color) {
    final hsl = HSLColor.fromColor(color);
    final clampedSaturation = hsl.saturation.clamp(0.15, 0.65);
    final clampedLightness = hsl.lightness.clamp(0.16, 0.28);
    return hsl.withSaturation(clampedSaturation).withLightness(clampedLightness).toColor();
  }
}
