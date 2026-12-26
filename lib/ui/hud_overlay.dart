import 'package:material_ui/material_ui.dart';

import 'package:star_arrow_escape/ui/zen_ui_theme.dart';

/// Minimalist floating Zen HUD overlay for full-screen gameplay.
///
/// Reserves zero bottom banner space so the Flame canvas occupies the full
/// viewport. Only the top and bottom floating controls intercept pointer events.
class ZenHudOverlay extends StatelessWidget {
  final int levelNumber;
  final String maskTitle;
  final int hearts;
  final int maxHearts;
  final int undoCharges;
  final int? remainingSeconds;
  final int? totalSeconds;
  final bool isStarBreakMode;
  final bool showTutorialHint;
  final VoidCallback onUndo;
  final VoidCallback onSmartHint;
  final VoidCallback onToggleStarBreak;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenStarAtlas;
  final VoidCallback? onOpenDaily;

  const ZenHudOverlay({
    super.key,
    required this.levelNumber,
    required this.maskTitle,
    required this.hearts,
    this.maxHearts = 3,
    required this.undoCharges,
    this.remainingSeconds,
    this.totalSeconds,
    this.isStarBreakMode = false,
    this.showTutorialHint = false,
    required this.onUndo,
    required this.onSmartHint,
    required this.onToggleStarBreak,
    required this.onOpenSettings,
    required this.onOpenStarAtlas,
    this.onOpenDaily,
  });

  static const Key undoButtonKey = Key('hud_undo_button');
  static const Key smartHintButtonKey = Key('hud_smart_hint_button');
  static const Key starBreakButtonKey = Key('hud_star_break_button');
  static const Key settingsButtonKey = Key('hud_settings_button');
  static const Key starAtlasButtonKey = Key('hud_star_atlas_button');
  static const Key dailyButtonKey = Key('hud_daily_button');
  static const Key timerBadgeKey = Key('hud_timer_badge');
  static const Key timerBarKey = Key('hud_timer_bar');
  static const Key tutorialHintKey = Key('hud_tutorial_hint');

  static const double maxHudWidth = 480.0;

