import 'dart:ui';

import 'package:star_arrow_escape/contracts/game_contracts.dart';

/// OLED Dark-Mode visual palette, animation timings, and layout constants
/// for the StarPath: Arrow Escape Flame canvas engine.
abstract final class ZenTheme {
  /// Deep OLED midnight background (`#090D16`).
  static const Color background = Color(0xFF090D16);

  /// Subtle slate grid dots (`#1E293B`).
  static const Color gridDot = Color(0xFF1E293B);

  /// Faint framing dots for inactive cells inside the mask bounding box.
  static const Color gridDotFaint = Color(0x661E293B);

  /// Subtle dark tile backdrop behind active arrows.
  static const Color arrowTileSurface = Color(0xCC111827);

  /// Subtle tile border in idle state.
  static const Color arrowTileBorder = Color(0x66334155);

  /// Primary sky-cyan active arrow stroke (`#38BDF8`).
  static const Color activeArrow = Color(0xFF38BDF8);

  /// Brighter sky-cyan highlight when an arrow is pressed/previewing.
  static const Color activeArrowPressed = Color(0xFF7DD3FC);

  // ---------------------------------------------------------------------------
  // 4-Direction Calm Zen Palette (instant visual scanning on large boards)
  // ---------------------------------------------------------------------------

  /// Up arrow: serene sky cyan (`#38BDF8`).
  static const Color arrowUp = Color(0xFF38BDF8);
  static const Color arrowUpPressed = Color(0xFF7DD3FC);

  /// Down arrow: soft periwinkle indigo (`#818CF8`).
  static const Color arrowDown = Color(0xFF818CF8);
  static const Color arrowDownPressed = Color(0xFFA5B4FC);

  /// Left arrow: calm Zen teal (`#2DD4BF`).
  static const Color arrowLeft = Color(0xFF2DD4BF);
  static const Color arrowLeftPressed = Color(0xFF5EEAD4);

  /// Right arrow: warm Zen amber (`#FBBF24`).
  static const Color arrowRight = Color(0xFFFBBF24);
  static const Color arrowRightPressed = Color(0xFFFDE68A);

  /// Starlight amber for Smart Hint, Star Break, and Constellation glow (`#FCD34D`).
  static const Color starlightAmber = Color(0xFFFCD34D);

  /// Warm pale starlight core for constellation lines and twinkling stars.
  static const Color starlightCore = Color(0xFFFEF3C7);

  /// Gentle coral for blocked tap shake & pulse (`#F87171`).
  static const Color blockedCoral = Color(0xFFF87171);

  /// Returns the idle Zen color corresponding to [direction].
  static Color arrowColorFor(ArrowDirection direction) {
    return switch (direction) {
      ArrowDirection.up => arrowUp,
      ArrowDirection.down => arrowDown,
      ArrowDirection.left => arrowLeft,
      ArrowDirection.right => arrowRight,
    };
  }

  /// Returns the highlighted/pressed Zen color corresponding to [direction].
  static Color arrowPressedColorFor(ArrowDirection direction) {
    return switch (direction) {
      ArrowDirection.up => arrowUpPressed,
      ArrowDirection.down => arrowDownPressed,
      ArrowDirection.left => arrowLeftPressed,
      ArrowDirection.right => arrowRightPressed,
    };
  }

  /// Default logical size (in world units) of a single grid cell.
  static const double defaultCellSize = 52.0;

  /// Minimum responsive cell size on compact phones / wide boards.
  static const double minCellSize = 32.0;

  /// Maximum responsive cell size on large tablets / desktop browsers.
  static const double maxCellSize = 62.0;

  /// Forgiveness radius (in canvas logical pixels) between tap-down and tap-up
  /// for Zero Accidental Tap UX.
  static const double tapForgivenessRadius = 28.0;

  /// Smooth 220ms cubic-out slide-off duration when an arrow escapes.
  static const double escapeAnimationDuration = 0.220;

  /// Luminous particle burst duration when an arrow escapes or dissolves.
  static const double escapeBurstDuration = 0.420;

  /// Gentle 180ms horizontal shake + coral pulse duration on blocked taps.
  static const double blockedShakeDuration = 0.180;

  /// Horizontal shake peak amplitude in world units.
  static const double blockedShakeAmplitude = 6.5;

  /// Star Break golden dissolve duration in seconds.
  static const double starBreakDuration = 0.240;

  /// Duration in seconds for golden constellation lines to trace across star nodes.
  static const double constellationRevealDuration = 0.90;

  /// Camera pinch-to-zoom minimum bound.
  static const double minZoom = 0.45;

  /// Camera pinch-to-zoom maximum bound.
  static const double maxZoom = 2.60;

  /// Exponential damping speed for smooth pinch-to-zoom and drag-to-pan.
  static const double cameraSmoothing = 18.0;
}
