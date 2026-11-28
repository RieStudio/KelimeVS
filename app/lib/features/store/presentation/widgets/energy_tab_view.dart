import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ads/ad_providers.dart';
import '../../../../core/ads/ad_service.dart';
import '../../../../core/ads/widgets/rewarded_ad_button.dart';
import '../../../../core/config/ad_config.dart';
import '../../../../core/network/network_guard.dart';
import '../../../../core/strings/app_strings.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_pressable.dart';
import '../../../../core/widgets/coin_icon.dart';
import '../../../../core/widgets/energy_icon.dart';
import '../../../profile/application/profile_notifier.dart';
import '../../../profile/domain/energy_state.dart';
import '../../application/store_notifier.dart';
import '../../data/store_api_client.dart';

/// DESIGN.md 9a: Enerji Sekmesi Görünümü
/// - Üstte 5 hücreli enerji kartı ve canlı mm:ss geri sayımı
/// - Altta jetonla enerji paketleri (+1 Enerji, Tam Doldur)
class EnergyTabView extends ConsumerStatefulWidget {
  final EnergyState energy;
  final int userCoins;
  final int? serverNowMs;

  const EnergyTabView({
    super.key,
    required this.energy,
    required this.userCoins,
    this.serverNowMs,
  });

  @override
  ConsumerState<EnergyTabView> createState() => _EnergyTabViewState();
}

class _EnergyTabViewState extends ConsumerState<EnergyTabView> {
  Timer? _ticker;
  late int _serverClockOffset;
  bool _forceEnergyFull = false;

  @override
  void initState() {
    super.initState();
    _initClockOffset();
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant EnergyTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.serverNowMs != oldWidget.serverNowMs) {
      _initClockOffset();
    }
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

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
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

  Future<void> _handlePurchase(String packId, int cost) async {
    final activeEnergy = _resolveActiveEnergy(ref.read(profileProvider));
    if (activeEnergy.isFull) {
      _showSnackBar(AppStrings.energyAlreadyFull);
      return;
    }
    if (widget.userCoins < cost) {
      _showSnackBar(AppStrings.insufficientCoins);
      return;
    }

    if (!ensureNetworkConnected(context, ref)) return;

    final res = await ref
        .read(storeNotifierProvider.notifier)
        .purchaseEnergy(packId);

    if (!mounted) return;
    if (res is StorePurchaseEnergySuccess) {
      _showSnackBar(AppStrings.energyPackPurchased);
    } else if (res is StorePurchaseEnergyNotEnoughCoins) {
      _showSnackBar(res.message);
    } else if (res is StorePurchaseEnergyFull) {
      _showSnackBar(res.message);
    } else if (res is StorePurchaseEnergyDisabled) {
      _showSnackBar(res.message);
    } else if (res is StorePurchaseEnergyNetworkError) {
      _showSnackBar(res.message);
    }
  }

  EnergyState _resolveActiveEnergy(ProfileState profile) {
    final baseEnergy = profile.energy ?? widget.energy;
    return _forceEnergyFull
        ? baseEnergy.copyWith(
            current: baseEnergy.max,
            clearNextEnergyAtMs: true,
          )
        : baseEnergy;
  }

