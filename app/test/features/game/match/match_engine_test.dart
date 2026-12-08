import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/game/domain/match/match_config.dart';
import 'package:app/features/game/domain/match/match_engine.dart';
import 'package:app/features/game/domain/match/match_events.dart';
import 'package:app/features/game/domain/match/match_state.dart';
import 'package:app/features/game/domain/models.dart';
import 'package:app/features/game/domain/text_normalizer.dart';

Question _createQuestion({
  required String id,
  required String text,
  required Map<String, List<String>> answersMap,
}) {
  return Question(
    id: id,
    categoryId: 'test_category',
    text: text,
    answers: answersMap.entries.map((entry) {
      final normId = TextNormalizer.normalize(entry.key);
      final normAliases = {
        if (normId.isNotEmpty) normId,
        ...entry.value.map(TextNormalizer.normalize).where((s) => s.isNotEmpty),
      }.toList();

      return Answer(
        id: normId,
        display: entry.key,
        aliases: normAliases,
      );
    }).toList(),
  );
}

void main() {
  late List<Question> sampleQuestions;

  setUp(() {
    sampleQuestions = [
      _createQuestion(
        id: 'q1',
        text: 'Araba markaları',
        answersMap: {
          'Audi': ['aude_alias'],
          'BMW': [],
          'Mercedes': ['merco'],
          'Volkswagen': [],
        },
      ),
      _createQuestion(
        id: 'q2',
        text: 'Avrupa başkentleri',
        answersMap: {
          'Paris': ['parsi_alias'],
          'Berlin': [],
          'Roma': [],
          'Madrid': [],
        },
      ),
      _createQuestion(
        id: 'q3',
        text: 'Programlama dilleri',
        answersMap: {
          'Dart': [],
          'Python': [],
          'JavaScript': ['js'],
        },
      ),
      _createQuestion(
        id: 'q4',
        text: 'Meyveler',
        answersMap: {
          'Elma': [],
          'Armut': [],
        },
      ),
    ];
  });

  group('MatchEngine Testleri', () {
    test('1. Best of 3 kuralı: 2-0 olunca 3. tur oynanmaz, 1-1 olunca 3. tur maçı belirler', () {
      final config = const MatchConfig(roundsToWin: 2);
      final random = math.Random(1);

      // --- Senaryo A: 2-0'da maç 2. tur sonunda biter, 3. tur başlamaz ---
      var res = MatchEngine.start(
        config: config,
        playerIds: ['p1', 'p2'],
        questions: sampleQuestions,
        random: random,
        nowMs: 1000,
      );
      var state = res.state;
      expect(state.phase, equals(MatchPhase.roundActive));
      expect(state.decisiveRounds, equals(0));

      // 1. Tur: p1 doğru cevap verir, p2 süre aşımına uğrar -> p1 kazanır (1 - 0)
      res = MatchEngine.submit(state: state, playerId: 'p1', rawInput: 'audi', nowMs: 2000);
      state = res.state;
      expect(res.events.first, isA<AnswerAccepted>());

      // p2 süre aşımı
      res = MatchEngine.checkTimeout(state: state, nowMs: 2000 + config.answerSeconds * 1000 + 10);
      state = res.state;
      expect(res.events.first, isA<RoundWon>());
      expect((res.events.first as RoundWon).winnerId, equals('p1'));
      expect(state.phase, equals(MatchPhase.roundEnded));
      expect(state.scores['p1'], equals(1));
      expect(state.scores['p2'], equals(0));
      expect(state.decisiveRounds, equals(1));
      expect(res.events.any((e) => e is MatchFinished), isFalse);

      // 2. Tur başlat: Skor 1 - 0
      res = MatchEngine.startNextRound(state: state, questions: sampleQuestions, random: random, nowMs: 25000);
      state = res.state;
      expect(state.phase, equals(MatchPhase.roundActive));

      // 2. Tur: p2 başlar, p2 süre aşımı -> p1 kazanır (2 - 0)
      res = MatchEngine.checkTimeout(state: state, nowMs: 25000 + config.answerSeconds * 1000 + 10);
      state = res.state;
      expect(res.events.first, isA<RoundWon>());
      expect(state.scores['p1'], equals(2));
      expect(state.scores['p2'], equals(0));
      expect(state.decisiveRounds, equals(2));

      // 2-0 oldu: p1 2 galibiyete ulaştığı için 3. tur BAŞLAMAZ, maç burada biter!
      expect(state.phase, equals(MatchPhase.matchFinished));
      expect(res.events.any((e) => e is MatchFinished), isTrue);
      final finishEvent = res.events.firstWhere((e) => e is MatchFinished) as MatchFinished;
      expect(finishEvent.winnerId, equals('p1'));
      expect(state.winnerId, equals('p1'));
      expect(state.endedBy, equals('normal'));

      // --- Senaryo B: 1-1 durumunda 3. tur oynanır ve maçı belirler ---
      res = MatchEngine.start(
        config: config,
        playerIds: ['p1', 'p2'],
        questions: sampleQuestions,
        random: math.Random(2),
        nowMs: 1000,
      );
      state = res.state;

      final round1Starter = state.turnPlayerId!;
      final round1Other = state.opponentOf(round1Starter);
      // round1Starter süre aşımına uğrar -> round1Other kazanır (1 - 0)
      res = MatchEngine.checkTimeout(state: state, nowMs: 1000 + config.answerSeconds * 1000 + 10);
      state = res.state;
      expect(state.scores[round1Other], equals(1));
      expect(state.scores[round1Starter], equals(0));
      expect(state.phase, equals(MatchPhase.roundEnded));
      expect(res.events.any((e) => e is MatchFinished), isFalse);

      // 2. Tur başlat
      res = MatchEngine.startNextRound(state: state, questions: sampleQuestions, random: random, nowMs: 25000);
      state = res.state;

      // 2. Tur: round1Other süre aşımına uğrar -> round1Starter kazanır (Skor: 1 - 1)
      if (state.turnPlayerId == round1Starter) {
        res = MatchEngine.submit(state: state, playerId: round1Starter, rawInput: 'audi', nowMs: 26000);
        state = res.state;
      }
      res = MatchEngine.checkTimeout(state: state, nowMs: 26000 + config.answerSeconds * 1000 + 10);
      state = res.state;
      expect(state.scores[round1Other], equals(1));
      expect(state.scores[round1Starter], equals(1));
      expect(state.decisiveRounds, equals(2));
      // 1-1 iken maç bitmez, 3. tura geçilir
      expect(state.phase, equals(MatchPhase.roundEnded));
      expect(res.events.any((e) => e is MatchFinished), isFalse);

      // 3. Tur başlat
      res = MatchEngine.startNextRound(state: state, questions: sampleQuestions, random: random, nowMs: 50000);
      state = res.state;
      expect(state.phase, equals(MatchPhase.roundActive));

      // 3. Tur: aktif oyuncu süre aşımına uğrar -> diğeri maçı 2 - 1 kazanır
      final round3Active = state.turnPlayerId!;
      final matchWinner = state.opponentOf(round3Active);
      res = MatchEngine.checkTimeout(state: state, nowMs: 50000 + config.answerSeconds * 1000 + 10);
      state = res.state;
      expect(state.scores[matchWinner], equals(2));
      expect(state.scores[round3Active], equals(1));
      expect(state.decisiveRounds, equals(3));
      expect(state.phase, equals(MatchPhase.matchFinished));
      expect(res.events.any((e) => e is MatchFinished), isTrue);
      expect(state.winnerId, equals(matchWinner));
      expect(state.endedBy, equals('normal'));
    });

    test('2. Yanlış ve tekrar cevap sırayı ve deadlineı değiştirmez, yalnızca süre dolunca tur kaybedilir', () {
      final config = const MatchConfig(answerSeconds: 15, graceMs: 0);
      final random = math.Random(42);

      var res = MatchEngine.start(
        config: config,
        playerIds: ['p1', 'p2'],
        questions: [sampleQuestions[0]],
        random: random,
        nowMs: 1000,
      );
      var state = res.state;
      final initialDeadline = state.deadlineMs;
      expect(state.turnPlayerId, equals('p1'));

      // 1. Yanlış cevap gönderilir: tur kaybedilmez, sıra ve deadline aynı kalır
      res = MatchEngine.submit(
        state: state,
        playerId: 'p1',
        rawInput: 'tamamen_yanlis_bir_cevap',
        nowMs: 2000,
      );
      state = res.state;
      expect(res.events.first, isA<WrongAnswer>());
      expect((res.events.first as WrongAnswer).playerId, equals('p1'));
      expect(state.turnPlayerId, equals('p1'));
      expect(state.deadlineMs, equals(initialDeadline));
      expect(state.phase, equals(MatchPhase.roundActive));
      expect(state.currentRoundAttempts.length, equals(1));
      expect(state.currentRoundAttempts.first.resultType, equals(AttemptResultType.wrong));

      // 2. Bir başka yanlış cevap daha gönderilir: yine sıra ve deadline aynı
      res = MatchEngine.submit(
        state: state,
        playerId: 'p1',
        rawInput: 'ikinci_yanlis_cevap',
        nowMs: 3000,
      );
      state = res.state;
      expect(res.events.first, isA<WrongAnswer>());
      expect(state.turnPlayerId, equals('p1'));
      expect(state.deadlineMs, equals(initialDeadline));

      // 3. Oyuncu ardından doğru cevap verir: cevap kabul edilir ve sıra rakibe geçer!
      res = MatchEngine.submit(
        state: state,
        playerId: 'p1',
        rawInput: 'audi',
        nowMs: 4000,
      );
      state = res.state;
      expect(res.events.first, isA<AnswerAccepted>());
      expect(state.turnPlayerId, equals('p2'));
      expect(state.usedAnswerIds, contains('audi'));

      // 4. p2 daha önce söylenmiş cevabı ("audi") söyler: kabul edilmez ama tur kaybedilmez
      final p2Deadline = state.deadlineMs;
      res = MatchEngine.submit(
        state: state,
        playerId: 'p2',
        rawInput: 'audi',
        nowMs: 5000,
      );
      state = res.state;
      expect(res.events.first, isA<AlreadySaid>());
      expect((res.events.first as AlreadySaid).playerId, equals('p2'));
      expect(state.turnPlayerId, equals('p2'));
      expect(state.deadlineMs, equals(p2Deadline));

      // 5. p2 süresini geçirir -> Yalnızca bu durumda tur kaybedilir!
      res = MatchEngine.checkTimeout(state: state, nowMs: p2Deadline + 1);
      state = res.state;
      expect(res.events.first, isA<RoundWon>());
      final roundWonTimeout = res.events.first as RoundWon;
      expect(roundWonTimeout.winnerId, equals('p1'));
      expect(roundWonTimeout.reason, equals(RoundEndReason.timeout));
      expect(state.phase, equals(MatchPhase.roundEnded));
      expect(state.scores['p1'], equals(1));
    });

    test('3. Kötüye kullanım sınırları: 600 msden hızlı deneme ve 25 deneme sonrası yoksayılır, sıra değişince sayaç sıfırlanır', () {
      final config = const MatchConfig(answerSeconds: 60, minSubmitIntervalMs: 600, maxAttemptsPerTurn: 25);
      final random = math.Random(10);

      var res = MatchEngine.start(
        config: config,
        playerIds: ['p1', 'p2'],
        questions: [sampleQuestions[0]],
        random: random,
        nowMs: 1000,
      );
      var state = res.state;
      expect(state.turnPlayerId, equals('p1'));

      // 1. Sırası olmayan p2 dener -> not_player_turn
      final outOfTurnRes = MatchEngine.submit(
        state: state,
        playerId: 'p2',
        rawInput: 'audi',
        nowMs: 2000,
      );
      expect(outOfTurnRes.events.first, isA<Ignored>());
      expect((outOfTurnRes.events.first as Ignored).reason, equals('not_player_turn'));

      // 2. p1 geçerli bir deneme yapar (t = 2000)
      res = MatchEngine.submit(
        state: state,
        playerId: 'p1',
        rawInput: 'yanlis_1',
        nowMs: 2000,
      );
      state = res.state;
      expect(res.events.first, isA<WrongAnswer>());
      expect(state.currentTurnAttempts, equals(1));

      // 3. p1 400 ms sonra (600 ms dolmadan) tekrar dener (t = 2400) -> ignored(tooFast)
      res = MatchEngine.submit(
        state: state,
        playerId: 'p1',
        rawInput: 'yanlis_2',
        nowMs: 2400,
      );
      expect(res.events.first, isA<Ignored>());
      expect((res.events.first as Ignored).reason, equals('tooFast'));
      // Sayaca ve RoundRecord'a eklenmez
      expect(res.state.currentTurnAttempts, equals(1));
      expect(res.state.currentRoundAttempts.length, equals(1));

      // 4. p1 600 ms dolduktan sonra dener (t = 2650) -> geçerli
      res = MatchEngine.submit(
        state: state,
        playerId: 'p1',
        rawInput: 'yanlis_2',
        nowMs: 2650,
      );
      state = res.state;
      expect(res.events.first, isA<WrongAnswer>());
      expect(state.currentTurnAttempts, equals(2));

      // 5. 25 deneme sınırına kadar yanlış cevap gönder
      int currentNow = 3300;
      while (state.currentTurnAttempts < 25) {
        res = MatchEngine.submit(
          state: state,
          playerId: 'p1',
          rawInput: 'yanlis_${state.currentTurnAttempts + 1}',
          nowMs: currentNow,
        );
        state = res.state;
        currentNow += 700;
      }
      expect(state.currentTurnAttempts, equals(25));

      // 6. 26. deneme -> ignored(tooManyAttempts)
      res = MatchEngine.submit(
        state: state,
        playerId: 'p1',
        rawInput: 'audi',
        nowMs: currentNow,
      );
      expect(res.events.first, isA<Ignored>());
      expect((res.events.first as Ignored).reason, equals('tooManyAttempts'));
      expect(res.state.turnPlayerId, equals('p1'));

      // 7. p1 süre aşımına uğrar, 2. tur başlar ve sıra değişince sayaç 0 olur
      final timeoutRes = MatchEngine.checkTimeout(state: state, nowMs: state.deadlineMs + 1);
      final nextRoundRes = MatchEngine.startNextRound(
        state: timeoutRes.state,
        questions: sampleQuestions,
        random: random,
        nowMs: state.deadlineMs + 2000,
      );
      expect(nextRoundRes.state.currentTurnAttempts, equals(0));
      expect(nextRoundRes.state.turnPlayerId, equals('p2'));
    });

    test('4. Çok Yakın (Near Miss) ipucu turda oyuncu başına 1 kez verilir, sonraki yakın cevaplar normal yanlış sayılır, tur kaybedilmez', () {
      final config = const MatchConfig(nearMissPerRound: 1, answerSeconds: 15);
      final random = math.Random(1);

      final testQ = _createQuestion(
        id: 'q_near',
        text: 'Test Sorusu',
        answersMap: {
          'Audi': [], // 4 harf -> 1 düzenleme tolerans
          'Bmw': [], // 3 harf -> 0 tolerans (kapalı)
          'Volkswagen': [], // 10 harf -> 2 düzenleme tolerans
        },
      );

      var res = MatchEngine.start(
        config: config,
        playerIds: ['p1', 'p2'],
        questions: [testQ],
        random: random,
        nowMs: 1000,
      );
      var state = res.state;
      final initialDeadline = state.deadlineMs;

      // 4.1: "aude" -> "Audi" (4 harf, 1 düzenleme) -> NearMiss
      res = MatchEngine.submit(
        state: state,
        playerId: 'p1',
        rawInput: 'aude',
        nowMs: 2000,
      );
      state = res.state;
      expect(res.events.length, equals(1));
      expect(res.events.first, isA<NearMiss>());
      expect((res.events.first as NearMiss).playerId, equals('p1'));
      // Süre sıfırlanmaz, deadline ve sıra aynı kalır, hak düşer
      expect(state.deadlineMs, equals(initialDeadline));
      expect(state.turnPlayerId, equals('p1'));
      expect(state.remainingNearMisses['p1'], equals(0));

      // 4.2: İkinci kez yakın hata yapıldığında hakkı bittiği için artık WrongAnswer döner, TUR KAYBEDİLMEZ!
      res = MatchEngine.submit(
        state: state,
        playerId: 'p1',
        rawInput: 'aude',
        nowMs: 3000,
      );
      state = res.state;
      expect(res.events.first, isA<WrongAnswer>());
      expect(state.turnPlayerId, equals('p1'));
      expect(state.phase, equals(MatchPhase.roundActive));

      // 4.3: 3 harf ve altı tolerans kapalıdır -> direkt WrongAnswer döner
      res = MatchEngine.submit(
        state: state,
        playerId: 'p1',
        rawInput: 'bmv',
        nowMs: 4000,
      );
      expect(res.events.first, isA<WrongAnswer>());
    });

    test('5. Cevapların tükenmesiyle turun berabere bitmesi, karar turu sayılmaması ve maçı uzatması', () {
      final config = const MatchConfig(totalDecisiveRounds: 3);
      final random = math.Random(7);

      final fruitQ = _createQuestion(
        id: 'q_fruit',
        text: 'İki Meyve',
        answersMap: {
          'Elma': [],
          'Armut': [],
        },
      );

      var res = MatchEngine.start(
        config: config,
        playerIds: ['p1', 'p2'],
        questions: [fruitQ],
        random: random,
        nowMs: 1000,
      );
      var state = res.state;

      // 1. Cevap: p1 'elma'
      res = MatchEngine.submit(state: state, playerId: 'p1', rawInput: 'elma', nowMs: 2000);
      state = res.state;
      expect(res.events.first, isA<AnswerAccepted>());

      // 2. Cevap: p2 'armut' -> Soru tükendi!
      res = MatchEngine.submit(state: state, playerId: 'p2', rawInput: 'armut', nowMs: 3000);
      state = res.state;

      // Beraberlik olayları ve durumu
      expect(res.events.any((e) => e is RoundDrawn), isTrue);
      final drawEvent = res.events.firstWhere((e) => e is RoundDrawn) as RoundDrawn;
      expect(drawEvent.reason, equals(RoundEndReason.exhausted));

      // Beraberlik karar turu sayılmaz
      expect(state.decisiveRounds, equals(0));
      expect(state.totalRoundsPlayed, equals(1));
      expect(state.scores['p1'], equals(0));
      expect(state.scores['p2'], equals(0));
      expect(state.phase, equals(MatchPhase.roundEnded));
      expect(state.winnerId, isNull);
    });

    test('6. forfeit() maçı hemen bitirir, kazanan rakip olur ve sebep forfeit olur', () {
      final config = const MatchConfig();
      final random = math.Random(1);

      final startRes = MatchEngine.start(
        config: config,
        playerIds: ['p1', 'p2'],
        questions: sampleQuestions,
        random: random,
        nowMs: 1000,
      );

      // p1 maçı terk eder
      final forfeitRes = MatchEngine.forfeit(
        state: startRes.state,
        playerId: 'p1',
        nowMs: 2500,
      );

      final state = forfeitRes.state;
      expect(state.phase, equals(MatchPhase.matchFinished));
      expect(state.winnerId, equals('p2'));
      expect(state.endedBy, equals('forfeit'));

      expect(forfeitRes.events.length, equals(1));
      expect(forfeitRes.events.first, isA<MatchFinished>());
      final finishEvent = forfeitRes.events.first as MatchFinished;
      expect(finishEvent.winnerId, equals('p2'));
      expect(finishEvent.reason, equals('forfeit'));

      expect(state.roundHistory.length, equals(1));
      expect(state.roundHistory.first.reason, equals(RoundEndReason.forfeit));
      expect(state.roundHistory.first.winnerId, equals('p2'));
      // Hükmen sonuç kuralı: kazanan roundsToWin (2), terk eden 0
      expect(state.scores['p2'], equals(2));
      expect(state.scores['p1'], equals(0));
    });

    test('6b. forfeit() terk eden öndeyken (1 - 0) terk edenin skoru 0, kazanan 2 olur', () {
      final config = const MatchConfig();
      final random = math.Random(1);

      final startRes = MatchEngine.start(
        config: config,
        playerIds: ['p1', 'p2'],
        questions: sampleQuestions,
        random: random,
        questionOrder: ['q1', 'q2'],
        nowMs: 1000,
      );

      // p1 cevap verir ve tur 1'i kazanır (1 - 0)
      final subRes = MatchEngine.submit(
        state: startRes.state,
        playerId: 'p1',
        rawInput: 'audi',
        nowMs: 2000,
      );
      final timeoutRes = MatchEngine.checkTimeout(state: subRes.state, nowMs: 23000);
      expect(timeoutRes.state.scores['p1'], equals(1));
      expect(timeoutRes.state.scores['p2'], equals(0));

      final round2 = MatchEngine.startNextRound(
        state: timeoutRes.state,
        questions: sampleQuestions,
        random: random,
        questionOrder: ['q1', 'q2'],
        nowMs: 24000,
      );

      // p1 öndeyken terk eder
      final forfeitRes = MatchEngine.forfeit(
        state: round2.state,
        playerId: 'p1',
        nowMs: 26000,
      );

      expect(forfeitRes.state.winnerId, equals('p2'));
      expect(forfeitRes.state.endedBy, equals('forfeit'));
      expect(forfeitRes.state.scores['p2'], equals(2));
      expect(forfeitRes.state.scores['p1'], equals(0));
      expect(forfeitRes.state.roundHistory.length, equals(2));
    });

    test('6c. forfeit() 1 - 1 berabere iken terk edenin skoru 0, kazanan 2 olur', () {
      final config = const MatchConfig();
      final random = math.Random(1);

      final startRes = MatchEngine.start(
        config: config,
        playerIds: ['p1', 'p2'],
        questions: sampleQuestions,
        random: random,
        questionOrder: ['q1', 'q2', 'q3'],
        nowMs: 1000,
      );

      // R1: p1 kazanır
      final sub1 = MatchEngine.submit(state: startRes.state, playerId: 'p1', rawInput: 'audi', nowMs: 2000);
      final to1 = MatchEngine.checkTimeout(state: sub1.state, nowMs: 23000);
      expect(to1.state.scores['p1'], equals(1));
      expect(to1.state.scores['p2'], equals(0));

      // R2: p2 kazanır
      final r2 = MatchEngine.startNextRound(
        state: to1.state,
        questions: sampleQuestions,
        random: random,
        questionOrder: ['q1', 'q2', 'q3'],
        nowMs: 24000,
      );
      final sub2 = MatchEngine.submit(state: r2.state, playerId: 'p2', rawInput: 'paris', nowMs: 25000);
      final to2 = MatchEngine.checkTimeout(state: sub2.state, nowMs: 46000);
      expect(to2.state.scores['p1'], equals(1));
      expect(to2.state.scores['p2'], equals(1));

      // R3: p1 terk eder
      final r3 = MatchEngine.startNextRound(
        state: to2.state,
        questions: sampleQuestions,
        random: random,
        questionOrder: ['q1', 'q2', 'q3'],
        nowMs: 47000,
      );
      final forfeitRes = MatchEngine.forfeit(state: r3.state, playerId: 'p1', nowMs: 49000);

      expect(forfeitRes.state.winnerId, equals('p2'));
      expect(forfeitRes.state.scores['p2'], equals(2));
      expect(forfeitRes.state.scores['p1'], equals(0));
      expect(forfeitRes.state.roundHistory.length, equals(3));
    });

    test('6d. forfeit() roundEnded fazında mükerrer tur kaydı oluşturmaz', () {
      final config = const MatchConfig();
      final random = math.Random(1);

      final startRes = MatchEngine.start(
        config: config,
        playerIds: ['p1', 'p2'],
        questions: sampleQuestions,
        random: random,
        questionOrder: ['q1', 'q2'],
        nowMs: 1000,
      );

      final sub1 = MatchEngine.submit(state: startRes.state, playerId: 'p1', rawInput: 'audi', nowMs: 2000);
      final to1 = MatchEngine.checkTimeout(state: sub1.state, nowMs: 23000);
      expect(to1.state.phase, equals(MatchPhase.roundEnded));
      expect(to1.state.roundHistory.length, equals(1));

      // roundEnded fazında terk
      final forfeitRes = MatchEngine.forfeit(state: to1.state, playerId: 'p2', nowMs: 23500);
      expect(forfeitRes.state.phase, equals(MatchPhase.matchFinished));
      expect(forfeitRes.state.winnerId, equals('p1'));
      expect(forfeitRes.state.scores['p1'], equals(2));
      expect(forfeitRes.state.scores['p2'], equals(0));
      // Mükerrer tur eklenmemiş olmalı
      expect(forfeitRes.state.roundHistory.length, equals(1));
    });

    test('7. Grace period sınır testleri (1ms öncesinde geçerli, tam sınırda ve sonrasında timeout)', () {
      final config = const MatchConfig(answerSeconds: 10, graceMs: 500);
      final random = math.Random(1);

      final res = MatchEngine.start(
        config: config,
        playerIds: ['p1', 'p2'],
        questions: sampleQuestions,
        random: random,
        nowMs: 1000,
      );
      final state = res.state;

      // 1ms öncesinde gönderilen cevap kabul edilmelidir (11499 < 11500)
      final borderValidRes = MatchEngine.submit(
        state: state,
        playerId: 'p1',
        rawInput: 'audi',
        nowMs: 11499,
      );
      expect(borderValidRes.events.first, isA<AnswerAccepted>());

      // Tam sınırda gönderilen cevap timeout olmalıdır (11500 >= 11500)
      final borderExactRes = MatchEngine.submit(
        state: state,
        playerId: 'p1',
        rawInput: 'audi',
        nowMs: 11500,
      );
      expect(borderExactRes.events.first, isA<RoundWon>());
      expect((borderExactRes.events.first as RoundWon).reason, equals(RoundEndReason.timeout));

      // Sınırı 1ms geçen gönderim timeout olmalıdır
      final borderOverRes = MatchEngine.submit(
        state: state,
        playerId: 'p1',
        rawInput: 'audi',
        nowMs: 11501,
      );
      expect(borderOverRes.events.first, isA<RoundWon>());
      expect((borderOverRes.events.first as RoundWon).reason, equals(RoundEndReason.timeout));

      // checkTimeout için de 1ms öncesinde timeout oluşmamalı, tam sınırda ve sonrasında oluşmalı
      final checkBorderBefore = MatchEngine.checkTimeout(state: state, nowMs: 11499);
      expect(checkBorderBefore.events, isEmpty);

      final checkBorderExact = MatchEngine.checkTimeout(state: state, nowMs: 11500);
      expect(checkBorderExact.events.first, isA<RoundWon>());
      expect((checkBorderExact.events.first as RoundWon).reason, equals(RoundEndReason.timeout));

      final checkBorderOver = MatchEngine.checkTimeout(state: state, nowMs: 11501);
      expect(checkBorderOver.events.first, isA<RoundWon>());
      expect((checkBorderOver.events.first as RoundWon).reason, equals(RoundEndReason.timeout));
    });

    test('8. RoundRecord tüm denemeleri ve sonucu eksiksiz kaydeder', () {
      final config = const MatchConfig(answerSeconds: 15, nearMissPerRound: 1);
      final random = math.Random(1);

      final testQ = _createQuestion(
        id: 'q_history',
        text: 'Tarih Sorusu',
        answersMap: {
          'Ankara': ['ank'],
          'Paris': [],
          'Berlin': [],
        },
      );

      var res = MatchEngine.start(
        config: config,
        playerIds: ['p1', 'p2'],
        questions: [testQ],
        random: random,
        nowMs: 1000,
      );
      var state = res.state;

      // 1. Deneme: p1 doğru (ankara) t=2000
      res = MatchEngine.submit(state: state, playerId: 'p1', rawInput: 'ankara', nowMs: 2000);
      state = res.state;

      // 2. Deneme: p2 near miss (parsi) t=5000
      res = MatchEngine.submit(state: state, playerId: 'p2', rawInput: 'parsi', nowMs: 5000);
      state = res.state;

      // 3. Deneme: p2 doğru (paris) t=8000
      res = MatchEngine.submit(state: state, playerId: 'p2', rawInput: 'paris', nowMs: 8000);
      state = res.state;

      // 4. Deneme: p1 yanlış (xyz) t=11000
      res = MatchEngine.submit(state: state, playerId: 'p1', rawInput: 'xyz', nowMs: 11000);
      state = res.state;

      // 5. p1 süre aşımı -> Tur biter
      res = MatchEngine.checkTimeout(state: state, nowMs: state.deadlineMs + 10);
      state = res.state;

      expect(state.roundHistory.length, equals(1));
      final record = state.roundHistory.first;

      expect(record.questionId, equals('q_history'));
      expect(record.starterPlayerId, equals('p1'));
      expect(record.winnerId, equals('p2'));
      expect(record.reason, equals(RoundEndReason.timeout));

      expect(record.attempts.length, equals(4));
      expect(record.attempts[0].resultType, equals(AttemptResultType.correct));
      expect(record.attempts[1].resultType, equals(AttemptResultType.nearMiss));
      expect(record.attempts[2].resultType, equals(AttemptResultType.correct));
      expect(record.attempts[3].resultType, equals(AttemptResultType.wrong));
    });

    test('8b. Terk ve süre aşımı sonrası RoundRecord\'da boş veya sahte deneme bulunmaz', () {
      final config = const MatchConfig(answerSeconds: 5, graceMs: 0);
      final random = math.Random(1);

      // Süre aşımı durumu
      var res = MatchEngine.start(
        config: config,
        playerIds: ['p1', 'p2'],
        questions: sampleQuestions,
        random: random,
        nowMs: 1000,
      );
      var state = res.state;

      // p1 bir cevap yazsın
      res = MatchEngine.submit(state: state, playerId: 'p1', rawInput: 'ankara', nowMs: 2000);
      state = res.state;

      // Süre aşımı olsun
      res = MatchEngine.checkTimeout(state: state, nowMs: 10000);
      state = res.state;

      expect(state.roundHistory.first.attempts.length, equals(1));
      expect(state.roundHistory.first.attempts.every((a) => a.rawInput.trim().isNotEmpty), isTrue);

      // Terk durumu
      res = MatchEngine.startNextRound(state: state, questions: sampleQuestions, random: random, nowMs: 11000);
      state = res.state;

      res = MatchEngine.forfeit(state: state, playerId: 'p1', nowMs: 12000);
      state = res.state;

      final forfeitRecord = state.roundHistory.last;
      expect(forfeitRecord.attempts, isEmpty);
      expect(forfeitRecord.reason, equals(RoundEndReason.forfeit));
    });

    test('9. minAnswersPerQuestion eşiğinin altındaki soru hiç seçilmez', () {
      final qFew = _createQuestion(
        id: 'q_few',
        text: 'Az Cevaplı Soru (2 Cevap)',
        answersMap: {'Cevap1': [], 'Cevap2': []},
      );
      final qAdequate1 = _createQuestion(
        id: 'q_adeq1',
        text: 'Yeterli Soru 1 (10 Cevap)',
        answersMap: {for (var i = 1; i <= 10; i++) 'Cevap$i': []},
      );
      final qAdequate2 = _createQuestion(
        id: 'q_adeq2',
        text: 'Yeterli Soru 2 (12 Cevap)',
        answersMap: {for (var i = 1; i <= 12; i++) 'Cevap$i': []},
      );

      final config = const MatchConfig(minAnswersPerQuestion: 10);
      final random = math.Random(123);

      for (int i = 0; i < 15; i++) {
        final res = MatchEngine.start(
          config: config,
          playerIds: ['p1', 'p2'],
          questions: [qFew, qAdequate1, qAdequate2],
          random: random,
          nowMs: 1000,
        );
        expect(res.state.currentQuestion!.id, isNot(equals('q_few')));
        expect(res.state.currentQuestion!.answers.length, greaterThanOrEqualTo(10));
      }
    });

    test('10. minAnswersPerQuestion sonrası havuz yetersizse (boşsa) hata fırlatır', () {
      final qFew = _createQuestion(
        id: 'q_few',
        text: 'Az Cevaplı Soru (2 Cevap)',
        answersMap: {'Cevap1': [], 'Cevap2': []},
      );

      final config = const MatchConfig(minAnswersPerQuestion: 10);
      final random = math.Random(1);

      expect(
        () => MatchEngine.start(
          config: config,
          playerIds: ['p1', 'p2'],
          questions: [qFew],
          random: random,
          nowMs: 1000,
        ),
        throwsArgumentError,
      );
    });

    test('11. minAnswersPerQuestion varsayılan 0 eski davranışı korur', () {
      final qFew = _createQuestion(
        id: 'q_few',
        text: 'Az Cevaplı Soru (2 Cevap)',
        answersMap: {'Cevap1': [], 'Cevap2': []},
      );

      final config = const MatchConfig();
      expect(config.minAnswersPerQuestion, equals(0));

      final random = math.Random(1);
      final res = MatchEngine.start(
        config: config,
        playerIds: ['p1', 'p2'],
        questions: [qFew],
        random: random,
        nowMs: 1000,
      );
      expect(res.state.currentQuestion!.id, equals('q_few'));
    });

    test('12. Yakın deneme ipucu hakkı varken ve bittiğinde isClose=true olur, rakipten gizlenir, sahibine görünür', () {
      final config = const MatchConfig(nearMissPerRound: 1, answerSeconds: 15);
      final random = math.Random(1);

      final testQ = _createQuestion(
        id: 'q_near_test',
        text: 'Araba Markaları',
        answersMap: {
          'Audi': [], // 4 harf, 1 hata toleransı
          'Ferrari': [], // 7 harf, 1 hata toleransı
        },
      );

      var res = MatchEngine.start(
        config: config,
        playerIds: ['p1', 'p2'],
        questions: [testQ],
        random: random,
        nowMs: 1000,
      );
      var state = res.state;

      // 12.1: p1 ilk yakın denemesini yapar: "aude" -> "Audi"
      // İpucu hakkı var: isClose=true, hintShown=true, resultType=nearMiss
      res = MatchEngine.submit(
        state: state,
        playerId: 'p1',
        rawInput: 'aude',
        nowMs: 2000,
      );
      state = res.state;
      expect(res.events.first, isA<NearMiss>());
      expect(state.currentRoundAttempts.last.isClose, isTrue);
      expect(state.currentRoundAttempts.last.hintShown, isTrue);
      expect(state.currentRoundAttempts.last.resultType, equals(AttemptResultType.nearMiss));

      // Aktif turda hintShown=true olan deneme HERKESE gizlidir (ne p1 ne p2 balon olarak görür)
      var p1Visible = visibleAttempts(state.currentRoundRecord, 'p1', true);
      expect(p1Visible.any((a) => a.rawInput == 'aude'), isFalse);

      var p2Visible = visibleAttempts(state.currentRoundRecord, 'p2', true);
      expect(p2Visible.any((a) => a.rawInput == 'aude'), isFalse);

      // 12.2: p1 ikinci yakın denemesini yapar: "ferari" -> "Ferrari"
      // İpucu hakkı bitti (quota=0): isClose=true, hintShown=false, resultType=wrong
      res = MatchEngine.submit(
        state: state,
        playerId: 'p1',
        rawInput: 'ferari',
        nowMs: 3000,
      );
      state = res.state;
      expect(res.events.first, isA<WrongAnswer>());
      expect(state.currentRoundAttempts.last.isClose, isTrue);
      expect(state.currentRoundAttempts.last.hintShown, isFalse);
      expect(state.currentRoundAttempts.last.resultType, equals(AttemptResultType.wrong));

      // Hak bitmiş olsa bile aktif turda p1 (sahibi) görür, rakip p2 GÖRMEZ
      p1Visible = visibleAttempts(state.currentRoundRecord, 'p1', true);
      expect(p1Visible.any((a) => a.rawInput == 'ferari'), isTrue);

      p2Visible = visibleAttempts(state.currentRoundRecord, 'p2', true);
      expect(p2Visible.any((a) => a.rawInput == 'ferari'), isFalse);

      // 12.3: Tur bitince (roundActive = false), her iki deneme de hem p1 hem p2'ye görünür
      final roundEndedVisibleP1 = visibleAttempts(state.currentRoundRecord, 'p1', false);
      expect(roundEndedVisibleP1.any((a) => a.rawInput == 'aude'), isTrue);
      expect(roundEndedVisibleP1.any((a) => a.rawInput == 'ferari'), isTrue);

      final roundEndedVisibleP2 = visibleAttempts(state.currentRoundRecord, 'p2', false);
      expect(roundEndedVisibleP2.any((a) => a.rawInput == 'aude'), isTrue);
      expect(roundEndedVisibleP2.any((a) => a.rawInput == 'ferari'), isTrue);
    });

    test('13. Yakın olmayan yanlış deneme ve eşik dışı kelimeler isClose=false olur ve rakibe gizlenmez', () {
      final config = const MatchConfig(nearMissPerRound: 1, answerSeconds: 15);
      final random = math.Random(1);

      final testQ = _createQuestion(
        id: 'q_far_test',
        text: 'Araba Markaları',
        answersMap: {
          'Audi': [],
          'Bmw': [], // 3 harf -> tolerans 0
        },
      );

      var res = MatchEngine.start(
        config: config,
        playerIds: ['p1', 'p2'],
        questions: [testQ],
        random: random,
        nowMs: 1000,
      );
      var state = res.state;

      // 13.1: Tamamen alakasız yanlış kelime
      res = MatchEngine.submit(
        state: state,
        playerId: 'p1',
        rawInput: 'karpuz',
        nowMs: 2000,
      );
      state = res.state;
      expect(res.events.first, isA<WrongAnswer>());
      expect(state.currentRoundAttempts.last.isClose, isFalse);
      expect(state.currentRoundAttempts.last.hintShown, isFalse);

      // Rakip p2 bu yanlış denemeyi görür (gizlenmez)
      var p2Visible = visibleAttempts(state.currentRoundRecord, 'p2', true);
      expect(p2Visible.any((a) => a.rawInput == 'karpuz'), isTrue);

      // 13.2: 3 harfli eşik dışı kelime ("bmv" -> "Bmw", 3 harf tolerans 0)
      res = MatchEngine.submit(
        state: state,
        playerId: 'p1',
        rawInput: 'bmv',
        nowMs: 3000,
      );
      state = res.state;
      expect(state.currentRoundAttempts.last.isClose, isFalse);

      // Rakip p2 bunu da görür
      p2Visible = visibleAttempts(state.currentRoundRecord, 'p2', true);
      expect(p2Visible.any((a) => a.rawInput == 'bmv'), isTrue);
    });

    test('14. Doğru ve tekrar cevapların isClose ve hintShown değerleri false olur, kurallar değişmez', () {
      final config = const MatchConfig(answerSeconds: 15);
      final random = math.Random(1);

      final testQ = _createQuestion(
        id: 'q_std',
        text: 'Test',
        answersMap: {
          'Audi': [],
          'Bmw': [],
        },
      );

      var res = MatchEngine.start(
        config: config,
        playerIds: ['p1', 'p2'],
        questions: [testQ],
        random: random,
        nowMs: 1000,
      );
      var state = res.state;

      // Doğru cevap
      res = MatchEngine.submit(
        state: state,
        playerId: 'p1',
        rawInput: 'Audi',
        nowMs: 2000,
      );
      state = res.state;
      expect(res.events.first, isA<AnswerAccepted>());
      expect(state.currentRoundAttempts.last.isClose, isFalse);
      expect(state.currentRoundAttempts.last.hintShown, isFalse);

      // Tekrar cevap (sıra p2'de iken Audi tekrar söyler)
      res = MatchEngine.submit(
        state: state,
        playerId: 'p2',
        rawInput: 'Audi',
        nowMs: 3000,
      );
      state = res.state;
      expect(res.events.first, isA<AlreadySaid>());
      expect(state.currentRoundAttempts.last.isClose, isFalse);
      expect(state.currentRoundAttempts.last.hintShown, isFalse);
    });

    group('isSystemPowerup & viaPowerup Testleri', () {
      test('1. Yanlış cevaptan hemen sonra (minSubmitIntervalMs dolmadan) normal submit tooFast döner', () {
        final random = math.Random(1);
        final config = const MatchConfig(
          answerSeconds: 15,
          minSubmitIntervalMs: 600,
        );
        var res = MatchEngine.start(
          config: config,
          playerIds: ['p1', 'p2'],
          questions: [sampleQuestions[0]],
          random: random,
          nowMs: 1000,
        );
        var state = res.state;

        // p1 yanlış cevap gönderir
        res = MatchEngine.submit(
          state: state,
          playerId: 'p1',
          rawInput: 'YanlisKelime',
          nowMs: 1100,
        );
        state = res.state;
        expect(res.events.first, isA<WrongAnswer>());

        // 100 ms sonra (600 ms dolmadan) normal submit -> tooFast olmalı
        res = MatchEngine.submit(
          state: state,
          playerId: 'p1',
          rawInput: 'Audi',
          nowMs: 1200,
          isSystemPowerup: false,
        );
        expect(res.events.first, isA<Ignored>());
        expect((res.events.first as Ignored).reason, 'tooFast');
      });

      test('2. Yanlış cevaptan hemen sonra isSystemPowerup: true ile gönderim tooFast engeline takılmaz', () {
        final random = math.Random(1);
        final config = const MatchConfig(
          answerSeconds: 15,
          minSubmitIntervalMs: 600,
        );
        var res = MatchEngine.start(
          config: config,
          playerIds: ['p1', 'p2'],
          questions: [sampleQuestions[0]],
          random: random,
          nowMs: 1000,
        );
        var state = res.state;

        // p1 yanlış cevap gönderir
        res = MatchEngine.submit(
          state: state,
          playerId: 'p1',
          rawInput: 'YanlisKelime',
          nowMs: 1100,
        );
        state = res.state;
        expect(res.events.first, isA<WrongAnswer>());

        // 100 ms sonra isSystemPowerup: true ile gönderim -> kabul edilmeli (tooFast atlanır)
        res = MatchEngine.submit(
          state: state,
          playerId: 'p1',
          rawInput: 'Audi',
          nowMs: 1200,
          isSystemPowerup: true,
        );
        state = res.state;
        expect(res.events.first, isA<AnswerAccepted>());
        expect(state.turnPlayerId, 'p2'); // Sıra rakibe geçti
        expect(state.usedAnswerIds, contains('audi')); // usedAnswerIds güncellendi
      });

      test('3. isSystemPowerup: true ile maxAttemptsPerTurn limiti de atlanır', () {
        final random = math.Random(1);
        final config = const MatchConfig(
          answerSeconds: 15,
          minSubmitIntervalMs: 0,
          maxAttemptsPerTurn: 2,
        );
        var res = MatchEngine.start(
          config: config,
          playerIds: ['p1', 'p2'],
          questions: [sampleQuestions[0]],
          random: random,
          nowMs: 1000,
        );
        var state = res.state;

        // 2 kez yanlış cevap (limit doldu)
        res = MatchEngine.submit(state: state, playerId: 'p1', rawInput: 'Y1', nowMs: 1100);
        state = res.state;
        res = MatchEngine.submit(state: state, playerId: 'p1', rawInput: 'Y2', nowMs: 1200);
        state = res.state;

        // 3. normal deneme -> tooManyAttempts
        res = MatchEngine.submit(state: state, playerId: 'p1', rawInput: 'Audi', nowMs: 1300, isSystemPowerup: false);
        expect(res.events.first, isA<Ignored>());
        expect((res.events.first as Ignored).reason, 'tooManyAttempts');

        // isSystemPowerup: true ile deneme -> kabul edilir
        res = MatchEngine.submit(state: state, playerId: 'p1', rawInput: 'Audi', nowMs: 1350, isSystemPowerup: true);
        expect(res.events.first, isA<AnswerAccepted>());
      });

      test('4. viaPowerup bayrağı yalnızca isSystemPowerup: true olduğunda true taşır, normal submitte false kalır', () {
        final random = math.Random(1);
        final config = const MatchConfig(answerSeconds: 15);
        var res = MatchEngine.start(
          config: config,
          playerIds: ['p1', 'p2'],
          questions: [sampleQuestions[0]],
          random: random,
          nowMs: 1000,
        );
        var state = res.state;

        // p1 normal submit ile doğru cevap verir -> viaPowerup false olmalı
        res = MatchEngine.submit(
          state: state,
          playerId: 'p1',
          rawInput: 'Audi',
          nowMs: 2000,
          isSystemPowerup: false,
        );
        state = res.state;
        expect(state.currentRoundAttempts.last.viaPowerup, isFalse);

        // Sıra p2'ye geçti; p2 isSystemPowerup: true ile doğru cevap verir -> viaPowerup true olmalı
        res = MatchEngine.submit(
          state: state,
          playerId: 'p2',
          rawInput: 'BMW',
          nowMs: 3000,
          isSystemPowerup: true,
        );
        state = res.state;
        expect(state.currentRoundAttempts.last.viaPowerup, isTrue);
      });
    });

    group('Repeated Deneme Kotası ve Cooldown Testleri', () {
      test('1. Çok sayıda repeated (ve alias) denemesi currentTurnAttempts sayacını artırmaz, 25 sınırını tüketmez', () {
        final random = math.Random(1);
        final config = const MatchConfig(
          answerSeconds: 20,
          minSubmitIntervalMs: 600,
          maxAttemptsPerTurn: 25,
        );
        final testQ = _createQuestion(
          id: 'q_rep_quota',
          text: 'Takımlar',
          answersMap: {
            'Beşiktaş': ['besiktas', 'bjk', 'kara kartal'],
            'Galatasaray': ['galatasaray', 'gs'],
          },
        );

        var res = MatchEngine.start(
          config: config,
          playerIds: ['p1', 'p2'],
          questions: [testQ],
          random: random,
          nowMs: 1000,
        );
        var state = res.state;

        // p1 'bjk' ile doğru cevap verir -> sıra p2'de, currentTurnAttempts == 0
        res = MatchEngine.submit(
          state: state,
          playerId: 'p1',
          rawInput: 'bjk',
          nowMs: 2000,
        );
        state = res.state;
        expect(state.turnPlayerId, equals('p2'));
        expect(state.currentTurnAttempts, equals(0));

        // p2 26 kez repeated (alias: 'kara kartal') gönderir (700 ms arayla)
        for (int i = 0; i < 26; i++) {
          res = MatchEngine.submit(
            state: state,
            playerId: 'p2',
            rawInput: 'kara kartal',
            nowMs: 2700 + i * 700,
          );
          expect(res.events.first, isA<AlreadySaid>());
          expect((res.events.first as AlreadySaid).answerDisplay, equals('Beşiktaş'));
          state = res.state;
          expect(state.currentTurnAttempts, equals(0));
        }

        // 600 ms içinde hemen yeni gönderim tooFast döner (cooldown korunur)
        final tooFast = MatchEngine.submit(
          state: state,
          playerId: 'p2',
          rawInput: 'gs',
          nowMs: 2700 + 25 * 700 + 300,
        );
        expect(tooFast.events.first, isA<Ignored>());
        expect((tooFast.events.first as Ignored).reason, equals('tooFast'));

        // 600 ms sonrası geçerli cevap kabul edilir
        final accepted = MatchEngine.submit(
          state: state,
          playerId: 'p2',
          rawInput: 'gs',
          nowMs: 2700 + 25 * 700 + 700,
        );
        expect(accepted.events.first, isA<AnswerAccepted>());
        expect((accepted.events.first as AnswerAccepted).answerDisplay, equals('Galatasaray'));
      });
    });
  });
}
