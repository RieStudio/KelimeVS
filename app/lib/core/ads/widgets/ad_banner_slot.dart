import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/ad_config.dart';
import '../../legal/legal_consent_provider.dart';
import '../../legal/legal_consent_state.dart';
import '../../network/network_status_provider.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../update/app_update_notifier.dart';
import '../ad_providers.dart';
import '../ads_log.dart';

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
  int? _inFlightWidth;
  int? _lastRequestedWidth;
  AdPersonalizationPreference? _lastRequestedPreference;

  bool get _isAdsEnabled =>
      widget.isAdsEnabledOverride ?? AdConfig.isAdsEnabled;

  void _resetLock() {
    _inFlightWidth = null;
    _lastRequestedWidth = null;
  }

  void _maybeLoadBanner(
    int widthPx,
    AdPersonalizationPreference preference, {
    bool forceRetry = false,
  }) {
    if (widthPx <= 0 || preference == AdPersonalizationPreference.unset) return;

    final adService = ref.read(adServiceProvider);
    if (_inFlightWidth == widthPx || adService.isBannerLoading) {
      adsLog('AdBannerSlot skipped reason=loading_lock width=$widthPx');
      return;
    }

    if (!forceRetry &&
        _lastRequestedWidth == widthPx &&
        _lastRequestedPreference == preference) {
      return;
    }

    _inFlightWidth = widthPx;
    _lastRequestedWidth = widthPx;
    _lastRequestedPreference = preference;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        _inFlightWidth = null;
        return;
      }
      final service = ref.read(adServiceProvider);
      final future = forceRetry
          ? service.retryBannerIfNeeded(
              adUnitId: AdConfig.bannerAdUnitId,
              width: widthPx,
            )
          : service.loadBanner(
              adUnitId: AdConfig.bannerAdUnitId,
              width: widthPx,
            );
      unawaited(
        future.whenComplete(() {
          if (!mounted) return;
          _inFlightWidth = null;
          // Yükleme başarısız veya dispose edildiyse kilit genişliğini sıfırla
          if (!service.isBannerLoadedListenable.value) {
            _lastRequestedWidth = null;
          }
        }),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_isAdsEnabled || !widget.isVisibleForTab) {
      return const SizedBox.shrink();
    }

    // Ağ offline -> online geçişinde kilidi temizleyip tek yeniden deneme tetikle
    ref.listen<NetworkState>(networkStatusProvider, (prev, next) {
      if (prev?.status == NetworkStatus.offline &&
          next.status == NetworkStatus.online) {
        _resetLock();
        final consent = ref.read(adConsentProvider);
        final legal = ref.read(legalConsentProvider);
        if (consent.isSdkInitialized &&
            consent.canRequestAds &&
            legal.isAdPreferenceSelected &&
            !ref.read(appUpdateProvider).isLocked &&
            !ref.read(adServiceProvider).isBannerLoadedListenable.value) {
          final widthPx = MediaQuery.sizeOf(context).width.truncate();
          _maybeLoadBanner(widthPx, legal.adPreference, forceRetry: true);
        }
      }
    });

    final networkStatus = ref.watch(networkStatusProvider).status;
    final consent = ref.watch(adConsentProvider);
    final legalConsent = ref.watch(legalConsentProvider);
    final isUpdateLocked = ref.watch(appUpdateProvider.select((s) => s.isLocked));
    if (isUpdateLocked ||
        networkStatus == NetworkStatus.offline ||
        !legalConsent.isAdPreferenceSelected ||
        !consent.isSdkInitialized ||
        !consent.canRequestAds) {
      if (networkStatus == NetworkStatus.offline || isUpdateLocked) {
        _resetLock();
      }
      return const SizedBox.shrink();
    }

    final adService = ref.watch(adServiceProvider);

    return ValueListenableBuilder<bool>(
      valueListenable: adService.isBannerLoadedListenable,
      builder: (context, isLoaded, _) {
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
