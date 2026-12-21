import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_theme.dart';

class TicketSurface extends StatefulWidget {
  const TicketSurface({
    super.key,
    required this.header,
    required this.body,
    required this.stub,
  });
  final Widget header, body, stub;
  @override
  State<TicketSurface> createState() => _TicketSurfaceState();
}

class _TicketSurfaceState extends State<TicketSurface> {
  Offset tilt = Offset.zero;
  int? pointer;
  bool hovering = false;

  void _applyPosition(Offset localPosition) {
    final size = context.size;
    if (size == null || size.isEmpty) return;
    setState(
      () => tilt = Offset(
        (localPosition.dx / size.width * 2 - 1).clamp(-1.0, 1.0),
        (localPosition.dy / size.height * 2 - 1).clamp(-1.0, 1.0),
      ),
    );
  }

  void update(PointerEvent event) {
    if (pointer != event.pointer) return;
    _applyPosition(event.localPosition);
  }

  void reset(PointerEvent event) {
    if (pointer == event.pointer) {
      setState(() {
        pointer = null;
        if (!hovering) tilt = Offset.zero;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final baseCard = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ColoredBox(
          color: AppTheme.primary,
          child: CustomPaint(
            painter: const _Basketball(),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: widget.header,
            ),
          ),
        ),
        ColoredBox(
          color: AppTheme.surface,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: widget.body,
          ),
        ),
        const ColoredBox(
          color: AppTheme.surface,
          child: CustomPaint(painter: _Dashes(), child: SizedBox(height: 16)),
        ),
        ColoredBox(
          color: AppTheme.surface,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
            child: widget.stub,
          ),
        ),
      ],
    );

    if (reduced) {
      return ClipPath(clipper: const _Perforation(), child: baseCard);
    }

    return MouseRegion(
      onHover: (e) {
        hovering = true;
        if (pointer == null) _applyPosition(e.localPosition);
      },
      onExit: (_) {
        hovering = false;
        if (pointer == null) setState(() => tilt = Offset.zero);
      },
      child: Listener(
        onPointerDown: (e) {
          if (pointer == null) {
            HapticFeedback.selectionClick();
            pointer = e.pointer;
          }
          update(e);
        },
        onPointerMove: update,
        onPointerCancel: reset,
        onPointerUp: reset,
        child: TweenAnimationBuilder<Offset>(
          tween: Tween(end: tilt),
          duration: Duration(milliseconds: pointer == null && !hovering ? 260 : 75),
          curve: Curves.easeOutCubic,
          builder: (context, value, child) {
            final active = value != Offset.zero;
            return Transform(
              alignment: Alignment.center,
              transform: !active
                  ? Matrix4.identity()
                  : (Matrix4.identity()
                      ..setEntry(3, 2, .0011)
                      ..rotateX(-value.dy * .12)
                      ..rotateY(value.dx * .15)),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.textPrimary.withValues(alpha: .10),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: ClipPath(
                  clipper: const _Perforation(),
                  child: Stack(
                    children: [
                      child!,
                      if (active)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: RadialGradient(
                                  center: Alignment(
                                    value.dx * .85,
                                    value.dy * .85,
                                  ),
                                  radius: 1.05,
                                  colors: [
                                    AppTheme.white.withValues(alpha: .18),
                                    AppTheme.white.withValues(alpha: 0),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
          child: baseCard,
        ),
      ),
    );
  }
}

class _Perforation extends CustomClipper<Path> {
  const _Perforation();
  @override
  Path getClip(Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(22)),
      );
    final holes = Path();
    for (final x in [0.0, size.width]) {
      for (double y = 30; y < size.height - 24; y += 15) {
        holes.addOval(Rect.fromCircle(center: Offset(x, y), radius: 3));
      }
    }
    return Path.combine(PathOperation.difference, path, holes);
  }

  @override
  bool shouldReclip(_Perforation oldClipper) => false;
}

class _Basketball extends CustomPainter {
  const _Basketball();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = AppTheme.white.withValues(alpha: .22);
    canvas.translate(size.width - 18, 24);
    canvas.rotate(-pi / 5);
    canvas.drawCircle(Offset.zero, 86, paint);
    canvas.drawLine(const Offset(-86, 0), const Offset(86, 0), paint);
    canvas.drawLine(const Offset(0, -86), const Offset(0, 86), paint);
    for (final side in [-1, 1]) {
      canvas.drawPath(
        Path()
          ..moveTo(side * 56, -65)
          ..quadraticBezierTo(side * -4, 0, side * 56, 65),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Basketball oldDelegate) => false;
}

class _Dashes extends CustomPainter {
  const _Dashes();
  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()..color = AppTheme.perforation;
    for (double x = 12; x < size.width - 12; x += 10) {
      canvas.drawLine(Offset(x, 8), Offset(x + 5, 8), ink);
    }
    for (final x in [0.0, size.width]) {
      canvas.drawCircle(Offset(x, 8), 9, Paint()..color = AppTheme.background);
    }
  }

  @override
  bool shouldRepaint(_Dashes oldDelegate) => false;
}
