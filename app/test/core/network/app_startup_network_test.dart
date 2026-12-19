import 'dart:async';

import 'package:app/core/network/network_service.dart';
import 'package:app/core/legal/legal_consent_provider.dart';
import 'package:app/core/legal/legal_consent_state.dart';
import 'package:app/core/network/network_status_provider.dart';
import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/widgets/global_offline_banner.dart';
import 'package:app/core/widgets/offline_splash_screen.dart';
import 'package:app/core/widgets/splash_gate.dart';
import 'package:app/features/auth/data/auth_repository.dart';
import 'package:app/features/auth/presentation/welcome_screen.dart';
import 'package:app/features/game/application/match_history_provider.dart';
import 'package:app/features/game/domain/history/match_history_entry.dart';
import 'package:app/features/game/domain/history/match_history_repository.dart';
import 'package:app/features/game/presentation/match_screen.dart';
import 'package:app/features/leaderboard/application/leaderboard_providers.dart';
import 'package:app/features/leaderboard/data/leaderboard_api_client.dart';
import 'package:app/features/leaderboard/domain/models/leaderboard_models.dart';
import 'package:app/features/profile/application/profile_notifier.dart';
import 'package:app/features/store/data/store_api_client.dart';
import 'package:app/features/store/domain/models/store_item.dart';
import 'package:app/main.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class ControllableNetworkService implements NetworkService {
  bool hasPhysical;
  bool isReachable;
  final StreamController<bool> _controller = StreamController<bool>.broadcast();

  ControllableNetworkService({
    this.hasPhysical = false,
    this.isReachable = false,
  });

  @override
  Future<bool> checkPhysicalConnection() async => hasPhysical;

  @override
  Stream<bool> get onPhysicalConnectionChanged => _controller.stream;

  void emitPhysicalConnection(bool value) {
    hasPhysical = value;
    _controller.add(value);
  }

  @override
  Future<bool> probeServerHealth() async => isReachable;

  void dispose() {
    _controller.close();
  }
}

class FakeMatchHistoryRepository implements MatchHistoryRepository {
  @override
  Future<void> add(MatchHistoryEntry entry) async {}

  @override
  Future<void> clear() async {}

  @override
  Future<List<MatchHistoryEntry>> loadRecent() async => [];
}

class FakeProfileNotifier extends ProfileNotifier {
  int syncCallCount = 0;

  @override
  ProfileState build() {
    return const ProfileState(
      nickname: 'TestPlayer',
      coins: 100,
      isLoaded: true,
    );
  }

  @override
  Future<bool> syncWithServer({bool force = false}) async {
    syncCallCount++;
    return true;
  }
}

class FakeLeaderboardClient implements LeaderboardApiClient {
  @override
  Future<LeaderboardData> fetchLeaderboard() async {
    return const LeaderboardData(
      weekKey: '2026-W42',
      endsAt: 1792357200000,
      top: [],
    );
  }
}

class FakeAuthRepository implements AuthRepository {
  @override
  bool get isAuthenticated => true;
  @override
  bool get isGoogleLinked => false;
  @override
  String? get linkedEmail => null;
  @override
  User? get currentUser => null;
  @override
  Stream<User?> authStateChanges() => const Stream.empty();
  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async => 'token';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('App Startup & Lifecycle Network Tests', () {
    late ControllableNetworkService netService;
    late FakeProfileNotifier fakeProfile;

    setUp(() {
      netService = ControllableNetworkService(hasPhysical: false, isReachable: false);
      fakeProfile = FakeProfileNotifier();
    });

    tearDown(() {
      netService.dispose();
    });

    testWidgets('1. AÃƒÂ§Ã„Â±lÃ„Â±Ã…Å¸ta internet yoksa OfflineSplashScreen gÃƒÂ¶sterilir; baÃ„Å¸lantÃ„Â± gelince otomatik devam eder', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
            authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
            networkServiceProvider.overrideWithValue(netService),
            matchHistoryRepositoryProvider.overrideWithValue(FakeMatchHistoryRepository()),
            profileProvider.overrideWith(() => fakeProfile),
            leaderboardApiClientProvider.overrideWithValue(FakeLeaderboardClient()),
          ],
          child: const KelimeVSApp(),
        ),
      );
      await tester.pumpAndSettle();

