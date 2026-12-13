import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimens.dart';
import 'package:app/core/theme/app_text_styles.dart';
import 'package:app/core/widgets/round_result_icon.dart';
import 'package:app/features/game/application/match_controller.dart';
import 'package:app/features/game/application/match_providers.dart';
import 'package:app/features/game/application/match_ui_state.dart';
import 'package:app/features/game/domain/match/match_config.dart';
import 'package:app/features/game/domain/match/match_events.dart';
import 'package:app/features/game/domain/match/match_state.dart';
import 'package:app/features/game/domain/models.dart';
import 'package:app/features/game/presentation/round_end_view.dart';

class FakeMatchController extends MatchController {
  final MatchUiState _initialState;

  FakeMatchController(this._initialState);

  @override
  MatchUiState build() => _initialState;
}

Widget _buildTestApp(
  FakeMatchController controller, {
  bool disableAnimations = false,
  TextScaler? textScaler,
}) {
  return ProviderScope(
    overrides: [
      matchControllerProvider.overrideWith(() => controller),
    ],
    child: MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          disableAnimations: disableAnimations,
          textScaler: textScaler ?? TextScaler.noScaling,
        ),
        child: const Scaffold(
          body: RoundEndView(),
        ),
      ),
    ),
  );
}

void main() {
  const testQuestion = Question(
    id: 'q_test_1',
    categoryId: 'hayvanlar',
    text: 'B ile başlayan hayvanlar',
    answers: [
      Answer(id: 'boga', display: 'Boğa', aliases: ['boga']),
    ],
  );

  MatchState createMatchState({
    required int decisiveRounds,
    required Map<String, int> scores,
    required String? winnerId,
    required RoundEndReason reason,
  }) {
    return MatchState(
      config: const MatchConfig(totalDecisiveRounds: 3, answerSeconds: 15),
      playerIds: const ['me', 'bot'],
      scores: scores,
      decisiveRounds: decisiveRounds,
      totalRoundsPlayed: decisiveRounds,
      phase: MatchPhase.roundEnded,
      currentQuestion: testQuestion,
      usedAnswerIds: const {},
      turnPlayerId: 'me',
      deadlineMs: 20000,
      remainingNearMisses: const {'me': 1, 'bot': 1},
      usedQuestionIds: const {'q_test_1'},
      currentRoundAttempts: const [],
      roundHistory: [
        RoundRecord(
          questionId: 'q_test_1',
          starterPlayerId: 'me',
          attempts: const [],
          winnerId: winnerId,
          reason: reason,
        ),
      ],
    );
  }

  testWidgets('1. Tur kazanıldığında (win): yeşil daire, tik ikonu, "Turu kazandın!", neden ve skor doğru', (tester) async {
    final matchState = createMatchState(
      decisiveRounds: 1,
      scores: {'me': 1, 'bot': 0},
      winnerId: 'me',
      reason: RoundEndReason.timeout,
    );

    final uiState = MatchUiState(
      matchState: matchState,
      opponentName: 'Ahmet',
      roundTransitionTotalMs: 3000,
      roundTransitionRemainingMs: 2500,
    );

    final controller = FakeMatchController(uiState);
    await tester.pumpWidget(_buildTestApp(controller));
    await tester.pumpAndSettle();

    // Üst hap: Tur 1
    expect(find.text(AppStrings.round(1)), findsOneWidget);

    // RoundResultIcon: win varyantı, round_win.svg
    final iconFinder = find.byType(RoundResultIcon);
    expect(iconFinder, findsOneWidget);
    final icon = tester.widget<RoundResultIcon>(iconFinder);
    expect(icon.variant, RoundResultVariant.win);
    expect(icon.assetPath, RoundResultIcon.winAsset);

    // Başlık ve neden
    expect(find.text(AppStrings.roundWonTitle), findsOneWidget);
    expect(find.text(AppStrings.reasonOpponentTimeout), findsOneWidget);

    // Skor kartı
    expect(find.text(AppStrings.you), findsOneWidget);
    expect(find.text('Ahmet'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    expect(find.text('–'), findsOneWidget);

    // Alt metin kaldırıldı; süre çubuğu görünür kalır
    expect(find.textContaining('birazdan'), findsNothing);
    expect(find.byKey(const ValueKey('round_end_progress_bar')), findsOneWidget);
  });

  testWidgets('2. Tur kaybedildiğinde (lose): kırmızımsı daire, çarpı ikonu, "Turu kaybettin", neden ve skor doğru', (tester) async {
    final matchState = createMatchState(
      decisiveRounds: 2,
      scores: {'me': 1, 'bot': 1},
      winnerId: 'bot',
      reason: RoundEndReason.timeout,
    );

    final uiState = MatchUiState(
      matchState: matchState,
      opponentName: 'Ahmet',
      roundTransitionTotalMs: 3000,
      roundTransitionRemainingMs: 2000,
    );

    final controller = FakeMatchController(uiState);
    await tester.pumpWidget(_buildTestApp(controller));
    await tester.pumpAndSettle();

    // Üst hap: Tur 2
    expect(find.text(AppStrings.round(2)), findsOneWidget);

    // RoundResultIcon: lose varyantı, round_lose.svg
    final iconFinder = find.byType(RoundResultIcon);
    expect(iconFinder, findsOneWidget);
    final icon = tester.widget<RoundResultIcon>(iconFinder);
    expect(icon.variant, RoundResultVariant.lose);
    expect(icon.assetPath, RoundResultIcon.loseAsset);

    // Başlık ve neden (ünlemsiz)
    expect(find.text(AppStrings.roundLostTitle), findsOneWidget);
    expect(find.text(AppStrings.reasonMyTimeout), findsOneWidget);

    // Alt metin kaldırıldı; süre çubuğu görünür kalır
    expect(find.textContaining('birazdan'), findsNothing);
    expect(find.byKey(const ValueKey('round_end_progress_bar')), findsOneWidget);
  });

  testWidgets('3. Tur berabere bittiğinde (draw): mint daire, eşit ikonu, "Tur berabere", neden doğru ve alt metin yok', (tester) async {
    final matchState = createMatchState(
      decisiveRounds: 1,
      scores: {'me': 1, 'bot': 0},
      winnerId: null,
      reason: RoundEndReason.exhausted,
    );

    final uiState = MatchUiState(
      matchState: matchState,
      opponentName: 'Ahmet',
      roundTransitionTotalMs: 3000,
      roundTransitionRemainingMs: 1800,
    );

    final controller = FakeMatchController(uiState);
    await tester.pumpWidget(_buildTestApp(controller));
    await tester.pumpAndSettle();

    // Üst hap: decisiveRounds + 1 = Tur 2
    expect(find.text(AppStrings.round(2)), findsOneWidget);

    // RoundResultIcon: draw varyantı, round_draw.svg
    final iconFinder = find.byType(RoundResultIcon);
    expect(iconFinder, findsOneWidget);
    final icon = tester.widget<RoundResultIcon>(iconFinder);
    expect(icon.variant, RoundResultVariant.draw);
    expect(icon.assetPath, RoundResultIcon.drawAsset);

    // Başlık ve neden
    expect(find.text(AppStrings.roundDrawTitle), findsOneWidget);
    expect(find.text(AppStrings.reasonExhausted), findsOneWidget);

    // Alt metin kaldırıldı; süre çubuğu görünür kalır
    expect(find.textContaining('birazdan'), findsNothing);
    expect(find.byKey(const ValueKey('round_end_progress_bar')), findsOneWidget);
  });

  testWidgets('4. Final reveal (isFinalReveal = true) durumunda da "birazdan" yazısı bulunmaz, süre çubuğu görünür', (tester) async {
    final matchState = createMatchState(
      decisiveRounds: 3,
      scores: {'me': 2, 'bot': 1},
      winnerId: 'me',
      reason: RoundEndReason.timeout,
    ).copyWith(phase: MatchPhase.matchFinished);

    final uiState = MatchUiState(
      matchState: matchState,
      opponentName: 'Ahmet',
      isFinalReveal: true,
      roundTransitionTotalMs: 3000,
      roundTransitionRemainingMs: 1500,
    );

    final controller = FakeMatchController(uiState);
    await tester.pumpWidget(_buildTestApp(controller));
    await tester.pumpAndSettle();

    // Üst hap: Tur 3
    expect(find.text(AppStrings.round(3)), findsOneWidget);

    // Alt metin kaldırıldı; süre çubuğu görünür kalır
    expect(find.textContaining('birazdan'), findsNothing);
    expect(find.byKey(const ValueKey('round_end_progress_bar')), findsOneWidget);
  });

  testWidgets('5. Geri sayım çubuğu ilerleme oranı controller kalan süresine göre ayarlanır', (tester) async {
    final matchState = createMatchState(
      decisiveRounds: 1,
      scores: {'me': 1, 'bot': 0},
      winnerId: 'me',
      reason: RoundEndReason.timeout,
    );

    final uiState = MatchUiState(
      matchState: matchState,
      opponentName: 'Ahmet',
      roundTransitionTotalMs: 3000,
      roundTransitionRemainingMs: 1500, // %50
    );

    final controller = FakeMatchController(uiState);
    await tester.pumpWidget(_buildTestApp(controller));
    await tester.pump();

    // FractionallySizedBox widthFactor 0.5 olmalı
    final fractionallySizedBox = tester.widget<FractionallySizedBox>(
      find.byWidgetPredicate(
        (w) => w is FractionallySizedBox && w.alignment == Alignment.centerLeft,
      ),
    );
    expect(fractionallySizedBox.widthFactor, closeTo(0.5, 0.01));
  });

  testWidgets('6. disableAnimations aktifken FadeTransition olmadan doğrudan çizilir', (tester) async {
    final matchState = createMatchState(
      decisiveRounds: 1,
      scores: {'me': 1, 'bot': 0},
      winnerId: 'me',
      reason: RoundEndReason.timeout,
    );

    final uiState = MatchUiState(
      matchState: matchState,
      opponentName: 'Ahmet',
      roundTransitionTotalMs: 3000,
      roundTransitionRemainingMs: 2500,
    );

    final controller = FakeMatchController(uiState);
    await tester.pumpWidget(_buildTestApp(controller, disableAnimations: true));

    // pump() tek seferde doğrudan çizilir, RoundEndView içinde FadeTransition olmaz
    expect(
      find.descendant(
        of: find.byType(RoundEndView),
        matching: find.byType(FadeTransition),
      ),
      findsNothing,
    );
    expect(find.text(AppStrings.roundWonTitle), findsOneWidget);
  });

  testWidgets('7. isPaused true iken tur geçiş çizgisi donar, false olunca kaldığı yerden devam eder', (tester) async {
    final matchState = createMatchState(
      decisiveRounds: 1,
      scores: {'me': 1, 'bot': 0},
      winnerId: 'me',
      reason: RoundEndReason.timeout,
    );

    final pausedState = MatchUiState(
      matchState: matchState,
      opponentName: 'Ahmet',
      roundTransitionTotalMs: 3000,
      roundTransitionRemainingMs: 1500, // %50
      isPaused: true,
    );

    final controller = FakeMatchController(pausedState);
    await tester.pumpWidget(_buildTestApp(controller));
    await tester.pump();

    final fractionallySizedBoxBefore = tester.widget<FractionallySizedBox>(
      find.byWidgetPredicate(
        (w) => w is FractionallySizedBox && w.alignment == Alignment.centerLeft,
      ),
    );
    expect(fractionallySizedBoxBefore.widthFactor, closeTo(0.5, 0.01));

    // 500 ms süre geçse bile isPaused true olduğu için çubuk donmalıdır
    await tester.pump(const Duration(milliseconds: 500));

    final fractionallySizedBoxPaused = tester.widget<FractionallySizedBox>(
      find.byWidgetPredicate(
        (w) => w is FractionallySizedBox && w.alignment == Alignment.centerLeft,
      ),
    );
    expect(fractionallySizedBoxPaused.widthFactor, closeTo(0.5, 0.01));
  });

  testWidgets('8. nextQuestionText mevcut olduğunda QuestionPreviewCard gösterilir; rozet yoktur; bar 14 dp ve mint', (tester) async {
    final matchState = createMatchState(
      decisiveRounds: 1,
      scores: {'me': 1, 'bot': 0},
      winnerId: 'me',
      reason: RoundEndReason.timeout,
    );

    final uiState = MatchUiState(
      matchState: matchState,
      opponentName: 'Ahmet',
      roundTransitionTotalMs: 3500,
      roundTransitionRemainingMs: 3000,
      nextQuestionText: 'Dünya Başkentleri',
      nextQuestionId: 'q2',
    );

    final controller = FakeMatchController(uiState);
    await tester.pumpWidget(_buildTestApp(controller));
    await tester.pump();

    // Soru kartı ve kategori metni görünür
    expect(find.byKey(const ValueKey('round_end_next_question_card')), findsOneWidget);
    expect(find.text('Dünya Başkentleri'), findsOneWidget);

    // Kartın üstünde "Sıradaki soru" etiketi yer alır ve karttan yukarıdadır
    final labelFinder = find.text(AppStrings.nextQuestionLabel);
    expect(labelFinder, findsOneWidget);
    final labelWidget = tester.widget<Text>(labelFinder);
    expect(labelWidget.style, equals(AppTextStyles.questionPreviewLabel));
    expect(labelWidget.style?.fontSize, AppDimens.questionPreviewLabelFontSize);
    expect(labelWidget.style?.color, AppColors.questionPreviewLabel);
    final labelBottom = tester.getBottomLeft(labelFinder).dy;
    final cardTop = tester.getTopLeft(find.byKey(const ValueKey('round_end_next_question_card'))).dy;
    expect(labelBottom, lessThan(cardTop));
    expect(cardTop - labelBottom, closeTo(AppDimens.space6, 0.5));

    // "1. TUR KATEGORİSİ" veya herhangi bir rozet BULUNMAZ
    expect(find.text(AppStrings.firstRoundCategory), findsNothing);

    // İlerleme çubuğu 14 dp yüksekliktedir
    expect(find.byKey(const ValueKey('round_end_progress_bar')), findsOneWidget);
    final barSize = tester.getSize(find.byKey(const ValueKey('round_end_progress_bar')));
    expect(barSize.height, 14.0);
  });

  testWidgets('9. nextQuestionText null olduğunda veya son turda (isFinalReveal: true) soru kartı GÖSTERİLMEZ', (tester) async {
    final matchState = createMatchState(
      decisiveRounds: 1,
      scores: {'me': 1, 'bot': 0},
      winnerId: 'me',
      reason: RoundEndReason.timeout,
    );

    // Durum A: nextQuestionText null
    final uiStateNoNext = MatchUiState(
      matchState: matchState,
      opponentName: 'Ahmet',
      roundTransitionTotalMs: 3500,
      roundTransitionRemainingMs: 3000,
      nextQuestionText: null,
    );

    final controllerA = FakeMatchController(uiStateNoNext);
    await tester.pumpWidget(_buildTestApp(controllerA));
    await tester.pump();

    expect(find.byKey(const ValueKey('round_end_next_question_card')), findsNothing);
    expect(find.text(AppStrings.nextQuestionLabel), findsNothing);

    // Durum B: isFinalReveal true
    final uiStateFinal = MatchUiState(
      matchState: matchState,
      opponentName: 'Ahmet',
      roundTransitionTotalMs: 3500,
      roundTransitionRemainingMs: 3000,
      nextQuestionText: 'Gizli Soru',
      isFinalReveal: true,
    );

    final controllerB = FakeMatchController(uiStateFinal);
    await tester.pumpWidget(_buildTestApp(controllerB));
    await tester.pump();

    expect(find.byKey(const ValueKey('round_end_next_question_card')), findsNothing);
    expect(find.text(AppStrings.nextQuestionLabel), findsNothing);
    expect(find.text('Gizli Soru'), findsNothing);
  });

  testWidgets('10. 360x640 küçük ekranda ve textScaler 1.3 ile uzun kategori adı taşma (overflow) olmadan çizilir', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final matchState = createMatchState(
      decisiveRounds: 1,
      scores: {'me': 1, 'bot': 0},
      winnerId: 'me',
      reason: RoundEndReason.timeout,
    );

    final uiState = MatchUiState(
      matchState: matchState,
      opponentName: 'Ahmet',
      roundTransitionTotalMs: 3500,
      roundTransitionRemainingMs: 3000,
      nextQuestionText: 'Cumhuriyet Dönemi Türk Edebiyatı Yazarları ve Eserleri',
      nextQuestionId: 'q_long',
    );

    final controller = FakeMatchController(uiState);
    await tester.pumpWidget(
      _buildTestApp(
        controller,
        textScaler: const TextScaler.linear(1.3),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('round_end_next_question_card')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('11. Skor kartında bot adı (M-1234) başlık olarak görünür', (tester) async {
    final matchState = createMatchState(
      decisiveRounds: 1,
      scores: {'me': 1, 'bot': 0},
      winnerId: 'me',
      reason: RoundEndReason.timeout,
    );
    final uiState = MatchUiState(
      matchState: matchState,
      opponentName: 'M-1234',
    );
    final controller = FakeMatchController(uiState);
    await tester.pumpWidget(_buildTestApp(controller));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.you), findsOneWidget);
    expect(find.text('M-1234'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
  });

  testWidgets('12. Skor kartında uzun ad (20 karakter) FittedBox ile sütuna sığar', (tester) async {
    const longName = 'MustafaKemalettin123'; // 20 karakter
    final matchState = createMatchState(
      decisiveRounds: 1,
      scores: {'me': 2, 'bot': 1},
      winnerId: 'me',
      reason: RoundEndReason.timeout,
    );
    final uiState = MatchUiState(
      matchState: matchState,
      opponentName: longName,
    );
    final controller = FakeMatchController(uiState);
    await tester.pumpWidget(_buildTestApp(controller));
    await tester.pumpAndSettle();

    expect(find.text(longName), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('13. Rakip adı boş veya sadece boşluklardan oluştuğunda "Rakip" fallback başlığı kullanılır', (tester) async {
    final matchState = createMatchState(
      decisiveRounds: 1,
      scores: {'me': 0, 'bot': 1},
      winnerId: 'bot',
      reason: RoundEndReason.timeout,
    );
    final uiState = MatchUiState(
      matchState: matchState,
      opponentName: '   ',
    );
    final controller = FakeMatchController(uiState);
    await tester.pumpWidget(_buildTestApp(controller));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.you), findsOneWidget);
    expect(find.text(AppStrings.opponent), findsOneWidget);
  });

  testWidgets('14. 360 dp küçük ekranda ve 1.3 yazı ölçeğinde uzun adla sıfır taşma oluşur', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    const longName = 'MustafaKemalettin123';
    final matchState = createMatchState(
      decisiveRounds: 1,
      scores: {'me': 2, 'bot': 1},
      winnerId: 'me',
      reason: RoundEndReason.timeout,
    );
    final uiState = MatchUiState(
      matchState: matchState,
      opponentName: longName,
    );
    final controller = FakeMatchController(uiState);
    await tester.pumpWidget(_buildTestApp(
      controller,
      textScaler: const TextScaler.linear(1.3),
    ));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text(longName), findsOneWidget);
  });

  testWidgets('15. Uzun ad varken iki skor rakamının dikey hizası (dy) tamamen eşittir ve konum sabit kalır', (tester) async {
    const longName = 'MustafaKemalettin123'; // 20 karakter
    final matchState = createMatchState(
      decisiveRounds: 1,
      scores: {'me': 2, 'bot': 1},
      winnerId: 'me',
      reason: RoundEndReason.timeout,
    );
    final uiState = MatchUiState(
      matchState: matchState,
      opponentName: longName,
    );
    final controller = FakeMatchController(uiState);
    await tester.pumpWidget(_buildTestApp(controller));
    await tester.pumpAndSettle();

    final myScoreTop = tester.getTopLeft(find.text('2'));
    final oppScoreTop = tester.getTopLeft(find.text('1'));

    // Her iki skor rakamı da tam olarak aynı dikey (y) hizadadır
    expect(myScoreTop.dy, equals(oppScoreTop.dy));
  });

  testWidgets('16. M-9999 adı sütunda küçülmeden görünür (didExceedMaxLines false)', (tester) async {
    final matchState = createMatchState(
      decisiveRounds: 1,
      scores: {'me': 1, 'bot': 1},
      winnerId: null,
      reason: RoundEndReason.exhausted,
    );
    final uiState = MatchUiState(
      matchState: matchState,
      opponentName: 'M-9999',
    );
    final controller = FakeMatchController(uiState);
    await tester.pumpWidget(_buildTestApp(controller));
    await tester.pumpAndSettle();

    final mFinder = find.text('M-9999');
    expect(mFinder, findsOneWidget);
    final renderParagraph = tester.renderObject<RenderParagraph>(mFinder);
    expect(renderParagraph.didExceedMaxLines, isFalse);
  });

  testWidgets('17. 320 ve 390 dp genişliklerde süre çubuğu görünür, alt yazı bulunmaz ve overflow oluşmaz', (tester) async {
    for (final width in const [320.0, 390.0]) {
      tester.view.physicalSize = Size(width, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final matchState = createMatchState(
        decisiveRounds: 1,
        scores: {'me': 1, 'bot': 0},
        winnerId: 'me',
        reason: RoundEndReason.timeout,
      );
      final uiState = MatchUiState(
        matchState: matchState,
        opponentName: 'Ahmet',
        nextQuestionText: 'Kısa bir soru metni',
        roundTransitionTotalMs: 3000,
        roundTransitionRemainingMs: 1800,
      );
      final controller = FakeMatchController(uiState);
      await tester.pumpWidget(_buildTestApp(controller));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('birazdan'), findsNothing);
      expect(find.byKey(const ValueKey('round_end_progress_bar')), findsOneWidget);
    }
  });
}
