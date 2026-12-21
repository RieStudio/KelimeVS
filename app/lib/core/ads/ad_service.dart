import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../config/ad_config.dart';
import '../legal/legal_consent_state.dart';
import 'ads_log.dart';

/// UMP gizlilik seçenekleri gereksinim durumu.
enum AdConsentPrivacyStatus {
  unknown,
  notRequired,
  required,
}

/// Ödüllü reklam yükleme durumu.
enum AdRewardedLoadStatus {
  idle,
  loading,
  ready,
  failed,
}

/// Reklam onayı ve SDK başlatma durumu.
@immutable
class AdConsentState {
  final bool isConsentChecked;
  final bool canRequestAds;
  final bool isSdkInitialized;
  final AdConsentPrivacyStatus privacyOptionsStatus;

  const AdConsentState({
    this.isConsentChecked = false,
    this.canRequestAds = false,
    this.isSdkInitialized = false,
    this.privacyOptionsStatus = AdConsentPrivacyStatus.unknown,
  });

  AdConsentState copyWith({
    bool? isConsentChecked,
    bool? canRequestAds,
    bool? isSdkInitialized,
    AdConsentPrivacyStatus? privacyOptionsStatus,
  }) {
    return AdConsentState(
      isConsentChecked: isConsentChecked ?? this.isConsentChecked,
      canRequestAds: canRequestAds ?? this.canRequestAds,
      isSdkInitialized: isSdkInitialized ?? this.isSdkInitialized,
      privacyOptionsStatus: privacyOptionsStatus ?? this.privacyOptionsStatus,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdConsentState &&
          runtimeType == other.runtimeType &&
          isConsentChecked == other.isConsentChecked &&
          canRequestAds == other.canRequestAds &&
          isSdkInitialized == other.isSdkInitialized &&
          privacyOptionsStatus == other.privacyOptionsStatus;

  @override
  int get hashCode => Object.hash(
        isConsentChecked,
        canRequestAds,
        isSdkInitialized,
        privacyOptionsStatus,
      );
}

/// Reklam SDK ve UMP onay yaşam döngüsü soyutlaması.
abstract interface class AdService {
  ValueListenable<bool> get isBannerLoadedListenable;
  ValueListenable<bool> get isInMatchBannerLoadedListenable;
  ValueListenable<AdRewardedLoadStatus> get rewardedStatusListenable;

  /// Ana ekran banner reklamı şu an yükleniyor mu?
  bool get isBannerLoading;

  /// Maç içi banner reklamı şu an yükleniyor mu?
  bool get isInMatchBannerLoading;

  /// Maç içi banner reklamı gösterilmeye hazır mı (geçici AdWidget üretmeden)?
  bool get isInMatchBannerReady;

  /// Geçerli reklam kişiselleştirme tercihi.
  AdPersonalizationPreference get adPersonalizationPreference;

  /// Reklam kişiselleştirme tercihini günceller (`npa=1` kontrolü için).
  void setAdPersonalizationPreference(AdPersonalizationPreference preference);

  /// Önbellekteki tüm reklam nesnelerini (banner, maç içi banner, ödüllü) temizler.
  Future<void> resetCachedAds();

  /// UMP onay akışını çalıştırır ve izin varsa MobileAds SDK'yı başlatır.
  Future<AdConsentState> initialize();

  /// Ayarlar ekranından gizlilik seçenekleri formunu yeniden açar.
  Future<AdConsentPrivacyStatus> showPrivacyOptionsForm();

  /// Paylaşımlı adaptive banner'ı yükler/önbellekler (MainShell).
  Future<void> loadBanner({required String adUnitId, required int width});

  /// Ağ geri geldiğinde veya uygulama ön plana dönünce (en az 15 sn aralıkla)
  /// banner yüklü değilse deneme sayacını sıfırlayıp tek bir yeniden yükleme tetikler.
  Future<void> retryBannerIfNeeded({required String adUnitId, int? width});

  /// Banner widget'ını döndürür (yüklü değilse null).
  Widget? buildBannerWidget();

  /// Banner kaynağını serbest bırakır.
  Future<void> disposeBanner();

  /// Maç içi sabit `AdSize.banner` (320x50) reklamını ön yükler (MainShell'den bağımsız).
  Future<void> loadInMatchBanner({required String adUnitId});

  /// Maç içi banner widget'ını döndürür (yüklü değilse null).
  Widget? buildInMatchBannerWidget();

  /// Maç içi banner kaynağını serbest bırakır.
  Future<void> disposeInMatchBanner();

  /// Ödüllü reklamı ön yükler (10 sn zaman aşımı + üstel geri çekilme).
  Future<void> preloadRewarded({required String adUnitId});

  /// Ödüllü reklamı gösterir; yalnızca ödül kazanılırsa `true` döner.
  Future<bool> showRewarded({String? userId, String? customData});
}

/// Testlerde gerçek `BannerAd.load` çağrısını sarmalamak için yükleyici imzası.
typedef BannerAdLoader = Future<void> Function({
  required String adUnitId,
  required AdSize size,
  required AdRequest request,
  required void Function(BannerAd? ad) onLoaded,
  required void Function(int code, String domain, String message) onFailed,
});

/// Gerçek `google_mobile_ads` ve UMP implementasyonu.
class GoogleMobileAdsService implements AdService {
  static const Duration _umpTimeout = Duration(seconds: 8);
  static const Duration _rewardedLoadTimeout = Duration(seconds: 30);
  static const int _maxBackoffSeconds = 32;

  /// Banner yeniden deneme aralıkları (sn): en fazla 4 deneme (15, 30, 60, 120 sn).
  static const List<int> bannerRetryDelaysSeconds = <int>[15, 30, 60, 120];

  /// Ağ geri dönüşü / ön plana dönüş yeniden tetiklemeleri için en az bekleme süresi.
  static const Duration externalBannerRetryMinInterval = Duration(seconds: 15);

  final bool Function() _isAdsEnabled;
  final bool Function() _isOnline;
  final DateTime Function() _now;
  final Future<void> Function(RequestConfiguration config) _updateRequestConfig;
  final Future<void> Function(ConsentRequestParameters params)
      _requestConsentInfoUpdate;
  final Future<void> Function() _loadAndShowConsentFormIfRequired;
  final Future<bool> Function() _canRequestAds;
  final Future<PrivacyOptionsRequirementStatus> Function()
      _getPrivacyOptionsStatus;
  final Future<void> Function() _initializeMobileAds;
  final Future<void> Function() _showPrivacyOptionsForm;
  final Future<AdSize?> Function(int width) _resolveAdaptiveBannerSize;
  final BannerAdLoader? bannerLoaderOverride;

  final ValueNotifier<bool> _isBannerLoaded = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _isInMatchBannerLoaded = ValueNotifier<bool>(false);
  final ValueNotifier<AdRewardedLoadStatus> _rewardedStatus =
      ValueNotifier<AdRewardedLoadStatus>(AdRewardedLoadStatus.idle);

  BannerAd? _bannerAd;
  int? _bannerWidth;
  String? _lastBannerAdUnitId;
  bool _isBannerLoading = false;
  int _bannerRetryAttempt = 0;
  Timer? _bannerRetryTimer;
  DateTime? _lastExternalBannerRetryAt;
  BannerAd? _inMatchBannerAd;
  bool _isInMatchBannerLoading = false;
  bool _sdkReady = false;
  AdPersonalizationPreference _adPreference = AdPersonalizationPreference.unset;

  RewardedAd? _rewardedAd;
  bool _isRewardedLoading = false;
  String? _lastRewardedAdUnitId;
  int _retryAttempt = 0;
  Timer? _retryTimer;

  GoogleMobileAdsService({
    bool Function()? isAdsEnabled,
    bool Function()? isOnline,
    DateTime Function()? now,
    Future<void> Function(RequestConfiguration config)? updateRequestConfig,
    Future<void> Function(ConsentRequestParameters params)?
        requestConsentInfoUpdate,
    Future<void> Function()? loadAndShowConsentFormIfRequired,
    Future<bool> Function()? canRequestAds,
    Future<PrivacyOptionsRequirementStatus> Function()? getPrivacyOptionsStatus,
    Future<void> Function()? initializeMobileAds,
    Future<void> Function()? showPrivacyOptionsForm,
    Future<AdSize?> Function(int width)? resolveAdaptiveBannerSize,
    this.bannerLoaderOverride,
  })  : _isAdsEnabled = isAdsEnabled ?? (() => AdConfig.isAdsEnabled),
        _isOnline = isOnline ?? (() => true),
        _now = now ?? DateTime.now,
        _updateRequestConfig =
            updateRequestConfig ?? MobileAds.instance.updateRequestConfiguration,
        _requestConsentInfoUpdate =
            requestConsentInfoUpdate ?? _defaultRequestConsentInfoUpdate,
        _loadAndShowConsentFormIfRequired =
            loadAndShowConsentFormIfRequired ??
                _defaultLoadAndShowConsentFormIfRequired,
        _canRequestAds = canRequestAds ?? ConsentInformation.instance.canRequestAds,
        _getPrivacyOptionsStatus = getPrivacyOptionsStatus ??
            ConsentInformation.instance.getPrivacyOptionsRequirementStatus,
        _initializeMobileAds =
            initializeMobileAds ?? _defaultInitializeMobileAds,
        _showPrivacyOptionsForm =
            showPrivacyOptionsForm ?? _defaultShowPrivacyOptionsForm,
        _resolveAdaptiveBannerSize = resolveAdaptiveBannerSize ??
            AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize;

  static Future<void> _defaultInitializeMobileAds() async {
    final status = await MobileAds.instance.initialize();
    final adapters = status.adapterStatuses.entries
        .map((e) => '${e.key}:${e.value.state.name}')
        .join(', ');
    adsLog('MobileAds.initialize done adapters=[$adapters]');
  }

  @override
  ValueListenable<bool> get isBannerLoadedListenable => _isBannerLoaded;

  @override
  ValueListenable<bool> get isInMatchBannerLoadedListenable =>
      _isInMatchBannerLoaded;

  @override
  ValueListenable<AdRewardedLoadStatus> get rewardedStatusListenable =>
      _rewardedStatus;

  @override
  bool get isBannerLoading => _isBannerLoading;

  @override
  bool get isInMatchBannerLoading => _isInMatchBannerLoading;

  @override
  bool get isInMatchBannerReady =>
      _inMatchBannerAd != null && _isInMatchBannerLoaded.value;

  @override
  AdPersonalizationPreference get adPersonalizationPreference => _adPreference;

  @override
  void setAdPersonalizationPreference(AdPersonalizationPreference preference) {
    _adPreference = preference;
  }

  /// Geçerli reklam tercihine göre [AdRequest] oluşturur.
  ///
  /// Tercih `nonPersonalized` ise `extras: {'npa': '1'}` gönderir,
  /// `personalized` ise `npa` eklemeden standart istek döner.
  @visibleForTesting
  AdRequest buildAdRequest() {
    if (_adPreference == AdPersonalizationPreference.nonPersonalized) {
      return const AdRequest(extras: {'npa': '1'});
    }
    return const AdRequest();
  }

  @override
  Future<void> resetCachedAds() async {
    _retryTimer?.cancel();
    _retryTimer = null;
    _retryAttempt = 0;
    _isRewardedLoading = false;
    final rewarded = _rewardedAd;
    _rewardedAd = null;
    _rewardedStatus.value = AdRewardedLoadStatus.idle;
    await rewarded?.dispose();
    await disposeBanner();
    await disposeInMatchBanner();
  }

  static Future<void> _defaultRequestConsentInfoUpdate(
    ConsentRequestParameters params,
  ) {
    final completer = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      params,
      () {
        if (!completer.isCompleted) completer.complete();
      },
      (FormError error) {
        if (!completer.isCompleted) completer.completeError(error);
      },
    );
    return completer.future;
  }

  static Future<void> _defaultLoadAndShowConsentFormIfRequired() {
    final completer = Completer<void>();
    ConsentForm.loadAndShowConsentFormIfRequired((FormError? error) {
      if (!completer.isCompleted) {
        if (error != null) {
          completer.completeError(error);
        } else {
          completer.complete();
        }
      }
    });
    return completer.future;
  }

  static Future<void> _defaultShowPrivacyOptionsForm() {
    final completer = Completer<void>();
    ConsentForm.showPrivacyOptionsForm((FormError? error) {
      if (!completer.isCompleted) {
        if (error != null) {
          completer.completeError(error);
        } else {
          completer.complete();
        }
      }
    });
    return completer.future;
  }

  @override
  Future<AdConsentState> initialize() async {
    final enabled = _isAdsEnabled();
    adsLog(
      'initialize start isRelease=$kReleaseMode isAdsEnabled=$enabled '
      'bannerId=(${maskAdUnitId(AdConfig.bannerAdUnitId)}) '
      'rewardedId=(${maskAdUnitId(AdConfig.rewardedAdUnitId)})',
    );
    if (!enabled) {
      adsLog('initialize skipped: isAdsEnabled=false');
      return const AdConsentState();
    }

    var canRequest = false;
    var privacyStatus = AdConsentPrivacyStatus.unknown;
    var sdkInitialized = false;

    // 1. İstek yapılandırması
    try {
      await _updateRequestConfig(
        RequestConfiguration(
          maxAdContentRating: MaxAdContentRating.t,
          // ignore: deprecated_member_use
          tagForChildDirectedTreatment: TagForChildDirectedTreatment.no,
          // ignore: deprecated_member_use
          tagForUnderAgeOfConsent: TagForUnderAgeOfConsent.no,
          testDeviceIds: !kReleaseMode && AdConfig.testDeviceIds.isNotEmpty
              ? AdConfig.testDeviceIds
              : null,
        ),
      );
    } catch (e) {
      adsLog('RequestConfiguration update warning: $e');
    }

    // 2. UMP Onay akışı (Hata/timeout durumunda canRequestAds ASLA true zorlanmaz;
    //    yalnızca önceki oturumdan önbellekteki gerçek canRequestAds() değerine bakılır.)
    try {
      await _requestConsentInfoUpdate(
        ConsentRequestParameters(tagForUnderAgeOfConsent: false),
      ).timeout(_umpTimeout);

      await _loadAndShowConsentFormIfRequired().timeout(_umpTimeout);
    } catch (e) {
      adsLog('UMP update/form warning (checking cached canRequestAds): $e');
    }

    try {
      canRequest = await _canRequestAds().timeout(_umpTimeout);
      final rawPrivacyStatus =
          await _getPrivacyOptionsStatus().timeout(_umpTimeout);
      privacyStatus = _mapPrivacyStatus(rawPrivacyStatus);
      adsLog('UMP done canRequestAds=$canRequest privacyStatus=$privacyStatus');
    } catch (e) {
      adsLog('UMP status query failed (canRequestAds=false): $e');
      canRequest = false;
    }

    // 3. MobileAds SDK Başlatma (Yalnızca canRequestAds == true ise)
    if (canRequest) {
      try {
        await _initializeMobileAds();
        sdkInitialized = true;
        _sdkReady = true;
      } catch (e) {
        adsLog('MobileAds.initialize failed: $e');
      }
    } else {
      adsLog('MobileAds.initialize skipped: canRequestAds=false');
    }

    adsLog(
      'initialize end isConsentChecked=true canRequestAds=$canRequest '
      'isSdkInitialized=$sdkInitialized privacyStatus=$privacyStatus',
    );
    return AdConsentState(
      isConsentChecked: true,
      canRequestAds: canRequest,
      isSdkInitialized: sdkInitialized,
      privacyOptionsStatus: privacyStatus,
    );
  }

  @override
  Future<AdConsentPrivacyStatus> showPrivacyOptionsForm() async {
    if (!_isAdsEnabled()) {
      return AdConsentPrivacyStatus.unknown;
    }

    try {
      await _showPrivacyOptionsForm().timeout(_umpTimeout);
      final rawStatus = await _getPrivacyOptionsStatus().timeout(_umpTimeout);
      return _mapPrivacyStatus(rawStatus);
    } catch (_) {
      return AdConsentPrivacyStatus.unknown;
    }
  }

  @override
  Future<void> loadBanner({required String adUnitId, required int width}) async {
    if (!_isAdsEnabled() ||
        !_sdkReady ||
        !_isOnline() ||
        _adPreference == AdPersonalizationPreference.unset ||
        adUnitId.isEmpty ||
        width <= 0) {
      final reason = !_isAdsEnabled()
          ? 'disabled'
          : !_sdkReady
              ? 'sdk_not_ready'
              : !_isOnline()
                  ? 'offline'
                  : _adPreference == AdPersonalizationPreference.unset
                      ? 'ad_pref_unset'
                      : 'invalid_args';
      adsLog('loadBanner skipped reason=$reason width=$width');
      return;
    }
    if (_bannerAd != null && _bannerWidth == width && _isBannerLoaded.value) {
      return;
    }
    if (_isBannerLoading && _bannerWidth == width) {
      adsLog('loadBanner skipped reason=loading_lock width=$width');
      return;
    }

    _bannerRetryTimer?.cancel();
    _bannerRetryTimer = null;
    _isBannerLoading = true;
    _bannerWidth = width;
    _lastBannerAdUnitId = adUnitId;

    try {
      AdSize? size = await _resolveAdaptiveBannerSize(width);
      if (size == null) {
        adsLog(
          'banner adaptive size null, fallback=AdSize.banner width=$width',
        );
        size = AdSize.banner;
      }

      await _bannerAd?.dispose();
      _bannerAd = null;
      _isBannerLoaded.value = false;

      final request = buildAdRequest();
      if (bannerLoaderOverride != null) {
        await bannerLoaderOverride!(
          adUnitId: adUnitId,
          size: size,
          request: request,
          onLoaded: (loaded) {
            adsDebugLog('banner onAdLoaded (${size!.width}x${size.height})');
            _isBannerLoading = false;
            _bannerRetryAttempt = 0;
            _bannerRetryTimer?.cancel();
            _bannerRetryTimer = null;
            _bannerAd = loaded;
            _isBannerLoaded.value = true;
          },
          onFailed: (code, domain, message) {
            adsLog(
              'banner onAdFailedToLoad code=$code domain=$domain msg=$message',
            );
            _isBannerLoading = false;
            _bannerAd = null;
            _isBannerLoaded.value = false;
            _scheduleBannerRetry();
          },
        );
        return;
      }

      final banner = BannerAd(
        adUnitId: adUnitId,
        size: size,
        request: request,
        listener: BannerAdListener(
          onAdLoaded: (ad) {
            final loaded = ad as BannerAd;
            adsDebugLog(
              'banner onAdLoaded (${loaded.size.width}x${loaded.size.height})',
            );
            _isBannerLoading = false;
            _bannerRetryAttempt = 0;
            _bannerRetryTimer?.cancel();
            _bannerRetryTimer = null;
            _bannerAd = loaded;
            _isBannerLoaded.value = true;
          },
          onAdFailedToLoad: (ad, error) {
            adsLog(
              'banner onAdFailedToLoad code=${error.code} '
              'domain=${error.domain} msg=${error.message}',
            );
            ad.dispose();
            _isBannerLoading = false;
            _bannerAd = null;
            _isBannerLoaded.value = false;
            _scheduleBannerRetry();
          },
        ),
      );
      _bannerAd = banner;
      await banner.load();
    } catch (e) {
      adsLog('banner load exception: $e');
      _isBannerLoading = false;
      _bannerAd = null;
      _isBannerLoaded.value = false;
      _scheduleBannerRetry();
    }
  }

  void _scheduleBannerRetry() {
    final unitId = _lastBannerAdUnitId;
    final width = _bannerWidth;
    if (unitId == null ||
        unitId.isEmpty ||
        width == null ||
        width <= 0 ||
        !_isAdsEnabled() ||
        !_sdkReady ||
        !_isOnline() ||
        _adPreference == AdPersonalizationPreference.unset) {
      return;
    }
    if (_bannerRetryAttempt >= bannerRetryDelaysSeconds.length) {
      adsLog(
        'banner retry exhausted maxAttempts=${bannerRetryDelaysSeconds.length}',
      );
      return;
    }
    final delaySec = bannerRetryDelaysSeconds[_bannerRetryAttempt];
    _bannerRetryAttempt++;
    adsLog(
      'banner retry scheduled attempt=$_bannerRetryAttempt delaySec=$delaySec',
    );
    _bannerRetryTimer?.cancel();
    _bannerRetryTimer = Timer(Duration(seconds: delaySec), () {
      _bannerRetryTimer = null;
      if (!_isAdsEnabled() ||
          !_sdkReady ||
          !_isOnline() ||
          _adPreference == AdPersonalizationPreference.unset ||
          _isBannerLoaded.value ||
          _isBannerLoading) {
        return;
      }
      final retryUnitId = _lastBannerAdUnitId;
      final retryWidth = _bannerWidth;
      if (retryUnitId == null ||
          retryUnitId.isEmpty ||
          retryWidth == null ||
          retryWidth <= 0) {
        return;
      }
      unawaited(loadBanner(adUnitId: retryUnitId, width: retryWidth));
    });
  }

  @override
  Future<void> retryBannerIfNeeded({
    required String adUnitId,
    int? width,
  }) async {
    if (!_isAdsEnabled() ||
        !_sdkReady ||
        !_isOnline() ||
        _adPreference == AdPersonalizationPreference.unset ||
        _isBannerLoaded.value ||
        _isBannerLoading) {
      return;
    }
    final effectiveWidth = width ?? _bannerWidth ?? 0;
    final effectiveUnitId =
        adUnitId.isNotEmpty ? adUnitId : (_lastBannerAdUnitId ?? '');
    if (effectiveWidth <= 0 || effectiveUnitId.isEmpty) return;

    final now = _now();
    if (_lastExternalBannerRetryAt != null &&
        now.difference(_lastExternalBannerRetryAt!) <
            externalBannerRetryMinInterval) {
      adsLog('banner external retry skipped reason=throttle');
      return;
    }
    _lastExternalBannerRetryAt = now;
    _bannerRetryTimer?.cancel();
    _bannerRetryTimer = null;
    _bannerRetryAttempt = 0;
    adsLog('banner external retry triggered width=$effectiveWidth');
    await loadBanner(adUnitId: effectiveUnitId, width: effectiveWidth);
  }

  @override
  Widget? buildBannerWidget() {
    final ad = _bannerAd;
    if (ad == null || !_isBannerLoaded.value) return null;
    return SizedBox(
      width: ad.size.width.toDouble(),
      height: ad.size.height.toDouble(),
      child: AdWidget(ad: ad),
    );
  }

  @override
  Future<void> disposeBanner() async {
    _bannerRetryTimer?.cancel();
    _bannerRetryTimer = null;
    _bannerRetryAttempt = 0;
    _isBannerLoading = false;
    _bannerWidth = null;
    _isBannerLoaded.value = false;
    final ad = _bannerAd;
    _bannerAd = null;
    await ad?.dispose();
  }

  @override
  Future<void> loadInMatchBanner({required String adUnitId}) async {
    if (!_isAdsEnabled() ||
        !_sdkReady ||
        _adPreference == AdPersonalizationPreference.unset ||
        adUnitId.isEmpty) {
      adsLog(
        'loadInMatchBanner skipped: enabled=${_isAdsEnabled()} '
        'sdkReady=$_sdkReady adPref=${_adPreference.name} id=(${maskAdUnitId(adUnitId)})',
      );
      return;
    }
    if ((_inMatchBannerAd != null && _isInMatchBannerLoaded.value) ||
        _isInMatchBannerLoading) {
      return;
    }

    _isInMatchBannerLoading = true;
    try {
      await _inMatchBannerAd?.dispose();
      _inMatchBannerAd = null;
      _isInMatchBannerLoaded.value = false;

      final banner = BannerAd(
        adUnitId: adUnitId,
        size: AdSize.banner,
        request: buildAdRequest(),
        listener: BannerAdListener(
          onAdLoaded: (ad) {
            adsDebugLog('inMatchBanner onAdLoaded');
            _isInMatchBannerLoading = false;
            _inMatchBannerAd = ad as BannerAd;
            _isInMatchBannerLoaded.value = true;
          },
          onAdFailedToLoad: (ad, error) {
            adsLog(
              'inMatchBanner onAdFailedToLoad code=${error.code} '
              'domain=${error.domain} msg=${error.message}',
            );
            ad.dispose();
            _isInMatchBannerLoading = false;
            _inMatchBannerAd = null;
            _isInMatchBannerLoaded.value = false;
          },
        ),
      );
      _inMatchBannerAd = banner;
      await banner.load();
    } catch (e) {
      adsLog('inMatchBanner load exception: $e');
      _isInMatchBannerLoading = false;
      _inMatchBannerAd = null;
      _isInMatchBannerLoaded.value = false;
    }
  }

  @override
  Widget? buildInMatchBannerWidget() {
    final ad = _inMatchBannerAd;
    if (ad == null || !_isInMatchBannerLoaded.value) return null;
    return SizedBox(
      width: AdSize.banner.width.toDouble(),
      height: AdSize.banner.height.toDouble(),
      child: AdWidget(ad: ad),
    );
  }

  @override
  Future<void> disposeInMatchBanner() async {
    _isInMatchBannerLoading = false;
    _isInMatchBannerLoaded.value = false;
    final ad = _inMatchBannerAd;
    _inMatchBannerAd = null;
    await ad?.dispose();
  }

  @override
  Future<void> preloadRewarded({required String adUnitId}) async {
    if (!_isAdsEnabled()) {
      adsLog('rewarded load skipped reason=disabled unit=${maskAdUnitId(adUnitId)}');
      return;
    }
    if (!_sdkReady) {
      adsLog('rewarded load skipped reason=sdkNotReady unit=${maskAdUnitId(adUnitId)}');
      return;
    }
    if (_adPreference == AdPersonalizationPreference.unset) {
      adsLog('rewarded load skipped reason=adPreferenceUnset unit=${maskAdUnitId(adUnitId)}');
      return;
    }
    if (adUnitId.isEmpty) {
      adsLog('rewarded load skipped reason=emptyUnit unit=empty');
      return;
    }
    _lastRewardedAdUnitId = adUnitId;
    if (_rewardedAd != null) {
      _rewardedStatus.value = AdRewardedLoadStatus.ready;
      adsLog('rewarded load skipped reason=alreadyReady unit=${maskAdUnitId(adUnitId)}');
      return;
    }
    if (_isRewardedLoading) {
      adsLog('rewarded load skipped reason=alreadyLoading unit=${maskAdUnitId(adUnitId)}');
      return;
    }

    adsLog('rewarded load requested unit=${maskAdUnitId(adUnitId)}');
    _retryTimer?.cancel();
    _isRewardedLoading = true;
    _rewardedStatus.value = AdRewardedLoadStatus.loading;

    final completer = Completer<void>();
    Timer? timeoutTimer;
    timeoutTimer = Timer(_rewardedLoadTimeout, () {
      if (!completer.isCompleted) {
        adsLog('rewarded load timeout (${_rewardedLoadTimeout.inSeconds}s)');
        _isRewardedLoading = false;
        _rewardedStatus.value = AdRewardedLoadStatus.failed;
        _scheduleRewardedRetry();
        completer.complete();
      }
    });

    try {
      await RewardedAd.load(
        adUnitId: adUnitId,
        request: buildAdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            adsLog('rewarded loaded unit=${maskAdUnitId(adUnitId)}');
            timeoutTimer?.cancel();
            _isRewardedLoading = false;
            _retryAttempt = 0;
            _rewardedAd = ad;
            _rewardedStatus.value = AdRewardedLoadStatus.ready;
            if (!completer.isCompleted) completer.complete();
          },
          onAdFailedToLoad: (error) {
            adsLog(
              'rewarded load failed code=${error.code} '
              'domain=${error.domain} msg=${error.message} '
              'unit=${maskAdUnitId(adUnitId)}',
            );
            timeoutTimer?.cancel();
            _isRewardedLoading = false;
            _rewardedAd = null;
            _rewardedStatus.value = AdRewardedLoadStatus.failed;
            _scheduleRewardedRetry();
            if (!completer.isCompleted) completer.complete();
          },
        ),
      );
    } catch (e) {
      adsLog('rewarded load exception: $e');
      timeoutTimer.cancel();
      _isRewardedLoading = false;
      _rewardedAd = null;
      _rewardedStatus.value = AdRewardedLoadStatus.failed;
      _scheduleRewardedRetry();
      if (!completer.isCompleted) completer.complete();
    }

