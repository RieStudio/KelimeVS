import 'dart:async';
import 'dart:math' as math;

import 'package:app/core/audio/feedback_provider.dart';
import 'package:app/core/audio/feedback_service.dart';
import 'package:app/features/game/application/match_controller.dart';
import 'package:app/features/game/application/match_feedback_tracker.dart';
import 'package:app/features/game/application/match_history_provider.dart';
import 'package:app/features/game/application/match_providers.dart';
import 'package:app/features/game/domain/bot/bot_config.dart';
import 'package:app/features/game/domain/history/match_history_entry.dart';
import 'package:app/features/game/domain/history/match_history_repository.dart';
import 'package:app/features/game/domain/match/match_config.dart';
import 'package:app/features/game/domain/match/match_state.dart';
import 'package:app/features/game/domain/models.dart';
import 'package:app/features/online/data/online_match_client.dart';
import 'package:app/features/online/domain/models/online_match_state.dart';
import 'package:app/features/online/domain/models/online_messages.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingFeedbackService implements FeedbackService {
  final List<GameSoundEvent> events = [];

  @override
  Future<void> play(GameSoundEvent event, {HapticPattern? hapticOverride}) async {
    events.add(event);
  }

  @override
  Future<void> playHapticOnly(GameSoundEvent event) async {}

  @override
  Future<void> preload() async {}

  @override
  void dispose() {}
}

class _FakeClock implements GameClock {
  int _nowMs;
  _FakeClock([this._nowMs = 100000]);

  @override
  int nowMs() => _nowMs;

  void advanceMs(int ms) => _nowMs += ms;
}

class _FakeMatchHistoryRepository implements MatchHistoryRepository {
  @override
  Future<void> add(MatchHistoryEntry entry) async {}

  @override
  Future<void> clear() async {}

  @override
  Future<List<MatchHistoryEntry>> loadRecent() async => const [];
}

class _FakeOnlineMatchClient implements OnlineMatchClient {
  final StreamController<OnlineMatchEvent> _controller =
      StreamController<OnlineMatchEvent>.broadcast();

  @override
  Stream<OnlineMatchEvent> get events => _controller.stream;

  void emit(OnlineMatchEvent event) {
    _controller.add(event);
  }

  @override
  Future<void> connect(String matchId) async {}

  @override
  Future<void> close() async {
    await _controller.close();
  }

  @override
  bool submit(String text) => true;

  @override
  Future<void> leave() async {}

  @override
  bool usePowerup(String type) => true;

  @override
  void handleAppPaused() {}

