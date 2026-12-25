import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 다음 마일스톤까지 실시간으로 차오르는 원형 프로그레스 링 (on-timer 비주얼 감성)
class CircularProgressRing extends StatelessWidget {
  final double progress; // 0.0 ~ 1.0
  final Color color;
  final bool isDark;
  final double maxSize;
  final double strokeWidth;
  final Widget child;

  const CircularProgressRing({
    super.key,
    required this.progress,
    required this.color,
    required this.isDark,
    this.maxSize = 236.0,
    this.strokeWidth = 14.0,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxSide = constraints.hasBoundedHeight
            ? math.min(constraints.maxWidth, constraints.maxHeight)
            : constraints.maxWidth;
        final size = math.min(maxSide, maxSize);
        return CustomPaint(
          size: Size(size, size),
          painter: _CircularProgressRingPainter(
            progress: progress.clamp(0.0, 1.0),
            color: color,
            isDark: isDark,
            strokeWidth: strokeWidth,
          ),
          child: SizedBox(
            width: size,
            height: size,
            child: Center(child: child),
          ),
        );
      },
    );
  }
}

class _CircularProgressRingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final bool isDark;
  final double strokeWidth;

  _CircularProgressRingPainter({
    required this.progress,
    required this.color,
    required this.isDark,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth * 1.6) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // 트랙
    final trackPaint = Paint()
      ..color = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress <= 0.001) {
      // 0%일 때도 12시 시작점 미세 점 표시
      final startDot = Offset(center.dx, center.dy - radius);
      canvas.drawCircle(
        startDot,
        strokeWidth * 0.34,
        Paint()..color = color.withValues(alpha: 0.45),
      );
      return;
    }

    const startAngle = -math.pi / 2;
    final sweepAngle = 2 * math.pi * progress;

    // 은은한 글로우
    final glowPaint = Paint()
      ..color = color.withValues(alpha: isDark ? 0.32 : 0.20)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth + 6
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    canvas.drawArc(rect, startAngle, sweepAngle, false, glowPaint);

    // 메인 진행 원호
    final arcPaint = Paint()
      ..shader = SweepGradient(
        startAngle: 0.0,
        endAngle: 2 * math.pi,
        colors: [
          color.withValues(alpha: 0.85),
          color,
          color,
        ],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, startAngle, sweepAngle, false, arcPaint);

    // 끝점 하이라이트 도트
    final endAngle = startAngle + sweepAngle;
    final tip = Offset(
      center.dx + math.cos(endAngle) * radius,
      center.dy + math.sin(endAngle) * radius,
    );
    canvas.drawCircle(
      tip,
      strokeWidth * 0.32,
      Paint()..color = Colors.white.withValues(alpha: 0.92),
    );
  }

  @override
  bool shouldRepaint(covariant _CircularProgressRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.isDark != isDark ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
