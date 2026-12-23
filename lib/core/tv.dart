import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'platform.dart';

final _select = {
  LogicalKeyboardKey.select,
  LogicalKeyboardKey.enter,
  LogicalKeyboardKey.gameButtonA,
};

bool isSelectKey(LogicalKeyboardKey key) => _select.contains(key);

class TvFrame extends StatelessWidget {
  const TvFrame({required this.child, super.key});

  final Widget child;

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final focus = FocusManager.instance.primaryFocus;
    final field = focus?.context?.findAncestorStateOfType<EditableTextState>();
    if (focus == null || field == null) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      focus.focusInDirection(TraversalDirection.up);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      focus.focusInDirection(TraversalDirection.down);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.select) {
      field.requestKeyboard();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    if (!PlatformBridge.isTv) return child;
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        padding: media.padding + const EdgeInsets.symmetric(vertical: 14),
      ),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _onKey,
        child: Stack(
          fit: StackFit.expand,
          children: [
            child,
            const IgnorePointer(child: _FocusRing()),
          ],
        ),
      ),
    );
  }
}

class VerticalFocusArea extends StatelessWidget {
  const VerticalFocusArea({required this.child, this.onLeave, super.key});

  final Widget child;
  final VoidCallback? onLeave;

  KeyEventResult _onLeft(FocusNode area) {
    final from = FocusManager.instance.primaryFocus?.rect;
    if (from == null || onLeave == null) return KeyEventResult.ignored;
    final more = area.traversalDescendants.any(
      (n) =>
          n.rect.center.dx <= from.left &&
          n.rect.top < from.bottom &&
          n.rect.bottom > from.top,
    );
    if (more) return KeyEventResult.ignored;
    onLeave!();
    return KeyEventResult.handled;
  }

  KeyEventResult _onKey(FocusNode area, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      final focus = FocusManager.instance.primaryFocus;
      final typing =
          focus?.context?.findAncestorStateOfType<EditableTextState>() != null;
      return typing ? KeyEventResult.ignored : _onLeft(area);
    }
    final up = event.logicalKey == LogicalKeyboardKey.arrowUp;
    if (event is KeyUpEvent ||
        !up && event.logicalKey != LogicalKeyboardKey.arrowDown) {
      return KeyEventResult.ignored;
    }
    final focus = FocusManager.instance.primaryFocus;
    if (focus == null || focus.context == null) return KeyEventResult.ignored;
    final from = focus.rect;
    final next = [
      for (final n in area.traversalDescendants)
        if (n != focus &&
            (up
                ? n.rect.center.dy <= from.top
                : n.rect.center.dy >= from.bottom))
          n,
    ];
    if (next.any((n) => n.rect.left < from.right && n.rect.right > from.left)) {
      return KeyEventResult.ignored;
    }
    if (next.isEmpty) return KeyEventResult.handled;
    double distance(FocusNode n) =>
        (n.rect.center.dy - from.center.dy).abs() * 4 +
        (n.rect.center.dx - from.center.dx).abs();
    final nearest = next.reduce((a, b) => distance(a) <= distance(b) ? a : b)
      ..requestFocus();
    Scrollable.ensureVisible(nearest.context!, alignment: 0.5);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => PlatformBridge.isTv
      ? Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: _onKey,
          child: child,
        )
      : child;
}

class _FocusRing extends StatefulWidget {
  const _FocusRing();

  @override
  State<_FocusRing> createState() => _FocusRingState();
}

class _FocusRingState extends State<_FocusRing>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) => _measure());
  Rect? _rect;

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  void _measure() {
    final next = _target();
    if (next != _rect) setState(() => _rect = next);
  }

  Rect? _target() {
    final node = FocusManager.instance.primaryFocus;
    final box = node?.context?.findRenderObject();
    if (node == null ||
        node is FocusScopeNode ||
        node.context?.findAncestorStateOfType<EditableTextState>() != null ||
        box is! RenderBox ||
        !box.attached ||
        !box.hasSize) {
      return null;
    }
    final screen = MediaQuery.sizeOf(context);
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final whole =
        rect.width > screen.width * 0.95 && rect.height > screen.height * 0.6;
    return whole || !rect.overlaps(Offset.zero & screen) ? null : rect;
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _RingPainter(_rect), size: Size.infinite);
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.rect);

  final Rect? rect;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = this.rect;
    if (rect == null) return;
    final ring = RRect.fromRectAndRadius(
      rect.inflate(3).intersect((Offset.zero & size).deflate(2)),
      const Radius.circular(7),
    );
    canvas
      ..drawRRect(
        ring,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..color = const Color(0x99000000),
      )
      ..drawRRect(
        ring,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = Colors.white,
      );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.rect != rect;
}