  Future<void> _handleWatchRewardedAd() async {
    if (!ensureNetworkConnected(context, ref)) return;
    final outcome = await ref
        .read(adRewardControllerProvider.notifier)
        .watchAndClaim('energy');
    if (!mounted) return;
    if (outcome.status == RewardedClaimOutcomeStatus.granted) {
      HapticFeedback.lightImpact();
      _showSnackBar(outcome.message);
    } else if (outcome.status == RewardedClaimOutcomeStatus.energyFull) {
      // Sunucu 409 energy_full döndüyse kullanıcıya hata göstermeden butonu pasife çek.
      setState(() => _forceEnergyFull = true);
    } else {
      _showSnackBar(outcome.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider);
    final activeEnergy = _resolveActiveEnergy(profile);
    final current = activeEnergy.current;
    final max = activeEnergy.max;
    final isFull = activeEnergy.isFull;
    final countdownStr = _formatRemainingCountdown(
      activeEnergy.nextEnergyAtMs,
    );
    final adRewards = profile.adRewards;
    final showAdButton = AdConfig.isAdsEnabled && adRewards.enabled;
    final isOnline =
        ref.watch(networkStatusProvider).status != NetworkStatus.offline;
    final adService = ref.watch(adServiceProvider);
    final isClaiming = ref.watch(adRewardControllerProvider).isClaiming;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimens.screenPaddingHorizontal,
        vertical: AppDimens.space12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Büyük Enerji Kartı
          Container(
            padding: const EdgeInsets.all(AppDimens.space20),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: AppDimens.borderRadiusListCard,
              border: Border.all(
                color: AppColors.ink,
                width: AppDimens.borderThick,
              ),
              boxShadow: const [
                BoxShadow(
                  color: AppColors.ink,
                  offset: Offset(0, 4),
                  blurRadius: 0,
                ),
              ],
            ),
            child: Column(
              children: [
                // 5 Hücreli Enerji Rozeti Göstergesi
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(max, (index) {
                    final isFilled = index < current;
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: isFilled
                          ? const EnergyIcon(size: 44)
                          : Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: AppColors.card,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppColors.mint,
                                  width: AppDimens.borderThick,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: const EnergyIcon(
                                size: 32,
                                opacity: 0.25,
                              ),
                            ),
                    );
                  }),
                ),

                const SizedBox(height: AppDimens.space16),

                // "3 / 5" Metni
                Text(
                  '$current / $max',
                  style: const TextStyle(
                    fontFamily: AppTextStyles.fontFredoka,
                    fontWeight: FontWeight.w700,
                    fontSize: 28,
                    color: AppColors.ink,
                    height: 1.0,
                  ),
                ),

                const SizedBox(height: AppDimens.space8),

                // Canlı Geri Sayım veya "Tüm enerjin doldu"
                if (isFull)
                  Text(
                    AppStrings.energyFull,
                    style: const TextStyle(
                      fontFamily: AppTextStyles.fontNunito,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                      color: AppColors.primary,
                    ),
                  )
                else
                  Text(
                    '${AppStrings.nextEnergyPrefix}$countdownStr',
                    style: const TextStyle(
                      fontFamily: AppTextStyles.fontNunito,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: AppColors.muted,
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(height: AppDimens.space20),

          if (showAdButton) ...[
            if (isFull)
              Container(
                key: const Key('energy_tab_ad_full_button'),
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
                    buttonKey: const Key('energy_tab_watch_ad_button'),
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
            const SizedBox(height: AppDimens.space20),
          ],

          // 2. Enerji Paketleri Bölüm Başlığı
          const Text(
            'ENERJİ PAKETLERİ',
            style: TextStyle(
              fontFamily: AppTextStyles.fontNunito,
              fontWeight: FontWeight.w800,
              fontSize: 12,
              letterSpacing: 0.8,
              color: AppColors.muted,
            ),
          ),

          const SizedBox(height: AppDimens.space12),

          // Paket Kartları
          ...activeEnergy.packs.map((pack) {
            final isPackFullType = pack.id == 'full';
            final title = isPackFullType
                ? AppStrings.energyPackFullTitle
                : AppStrings.energyPackOneTitle;
            final desc = isPackFullType
                ? AppStrings.energyPackFullDesc
                : AppStrings.energyPackOneDesc;
            final canAfford = widget.userCoins >= pack.cost;

            return _buildEnergyPackCard(
              pack: pack,
              title: title,
              desc: desc,
              isFull: isFull,
              canAfford: canAfford,
            );
          }),
        ],
      ),
    );
  }

  Widget _buildEnergyPackCard({
    required EnergyPack pack,
    required String title,
    required String desc,
    required bool isFull,
    required bool canAfford,
  }) {
    final isDisabled = isFull || !canAfford;

    return Container(
      margin: const EdgeInsets.only(bottom: AppDimens.space12),
      padding: const EdgeInsets.all(AppDimens.space16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: AppDimens.borderRadiusListCard,
        border: Border.all(color: AppColors.ink, width: AppDimens.borderThin),
      ),
      child: Row(
        children: [
          // Enerji Rozeti
          EnergyIcon(
            size: 48,
            opacity: isFull ? 0.45 : 1.0,
          ),

          const SizedBox(width: AppDimens.space12),

          // Paket Bilgisi
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontFamily: AppTextStyles.fontFredoka,
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  desc,
                  style: const TextStyle(
                    fontFamily: AppTextStyles.fontNunito,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: AppDimens.space8),

          // Fiyat Butonu / Dolu Durumu
          AppPressable(
            key: ValueKey('buy_energy_pack_${pack.id}'),
            enablePressAnimation: !isDisabled,
            pressOffset: 2.0,
            onTap: () => _handlePurchase(pack.id, pack.cost),
            builder: (context, isPressed) {
              return Opacity(
                opacity: isDisabled ? 0.6 : 1.0,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDimens.space12,
                    vertical: AppDimens.space8,
                  ),
                  decoration: BoxDecoration(
                    color: isFull
                        ? AppColors.surface
                        : (canAfford ? AppColors.coin : AppColors.card),
                    borderRadius: AppDimens.borderRadiusFull,
                    border: Border.all(
                      color: AppColors.ink,
                      width: AppDimens.borderThin,
                    ),
                    boxShadow: (isFull || !canAfford || isPressed)
                        ? null
                        : const [
                            BoxShadow(
                              color: AppColors.ink,
                              offset: Offset(0, 2),
                              blurRadius: 0,
                            ),
                          ],
                  ),
                  child: isFull
                      ? Text(
                          AppStrings.energyFullButton,
                          style: const TextStyle(
                            fontFamily: AppTextStyles.fontNunito,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CoinIcon(size: 18),
                            const SizedBox(width: 4),
                            Text(
                              '${pack.cost}',
                              style: const TextStyle(
                                fontFamily: AppTextStyles.fontFredoka,
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                                color: AppColors.ink,
                              ),
                            ),
                          ],
                        ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
