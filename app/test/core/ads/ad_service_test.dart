import 'package:app/core/ads/ad_providers.dart';
import 'package:app/core/ads/ad_service.dart';
import 'package:app/core/config/ad_config.dart';
import 'package:app/core/legal/legal_consent_provider.dart';
import 'package:app/core/legal/legal_consent_state.dart';
import 'package:app/core/network/network_status_provider.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

class _OnlineNetworkNotifier extends NetworkStatusNotifier {
  @override
  NetworkState build() => const NetworkState(status: NetworkStatus.online);
}

class _TestAdConsentNotifier extends AdConsentNotifier {
  final AdConsentState _state;
  _TestAdConsentNotifier(this._state) : super(isAdsEnabledOverride: () => true);

  @override
  AdConsentState build() => _state;
}

void main() {
  group('AdService & AdConsentNotifier', () {
    test('kill-switch kapalıyken AdConsentNotifier initialize çağırmaz', () async {
      final fakeService = FakeAdService();
      final container = ProviderContainer(
        overrides: [
          adServiceProvider.overrideWithValue(fakeService),
          adConsentProvider.overrideWith(
            () => AdConsentNotifier(isAdsEnabledOverride: () => false),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(adConsentProvider.notifier).initialize();
      await container.read(adConsentProvider.notifier).showPrivacyOptionsForm();

      expect(fakeService.initializeCallCount, 0);
      expect(fakeService.showPrivacyOptionsCallCount, 0);
      expect(container.read(adConsentProvider).isSdkInitialized, isFalse);
    });

    test('reklamlar etkinken AdConsentNotifier tek sefer başlatır', () async {
      final fakeService = FakeAdService(
        initialConsentState: const AdConsentState(
          isConsentChecked: true,
          canRequestAds: true,
          isSdkInitialized: true,
          privacyOptionsStatus: AdConsentPrivacyStatus.required,
        ),
      );
      final container = ProviderContainer(
        overrides: [
          adServiceProvider.overrideWithValue(fakeService),
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(),
            ),
          ),
          adConsentProvider.overrideWith(
            () => AdConsentNotifier(isAdsEnabledOverride: () => true),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(adConsentProvider.notifier).initialize();
      await container.read(adConsentProvider.notifier).initialize();

      expect(fakeService.initializeCallCount, 1);
      final state = container.read(adConsentProvider);
      expect(state.isConsentChecked, isTrue);
      expect(state.canRequestAds, isTrue);
      expect(state.isSdkInitialized, isTrue);
      expect(state.privacyOptionsStatus, AdConsentPrivacyStatus.required);
    });

    test('GoogleMobileAdsService UMP sırasını ve RequestConfiguration değerlerini uygular', () async {
      final callOrder = <String>[];
      RequestConfiguration? capturedConfig;

      final service = GoogleMobileAdsService(
        isAdsEnabled: () => true,
        updateRequestConfig: (config) async {
          callOrder.add('updateRequestConfig');
          capturedConfig = config;
        },
        requestConsentInfoUpdate: (params) async {
          callOrder.add('requestConsentInfoUpdate');
        },
        loadAndShowConsentFormIfRequired: () async {
          callOrder.add('loadAndShowConsentFormIfRequired');
        },
        canRequestAds: () async {
          callOrder.add('canRequestAds');
          return true;
        },
        getPrivacyOptionsStatus: () async {
          callOrder.add('getPrivacyOptionsStatus');
          return PrivacyOptionsRequirementStatus.required;
        },
        initializeMobileAds: () async {
          callOrder.add('initializeMobileAds');
        },
      );

      final result = await service.initialize();

      expect(callOrder, [
        'updateRequestConfig',
        'requestConsentInfoUpdate',
        'loadAndShowConsentFormIfRequired',
        'canRequestAds',
        'getPrivacyOptionsStatus',
        'initializeMobileAds',
      ]);
      expect(capturedConfig?.maxAdContentRating, MaxAdContentRating.t);
      // ignore: deprecated_member_use
      expect(capturedConfig?.tagForChildDirectedTreatment, TagForChildDirectedTreatment.no);
      // ignore: deprecated_member_use
      expect(capturedConfig?.tagForUnderAgeOfConsent, TagForUnderAgeOfConsent.no);
      expect(result.isSdkInitialized, isTrue);
      expect(result.privacyOptionsStatus, AdConsentPrivacyStatus.required);
    });

    test('canRequestAds false ise MobileAds.initialize çağrılmaz', () async {
      var sdkInitCalled = false;
      final service = GoogleMobileAdsService(
        isAdsEnabled: () => true,
        updateRequestConfig: (_) async {},
        requestConsentInfoUpdate: (_) async {},
        loadAndShowConsentFormIfRequired: () async {},
        canRequestAds: () async => false,
        getPrivacyOptionsStatus: () async =>
            PrivacyOptionsRequirementStatus.notRequired,
        initializeMobileAds: () async {
          sdkInitCalled = true;
        },
      );

      final result = await service.initialize();

      expect(sdkInitCalled, isFalse);
      expect(result.isSdkInitialized, isFalse);
      expect(result.canRequestAds, isFalse);
      expect(result.privacyOptionsStatus, AdConsentPrivacyStatus.notRequired);
    });

    test('UMP hata verirse canRequestAds false ise SDK başlatılmaz, true ise önbellekten başlatılır', () async {
      var sdkInitCalledFalse = false;
      final serviceFalse = GoogleMobileAdsService(
        isAdsEnabled: () => true,
        updateRequestConfig: (_) async {},
        requestConsentInfoUpdate: (_) async => throw Exception('ump error'),
        loadAndShowConsentFormIfRequired: () async {},
        canRequestAds: () async => false,
        getPrivacyOptionsStatus: () async =>
            PrivacyOptionsRequirementStatus.unknown,
        initializeMobileAds: () async {
          sdkInitCalledFalse = true;
        },
      );

      final resultFalse = await serviceFalse.initialize();
      expect(sdkInitCalledFalse, isFalse);
      expect(resultFalse.isConsentChecked, isTrue);
      expect(resultFalse.canRequestAds, isFalse);
      expect(resultFalse.isSdkInitialized, isFalse);

      var sdkInitCalledCachedTrue = false;
      final serviceCachedTrue = GoogleMobileAdsService(
        isAdsEnabled: () => true,
        updateRequestConfig: (_) async {},
        requestConsentInfoUpdate: (_) async => throw Exception('ump error'),
        loadAndShowConsentFormIfRequired: () async {},
        canRequestAds: () async => true,
        getPrivacyOptionsStatus: () async =>
            PrivacyOptionsRequirementStatus.notRequired,
        initializeMobileAds: () async {
          sdkInitCalledCachedTrue = true;
        },
      );

      final resultCachedTrue = await serviceCachedTrue.initialize();
      expect(sdkInitCalledCachedTrue, isTrue);
      expect(resultCachedTrue.canRequestAds, isTrue);
      expect(resultCachedTrue.isSdkInitialized, isTrue);
    });

    test('canRequestAds false iken preloadIfReady hiçbir yükleme çağrısı yapmaz', () async {
      final fakeService = FakeAdService(
        initialRewardedStatus: AdRewardedLoadStatus.idle,
      );
      final container = ProviderContainer(
        overrides: [
          adServiceProvider.overrideWithValue(fakeService),
          networkStatusProvider.overrideWith(_OnlineNetworkNotifier.new),
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(),
            ),
          ),
          adConsentProvider.overrideWith(
            () => _TestAdConsentNotifier(
              const AdConsentState(
                isConsentChecked: true,
                canRequestAds: false,
                isSdkInitialized: false,
              ),
            ),
          ),
          adRewardControllerProvider.overrideWith(
            () => AdRewardController(isAdsEnabledOverride: () => true),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(adRewardControllerProvider.notifier).preloadIfReady();
      expect(fakeService.preloadRewardedCallCount, 0);
    });

    test('banner fail -> 15/30/60/120 sn retry yapar ve 4. denemede durur; başarı sayacı sıfırlar', () {
      fakeAsync((async) {
        var loadAttempts = 0;
        var shouldSucceed = false;

        final service = GoogleMobileAdsService(
          isAdsEnabled: () => true,
          isOnline: () => true,
          now: () => async.getClock(DateTime(2026, 1, 1)).now(),
          updateRequestConfig: (_) async {},
          requestConsentInfoUpdate: (_) async {},
          loadAndShowConsentFormIfRequired: () async {},
          canRequestAds: () async => true,
          getPrivacyOptionsStatus: () async =>
              PrivacyOptionsRequirementStatus.notRequired,
          initializeMobileAds: () async {},
          showPrivacyOptionsForm: () async {},
          resolveAdaptiveBannerSize: (_) async => AdSize.banner,
          bannerLoaderOverride: ({
            required adUnitId,
            required size,
            required request,
            required onLoaded,
            required onFailed,
          }) async {
            loadAttempts++;
            if (shouldSucceed) {
              onLoaded(null);
            } else {
              onFailed(3, 'com.google.android.gms.ads', 'No fill');
            }
          },
        );
        service.setAdPersonalizationPreference(
          AdPersonalizationPreference.nonPersonalized,
        );

        service.initialize();
        async.flushMicrotasks();

        // İlk deneme (fail) -> 15 sn sonra 1. retry planlanır
        service.loadBanner(adUnitId: AdConfig.testBannerAdUnitId, width: 360);
        async.flushMicrotasks();
        expect(loadAttempts, 1);

        // 14 sn'de henüz çalışmaz, 15 sn'de 1. retry
        async.elapse(const Duration(seconds: 14));
        expect(loadAttempts, 1);
        async.elapse(const Duration(seconds: 1));
        expect(loadAttempts, 2);

        // 30 sn'de 2. retry
        async.elapse(const Duration(seconds: 29));
        expect(loadAttempts, 2);
        async.elapse(const Duration(seconds: 1));
        expect(loadAttempts, 3);

        // 60 sn'de 3. retry
        async.elapse(const Duration(seconds: 60));
        expect(loadAttempts, 4);

        // 120 sn'de 4. retry
        async.elapse(const Duration(seconds: 120));
        expect(loadAttempts, 5);

        // Üst sınır (4 retry) doldu: daha fazla zaman geçse de yeni istek atılmaz
        async.elapse(const Duration(minutes: 10));
        expect(loadAttempts, 5);

        // Başarı sonrası sayaç sıfırlanır
        shouldSucceed = true;
        service.loadBanner(adUnitId: AdConfig.testBannerAdUnitId, width: 360);
        async.flushMicrotasks();
        expect(loadAttempts, 6);
        expect(service.isBannerLoadedListenable.value, isTrue);

        // Dispose + tekrar fail -> yeniden 15 sn ile başlamalı
        service.disposeBanner();
        async.flushMicrotasks();
        shouldSucceed = false;
        service.loadBanner(adUnitId: AdConfig.testBannerAdUnitId, width: 360);
        async.flushMicrotasks();
        expect(loadAttempts, 7);
        async.elapse(const Duration(seconds: 15));
        expect(loadAttempts, 8);
      });
    });

    test('retryBannerIfNeeded en az 15 sn aralık kuralını uygular', () {
      fakeAsync((async) {
        var loadAttempts = 0;
        final service = GoogleMobileAdsService(
          isAdsEnabled: () => true,
          isOnline: () => true,
          now: () => async.getClock(DateTime(2026, 1, 1)).now(),
          updateRequestConfig: (_) async {},
          requestConsentInfoUpdate: (_) async {},
          loadAndShowConsentFormIfRequired: () async {},
          canRequestAds: () async => true,
          getPrivacyOptionsStatus: () async =>
              PrivacyOptionsRequirementStatus.notRequired,
          initializeMobileAds: () async {},
          showPrivacyOptionsForm: () async {},
          resolveAdaptiveBannerSize: (_) async => AdSize.banner,
          bannerLoaderOverride: ({
            required adUnitId,
            required size,
            required request,
            required onLoaded,
            required onFailed,
          }) async {
            loadAttempts++;
            onFailed(2, 'ads', 'network');
          },
        );
        service.setAdPersonalizationPreference(
          AdPersonalizationPreference.personalized,
        );
        service.initialize();
        async.flushMicrotasks();

        service.retryBannerIfNeeded(
          adUnitId: AdConfig.testBannerAdUnitId,
          width: 360,
        );
        async.flushMicrotasks();
        expect(loadAttempts, 1);

        // 5 sn sonra tekrar çağrılırsa throttle nedeniyle atlanır
        async.elapse(const Duration(seconds: 5));
        service.retryBannerIfNeeded(
          adUnitId: AdConfig.testBannerAdUnitId,
          width: 360,
        );
        async.flushMicrotasks();
        expect(loadAttempts, 1);

        // Toplam 15 sn geçince tekrar çağrılabilir (10 sn daha = 15 sn)
        async.elapse(const Duration(seconds: 10));
        // 15. sn'de backoff timer'ı da tetiklenmiş olabilir; sayacı sıfırla ve tekrar doğrula
        final before = loadAttempts;
        async.elapse(const Duration(seconds: 1));
        service.retryBannerIfNeeded(
          adUnitId: AdConfig.testBannerAdUnitId,
          width: 360,
        );
        async.flushMicrotasks();
        expect(loadAttempts, before + 1);
      });
    });

    test('adaptif banner boyutu null dönerse AdSize.banner yedeğiyle yükleme yapılır', () async {
      AdSize? capturedSize;
      final service = GoogleMobileAdsService(
        isAdsEnabled: () => true,
        isOnline: () => true,
        updateRequestConfig: (_) async {},
        requestConsentInfoUpdate: (_) async {},
        loadAndShowConsentFormIfRequired: () async {},
        canRequestAds: () async => true,
        getPrivacyOptionsStatus: () async =>
            PrivacyOptionsRequirementStatus.notRequired,
        initializeMobileAds: () async {},
        showPrivacyOptionsForm: () async {},
        resolveAdaptiveBannerSize: (_) async => null,
        bannerLoaderOverride: ({
          required adUnitId,
          required size,
          required request,
          required onLoaded,
          required onFailed,
        }) async {
          capturedSize = size;
          onLoaded(null);
        },
      );
      service.setAdPersonalizationPreference(
        AdPersonalizationPreference.nonPersonalized,
      );
      await service.initialize();
      await service.loadBanner(
        adUnitId: AdConfig.testBannerAdUnitId,
        width: 360,
      );

      expect(capturedSize, AdSize.banner);
      expect(service.isBannerLoadedListenable.value, isTrue);
    });

    test('UMP ilk denemede canRequestAds=false dönerse 20 ve 60 sn sonra en fazla 2 kez yeniden dener', () {
      fakeAsync((async) {
        final fakeService = FakeAdService(
          initialConsentState: const AdConsentState(
            isConsentChecked: true,
            canRequestAds: false,
            isSdkInitialized: false,
            privacyOptionsStatus: AdConsentPrivacyStatus.unknown,
          ),
        );
        final container = ProviderContainer(
          overrides: [
            networkStatusProvider.overrideWith(_OnlineNetworkNotifier.new),
            adServiceProvider.overrideWithValue(fakeService),
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
            adConsentProvider.overrideWith(
              () => AdConsentNotifier(
                isAdsEnabledOverride: () => true,
                now: () => async.getClock(DateTime(2026, 1, 1)).now(),
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        container.read(adConsentProvider.notifier).initialize();
        async.flushMicrotasks();
        expect(fakeService.initializeCallCount, 1);

        // 19 sn: henüz 2. çağrı yok
        async.elapse(const Duration(seconds: 19));
        expect(fakeService.initializeCallCount, 1);

        // 20 sn: 1. otomatik UMP retry
        async.elapse(const Duration(seconds: 1));
        expect(fakeService.initializeCallCount, 2);

        // 59 sn: henüz 3. çağrı yok
        async.elapse(const Duration(seconds: 59));
        expect(fakeService.initializeCallCount, 2);

        // 60 sn: 2. otomatik UMP retry
        async.elapse(const Duration(seconds: 1));
        expect(fakeService.initializeCallCount, 3);

        // En fazla 2 otomatik deneme -> daha fazla zaman geçse de sessizce durur
        async.elapse(const Duration(minutes: 10));
        expect(fakeService.initializeCallCount, 3);
      });
    });
  });
}
