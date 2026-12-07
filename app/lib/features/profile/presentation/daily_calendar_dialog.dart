import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/coin_icon.dart';
import '../../../core/widgets/energy_icon.dart';
import '../application/profile_notifier.dart';
import '../data/profile_api_client.dart';

class DailyCalendarDialog extends ConsumerStatefulWidget {
  final VoidCallback? onDisabled;

  const DailyCalendarDialog({
    super.key,
    this.onDisabled,
  });

  static Future<void> show(
    BuildContext context, {
    VoidCallback? onDisabled,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: AppColors.ink.withValues(alpha: 0.62),
      builder: (_) => DailyCalendarDialog(onDisabled: onDisabled),
    );
  }

  @override
  ConsumerState<DailyCalendarDialog> createState() =>
      _DailyCalendarDialogState();
}

class _DailyCalendarDialogState extends ConsumerState<DailyCalendarDialog>
    with TickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final AnimationController _popController;
  Timer? _autoCloseTimer;

  bool _isClaiming = false;
  bool _justClaimed = false;
  DailyCalendarReward? _claimedReward;
  int? _claimedDayIndex;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);

    _popController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
  }

  @override
  void dispose() {
    _autoCloseTimer?.cancel();
    _pulseController.dispose();
    _popController.dispose();
    super.dispose();
  }

  Future<void> _handleClaim(DailyCalendarInfo calendar) async {
    if (_isClaiming || _justClaimed || calendar.claimedToday) return;

    final claimedIdx = calendar.todayZeroBasedIndex;
    final expectedReward = calendar.rewards[claimedIdx];

    setState(() {
      _isClaiming = true;
      _errorMessage = null;
    });

    final result = await ref.read(profileProvider.notifier).claimDailyCalendar();
    if (!mounted) return;

    switch (result) {
      case DailyCalendarClaimSuccess(:final coins, :final energy):
        _pulseController.stop();
        setState(() {
          _isClaiming = false;
          _justClaimed = true;
          _claimedDayIndex = claimedIdx;
          _claimedReward = DailyCalendarReward(
            coins: coins > 0 ? coins : expectedReward.coins,
            energy: energy > 0 ? energy : expectedReward.energy,
          );
        });
        if (!MediaQuery.disableAnimationsOf(context)) {
          _popController.forward(from: 0);
        } else {
          _popController.value = 1;
        }
        _autoCloseTimer?.cancel();
        _autoCloseTimer = Timer(const Duration(milliseconds: 1500), () {
          if (mounted) {
            Navigator.of(context).pop();
          }
        });
      case DailyCalendarAlreadyClaimed():
        setState(() => _isClaiming = false);
        Navigator.of(context).pop();
      case DailyCalendarDisabled():
        setState(() => _isClaiming = false);
        widget.onDisabled?.call();
        Navigator.of(context).pop();
      case DailyCalendarClaimNetworkError(:final message):
        setState(() {
          _isClaiming = false;
          _errorMessage = message.isNotEmpty
              ? message
              : AppStrings.dailyCalendarNetworkError;
        });
    }
  }

  void _closeNow() {
    _autoCloseTimer?.cancel();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final calendar = ref.watch(profileProvider.select((s) => s.dailyCalendar));
    if (calendar == null || calendar.rewards.length != 7) {
      return const SizedBox.shrink();
    }

    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final cardWidth = math.min(342.0, math.max(260.0, screenWidth - 48.0));

    final todayIdx = calendar.todayZeroBasedIndex;
    final shownDay = calendar.shownDayNumber;
    final todayReward = calendar.rewards[todayIdx];
    final tomorrowReward = calendar.tomorrowReward;
    final isClaimedState = _justClaimed || calendar.claimedToday;

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Center(
        child: SingleChildScrollView(
          child: SizedBox(
            width: cardWidth,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.topCenter,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 36),
                  child: Container(
                    key: const Key('daily_calendar_card'),
                    width: cardWidth,
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: AppColors.ink,
                        width: 3,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: AppColors.ink,
                          offset: Offset(0, 6),
                          blurRadius: 0,
                        ),
                      ],
                    ),
                    child: Stack(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 50, 18, 22),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Semantics(
                                header: true,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    AppStrings.dailyCalendarTitle,
                                    style: AppTextStyles.screenTitle.copyWith(
                                      fontSize: 30,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.ink,
                                      height: 1.1,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                key: const Key('daily_calendar_day_pill'),
                                height: 28,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: AppColors.primary.withValues(
                                      alpha: 0.30,
                                    ),
                                    width: 1.5,
                                  ),
                                ),
                                child: Center(
                                  widthFactor: 1,
                                  child: Text(
                                    AppStrings.dailyCalendarDayPill(shownDay),
                                    style: AppTextStyles.primaryButtonSubtitle.copyWith(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 18),
                              _DailyCalendarGrid(
                                calendar: calendar,
                                todayIdx: todayIdx,
                                disableAnimations: disableAnimations,
                                pulseAnimation: _pulseController,
                                popAnimation: _popController,
                                poppedDayIndex: _justClaimed
                                    ? _claimedDayIndex
                                    : null,
                                poppedReward: _claimedReward,
                              ),
                              const SizedBox(height: 16),
                              if (isClaimedState && tomorrowReward != null)
                                _TomorrowRewardRow(reward: tomorrowReward)
                              else
                                Text(
                                  AppStrings.dailyCalendarNote,
                                  style: AppTextStyles.primaryButtonSubtitle.copyWith(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.muted,
                                    height: 1.3,
                                  ),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              if (_errorMessage != null && !isClaimedState) ...[
                                const SizedBox(height: 8),
                                Text(
                                  _errorMessage!,
                                  key: const Key('daily_calendar_error_text'),
                                  style: AppTextStyles.primaryButtonSubtitle.copyWith(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.dangerText,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                              const SizedBox(height: 14),
                              _DailyCalendarCtaButton(
                                isClaimed: isClaimedState,
                                isClaiming: _isClaiming,
                                todayReward: todayReward,
                                onTap: isClaimedState
                                    ? _closeNow
                                    : () => _handleClaim(calendar),
                              ),
                            ],
                          ),
                        ),
                        Positioned(
                          top: 12,
                          right: 12,
                          child: Semantics(
                            button: true,
                            label: AppStrings.dailyCalendarCloseSemantic,
                            child: Material(
                              color: AppColors.card,
                              borderRadius: BorderRadius.circular(14),
                              child: InkWell(
                                key: const Key('daily_calendar_close_button'),
                                onTap: _closeNow,
                                borderRadius: BorderRadius.circular(14),
                                child: Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: AppColors.ink,
                                      width: 3,
                                    ),
                                  ),
                                  child: const Center(
                                    child: Icon(
                                      Icons.close_rounded,
                                      size: 22,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  child: Container(
                    key: const Key('daily_calendar_gift_badge'),
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: AppColors.coin,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.ink,
                        width: 4,
                      ),
                    ),
                    child: const Center(
                      child: _GiftBoxVectorIcon(size: 36),
                    ),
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

class _DailyCalendarGrid extends StatelessWidget {
  final DailyCalendarInfo calendar;
  final int todayIdx;
  final bool disableAnimations;
  final Animation<double> pulseAnimation;
  final Animation<double> popAnimation;
  final int? poppedDayIndex;
  final DailyCalendarReward? poppedReward;

  const _DailyCalendarGrid({
    required this.calendar,
    required this.todayIdx,
    required this.disableAnimations,
    required this.pulseAnimation,
    required this.popAnimation,
    required this.poppedDayIndex,
    required this.poppedReward,
  });

  @override
  Widget build(BuildContext context) {
    const gap = 8.0;
    const cellHeight = 84.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final colWidth = (constraints.maxWidth - gap * 3) / 4;
        final day7Width = colWidth * 2 + gap;

        Widget buildCell(int index, double width) {
          final reward = calendar.rewards[index];
          final isClaimed =
              index < todayIdx || (index == todayIdx && calendar.claimedToday);
          final isToday = index == todayIdx && !calendar.claimedToday;
          final isDay7 = index == 6;

          final stateLabel = isClaimed
              ? AppStrings.dailyCalendarStateClaimed
              : (isToday
                  ? AppStrings.dailyCalendarStateToday
                  : AppStrings.dailyCalendarStateUpcoming);

          Widget cell = _DayRewardCell(
            key: Key('daily_calendar_cell_${index + 1}'),
            dayNumber: index + 1,
            reward: reward,
            width: width,
            height: cellHeight,
            isClaimed: isClaimed,
            isToday: isToday,
            isDay7: isDay7,
            stateLabel: stateLabel,
          );

          if (isToday && !disableAnimations) {
            cell = AnimatedBuilder(
              animation: pulseAnimation,
              builder: (context, child) {
                final scale = 1.0 + (pulseAnimation.value * 0.03);
                return Transform.scale(scale: scale, child: child);
              },
              child: cell,
            );
          }

          if (poppedDayIndex == index && poppedReward != null) {
            cell = Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.topCenter,
              children: [
                cell,
                Positioned(
                  top: -18,
                  child: AnimatedBuilder(
                    animation: popAnimation,
                    builder: (context, child) {
                      final t = Curves.easeOut.transform(popAnimation.value);
                      return Transform.translate(
                        offset: Offset(0, -14 * t),
                        child: Opacity(
                          opacity: (1.0 - (t * 0.25)).clamp(0.0, 1.0),
                          child: child,
                        ),
                      );
                    },
                    child: _ClaimPopBubble(reward: poppedReward!),
                  ),
                ),
              ],
            );
          }

          return cell;
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < 4; i++) buildCell(i, colWidth),
              ],
            ),
            const SizedBox(height: gap),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                buildCell(4, colWidth),
                buildCell(5, colWidth),
                buildCell(6, day7Width),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _DayRewardCell extends StatelessWidget {
  final int dayNumber;
  final DailyCalendarReward reward;
  final double width;
  final double height;
  final bool isClaimed;
  final bool isToday;
  final bool isDay7;
  final String stateLabel;

  const _DayRewardCell({
    super.key,
    required this.dayNumber,
    required this.reward,
    required this.width,
    required this.height,
    required this.isClaimed,
    required this.isToday,
    required this.isDay7,
    required this.stateLabel,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = isToday
        ? AppColors.coinShadow
        : (isClaimed
            ? AppColors.primary.withValues(alpha: 0.35)
            : (isDay7
                ? AppColors.coinShadow.withValues(alpha: 0.70)
                : AppColors.ink.withValues(alpha: 0.16)));

    final borderWidth = isToday ? 3.0 : 1.5;

    final Decoration decoration;
    if (isClaimed) {
      decoration = BoxDecoration(
        color: AppColors.mint.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: borderWidth),
      );
    } else if (isDay7) {
      decoration = BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.coin.withValues(alpha: isToday ? 0.42 : 0.28),
            AppColors.coin.withValues(alpha: isToday ? 0.72 : 0.56),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: borderWidth),
        boxShadow: isToday
            ? [
                BoxShadow(
                  color: AppColors.coin.withValues(alpha: 0.42),
                  blurRadius: 12,
                  spreadRadius: 1,
                ),
              ]
            : null,
      );
    } else if (isToday) {
      decoration = BoxDecoration(
        color: AppColors.coin.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: borderWidth),
        boxShadow: [
          BoxShadow(
            color: AppColors.coin.withValues(alpha: 0.38),
            blurRadius: 12,
            spreadRadius: 1,
          ),
        ],
      );
    } else {
      decoration = BoxDecoration(
        color: AppColors.stageCenter,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: borderWidth),
      );
    }

    final topLabel = isDay7
        ? AppStrings.dailyCalendarDay7Label
        : AppStrings.dailyCalendarCellDay(dayNumber);

    Widget rewardContent;
    if (isDay7) {
      rewardContent = FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '${reward.coins}',
              style: AppTextStyles.screenTitle.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(width: 4),
            const CoinIcon(size: 22),
            if (reward.energy > 0) ...[
              const SizedBox(width: 10),
              Text(
                '+${reward.energy}',
                style: AppTextStyles.screenTitle.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(width: 4),
              const EnergyIcon(size: 20),
            ],
          ],
        ),
      );
    } else if (reward.energy > 0) {
      rewardContent = FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${reward.coins}',
                  style: AppTextStyles.screenTitle.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(width: 3),
                const CoinIcon(size: 18),
              ],
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '+${reward.energy}',
                  style: AppTextStyles.primaryButtonSubtitle.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(width: 3),
                const EnergyIcon(size: 17),
              ],
            ),
          ],
        ),
      );
    } else {
      rewardContent = FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '${reward.coins}',
              style: AppTextStyles.screenTitle.copyWith(
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(width: 4),
            const CoinIcon(size: 21),
          ],
        ),
      );
    }

    Widget body = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            topLabel,
            style: AppTextStyles.primaryButtonSubtitle.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: AppColors.muted,
            ),
            maxLines: 1,
          ),
        ),
        const SizedBox(height: 4),
        rewardContent,
      ],
    );

    if (isClaimed) {
      body = Opacity(opacity: 0.60, child: body);
    }

    return Semantics(
      label: AppStrings.dailyCalendarCellSemantic(
        day: dayNumber,
        coins: reward.coins,
        energy: reward.energy,
        stateLabel: stateLabel,
      ),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          Container(
            width: width,
            height: height,
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
            decoration: decoration,
            child: body,
          ),
          if (isToday)
            Positioned(
              top: -10,
              child: Container(
                key: const Key('daily_calendar_today_badge'),
                width: 58,
                height: 20,
                decoration: BoxDecoration(
                  color: AppColors.ink,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Center(
                  child: Text(
                    AppStrings.dailyCalendarTodayBadge,
                    style: AppTextStyles.primaryButtonSubtitle.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: AppColors.card,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
              ),
            ),
          if (isClaimed)
            Positioned(
              top: -6,
              right: -6,
              child: Container(
                key: Key('daily_calendar_check_$dayNumber'),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.card,
                    width: 2,
                  ),
                ),
                child: const Center(
                  child: Icon(
                    Icons.check_rounded,
                    size: 13,
                    color: AppColors.card,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ClaimPopBubble extends StatelessWidget {
  final DailyCalendarReward reward;

  const _ClaimPopBubble({required this.reward});

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('daily_calendar_pop_bubble'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.coin,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.ink, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '+${reward.coins}',
            style: AppTextStyles.primaryButtonSubtitle.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(width: 3),
          const CoinIcon(size: 15),
          if (reward.energy > 0) ...[
            const SizedBox(width: 5),
            Text(
              '+${reward.energy}',
              style: AppTextStyles.primaryButtonSubtitle.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(width: 2),
            const EnergyIcon(size: 14),
          ],
        ],
      ),
    );
  }
}

class _TomorrowRewardRow extends StatelessWidget {
  final DailyCalendarReward reward;

  const _TomorrowRewardRow({required this.reward});

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        key: const Key('daily_calendar_tomorrow_row'),
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            AppStrings.dailyCalendarTomorrowPrefix,
            style: AppTextStyles.primaryButtonSubtitle.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '+${reward.coins}',
            style: AppTextStyles.primaryButtonSubtitle.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(width: 4),
          const CoinIcon(size: 18),
          if (reward.energy > 0) ...[
            const SizedBox(width: 8),
            Text(
              '+${reward.energy}',
              style: AppTextStyles.primaryButtonSubtitle.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(width: 3),
            const EnergyIcon(size: 17),
          ],
        ],
      ),
    );
  }
}

class _DailyCalendarCtaButton extends StatelessWidget {
  final bool isClaimed;
  final bool isClaiming;
  final DailyCalendarReward todayReward;
  final VoidCallback onTap;

  const _DailyCalendarCtaButton({
    required this.isClaimed,
    required this.isClaiming,
    required this.todayReward,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isClaimed ? AppColors.primary : AppColors.coin;
    final fgColor = isClaimed ? AppColors.card : AppColors.ink;

    return Semantics(
      button: true,
      enabled: !isClaiming,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const Key('daily_calendar_cta_button'),
          onTap: isClaiming ? null : onTap,
          borderRadius: BorderRadius.circular(999),
          child: Opacity(
            opacity: isClaiming ? 0.72 : 1.0,
            child: Container(
              width: double.infinity,
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: AppColors.ink,
                  width: 3,
                ),
                boxShadow: const [
                  BoxShadow(
                    color: AppColors.ink,
                    offset: Offset(0, 5),
                    blurRadius: 0,
                  ),
                ],
              ),
              child: Center(
                child: isClaiming
                    ? SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.8,
                          valueColor: AlwaysStoppedAnimation<Color>(fgColor),
                        ),
                      )
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        child: isClaimed
                            ? Text(
                                AppStrings.dailyCalendarClaimedButton,
                                style: AppTextStyles.screenTitle.copyWith(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  color: fgColor,
                                ),
                              )
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${AppStrings.dailyCalendarClaimButton} +${todayReward.coins}',
                                    style: AppTextStyles.screenTitle.copyWith(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w900,
                                      color: fgColor,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  const CoinIcon(size: 20),
                                  if (todayReward.energy > 0) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      '+${todayReward.energy}',
                                      style: AppTextStyles.screenTitle.copyWith(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w900,
                                        color: fgColor,
                                      ),
                                    ),
                                    const SizedBox(width: 3),
                                    const EnergyIcon(size: 18),
                                  ],
                                ],
                              ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}


class _GiftBoxVectorIcon extends StatelessWidget {
  final double size;

  const _GiftBoxVectorIcon({required this.size});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _GiftBoxPainter(),
    );
  }
}