    return completer.future;
  }

  void _scheduleRewardedRetry() {
    final unitId = _lastRewardedAdUnitId;
    if (unitId == null || unitId.isEmpty || !_isAdsEnabled() || !_sdkReady) {
      return;
    }
    _retryTimer?.cancel();
    final delaySec = (2 << _retryAttempt).clamp(2, _maxBackoffSeconds);
    _retryAttempt = (_retryAttempt + 1).clamp(0, 5);
    _retryTimer = Timer(Duration(seconds: delaySec), () {
      unawaited(preloadRewarded(adUnitId: unitId));
    });
  }

  @override
  Future<bool> showRewarded({String? userId, String? customData}) async {
    final ad = _rewardedAd;
    if (ad == null) {
      adsLog(
        'rewarded show skipped reason=notLoaded '
        'unit=${maskAdUnitId(_lastRewardedAdUnitId ?? '')}',
      );
      return false;
    }

    _rewardedAd = null;
    _rewardedStatus.value = AdRewardedLoadStatus.idle;

    final completer = Completer<bool>();
    var earned = false;

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        if (!completer.isCompleted) completer.complete(earned);
        final unitId = _lastRewardedAdUnitId;
        if (unitId != null && unitId.isNotEmpty) {
          unawaited(preloadRewarded(adUnitId: unitId));
        }
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        adsLog(
          'rewarded show failed code=${error.code} '
          'domain=${error.domain} msg=${error.message} '
          'unit=${maskAdUnitId(_lastRewardedAdUnitId ?? '')}',
        );
        ad.dispose();
        if (!completer.isCompleted) completer.complete(false);
        final unitId = _lastRewardedAdUnitId;
        if (unitId != null && unitId.isNotEmpty) {
          unawaited(preloadRewarded(adUnitId: unitId));
        }
      },
    );

    try {
      final hasUserId = userId != null && userId.isNotEmpty;
      final hasCustomData = customData != null && customData.isNotEmpty;
      if (hasUserId || hasCustomData) {
        await ad.setServerSideOptions(
          ServerSideVerificationOptions(
            userId: hasUserId ? userId : null,
            customData: hasCustomData ? customData : null,
          ),
        );
      }
      await ad.show(
        onUserEarnedReward: (ad, reward) {
          earned = true;
        },
      );
    } catch (_) {
      ad.dispose();
      if (!completer.isCompleted) completer.complete(false);
    }

    return completer.future;
  }

  static AdConsentPrivacyStatus _mapPrivacyStatus(
    PrivacyOptionsRequirementStatus status,
  ) {
    switch (status) {
      case PrivacyOptionsRequirementStatus.required:
        return AdConsentPrivacyStatus.required;
      case PrivacyOptionsRequirementStatus.notRequired:
        return AdConsentPrivacyStatus.notRequired;
      case PrivacyOptionsRequirementStatus.unknown:
        return AdConsentPrivacyStatus.unknown;
    }
  }
}

