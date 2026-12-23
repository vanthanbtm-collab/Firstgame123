import 'package:material_ui/material_ui.dart';

import 'package:star_arrow_escape/contracts/game_contracts.dart';
import 'package:star_arrow_escape/ui/zen_ui_theme.dart';

/// Monthly calendar view for Daily Constellations.
///
/// Displays the current Daily Streak, a prominent button for today's puzzle,
/// completed star dates, and past missed days unlockable via
/// [RewardPlacement.dailyArchive].
class DailyConstellationScreen extends StatefulWidget {
  final int? dailyStreak;
  final Set<String> completedIsoDates;
  final Set<String> unlockedArchiveIsoDates;
  final DateTime? today;
  final IAdService? adService;
  final IProgressRepository? progressRepository;
  final ValueChanged<String> onPlayDailyPuzzle;
  final ValueChanged<String>? onArchiveUnlocked;

  const DailyConstellationScreen({
    super.key,
    this.dailyStreak,
    this.completedIsoDates = const <String>{},
    this.unlockedArchiveIsoDates = const <String>{},
    this.today,
    this.adService,
    this.progressRepository,
    required this.onPlayDailyPuzzle,
    this.onArchiveUnlocked,
  });

  static const Key todayPuzzleButtonKey = Key('daily_today_puzzle_button');
  static const Key streakBadgeKey = Key('daily_streak_badge');
  static const Key prevMonthButtonKey = Key('daily_prev_month_button');
  static const Key nextMonthButtonKey = Key('daily_next_month_button');

  static Key dayCellKey(String isoDate) => Key('daily_cell_$isoDate');

  static String formatIsoDate(DateTime date) {
    final String y = date.year.toString().padLeft(4, '0');
    final String m = date.month.toString().padLeft(2, '0');
    final String d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  @override
  State<DailyConstellationScreen> createState() =>
      _DailyConstellationScreenState();
}

class _DailyConstellationScreenState extends State<DailyConstellationScreen> {
  static const List<String> _monthNames = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static const List<String> _weekdayLabels = <String>[
    'Sun',
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
  ];

  late DateTime _todayDate;
  late DateTime _displayedMonth;
  late int _streak;
  late Set<String> _unlockedArchiveDates;
  String? _unlockingIsoDate;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    final DateTime rawToday = widget.today ?? DateTime.now();
    _todayDate = DateTime(rawToday.year, rawToday.month, rawToday.day);
    _displayedMonth = DateTime(_todayDate.year, _todayDate.month, 1);
    _streak = widget.dailyStreak ?? 0;
    _unlockedArchiveDates = Set<String>.from(widget.unlockedArchiveIsoDates);
    if (widget.dailyStreak == null && widget.progressRepository != null) {
      _loadStreak();
    }
  }

