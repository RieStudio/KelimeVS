import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ads/ad_providers.dart';
import '../../../../core/ads/ad_service.dart';
import '../../../../core/ads/widgets/rewarded_ad_button.dart';
import '../../../../core/config/ad_config.dart';
import '../../../../core/icons/app_icons.dart';
import '../../../../core/network/network_guard.dart';
import '../../../../core/network/network_status_provider.dart';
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

/// DESIGN.md 9b: Paylaşılan Enerji Paneli (BottomSheet)
/// - Enerji 0 iken ("Enerjin bitti") veya üst bardaki enerji göstergesine
///   dokunulduğunda ("Enerji") açılır.
/// - Enerji dolu olmadığı sürece (`current < max`) ödüllü reklam butonu ve
///   jetonla enerji alma seçeneği sunar.
class EnergyPanelBottomSheet extends ConsumerStatefulWidget {
  final EnergyState energy;
  final int userCoins;
  final int? serverNowMs;
  final VoidCallback? onEnergyPurchased;

  const EnergyPanelBottomSheet({
    super.key,
    required this.energy,
    required this.userCoins,
    this.serverNowMs,
    this.onEnergyPurchased,
  });

  @override
  ConsumerState<EnergyPanelBottomSheet> createState() =>
      _EnergyPanelBottomSheetState();
}

/// Geriye dönük uyumluluk için `EnergyDepletedBottomSheet` paylaşılan
/// [EnergyPanelBottomSheet] bileşenini sarmalar.
class EnergyDepletedBottomSheet extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return EnergyPanelBottomSheet(
      energy: energy,
      userCoins: userCoins,
      serverNowMs: serverNowMs,
      onEnergyPurchased: onEnergyPurchased,
    );
  }
}

class _EnergyPanelBottomSheetState
    extends ConsumerState<EnergyPanelBottomSheet> {
  Timer? _ticker;
  late int _serverClockOffset;
  bool _isPurchasing = false;
  bool _forceEnergyFull = false;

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

  Future<void> _handleBuyOneEnergy(int cost) async {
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
        .purchaseEnergy('one');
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
    }
  }

  Future<void> _handleWatchRewardedAd() async {
    if (!ensureNetworkConnected(context, ref)) return;
    final outcome = await ref
        .read(adRewardControllerProvider.notifier)
        .watchAndClaim('energy');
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
    } else if (outcome.status == RewardedClaimOutcomeStatus.energyFull) {
      // Sunucu 409 energy_full döndüyse kullanıcıya hata göstermeden butonu pasife çek.
      setState(() => _forceEnergyFull = true);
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
    final profile = ref.watch(profileProvider);
    final baseEnergy = profile.energy ?? widget.energy;
    final activeEnergy = _forceEnergyFull
        ? baseEnergy.copyWith(
            current: baseEnergy.max,
            clearNextEnergyAtMs: true,
          )
        : baseEnergy;
    final isDepleted = activeEnergy.current <= 0;
    final isFull = activeEnergy.isFull;

    final packOne = activeEnergy.packs.firstWhere(
      (p) => p.id == 'one',
      orElse: () => const EnergyPack(id: 'one', cost: 20, energy: 1),
    );
    final countdownStr = _formatRemainingCountdown(
      activeEnergy.nextEnergyAtMs,
    );
    final adRewards = profile.adRewards;
    final isOnline =
        ref.watch(networkStatusProvider).status != NetworkStatus.offline;
    final adService = ref.watch(adServiceProvider);
    final isClaiming = ref.watch(adRewardControllerProvider).isClaiming;
    final showAdButton = AdConfig.isAdsEnabled && adRewards.enabled;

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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Üst Çubuk: Başlık ve Kapat Butonu
            Row(
              children: [
                Expanded(
                  child: Text(
                    isDepleted
                        ? AppStrings.energyDepletedTitle
                        : AppStrings.energyTitle,
                    style: const TextStyle(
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

            if (!isDepleted) ...[
              const SizedBox(height: AppDimens.space12),
              Text(
                isFull
                    ? AppStrings.energyPanelFullSubtitle(activeEnergy.max)
                    : AppStrings.energyPanelSubtitle(
                        activeEnergy.current,
                        activeEnergy.max,
                      ),
                textAlign: TextAlign.center,
                style: AppTextStyles.secondaryText.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted,
                ),
              ),
            ],

            // Canlı Geri Sayım Kartı (şeffaf zemin)
            if (!isFull && countdownStr.isNotEmpty) ...[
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
              if (isFull)
                Container(
                  key: const Key('energy_sheet_ad_full_button'),
                  height: AppDimens.secondaryButtonHeight,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDimens.space16,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: AppDimens.borderRadiusButton,
                    border: Border.all(
                      color: AppColors.muted,
                      width: AppDimens.borderThin,
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      EnergyIcon(size: 20, opacity: 0.45),
                      SizedBox(width: AppDimens.space8),
                      Text(
                        AppStrings.energyFullButton,
                        style: TextStyle(
                          fontFamily: AppTextStyles.fontNunito,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                )
              else
                ValueListenableBuilder<AdRewardedLoadStatus>(
                valueListenable: adService.rewardedStatusListenable,
                builder: (context, loadStatus, _) {
                  return RewardedAdActionButton(
                    buttonKey: const Key('energy_sheet_watch_ad_button'),
                    label: AppStrings.adWatchForEnergy(adRewards.energyAmount),
                    remaining: adRewards.energy.remaining,
                    cap: adRewards.energy.cap,
                    nextClaimAtMs: adRewards.nextClaimAtMs,
                    serverNowMs: widget.serverNowMs ?? profile.serverNowMs,
                    isOnline: isOnline,
                    loadStatus: loadStatus,
                    isClaiming: isClaiming,
                    onPressed: _handleWatchRewardedAd,
                    onNotReadyTap: () {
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
                        final status = adService.rewardedStatusListenable.value;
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
                              'Reklam hazırlanıyor, lütfen bekleyin...',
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
                  );
                },
              ),
              const SizedBox(height: AppDimens.space12),
            ],

            // Buton 1: "1 Enerji · 20 Jeton"
            PrimaryButton(
              key: const Key('energy_sheet_buy_button'),
              text: AppStrings.energyBuyPackAction(packOne.cost),
              onPressed: (isFull || _isPurchasing)
                  ? null
                  : () => _handleBuyOneEnergy(packOne.cost),
            ),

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
    );
  }
}