/// Testler ve geliştirici galerisi için sahte [AdService].
class FakeAdService implements AdService {
  final AdConsentState initialConsentState;
  final AdConsentPrivacyStatus privacyStatusAfterForm;
  bool rewardEarnedOnShow;
  bool simulateBannerLoadSuccess;

  final ValueNotifier<bool> _isBannerLoaded = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _isInMatchBannerLoaded = ValueNotifier<bool>(false);
  final ValueNotifier<AdRewardedLoadStatus> _rewardedStatus =
      ValueNotifier<AdRewardedLoadStatus>(AdRewardedLoadStatus.idle);

  int initializeCallCount = 0;
  int showPrivacyOptionsCallCount = 0;
  int loadBannerCallCount = 0;
  int retryBannerIfNeededCallCount = 0;
  int loadInMatchBannerCallCount = 0;
  int disposeInMatchBannerCallCount = 0;
  int preloadRewardedCallCount = 0;
  int showRewardedCallCount = 0;
  int resetCachedAdsCallCount = 0;
  bool fakeBannerLoading = false;
  bool fakeInMatchBannerLoading = false;
  AdPersonalizationPreference _adPreference;
  String? lastShowUserId;
  String? lastShowCustomData;
  final List<String> callLog = <String>[];

  FakeAdService({
    this.initialConsentState = const AdConsentState(
      isConsentChecked: true,
      canRequestAds: true,
      isSdkInitialized: true,
      privacyOptionsStatus: AdConsentPrivacyStatus.notRequired,
    ),
    this.privacyStatusAfterForm = AdConsentPrivacyStatus.required,
    this.rewardEarnedOnShow = true,
    this.simulateBannerLoadSuccess = true,
    bool initialBannerLoaded = false,
    bool initialInMatchBannerLoaded = false,
    AdRewardedLoadStatus initialRewardedStatus = AdRewardedLoadStatus.ready,
    AdPersonalizationPreference initialAdPreference =
        AdPersonalizationPreference.personalized,
  }) : _adPreference = initialAdPreference {
    _isBannerLoaded.value = initialBannerLoaded;
    _isInMatchBannerLoaded.value = initialInMatchBannerLoaded;
    _rewardedStatus.value = initialRewardedStatus;
  }

