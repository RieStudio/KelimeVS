import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app/core/ads/ad_providers.dart';
import 'package:app/core/ads/ad_rewards_api_client.dart';
import 'package:app/core/ads/ad_rewards_state.dart';
import 'package:app/core/ads/ad_service.dart';
import 'package:app/core/legal/legal_consent_provider.dart';
import 'package:app/core/legal/legal_consent_state.dart';
import 'package:app/core/ads/pending_ad_claim_store.dart';
import 'package:app/core/network/network_status_provider.dart';
import 'package:app/core/rewards/reward_flight_overlay.dart';
import 'package:app/core/rewards/reward_target_registry.dart';
import 'package:app/core/widgets/coin_pill.dart';
import 'package:app/features/game/application/match_providers.dart';
import 'package:app/features/game/application/match_session.dart';
import 'package:app/features/game/application/match_ui_state.dart';
import 'package:app/features/game/domain/energy_breakdown.dart';
import 'package:app/features/game/domain/history/match_history_entry.dart';
import 'package:app/features/game/domain/match/match_config.dart';
import 'package:app/features/game/domain/match/match_state.dart';
import 'package:app/features/game/domain/models.dart';
import 'package:app/features/game/domain/reward_breakdown.dart';
import 'package:app/features/game/presentation/match_end_view.dart';
import 'package:app/features/home/presentation/home_screen.dart';
import 'package:app/features/profile/application/profile_notifier.dart';
import 'package:app/features/profile/application/public_profile_provider.dart';
import 'package:app/features/profile/data/profile_repository.dart';
import 'package:app/features/profile/domain/energy_state.dart';
import 'package:app/features/store/application/store_notifier.dart';
import 'package:app/features/store/domain/models/store_item.dart';

class _TestSessionModeNotifier extends ActiveMatchSessionModeNotifier {
  final MatchSessionMode _mode;
  _TestSessionModeNotifier(this._mode);
  @override
  MatchSessionMode build() => _mode;
}

class _TestProfileNotifier extends ProfileNotifier {
  final ProfileState _initial;
  _TestProfileNotifier(this._initial);
  @override
  ProfileState build() => _initial;
  @override
  Future<bool> syncWithServer({bool force = false}) async => true;
}

class _TestNetworkStatusNotifier extends NetworkStatusNotifier {
  final NetworkStatus _initial;
  _TestNetworkStatusNotifier(this._initial);
  @override
  NetworkState build() => NetworkState(status: _initial);
}

class _FakeReadyAdService implements AdService {
  final ValueNotifier<bool> _bannerLoaded = ValueNotifier(false);
  final ValueNotifier<bool> _inMatchBannerLoaded = ValueNotifier(false);
  final ValueNotifier<AdRewardedLoadStatus> _status =
      ValueNotifier<AdRewardedLoadStatus>(AdRewardedLoadStatus.ready);
  bool rewardEarned = true;

  @override
  ValueListenable<bool> get isBannerLoadedListenable => _bannerLoaded;

  @override
  ValueListenable<bool> get isInMatchBannerLoadedListenable =>
      _inMatchBannerLoaded;

  @override
  ValueListenable<AdRewardedLoadStatus> get rewardedStatusListenable => _status;

  @override
  bool get isBannerLoading => false;

  @override
  bool get isInMatchBannerLoading => false;

  @override
  bool get isInMatchBannerReady => _inMatchBannerLoaded.value;

  @override
  Future<void> retryBannerIfNeeded({
    required String adUnitId,
    int? width,
  }) async {}

  AdPersonalizationPreference _adPreference =
      AdPersonalizationPreference.personalized;

  @override
  AdPersonalizationPreference get adPersonalizationPreference => _adPreference;

  @override
  void setAdPersonalizationPreference(AdPersonalizationPreference preference) {
    _adPreference = preference;
  }

  @override
  Future<void> resetCachedAds() async {}

  @override
  Future<AdConsentState> initialize() async => const AdConsentState(
        isConsentChecked: true,
        canRequestAds: true,
        isSdkInitialized: true,
      );

  @override
  Future<AdConsentPrivacyStatus> showPrivacyOptionsForm() async =>
      AdConsentPrivacyStatus.notRequired;

  @override
  Future<void> loadBanner({required String adUnitId, required int width}) async {}

  @override
  Widget? buildBannerWidget() => null;

  @override
  Future<void> disposeBanner() async {}

  @override
  Future<void> loadInMatchBanner({required String adUnitId}) async {}

  @override
  Widget? buildInMatchBannerWidget() => null;

  @override
  Future<void> disposeInMatchBanner() async {}

  @override
  Future<void> preloadRewarded({required String adUnitId}) async {
    _status.value = AdRewardedLoadStatus.ready;
  }

  @override
  Future<bool> showRewarded({
    String? userId,
    String? customData,
  }) async {
    return rewardEarned;
  }

  void dispose() {
    _bannerLoaded.dispose();
    _inMatchBannerLoaded.dispose();
    _status.dispose();
  }
}

class _InMemoryPendingStore implements PendingAdClaimStore {
  PendingAdClaim? _saved;
  @override
  Future<void> clear() async => _saved = null;
  @override
  Future<PendingAdClaim?> load() async => _saved;
  @override
  Future<void> save(PendingAdClaim claim) async => _saved = claim;
}

class _FakeStoreNotifier extends StoreNotifier {
  @override
  StoreState build() => const StoreState();
  @override
  Future<void> refresh() async {}
}

class _FakeWinDoubleApiClient implements AdRewardsApiClient {
  final AdRewardClaimResult claimResult;
  _FakeWinDoubleApiClient(this.claimResult);

