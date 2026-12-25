import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shorttv/utils/haptic_utils.dart';
import '../services/streak_service.dart';
import '../utils/app_theme.dart';
import 'premium.dart';

/// Poori screen pe aag + streak number. Din ke pehle open pe ek baar.
Future<void> showStreakCelebration(BuildContext context, StreakResult r) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.transparent, // background khud banate hain
    transitionDuration: const Duration(milliseconds: 350),
    pageBuilder: (_, _, _) => _StreakScreen(result: r),
    transitionBuilder: (_, anim, _, child) =>
        FadeTransition(opacity: anim, child: child),
  );
}

class _StreakScreen extends StatefulWidget {
  final StreakResult result;
  const _StreakScreen({required this.result});

  @override
  State<_StreakScreen> createState() => _StreakScreenState();
}

class _StreakScreenState extends State<_StreakScreen>
    with TickerProviderStateMixin {
  // Intro: aag ugti hai, number flip, text aata hai
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..forward();

  // Hamesha chalta: aag ki lapat + chingariyan
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat();

  bool _hapticDone = false;

  @override
  void initState() {
    super.initState();
    _intro.addListener(() {
      // Number badalte waqt ek jhatka
      if (!_hapticDone && _intro.value > 0.45) {
        _hapticDone = true;
        HapticUtils.heavy();
      }
    });
  }

  @override
  void dispose() {
    _intro.dispose();
    _loop.dispose();
    super.dispose();
  }

  Animation<double> _interval(
    double a,
    double b, [
    Curve c = Curves.easeOutCubic,
  ]) => CurvedAnimation(
    parent: _intro,
    curve: Interval(a, b, curve: c),
  );

  String get _title {
    final r = widget.result;
    switch (r.kind) {
      case StreakKind.first:
        return 'Welcome! 👋';
      case StreakKind.saved:
        return '🧊 Streak saved!';
      case StreakKind.restarted:
        return 'Fresh start 💪';
      case StreakKind.continued:
        return r.isMilestone
            ? '🎉 ${r.streak} days! Amazing!'
            : '${r.streak} day streak!';
    }
  }

  String get _subtitle {
    final r = widget.result;
    switch (r.kind) {
      case StreakKind.first:
        return 'Your streak starts today 🔥\nOpen ShortTV every day to keep it growing';
      case StreakKind.saved:
        return 'You missed yesterday, but a Freeze saved it.\nDon\'t miss tomorrow!';
      case StreakKind.restarted:
        return 'Last streak: ${r.previous} days · Best: ${r.best} days\nBeat it this time!';
      case StreakKind.continued:
        return 'Come back tomorrow to keep it alive! 🔥';
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    final size = MediaQuery.of(context).size;
    final flameW = min(size.width * 0.62, 260.0);
    final flameH = flameW * 1.25;
    // Pehli baar / restart pe seedha 1; warna purana → naya flip
    final from = (r.kind == StreakKind.continued || r.kind == StreakKind.saved)
        ? r.previous
        : r.streak;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.of(context).pop(),
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Background: pehle lagbhag solid andhera (Home ka text peeche
            // se na dikhe), uske upar garam glow
            AnimatedBuilder(
              animation: _intro,
              builder: (_, _) {
                final t = _interval(0, 0.5).value;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(
                      color: const Color(
                        0xFF050507,
                      ).withAlpha((245 * min(1.0, t * 1.5)).round()),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0, -0.25),
                          radius: 0.8 + 0.3 * t,
                          colors: [
                            const Color(
                              0xFF7A2A00,
                            ).withAlpha((170 * t).round()),
                            const Color(0x00050507),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),

            // Chingariyan poori screen pe
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _loop,
                  builder: (_, _) => CustomPaint(
                    painter: _EmberPainter(
                      t: _loop.value,
                      intensity: r.isMilestone ? 2 : 1,
                    ),
                  ),
                ),
              ),
            ),

            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Aag + number
                      AnimatedBuilder(
                        animation: Listenable.merge([_intro, _loop]),
                        builder: (_, _) {
                          final grow = _interval(
                            0,
                            0.4,
                            Curves.elasticOut,
                          ).value;
                          return Transform.scale(
                            scale: grow,
                            child: SizedBox(
                              width: flameW,
                              height: flameH,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  CustomPaint(
                                    size: Size(flameW, flameH),
                                    painter: _FlamePainter(t: _loop.value),
                                  ),
                                  Positioned(
                                    bottom: flameH * 0.1,
                                    child: _FlipNumber(
                                      from: from,
                                      to: r.streak,
                                      progress: _interval(0.42, 0.62).value,
                                      fontSize: flameW * 0.36,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 18),

                      _FadeUp(
                        anim: _interval(0.5, 0.75),
                        child: Text(
                          _title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            height: 1.2,
                            shadows: [
                              Shadow(color: Color(0xAAFF6D00), blurRadius: 24),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      _FadeUp(
                        anim: _interval(0.58, 0.82),
                        child: Text(
                          _subtitle,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withAlpha(200),
                            fontSize: 14.5,
                            height: 1.5,
                          ),
                        ),
                      ),
                      const SizedBox(height: 26),

                      _FadeUp(
                        anim: _interval(0.66, 0.9),
                        child: _WeekRow(
                          streak: r.streak,
                          pop: _interval(0.75, 1, Curves.elasticOut),
                        ),
                      ),
                      const SizedBox(height: 30),

                      _FadeUp(
                        anim: _interval(0.8, 1),
                        child: SizedBox(
                          width: 240,
                          child: GoldButton(
                            label: r.kind == StreakKind.first
                                ? 'Let\'s start 🍿'
                                : 'Let\'s watch 🍿',
                            onTap: () => Navigator.of(context).pop(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Text niche se fade-up
class _FadeUp extends StatelessWidget {
  final Animation<double> anim;
  final Widget child;
  const _FadeUp({required this.anim, required this.child});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: anim,
      child: child,
      builder: (_, c) => Opacity(
        opacity: anim.value.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, 18 * (1 - anim.value)),
          child: c,
        ),
      ),
    );
  }
}

/// Purana number upar jaata hai, naya neeche se aata hai
class _FlipNumber extends StatelessWidget {
  final int from;
  final int to;
  final double progress;
  final double fontSize;

  const _FlipNumber({
    required this.from,
    required this.to,
    required this.progress,
    required this.fontSize,
  });

  Widget _num(int n) => Text(
    '$n',
    style: TextStyle(
      color: Colors.white,
      fontSize: fontSize,
      fontWeight: FontWeight.w900,
      height: 1,
      shadows: const [
        Shadow(color: Color(0xFFB71C1C), blurRadius: 18),
        Shadow(color: Color(0x99000000), blurRadius: 6, offset: Offset(0, 3)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (from == to) {
      // Pehli baar — bas pop
      return Transform.scale(scale: 0.6 + 0.4 * progress, child: _num(to));
    }
    final h = fontSize * 1.1;
    return SizedBox(
      height: h,
      child: ClipRect(
        child: Stack(
          alignment: Alignment.center,
          children: [
            Transform.translate(
              offset: Offset(0, -h * progress),
              child: Opacity(opacity: 1 - progress, child: _num(from)),
            ),
            Transform.translate(
              offset: Offset(0, h * (1 - progress)),
              child: Transform.scale(
                scale: 1 + 0.25 * sin(progress * pi), // halka "pop"
                child: _num(to),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pichhle 7 din — streak wale dinon pe chhoti aag, aaj pop hota hai
class _WeekRow extends StatelessWidget {
  final int streak;
  final Animation<double> pop;
  const _WeekRow({required this.streak, required this.pop});

  static const _days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final row = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(14),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withAlpha(25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(7, (i) {
          final daysAgo = 6 - i;
          final day = today.subtract(Duration(days: daysAgo));
          final active = daysAgo < streak;
          final isToday = daysAgo == 0;
          Widget dot = Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: active
                  ? const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFFFC107), Color(0xFFFF5722)],
                    )
                  : null,
              color: active ? null : Colors.white.withAlpha(18),
              border: isToday
                  ? Border.all(color: Colors.white, width: 2)
                  : null,
            ),
            child: active
                ? const Icon(
                    Icons.local_fire_department_rounded,
                    color: Colors.white,
                    size: 20,
                  )
                : null,
          );
          if (isToday) {
            dot = AnimatedBuilder(
              animation: pop,
              child: dot,
              builder: (_, c) =>
                  Transform.scale(scale: 0.4 + 0.6 * pop.value, child: c),
            );
          }
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              children: [
                dot,
                const SizedBox(height: 6),
                Text(
                  _days[day.weekday - 1],
                  style: TextStyle(
                    color: isToday ? Colors.white : AppTheme.grey,
                    fontSize: 11,
                    fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
    // Chhoti screen pe chhota ho jaaye — aaj wala gola kabhi na kate
    return FittedBox(fit: BoxFit.scaleDown, child: row);
  }
}

/// Teen parat wali lehrati aag (lal → narangi → peela)
class _FlamePainter extends CustomPainter {
  final double t; // 0..1 loop
  _FlamePainter({required this.t});

  Path _flame(Size s, double scale, double phase, double bottomInset) {
    final w = s.width * scale;
    final h = s.height * scale;
    final cx = s.width / 2;
    final bottom = s.height - bottomInset;
    final top = bottom - h;
    final a = 2 * pi * (t + phase);
    final wob = sin(a) * w * 0.06; // tip hilta hai
    final sway = sin(a * 2 + 1) * w * 0.03; // body halki si
    return Path()
      ..moveTo(cx, bottom)
      ..cubicTo(
        cx - w * 0.62,
        bottom - h * 0.02,
        cx - w * 0.6 + sway,
        bottom - h * 0.55,
        cx - w * 0.18 + sway,
        bottom - h * 0.76,
      )
      ..cubicTo(
        cx - w * 0.04 + wob,
        bottom - h * 0.86,
        cx + wob * 1.2,
        top + h * 0.08,
        cx + wob * 1.5,
        top,
      )
      ..cubicTo(
        cx + w * 0.12 + wob,
        top + h * 0.22,
        cx + w * 0.64 - sway,
        bottom - h * 0.48,
        cx + w * 0.5 - sway,
        bottom - h * 0.16,
      )
      ..cubicTo(
        cx + w * 0.4,
        bottom + h * 0.01,
        cx + w * 0.12,
        bottom,
        cx,
        bottom,
      )
      ..close();
  }

  @override
  void paint(Canvas canvas, Size s) {
    final rect = Offset.zero & s;
    final flicker = 0.92 + 0.08 * sin(2 * pi * t * 3);

    // Peeche garam glow
    canvas.drawCircle(
      Offset(s.width / 2, s.height * 0.62),
      s.width * 0.55 * flicker,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                const Color(0xFFFF6D00).withAlpha(150),
                const Color(0x00FF6D00),
              ],
            ).createShader(
              Rect.fromCircle(
                center: Offset(s.width / 2, s.height * 0.62),
                radius: s.width * 0.55,
              ),
            ),
    );

    void layer(double scale, double phase, double inset, List<Color> colors) {
      canvas.drawPath(
        _flame(s, scale * flicker, phase, inset),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: colors,
          ).createShader(rect),
      );
    }

    layer(1.0, 0, 0, const [
      Color(0xFFD50000),
      Color(0xFFFF3D00),
      Color(0xFFFF9100),
    ]);
    layer(0.78, 0.33, s.height * 0.02, const [
      Color(0xFFFF6D00),
      Color(0xFFFF9100),
      Color(0xFFFFC400),
    ]);
    layer(0.52, 0.66, s.height * 0.04, const [
      Color(0xFFFFC400),
      Color(0xFFFFE57F),
      Color(0xFFFFF8E1),
    ]);
  }

  @override
  bool shouldRepaint(_FlamePainter old) => old.t != t;
}

/// Neeche se upar udti chingariyan (milestone pe double)
class _EmberPainter extends CustomPainter {
  final double t;
  final int intensity;
  _EmberPainter({required this.t, required this.intensity});

  static final _rand = Random(7);
  static final _embers = List.generate(60, (_) {
    return [
      _rand.nextDouble(), // x
      _rand.nextDouble(), // phase
      0.5 + _rand.nextDouble(), // speed
      1.2 + _rand.nextDouble() * 2.8, // size
      _rand.nextDouble(), // color pick
    ];
  });

  @override
  void paint(Canvas canvas, Size s) {
    final count = 30 * intensity;
    for (var i = 0; i < count && i < _embers.length; i++) {
      final e = _embers[i];
      final p = (t * e[2] + e[1]) % 1.0; // 0 = neeche, 1 = upar
      final y = s.height * (1.05 - p * 1.1);
      final x = s.width * e[0] + sin((p + e[1]) * 2 * pi * 2) * 14;
      final alpha = (sin(p * pi) * 230).round().clamp(0, 255);
      final color = e[4] < 0.5
          ? const Color(0xFFFFB300)
          : (e[4] < 0.8 ? const Color(0xFFFF6D00) : const Color(0xFFFFF59D));
      canvas.drawCircle(
        Offset(x, y),
        e[3],
        Paint()
          ..color = color.withAlpha(alpha)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
      );
    }
  }

  @override
  bool shouldRepaint(_EmberPainter old) => old.t != t;
}
