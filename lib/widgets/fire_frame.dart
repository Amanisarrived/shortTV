import 'dart:math';
import 'package:flutter/material.dart';

/// Trending card ko "jalta hua" dikhata hai:
/// peeche garam glow (shadow jaisi), red flame border, aur upar
/// beech mein halki dhundhli lapten (corners se bahar nahi).
class FireFrame extends StatefulWidget {
  final bool active;
  final double radius;
  final Widget child;

  const FireFrame({
    super.key,
    required this.active,
    required this.radius,
    required this.child,
  });

  @override
  State<FireFrame> createState() => _FireFrameState();
}

class _FireFrameState extends State<FireFrame> with TickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );

  // Active hone pe aag dheere se aati hai, jaane pe bujhti hai
  late final AnimationController _heat = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _ignite();
  }

  void _ignite() {
    _loop.repeat();
    _heat.forward();
  }

  @override
  void didUpdateWidget(FireFrame old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) {
      _ignite();
    } else if (!widget.active && old.active) {
      _heat.reverse().whenComplete(() {
        if (mounted && !widget.active) _loop.stop(); // battery bachao
      });
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    _heat.dispose();
    super.dispose();
  }

  Widget _layer(CustomPainter Function(double t, double k) painter) {
    return Positioned.fill(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: Listenable.merge([_loop, _heat]),
            builder: (_, _) {
              final k = Curves.easeOut.transform(_heat.value);
              if (k == 0) return const SizedBox.expand();
              // Aag 30fps pe kaafi hai — aadha raster kaam
              final t = (_loop.value * 180).floorToDouble() / 180;
              return CustomPaint(painter: painter(t, (k * 30).round() / 30));
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        // Card ke peeche: glow + lapten
        _layer((t, k) => _GlowPainter(t: t, k: k, radius: widget.radius)),
        widget.child,
        // Card ke upar: jalta border
        _layer((t, k) => _BorderPainter(t: t, k: k, radius: widget.radius)),
      ],
    );
  }
}

/// Teen-chaar sine milaake natural flicker (ek jaisa pulse nahi)
double _flicker(double t, double seed) {
  final a = 2 * pi * (t + seed);
  return 0.82 +
      0.10 * sin(a * 3) +
      0.05 * sin(a * 7.3 + 1.7) +
      0.03 * sin(a * 13.1 + 0.4);
}

class _GlowPainter extends CustomPainter {
  final double t;
  final double k;
  final double radius;

  _GlowPainter({required this.t, required this.k, required this.radius});

  static final _wisps = () {
    final r = Random(21);
    return List.generate(16, (i) {
      return (
        x: 0.14 + 0.72 * (i + r.nextDouble()) / 16,
        h: 0.55 + r.nextDouble() * 0.45,
        seed: r.nextDouble(),
        speed: 1 + r.nextInt(3), // integer — loop seamless rahe
      );
    });
  }();

  @override
  void paint(Canvas canvas, Size s) {
    final rr = RRect.fromRectAndRadius(
      Offset.zero & s,
      Radius.circular(radius),
    );
    final f = _flicker(t, 0);

    // Bahar ki laal garmi — upar zyada (aag upar uthti hai)
    canvas.drawRRect(
      rr.shift(const Offset(0, -8)).inflate(3),
      Paint()
        ..color = const Color(0xFFC62828).withAlpha((140 * k * f).round())
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 28 * f),
    );
    // Andar ki narangi garmi
    canvas.drawRRect(
      rr.shift(const Offset(0, -3)),
      Paint()
        ..color = const Color(0xFFFF6D00).withAlpha((150 * k * f).round())
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 14 * f),
    );

    // Upar beech mein naram lapten — blur nahi, radial gradient se soft
    // (blur har frame dobara banta tha). Corners ke paas zero.
    const base = 6.0; // card ke andar, card ise dhak leta hai
    final w = s.width / 16 * 2.4;
    for (final pass in const [
      (scale: 1.0, inner: Color(0xFFFF6D00), alpha: 200),
      (scale: 0.6, inner: Color(0xFFFFC400), alpha: 220),
    ]) {
      for (final wp in _wisps) {
        final edge = sin(pi * ((wp.x - 0.14) / 0.72).clamp(0.0, 1.0));
        final a = 2 * pi * (t * wp.speed + wp.seed);
        final fl = 0.7 + 0.3 * sin(a) + 0.1 * sin(a * 2.3);
        final h = 46 * wp.h * edge * fl * pass.scale * k;
        if (h < 4) continue;
        final cx = s.width * wp.x + sin(a * 0.7) * 3;
        final rect = Rect.fromCenter(
          center: Offset(cx, base - h * 0.42),
          width: w * pass.scale,
          height: h * 1.5,
        );
        canvas.drawOval(
          rect,
          Paint()
            ..shader = RadialGradient(
              center: const Alignment(0, 0.35),
              radius: 0.6,
              colors: [
                pass.inner.withAlpha((pass.alpha * k).round()),
                pass.inner.withAlpha(0),
              ],
            ).createShader(rect),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_GlowPainter o) => o.t != t || o.k != k;
}

/// Card ke kinare pe chalta hua aag ka border (red → orange → yellow)
class _BorderPainter extends CustomPainter {
  final double t;
  final double k;
  final double radius;

  _BorderPainter({required this.t, required this.k, required this.radius});

  @override
  void paint(Canvas canvas, Size s) {
    final rect = Offset.zero & s;
    final rr = RRect.fromRectAndRadius(
      rect.deflate(0.8),
      Radius.circular(radius),
    );
    final shader = SweepGradient(
      colors: const [
        Color(0xFFB71C1C),
        Color(0xFFFF3D00),
        Color(0xFFFF9100),
        Color(0xFFFFC400),
        Color(0xFFFF6D00),
        Color(0xFFD50000),
        Color(0xFFB71C1C),
      ],
      transform: GradientRotation(2 * pi * t),
    ).createShader(rect);
    final f = _flicker(t, 0.37);

    // Halki chamak — chauda, faint stroke (blur nahi, sasta)
    canvas.drawRRect(
      rr.inflate(1.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..shader = shader
        ..color = Colors.white.withAlpha((70 * k * f).round()),
    );
    // Asli border
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..shader = shader
        ..color = Colors.white.withAlpha((255 * k).round()),
    );
  }

  @override
  bool shouldRepaint(_BorderPainter o) => o.t != t || o.k != k;
}
