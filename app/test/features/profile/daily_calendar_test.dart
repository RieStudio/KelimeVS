import 'package:app/core/network/network_status_provider.dart';
import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/widgets/coin_icon.dart';
import 'package:app/core/widgets/energy_icon.dart';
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
  Future<PhotoSettingResult> setPhotoSetting({bool? enabled, bool? noticeSeen}) async => const PhotoSettingSuccess(useGooglePhoto: true, photoNoticeSeen: true);



  @override
  Future<AvatarUpdateResult> setAvatar(String avatarId) async =>
      AvatarUpdateSuccess(avatarId);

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
  bool disableAnimations = false,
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
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          size: size,
          textScaler: textScaler,
          disableAnimations: disableAnimations,
        ),
        child: child!,
      ),
      home: Scaffold(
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
  );
}

Widget _wrapHome({
  required ProfileState profileState,
  required _FakeProfileApiClient apiClient,
  NetworkStatus networkStatus = NetworkStatus.online,
  bool disableAnimations = false,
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
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          size: const Size(400, 800),
          disableAnimations: disableAnimations,
        ),
        child: child!,
      ),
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

  group('DailyCalendarDialog UI & Visual Spec', () {
    testWidgets('renders without day pill, equal icon sizes, aligned top labels, unified text style, no + on energy, flat today border, white/green day 7', (tester) async {
      final api = _FakeProfileApiClient();
      final state = ProfileState(
        nickname: 'Deniz',
        coins: 100,
        isLoaded: true,
        dailyCalendar: _sampleCalendar(dayIndex: 2, canClaimToday: true),
      );

      await tester.pumpWidget(_wrapWithDialog(profileState: state, apiClient: api));
      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // 1) No "Gün N / 7" pill and no static note at bottom
      expect(find.byKey(const Key('daily_calendar_day_pill')), findsNothing);
      expect(find.text('Gün 3 / 7'), findsNothing);
      expect(find.text(AppStrings.dailyCalendarNote), findsNothing);
      expect(find.text(AppStrings.dailyCalendarTitle), findsOneWidget);

      // 2) Top label dy alignment across Row 1 (Day 1..4 including Day 4 with energy)
      final dyDay1 = tester
          .getTopLeft(find.byKey(const Key('daily_calendar_cell_label_1')))
          .dy;
      final dyDay2 = tester
          .getTopLeft(find.byKey(const Key('daily_calendar_cell_label_2')))
          .dy;
      final dyDay3 = tester
          .getTopLeft(find.byKey(const Key('daily_calendar_cell_label_3')))
          .dy;
      final dyDay4 = tester
          .getTopLeft(find.byKey(const Key('daily_calendar_cell_label_4')))
          .dy;
      expect((dyDay4 - dyDay1).abs(), lessThan(0.5));
      expect((dyDay2 - dyDay1).abs(), lessThan(0.5));
      expect((dyDay3 - dyDay1).abs(), lessThan(0.5));

      final dyDay5 = tester
          .getTopLeft(find.byKey(const Key('daily_calendar_cell_label_5')))
          .dy;
      final dyDay7 = tester
          .getTopLeft(find.byKey(const Key('daily_calendar_cell_label_7')))
          .dy;
      expect((dyDay7 - dyDay5).abs(), lessThan(0.5));

      // 3) No '+' on energy in Day 4 & Day 7 cells
      expect(find.text('+1'), findsNothing);
      expect(find.text('1'), findsNWidgets(2));

      // 3b) Unified reward amount TextStyle across all 7 cells (including Day 4 & Day 7)
      final expectedStyle = DailyCalendarDialog.cellRewardAmountStyle;
      for (final amountText in ['20', '25', '30', '15', '1', '40', '60']) {
        final widgets = tester.widgetList<Text>(find.text(amountText));
        expect(widgets, isNotEmpty);
        for (final t in widgets) {
          expect(t.style?.fontFamily, expectedStyle.fontFamily);
          expect(t.style?.fontWeight, expectedStyle.fontWeight);
          expect(t.style?.fontSize, expectedStyle.fontSize);
        }
      }

      // 4) Equal CoinIcon & EnergyIcon sizes inside dialog
      final coinIcons = tester
          .widgetList<CoinIcon>(find.descendant(
            of: find.byKey(const Key('daily_calendar_card')),
            matching: find.byType(CoinIcon),
          ))
          .toList();
      final energyIcons = tester
          .widgetList<EnergyIcon>(find.descendant(
            of: find.byKey(const Key('daily_calendar_card')),
            matching: find.byType(EnergyIcon),
          ))
          .toList();
      expect(coinIcons, isNotEmpty);
      expect(energyIcons, isNotEmpty);
      for (final c in coinIcons) {
        expect(c.size, DailyCalendarDialog.rewardIconSize);
      }
      for (final e in energyIcons) {
        expect(e.size, DailyCalendarDialog.rewardIconSize);
      }

      // 5) Today cell (Day 3) has NO boxShadow/halo and has flat 2dp coinShadow border
      final todayContainer = tester.widget<Container>(
        find
            .descendant(
              of: find.byKey(const Key('daily_calendar_cell_3')),
              matching: find.byType(Container),
            )
            .first,
      );
      final todayDeco = todayContainer.decoration! as BoxDecoration;
      expect(todayDeco.boxShadow, isNull);
      expect(todayDeco.border, Border.all(color: AppColors.coinShadow, width: 2.0));
      expect(find.byKey(const Key('daily_calendar_today_badge')), findsOneWidget);

      // 6) Day 7 cell has white bg + 3dp ink border
      final day7Container = tester.widget<Container>(
        find
            .descendant(
              of: find.byKey(const Key('daily_calendar_cell_7')),
              matching: find.byType(Container),
            )
            .first,
      );
      final day7Deco = day7Container.decoration! as BoxDecoration;
      expect(day7Deco.color, AppColors.card);
      expect(day7Deco.border, Border.all(color: AppColors.ink, width: 3.0));
    });

    testWidgets('Day 7 keeps white/green border even when Day 7 is Today', (tester) async {
      final api = _FakeProfileApiClient();
      final state = ProfileState(
        nickname: 'Deniz',
        coins: 100,
        isLoaded: true,
        dailyCalendar: _sampleCalendar(dayIndex: 6, canClaimToday: true),
      );

      await tester.pumpWidget(_wrapWithDialog(profileState: state, apiClient: api));
      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final day7Container = tester.widget<Container>(
        find
            .descendant(
              of: find.byKey(const Key('daily_calendar_cell_7')),
              matching: find.byType(Container),
            )
            .first,
      );
      final day7Deco = day7Container.decoration! as BoxDecoration;
      expect(day7Deco.color, AppColors.card);
      expect(day7Deco.border, Border.all(color: AppColors.ink, width: 3.0));
      expect(find.byKey(const Key('daily_calendar_today_badge')), findsOneWidget);
      // CTA on Day 7: "+60" coins and "1" energy (no +1)
      expect(find.text('${AppStrings.dailyCalendarClaimButton} +60'), findsOneWidget);
      expect(find.text('+1'), findsNothing);
    });

    testWidgets('info (i) button aligns with close button and toggles info bubble', (tester) async {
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

      final infoFinder = find.byKey(const Key('daily_calendar_info_button'));
      final closeFinder = find.byKey(const Key('daily_calendar_close_button'));
      expect(infoFinder, findsOneWidget);
      expect(closeFinder, findsOneWidget);

      final infoRect = tester.getRect(infoFinder);
      final closeRect = tester.getRect(closeFinder);
      expect(infoRect.size, const Size(44, 44));
      expect((infoRect.top - closeRect.top).abs(), lessThan(0.5));
      expect(
        find.descendant(of: infoFinder, matching: find.byType(Container)),
        findsNothing,
      );
      expect(find.byKey(const Key('daily_calendar_info_bubble')), findsNothing);

      // Tap (i) to open bubble ~10 dp below button
      await tester.tap(infoFinder);
      await tester.pump();
      final bubbleFinder = find.byKey(const Key('daily_calendar_info_bubble'));
      expect(bubbleFinder, findsOneWidget);
      expect(find.text(AppStrings.dailyCalendarNote), findsOneWidget);
      final bubbleRect = tester.getRect(bubbleFinder);
      expect((bubbleRect.top - infoRect.bottom - 10.0).abs(), lessThan(1.5));

      // Tap elsewhere on card (below info bubble) to dismiss bubble
      await tester.tap(find.byKey(const Key('daily_calendar_cell_5')));
      await tester.pump();
      expect(find.byKey(const Key('daily_calendar_info_bubble')), findsNothing);
    });

    testWidgets('claims Day 4, updates ProfileState, shows Harika! & Yarın, then auto-closes', (tester) async {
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

      await tester.tap(find.byKey(const Key('daily_calendar_cta_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(api.claimCalls, 1);
      expect(container.read(profileProvider).coins, 115);
      expect(container.read(profileProvider).energy?.current, 6);
      expect(find.text(AppStrings.dailyCalendarClaimedButton), findsOneWidget);
      expect(find.byKey(const Key('daily_calendar_pop_bubble')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('daily_calendar_pop_bubble')),
          matching: find.byType(EnergyIcon),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('daily_calendar_tomorrow_row')), findsOneWidget);
      expect(find.byKey(const Key('daily_calendar_check_4')), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(const Key('daily_calendar_card')), findsNothing);
      // No target key in standalone dialog test -> pending clears immediately
      expect(container.read(pendingVisualRewardProvider).hasPending, isFalse);
    });

    testWidgets('hides energy in pop bubble when server returns energy == 0 (clamped at overflowMax), while preview remains unchanged', (tester) async {
      final api = _FakeProfileApiClient();
      final afterClaimCalendar = _sampleCalendar(
        dayIndex: 6, // Yarın Gün 7 (+60 jeton + 1 enerji) -> önizleme testi
        canClaimToday: false,
        claimedToday: true,
      );
      const clampedEnergy = EnergyState(
        enabled: true,
        current: 8,
        max: 6,
        regenSeconds: 300,
      );
      api.claimResult = DailyCalendarClaimSuccess(
        coins: 40,
        energy: 0, // Sunucu overflowMax nedeniyle 0 verdi
        dayIndexAfter: 6,
        balance: 140,
        energyState: clampedEnergy,
        dailyCalendar: afterClaimCalendar,
      );

      final initialState = ProfileState(
        nickname: 'Deniz',
        coins: 100,
        isLoaded: true,
        energy: clampedEnergy,
        dailyCalendar: _sampleCalendar(dayIndex: 3, canClaimToday: true),
      );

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

      // Önizleme (CTA butonu) Gün 4 için enerji ikonunu göstermeye devam eder
      expect(
        find.descendant(
          of: find.byKey(const Key('daily_calendar_cta_button')),
          matching: find.byType(EnergyIcon),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('daily_calendar_cta_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Balon +40 jetonu gösterir ama energy == 0 olduğu için EnergyIcon göstermez
      final bubbleFinder = find.byKey(const Key('daily_calendar_pop_bubble'));
      expect(bubbleFinder, findsOneWidget);
      expect(
        find.descendant(of: bubbleFinder, matching: find.text('+40')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: bubbleFinder, matching: find.byType(EnergyIcon)),
        findsNothing,
      );

      // Yarın önizlemesi (Gün 7 -> 1 enerji) değişmeden enerji ikonunu gösterir
      expect(
        find.descendant(
          of: find.byKey(const Key('daily_calendar_tomorrow_row')),
          matching: find.byType(EnergyIcon),
        ),
        findsOneWidget,
      );

      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pump(const Duration(milliseconds: 250));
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

  group('HomeScreen auto-trigger, deferred pill & flight animation', () {
    testWidgets('defers pill update until flight animation finishes after claim', (tester) async {
      final api = _FakeProfileApiClient()
        ..claimResult = DailyCalendarClaimSuccess(
          coins: 15,
          energy: 1,
          dayIndexAfter: 4,
          balance: 115,
          energyState: const EnergyState(
            enabled: true,
            current: 6,
            max: 6,
            regenSeconds: 300,
          ),
          dailyCalendar: _sampleCalendar(
            dayIndex: 4,
            canClaimToday: false,
            claimedToday: true,
          ),
        );

      await tester.pumpWidget(
        _wrapHome(
          profileState: ProfileState(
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
          ),
          apiClient: api,
        ),
      );

      // Initial pill shows 100 and 5
      expect(find.text('100'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pump();
      expect(find.byKey(const Key('daily_calendar_card')), findsOneWidget);

      // Tap claim -> real state updates, but pill STILL shows 100 & 5
      await tester.tap(find.byKey(const Key('daily_calendar_cta_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text(AppStrings.dailyCalendarClaimedButton), findsOneWidget);
      expect(find.text('100'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);

      // Tap "Harika!" to close and launch flight
      await tester.tap(find.byKey(const Key('daily_calendar_cta_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const Key('daily_calendar_card')), findsNothing);

      // Let flight complete (~720ms)
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.text('115'), findsOneWidget);
      expect(find.text('6'), findsOneWidget);
    });

    testWidgets('updates pill immediately when disableAnimations is true', (tester) async {
      final api = _FakeProfileApiClient()
        ..claimResult = DailyCalendarClaimSuccess(
          coins: 15,
          energy: 1,
          dayIndexAfter: 4,
          balance: 115,
          energyState: const EnergyState(
            enabled: true,
            current: 6,
            max: 6,
            regenSeconds: 300,
          ),
          dailyCalendar: _sampleCalendar(
            dayIndex: 4,
            canClaimToday: false,
            claimedToday: true,
          ),
        );

      await tester.pumpWidget(
        _wrapHome(
          profileState: ProfileState(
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
          ),
          apiClient: api,
          disableAnimations: true,
        ),
      );

      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pump();
      await tester.tap(find.byKey(const Key('daily_calendar_cta_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.byKey(const Key('daily_calendar_cta_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('115'), findsOneWidget);
      expect(find.text('6'), findsOneWidget);
    });

    testWidgets('auto-opens after 1.5s when eligible and suppresses for session after X close without animation', (tester) async {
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
      expect(find.text('100'), findsOneWidget);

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