class _GiftBoxPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final fillPaint = Paint()
      ..color = AppColors.primary
      ..style = PaintingStyle.fill;
    final ribbonPaint = Paint()
      ..color = AppColors.coin
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = AppColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    // Box body
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.16, h * 0.44, w * 0.68, h * 0.44),
      Radius.circular(w * 0.08),
    );
    canvas.drawRRect(bodyRect, fillPaint);

    // Vertical ribbon on body
    final ribbonRect = Rect.fromLTWH(w * 0.43, h * 0.44, w * 0.14, h * 0.44);
    canvas.drawRect(ribbonRect, ribbonPaint);
    canvas.drawRRect(bodyRect, strokePaint);
    canvas.drawLine(
      Offset(w * 0.43, h * 0.44),
      Offset(w * 0.43, h * 0.88),
      strokePaint,
    );
    canvas.drawLine(
      Offset(w * 0.57, h * 0.44),
      Offset(w * 0.57, h * 0.88),
      strokePaint,
    );

    // Lid
    final lidRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.11, h * 0.28, w * 0.78, h * 0.18),
      Radius.circular(w * 0.06),
    );
    canvas.drawRRect(lidRect, fillPaint);
    final lidRibbon = Rect.fromLTWH(w * 0.43, h * 0.28, w * 0.14, h * 0.18);
    canvas.drawRect(lidRibbon, ribbonPaint);
    canvas.drawRRect(lidRect, strokePaint);

    // Bow loops
    final leftLoop = Path()
      ..moveTo(w * 0.50, h * 0.28)
      ..cubicTo(w * 0.28, h * 0.28, w * 0.22, h * 0.10, w * 0.36, h * 0.12)
      ..cubicTo(w * 0.45, h * 0.13, w * 0.49, h * 0.22, w * 0.50, h * 0.28);
    final rightLoop = Path()
      ..moveTo(w * 0.50, h * 0.28)
      ..cubicTo(w * 0.72, h * 0.28, w * 0.78, h * 0.10, w * 0.64, h * 0.12)
      ..cubicTo(w * 0.55, h * 0.13, w * 0.51, h * 0.22, w * 0.50, h * 0.28);
    canvas.drawPath(leftLoop, fillPaint);
    canvas.drawPath(rightLoop, fillPaint);
    canvas.drawPath(leftLoop, strokePaint);
    canvas.drawPath(rightLoop, strokePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
