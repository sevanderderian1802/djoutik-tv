import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/models.dart';
import 'ui.dart';

const markSize = Size(176, 276);

final _stem = Path()
  ..lineTo(54, 0)
  ..lineTo(54, 270)
  ..quadraticBezierTo(27, 271.5, 0, 276)
  ..close();

final _bowl = Path()
  ..lineTo(70, 0)
  ..cubicTo(138, 0, 176, 52, 176, 137)
  ..cubicTo(176, 222, 138, 270, 70, 270)
  ..lineTo(54, 270)
  ..lineTo(54, 218)
  ..lineTo(66, 218)
  ..cubicTo(103, 218, 121, 190, 121, 137)
  ..cubicTo(121, 84, 103, 52, 66, 52)
  ..lineTo(54, 52)
  ..close();

void paintMark(Canvas canvas, Rect box) {
  canvas
    ..save()
    ..translate(box.left, box.top)
    ..scale(box.width / markSize.width, box.height / markSize.height)
    ..drawPath(_stem, Paint()..color = Palette.accentDark)
    ..drawPath(
      _stem,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment(-0.6, -0.72),
          end: Alignment(-1, -0.2),
          colors: [Color(0x99000000), Color(0x00000000)],
        ).createShader(Offset.zero & markSize),
    )
    ..drawPath(_bowl, Paint()..color = Palette.accent)
    ..save()
    ..clipRect(const Rect.fromLTRB(54, 200, 120, 276))
    ..drawPath(
      _bowl,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x99000000), Color(0x00000000)],
        ).createShader(const Rect.fromLTRB(54, 200, 112, 276)),
    )
    ..restore()
    ..restore();
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter();

  @override
  void paint(Canvas canvas, Size size) => paintMark(canvas, Offset.zero & size);

  @override
  bool shouldRepaint(_MarkPainter old) => false;
}

class BrandMark extends StatelessWidget {
  const BrandMark({this.height = 30, super.key});

  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Djoutik TV',
    child: CustomPaint(
      size: Size(height * markSize.width / markSize.height, height),
      painter: const _MarkPainter(),
    ),
  );
}

const _wordmarkSize = Size(340.3, 100);

final _wordmark = Path()
  ..moveTo(0.0, 0.0)
  ..lineTo(24.0, 0.0)
  ..quadraticBezierTo(35.7, 0.0, 41.6, 5.9)
  ..quadraticBezierTo(47.4, 11.8, 47.4, 23.2)
  ..lineTo(47.4, 70.6)
  ..quadraticBezierTo(47.4, 82.0, 41.6, 88.5)
  ..quadraticBezierTo(35.7, 95.1, 24.0, 96.6)
  ..lineTo(0.0, 100.0)
  ..close()
  ..moveTo(23.7, 82.8)
  ..quadraticBezierTo(27.6, 82.4, 29.6, 80.0)
  ..quadraticBezierTo(31.7, 77.6, 31.7, 72.7)
  ..lineTo(31.7, 22.9)
  ..quadraticBezierTo(31.7, 18.0, 29.6, 15.9)
  ..quadraticBezierTo(27.6, 13.7, 23.7, 13.8)
  ..lineTo(15.7, 14.0)
  ..lineTo(15.7, 83.8)
  ..close()
  ..moveTo(54.4, 93.0)
  ..lineTo(54.4, 79.7)
  ..quadraticBezierTo(56.7, 80.1, 59.6, 79.8)
  ..quadraticBezierTo(64.3, 79.4, 66.6, 77.1)
  ..quadraticBezierTo(68.9, 74.7, 68.9, 70.3)
  ..lineTo(68.9, 0.0)
  ..lineTo(84.6, 0.0)
  ..lineTo(84.6, 68.9)
  ..quadraticBezierTo(84.6, 80.0, 78.9, 85.8)
  ..quadraticBezierTo(73.3, 91.7, 61.7, 92.8)
  ..quadraticBezierTo(57.4, 93.2, 54.4, 93.0)
  ..close()
  ..moveTo(94.7, 68.3)
  ..lineTo(94.7, 21.2)
  ..quadraticBezierTo(94.7, 10.5, 100.9, 4.6)
  ..quadraticBezierTo(107.0, -1.3, 118.6, -1.3)
  ..quadraticBezierTo(130.1, -1.3, 136.3, 4.5)
  ..quadraticBezierTo(142.4, 10.2, 142.4, 20.7)
  ..lineTo(142.4, 66.6)
  ..quadraticBezierTo(142.4, 77.1, 136.3, 83.0)
  ..quadraticBezierTo(130.1, 89.0, 118.6, 89.5)
  ..quadraticBezierTo(107.0, 90.1, 100.9, 84.6)
  ..quadraticBezierTo(94.7, 79.1, 94.7, 68.3)
  ..close()
  ..moveTo(126.7, 67.9)
  ..lineTo(126.7, 20.0)
  ..quadraticBezierTo(126.7, 11.3, 118.6, 11.3)
  ..quadraticBezierTo(110.4, 11.4, 110.4, 20.1)
  ..lineTo(110.4, 68.5)
  ..quadraticBezierTo(110.4, 77.2, 118.6, 76.9)
  ..quadraticBezierTo(126.7, 76.6, 126.7, 67.9)
  ..close()
  ..moveTo(152.4, 66.5)
  ..lineTo(152.4, 0.0)
  ..lineTo(168.1, 0.0)
  ..lineTo(168.1, 67.4)
  ..quadraticBezierTo(168.1, 71.8, 170.2, 73.8)
  ..quadraticBezierTo(172.3, 75.8, 176.1, 75.8)
  ..quadraticBezierTo(180.0, 75.9, 182.1, 73.9)
  ..quadraticBezierTo(184.1, 71.9, 184.1, 67.4)
  ..lineTo(184.1, 0.0)
  ..lineTo(199.3, 0.0)
  ..lineTo(199.3, 66.7)
  ..quadraticBezierTo(199.3, 77.3, 193.3, 82.8)
  ..quadraticBezierTo(187.3, 88.4, 175.9, 88.3)
  ..quadraticBezierTo(164.4, 88.3, 158.4, 82.6)
  ..quadraticBezierTo(152.4, 77.1, 152.4, 66.5)
  ..close()
  ..moveTo(222.7, 12.6)
  ..lineTo(206.3, 12.5)
  ..lineTo(206.3, 0.0)
  ..lineTo(254.9, 0.0)
  ..lineTo(254.9, 12.9)
  ..lineTo(238.4, 12.7)
  ..lineTo(238.4, 89.1)
  ..lineTo(222.7, 88.2)
  ..close()
  ..moveTo(262.4, 0.0)
  ..lineTo(278.1, 0.0)
  ..lineTo(278.1, 92.2)
  ..lineTo(262.4, 90.8)
  ..close()
  ..moveTo(289.9, 0.0)
  ..lineTo(305.6, 0.0)
  ..lineTo(305.6, 40.1)
  ..lineTo(325.6, 0.0)
  ..lineTo(341.3, 0.0)
  ..lineTo(322.6, 35.8)
  ..lineTo(341.6, 100.2)
  ..lineTo(325.1, 97.8)
  ..lineTo(311.9, 53.2)
  ..lineTo(305.6, 64.9)
  ..lineTo(305.6, 95.2)
  ..lineTo(289.9, 93.4)
  ..close();

