import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:star_arrow_escape/contracts/game_contracts.dart';

/// Shared OLED Zen dark-mode palette and visual tokens for StarPath UI.
///
/// Matches the dark celestial canvas palette without importing `lib/game_engine/`.
abstract final class ZenUiColors {
  static const Color background = Color(0xFF090D16);
  static const Color surface = Color(0xFF111827);
  static const Color surfaceElevated = Color(0xFF172033);
  static const Color surfaceTranslucent = Color(0xD90E1525);
  static const Color border = Color(0xFF1E293B);
  static const Color borderSubtle = Color(0x3394A3B8);

  static const Color skyCyan = Color(0xFF38BDF8);
  static const Color skyCyanSoft = Color(0x2638BDF8);
  static const Color starlightGold = Color(0xFFFCD34D);
  static const Color starlightGoldSoft = Color(0x26FCD34D);
  static const Color coral = Color(0xFFF87171);
  static const Color coralSoft = Color(0x26F87171);
  static const Color emerald = Color(0xFF34D399);

  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);
}

/// Reusable dark translucent glass pill container.
class ZenGlassContainer extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadiusGeometry borderRadius;
  final Color? backgroundColor;
  final Color? borderColor;
  final List<BoxShadow>? boxShadow;

  const ZenGlassContainer({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.backgroundColor,
    this.borderColor,
    this.boxShadow,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? ZenUiColors.surfaceTranslucent,
        borderRadius: borderRadius,
        border: Border.all(
          color: borderColor ?? ZenUiColors.borderSubtle,
          width: 1,
        ),
        boxShadow:
            boxShadow ??
            const [
              BoxShadow(
                color: Color(0x66000000),
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
            ],
      ),
      child: child,
    );
  }
}

/// Small subtle Rewarded Video ("AD" / play) indicator chip used across HUD & dialogs.
class RewardVideoBadge extends StatelessWidget {
  final Color color;
  final double iconSize;

  const RewardVideoBadge({
    super.key,
    this.color = ZenUiColors.starlightGold,
    this.iconSize = 14,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.45), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.play_arrow_rounded, size: iconSize, color: color),
          const SizedBox(width: 1),
          Text(
            'RV',
            style: TextStyle(
              color: color,
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }
}

/// Renders a crisp mini vector preview of a [ShapeMask]'s active cells and star nodes.
class ConstellationPreview extends StatelessWidget {
  final ShapeMask mask;
  final bool isUnlocked;
  final double size;
  final bool showGlow;

  const ConstellationPreview({
    super.key,
    required this.mask,
    this.isUnlocked = true,
    this.size = 96,
    this.showGlow = true,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _ConstellationPreviewPainter(
          mask: mask,
          isUnlocked: isUnlocked,
          showGlow: showGlow,
        ),
      ),
    );
  }
}

class _ConstellationPreviewPainter extends CustomPainter {
  final ShapeMask mask;
  final bool isUnlocked;
  final bool showGlow;

  _ConstellationPreviewPainter({
    required this.mask,
    required this.isUnlocked,
    required this.showGlow,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final double padding = size.shortestSide * 0.14;
    final double drawableWidth = math.max(1, size.width - padding * 2);
    final double drawableHeight = math.max(1, size.height - padding * 2);

    final int gridWidth = math.max(1, mask.width);
    final int gridHeight = math.max(1, mask.height);
    final double cellSize = math.min(
      drawableWidth / gridWidth,
      drawableHeight / gridHeight,
    );
    final double offsetX = (size.width - cellSize * gridWidth) / 2;
    final double offsetY = (size.height - cellSize * gridHeight) / 2;

    Offset pointToOffset(GridPoint point) => Offset(
      offsetX + (point.x + 0.5) * cellSize,
      offsetY + (point.y + 0.5) * cellSize,
    );

    if (showGlow && isUnlocked) {
      final Paint auraPaint = Paint()
        ..shader = RadialGradient(
          colors: [
            ZenUiColors.starlightGold.withValues(alpha: 0.24),
            ZenUiColors.skyCyan.withValues(alpha: 0.08),
            Colors.transparent,
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
      canvas.drawCircle(
        Offset(size.width / 2, size.height / 2),
        size.shortestSide * 0.48,
        auraPaint,
      );
    }

    // Subtle silhouette cells.
    final Paint cellPaint = Paint()
      ..color = isUnlocked
          ? ZenUiColors.skyCyan.withValues(alpha: 0.24)
          : ZenUiColors.textMuted.withValues(alpha: 0.16)
      ..style = PaintingStyle.fill;

    for (final GridPoint cell in mask.activeCells) {
      final Offset center = pointToOffset(cell);
      canvas.drawCircle(center, math.max(1.5, cellSize * 0.18), cellPaint);
    }

    if (!isUnlocked) {
      return;
    }

    final List<GridPoint> nodes = mask.starNodes.isNotEmpty
        ? mask.starNodes
        : mask.activeCells.take(6).toList();

    if (nodes.length >= 2) {
      final Paint glowLine = Paint()
        ..color = ZenUiColors.starlightGold.withValues(alpha: 0.32)
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;

      final Paint coreLine = Paint()
        ..color = ZenUiColors.starlightGold.withValues(alpha: 0.85)
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;

      final Path path = Path();
      final Offset first = pointToOffset(nodes.first);
      path.moveTo(first.dx, first.dy);
      for (int i = 1; i < nodes.length; i++) {
        final Offset pt = pointToOffset(nodes[i]);
        path.lineTo(pt.dx, pt.dy);
      }
      canvas.drawPath(path, glowLine);
      canvas.drawPath(path, coreLine);
    }

    final Paint starGlow = Paint()
      ..color = ZenUiColors.starlightGold.withValues(alpha: 0.4);
    final Paint starCore = Paint()..color = ZenUiColors.textPrimary;

    for (final GridPoint node in nodes) {
      final Offset center = pointToOffset(node);
      canvas.drawCircle(center, math.max(3.5, cellSize * 0.24), starGlow);
      canvas.drawCircle(center, math.max(1.8, cellSize * 0.12), starCore);
    }
  }

  @override
  bool shouldRepaint(covariant _ConstellationPreviewPainter oldDelegate) {
    return oldDelegate.mask != mask ||
        oldDelegate.isUnlocked != isUnlocked ||
        oldDelegate.showGlow != showGlow;
  }
}

/// Formats a category identifier (e.g. "constellation") for display.
String formatMaskCategory(String category) {
  if (category.isEmpty) return 'Constellation';
  return category
      .split(RegExp(r'[\s_-]+'))
      .where((part) => part.isNotEmpty)
      .map(
        (part) => '${part[0].toUpperCase()}${part.substring(1).toLowerCase()}',
      )
      .join(' ');
}