  static String formatCountdown(int seconds) {
    final int clamped = seconds < 0 ? 0 : seconds;
    final int mins = clamped ~/ 60;
    final int secs = clamped % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: maxHudWidth),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _TopHudBar(
                      levelNumber: levelNumber,
                      maskTitle: maskTitle,
                      hearts: hearts,
                      maxHearts: maxHearts,
                      remainingSeconds: remainingSeconds,
                      totalSeconds: totalSeconds,
                      onOpenSettings: onOpenSettings,
                      onOpenStarAtlas: onOpenStarAtlas,
                      onOpenDaily: onOpenDaily,
                    ),
                    if (remainingSeconds != null &&
                        totalSeconds != null &&
                        totalSeconds! > 0) ...[
                      const SizedBox(height: 8),
                      _ZenCountdownBar(
                        key: timerBarKey,
                        remainingSeconds: remainingSeconds!,
                        totalSeconds: totalSeconds!,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: maxHudWidth),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isStarBreakMode) ...[
                      ZenGlassContainer(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        borderRadius: BorderRadius.circular(999),
                        backgroundColor: const Color(0xE6181F32),
                        borderColor: ZenUiColors.starlightGold.withValues(
                          alpha: 0.65,
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.auto_awesome_rounded,
                              size: 16,
                              color: ZenUiColors.starlightGold,
                            ),
                            SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                'Star Break active — tap any arrow to clear',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: ZenUiColors.starlightGold,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ] else if (showTutorialHint) ...[
                      ZenGlassContainer(
                        key: tutorialHintKey,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        borderRadius: BorderRadius.circular(999),
                        backgroundColor: const Color(0xE011192B),
                        borderColor: ZenUiColors.skyCyan.withValues(
                          alpha: 0.48,
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.touch_app_rounded,
                              size: 15,
                              color: ZenUiColors.skyCyan,
                            ),
                            SizedBox(width: 7),
                            Flexible(
                              child: Text(
                                'Hold an arrow to aim laser • Release to launch',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: ZenUiColors.textPrimary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    _BottomActionBar(
                      undoCharges: undoCharges,
                      isStarBreakMode: isStarBreakMode,
                      onUndo: onUndo,
                      onSmartHint: onSmartHint,
                      onToggleStarBreak: onToggleStarBreak,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopHudBar extends StatelessWidget {
  final int levelNumber;
  final String maskTitle;
  final int hearts;
  final int maxHearts;
  final int? remainingSeconds;
  final int? totalSeconds;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenStarAtlas;
  final VoidCallback? onOpenDaily;

  const _TopHudBar({
    required this.levelNumber,
    required this.maskTitle,
    required this.hearts,
    required this.maxHearts,
    this.remainingSeconds,
    this.totalSeconds,
    required this.onOpenSettings,
    required this.onOpenStarAtlas,
    this.onOpenDaily,
  });

  Color _timerAccent(int remaining, int total) {
    final double ratio = total <= 0 ? 0.0 : (remaining / total).clamp(0.0, 1.0);
    if (remaining <= 10 || ratio <= 0.20) {
      return ZenUiColors.coral;
    }
    if (ratio <= 0.42) {
      return ZenUiColors.starlightGold;
    }
    return ZenUiColors.skyCyan;
  }

  @override
  Widget build(BuildContext context) {
    final int clampedMax = maxHearts < 1 ? 3 : maxHearts;
    final int clampedHearts = hearts.clamp(0, clampedMax);
    final int? rem = remainingSeconds;
    final int? tot = totalSeconds;
    final Color? timerColor = (rem != null && tot != null && tot > 0)
        ? _timerAccent(rem, tot)
        : null;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: ZenGlassContainer(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            borderRadius: BorderRadius.circular(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        maskTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: ZenUiColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                    if (rem != null && timerColor != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        key: ZenHudOverlay.timerBadgeKey,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: timerColor.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: timerColor.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.timer_outlined,
                              size: 11,
                              color: timerColor,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              ZenHudOverlay.formatCountdown(rem),
                              style: TextStyle(
                                color: timerColor,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: ZenUiColors.skyCyanSoft,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: ZenUiColors.skyCyan.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          'LV $levelNumber',
                          style: const TextStyle(
                            color: ZenUiColors.skyCyan,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ...List.generate(clampedMax, (int index) {
                        final bool filled = index < clampedHearts;
                        return Padding(
                          padding: const EdgeInsets.only(right: 3),
                          child: Icon(
                            filled
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            size: 14,
                            color: filled
                                ? ZenUiColors.coral
                                : ZenUiColors.textMuted.withValues(alpha: 0.55),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        if (onOpenDaily != null) ...[
          _HudIconButton(
            key: ZenHudOverlay.dailyButtonKey,
            icon: Icons.calendar_month_rounded,
            tooltip: 'Daily Constellation',
            accentColor: ZenUiColors.starlightGold,
            onTap: onOpenDaily!,
          ),
          const SizedBox(width: 6),
        ],
        _HudIconButton(
          key: ZenHudOverlay.starAtlasButtonKey,
          icon: Icons.auto_awesome_mosaic_rounded,
          tooltip: 'Star Atlas',
          accentColor: ZenUiColors.skyCyan,
          onTap: onOpenStarAtlas,
        ),
        const SizedBox(width: 6),
        _HudIconButton(
          key: ZenHudOverlay.settingsButtonKey,
          icon: Icons.settings_rounded,
          tooltip: 'Settings',
          accentColor: ZenUiColors.textSecondary,
          onTap: onOpenSettings,
        ),
      ],
    );
  }
}

class _ZenCountdownBar extends StatelessWidget {
  final int remainingSeconds;
  final int totalSeconds;

  const _ZenCountdownBar({
    super.key,
    required this.remainingSeconds,
    required this.totalSeconds,
  });

  @override
  Widget build(BuildContext context) {
    final double ratio = totalSeconds <= 0
        ? 0.0
        : (remainingSeconds / totalSeconds).clamp(0.0, 1.0);
    final bool isUrgent = remainingSeconds <= 10 || ratio <= 0.20;
    final Color barColor = isUrgent
        ? ZenUiColors.coral
        : ratio <= 0.42
        ? ZenUiColors.starlightGold
        : ZenUiColors.skyCyan;

    return Container(
      height: 6,
      width: double.infinity,
      decoration: BoxDecoration(
        color: ZenUiColors.surfaceTranslucent,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: isUrgent
              ? ZenUiColors.coral.withValues(alpha: 0.55)
              : ZenUiColors.borderSubtle,
          width: 0.8,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Align(
        alignment: Alignment.centerLeft,
        child: TweenAnimationBuilder<double>(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
          tween: Tween<double>(end: ratio),
          builder: (BuildContext context, double value, _) {
            return FractionallySizedBox(
              widthFactor: value.clamp(0.0, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [barColor.withValues(alpha: 0.78), barColor],
                  ),
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color: barColor.withValues(alpha: isUrgent ? 0.55 : 0.30),
                      blurRadius: isUrgent ? 10 : 6,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _HudIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final Color accentColor;
  final VoidCallback onTap;

  const _HudIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: ZenGlassContainer(
            padding: const EdgeInsets.all(10),
            borderRadius: BorderRadius.circular(14),
            child: Icon(icon, size: 19, color: accentColor),
          ),
        ),
      ),
    );
  }
}

class _BottomActionBar extends StatelessWidget {
  final int undoCharges;
  final bool isStarBreakMode;
  final VoidCallback onUndo;
  final VoidCallback onSmartHint;
  final VoidCallback onToggleStarBreak;

  const _BottomActionBar({
    required this.undoCharges,
    required this.isStarBreakMode,
    required this.onUndo,
    required this.onSmartHint,
    required this.onToggleStarBreak,
  });

  @override
  Widget build(BuildContext context) {
    final bool hasFreeUndo = undoCharges > 0;

    return Row(
      children: [
        Expanded(
          child: _HudActionPill(
            key: ZenHudOverlay.undoButtonKey,
            icon: Icons.undo_rounded,
            label: 'Undo',
            accentColor: ZenUiColors.skyCyan,
            onTap: onUndo,
            trailing: hasFreeUndo
                ? Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: ZenUiColors.skyCyanSoft,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '$undoCharges',
                      style: const TextStyle(
                        color: ZenUiColors.skyCyan,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                : const RewardVideoBadge(),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _HudActionPill(
            key: ZenHudOverlay.smartHintButtonKey,
            icon: Icons.lightbulb_outline_rounded,
            label: 'Smart Hint',
            accentColor: ZenUiColors.starlightGold,
            onTap: onSmartHint,
            trailing: const RewardVideoBadge(),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _HudActionPill(
            key: ZenHudOverlay.starBreakButtonKey,
            icon: Icons.auto_awesome_rounded,
            label: 'Star Break',
            accentColor: ZenUiColors.starlightGold,
            isActive: isStarBreakMode,
            onTap: onToggleStarBreak,
            trailing: isStarBreakMode
                ? Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: ZenUiColors.starlightGold.withValues(alpha: 0.24),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'ON',
                      style: TextStyle(
                        color: ZenUiColors.starlightGold,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  )
                : const RewardVideoBadge(),
          ),
        ),
      ],
    );
  }
}

class _HudActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color accentColor;
  final bool isActive;
  final Widget trailing;
  final VoidCallback onTap;

  const _HudActionPill({
    super.key,
    required this.icon,
    required this.label,
    required this.accentColor,
    this.isActive = false,
    required this.trailing,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      selected: isActive,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
            decoration: BoxDecoration(
              color: isActive
                  ? accentColor.withValues(alpha: 0.2)
                  : ZenUiColors.surfaceTranslucent,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: isActive
                    ? accentColor.withValues(alpha: 0.85)
                    : ZenUiColors.borderSubtle,
                width: isActive ? 1.5 : 1,
              ),
              boxShadow: [
                if (isActive)
                  BoxShadow(
                    color: accentColor.withValues(alpha: 0.22),
                    blurRadius: 14,
                    spreadRadius: 1,
                  )
                else
                  const BoxShadow(
                    color: Color(0x55000000),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icon,
                      size: 18,
                      color: isActive ? accentColor : ZenUiColors.textPrimary,
                    ),
                    const SizedBox(width: 6),
                    trailing,
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isActive ? accentColor : ZenUiColors.textPrimary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
