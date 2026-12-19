import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ads/ad_providers.dart';
import '../../../../core/ads/ad_rewards_state.dart';
import '../../../../core/ads/ad_service.dart';
import '../../../../core/ads/widgets/rewarded_ad_button.dart';
import '../../../../core/config/ad_config.dart';
import '../../../../core/icons/app_icons.dart';
import '../../../../core/legal/ad_consent_guard.dart';
import '../../../../core/legal/legal_consent_provider.dart';
import '../../../../core/network/network_guard.dart';
import '../../../profile/application/profile_notifier.dart';
import '../../../../core/strings/app_strings.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_icon_button.dart';
import '../../../../core/widgets/energy_icon.dart';
import '../../../../core/widgets/primary_button.dart';
import '../../../profile/domain/energy_state.dart';
import '../../application/store_notifier.dart';
import '../../data/store_api_client.dart';

/// DESIGN.md 9b: Enerjin Bitti Sayfası (BottomSheet)
/// Enerji 0 iken "Hızlı Maç"a basıldığında veya maç kuyruğunda enerji bittiğinde açılır.
/// - Başlık: "Enerjin bitti" (Fredoka 24/700)
/// - Canlı geri sayım: "Sonraki enerji: mm:ss" (dolgu rengisiz şeffaf kart)
/// - Butonlar: Ödüllü reklam butonu, "1 Enerji · 20 Jeton" (ana) ve "Vazgeç" (metin butonu)
class EnergyDepletedBottomSheet extends ConsumerStatefulWidget {
  final EnergyState energy;
  final int userCoins;
  final int? serverNowMs;
  final VoidCallback? onEnergyPurchased;

  const EnergyDepletedBottomSheet({
    super.key,
    required this.energy,
    required this.userCoins,
    this.serverNowMs,
    this.onEnergyPurchased,
  });

  @override
  ConsumerState<EnergyDepletedBottomSheet> createState() =>
      _EnergyDepletedBottomSheetState();
}