  @override
  Future<AdStartSessionResult> startSession({
    required AdPlacement placement,
    String? matchId,
    AdRewardKind? rewardKind,
  }) async {
    return AdStartSessionSuccess(
      token: 'tok_win_double_1',
      placement: placement,
      expiresAtMs: DateTime.now().millisecondsSinceEpoch + 60000,
    );
  }

  @override
  Future<AdRewardClaimResult> claimWithToken({
    required String token,
    AdRewardKind? rewardKind,
  }) async {
    return claimResult;
  }

  @override
  Future<AdRewardClaimResult> claimReward({
    required String type,
    required String claimId,
  }) async {
    return claimResult;
  }
}

AdRewardsInfo _fullPlacementAdRewards({int winDoubleRem = 4}) {
  return AdRewardsInfo(
    enabled: true,
    energy: const AdRewardQuota(remaining: 5, cap: 5),
    coins: const AdRewardQuota(remaining: 3, cap: 3),
    energyAmount: 1,
    coinsAmount: 25,
    totalRemaining: 10,
    totalCap: 10,
    placements: {
      AdPlacement.wallEnergy: const AdRewardQuota(remaining: 5, cap: 5),
      AdPlacement.storeCoins: const AdRewardQuota(remaining: 3, cap: 3),
      AdPlacement.winDouble: AdRewardQuota(remaining: winDoubleRem, cap: 4),
      AdPlacement.lossBreath: const AdRewardQuota(remaining: 2, cap: 2),
    },
    amounts: const AdRewardAmounts(
      wallEnergy: 1,
      storeCoins: 25,
      winDoubleMaxCoins: 24,
      lossBreathCoins: 18,
      lossBreathEnergy: 1,
    ),
  );
}

const _testQuestion = Question(
  id: 'q1',
  categoryId: 'c1',
  text: 'Test soru',
  answers: [],
);

MatchState _buildMatchState({required bool isWinner}) {
  return MatchState(
    config: const MatchConfig(),
    playerIds: const ['me', 'bot'],
    scores: isWinner ? const {'me': 2, 'bot': 1} : const {'me': 1, 'bot': 2},
    decisiveRounds: 3,
    totalRoundsPlayed: 3,
    phase: MatchPhase.matchFinished,
    currentQuestion: _testQuestion,
    usedAnswerIds: const {},
    turnPlayerId: null,
    deadlineMs: 0,
    remainingNearMisses: const {'me': 0, 'bot': 0},
    usedQuestionIds: const {},
    currentRoundAttempts: const [],
    roundHistory: const [],
    winnerId: isWinner ? 'me' : 'bot',
  );
}

MatchHistoryEntry _historyEntry({
  String matchId = 'm1',
  bool isWin = true,
  bool isFriendly = false,
}) {
  return MatchHistoryEntry(
    id: matchId,
    matchId: matchId,
    opponentName: 'Rakip',
    opponentUid: 'opp_1',
    finishedAtMs: 1700000000000,
    myScore: isWin ? 2 : 1,
    opponentScore: isWin ? 1 : 2,
    result: isWin ? MatchResult.win : MatchResult.lose,
    endType: MatchEndType.normal,
    isFriendly: isFriendly,
    roundRecords: const [],
  );
}