  @override
  AdPersonalizationPreference get adPersonalizationPreference => _adPreference;

  @override
  void setAdPersonalizationPreference(AdPersonalizationPreference preference) {
    _adPreference = preference;
    callLog.add('setAdPreference:${preference.name}');
  }

  @override
  Future<void> resetCachedAds() async {
    resetCachedAdsCallCount++;
    callLog.add('resetCachedAds');
    _isBannerLoaded.value = false;
    _isInMatchBannerLoaded.value = false;
    _rewardedStatus.value = AdRewardedLoadStatus.idle;
  }

  @override
  ValueListenable<bool> get isBannerLoadedListenable => _isBannerLoaded;

  @override
  ValueListenable<bool> get isInMatchBannerLoadedListenable =>
      _isInMatchBannerLoaded;

  @override
  ValueListenable<AdRewardedLoadStatus> get rewardedStatusListenable =>
      _rewardedStatus;

  @override
  bool get isBannerLoading => fakeBannerLoading;

  @override
  bool get isInMatchBannerLoading => fakeInMatchBannerLoading;

  @override
  bool get isInMatchBannerReady => _isInMatchBannerLoaded.value;

  void setBannerLoaded(bool value) {
    _isBannerLoaded.value = value;
  }

  void setInMatchBannerLoaded(bool value) {
    _isInMatchBannerLoaded.value = value;
  }