class _EnergyDepletedBottomSheetState
    extends ConsumerState<EnergyDepletedBottomSheet> {
  Timer? _ticker;
  late int _serverClockOffset;
  bool _isPurchasing = false;

  @override
  void initState() {
    super.initState();
    _initClockOffset();
    _startTimer();
  }

  void _initClockOffset() {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _serverClockOffset = (widget.serverNowMs ?? nowMs) - nowMs;
  }

  void _startTimer() {
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  String _formatRemainingCountdown(int? nextEnergyAtMs) {
    if (nextEnergyAtMs == null) return '';
    final estimatedServerNow =
        DateTime.now().millisecondsSinceEpoch + _serverClockOffset;
    final remainingMs = math.max(0, nextEnergyAtMs - estimatedServerNow);
    final totalSeconds = (remainingMs / 1000).ceil();

    if (totalSeconds <= 0) {
      return '00:00';
    }

    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  Future<void> _handlePurchaseEnergyPack(String packId, int cost) async {
    if (_isPurchasing) return;
    if (!ensureNetworkConnected(context, ref)) return;

    if (widget.userCoins < cost) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              AppStrings.insufficientCoins,
              style: TextStyle(
                fontFamily: AppTextStyles.fontNunito,
                fontWeight: FontWeight.w700,
              ),
            ),
            backgroundColor: AppColors.ink,
            duration: Duration(seconds: 2),
          ),
        );
      return;
    }

    setState(() => _isPurchasing = true);
    final res = await ref
        .read(storeNotifierProvider.notifier)
        .purchaseEnergy(packId);
    if (!mounted) return;
    setState(() => _isPurchasing = false);

    if (res is StorePurchaseEnergySuccess) {
      Navigator.of(context).pop();
      widget.onEnergyPurchased?.call();
    } else if (res is StorePurchaseEnergyNotEnoughCoins) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              res.message,
              style: const TextStyle(
                fontFamily: AppTextStyles.fontNunito,
                fontWeight: FontWeight.w700,
              ),
            ),
            backgroundColor: AppColors.ink,
            duration: const Duration(seconds: 2),
          ),
        );
    } else if (res is StorePurchaseEnergyDailyLimitReached) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              res.message,
              style: const TextStyle(
                fontFamily: AppTextStyles.fontNunito,
                fontWeight: FontWeight.w700,
              ),
            ),
            backgroundColor: AppColors.ink,
            duration: const Duration(seconds: 2),
          ),
        );
    }
  }

  Future<void> _handleWatchRewardedAd() async {
    if (!ensureNetworkConnected(context, ref)) return;
    if (!await ensureAdPreferenceSelected(context, ref)) return;
    if (!mounted) return;
    final outcome = await ref
        .read(adRewardControllerProvider.notifier)
        .watchAndClaimPlacement(AdPlacement.wallEnergy);
    if (!mounted) return;
    if (outcome.status == RewardedClaimOutcomeStatus.granted) {
      HapticFeedback.lightImpact();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              outcome.message,
              style: const TextStyle(
                fontFamily: AppTextStyles.fontNunito,
                fontWeight: FontWeight.w700,
              ),
            ),
            backgroundColor: AppColors.ink,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
      Navigator.of(context).pop();
      widget.onEnergyPurchased?.call();
    } else {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              outcome.message,
              style: const TextStyle(
                fontFamily: AppTextStyles.fontNunito,
                fontWeight: FontWeight.w700,
              ),
            ),
            backgroundColor: AppColors.ink,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final economyEnergy = ref.watch(economyConfigProvider).energy;
    final perEnergyCost = economyEnergy.perEnergyCost > 0
        ? economyEnergy.perEnergyCost
        : economyEnergy.packOneCost;
    final packOne = widget.energy.packs.firstWhere(
      (p) => p.id == 'one',
      orElse: () => EnergyPack(
        id: 'one',
        cost: perEnergyCost,
        energy: 1,
      ),
    );
    final packFullMatch = widget.energy.packs.where((p) => p.id == 'full');
    final packFull = packFullMatch.isNotEmpty ? packFullMatch.first : null;
    final missing = math.max(0, widget.energy.max - widget.energy.current);
    final remainingToday = widget.energy.coinPurchaseRemaining;
    final isDailyLimitReached = remainingToday != null && remainingToday <= 0;

    final int fullAddAmount = packFull != null
        ? packFull.energy
        : (remainingToday != null
            ? math.min(missing, remainingToday)
            : missing);
    final int fullCost =
        packFull != null ? packFull.cost : fullAddAmount * perEnergyCost;
    final bool showFullOption = missing >= 2 &&
        fullAddAmount >= 2 &&
        fullCost > 0 &&
        (remainingToday == null || remainingToday >= 2);

    final bool canAffordOne = widget.userCoins >= packOne.cost;
    final bool canBuyOne = !isDailyLimitReached && canAffordOne;
    final String? oneDisabledReason = isDailyLimitReached
        ? AppStrings.energyDailyPurchaseLimitReached
        : (!canAffordOne ? AppStrings.energyInsufficientCoinsShort : null);

    final bool canAffordFull = widget.userCoins >= fullCost;
    final String? fullDisabledReason =
        !canAffordFull ? AppStrings.energyInsufficientCoinsShort : null;

    final countdownStr = widget.energy.current < widget.energy.max
        ? _formatRemainingCountdown(widget.energy.nextEnergyAtMs)
        : '';
    final profile = ref.watch(profileProvider);
    final adRewards = profile.adRewards;
    final isOnline =
        ref.watch(networkStatusProvider).status != NetworkStatus.offline;
    final adService = ref.watch(adServiceProvider);
    final rewardState = ref.watch(adRewardControllerProvider);
    final isClaiming = rewardState.isClaiming;
    final cooldownEndLocalMs = rewardState.cooldownEndLocalMs;
    final isEnergyFull = widget.energy.isFull || (profile.energy?.isFull ?? false);
    final showAdButton = AdConfig.isAdsEnabled && adRewards.enabled && !isEnergyFull;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimens.screenPaddingHorizontal,
        vertical: AppDimens.space16,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Üst Çubuk: Başlık ve Kapat Butonu
            Row(
              children: [
                const Expanded(
                  child: Text(
                    AppStrings.energyDepletedTitle,
                    style: TextStyle(
                      fontFamily: AppTextStyles.fontFredoka,
                      fontWeight: FontWeight.w700,
                      fontSize: 24,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                AppIconButton(
                  icon: AppIcons.close,
                  semanticLabel: AppStrings.cancel,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),

            const SizedBox(height: AppDimens.space16),

            // Büyük Enerji Rozeti
            const Center(
              child: EnergyIcon(size: 64),
            ),

            // Canlı Geri Sayım Kartı (şeffaf zemin)
            if (countdownStr.isNotEmpty) ...[
              const SizedBox(height: AppDimens.space16),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimens.space16,
                  vertical: AppDimens.space12,
                ),
                decoration: BoxDecoration(
                  borderRadius: AppDimens.borderRadiusListCard,
                  border: Border.all(
                    color: AppColors.mint,
                    width: AppDimens.borderThin,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const EnergyIcon(size: 26),
                    const SizedBox(width: AppDimens.space8),
                    Text(
                      '${AppStrings.nextEnergyPrefix}$countdownStr',
                      style: const TextStyle(
                        fontFamily: AppTextStyles.fontNunito,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: AppDimens.space20),

            if (showAdButton) ...[
              ValueListenableBuilder<AdRewardedLoadStatus>(
                valueListenable: adService.rewardedStatusListenable,
                builder: (context, loadStatus, _) {
                  final rawWallAmount = adRewards.isPlacementAware
                      ? adRewards.amounts.wallEnergy
                      : adRewards.energyAmount;
                  final maxEnergy = widget.energy.max > 0
                      ? widget.energy.max
                      : economyEnergy.max;
                  final wallAmount = math.min(
                    rawWallAmount,
                    math.max(0, maxEnergy - widget.energy.current),
                  );
                  if (wallAmount <= 0) {
                    return const SizedBox.shrink();
                  }
                  final remaining =
                      adRewards.remainingFor(AdPlacement.wallEnergy);
                  final cap = adRewards.capFor(AdPlacement.wallEnergy);
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      RewardedAdActionButton(
                        buttonKey: const Key('energy_sheet_watch_ad_button'),
                        label: AppStrings.adWallEnergyButton(wallAmount),
                        remaining: remaining,
                        cap: cap,
                        cooldownEndLocalMs: cooldownEndLocalMs,
                        isOnline: isOnline,
                        loadStatus: loadStatus,
                        isClaiming: isClaiming,
                        onPressed: _handleWatchRewardedAd,
                        onOfflineTap: () => ensureNetworkConnected(context, ref),
                        onLimitReachedTap: () {
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              const SnackBar(
                                content: Text(
                                  AppStrings.adRewardEnergyLimitToast,
                                  style: TextStyle(
                                    fontFamily: AppTextStyles.fontNunito,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                backgroundColor: AppColors.ink,
                                behavior: SnackBarBehavior.floating,
                                duration: Duration(seconds: 2),
                              ),
                            );
                        },
                        onNotReadyTap: () async {
                          if (!ref
                              .read(legalConsentProvider)
                              .isAdPreferenceSelected) {
                            final selected =
                                await ensureAdPreferenceSelected(context, ref);
                            if (!selected || !mounted) return;
                          }
                          final consent = ref.read(adConsentProvider);
                          if (!consent.isSdkInitialized) {
                            unawaited(
                              ref.read(adConsentProvider.notifier).initialize(),
                            );
                          } else {
                            unawaited(
                              ref
                                  .read(adRewardControllerProvider.notifier)
                                  .preloadIfReady(),
                            );
                            final status =
                                adService.rewardedStatusListenable.value;
                            if (AdConfig.isAdsEnabled &&
                                AdConfig.rewardedAdUnitId.isNotEmpty &&
                                status != AdRewardedLoadStatus.loading &&
                                status != AdRewardedLoadStatus.ready) {
                              unawaited(
                                adService.preloadRewarded(
                                  adUnitId: AdConfig.rewardedAdUnitId,
                                ),
                              );
                            }
                          }
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              const SnackBar(
                                content: Text(
                                  AppStrings.adRewardNotReady,
                                  style: TextStyle(
                                    fontFamily: AppTextStyles.fontNunito,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                backgroundColor: AppColors.ink,
                                behavior: SnackBarBehavior.floating,
                                duration: Duration(seconds: 2),
                              ),
                            );
                        },
                      ),
                      if (cap > 0) ...[
                        const SizedBox(height: AppDimens.space6),
                        Text(
                          AppStrings.adRemainingToday(remaining, cap),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFamily: AppTextStyles.fontNunito,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: AppDimens.space12),
            ],

            // Buton 1: "+1 Enerji · {perEnergyCost} Jeton"
            PrimaryButton(
              key: const Key('energy_sheet_buy_button'),
              text: AppStrings.energyBuyOneOption(packOne.cost),
              onPressed: (_isPurchasing || !canBuyOne)
                  ? null
                  : () => _handlePurchaseEnergyPack('one', packOne.cost),
            ),
            if (oneDisabledReason != null) ...[
              const SizedBox(height: AppDimens.space4),
              Text(
                oneDisabledReason,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: AppTextStyles.fontNunito,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  color: AppColors.muted,
                ),
              ),
            ],

            if (showFullOption) ...[
              const SizedBox(height: AppDimens.space12),
              PrimaryButton(
                key: const Key('energy_sheet_buy_full_button'),
                text: AppStrings.energyCompleteOption(fullAddAmount, fullCost),
                onPressed: (_isPurchasing || !canAffordFull)
                    ? null
                    : () => _handlePurchaseEnergyPack('full', fullCost),
              ),
              if (fullDisabledReason != null) ...[
                const SizedBox(height: AppDimens.space4),
                Text(
                  fullDisabledReason,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: AppTextStyles.fontNunito,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ],

            const SizedBox(height: AppDimens.space8),

            // Buton 2: "Vazgeç"
            Center(
              child: TextButton(
                key: const Key('energy_sheet_cancel_button'),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text(
                  AppStrings.cancel,
                  style: TextStyle(
                    fontFamily: AppTextStyles.fontNunito,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AppColors.muted,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