Widget _buildHarness({
  required MatchUiState uiState,
  required ProfileState profileState,
  MatchSessionMode mode = MatchSessionMode.online,
  bool disableAnimations = false,
  Size size = const Size(400, 800),
  TextScaler textScaler = TextScaler.noScaling,
  List<dynamic> extraOverrides = const [],
  void Function(ProviderContainer)? onContainer,
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
      activeMatchSessionModeProvider.overrideWith(
        () => _TestSessionModeNotifier(mode),
      ),
      activeMatchUiStateProvider.overrideWithValue(uiState),
      profileProvider.overrideWith(() => _TestProfileNotifier(profileState)),
      profileRepositoryProvider.overrideWithValue(
        const LocalProfileRepository(),
      ),
      networkStatusProvider.overrideWith(
        () => _TestNetworkStatusNotifier(NetworkStatus.online),
      ),
      ...extraOverrides.cast(),
    ],
    child: MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          disableAnimations: disableAnimations,
          textScaler: textScaler,
        ),
        child: Consumer(
          builder: (context, ref, _) {
            onContainer?.call(ProviderScope.containerOf(context));
            return const Scaffold(body: MatchEndView());
          },
        ),
      ),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('MatchEndView CoinPill position & layout', () {
    testWidgets('1. MatchEndView CoinPill aligns to top-right edge matching HomeScreen padding & vertical center', (tester) async {
      const testSize = Size(400, 800);
      await tester.binding.setSurfaceSize(testSize);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final profileState = ProfileState(
        isLoaded: true,
        nickname: 'Deniz',
        coins: 120,
        energy: const EnergyState(enabled: true, current: 5, max: 6),
      );

      // 1. Measure HomeScreen CoinPill & settings button rects
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
            profileProvider.overrideWith(() => _TestProfileNotifier(profileState)),
            networkStatusProvider.overrideWith(
              () => _TestNetworkStatusNotifier(NetworkStatus.online),
            ),
            currentUserIdProvider.overrideWithValue('u1'),
          ],
          child: const MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(size: testSize),
              child: HomeScreen(),
            ),
          ),
        ),
      );
      await tester.pump();
      final homePillRect = tester.getRect(find.byType(CoinPill));
      final homeSettingsRect = tester.getRect(
        find.byKey(const Key('settings_button')),
      );

      // 2. Measure MatchEndView CoinPill rect (same profile, 0 reward)
      final uiState = MatchUiState(
        matchState: _buildMatchState(isWinner: true),
        myPlayerId: 'me',
        coinsAwarded: 0,
      );
      await tester.pumpWidget(
        _buildHarness(
          uiState: uiState,
          profileState: profileState,
          size: testSize,
          disableAnimations: true,
        ),
      );
      await tester.pump();
      final matchEndPillRect = tester.getRect(
        find.byKey(const Key('match_end_coin_pill')),
      );

      expect(matchEndPillRect.top, closeTo(homePillRect.top, 0.5));
      expect(matchEndPillRect.center.dy, closeTo(homePillRect.center.dy, 0.5));
      // Sağ üst kenara (HomeScreen ayarlar butonunun sağ kenarına) hizalı
      expect(matchEndPillRect.right, closeTo(homeSettingsRect.right, 0.5));
      expect(matchEndPillRect.right, greaterThan(homePillRect.right));
    });

    testWidgets('2. 360 dp + 1.5x text scale + energy overflow (8/6) renders without overflow', (tester) async {
      const testSize = Size(360, 640);
      await tester.binding.setSurfaceSize(testSize);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final uiState = MatchUiState(
        matchState: _buildMatchState(isWinner: true),
        myPlayerId: 'me',
        coinsAwarded: 24,
        rewardBreakdown: const RewardBreakdown(
          base: 24,
          firstWin: 0,
          streak: 0,
          comeback: 0,
          tempoPercent: 100,
          matchIndexToday: 2,
        ),
        energyBreakdown: const EnergyBreakdown(winRefund: 1, breath: 0, winsToday: 1),
        lastSavedMatch: _historyEntry(),
      );
      final profileState = ProfileState(
        isLoaded: true,
        coins: 9999,
        energy: const EnergyState(enabled: true, current: 8, max: 6),
      );

      await tester.pumpWidget(
        _buildHarness(
          uiState: uiState,
          profileState: profileState,
          size: testSize,
          textScaler: const TextScaler.linear(1.5),
          disableAnimations: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('match_end_coin_pill')), findsOneWidget);
      expect(find.text('9999'), findsOneWidget);
      expect(find.text('8/6'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('MatchEndView flight animations (win, loss, zero, ranked/solo)', () {
    testWidgets('3. Win: shows old value during delay, flies coins + energy separately, increments & pulses to final value', (tester) async {
      late ProviderContainer container;
      final uiState = MatchUiState(
        matchState: _buildMatchState(isWinner: true),
        myPlayerId: 'me',
        coinsAwarded: 30,
        energyBreakdown: const EnergyBreakdown(winRefund: 1, breath: 0, winsToday: 1),
        lastSavedMatch: _historyEntry(isWin: true),
      );
      final profileState = ProfileState(
        isLoaded: true,
        coins: 130,
        energy: const EnergyState(enabled: true, current: 6, max: 6),
      );

      await tester.pumpWidget(
        _buildHarness(
          uiState: uiState,
          profileState: profileState,
          mode: MatchSessionMode.online,
          onContainer: (c) => container = c,
        ),
      );

      // Frame 1 (and after post-frame callback): pill shows OLD values 100 and 5
      await tester.pump();
      expect(find.byKey(const Key('match_end_coin_pill')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('100'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('5'),
        ),
        findsOneWidget,
      );
      expect(container.read(pendingVisualRewardProvider).coins, 30);
      expect(container.read(pendingVisualRewardProvider).energy, 1);

      // During 480ms delay (t=250ms): no flying particles yet, still old value
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        find.byKey(const Key('reward_flight_coin_particle_0')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('reward_flight_energy_particle')),
        findsNothing,
      );

      // Mid-flight (t=700ms -> ~220ms into flight): coin + energy particles flying
      await tester.pump(const Duration(milliseconds: 450));
      expect(
        find.byKey(const Key('reward_flight_energy_particle')),
        findsOneWidget,
      );

      // Complete flight
      await tester.pumpAndSettle();

      final finalPending = container.read(pendingVisualRewardProvider);
      expect(finalPending.hasPending, isFalse);
      expect(finalPending.coinPulseSeq, greaterThanOrEqualTo(3));
      expect(finalPending.energyPulseSeq, 1);
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('130'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('6'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('4. Loss (+12 coins + 3rd consecutive loss breath +1 energy): flies identically', (tester) async {
      late ProviderContainer container;
      final uiState = MatchUiState(
        matchState: _buildMatchState(isWinner: false),
        myPlayerId: 'me',
        coinsAwarded: 12,
        energyBreakdown: const EnergyBreakdown(winRefund: 0, breath: 1, winsToday: 0),
        lastSavedMatch: _historyEntry(isWin: false),
      );
      final profileState = ProfileState(
        isLoaded: true,
        coins: 112,
        energy: const EnergyState(enabled: true, current: 5, max: 6),
      );

      await tester.pumpWidget(
        _buildHarness(
          uiState: uiState,
          profileState: profileState,
          mode: MatchSessionMode.online,
          onContainer: (c) => container = c,
        ),
      );
      await tester.pump();

      expect(container.read(pendingVisualRewardProvider).coins, 12);
      expect(container.read(pendingVisualRewardProvider).energy, 1);
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('100'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('4'),
        ),
        findsOneWidget,
      );

      await tester.pumpAndSettle();

      final finalPending = container.read(pendingVisualRewardProvider);
      expect(finalPending.hasPending, isFalse);
      expect(finalPending.coinPulseSeq, 3); // 12 <= 20 -> 3 coin particles
      expect(finalPending.energyPulseSeq, 1);
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('112'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('5'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('5. Zero reward and friendly match: no flight, no pending hold', (tester) async {
      late ProviderContainer container;
      final profileState = ProfileState(
        isLoaded: true,
        coins: 100,
        energy: const EnergyState(enabled: true, current: 5, max: 6),
      );

      // Zero coinsAwarded
      await tester.pumpWidget(
        _buildHarness(
          uiState: MatchUiState(
            matchState: _buildMatchState(isWinner: false),
            myPlayerId: 'me',
            coinsAwarded: 0,
          ),
          profileState: profileState,
          onContainer: (c) => container = c,
        ),
      );
      await tester.pump();
      expect(container.read(pendingVisualRewardProvider).hasPending, isFalse);
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('100'),
        ),
        findsOneWidget,
      );

      // Friendly match
      await tester.pumpWidget(
        _buildHarness(
          uiState: MatchUiState(
            matchState: _buildMatchState(isWinner: true),
            myPlayerId: 'me',
            coinsAwarded: 30,
            isFriendly: true,
            lastSavedMatch: _historyEntry(isFriendly: true),
          ),
          profileState: profileState,
          onContainer: (c) => container = c,
        ),
      );
      await tester.pump();
      expect(container.read(pendingVisualRewardProvider).hasPending, isFalse);
    });

    testWidgets('6. Solo (bot) mode runs identical flight behavior as ranked (online)', (tester) async {
      late ProviderContainer container;
      final uiState = MatchUiState(
        matchState: _buildMatchState(isWinner: true),
        myPlayerId: 'me',
        coinsAwarded: 24,
        energyBreakdown: const EnergyBreakdown(winRefund: 1, breath: 0, winsToday: 1),
        lastSavedMatch: _historyEntry(isWin: true),
      );
      final profileState = ProfileState(
        isLoaded: true,
        coins: 224,
        energy: const EnergyState(enabled: true, current: 6, max: 6),
      );

      await tester.pumpWidget(
        _buildHarness(
          uiState: uiState,
          profileState: profileState,
          mode: MatchSessionMode.bot,
          onContainer: (c) => container = c,
        ),
      );
      await tester.pump();
      expect(container.read(pendingVisualRewardProvider).coins, 24);
      expect(container.read(pendingVisualRewardProvider).energy, 1);

      await tester.pumpAndSettle();
      expect(container.read(pendingVisualRewardProvider).hasPending, isFalse);
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('224'),
        ),
        findsOneWidget,
      );
    });
  });

  group('Screen-independent flight, navigation, registry & safety', () {
    testWidgets('7. Popping MatchEndView mid-flight (or before delay ends) continues flight to HomeScreen CoinPill', (tester) async {
      late ProviderContainer container;
      final profileState = ProfileState(
        isLoaded: true,
        nickname: 'Deniz',
        coins: 130,
        energy: const EnergyState(enabled: true, current: 6, max: 6),
      );
      final uiState = MatchUiState(
        matchState: _buildMatchState(isWinner: true),
        myPlayerId: 'me',
        coinsAwarded: 30,
        energyBreakdown: const EnergyBreakdown(winRefund: 1, breath: 0, winsToday: 1),
        lastSavedMatch: _historyEntry(isWin: true),
      );

      late BuildContext homeCtx;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
            activeMatchSessionModeProvider.overrideWith(
              () => _TestSessionModeNotifier(MatchSessionMode.online),
            ),
            activeMatchUiStateProvider.overrideWithValue(uiState),
            profileProvider.overrideWith(() => _TestProfileNotifier(profileState)),
            networkStatusProvider.overrideWith(
              () => _TestNetworkStatusNotifier(NetworkStatus.online),
            ),
            currentUserIdProvider.overrideWithValue('u1'),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                homeCtx = context;
                container = ProviderScope.containerOf(context);
                return const HomeScreen();
              },
            ),
          ),
        ),
      );
      await tester.pump();

      // Push MatchEndView route on top of HomeScreen
      Navigator.of(homeCtx).push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: MatchEndView()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Pending is active before delay finishes
      expect(container.read(pendingVisualRewardProvider).coins, 30);
      expect(container.read(pendingVisualRewardProvider).energy, 1);

      // Pop back to HomeScreen BEFORE the 480ms delay finishes!
      Navigator.of(homeCtx).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // Back on HomeScreen, pending is STILL preserved (not cleared on pop!)
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(container.read(pendingVisualRewardProvider).hasPending, isTrue);
      // Mid-slide: sliding CoinPill shows old value 100 while waiting/flying
      expect(
        find.descendant(
          of: find.byKey(const Key('sliding_coin_pill')),
          matching: find.text('100'),
        ),
        findsOneWidget,
      );

      // Let flight complete on root Overlay into HomeScreen's CoinPill
      await tester.pumpAndSettle();

      expect(container.read(pendingVisualRewardProvider).hasPending, isFalse);
      expect(
        find.descendant(of: find.byType(CoinPill), matching: find.text('130')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byType(CoinPill), matching: find.text('6')),
        findsOneWidget,
      );
    });

    testWidgets('8. Transitioning to a rematch screen (no CoinPill) mid-flight completes cleanly to last known target', (tester) async {
      late ProviderContainer container;
      final profileState = ProfileState(
        isLoaded: true,
        coins: 130,
        energy: const EnergyState(enabled: true, current: 6, max: 6),
      );
      final uiState = MatchUiState(
        matchState: _buildMatchState(isWinner: true),
        myPlayerId: 'me',
        coinsAwarded: 30,
        lastSavedMatch: _historyEntry(isWin: true),
      );

      final showMatchEnd = ValueNotifier<bool>(true);
      addTearDown(showMatchEnd.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
            activeMatchSessionModeProvider.overrideWith(
              () => _TestSessionModeNotifier(MatchSessionMode.online),
            ),
            activeMatchUiStateProvider.overrideWithValue(uiState),
            profileProvider.overrideWith(() => _TestProfileNotifier(profileState)),
            networkStatusProvider.overrideWith(
              () => _TestNetworkStatusNotifier(NetworkStatus.online),
            ),
          ],
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) {
                container = ProviderScope.containerOf(context);
                return ValueListenableBuilder<bool>(
                  valueListenable: showMatchEnd,
                  builder: (_, isMatchEnd, _) => isMatchEnd
                      ? const Scaffold(body: MatchEndView())
                      : const Scaffold(body: Center(child: Text('Active Match'))),
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600)); // mid-flight

      expect(container.read(pendingVisualRewardProvider).hasPending, isTrue);

      // Switch to active match (no CoinPill on screen)
      showMatchEnd.value = false;
      await tester.pump();
      expect(find.text('Active Match'), findsOneWidget);
      expect(container.read(rewardTargetRegistryProvider).registeredCount, 0);

      // Flight continues to last known target and clears pending cleanly
      await tester.pumpAndSettle();
      expect(container.read(pendingVisualRewardProvider).hasPending, isFalse);
    });

    testWidgets('9. Target registry registers/unregisters cleanly and aborts flight after 2s when target is missing', (tester) async {
      late ProviderContainer container;
      final showTarget = ValueNotifier<bool>(true);
      addTearDown(showTarget.dispose);
      final targetKey = GlobalKey();
      final token = Object();
      late BuildContext rootCtx;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) {
                rootCtx = context;
                container = ProviderScope.containerOf(context);
                return Scaffold(
                  body: ValueListenableBuilder<bool>(
                    valueListenable: showTarget,
                    builder: (_, visible, _) {
                      if (!visible) return const SizedBox.shrink();
                      return Align(
                        alignment: Alignment.topRight,
                        child: CoinPill(
                          amount: 100,
                          coinTargetKey: targetKey,
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();

      final registry = container.read(rewardTargetRegistryProvider);
      registry.register(token: token, coinKey: targetKey);
      expect(registry.registeredCount, 1);
      expect(registry.resolveCoinTargetRect(), isNotNull);

      final pending = container.read(pendingVisualRewardProvider.notifier);
      pending.hold(coins: 20, energy: 0);

      // Launch a long flight (5s) so 2s missing-target watchdog triggers before natural end
      RewardFlightOverlay.launch(
        context: rootCtx,
        pendingNotifier: pending,
        targetRegistry: registry,
        coins: 20,
        energy: 0,
        fallbackSourceOffset: const Offset(200, 400),
        duration: const Duration(seconds: 5),
        targetMissingTimeout: const Duration(seconds: 2),
      );
      await tester.pump();

      // Remove target & unregister
      registry.unregister(token);
      showTarget.value = false;
      await tester.pump();
      expect(registry.registeredCount, 0);
      expect(registry.resolveCoinTargetRect(), isNull);

      // After 1s without target: still flying
      await tester.pump(const Duration(seconds: 1));
      expect(container.read(pendingVisualRewardProvider).hasPending, isTrue);

      // After >2s without target: watchdog aborts flight and clears pending
      await tester.pump(const Duration(milliseconds: 1200));
      expect(container.read(pendingVisualRewardProvider).hasPending, isFalse);
    });

    testWidgets('10. Concurrent flights accumulate pending and each deducts only its own share', (tester) async {
      late ProviderContainer container;
      final coinKey = GlobalKey();
      final energyKey = GlobalKey();
      final token = Object();
      late BuildContext rootCtx;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) {
                rootCtx = context;
                container = ProviderScope.containerOf(context);
                return Scaffold(
                  body: Align(
                    alignment: Alignment.topRight,
                    child: CoinPill(
                      amount: 200,
                      energyCurrent: 6,
                      energyMax: 6,
                      coinTargetKey: coinKey,
                      energyTargetKey: energyKey,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();

      final registry = container.read(rewardTargetRegistryProvider);
      registry.register(token: token, coinKey: coinKey, energyKey: energyKey);
      final pending = container.read(pendingVisualRewardProvider.notifier);

      // Flight 1: +20 coins, +1 energy (shorter: 400ms)
      pending.hold(coins: 20, energy: 1);
      RewardFlightOverlay.launch(
        context: rootCtx,
        pendingNotifier: pending,
        targetRegistry: registry,
        coins: 20,
        energy: 1,
        fallbackSourceOffset: const Offset(150, 400),
        duration: const Duration(milliseconds: 400),
      );

      // Flight 2: +15 coins (longer: 900ms)
      pending.hold(coins: 15, energy: 0);
      RewardFlightOverlay.launch(
        context: rootCtx,
        pendingNotifier: pending,
        targetRegistry: registry,
        coins: 15,
        energy: 0,
        fallbackSourceOffset: const Offset(250, 500),
        duration: const Duration(milliseconds: 900),
      );

      expect(container.read(pendingVisualRewardProvider).coins, 35);
      expect(container.read(pendingVisualRewardProvider).energy, 1);

      // After 450ms: Flight 1 has finished, Flight 2 still has pending coins!
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      final midState = container.read(pendingVisualRewardProvider);
      expect(midState.energy, 0);
      expect(midState.coins, greaterThan(0));
      expect(midState.coins, lessThanOrEqualTo(15));

      // After Flight 2 completes: all pending is 0
      await tester.pumpAndSettle();
      final endState = container.read(pendingVisualRewardProvider);
      expect(endState.coins, 0);
      expect(endState.energy, 0);
      expect(endState.energyPulseSeq, 1);
      expect(endState.coinPulseSeq, 6); // 3 (for 20) + 3 (for 15)
    });

    testWidgets('11. disableAnimations=true shows final balance immediately with no flight', (tester) async {
      late ProviderContainer container;
      final uiState = MatchUiState(
        matchState: _buildMatchState(isWinner: true),
        myPlayerId: 'me',
        coinsAwarded: 30,
        energyBreakdown: const EnergyBreakdown(winRefund: 1, breath: 0, winsToday: 1),
        lastSavedMatch: _historyEntry(isWin: true),
      );
      final profileState = ProfileState(
        isLoaded: true,
        coins: 130,
        energy: const EnergyState(enabled: true, current: 6, max: 6),
      );

      await tester.pumpWidget(
        _buildHarness(
          uiState: uiState,
          profileState: profileState,
          disableAnimations: true,
          onContainer: (c) => container = c,
        ),
      );
      await tester.pump();

      expect(container.read(pendingVisualRewardProvider).hasPending, isFalse);
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('130'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('6'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('12. App going to background mid-flight clears pending immediately', (tester) async {
      late ProviderContainer container;
      final uiState = MatchUiState(
        matchState: _buildMatchState(isWinner: true),
        myPlayerId: 'me',
        coinsAwarded: 30,
        energyBreakdown: const EnergyBreakdown(winRefund: 1, breath: 0, winsToday: 1),
        lastSavedMatch: _historyEntry(isWin: true),
      );
      final profileState = ProfileState(
        isLoaded: true,
        coins: 130,
        energy: const EnergyState(enabled: true, current: 6, max: 6),
      );

      await tester.pumpWidget(
        _buildHarness(
          uiState: uiState,
          profileState: profileState,
          onContainer: (c) => container = c,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(container.read(pendingVisualRewardProvider).hasPending, isTrue);

      // Simulate app backgrounding
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();

      expect(container.read(pendingVisualRewardProvider).hasPending, isFalse);
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('130'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('6'),
        ),
        findsOneWidget,
      );
    });
  });

  group('Win-double ad reward flight', () {
    testWidgets('13. Win-double ad success updates real coins immediately, defers CoinPill until flight lands', (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      late ProviderContainer container;
      final fakeAdService = _FakeReadyAdService();
      addTearDown(fakeAdService.dispose);

      final fakeApi = _FakeWinDoubleApiClient(
        AdRewardClaimSuccess(
          type: '',
          placement: AdPlacement.winDouble,
          granted: true,
          alreadyProcessed: false,
          coins: 148,
          coinsAdded: 24,
          energy: const EnergyState(enabled: true, current: 5, max: 6),
          remainingEnergy: 4,
          remainingCoins: 2,
          adRewards: _fullPlacementAdRewards(winDoubleRem: 3),
        ),
      );

      final uiState = MatchUiState(
        matchState: _buildMatchState(isWinner: true),
        myPlayerId: 'me',
        coinsAwarded: 24,
        rewardBreakdown: const RewardBreakdown(
          base: 24,
          firstWin: 0,
          streak: 0,
          comeback: 0,
          tempoPercent: 100,
          matchIndexToday: 2,
        ),
        lastSavedMatch: _historyEntry(matchId: 'match_wd_1', isWin: true),
      );

      final profileState = ProfileState(
        isLoaded: true,
        coins: 124,
        energy: const EnergyState(enabled: true, current: 5, max: 6),
        adRewards: _fullPlacementAdRewards(),
      );

      await tester.pumpWidget(
        _buildHarness(
          uiState: uiState,
          profileState: profileState,
          onContainer: (c) => container = c,
          extraOverrides: [
            adServiceProvider.overrideWithValue(fakeAdService),
            adRewardsApiClientProvider.overrideWithValue(fakeApi),
            pendingAdClaimStoreProvider.overrideWithValue(
              _InMemoryPendingStore(),
            ),
            storeNotifierProvider.overrideWith(_FakeStoreNotifier.new),
            adRewardControllerProvider.overrideWith(
              () => AdRewardController(isAdsEnabledOverride: () => true),
            ),
            currentUserIdProvider.overrideWithValue('u1'),
          ],
        ),
      );

      // Let initial match-end flight finish so CoinPill is at 124
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('124'),
        ),
        findsOneWidget,
      );

      // Tap win-double button
      final btnFinder = find.byKey(const Key('match_end_win_double_button'));
      await tester.ensureVisible(btnFinder);
      await tester.tap(btnFinder);
      // AppPressable defaultActionDelay is 70ms; wait 120ms for tap -> claim -> flight start
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump();

      // Real state is immediately 148, while pending holds 24 so CoinPill still shows 124!
      expect(container.read(profileProvider).coins, 148);
      expect(container.read(pendingVisualRewardProvider).coins, 24);
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('124'),
        ),
        findsOneWidget,
      );

      // Let win-double flight finish -> CoinPill reaches 148
      await tester.pumpAndSettle();
      expect(container.read(pendingVisualRewardProvider).hasPending, isFalse);
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('148'),
        ),
        findsOneWidget,
      );
    });
  });

  group('Baseline protection for delayed/missing sync & concurrent flights', () {
    testWidgets('14. Ranked delayed energy sync: displayed energy never dips below pre-reward value and reaches new value at flight end', (tester) async {
      late ProviderContainer container;
      final uiState = MatchUiState(
        matchState: _buildMatchState(isWinner: true),
        myPlayerId: 'me',
        coinsAwarded: 30,
        energyBreakdown: const EnergyBreakdown(winRefund: 1, breath: 0, winsToday: 1),
        preRewardCoins: 100,
        preRewardEnergy: 5,
        lastSavedMatch: _historyEntry(isWin: true),
      );
      // Real coins updated synchronously (130), real energy NOT synced yet (still 5!)
      final initialProfile = ProfileState(
        isLoaded: true,
        coins: 130,
        energy: const EnergyState(enabled: true, current: 5, max: 6),
      );

      await tester.pumpWidget(
        _buildHarness(
          uiState: uiState,
          profileState: initialProfile,
          mode: MatchSessionMode.online,
          onContainer: (c) => container = c,
        ),
      );

      // Frame 1 (before post-frame hold): energy MUST stay 5, never drop to 4
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('5'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('4'),
        ),
        findsNothing,
      );

      // After post-frame hold: pending.energy == 1, energyBaseline == 5, displayed STILL 5
      await tester.pump();
      final heldState = container.read(pendingVisualRewardProvider);
      expect(heldState.energy, 1);
      expect(heldState.energyBaseline, 5);
      expect(heldState.coins, 30);
      expect(heldState.coinBaseline, 100);
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('5'),
        ),
        findsOneWidget,
      );

      // Simulate syncWithServer() returning late at t=300ms (real energy -> 6)
      await tester.pump(const Duration(milliseconds: 300));
      container.read(profileProvider.notifier).updateEnergy(
            const EnergyState(enabled: true, current: 6, max: 6),
          );
      await tester.pump();

      // Still no premature jump to 6 while energy is flying (max(6 - 1, 5) == 5)
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('5'),
        ),
        findsOneWidget,
      );

      // Flight completes -> energy lands on 6, coins on 130, baselines cleared
      await tester.pumpAndSettle();
      final finalPending = container.read(pendingVisualRewardProvider);
      expect(finalPending.hasPending, isFalse);
      expect(finalPending.coinBaseline, isNull);
      expect(finalPending.energyBaseline, isNull);
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('6'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('130'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('15. Ranked sync never arrives: displayed energy never dips or fakes +1, settles on real value after flight', (tester) async {
      late ProviderContainer container;
      final uiState = MatchUiState(
        matchState: _buildMatchState(isWinner: true),
        myPlayerId: 'me',
        coinsAwarded: 30,
        energyBreakdown: const EnergyBreakdown(winRefund: 1, breath: 0, winsToday: 1),
        preRewardCoins: 100,
        preRewardEnergy: 5,
        lastSavedMatch: _historyEntry(isWin: true),
      );
      final initialProfile = ProfileState(
        isLoaded: true,
        coins: 130,
        energy: const EnergyState(enabled: true, current: 5, max: 6),
      );

      await tester.pumpWidget(
        _buildHarness(
          uiState: uiState,
          profileState: initialProfile,
          mode: MatchSessionMode.online,
          onContainer: (c) => container = c,
        ),
      );
      await tester.pump();

      // Sample several points during delay and flight: never 4, never 6
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 150));
        expect(
          find.descendant(
            of: find.byKey(const Key('match_end_coin_pill')),
            matching: find.text('5'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('match_end_coin_pill')),
            matching: find.text('4'),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('match_end_coin_pill')),
            matching: find.text('6'),
          ),
          findsNothing,
        );
      }

      // Finish flight without sync ever arriving
      await tester.pumpAndSettle();
      final finalPending = container.read(pendingVisualRewardProvider);
      expect(finalPending.hasPending, isFalse);
      expect(finalPending.coinBaseline, isNull);
      expect(finalPending.energyBaseline, isNull);
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_coin_pill')),
          matching: find.text('5'),
        ),
        findsOneWidget,
      );
    });

    test('16. Concurrent holds keep first baseline per currency and clear independently when each reaches zero', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(pendingVisualRewardProvider.notifier);

      // First hold sets baselines
      notifier.hold(coins: 20, energy: 1, coinBaseline: 100, energyBaseline: 5);
      var state = container.read(pendingVisualRewardProvider);
      expect(state.coins, 20);
      expect(state.energy, 1);
      expect(state.coinBaseline, 100);
      expect(state.energyBaseline, 5);
      expect(state.displayedCoins(100), 100); // delayed sync: does not dip
      expect(state.displayedEnergy(5), 5); // delayed sync: does not dip

      // Second concurrent hold MUST NOT overwrite existing baselines
      notifier.hold(coins: 15, energy: 1, coinBaseline: 120, energyBaseline: 6);
      state = container.read(pendingVisualRewardProvider);
      expect(state.coins, 35);
      expect(state.energy, 2);
      expect(state.coinBaseline, 100);
      expect(state.energyBaseline, 5);

      // Step energy to 0 -> energyBaseline clears, coinBaseline remains 100
      notifier.stepEnergy(2);
      state = container.read(pendingVisualRewardProvider);
      expect(state.energy, 0);
      expect(state.energyBaseline, isNull);
      expect(state.coinBaseline, 100);
      expect(state.displayedEnergy(7), 7);

      // Step coins monotonically as real coins=135
      notifier.stepCoins(10); // pending 25 -> max(135-25, 100) = 110
      expect(container.read(pendingVisualRewardProvider).displayedCoins(135), 110);
      notifier.stepCoins(10); // pending 15 -> max(135-15, 100) = 120
      expect(container.read(pendingVisualRewardProvider).displayedCoins(135), 120);
      notifier.stepCoins(15); // pending 0 -> baseline cleared, returns actual 135
      state = container.read(pendingVisualRewardProvider);
      expect(state.coins, 0);
      expect(state.coinBaseline, isNull);
      expect(state.displayedCoins(135), 135);
    });
  });

  group('MatchEndView -> HomeScreen CoinPill slide transition', () {
    testWidgets('17. Popping MatchEndView slides single CoinPill left to HomeScreen, updates registry live, and settles cleanly', (tester) async {
      const testSize = Size(400, 800);
      await tester.binding.setSurfaceSize(testSize);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      late ProviderContainer container;
      late BuildContext homeCtx;

      final profileState = ProfileState(
        isLoaded: true,
        nickname: 'Deniz',
        coins: 150,
        energy: const EnergyState(enabled: true, current: 5, max: 6),
      );
      final uiState = MatchUiState(
        matchState: _buildMatchState(isWinner: true),
        myPlayerId: 'me',
        coinsAwarded: 0,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
            activeMatchSessionModeProvider.overrideWith(
              () => _TestSessionModeNotifier(MatchSessionMode.online),
            ),
            activeMatchUiStateProvider.overrideWithValue(uiState),
            profileProvider.overrideWith(() => _TestProfileNotifier(profileState)),
            networkStatusProvider.overrideWith(
              () => _TestNetworkStatusNotifier(NetworkStatus.online),
            ),
            currentUserIdProvider.overrideWithValue('u1'),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                homeCtx = context;
                container = ProviderScope.containerOf(context);
                return const HomeScreen();
              },
            ),
          ),
        ),
      );
      await tester.pump();
      final homePillRect = tester.getRect(find.byType(CoinPill));

      // Push MatchEndView
      Navigator.of(homeCtx).push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: MatchEndView()),
        ),
      );
      await tester.pumpAndSettle();

      final matchEndPillRect = tester.getRect(
        find.byKey(const Key('match_end_coin_pill')),
      );
      expect(matchEndPillRect.right, greaterThan(homePillRect.right));

      // Pop back to HomeScreen -> slide overlay launches
      Navigator.of(homeCtx).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final registry = container.read(rewardTargetRegistryProvider);
      expect(registry.isPillSliding, isTrue);
      expect(find.byKey(const Key('sliding_coin_pill')), findsOneWidget);

      final midSlideRect = tester.getRect(
        find.byKey(const Key('sliding_coin_pill')),
      );
      // Sliding CoinPill is strictly between start and end horizontally
      expect(midSlideRect.left, lessThan(matchEndPillRect.left));
      expect(midSlideRect.left, greaterThan(homePillRect.left));

      // RewardTargetRegistry live target follows the sliding CoinPill
      final liveCoinTarget = registry.resolveCoinTargetRect();
      expect(liveCoinTarget, isNotNull);
      expect(liveCoinTarget!.center.dx, greaterThanOrEqualTo(midSlideRect.left));
      expect(liveCoinTarget.center.dx, lessThanOrEqualTo(midSlideRect.right));

      // After slide finishes: overlay removed, single CoinPill on HomeScreen
      await tester.pumpAndSettle();
      expect(registry.isPillSliding, isFalse);
      expect(find.byKey(const Key('sliding_coin_pill')), findsNothing);
      expect(find.byType(CoinPill), findsOneWidget);
      expect(
        tester.getRect(find.byType(CoinPill)).left,
        closeTo(homePillRect.left, 0.5),
      );
    });

    testWidgets('18. disableAnimations=true skips CoinPill slide and lands immediately on HomeScreen', (tester) async {
      const testSize = Size(400, 800);
      await tester.binding.setSurfaceSize(testSize);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      late ProviderContainer container;
      late BuildContext homeCtx;

      final profileState = ProfileState(
        isLoaded: true,
        nickname: 'Deniz',
        coins: 150,
        energy: const EnergyState(enabled: true, current: 5, max: 6),
      );
      final uiState = MatchUiState(
        matchState: _buildMatchState(isWinner: true),
        myPlayerId: 'me',
        coinsAwarded: 0,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            legalConsentProvider.overrideWith(
              () => LegalConsentNotifier(
                initialStateOverride: LegalConsentState.accepted(),
              ),
            ),
            activeMatchSessionModeProvider.overrideWith(
              () => _TestSessionModeNotifier(MatchSessionMode.online),
            ),
            activeMatchUiStateProvider.overrideWithValue(uiState),
            profileProvider.overrideWith(() => _TestProfileNotifier(profileState)),
            networkStatusProvider.overrideWith(
              () => _TestNetworkStatusNotifier(NetworkStatus.online),
            ),
            currentUserIdProvider.overrideWithValue('u1'),
          ],
          child: MediaQuery(
            data: const MediaQueryData(
              size: testSize,
              disableAnimations: true,
            ),
            child: MaterialApp(
              home: Builder(
                builder: (context) {
                  homeCtx = context;
                  container = ProviderScope.containerOf(context);
                  return const HomeScreen();
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      Navigator.of(homeCtx).push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: MatchEndView()),
        ),
      );
      await tester.pumpAndSettle();

      Navigator.of(homeCtx).pop();
      await tester.pump();

      expect(container.read(rewardTargetRegistryProvider).isPillSliding, isFalse);
      expect(find.byKey(const Key('sliding_coin_pill')), findsNothing);
      await tester.pumpAndSettle();
      expect(find.byType(CoinPill), findsOneWidget);
    });
  });
}
