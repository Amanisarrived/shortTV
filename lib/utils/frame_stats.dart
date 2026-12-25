import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// Sirf profile build mein: har 5 sec frame timing logcat pe
/// ("FRAMESTATS ..."). Smoothness naapne ke liye — release mein kuch nahi.
class FrameStats {
  static final List<FrameTiming> _buf = [];
  static DateTime _last = DateTime.now();

  static void start() {
    if (!kProfileMode) return;
    SchedulerBinding.instance.addTimingsCallback((timings) {
      _buf.addAll(timings);
      final now = DateTime.now();
      if (now.difference(_last).inSeconds >= 5 && _buf.isNotEmpty) {
        _report();
        _buf.clear();
        _last = now;
      }
    });
  }

  static double _pct(List<double> v, double p) {
    if (v.isEmpty) return 0;
    final s = [...v]..sort();
    return s[((s.length - 1) * p).round()];
  }

  static void _report() {
    final build = _buf
        .map((t) => t.buildDuration.inMicroseconds / 1000)
        .toList();
    final raster = _buf
        .map((t) => t.rasterDuration.inMicroseconds / 1000)
        .toList();
    // Frame budget: 60Hz = 16.7ms. Isse zyada = jank
    final slow = _buf
        .where(
          (t) =>
              t.buildDuration.inMicroseconds > 16667 ||
              t.rasterDuration.inMicroseconds > 16667,
        )
        .length;
    String f(double x) => x.toStringAsFixed(1);
    debugPrint(
      'FRAMESTATS n=${_buf.length} '
      'build p50=${f(_pct(build, .5))} p90=${f(_pct(build, .9))} p99=${f(_pct(build, .99))} '
      'raster p50=${f(_pct(raster, .5))} p90=${f(_pct(raster, .9))} p99=${f(_pct(raster, .99))} '
      'slow=$slow (${f(100 * slow / _buf.length)}%)',
    );
  }
}
