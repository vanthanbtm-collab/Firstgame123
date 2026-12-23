import 'dart:ui';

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

  /// Sky-cyan active arrow stroke (`#38BDF8`).
  static const Color activeArrow = Color(0xFF38BDF8);

  /// Brighter sky-cyan highlight when an arrow is pressed/previewing.
  static const Color activeArrowPressed = Color(0xFF7DD3FC);

  /// Starlight amber for Smart Hint, Star Break, and Constellation glow (`#FCD34D`).
  static const Color starlightAmber = Color(0xFFFCD34D);

  /// Warm pale starlight core for constellation lines and twinkling stars.
  static const Color starlightCore = Color(0xFFFEF3C7);

  /// Gentle coral for blocked tap shake & pulse (`#F87171`).
  static const Color blockedCoral = Color(0xFFF87171);

  /// Default logical size (in world units) of a single grid cell.
  static const double defaultCellSize = 52.0;

  /// Forgiveness radius (in canvas logical pixels) between tap-down and tap-up
  /// for Zero Accidental Tap UX.
  static const double tapForgivenessRadius = 28.0;

  /// Smooth 220ms cubic-out slide-off duration when an arrow escapes.
  static const double escapeAnimationDuration = 0.220;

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
