import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../config/ad_config.dart';
import '../../legal/legal_consent_provider.dart';
import '../../legal/legal_consent_state.dart';
import '../../network/network_status_provider.dart';
import '../ad_providers.dart';

/// MainShell alt gezinme çubuğunun üzerinde yer alan paylaşımlı adaptive banner alanı.
///
/// Reklam kapalıysa, çevrimdışıysa, izin yoksa veya henüz yüklenmediyse `SizedBox.shrink()` döner.
/// Yüklendiğinde `AppBottomNavBar` ile arasına `10 px` boşluk bırakarak yanlışlıkla tıklamayı önler.
class AdBannerSlot extends ConsumerStatefulWidget {
  final bool isVisibleForTab;
  final bool? isAdsEnabledOverride;

  const AdBannerSlot({
    super.key,
    required this.isVisibleForTab,
    this.isAdsEnabledOverride,
  });

  @override
  ConsumerState<AdBannerSlot> createState() => _AdBannerSlotState();
}

class _AdBannerSlotState extends ConsumerState<AdBannerSlot> {
  int? _lastRequestedWidth;
  AdPersonalizationPreference? _lastRequestedPreference;

  bool get _isAdsEnabled =>
      widget.isAdsEnabledOverride ?? AdConfig.isAdsEnabled;

  void _maybeLoadBanner(
    int widthPx,
    AdPersonalizationPreference preference,
  ) {
    if (widthPx <= 0 || preference == AdPersonalizationPreference.unset) return;
    if (_lastRequestedWidth == widthPx &&
        _lastRequestedPreference == preference) {
      return;
    }
    _lastRequestedWidth = widthPx;
    _lastRequestedPreference = preference;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        ref.read(adServiceProvider).loadBanner(
              adUnitId: AdConfig.bannerAdUnitId,
              width: widthPx,
            ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_isAdsEnabled || !widget.isVisibleForTab) {
      return const SizedBox.shrink();
    }

    final networkStatus = ref.watch(networkStatusProvider).status;
    final consent = ref.watch(adConsentProvider);
    final legalConsent = ref.watch(legalConsentProvider);
    if (networkStatus == NetworkStatus.offline ||
        !legalConsent.isAdPreferenceSelected ||
        !consent.isSdkInitialized ||
        !consent.canRequestAds) {
      return const SizedBox.shrink();
    }

    final adService = ref.watch(adServiceProvider);

    return ValueListenableBuilder<bool>(
      valueListenable: adService.isBannerLoadedListenable,
      builder: (context, isLoaded, _) {
        // Banner yüklenememişse veya tercih değişimiyle dispose edilmişse yeniden yükle
        if (!isLoaded) {
          final widthPx = MediaQuery.sizeOf(context).width.truncate();
          _maybeLoadBanner(widthPx, legalConsent.adPreference);
          return const SizedBox.shrink();
        }

        final bannerWidget = adService.buildBannerWidget();
        if (bannerWidget == null) {
          return const SizedBox.shrink();
        }

        return AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          child: Container(
            key: const Key('ad_banner_slot_container'),
            width: double.infinity,
            color: AppColors.surface,
            padding: const EdgeInsets.only(
              top: AppDimens.space4,
              bottom: AppDimens.space10,
            ),
            child: Center(child: bannerWidget),
          ),
        );
      },
    );
  }
}