  @override
  Future<void> handleAppResumed() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

List<Question> _buildTestQuestions() {
  return [
    const Question(
      id: 'q1',
      categoryId: 'cat1',
      text: 'Meyve',
      answers: [
        Answer(id: 'a1', display: 'Elma', aliases: ['elma']),
        Answer(id: 'a2', display: 'Armut', aliases: ['armut']),
      ],
    ),
    const Question(
      id: 'q2',
      categoryId: 'cat1',
      text: 'Renk',
      answers: [
        Answer(id: 'b1', display: 'Mavi', aliases: ['mavi']),
        Answer(id: 'b2', display: 'Kırmızı', aliases: ['kırmızı']),
      ],
    ),
  ];
}

OnlineMatchState _onlineState({
  required OnlineMatchPhase phase,
  int roundNumber = 1,
  bool turnIsMine = true,
  int myScore = 0,
  int opponentScore = 0,
  List<OnlineAttempt> attempts = const [],
  OnlineLastRound? lastRound,
  bool? winnerIsMe,
  String? endedBy,
  int deadlineMs = 200000,
  int serverNowMs = 100000,
}) {
  return OnlineMatchState(
    roundNumber: roundNumber,
    phase: phase,
    question: const OnlineQuestion(id: 'q1', text: 'Meyve'),
    turnIsMine: turnIsMine,
    deadlineMs: deadlineMs,
    serverNowMs: serverNowMs,
    receivedLocalMs: serverNowMs,
    answerSeconds: 10,
    myScore: myScore,
    opponentScore: opponentScore,
    myHintsLeft: 1,
    opponentName: 'Rakip',
    opponentConnected: true,
    attempts: attempts,
    lastRound: lastRound,
    winnerIsMe: winnerIsMe,
    endedBy: endedBy,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MatchFeedbackTracker Birim Testleri', () {
    test('(a) her cevap sonucu için doğru GameSoundEvent tetiklenir', () {
      final feedback = _RecordingFeedbackService();
      final tracker = MatchFeedbackTracker(() => feedback);

      tracker.onAnswerResult(isMine: true, isCorrect: true);
      tracker.onAnswerResult(isMine: false, isCorrect: true);
      tracker.onAnswerResult(isMine: true, isWrong: true);
      tracker.onAnswerResult(isMine: true, isNearMiss: true);
      tracker.onAnswerResult(isMine: true, isRepeated: true);

      expect(feedback.events, [
        GameSoundEvent.correct,
        GameSoundEvent.opponentCorrect,
        GameSoundEvent.wrong,
        GameSoundEvent.near,
        GameSoundEvent.repeated,
      ]);
    });

    test('(b) tik yalnızca sıra bende ve <=5 sn iken, saniye başına bir kez çalar ve durur',
        () {
      final feedback = _RecordingFeedbackService();
      final tracker = MatchFeedbackTracker(() => feedback);

      // 6 sn: tik yok
      tracker.onTick(
        phase: MatchPhase.roundActive,
        isMyTurn: true,
        remainingMs: 5500,
      );
      expect(feedback.events, isEmpty);

      // 5. sn -> 1 kez tik
      tracker.onTick(
        phase: MatchPhase.roundActive,
        isMyTurn: true,
        remainingMs: 5000,
      );
      tracker.onTick(
        phase: MatchPhase.roundActive,
        isMyTurn: true,
        remainingMs: 4400,
      );
      expect(feedback.events, [GameSoundEvent.tick]);

      // 4. sn -> 1 kez daha tik
      tracker.onTick(
        phase: MatchPhase.roundActive,
        isMyTurn: true,
        remainingMs: 3900,
      );
      expect(feedback.events, [GameSoundEvent.tick, GameSoundEvent.tick]);

      // Rakibin sırası -> tik yok
      tracker.onTick(
        phase: MatchPhase.roundActive,
        isMyTurn: false,
        remainingMs: 2500,
      );
      expect(feedback.events.length, 2);

      // Cevap kabul edildiğinde tik durur
      tracker.onAnswerResult(isMine: true, isCorrect: true);
      expect(feedback.events.last, GameSoundEvent.correct);
    });

    test('(c) tur sonu aynı zamanda maçı bitiriyorsa yalnızca maç sonu sesi çalar',
        () {
      final feedback = _RecordingFeedbackService();
      final tracker = MatchFeedbackTracker(() => feedback);

      tracker.onRoundEnded(winnerIsMe: true, alsoEndsMatch: true);
      tracker.onMatchFinished(isDraw: false, winnerIsMe: true);

      expect(feedback.events, [GameSoundEvent.matchWin]);
    });

    test('(d) maç sonu sesi oturum boyunca yalnızca bir kez çalar', () {
      final feedback = _RecordingFeedbackService();
      final tracker = MatchFeedbackTracker(() => feedback);

      tracker.onMatchFinished(isDraw: false, winnerIsMe: true);
      tracker.onMatchFinished(isDraw: false, winnerIsMe: true);
      tracker.onMatchFinished(isDraw: false, winnerIsMe: false);

      expect(feedback.events, [GameSoundEvent.matchWin]);
    });

    test('(g) roundStart aynı tur için tekrar çalmaz ve markRoundStarted ile sessiz geçilir',
        () {
      final feedback = _RecordingFeedbackService();
      final tracker = MatchFeedbackTracker(() => feedback);

      tracker.onRoundStart(roundNumber: 1);
      tracker.onRoundStart(roundNumber: 1);
      tracker.markRoundStarted(2);
      tracker.onRoundStart(roundNumber: 2);
      tracker.onRoundStart(roundNumber: 3);

      expect(feedback.events, [
        GameSoundEvent.roundStart,
        GameSoundEvent.roundStart,
      ]);
    });
  });

