import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../models/speech_attempt.dart';

/// Line chart of pronunciation/fluency scores over completed attempts,
/// oldest → newest. Drawn with a [CustomPainter] — no chart dependency.
class ProgressChart extends StatelessWidget {
  final List<SpeechAttempt> attempts;
  final double height;

  const ProgressChart({super.key, required this.attempts, this.height = 160});

  @override
  Widget build(BuildContext context) {
    final done =
        attempts
            .where(
              (a) => a.status == SpeechAttemptStatus.done && a.analysis != null,
            )
            .toList()
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    if (done.isEmpty) {
      return SizedBox(
        height: height,
        child: const Center(
          child: Text(
            'No analyzed recordings yet.\nRecord, then stop to auto-analyze.',
          ),
        ),
      );
    }
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _ProgressPainter(done)),
    );
  }
}

class _ProgressPainter extends CustomPainter {
  final List<SpeechAttempt> attempts;
  _ProgressPainter(this.attempts);

  static const _leftPad = 36.0;
  static const _rightPad = 12.0;
  static const _topPad = 14.0;
  static const _bottomPad = 18.0;

  void _drawLabel(Canvas canvas, String text, Offset offset, Color color) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: 10),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    painter.paint(canvas, offset);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final plotW = size.width - _leftPad - _rightPad;
    final plotH = size.height - _topPad - _bottomPad;
    final gridPaint = Paint()
      ..color = Colors.grey.withValues(alpha: 0.25)
      ..strokeWidth = 1;

    for (final value in [0, 50, 100]) {
      final y = _topPad + plotH * (1 - value / 100);
      canvas.drawLine(
        Offset(_leftPad, y),
        Offset(_leftPad + plotW, y),
        gridPaint,
      );
      _drawLabel(canvas, '$value', Offset(2, y - 6), Colors.grey.shade600);
    }

    Offset pointFor(int index, double score) {
      final x = attempts.length == 1
          ? _leftPad + plotW / 2
          : _leftPad + plotW * (index / (attempts.length - 1));
      final y = _topPad + plotH * (1 - (score.clamp(0, 100) / 100));
      return Offset(x, y);
    }

    void drawSeries(double? Function(SpeechAttempt) scoreOf, Color color) {
      final points = <Offset>[];
      for (var i = 0; i < attempts.length; i++) {
        final score = scoreOf(attempts[i]);
        if (score == null) continue;
        points.add(pointFor(i, score));
      }
      if (points.isEmpty) return;
      final linePaint = Paint()
        ..color = color
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (final p in points.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, linePaint);
      for (final p in points) {
        canvas.drawCircle(p, 4, Paint()..color = color);
      }
    }

    drawSeries((a) => a.analysis?.pronunciationScore, Colors.blue);
    drawSeries((a) => a.analysis?.fluencyScore, Colors.orange);
  }

  @override
  bool shouldRepaint(covariant _ProgressPainter oldDelegate) =>
      oldDelegate.attempts.length != attempts.length ||
      (attempts.isNotEmpty &&
          oldDelegate.attempts.isNotEmpty &&
          attempts.last.analysis?.pronunciationScore !=
              oldDelegate.attempts.last.analysis?.pronunciationScore);
}

class ProgressLegend extends StatelessWidget {
  const ProgressLegend({super.key});

  @override
  Widget build(BuildContext context) {
    Widget dot(Color color, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label),
      ],
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        dot(Colors.blue, 'Pronunciation'),
        const SizedBox(width: 16),
        dot(Colors.orange, 'Fluency'),
      ],
    );
  }
}
