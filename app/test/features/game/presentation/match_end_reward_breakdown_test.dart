import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/core/strings/app_strings.dart';
import 'package:app/features/game/application/match_providers.dart';
import 'package:app/features/game/application/match_session.dart';
import 'package:app/features/game/application/match_ui_state.dart';
import 'package:app/features/game/domain/energy_breakdown.dart';
import 'package:app/features/game/domain/match/match_config.dart';
import 'package:app/features/game/domain/match/match_state.dart';
import 'package:app/features/game/domain/models.dart';
import 'package:app/features/game/domain/reward_breakdown.dart';
import 'package:app/features/game/presentation/match_end_view.dart';
import 'package:app/features/profile/application/profile_notifier.dart';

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

      expect(find.text(AppStrings.coinReward(44)), findsOneWidget);
      expect(find.text(AppStrings.rewardDailyFullProgress(1, 15)), findsOneWidget);
      expect(find.text(AppStrings.rewardBreakdownWin), findsOneWidget);
      expect(find.text('+24'), findsOneWidget);
      expect(find.text(AppStrings.rewardBreakdownFirstWin), findsOneWidget);
      expect(find.text('+20'), findsOneWidget);
      expect(find.text(AppStrings.rewardBreakdownStreak), findsNothing);
      expect(find.text(AppStrings.rewardBreakdownComeback), findsNothing);
      expect(find.text(AppStrings.rewardNextGoalStreak3(2, 10)), findsOneWidget);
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

      expect(find.text(AppStrings.coinReward(34)), findsOneWidget);
      expect(find.text(AppStrings.rewardBreakdownStreak), findsOneWidget);
      expect(find.text('+10'), findsOneWidget);
      expect(find.text(AppStrings.rewardNextGoalStreak5(2, 15)), findsOneWidget);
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

      expect(find.text(AppStrings.coinReward(32)), findsOneWidget);
      expect(find.text(AppStrings.rewardDailyFullProgress(7, 15)), findsOneWidget);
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

      expect(find.text(AppStrings.coinReward(8)), findsOneWidget);
      expect(find.text(AppStrings.rewardBreakdownLoss), findsOneWidget);
      expect(find.text('+8'), findsOneWidget);
      expect(find.text(AppStrings.rewardTempoReducedNote(70)), findsOneWidget);
      expect(find.textContaining('Günlük tam ödül:'), findsNothing);
      expect(find.textContaining('geri dönüş bonusu'), findsNothing);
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

      expect(find.text(AppStrings.coinReward(30)), findsOneWidget);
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
      expect(find.text(AppStrings.coinReward(62)), findsOneWidget);
      expect(find.text(AppStrings.rewardTempoReducedNote(70)), findsOneWidget);
    });

    testWidgets('9. streakAfter 0..5 için doğru hedef satırı (profil serisinden bağımsız), alan yoksa gizli', (tester) async {
      final cases = <int, String?>{
        0: AppStrings.rewardNextGoalStreak3(3, 10),
        1: AppStrings.rewardNextGoalStreak3(2, 10),
        2: AppStrings.rewardNextGoalStreak3(1, 10),
        3: AppStrings.rewardNextGoalStreak5(2, 15),
        4: AppStrings.rewardNextGoalStreak5(1, 15),
        5: null,
      };

      for (final entry in cases.entries) {
        final uiState = MatchUiState(
          matchState: buildMatchState(isWinner: true),
          myPlayerId: 'me',
          opponentName: 'Rakip',
          coinsAwarded: 24,
          rewardBreakdown: RewardBreakdown(
            base: 24,
            firstWin: 0,
            streak: 0,
            comeback: 0,
            tempoPercent: 100,
            matchIndexToday: 2,
            streakAfter: entry.key,
            lossStreakAfter: 0,
          ),
        );

        await tester.pumpWidget(
          buildHarness(
            uiState: uiState,
            profileState: const ProfileState(isLoaded: true, currentStreak: 2),
          ),
        );
        await tester.pumpAndSettle();

        if (entry.value != null) {
          expect(find.text(entry.value!), findsOneWidget);
        } else {
          expect(find.textContaining('serisine'), findsNothing);
        }
      }

      // Eski sunucu (streakAfter yok) -> profilde currentStreak=2 olsa bile hedef satırı gizlenir
      final legacyState = MatchUiState(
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
        ),
      );
      await tester.pumpWidget(
        buildHarness(
          uiState: legacyState,
          profileState: const ProfileState(isLoaded: true, currentStreak: 2),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('serisine'), findsNothing);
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
      expect(find.text(AppStrings.rewardComebackNextWin(8)), findsOneWidget);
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

    testWidgets('11. winRefund ve breath çipleri, enerji hedefi (winsToday 1..4+), öncelik ve tempo ölçekli bonus', (tester) async {
      // 1. galibiyet -> winRefund=1 çip + seri hedefi (1.) + 4. galibiyet enerji hedefi (2.)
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
      await tester.pumpWidget(buildHarness(uiState: win1));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.energyBreakdownWinRefund), findsOneWidget);
      expect(find.text(AppStrings.rewardNextGoalStreak3(2, 10)), findsOneWidget);
      expect(find.text(AppStrings.rewardNextGoalEnergyRefund(4, 3)), findsOneWidget);

      // winsToday=4 -> enerji hedefi kalmaz; matchIndexToday=15 -> sonraki maç 16. (%70) -> streak3Bonus 10 -> +7
      final winTempo = MatchUiState(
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
          streakAfter: 2,
          lossStreakAfter: 0,
        ),
        energyBreakdown: const EnergyBreakdown(
          winRefund: 1,
          breath: 0,
          winsToday: 4,
        ),
      );
      await tester.pumpWidget(buildHarness(uiState: winTempo));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.rewardNextGoalStreak3(1, 7)), findsOneWidget);
      expect(find.textContaining('enerji ('), findsNothing);

      // Yenilgi + breath=1 -> "+1 enerji hediye" çipi görünür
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
      expect(find.text(AppStrings.energyBreakdownBreath), findsOneWidget);
      expect(find.text(AppStrings.rewardComebackNextWin(8)), findsOneWidget);
    });
  });
}
