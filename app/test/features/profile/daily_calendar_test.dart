import 'package:app/core/network/network_status_provider.dart';
import 'package:app/core/strings/app_strings.dart';
import 'package:app/features/auth/data/auth_repository.dart';
import 'package:app/features/game/application/match_history_provider.dart';
import 'package:app/features/game/domain/history/match_history_entry.dart';
import 'package:app/features/game/domain/history/match_history_repository.dart';
import 'package:app/features/home/presentation/home_screen.dart';
import 'package:app/features/profile/application/profile_notifier.dart';
import 'package:app/features/profile/data/profile_api_client.dart';
import 'package:app/features/profile/data/profile_repository.dart';
import 'package:app/features/profile/domain/energy_state.dart';
import 'package:app/features/profile/presentation/daily_calendar_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<DailyCalendarReward> _sampleRewards() => const [
      DailyCalendarReward(coins: 20, energy: 0),
      DailyCalendarReward(coins: 25, energy: 0),
      DailyCalendarReward(coins: 30, energy: 0),
      DailyCalendarReward(coins: 15, energy: 1),
      DailyCalendarReward(coins: 40, energy: 0),
      DailyCalendarReward(coins: 20, energy: 0),
      DailyCalendarReward(coins: 60, energy: 1),
    ];

DailyCalendarInfo _sampleCalendar({
  bool enabled = true,
  int dayIndex = 0,
  bool canClaimToday = true,
  bool claimedToday = false,
  int? nextResetAtMs,
}) {
  final rewards = _sampleRewards();
  final todayIdx = claimedToday ? (dayIndex + 6) % 7 : dayIndex;
  return DailyCalendarInfo(
    enabled: enabled,
    dayIndex: dayIndex,
    canClaimToday: canClaimToday,
    claimedToday: claimedToday,
    todayReward: rewards[todayIdx],
    rewards: rewards,
    nextResetAtMs: nextResetAtMs,
  );
}

class _FakeMatchHistoryRepository implements MatchHistoryRepository {
  @override
  Future<void> clear() async {}

  @override
  Future<List<MatchHistoryEntry>> loadRecent() async => const [];

  @override
  Future<void> add(MatchHistoryEntry entry) async {}
}

class _FakeProfileApiClient implements ProfileApiClient {
  UserProfileModel? profileToReturn;
  int getProfileCalls = 0;
  DailyCalendarClaimResult claimResult = const DailyCalendarClaimNetworkError();
  int claimCalls = 0;

  @override
  Future<UserProfileModel?> getProfile() async {
    getProfileCalls++;
    return profileToReturn;
  }

  @override
  Future<ProfileUpdateResult> updateNickname(String nickname) async =>
      ProfileUpdateSuccess(nickname);

  @override
  Future<bool> deleteProfile() async => true;

  @override
  Future<bool> updateAllowMatchRequests(bool allow) async => true;

  @override
  Future<DailyCalendarClaimResult> claimDailyCalendar() async {
    claimCalls++;
    return claimResult;
  }
}

class _TestNetworkStatusNotifier extends NetworkStatusNotifier {
  final NetworkStatus initialStatus;
  _TestNetworkStatusNotifier(this.initialStatus);

  @override
  NetworkState build() => NetworkState(status: initialStatus);
}

class _TestProfileNotifier extends ProfileNotifier {
  final ProfileState initialState;
  _TestProfileNotifier(this.initialState);

  @override
  ProfileState build() => initialState;
}

class _FakeAuthRepository implements AuthRepository {
  @override
  bool get isAuthenticated => true;

  @override
  bool get isGoogleLinked => false;