class Wordmark extends StatelessWidget {
  const Wordmark({this.height = 34, super.key});

  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Djoutik TV',
    child: CustomPaint(
      size: Size(height * _wordmarkSize.aspectRatio, height),
      painter: const _WordmarkPainter(),
    ),
  );
}

class _WordmarkPainter extends CustomPainter {
  const _WordmarkPainter();

  @override
  void paint(Canvas canvas, Size size) => canvas
    ..save()
    ..scale(size.height / _wordmarkSize.height)
    ..drawPath(_wordmark, Paint()..color = Palette.accent)
    ..restore();

  @override
  bool shouldRepaint(_WordmarkPainter old) => false;
}

class CinemaBackdrop extends StatelessWidget {
  const CinemaBackdrop({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: Palette.ink,
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color(0xFF47191B),
          Color(0xFF2E0F13),
          Color(0xFF130405),
          Palette.ink,
        ],
        stops: [0, 0.2, 0.52, 0.85],
      ),
    ),
    child: child,
  );
}

class CinemaTransitions extends PageTransitionsBuilder {
  const CinemaTransitions();

  static const _inner = FadeForwardsPageTransitionsBuilder(
    backgroundColor: Palette.ink,
  );

  @override
  Duration get transitionDuration => _inner.transitionDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition =>
      _inner.delegatedTransition;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => _inner.buildTransitions(
    route,
    context,
    animation,
    secondaryAnimation,
    CinemaBackdrop(child: child),
  );
}

class KindLabel extends StatelessWidget {
  const KindLabel(this.kind, {super.key});

  final MediaKind kind;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const BrandMark(height: 20),
      const SizedBox(width: 7),
      Text(
        kind == MediaKind.movie
            ? context.tr('MOVIE', 'FILM')
            : context.tr('SERIES', 'SÉRIE'),
        style: const TextStyle(
          color: Palette.soft,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 3.6,
        ),
      ),
    ],
  );
}

class Intro extends StatefulWidget {
  const Intro({required this.child, super.key});

  final Widget child;

  @override
  State<Intro> createState() => _IntroState();
}

class _IntroState extends State<Intro> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  );
  bool _done = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_done || _controller.isAnimating) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _done = true;
    } else {
      _controller.forward().whenComplete(() {
        if (mounted) setState(() => _done = true);
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      if (!_done)
        IgnorePointer(
          child: ExcludeSemantics(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final t = _controller.value;
                final enter = Curves.easeOutCubic.transform(
                  (t / 0.35).clamp(0, 1),
                );
                final leave = Curves.easeInCubic.transform(
                  ((t - 0.55) / 0.45).clamp(0, 1),
                );
                return Opacity(
                  opacity: 1 - math.pow(leave, 3).toDouble(),
                  child: ColoredBox(
                    color: Palette.ink,
                    child: Center(
                      child: Opacity(
                        opacity: enter,
                        child: Transform.scale(
                          scale: 0.86 + 0.14 * enter + 9 * leave,
                          child: const BrandMark(height: 150),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
    ],
  );
}