      // AÃƒÂ§Ã„Â±lÃ„Â±Ã…Å¸ta tam ekran OfflineSplashScreen olmalÃ„Â±
      expect(find.byType(OfflineSplashScreen), findsOneWidget);
      expect(find.text(AppStrings.noInternetTitle), findsOneWidget);
      expect(find.text(AppStrings.quickMatch), findsNothing);

      // BaÃ„Å¸lantÃ„Â± geldi
      netService.hasPhysical = true;
      netService.isReachable = true;
      netService.emitPhysicalConnection(true);

      await tester.pumpAndSettle();

      // OfflineSplashScreen kapanmalÃ„Â± ve ana ekran gelmeli
      expect(find.byType(OfflineSplashScreen), findsNothing);
      expect(find.text(AppStrings.quickMatch), findsOneWidget);
      // Profil senkronu tetiklenmiÃ…Å¸ olmalÃ„Â±
      expect(fakeProfile.syncCallCount, greaterThanOrEqualTo(1));
    });

    testWidgets('2. MenÃƒÂ¼lerdeyken baÃ„Å¸lantÃ„Â± kopunca (2 sn sonra) GlobalOfflineBanner iÃƒÂ§eriÃ„Å¸i aÃ…Å¸aÃ„Å¸Ã„Â± iter', (tester) async {
      netService.hasPhysical = true;
      netService.isReachable = true;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
            authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
            networkServiceProvider.overrideWithValue(netService),
            matchHistoryRepositoryProvider.overrideWithValue(FakeMatchHistoryRepository()),
            profileProvider.overrideWith(() => fakeProfile),
            leaderboardApiClientProvider.overrideWithValue(FakeLeaderboardClient()),
          ],
          child: const KelimeVSApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.quickMatch), findsOneWidget);
      expect(find.byType(GlobalOfflineBanner), findsNothing);

      // BaÃ„Å¸lantÃ„Â± koptu
      netService.hasPhysical = false;
      netService.isReachable = false;
      netService.emitPhysicalConnection(false);

      // 2 saniyelik debounce sÃƒÂ¼resini ilerlet
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(GlobalOfflineBanner), findsNothing);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      // Global Ã…Å¸erit gÃƒÂ¶rÃƒÂ¼nmeli
      expect(find.byType(GlobalOfflineBanner), findsOneWidget);
      expect(find.text(AppStrings.noInternetBanner), findsOneWidget);

      // BaÃ„Å¸lantÃ„Â± geri geldiÃ„Å¸inde kendiliÃ„Å¸inden kaybolmalÃ„Â±
      netService.hasPhysical = true;
      netService.isReachable = true;
      netService.emitPhysicalConnection(true);

      await tester.pumpAndSettle();
      expect(find.byType(GlobalOfflineBanner), findsNothing);
    });

    testWidgets('3. MaÃƒÂ§ ekranÃ„Â±nda (MatchScreen) global Ã…Å¸erit bastÃ„Â±rÃ„Â±lÃ„Â±r', (tester) async {
      netService.hasPhysical = true;
      netService.isReachable = true;

      late WidgetRef savedRef;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
            authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
            networkServiceProvider.overrideWithValue(netService),
            matchHistoryRepositoryProvider.overrideWithValue(FakeMatchHistoryRepository()),
            profileProvider.overrideWith(() => fakeProfile),
            leaderboardApiClientProvider.overrideWithValue(FakeLeaderboardClient()),
          ],
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) {
                savedRef = ref;
                return const Scaffold(body: MatchScreen());
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // MaÃƒÂ§ ekranÃ„Â± aÃƒÂ§Ã„Â±lÃ„Â±nca suppression true olmalÃ„Â±
      expect(savedRef.read(isOfflineBannerSuppressedProvider), true);
    });

    testWidgets(
      '4. OfflineSplashScreen Tekrar Dene basÃ„Â±ldÃ„Â±Ã„Å¸Ã„Â±nda checking sÃ„Â±rasÃ„Â±nda ekranda kalÃ„Â±r, online olunca kalkar',
      (tester) async {
        final completer = Completer<bool>();
        final delayedNet = _DelayedProbeNetworkService(
          hasPhysical: false,
          probeFuture: () => completer.future,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
              authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
              networkServiceProvider.overrideWithValue(delayedNet),
              matchHistoryRepositoryProvider
                  .overrideWithValue(FakeMatchHistoryRepository()),
              profileProvider.overrideWith(() => fakeProfile),
              leaderboardApiClientProvider
                  .overrideWithValue(FakeLeaderboardClient()),
            ],
            child: const KelimeVSApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(OfflineSplashScreen), findsOneWidget);

        // Tekrar Dene basÃ„Â±lÃ„Â±r -> fiziksel aÃ„Å¸ var, probe bekliyor (checking)
        delayedNet.hasPhysical = true;
        await tester.tap(find.byKey(const Key('offline_splash_retry_button')));
        await tester.pump();

        // checking sÃ„Â±rasÃ„Â±nda splash hÃƒÂ¢lÃƒÂ¢ ekranda kalmalÃ„Â± (sÃ„Â±ÃƒÂ§rama yok)
        expect(find.byType(OfflineSplashScreen), findsOneWidget);

        // Sunucu yanÃ„Â±t verir (online) -> splash kalkar
        completer.complete(true);
        await tester.pumpAndSettle();
        expect(find.byType(OfflineSplashScreen), findsNothing);
        expect(find.text(AppStrings.quickMatch), findsOneWidget);
      },
    );

    testWidgets(
      '5. Ã„Â°nternet varken aÃƒÂ§Ã„Â±lÃ„Â±Ã…Å¸ta (checking -> online) OfflineSplashScreen hiÃƒÂ§ render edilmez',
      (tester) async {
        final completer = Completer<bool>();
        final delayedNet = _DelayedProbeNetworkService(
          hasPhysical: true,
          probeFuture: () => completer.future,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
              authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
              networkServiceProvider.overrideWithValue(delayedNet),
              matchHistoryRepositoryProvider
                  .overrideWithValue(FakeMatchHistoryRepository()),
              profileProvider.overrideWith(() => fakeProfile),
              leaderboardApiClientProvider
                  .overrideWithValue(FakeLeaderboardClient()),
            ],
            child: const KelimeVSApp(),
          ),
        );

        // Ã„Â°lk frame (checking) sÃ„Â±rasÃ„Â±nda splash render edilmemeli
        await tester.pump();
        expect(find.byType(OfflineSplashScreen), findsNothing);

        // Probe tamamlanÃ„Â±r (online) -> yine splash gÃƒÂ¶rÃƒÂ¼nmez
        completer.complete(true);
        await tester.pumpAndSettle();
        expect(find.byType(OfflineSplashScreen), findsNothing);
        expect(find.text(AppStrings.quickMatch), findsOneWidget);
      },
    );

    testWidgets(
      '6. Çevrimdışı soğuk açılışta GlobalOfflineBanner hiç görünmez; SplashGate sonrası doğrudan OfflineSplashScreen gelir',
      (tester) async {
        SplashConfig.resetForTest(hasShown: false);
        addTearDown(() => SplashConfig.resetForTest(hasShown: false));

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
              authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
              networkServiceProvider.overrideWithValue(netService),
              matchHistoryRepositoryProvider
                  .overrideWithValue(FakeMatchHistoryRepository()),
              profileProvider.overrideWith(() => fakeProfile),
              leaderboardApiClientProvider
                  .overrideWithValue(FakeLeaderboardClient()),
            ],
            child: const KelimeVSApp(),
          ),
        );

        // İlk karede SplashGate görünür, GlobalOfflineBanner görünmez
        await tester.pump();
        expect(find.byType(SplashGate), findsOneWidget);
        expect(find.byType(GlobalOfflineBanner), findsNothing);
        expect(find.byType(WelcomeScreen), findsNothing);

        // Splash minimum süresi içinde (600 ms) hâlâ banner yok
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.byType(GlobalOfflineBanner), findsNothing);

        // Splash minimum + fade süresi tamamlanınca doğrudan OfflineSplashScreen görünür
        await tester.pump(SplashConfig.minSplashDuration);
        await tester.pump(SplashConfig.fadeDuration);
        await tester.pumpAndSettle();

        expect(find.byType(GlobalOfflineBanner), findsNothing);
        expect(find.byType(WelcomeScreen), findsNothing);
        expect(find.byType(OfflineSplashScreen), findsOneWidget);
      },
    );

    testWidgets(
      '7. Bağlantı geri geldiğinde mağaza verisi boşsa otomatik yenilenir, veri varsa yenilenmez',
      (tester) async {
        netService.hasPhysical = true;
        netService.isReachable = true;

        final storeClient = _TrackingStoreApiClient(returnNull: true);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
              authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
              networkServiceProvider.overrideWithValue(netService),
              matchHistoryRepositoryProvider
                  .overrideWithValue(FakeMatchHistoryRepository()),
              profileProvider.overrideWith(() => fakeProfile),
              leaderboardApiClientProvider
                  .overrideWithValue(FakeLeaderboardClient()),
              storeApiClientProvider.overrideWithValue(storeClient),
            ],
            child: const KelimeVSApp(),
          ),
        );
        await tester.pumpAndSettle();

        final initialCalls = storeClient.getStoreCallCount;
        expect(initialCalls, greaterThanOrEqualTo(1));

        // Bağlantı kopar
        netService.hasPhysical = false;
        netService.isReachable = false;
        netService.emitPhysicalConnection(false);
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();

        // Bağlantı geri gelir ve bu kez veri gelir
        storeClient.returnNull = false;
        netService.hasPhysical = true;
        netService.isReachable = true;
        netService.emitPhysicalConnection(true);
        await tester.pumpAndSettle();

        final callsAfterFirstRestore = storeClient.getStoreCallCount;
        expect(callsAfterFirstRestore, equals(initialCalls + 1));

        // Veri artık dolu iken tekrar kopup gelirse gereksiz yenileme yapılmaz
        netService.hasPhysical = false;
        netService.isReachable = false;
        netService.emitPhysicalConnection(false);
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();

        netService.hasPhysical = true;
        netService.isReachable = true;
        netService.emitPhysicalConnection(true);
        await tester.pumpAndSettle();

        expect(storeClient.getStoreCallCount, equals(callsAfterFirstRestore));
      },
    );
  });
}

class _TrackingStoreApiClient implements StoreApiClient {
  bool returnNull;
  int getStoreCallCount = 0;

  _TrackingStoreApiClient({this.returnNull = false});

  @override
  Future<StoreState?> getStore() async {
    getStoreCallCount++;
    if (returnNull) return null;
    return StoreState(
      coins: 100,
      equippedFrame: 'classic',
      items: [
        StoreItem.fromJson({
          'id': 'classic',
          'name': 'Klasik',
          'cost': 0,
          'isOwned': true,
          'isEquipped': true,
        }),
      ],
    );
  }

  @override
  Future<StorePurchaseResult> purchaseItem(String itemId) async =>
      const StorePurchaseNetworkError('error');

  @override
  Future<StoreEquipResult> equipFrame(String frameId) async =>
      StoreEquipSuccess(frameId);

  @override
  Future<StorePurchaseEnergyResult> purchaseEnergy(String pack) async =>
      const StorePurchaseEnergyNetworkError('error');
}

class _DelayedProbeNetworkService extends ControllableNetworkService {
  final Future<bool> Function() probeFuture;

  _DelayedProbeNetworkService({
    required super.hasPhysical,
    required this.probeFuture,
  });

  @override
  Future<bool> probeServerHealth() => probeFuture();
}