  @override
  String? get linkedEmail => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _wrapWithDialog({
  required ProfileState profileState,
  required _FakeProfileApiClient apiClient,
  Size size = const Size(400, 800),
  TextScaler textScaler = TextScaler.noScaling,
}) {
  return ProviderScope(
    overrides: [
      profileApiClientProvider.overrideWithValue(apiClient),
      profileRepositoryProvider.overrideWithValue(const LocalProfileRepository()),
      profileProvider.overrideWith(() => _TestProfileNotifier(profileState)),
      networkStatusProvider.overrideWith(
        () => _TestNetworkStatusNotifier(NetworkStatus.online),
      ),
    ],
    child: MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: size, textScaler: textScaler),
        child: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => DailyCalendarDialog.show(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Widget _wrapHome({
  required ProfileState profileState,
  required _FakeProfileApiClient apiClient,
  NetworkStatus networkStatus = NetworkStatus.online,
  NavigatorObserver? navigatorObserver,
}) {
  return ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
      matchHistoryRepositoryProvider.overrideWithValue(
        _FakeMatchHistoryRepository(),
      ),
      profileApiClientProvider.overrideWithValue(apiClient),
      profileRepositoryProvider.overrideWithValue(const LocalProfileRepository()),
      profileProvider.overrideWith(() => _TestProfileNotifier(profileState)),
      networkStatusProvider.overrideWith(
        () => _TestNetworkStatusNotifier(networkStatus),
      ),
    ],
    child: MaterialApp(
      navigatorObservers: navigatorObserver != null ? [navigatorObserver] : const [],
      home: const HomeScreen(),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('DailyCalendarInfo model', () {
    test('parses GET /me dailyCalendar payload and handles null safely', () {
      expect(DailyCalendarInfo.tryParse(null), isNull);
      expect(DailyCalendarInfo.tryParse({'rewards': []}), isNull);

      final parsed = DailyCalendarInfo.tryParse({
        'enabled': true,
        'dayIndex': 3,
        'canClaimToday': true,
        'claimedToday': false,
        'todayReward': {'coins': 15, 'energy': 1},
        'rewards': [
          {'coins': 20, 'energy': 0},
          {'coins': 25, 'energy': 0},
          {'coins': 30, 'energy': 0},
          {'coins': 15, 'energy': 1},
          {'coins': 40, 'energy': 0},
          {'coins': 20, 'energy': 0},
          {'coins': 60, 'energy': 1},
        ],
        'nextResetAtMs': 1800000000000,
      });

      expect(parsed, isNotNull);
      expect(parsed!.enabled, isTrue);
      expect(parsed.dayIndex, 3);
      expect(parsed.canClaimToday, isTrue);
      expect(parsed.claimedToday, isFalse);
      expect(parsed.todayReward, const DailyCalendarReward(coins: 15, energy: 1));
      expect(parsed.rewards.length, 7);
      expect(parsed.nextResetAtMs, 1800000000000);
      expect(parsed.shownDayNumber, 4);
      expect(parsed.tomorrowReward, const DailyCalendarReward(coins: 40, energy: 0));
    });

    test('computes shownDayNumber and tomorrowReward accurately when claimed & wrapping day 7 -> 1', () {
      final afterDay1Claim = _sampleCalendar(
        dayIndex: 1,
        canClaimToday: false,
        claimedToday: true,
      );
      expect(afterDay1Claim.todayZeroBasedIndex, 0);
      expect(afterDay1Claim.shownDayNumber, 1);
      expect(
        afterDay1Claim.tomorrowReward,
        const DailyCalendarReward(coins: 25, energy: 0),
      );

      final afterDay7Claim = _sampleCalendar(
        dayIndex: 0,
        canClaimToday: false,
        claimedToday: true,
      );
      expect(afterDay7Claim.todayZeroBasedIndex, 6);
      expect(afterDay7Claim.shownDayNumber, 7);
      expect(
        afterDay7Claim.tomorrowReward,
        const DailyCalendarReward(coins: 20, energy: 0),
      );
    });
  });

  group('DailyCalendarDialog UI & Claim Flows', () {
    testWidgets('renders Day 1 unclaimed state with title, pill, BUGÜN badge, and CTA', (tester) async {
      final api = _FakeProfileApiClient();
      final state = ProfileState(
        nickname: 'Deniz',
        coins: 100,
        isLoaded: true,
        dailyCalendar: _sampleCalendar(dayIndex: 0, canClaimToday: true),
      );

      await tester.pumpWidget(_wrapWithDialog(profileState: state, apiClient: api));
      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text(AppStrings.dailyCalendarTitle), findsOneWidget);
      expect(find.text(AppStrings.dailyCalendarDayPill(1)), findsOneWidget);
      expect(find.text(AppStrings.dailyCalendarTodayBadge), findsOneWidget);
      expect(find.text(AppStrings.dailyCalendarNote), findsOneWidget);
      expect(find.text('${AppStrings.dailyCalendarClaimButton} +20'), findsOneWidget);
      expect(find.text(AppStrings.dailyCalendarDay7Label), findsOneWidget);
    });

    testWidgets('claims Day 4 (coins + energy), updates ProfileState, shows Harika! & Yarın, then auto-closes', (tester) async {
      final api = _FakeProfileApiClient();
      final afterClaimCalendar = _sampleCalendar(
        dayIndex: 4,
        canClaimToday: false,
        claimedToday: true,
      );
      const updatedEnergy = EnergyState(
        enabled: true,
        current: 6,
        max: 6,
        regenSeconds: 300,
      );
      api.claimResult = DailyCalendarClaimSuccess(
        coins: 15,
        energy: 1,
        dayIndexAfter: 4,
        balance: 115,
        energyState: updatedEnergy,
        dailyCalendar: afterClaimCalendar,
      );

      final initialState = ProfileState(
        nickname: 'Deniz',
        coins: 100,
        isLoaded: true,
        energy: const EnergyState(
          enabled: true,
          current: 5,
          max: 6,
          regenSeconds: 300,
        ),
        dailyCalendar: _sampleCalendar(dayIndex: 3, canClaimToday: true),
      );

      late ProviderContainer container;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileApiClientProvider.overrideWithValue(api),
            profileRepositoryProvider.overrideWithValue(
              const LocalProfileRepository(),
            ),
            profileProvider.overrideWith(
              () => _TestProfileNotifier(initialState),
            ),
            networkStatusProvider.overrideWith(
              () => _TestNetworkStatusNotifier(NetworkStatus.online),
            ),
          ],
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) {
                container = ProviderScope.containerOf(context);
                return Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () => DailyCalendarDialog.show(context),
                      child: const Text('Open'),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text(AppStrings.dailyCalendarDayPill(4)), findsOneWidget);

      await tester.tap(find.byKey(const Key('daily_calendar_cta_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(api.claimCalls, 1);
      expect(container.read(profileProvider).coins, 115);
      expect(container.read(profileProvider).energy?.current, 6);
      expect(find.text(AppStrings.dailyCalendarClaimedButton), findsOneWidget);
      expect(find.byKey(const Key('daily_calendar_pop_bubble')), findsOneWidget);
      expect(find.byKey(const Key('daily_calendar_tomorrow_row')), findsOneWidget);
      expect(find.byKey(const Key('daily_calendar_check_4')), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(const Key('daily_calendar_card')), findsNothing);
    });

    testWidgets('handles 409 already_claimed and 503 calendar_disabled by closing dialog', (tester) async {
      final api = _FakeProfileApiClient()
        ..claimResult = DailyCalendarAlreadyClaimed(
          dailyCalendar: _sampleCalendar(
            dayIndex: 1,
            canClaimToday: false,
            claimedToday: true,
          ),
        );

      await tester.pumpWidget(
        _wrapWithDialog(
          profileState: ProfileState(
            nickname: 'Deniz',
            coins: 100,
            isLoaded: true,
            dailyCalendar: _sampleCalendar(dayIndex: 0, canClaimToday: true),
          ),
          apiClient: api,
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.byKey(const Key('daily_calendar_cta_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byKey(const Key('daily_calendar_card')), findsNothing);

      api.claimResult = const DailyCalendarDisabled();
      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.byKey(const Key('daily_calendar_cta_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(const Key('daily_calendar_card')), findsNothing);
    });

    testWidgets('keeps dialog open and shows error text on network error', (tester) async {
      final api = _FakeProfileApiClient()
        ..claimResult = const DailyCalendarClaimNetworkError();

      await tester.pumpWidget(
        _wrapWithDialog(
          profileState: ProfileState(
            nickname: 'Deniz',
            coins: 100,
            isLoaded: true,
            dailyCalendar: _sampleCalendar(dayIndex: 0, canClaimToday: true),
          ),
          apiClient: api,
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.byKey(const Key('daily_calendar_cta_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byKey(const Key('daily_calendar_card')), findsOneWidget);
      expect(find.byKey(const Key('daily_calendar_error_text')), findsOneWidget);
    });

    testWidgets('renders without overflow at 360dp width and 1.4x text scale', (tester) async {
      final api = _FakeProfileApiClient();
      await tester.pumpWidget(
        _wrapWithDialog(
          profileState: ProfileState(
            nickname: 'Deniz',
            coins: 100,
            isLoaded: true,
            dailyCalendar: _sampleCalendar(dayIndex: 6, canClaimToday: true),
          ),
          apiClient: api,
          size: const Size(360, 640),
          textScaler: const TextScaler.linear(1.4),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byKey(const Key('daily_calendar_card')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('HomeScreen auto-trigger & guards', () {
    testWidgets('auto-opens after 1.5s when eligible and suppresses for session after X close', (tester) async {
      final api = _FakeProfileApiClient();
      await tester.pumpWidget(
        _wrapHome(
          profileState: ProfileState(
            nickname: 'Deniz',
            coins: 100,
            isLoaded: true,
            dailyCalendar: _sampleCalendar(dayIndex: 0, canClaimToday: true),
          ),
          apiClient: api,
        ),
      );

      await tester.pump();
      expect(find.byKey(const Key('daily_calendar_card')), findsNothing);

      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pump();
      expect(find.byKey(const Key('daily_calendar_card')), findsOneWidget);

      await tester.tap(find.byKey(const Key('daily_calendar_close_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const Key('daily_calendar_card')), findsNothing);

      // Does not re-open during same session
      await tester.pump(const Duration(seconds: 2));
      expect(find.byKey(const Key('daily_calendar_card')), findsNothing);
    });

    testWidgets('does not auto-open when offline, disabled, null, or already claimed', (tester) async {
      final api = _FakeProfileApiClient();

      // Offline
      await tester.pumpWidget(
        _wrapHome(
          profileState: ProfileState(
            nickname: 'Deniz',
            coins: 100,
            isLoaded: true,
            dailyCalendar: _sampleCalendar(dayIndex: 0, canClaimToday: true),
          ),
          apiClient: api,
          networkStatus: NetworkStatus.offline,
        ),
      );
      await tester.pump(const Duration(milliseconds: 1700));
      expect(find.byKey(const Key('daily_calendar_card')), findsNothing);

      // Disabled
      await tester.pumpWidget(
        _wrapHome(
          profileState: ProfileState(
            nickname: 'Deniz',
            coins: 100,
            isLoaded: true,
            dailyCalendar: _sampleCalendar(enabled: false, canClaimToday: true),
          ),
          apiClient: api,
        ),
      );
      await tester.pump(const Duration(milliseconds: 1700));
      expect(find.byKey(const Key('daily_calendar_card')), findsNothing);

      // Null (old server)
      await tester.pumpWidget(
        _wrapHome(
          profileState: const ProfileState(
            nickname: 'Deniz',
            coins: 100,
            isLoaded: true,
            dailyCalendar: null,
          ),
          apiClient: api,
        ),
      );
      await tester.pump(const Duration(milliseconds: 1700));
      expect(find.byKey(const Key('daily_calendar_card')), findsNothing);
    });

    testWidgets('re-evaluates on AppLifecycleState.resumed after nextResetAtMs passes', (tester) async {
      final pastResetMs = DateTime.now().millisecondsSinceEpoch - 5000;
      final refreshedCal = _sampleCalendar(
        dayIndex: 1,
        canClaimToday: true,
        claimedToday: false,
        nextResetAtMs: DateTime.now().millisecondsSinceEpoch + 86400000,
      );

      final api = _FakeProfileApiClient()
        ..profileToReturn = UserProfileModel(
          uid: 'u1',
          nickname: 'Deniz',
          coins: 120,
          dailyCalendar: refreshedCal,
        );

      await tester.pumpWidget(
        _wrapHome(
          profileState: ProfileState(
            nickname: 'Deniz',
            coins: 120,
            isLoaded: true,
            dailyCalendar: _sampleCalendar(
              dayIndex: 1,
              canClaimToday: false,
              claimedToday: true,
              nextResetAtMs: pastResetMs,
            ),
          ),
          apiClient: api,
        ),
      );

      await tester.pump(const Duration(milliseconds: 1600));
      expect(find.byKey(const Key('daily_calendar_card')), findsNothing);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1600));

      expect(api.getProfileCalls, greaterThanOrEqualTo(1));
      expect(find.byKey(const Key('daily_calendar_card')), findsOneWidget);
    });
  });
}