  @override
  void didUpdateWidget(covariant DailyConstellationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.dailyStreak != null &&
        widget.dailyStreak != oldWidget.dailyStreak) {
      _streak = widget.dailyStreak!;
    }
    if (widget.unlockedArchiveIsoDates != oldWidget.unlockedArchiveIsoDates) {
      _unlockedArchiveDates = Set<String>.from(widget.unlockedArchiveIsoDates);
    }
  }

  Future<void> _loadStreak() async {
    try {
      final int loaded = await widget.progressRepository!.getDailyStreak();
      if (!mounted) return;
      setState(() => _streak = loaded);
    } catch (_) {
      // Keep default 0 on storage error.
    }
  }

  bool get _canGoNextMonth {
    return _displayedMonth.year < _todayDate.year ||
        (_displayedMonth.year == _todayDate.year &&
            _displayedMonth.month < _todayDate.month);
  }

  void _changeMonth(int delta) {
    setState(() {
      _displayedMonth = DateTime(
        _displayedMonth.year,
        _displayedMonth.month + delta,
        1,
      );
      _statusMessage = null;
    });
  }

  Future<void> _handleDayTapped(DateTime date) async {
    final String isoDate = DailyConstellationScreen.formatIsoDate(date);
    final bool isFuture = date.isAfter(_todayDate);
    if (isFuture || _unlockingIsoDate != null) return;

    final bool isToday = date == _todayDate;
    final bool isCompleted = widget.completedIsoDates.contains(isoDate);
    final bool isAlreadyUnlocked = _unlockedArchiveDates.contains(isoDate);

    if (isToday || isCompleted || isAlreadyUnlocked) {
      widget.onPlayDailyPuzzle(isoDate);
      return;
    }

    // Past missed day: unlock via RewardPlacement.dailyArchive.
    final IAdService? adService = widget.adService;
    if (adService == null) {
      setState(() {
        _unlockedArchiveDates.add(isoDate);
        _statusMessage = null;
      });
      widget.onArchiveUnlocked?.call(isoDate);
      widget.onPlayDailyPuzzle(isoDate);
      return;
    }

    setState(() {
      _unlockingIsoDate = isoDate;
      _statusMessage = null;
    });

    try {
      final bool rewarded = await adService.showRewardedAd(
        RewardPlacement.dailyArchive,
      );
      if (!mounted) return;
      if (rewarded) {
        setState(() {
          _unlockingIsoDate = null;
          _unlockedArchiveDates.add(isoDate);
        });
        widget.onArchiveUnlocked?.call(isoDate);
        widget.onPlayDailyPuzzle(isoDate);
      } else {
        setState(() {
          _unlockingIsoDate = null;
          _statusMessage = 'Watch the full ad to unlock missed day $isoDate.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _unlockingIsoDate = null;
        _statusMessage = 'Rewarded ad unavailable right now.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final String todayIso = DailyConstellationScreen.formatIsoDate(_todayDate);
    final bool todayCompleted = widget.completedIsoDates.contains(todayIso);
    final int daysInMonth = DateTime(
      _displayedMonth.year,
      _displayedMonth.month + 1,
      0,
    ).day;
    // DateTime.weekday: Monday=1..Sunday=7 -> Sunday-first offset 0..6.
    final int leadingEmptyCells = _displayedMonth.weekday % 7;
    final int totalGridCells = leadingEmptyCells + daysInMonth;

    return Scaffold(
      backgroundColor: ZenUiColors.background,
      appBar: AppBar(
        backgroundColor: ZenUiColors.background,
        foregroundColor: ZenUiColors.textPrimary,
        elevation: 0,
        centerTitle: true,
        title: const Text(
          'Daily Constellation',
          style: TextStyle(
            color: ZenUiColors.textPrimary,
            fontSize: 19,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ZenGlassContainer(
                key: DailyConstellationScreen.streakBadgeKey,
                padding: const EdgeInsets.all(18),
                borderRadius: BorderRadius.circular(22),
                borderColor: ZenUiColors.starlightGold.withValues(alpha: 0.35),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: ZenUiColors.starlightGoldSoft,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(
                        Icons.local_fire_department_rounded,
                        size: 28,
                        color: ZenUiColors.starlightGold,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$_streak Day Streak',
                            style: const TextStyle(
                              color: ZenUiColors.textPrimary,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            todayCompleted
                                ? 'Today’s constellation shines in your sky.'
                                : 'Complete today’s puzzle to extend your streak.',
                            style: const TextStyle(
                              color: ZenUiColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                key: DailyConstellationScreen.todayPuzzleButtonKey,
                onPressed: _unlockingIsoDate != null
                    ? null
                    : () => widget.onPlayDailyPuzzle(todayIso),
                style: FilledButton.styleFrom(
                  backgroundColor: todayCompleted
                      ? ZenUiColors.surfaceElevated
                      : ZenUiColors.skyCyan,
                  foregroundColor: todayCompleted
                      ? ZenUiColors.starlightGold
                      : ZenUiColors.background,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: todayCompleted
                        ? BorderSide(
                            color: ZenUiColors.starlightGold.withValues(
                              alpha: 0.45,
                            ),
                          )
                        : BorderSide.none,
                  ),
                ),
                icon: Icon(
                  todayCompleted
                      ? Icons.star_rounded
                      : Icons.auto_awesome_rounded,
                  size: 20,
                ),
                label: Text(
                  todayCompleted
                      ? 'Replay Today’s Puzzle ($todayIso)'
                      : 'Play Today’s Puzzle',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              ZenGlassContainer(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
                borderRadius: BorderRadius.circular(24),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          key: DailyConstellationScreen.prevMonthButtonKey,
                          onPressed: () => _changeMonth(-1),
                          icon: const Icon(
                            Icons.chevron_left_rounded,
                            color: ZenUiColors.textPrimary,
                          ),
                          tooltip: 'Previous Month',
                        ),
                        Text(
                          '${_monthNames[_displayedMonth.month - 1]} ${_displayedMonth.year}',
                          style: const TextStyle(
                            color: ZenUiColors.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        IconButton(
                          key: DailyConstellationScreen.nextMonthButtonKey,
                          onPressed: _canGoNextMonth
                              ? () => _changeMonth(1)
                              : null,
                          icon: Icon(
                            Icons.chevron_right_rounded,
                            color: _canGoNextMonth
                                ? ZenUiColors.textPrimary
                                : ZenUiColors.textMuted.withValues(alpha: 0.4),
                          ),
                          tooltip: 'Next Month',
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: _weekdayLabels.map((String label) {
                        return Expanded(
                          child: Text(
                            label,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: ZenUiColors.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 7,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 6,
                            childAspectRatio: 0.92,
                          ),
                      itemCount: totalGridCells,
                      itemBuilder: (BuildContext context, int index) {
                        if (index < leadingEmptyCells) {
                          return const SizedBox.shrink();
                        }
                        final int day = index - leadingEmptyCells + 1;
                        final DateTime cellDate = DateTime(
                          _displayedMonth.year,
                          _displayedMonth.month,
                          day,
                        );
                        final String iso =
                            DailyConstellationScreen.formatIsoDate(cellDate);
                        final bool isToday = cellDate == _todayDate;
                        final bool isFuture = cellDate.isAfter(_todayDate);
                        final bool isCompleted = widget.completedIsoDates
                            .contains(iso);
                        final bool isMissedLocked =
                            !isFuture &&
                            !isToday &&
                            !isCompleted &&
                            !_unlockedArchiveDates.contains(iso);
                        final bool isUnlocking = _unlockingIsoDate == iso;

                        return _DailyCalendarCell(
                          key: DailyConstellationScreen.dayCellKey(iso),
                          day: day,
                          isToday: isToday,
                          isFuture: isFuture,
                          isCompleted: isCompleted,
                          isMissedLocked: isMissedLocked,
                          isUnlocking: isUnlocking,
                          onTap: isFuture
                              ? null
                              : () => _handleDayTapped(cellDate),
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    const Wrap(
                      spacing: 14,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      children: [
                        _LegendItem(
                          color: ZenUiColors.starlightGold,
                          icon: Icons.star_rounded,
                          label: 'Completed',
                        ),
                        _LegendItem(
                          color: ZenUiColors.skyCyan,
                          icon: Icons.radio_button_checked_rounded,
                          label: 'Today',
                        ),
                        _LegendItem(
                          color: ZenUiColors.textSecondary,
                          icon: Icons.play_circle_outline_rounded,
                          label: 'Missed (RV Unlock)',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_statusMessage != null) ...[
                const SizedBox(height: 12),
                Text(
                  _statusMessage!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: ZenUiColors.coral,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DailyCalendarCell extends StatelessWidget {
  final int day;
  final bool isToday;
  final bool isFuture;
  final bool isCompleted;
  final bool isMissedLocked;
  final bool isUnlocking;
  final VoidCallback? onTap;

  const _DailyCalendarCell({
    super.key,
    required this.day,
    required this.isToday,
    required this.isFuture,
    required this.isCompleted,
    required this.isMissedLocked,
    required this.isUnlocking,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    Color bgColor = ZenUiColors.surface;
    Color borderColor = ZenUiColors.border;
    Color textColor = ZenUiColors.textPrimary;

    if (isFuture) {
      bgColor = ZenUiColors.background.withValues(alpha: 0.45);
      borderColor = Colors.transparent;
      textColor = ZenUiColors.textMuted.withValues(alpha: 0.4);
    } else if (isCompleted) {
      bgColor = ZenUiColors.starlightGoldSoft;
      borderColor = ZenUiColors.starlightGold.withValues(alpha: 0.65);
      textColor = ZenUiColors.starlightGold;
    } else if (isToday) {
      bgColor = ZenUiColors.skyCyanSoft;
      borderColor = ZenUiColors.skyCyan;
      textColor = ZenUiColors.skyCyan;
    } else if (isMissedLocked) {
      bgColor = ZenUiColors.surfaceElevated.withValues(alpha: 0.7);
      borderColor = ZenUiColors.borderSubtle;
      textColor = ZenUiColors.textSecondary;
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor, width: isToday ? 1.4 : 1),
          ),
          child: Center(
            child: isUnlocking
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: ZenUiColors.starlightGold,
                    ),
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$day',
                        style: TextStyle(
                          color: textColor,
                          fontSize: 12,
                          fontWeight: isToday || isCompleted
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                      if (isCompleted)
                        const Icon(
                          Icons.star_rounded,
                          size: 11,
                          color: ZenUiColors.starlightGold,
                        )
                      else if (isMissedLocked)
                        Icon(
                          Icons.play_arrow_rounded,
                          size: 11,
                          color: ZenUiColors.starlightGold.withValues(
                            alpha: 0.8,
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

class _LegendItem extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String label;

  const _LegendItem({
    required this.color,
    required this.icon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            color: ZenUiColors.textSecondary,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}