  group('Solo (MatchController) ve Ranked (OnlineMatchSession) Tutarlılığı', () {
    test('(e) yeniden bağlanma durum özeti ses/titreşim tetiklemez', () async {
      SharedPreferences.setMockInitialValues({});
      final feedback = _RecordingFeedbackService();
      final clock = _FakeClock(100000);
      final client = _FakeOnlineMatchClient();

      final container = ProviderContainer(
        overrides: [
          gameClockProvider.overrideWithValue(clock),
          matchHistoryRepositoryProvider
              .overrideWithValue(_FakeMatchHistoryRepository()),
          feedbackServiceProvider.overrideWithValue(feedback),
        ],
      );
      addTearDown(container.dispose);

      final session = container.read(onlineMatchSessionProvider.notifier);
      await session.startOnlineMatch(
        matchId: 'm1',
        opponentName: 'Rakip',
        client: client,
      );

      // İlk temiz snapshot -> roundStart çalar
      client.emit(
        OnlineMatchStateUpdate(
          _onlineState(phase: OnlineMatchPhase.roundActive),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(feedback.events, [GameSoundEvent.roundStart]);

      // Bağlantı kopup yeniden bağlansın ve geçmiş cevaplarla özet gelsin
      client.emit(const OnlineMatchReconnecting());
      client.emit(
        OnlineMatchStateUpdate(
          _onlineState(
            phase: OnlineMatchPhase.roundActive,
            attempts: const [
              OnlineAttempt(mine: true, text: 'elma', result: 'correct'),
              OnlineAttempt(mine: false, text: 'armut', result: 'correct'),
            ],
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      // Yeniden bağlanma özeti geçmiş cevaplar için ses tetiklememeli
      expect(feedback.events, [GameSoundEvent.roundStart]);
    });

    test('(f) solo ve ranked akışında aynı olay dizisi üretilir', () async {
      SharedPreferences.setMockInitialValues({});
      final soloFeedback = _RecordingFeedbackService();
      final onlineFeedback = _RecordingFeedbackService();
      final questions = _buildTestQuestions();

      // 1. Solo akış (gerçek zamanlayıcıyı beklememek için kısa sürelerle)
      final clock = _FakeClock(100000);
      final controller = MatchController(
        clock: clock,
        random: math.Random(1),
        botConfig: const BotConfig(
          thinkMinMs: 50000,
          thinkMaxMs: 60000,
        ),
        matchConfig: const MatchConfig(
          roundsToWin: 1,
          answerSeconds: 10,
          graceMs: 1000,
        ),
        feedbackService: soloFeedback,
        roundTransitionDelayMs: 50,
      );

      final container = ProviderContainer(
        overrides: [
          matchControllerProvider.overrideWith(() => controller),
          matchHistoryRepositoryProvider
              .overrideWithValue(_FakeMatchHistoryRepository()),
        ],
      );
      addTearDown(container.dispose);

      await container.read(matchControllerProvider.notifier).startMatch(
            questions: questions,
            initialTurnPlayerId: 'me',
            preselectedQuestionId: 'q1',
            questionOrder: ['q1', 'q2'],
          );

      // Yanlış cevap
      controller.submit('yanlis');
      clock.advanceMs(1000);
      // Doğru cevap -> sıra rakibe geçer
      controller.submit('elma');
      // Bot hiç cevap veremesin ve hükmen/süre aşımı olmadan hızlıca bitirmek için
      // 10 sn yerine forfeit veya tick timer'ın çalıştığı kısa bekleme yerine
      // süre aşımını test etmek için answerSeconds: 10 yerine clock'u ileri alıp
      // tick timer'ın 200ms periyodunun bir kez tetiklenmesini bekliyoruz.
      clock.advanceMs(12000);
      await Future<void>.delayed(const Duration(milliseconds: 260));
      // matchFinishDelayMs (500ms) sonrası _commitFinishedMatch() çalışır
      await Future<void>.delayed(const Duration(milliseconds: 600));

      // 2. Ranked/Online akış (aynı senaryo: roundStart -> wrong -> correct -> matchWin)
      final onlineClock = _FakeClock(100000);
      final client = _FakeOnlineMatchClient();
      final onlineContainer = ProviderContainer(
        overrides: [
          gameClockProvider.overrideWithValue(onlineClock),
          matchHistoryRepositoryProvider
              .overrideWithValue(_FakeMatchHistoryRepository()),
          feedbackServiceProvider.overrideWithValue(onlineFeedback),
        ],
      );
      addTearDown(onlineContainer.dispose);

      final session = onlineContainer.read(onlineMatchSessionProvider.notifier);
      await session.startOnlineMatch(
        matchId: 'm1',
        opponentName: 'Rakip',
        client: client,
      );

      client.emit(
        OnlineMatchStateUpdate(
          _onlineState(phase: OnlineMatchPhase.roundActive),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      client.emit(const OnlineMatchFeedback(kind: 'wrong'));
      client.emit(
        OnlineMatchStateUpdate(
          _onlineState(
            phase: OnlineMatchPhase.roundActive,
            turnIsMine: false,
            attempts: const [
              OnlineAttempt(mine: true, text: 'elma', result: 'correct'),
            ],
          ),
        ),
      );
      client.emit(
        OnlineMatchFinal(
          const FinalServerMessage(
            rounds: [],
            myScore: 1,
            opponentScore: 0,
            winnerIsMe: true,
            endedBy: 'normal',
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(soloFeedback.events, [
        GameSoundEvent.roundStart,
        GameSoundEvent.wrong,
        GameSoundEvent.correct,
        GameSoundEvent.matchWin,
      ]);
      expect(onlineFeedback.events, soloFeedback.events);
    });
  });
}
