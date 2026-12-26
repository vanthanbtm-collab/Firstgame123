import 'package:material_ui/material_ui.dart';

import 'package:star_arrow_escape/contracts/game_contracts.dart';
import 'package:star_arrow_escape/ui/zen_ui_theme.dart';

/// Gallery screen displaying all unlocked and locked constellations/landmarks
/// with an overall discovery progress header (e.g., "4 / 20 Discovered").
class StarAtlasScreen extends StatefulWidget {
  final List<ShapeMask> allMasks;
  final Set<String>? unlockedMaskIds;
  final IProgressRepository? progressRepository;
  final ValueChanged<ShapeMask>? onSelectMask;
  final String? playerName;

  const StarAtlasScreen({
    super.key,
    required this.allMasks,
    this.unlockedMaskIds,
    this.progressRepository,
    this.onSelectMask,
    this.playerName,
  });

  static const Key progressCounterKey = Key('star_atlas_progress_counter');

  @override
  State<StarAtlasScreen> createState() => _StarAtlasScreenState();
}

class _StarAtlasScreenState extends State<StarAtlasScreen> {
  late Set<String> _unlockedIds;
  bool _isLoading = false;
  String _selectedCategory = 'all';

  @override
  void initState() {
    super.initState();
    _unlockedIds = Set<String>.from(widget.unlockedMaskIds ?? const <String>{});
    if (widget.unlockedMaskIds == null && widget.progressRepository != null) {
      _loadUnlockedMasks();
    }
  }