  void setRewardedStatus(AdRewardedLoadStatus status) {
    _rewardedStatus.value = status;
  }

  @override
  Future<AdConsentState> initialize() async {
    initializeCallCount++;
    callLog.add('initialize');
    return initialConsentState;
  }

  @override
  Future<AdConsentPrivacyStatus> showPrivacyOptionsForm() async {
    showPrivacyOptionsCallCount++;
    callLog.add('showPrivacyOptionsForm');
    return privacyStatusAfterForm;
  }

  @override
  Future<void> loadBanner({required String adUnitId, required int width}) async {
    loadBannerCallCount++;
    callLog.add('loadBanner:$adUnitId:$width');
    _isBannerLoaded.value = simulateBannerLoadSuccess;
  }

  @override
  Future<void> retryBannerIfNeeded({
    required String adUnitId,
    int? width,
  }) async {
    retryBannerIfNeededCallCount++;
    callLog.add('retryBannerIfNeeded:$adUnitId:${width ?? 0}');
    if (!_isBannerLoaded.value && !fakeBannerLoading) {
      await loadBanner(adUnitId: adUnitId, width: width ?? 360);
    }
  }

  @override
  Widget? buildBannerWidget() {
    if (!_isBannerLoaded.value) return null;
    return Container(
      key: const Key('fake_banner_ad_widget'),
      height: 50,
      alignment: Alignment.center,
      child: const Text('TEST BANNER'),
    );
  }

