// The Dollar Beetle mark and wordmark, drawn from the same geometry as the web logo (96 × 96 units),
// and the security linework printed on check-paper bands.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

enum LogoVariant { gold, light }

class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 32, this.variant = LogoVariant.light});
  final double size;
  final LogoVariant variant;

  @override
  Widget build(BuildContext context) {
    final dark = context.pal.dark;
    return Semantics(
      label: 'Bug Syndicate',
      image: true,
      child: CustomPaint(size: Size.square(size), painter: _BeetlePainter(variant == LogoVariant.gold || dark ? _goldWay : _lightWay, size <= 24)),
    );
  }
}

class _Way {
  const _Way(this.fill, this.rim, this.dollar, this.ant, this.head);
  final Color fill, rim, dollar, ant, head;
}

const _goldWay = _Way(Color(0xFFD9AE3A), Color(0xFFD9AE3A), Color(0xFF14213D), Color(0xFFD9AE3A), Color(0xFFD9AE3A));
const _lightWay = _Way(Color(0xFFB8860B), Color(0xFF8A6508), Color(0xFF14213D), Color(0xFF14213D), Color(0xFF8A6508));

class _BeetlePainter extends CustomPainter {
  _BeetlePainter(this.w, this.small);
  final _Way w;
  final bool small;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 96, size.height / 96);
    Paint stroke(Color c, double width) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (!small) {
      canvas.drawPath(Path()..moveTo(43, 14)..cubicTo(38, 7, 31, 4, 24, 6), stroke(w.ant, 5));
      canvas.drawPath(Path()..moveTo(53, 14)..cubicTo(58, 7, 65, 4, 72, 6), stroke(w.ant, 5));
    }
    final hex = Path()
      ..moveTo(48, 22)
      ..lineTo(79, 39)
      ..lineTo(79, 73)
      ..lineTo(48, 90)
      ..lineTo(17, 73)
      ..lineTo(17, 39)
      ..close();
    canvas.drawPath(hex, Paint()..color = w.fill);
    canvas.drawPath(hex, stroke(w.rim, 9));
    canvas.save();
    canvas.translate(48, 56);
    canvas.scale(0.68);
    canvas.translate(-48, -56);
    final dw = small ? 9.5 : 6.5;
    canvas.drawLine(const Offset(48, 30), const Offset(48, 82), stroke(w.dollar, dw));
    canvas.drawPath(
      Path()
        ..moveTo(61, 42)
        ..cubicTo(58, 35, 38, 34, 36, 43)
        ..cubicTo(34, 52, 60, 51, 60, 62)
        ..cubicTo(60, 73, 38, 74, 34, 66),
      stroke(w.dollar, dw),
    );
    canvas.restore();
    canvas.drawCircle(Offset(48, small ? 16 : 18), small ? 9 : 6.5, Paint()..color = w.head);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BeetlePainter old) => old.w != w || old.small != small;
}

/// "Bug Syndicate" with "Bug" in gold.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 17});
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: 'Bug', style: ts(size, FontWeight.w800, p.dark ? p.gold : p.goldRim)),
        TextSpan(text: ' Syndicate', style: ts(size, FontWeight.w800, p.ink)),
      ]),
      maxLines: 1,
    );
  }
}

/// Fine wavy security lines, like the background of a printed check.
class GuillochePainter extends CustomPainter {
  GuillochePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    const period = 120.0;
    for (var row = 0.0; row < size.height + 48; row += 48) {
      for (var k = 0; k < 6; k++) {
        final amp = k.isEven ? 9.0 : 13.0;
        final phase = k * math.pi / 3;
        final path = Path();
        for (var x = 0.0; x <= size.width + 4; x += 4) {
          final y = row + 24 + amp * math.sin(2 * math.pi * x / period + phase);
          if (x == 0) {
            path.moveTo(x, y);
          } else {
            path.lineTo(x, y);
          }
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant GuillochePainter old) => old.color != color;
}
