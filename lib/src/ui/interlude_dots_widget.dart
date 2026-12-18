import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import '../models/lyrics_data.dart';

/// 单个圆点在当前帧的视觉状态。
@immutable
class DesktopInterludeDotState {
  const DesktopInterludeDotState({
    required this.opacity,
    required this.scale,
  });

  final double opacity;
  final double scale;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DesktopInterludeDotState &&
        other.opacity == opacity &&
        other.scale == scale;
  }

  @override
  int get hashCode => Object.hash(opacity, scale);
}

/// 三个圆点指示器在当前帧的完整渲染参数。
@immutable
class DesktopInterludeDotsFrame {
  const DesktopInterludeDotsFrame({
    required this.dots,
    required this.groupOpacity,
    required this.groupScale,
  });

  final List<DesktopInterludeDotState> dots;
  final double groupOpacity;
  final double groupScale;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! DesktopInterludeDotsFrame) return false;
    if (other.groupOpacity != groupOpacity || other.groupScale != groupScale) {
      return false;
    }
    if (other.dots.length != dots.length) return false;
    for (int i = 0; i < dots.length; i++) {
      if (other.dots[i] != dots[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
        Object.hashAll(dots),
        groupOpacity,
        groupScale,
      );
}

/// 计算间奏三点指示器在 [elapsedMs] 时刻的动画帧。
///
/// 动效分三阶段：
/// 1. 入场淡入（前 `enterDurationMs`）：整体平滑浮现；
/// 2. 逐点渐亮（`0 .. durationMs - exitDurationMs`）：三个点依次从暗到亮；
/// 3. 退场衔接（最后 `exitDurationMs`）：三个点全部亮起后整体先变大、再变小并淡出消失。
DesktopInterludeDotsFrame computeDesktopInterludeDotsFrame({
  required int elapsedMs,
  required int durationMs,
}) {
  const double inactiveDotOpacity = 0.26;
  const double inactiveDotScale = 0.88;
  const int enterDurationMs = 360;
  const int maxExitDurationMs = 560;
  const double expandPhaseFraction = 0.38;
  const double peakScale = 1.22;
  const double endScale = 0.55;

  if (durationMs <= 0 || elapsedMs >= durationMs) {
    return const DesktopInterludeDotsFrame(
      dots: [
        DesktopInterludeDotState(opacity: 1.0, scale: 1.0),
        DesktopInterludeDotState(opacity: 1.0, scale: 1.0),
        DesktopInterludeDotState(opacity: 1.0, scale: 1.0),
      ],
      groupOpacity: 0.0,
      groupScale: endScale,
    );
  }

  final clampedElapsed = math.max(0, elapsedMs);
  final exitDurationMs =
      math.min(maxExitDurationMs, (durationMs * 0.25).round());
  final exitStartMs = math.max(1, durationMs - exitDurationMs);

  // 1. 入场淡入
  final double enterT = (clampedElapsed / enterDurationMs).clamp(0.0, 1.0);
  final double enterOpacity = Curves.easeOut.transform(enterT);
  final double enterScale =
      ui.lerpDouble(0.86, 1.0, Curves.easeOutCubic.transform(enterT))!;

  // 2. 三个点依次亮起
  final double segmentMs = exitStartMs / 3.0;
  final dots = List<DesktopInterludeDotState>.generate(3, (index) {
    final segStart = index * segmentMs;
    final rawProgress =
        ((clampedElapsed - segStart) / segmentMs).clamp(0.0, 1.0);
    final opacity = ui.lerpDouble(
      inactiveDotOpacity,
      1.0,
      Curves.easeInOut.transform(rawProgress),
    )!;
    final scale = ui.lerpDouble(
      inactiveDotScale,
      1.0,
      Curves.easeOutCubic.transform(rawProgress),
    )!;
    return DesktopInterludeDotState(opacity: opacity, scale: scale);
  }, growable: false);

  // 3. 结尾退场：先变大 -> 后变小并淡出消失
  double exitOpacity = 1.0;
  double exitScale = 1.0;
  if (clampedElapsed >= exitStartMs && exitDurationMs > 0) {
    final exitT =
        ((clampedElapsed - exitStartMs) / exitDurationMs).clamp(0.0, 1.0);
    if (exitT <= expandPhaseFraction) {
      final expandU = (exitT / expandPhaseFraction).clamp(0.0, 1.0);
      exitScale = ui.lerpDouble(
        1.0,
        peakScale,
        Curves.easeOutCubic.transform(expandU),
      )!;
      exitOpacity = 1.0;
    } else {
      final shrinkU =
          ((exitT - expandPhaseFraction) / (1.0 - expandPhaseFraction))
              .clamp(0.0, 1.0);
      exitScale = ui.lerpDouble(
        peakScale,
        endScale,
        Curves.easeInCubic.transform(shrinkU),
      )!;
      exitOpacity = ui.lerpDouble(
        1.0,
        0.0,
        Curves.easeInQuad.transform(shrinkU),
      )!;
    }
  }

  return DesktopInterludeDotsFrame(
    dots: dots,
    groupOpacity: (enterOpacity * exitOpacity).clamp(0.0, 1.0),
    groupScale: enterScale * exitScale,
  );
}

/// 桌面歌词伴奏三点进度指示器。
class DesktopInterludeDotsWidget extends StatelessWidget {
  const DesktopInterludeDotsWidget({
    super.key,
    required this.startMs,
    required this.endMs,
    required this.currentMs,
    required this.style,
  });

  final int startMs;
  final int endMs;
  final int currentMs;
  final DesktopLyricsStyle style;

  @override
  Widget build(BuildContext context) {
    final durationMs = math.max(0, endMs - startMs);
    final elapsedMs = currentMs - startMs;
    final frame = computeDesktopInterludeDotsFrame(
      elapsedMs: elapsedMs,
      durationMs: durationMs,
    );

    final double dotDiameter = (style.fontSize * 0.42).clamp(8.0, 24.0);
    final double dotSpacing = dotDiameter * 0.85;
    final double containerHeight = style.fontSize * 1.2;
    final double totalWidth = dotDiameter * 3 + dotSpacing * 2;

    return SizedBox(
      height: containerHeight,
      width: double.infinity,
      child: Align(
        alignment:
            style.alignment == 'left' ? Alignment.centerLeft : Alignment.center,
        child: CustomPaint(
          size: Size(totalWidth, containerHeight),
          painter: _DesktopInterludeDotsPainter(
            frame: frame,
            color: Color(style.activeColor),
            hasShadow: style.hasShadow,
            dotDiameter: dotDiameter,
            dotSpacing: dotSpacing,
          ),
        ),
      ),
    );
  }
}

class _DesktopInterludeDotsPainter extends CustomPainter {
  const _DesktopInterludeDotsPainter({
    required this.frame,
    required this.color,
    required this.hasShadow,
    required this.dotDiameter,
    required this.dotSpacing,
  });

  final DesktopInterludeDotsFrame frame;
  final Color color;
  final bool hasShadow;
  final double dotDiameter;
  final double dotSpacing;

  @override
  void paint(Canvas canvas, Size size) {
    if (frame.groupOpacity <= 0.001 || frame.groupScale <= 0.001) {
      return;
    }

    final center = Offset(size.width / 2, size.height / 2);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(frame.groupScale, frame.groupScale);
    canvas.translate(-center.dx, -center.dy);

    final baseRadius = dotDiameter / 2;
    final paint = Paint()..isAntiAlias = true;
    final shadowPaint = hasShadow
        ? (Paint()
          ..isAntiAlias = true
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0))
        : null;

    for (int i = 0; i < frame.dots.length; i++) {
      final dot = frame.dots[i];
      final effectiveAlpha =
          (dot.opacity * frame.groupOpacity).clamp(0.0, 1.0);
      if (effectiveAlpha <= 0.001) continue;

      final cx = baseRadius + i * (dotDiameter + dotSpacing);
      final cy = size.height / 2;
      final radius = baseRadius * dot.scale;

      if (shadowPaint != null) {
        shadowPaint.color = Colors.black.withValues(alpha: 0.72 * effectiveAlpha);
        canvas.drawCircle(Offset(cx, cy + 2), radius, shadowPaint);
      }

      paint.color = color.withValues(alpha: effectiveAlpha);
      canvas.drawCircle(Offset(cx, cy), radius, paint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _DesktopInterludeDotsPainter oldDelegate) {
    return oldDelegate.frame != frame ||
        oldDelegate.color != color ||
        oldDelegate.hasShadow != hasShadow ||
        oldDelegate.dotDiameter != dotDiameter ||
        oldDelegate.dotSpacing != dotSpacing;
  }
}