  @override
  Future<void> disposeBanner() async {
    callLog.add('disposeBanner');
    _isBannerLoaded.value = false;
  }

  @override
  Future<void> loadInMatchBanner({required String adUnitId}) async {
    loadInMatchBannerCallCount++;
    callLog.add('loadInMatchBanner:$adUnitId');
    _isInMatchBannerLoaded.value = simulateBannerLoadSuccess;
  }

  @override
  Widget? buildInMatchBannerWidget() {
    if (!_isInMatchBannerLoaded.value) return null;
    return Container(
      key: const Key('fake_in_match_banner_ad_widget'),
      width: 320,
      height: 50,
      alignment: Alignment.center,
      child: const Text('TEST IN-MATCH BANNER'),
    );
  }

  @override
  Future<void> disposeInMatchBanner() async {
    disposeInMatchBannerCallCount++;
    callLog.add('disposeInMatchBanner');
    _isInMatchBannerLoaded.value = false;
  }

  @override
  Future<void> preloadRewarded({required String adUnitId}) async {
    preloadRewardedCallCount++;
    callLog.add('preloadRewarded:$adUnitId');
    _rewardedStatus.value = AdRewardedLoadStatus.ready;
  }

  @override
  Future<bool> showRewarded({String? userId, String? customData}) async {
    showRewardedCallCount++;
    lastShowUserId = userId;
    lastShowCustomData = customData;
    callLog.add('showRewarded');
    return rewardEarnedOnShow;
  }
}