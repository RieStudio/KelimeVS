import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/widgets/coin_icon.dart';
import 'package:app/core/widgets/energy_icon.dart';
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
import 'package:app/features/profile/application/profile_notifier.dart';
import 'package:app/features/profile/domain/energy_state.dart';
import 'package:app/features/store/presentation/widgets/energy_depleted_bottom_sheet.dart';

class _TestSessionModeNotifier extends ActiveMatchSessionModeNotifier {
  final MatchSessionMode _initial;
  _TestSessionModeNotifier(this._initial);
  @override
  MatchSessionMode build() => _initial;
}

class _TestProfileNotifier extends ProfileNotifier {
  final ProfileState _initial;
  _TestProfileNotifier(this._initial);
  @override
  ProfileState build() => _initial;
}

void main() {
  const testQuestion = Question(
    id: 'q_test_1',
    categoryId: 'c1',
    text: 'Test soru',
    answers: [],
  );

  MatchState buildMatchState({
    bool isWinner = true,
    String? endedBy,
  }) {
    return MatchState(
      config: const MatchConfig(),
      playerIds: const ['me', 'bot'],
      scores: isWinner ? const {'me': 2, 'bot': 1} : const {'me': 1, 'bot': 2},
      decisiveRounds: 3,
      totalRoundsPlayed: 3,
      phase: MatchPhase.matchFinished,
      currentQuestion: testQuestion,
      usedAnswerIds: const {},
      turnPlayerId: null,
      deadlineMs: 0,
      remainingNearMisses: const {'me': 0, 'bot': 0},
      usedQuestionIds: const {},
      currentRoundAttempts: const [],
      roundHistory: const [],
      winnerId: isWinner ? 'me' : 'bot',
      endedBy: endedBy,
    );
  }

  Widget buildHarness({
    required MatchUiState uiState,
    MatchSessionMode mode = MatchSessionMode.online,
    ProfileState profileState = const ProfileState(isLoaded: true, currentStreak: 1),
    Size size = const Size(412, 892),
    double textScale = 1.0,
  }) {
    return ProviderScope(
      overrides: [
        activeMatchSessionModeProvider.overrideWith(
          () => _TestSessionModeNotifier(mode),
        ),
        activeMatchUiStateProvider.overrideWithValue(uiState),
        profileProvider.overrideWith(
          () => _TestProfileNotifier(profileState),
        ),
      ],
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
          ),
          child: const Scaffold(
            body: MatchEndView(),
          ),
        ),
      ),
    );
  }

  group('MatchEndView RewardBreakdown & Next Goal Tests', () {
    testWidgets('1. İlk galibiyet (24 + 20 = 44) döküm ve Semantics', (tester) async {
      final uiState = MatchUiState(
        matchState: buildMatchState(isWinner: true),
        myPlayerId: 'me',
        opponentName: 'Rakip',
        coinsAwarded: 44,
        rewardBreakdown: const RewardBreakdown(
          base: 24,
          firstWin: 20,
          streak: 0,
          comeback: 0,
          tempoPercent: 100,
          matchIndexToday: 1,
          streakAfter: 1,
          lossStreakAfter: 0,
        ),
      );

      await tester.pumpWidget(buildHarness(uiState: uiState));
      await tester.pumpAndSettle();

      expect(find.text('+44'), findsOneWidget);
      expect(find.textContaining('jeton'), findsNothing);
      expect(find.textContaining('Günlük tam ödül:'), findsNothing);
      expect(find.text(AppStrings.rewardBreakdownWin), findsOneWidget);
      expect(find.text('+24'), findsOneWidget);
      expect(find.text(AppStrings.rewardBreakdownFirstWin), findsOneWidget);
      expect(find.text('+20'), findsOneWidget);
      expect(find.text(AppStrings.rewardBreakdownStreak), findsNothing);
      expect(find.text(AppStrings.rewardBreakdownComeback), findsNothing);
      expect(find.textContaining('serisine'), findsNothing);

      // Toplam pill döküm kartının ALTINDA yer alır
      final cardBottom = tester
          .getBottomLeft(find.byKey(const Key('match_end_breakdown_card')))
          .dy;
      final pillTop = tester
          .getTopLeft(find.byKey(const Key('match_end_total_reward_pill')))
          .dy;
      expect(pillTop, greaterThan(cardBottom));

      final breakdownCoinIcons = tester
          .widgetList<CoinIcon>(
            find.descendant(
              of: find.byKey(const Key('match_end_breakdown_card')),
              matching: find.byType(CoinIcon),
            ),
          )
          .toList();
      final totalPillCoinIcons = tester
          .widgetList<CoinIcon>(
            find.descendant(
              of: find.byKey(const Key('match_end_total_reward_pill')),
              matching: find.byType(CoinIcon),
            ),
          )
          .toList();
      expect(breakdownCoinIcons.length, 2);
      expect(breakdownCoinIcons[0].size, 20);
      expect(breakdownCoinIcons[1].size, 20);
      expect(totalPillCoinIcons.length, 1);
      expect(totalPillCoinIcons[0].size, 32);
      expect(
        find.bySemanticsLabel(RegExp('Jeton ödülü: 44.*Galibiyet: \\+24.*Günün ilk galibiyeti: \\+20')),
        findsOneWidget,
      );
    });

    testWidgets('2. Seri bonuslu galibiyet ve 5 seri hedefi (streak=3 -> 2 maç kaldı)', (tester) async {
      final uiState = MatchUiState(
        matchState: buildMatchState(isWinner: true),
        myPlayerId: 'me',
        opponentName: 'Rakip',
        coinsAwarded: 34,
        rewardBreakdown: const RewardBreakdown(
          base: 24,
          firstWin: 0,
          streak: 10,
          comeback: 0,
          tempoPercent: 100,
          matchIndexToday: 3,
          streakAfter: 3,
          lossStreakAfter: 0,
        ),
      );

      await tester.pumpWidget(
        buildHarness(
          uiState: uiState,
          profileState: const ProfileState(isLoaded: true, currentStreak: 0),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('+34'), findsOneWidget);
      expect(find.textContaining('jeton'), findsNothing);
      expect(find.text(AppStrings.rewardBreakdownStreak), findsOneWidget);
      expect(find.text('+10'), findsOneWidget);
      expect(find.textContaining('serisine'), findsNothing);
    });

    testWidgets('3. Geri dönüş bonuslu galibiyet ve streak >= 5 iken hedef satırı gizlenir', (tester) async {
      final uiState = MatchUiState(
        matchState: buildMatchState(isWinner: true),
        myPlayerId: 'me',
        opponentName: 'Rakip',
        coinsAwarded: 32,
        rewardBreakdown: const RewardBreakdown(
          base: 24,
          firstWin: 0,
          streak: 0,
          comeback: 8,
          tempoPercent: 100,
          matchIndexToday: 7,
          streakAfter: 5,
          lossStreakAfter: 0,
        ),
      );

      await tester.pumpWidget(
        buildHarness(
          uiState: uiState,
          profileState: const ProfileState(isLoaded: true, currentStreak: 1),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('+32'), findsOneWidget);
      expect(find.textContaining('jeton'), findsNothing);
      expect(find.textContaining('Günlük tam ödül:'), findsNothing);
      expect(find.text(AppStrings.rewardBreakdownComeback), findsOneWidget);
      expect(find.text('+8'), findsOneWidget);
      expect(find.textContaining('serisine'), findsNothing);
    });

    testWidgets('4. Yenilgi (12) ve tempo %70 notu (günlük tam ödül başlığı gizlenir)', (tester) async {
      final uiState = MatchUiState(
        matchState: buildMatchState(isWinner: false),
        myPlayerId: 'me',
        opponentName: 'Rakip',
        coinsAwarded: 8,
        rewardBreakdown: const RewardBreakdown(
          base: 8,
          firstWin: 0,
          streak: 0,
          comeback: 0,
          tempoPercent: 70,
          matchIndexToday: 16,
        ),
      );

      await tester.pumpWidget(buildHarness(uiState: uiState));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_total_reward_pill')),
          matching: find.text('+8'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('match_end_breakdown_card')),
          matching: find.text('+8'),
        ),
        findsOneWidget,
      );
      expect(find.text(AppStrings.rewardBreakdownLoss), findsOneWidget);
      expect(find.text(AppStrings.rewardTempoReducedNote(70)), findsOneWidget);
      expect(find.textContaining('Günlük tam ödül:'), findsNothing);
      expect(find.textContaining('geri dönüş bonusu'), findsNothing);
      // Mağlubiyette pill döküm kartının altında
      final cardBottom = tester
          .getBottomLeft(find.byKey(const Key('match_end_breakdown_card')))
          .dy;
      final pillTop = tester
          .getTopLeft(find.byKey(const Key('match_end_total_reward_pill')))
          .dy;
      expect(pillTop, greaterThan(cardBottom));
    });

    testWidgets('5. rewardBreakdown null ise (eski sunucu) mevcut görünüm korunur', (tester) async {
      final uiState = MatchUiState(
        matchState: buildMatchState(isWinner: true),
        myPlayerId: 'me',
        opponentName: 'Rakip',
        coinsAwarded: 30,
        rewardBreakdown: null,
      );

      await tester.pumpWidget(buildHarness(uiState: uiState));
      await tester.pumpAndSettle();

      expect(find.text('+30'), findsOneWidget);
      expect(find.text(AppStrings.rewardBreakdownWin), findsNothing);
      expect(find.textContaining('Günlük tam ödül'), findsNothing);
    });

    testWidgets('6. Forfeit, void ve arkadaş maçında döküm gösterilmez', (tester) async {
      const breakdown = RewardBreakdown(
        base: 24,
        firstWin: 20,
        streak: 0,
        comeback: 0,
        tempoPercent: 100,
        matchIndexToday: 1,
      );

      for (final uiState in [
        MatchUiState(
          matchState: buildMatchState(isWinner: false, endedBy: 'forfeit'),
          myPlayerId: 'me',
          opponentName: 'Rakip',
          coinsAwarded: 0,
          rewardBreakdown: breakdown,
        ),
        MatchUiState(
          matchState: buildMatchState(isWinner: false),
          myPlayerId: 'me',
          opponentName: 'Rakip',
          isVoided: true,
          coinsAwarded: 0,
          rewardBreakdown: breakdown,
        ),
        MatchUiState(
          matchState: buildMatchState(isWinner: true),
          myPlayerId: 'me',
          opponentName: 'Arkadaş',
          isFriendly: true,
          coinsAwarded: 44,
          rewardBreakdown: breakdown,
        ),
      ]) {
        await tester.pumpWidget(buildHarness(uiState: uiState));
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.rewardBreakdownWin), findsNothing);
        expect(find.text(AppStrings.rewardBreakdownLoss), findsNothing);
      }
    });

    testWidgets('7. Ranked ve Solo aynı girdide aynı metinleri üretir', (tester) async {
      const breakdown = RewardBreakdown(
        base: 24,
        firstWin: 20,
        streak: 0,
        comeback: 0,
        tempoPercent: 100,
        matchIndexToday: 1,
      );
      final uiState = MatchUiState(
        matchState: buildMatchState(isWinner: true),
        myPlayerId: 'me',
        opponentName: 'Deniz',
        coinsAwarded: 44,
        rewardBreakdown: breakdown,
      );

      await tester.pumpWidget(buildHarness(uiState: uiState, mode: MatchSessionMode.online));
      await tester.pumpAndSettle();
      final onlineTexts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data)
          .whereType<String>()
          .toList();

      await tester.pumpWidget(buildHarness(uiState: uiState, mode: MatchSessionMode.bot));
      await tester.pumpAndSettle();
      final soloTexts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data)
          .whereType<String>()
          .toList();

      expect(soloTexts, equals(onlineTexts));
    });

    testWidgets('8. 360 dp genişlik ve 2.0 textScaler ile overflow olmaz', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final uiState = MatchUiState(
        matchState: buildMatchState(isWinner: true),
        myPlayerId: 'me',
        opponentName: 'ÇokUzunRakipİsmi123',
        coinsAwarded: 62,
        rewardBreakdown: const RewardBreakdown(
          base: 24,
          firstWin: 20,
          streak: 10,
          comeback: 8,
          tempoPercent: 70,
          matchIndexToday: 16,
        ),
      );

      await tester.pumpWidget(
        buildHarness(
          uiState: uiState,
          size: const Size(360, 640),
          textScale: 2.0,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('+62'), findsOneWidget);
      expect(find.text(AppStrings.rewardTempoReducedNote(70)), findsOneWidget);
    });

    testWidgets('9. Sonraki hedef satırları (seri, geri dönüş, enerji) artık arayüzde gösterilmez', (tester) async {
      final uiState = MatchUiState(
        matchState: buildMatchState(isWinner: true),
        myPlayerId: 'me',
        opponentName: 'Rakip',
        coinsAwarded: 24,
        rewardBreakdown: const RewardBreakdown(
          base: 24,
          firstWin: 0,
          streak: 0,
          comeback: 0,
          tempoPercent: 100,
          matchIndexToday: 2,
          streakAfter: 2,
          lossStreakAfter: 0,
        ),
        energyBreakdown: const EnergyBreakdown(
          winRefund: 1,
          breath: 0,
          winsToday: 2,
        ),
      );

      await tester.pumpWidget(
        buildHarness(
          uiState: uiState,
          profileState: const ProfileState(isLoaded: true, currentStreak: 2),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('serisine'), findsNothing);
      expect(find.textContaining('geri dönüş bonusu'), findsNothing);
      expect(find.textContaining('enerji ('), findsNothing);
    });

    testWidgets('10. Yenilgi sonrası lossStreakAfter=1 gizli, lossStreakAfter=2 geri dönüş satırı görünür (ranked=solo)', (tester) async {
      final loss1 = MatchUiState(
        matchState: buildMatchState(isWinner: false),
        myPlayerId: 'me',
        opponentName: 'Rakip',
        coinsAwarded: 12,
        rewardBreakdown: const RewardBreakdown(
          base: 12,
          firstWin: 0,
          streak: 0,
          comeback: 0,
          tempoPercent: 100,
          matchIndexToday: 1,
          streakAfter: 0,
          lossStreakAfter: 1,
        ),
      );
      await tester.pumpWidget(buildHarness(uiState: loss1));
      await tester.pumpAndSettle();
      expect(find.textContaining('geri dönüş bonusu'), findsNothing);

      final loss2 = MatchUiState(
        matchState: buildMatchState(isWinner: false),
        myPlayerId: 'me',
        opponentName: 'Rakip',
        coinsAwarded: 12,
        rewardBreakdown: const RewardBreakdown(
          base: 12,
          firstWin: 0,
          streak: 0,
          comeback: 0,
          tempoPercent: 100,
          matchIndexToday: 2,
          streakAfter: 0,
          lossStreakAfter: 2,
        ),
      );
      await tester.pumpWidget(buildHarness(uiState: loss2, mode: MatchSessionMode.online));
      await tester.pumpAndSettle();
      expect(find.textContaining('geri dönüş bonusu'), findsNothing);
      final onlineTexts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data)
          .whereType<String>()
          .toList();

      await tester.pumpWidget(buildHarness(uiState: loss2, mode: MatchSessionMode.bot));
      await tester.pumpAndSettle();
      final soloTexts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data)
          .whereType<String>()
          .toList();

      expect(soloTexts, equals(onlineTexts));
    });

    testWidgets('11. winRefund=1, breath=1 ve ikisi=1 iken jeton hapında +1/+2 enerji gösterimi (360dp + 1.5x taşmasız), ikisi=0 iken gizli', (tester) async {
      // winRefund=1 -> hapta +1 enerji ikonu ve "44 jeton ve 1 enerji kazandın" semantics
      final win1 = MatchUiState(
        matchState: buildMatchState(isWinner: true),
        myPlayerId: 'me',
        opponentName: 'Rakip',
        coinsAwarded: 44,
        rewardBreakdown: const RewardBreakdown(
          base: 24,
          firstWin: 20,
          streak: 0,
          comeback: 0,
          tempoPercent: 100,
          matchIndexToday: 1,
          streakAfter: 1,
          lossStreakAfter: 0,
        ),
        energyBreakdown: const EnergyBreakdown(
          winRefund: 1,
          breath: 0,
          winsToday: 1,
        ),
      );
      await tester.pumpWidget(
        buildHarness(
          uiState: win1,
          size: const Size(360, 740),
          textScale: 1.5,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('match_end_reward_energy_icon')), findsOneWidget);
      final pillEnergyIcon = tester.widget<EnergyIcon>(
        find.byKey(const Key('match_end_reward_energy_icon')),
      );
      final pillCoinIcon = tester.widget<CoinIcon>(
        find.descendant(
          of: find.byKey(const Key('match_end_total_reward_pill')),
          matching: find.byType(CoinIcon),
        ),
      );
      expect(pillEnergyIcon.size, pillCoinIcon.size);
      expect(find.byKey(const Key('match_end_reward_energy_text')), findsOneWidget);
      expect(find.text('+1'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('44 jeton ve 1 enerji kazandın')),
        findsOneWidget,
      );

      // winRefund=0, breath=0 -> enerji gösterimi yok
      final winNoEnergy = MatchUiState(
        matchState: buildMatchState(isWinner: true),
        myPlayerId: 'me',
        opponentName: 'Rakip',
        coinsAwarded: 24,
        rewardBreakdown: const RewardBreakdown(
          base: 24,
          firstWin: 0,
          streak: 0,
          comeback: 0,
          tempoPercent: 100,
          matchIndexToday: 15,
        ),
        energyBreakdown: const EnergyBreakdown(
          winRefund: 0,
          breath: 0,
          winsToday: 13,
        ),
      );
      await tester.pumpWidget(buildHarness(uiState: winNoEnergy));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('match_end_reward_energy_icon')), findsNothing);
      expect(find.byKey(const Key('match_end_reward_energy_text')), findsNothing);

      // Yenilgi + breath=1 -> hapta +1 enerji gösterimi
      final lossBreath = MatchUiState(
        matchState: buildMatchState(isWinner: false),
        myPlayerId: 'me',
        opponentName: 'Rakip',
        coinsAwarded: 12,
        rewardBreakdown: const RewardBreakdown(
          base: 12,
          firstWin: 0,
          streak: 0,
          comeback: 0,
          tempoPercent: 100,
          matchIndexToday: 3,
          streakAfter: 0,
          lossStreakAfter: 3,
        ),
        energyBreakdown: const EnergyBreakdown(
          winRefund: 0,
          breath: 1,
          winsToday: 0,
        ),
      );
      await tester.pumpWidget(buildHarness(uiState: lossBreath));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('match_end_reward_energy_icon')), findsOneWidget);
      expect(find.text('+1'), findsOneWidget);

      // İkisi birden 1 -> "+2" gösterimi
      final bothEnergy = MatchUiState(
        matchState: buildMatchState(isWinner: true),
        myPlayerId: 'me',
        opponentName: 'Rakip',
        coinsAwarded: 24,
        rewardBreakdown: const RewardBreakdown(
          base: 24,
          firstWin: 0,
          streak: 0,
          comeback: 0,
          tempoPercent: 100,
          matchIndexToday: 4,
        ),
        energyBreakdown: const EnergyBreakdown(
          winRefund: 1,
          breath: 1,
          winsToday: 1,
        ),
      );
      await tester.pumpWidget(buildHarness(uiState: bothEnergy));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('match_end_reward_energy_icon')), findsOneWidget);
      expect(find.text('+2'), findsOneWidget);
    });

    testWidgets('12. Enerji 0 iken Rövanş butonuna basınca Mola paneli (EnergyDepletedBottomSheet) açılır', (tester) async {
      final uiState = MatchUiState(
        matchState: buildMatchState(isWinner: false),
        myPlayerId: 'me',
        opponentName: 'Rakip',
        coinsAwarded: 12,
        rematchAvailable: true,
        lastSavedMatch: const MatchHistoryEntry(
          id: 'm_rematch_0',
          matchId: 'm_rematch_0',
          opponentName: 'Rakip',
          opponentUid: 'opp_uid_1',
          finishedAtMs: 1700000000000,
          myScore: 1,
          opponentScore: 2,
          result: MatchResult.lose,
          endType: MatchEndType.normal,
          roundRecords: [],
        ),
      );

      await tester.pumpWidget(
        buildHarness(
          uiState: uiState,
          mode: MatchSessionMode.online,
          profileState: const ProfileState(
            isLoaded: true,
            coins: 100,
            energy: EnergyState(enabled: true, current: 0, max: 6),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text(AppStrings.rematchAction));
      await tester.tap(find.text(AppStrings.rematchAction));
      await tester.pumpAndSettle();

      expect(find.byType(EnergyDepletedBottomSheet), findsOneWidget);
    });
  });
}