  @override
  void didUpdateWidget(covariant StarAtlasScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.unlockedMaskIds != null &&
        widget.unlockedMaskIds != oldWidget.unlockedMaskIds) {
      _unlockedIds = Set<String>.from(widget.unlockedMaskIds!);
    }
  }

  Future<void> _loadUnlockedMasks() async {
    setState(() => _isLoading = true);
    try {
      final Set<String> loaded = await widget.progressRepository!
          .getUnlockedMaskIds();
      if (!mounted) return;
      setState(() {
        _unlockedIds = loaded;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  List<String> get _categories {
    final Set<String> unique = <String>{};
    for (final ShapeMask mask in widget.allMasks) {
      if (mask.category.isNotEmpty) {
        unique.add(mask.category.toLowerCase());
      }
    }
    return <String>['all', ...unique];
  }

  List<ShapeMask> get _filteredMasks {
    if (_selectedCategory == 'all') return widget.allMasks;
    return widget.allMasks
        .where((ShapeMask m) => m.category.toLowerCase() == _selectedCategory)
        .toList();
  }

  void _openMaskDetail(ShapeMask mask) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) => SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
          decoration: BoxDecoration(
            color: const Color(0xF20D1424),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: ZenUiColors.starlightGold.withValues(alpha: 0.35),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstellationPreview(
                mask: mask,
                isUnlocked: true,
                size: 120,
                showGlow: true,
              ),
              const SizedBox(height: 12),
              Text(
                formatMaskCategory(mask.category).toUpperCase(),
                style: const TextStyle(
                  color: ZenUiColors.starlightGold,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                mask.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: ZenUiColors.textPrimary,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                mask.funFact,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: ZenUiColors.textSecondary,
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 20),
              if (widget.onSelectMask != null)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      widget.onSelectMask!(mask);
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: ZenUiColors.skyCyan,
                      foregroundColor: ZenUiColors.background,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text(
                      'Replay Constellation',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                )
              else
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: ZenUiColors.textPrimary,
                      side: const BorderSide(color: ZenUiColors.borderSubtle),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: const Text('Close'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final int totalCount = widget.allMasks.length;
    final int discoveredCount = widget.allMasks
        .where((ShapeMask mask) => _unlockedIds.contains(mask.maskId))
        .length;
    final double progress = totalCount == 0
        ? 0.0
        : (discoveredCount / totalCount).clamp(0.0, 1.0);
    final List<String> categories = _categories;
    final List<ShapeMask> visibleMasks = _filteredMasks;

    return Scaffold(
      backgroundColor: ZenUiColors.background,
      appBar: AppBar(
        backgroundColor: ZenUiColors.background,
        foregroundColor: ZenUiColors.textPrimary,
        elevation: 0,
        centerTitle: true,
        title: const Text(
          'Star Atlas',
          style: TextStyle(
            color: ZenUiColors.textPrimary,
            fontSize: 19,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
              child: ZenGlassContainer(
                padding: const EdgeInsets.all(16),
                borderRadius: BorderRadius.circular(20),
                borderColor: ZenUiColors.starlightGold.withValues(alpha: 0.25),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.playerName != null &&
                        widget.playerName!.trim().isNotEmpty) ...[
                      Text(
                        'PILOT • ${widget.playerName!.trim().toUpperCase()}',
                        style: const TextStyle(
                          color: ZenUiColors.skyCyan,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    Row(
                      children: [
                        const Icon(
                          Icons.auto_awesome_rounded,
                          size: 18,
                          color: ZenUiColors.starlightGold,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '$discoveredCount / $totalCount Discovered',
                            key: StarAtlasScreen.progressCounterKey,
                            style: const TextStyle(
                              color: ZenUiColors.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          '${(progress * 100).round()}%',
                          style: const TextStyle(
                            color: ZenUiColors.starlightGold,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 7,
                        backgroundColor: ZenUiColors.border,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          ZenUiColors.starlightGold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (categories.length > 2)
              SizedBox(
                height: 40,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  scrollDirection: Axis.horizontal,
                  itemCount: categories.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (BuildContext context, int index) {
                    final String category = categories[index];
                    final bool isSelected = category == _selectedCategory;
                    return ChoiceChip(
                      selected: isSelected,
                      label: Text(
                        category == 'all'
                            ? 'All'
                            : formatMaskCategory(category),
                      ),
                      labelStyle: TextStyle(
                        color: isSelected
                            ? ZenUiColors.background
                            : ZenUiColors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                      backgroundColor: ZenUiColors.surface,
                      selectedColor: ZenUiColors.skyCyan,
                      side: BorderSide(
                        color: isSelected
                            ? ZenUiColors.skyCyan
                            : ZenUiColors.borderSubtle,
                      ),
                      showCheckmark: false,
                      onSelected: (_) {
                        setState(() => _selectedCategory = category);
                      },
                    );
                  },
                ),
              ),
            const SizedBox(height: 10),
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: ZenUiColors.skyCyan,
                      ),
                    )
                  : visibleMasks.isEmpty
                  ? const Center(
                      child: Text(
                        'No constellations in this category yet.',
                        style: TextStyle(color: ZenUiColors.textSecondary),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 210,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                            childAspectRatio: 0.86,
                          ),
                      itemCount: visibleMasks.length,
                      itemBuilder: (BuildContext context, int index) {
                        final ShapeMask mask = visibleMasks[index];
                        final bool isUnlocked = _unlockedIds.contains(
                          mask.maskId,
                        );
                        return _StarAtlasCard(
                          mask: mask,
                          isUnlocked: isUnlocked,
                          onTap: isUnlocked
                              ? () => _openMaskDetail(mask)
                              : null,
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StarAtlasCard extends StatelessWidget {
  final ShapeMask mask;
  final bool isUnlocked;
  final VoidCallback? onTap;

  const _StarAtlasCard({
    required this.mask,
    required this.isUnlocked,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('atlas_card_${mask.maskId}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isUnlocked
                ? ZenUiColors.surfaceElevated
                : ZenUiColors.surface.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isUnlocked
                  ? ZenUiColors.starlightGold.withValues(alpha: 0.34)
                  : ZenUiColors.border,
              width: 1,
            ),
          ),
          child: Column(
            children: [
              Align(
                alignment: Alignment.topRight,
                child: Icon(
                  isUnlocked
                      ? Icons.auto_awesome_rounded
                      : Icons.lock_outline_rounded,
                  size: 16,
                  color: isUnlocked
                      ? ZenUiColors.starlightGold
                      : ZenUiColors.textMuted,
                ),
              ),
              Expanded(
                child: Center(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      ConstellationPreview(
                        mask: mask,
                        isUnlocked: isUnlocked,
                        size: 90,
                        showGlow: isUnlocked,
                      ),
                      if (!isUnlocked)
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: ZenUiColors.background.withValues(
                              alpha: 0.75,
                            ),
                            shape: BoxShape.circle,
                            border: Border.all(color: ZenUiColors.borderSubtle),
                          ),
                          child: const Icon(
                            Icons.lock_rounded,
                            size: 18,
                            color: ZenUiColors.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                isUnlocked ? mask.title : 'Undiscovered',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: isUnlocked
                      ? ZenUiColors.textPrimary
                      : ZenUiColors.textMuted,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                formatMaskCategory(mask.category),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isUnlocked
                      ? ZenUiColors.skyCyan
                      : ZenUiColors.textMuted.withValues(alpha: 0.7),
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
