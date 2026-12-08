import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/game/domain/bot/bot_config.dart';
import 'package:app/features/game/domain/bot/bot_player.dart';
import 'package:app/features/game/domain/models.dart';
import 'package:app/features/game/domain/text_normalizer.dart';
import 'package:app/features/game/domain/answer_matcher.dart';

Question _makeTestQuestion({
  required String id,
  required String text,
  required List<String> answerWords,
}) {
  return Question(
    id: id,
    categoryId: 'test_category',
    text: text,
    answers: answerWords.map((w) {
      final norm = TextNormalizer.normalize(w);
      return Answer(id: norm, display: w, aliases: [norm]);
    }).toList(),
  );
}

void main() {
  group('BotPlayer Testleri', () {
    late Question question;

    setUp(() {
      question = _makeTestQuestion(
        id: 'q_bot_test',
        text: 'Test Sorusu',
        answerWords: [
          'Ankara',
          'İstanbul',
          'İzmir',
          'Bursa',
          'Antalya',
          'Adana',
          'Konya',
          'Trabzon',
          'Samsun',
          'Eskişehir',
        ],
      );
    });

    test('1. Gecikmeler thinkMinMs ve thinkMaxMs aralığındadır ve denemeler arası en az 1500ms dir', () {
      const config = BotConfig(thinkMinMs: 3000, thinkMaxMs: 7000, wrongBeforeChance: 0.5);
      final random = math.Random(42);

      for (int i = 0; i < 50; i++) {
        final decision = BotPlayer.decide(
          question: question,
          usedAnswerIds: {},
          random: random,
          config: config,
        );

        if (decision.actions.isNotEmpty) {
          final totalDelay = decision.actions.fold(0, (sum, a) => sum + a.delayMs);
          expect(totalDelay, greaterThanOrEqualTo(3000));
          expect(totalDelay, lessThanOrEqualTo(7000));

          if (decision.actions.length > 1) {
            for (int k = 1; k < decision.actions.length; k++) {
              expect(decision.actions[k].delayMs, greaterThanOrEqualTo(BotConfig.minCorrectionIntervalMs));
            }
          }
        }
      }
    });

    test('2. Kullanılmış cevaplar asla seçilmez', () {
      final used = {'ankara', 'istanbul', 'izmir', 'bursa', 'antalya', 'adana', 'konya', 'trabzon', 'samsun'};
      // Sadece 'eskisehir' kaldı
      const config = BotConfig(baseKnowChance: 1.0, extraKnowChance: 0.0, wrongBeforeChance: 0.0);
      final random = math.Random(1);

      for (int i = 0; i < 20; i++) {
        final decision = BotPlayer.decide(
          question: question,
          usedAnswerIds: used,
          random: random,
          config: config,
        );

        expect(decision.actions, isNotEmpty);
        final finalInput = decision.actions.last.input;
        final norm = TextNormalizer.normalize(finalInput);
        expect(used, isNot(contains(norm)));
        expect(norm, equals('eskisehir'));
      }
    });

    test('3. Kalan cevap az olunca bilme şansı istatistiksel olarak düşer', () {
      const config = BotConfig(
        baseKnowChance: 0.20,
        extraKnowChance: 0.80,
        wrongAnswerChance: 0.5,
        wrongBeforeChance: 0.0,
      );

      // Durum A: 10 cevabın 10'u da duruyor (oran = 1.0, knowChance = 1.0)
      final randomA = math.Random(100);
      int knownCountA = 0;
      const samples = 200;

      final allAnswerIds = question.answers.map((a) => a.id).toSet();

      for (int i = 0; i < samples; i++) {
        final decision = BotPlayer.decide(
          question: question,
          usedAnswerIds: {},
          random: randomA,
          config: config,
        );
        if (decision.actions.isNotEmpty && allAnswerIds.contains(TextNormalizer.normalize(decision.actions.last.input))) {
          knownCountA++;
        }
      }

      // Durum B: 10 cevabın 9'u kullanılmış, sadece 1'i duruyor (oran = 0.1, knowChance = 0.28)
      final randomB = math.Random(100);
      int knownCountB = 0;
      final used9 = question.answers.take(9).map((a) => a.id).toSet();

      for (int i = 0; i < samples; i++) {
        final decision = BotPlayer.decide(
          question: question,
          usedAnswerIds: used9,
          random: randomB,
          config: config,
        );
        if (decision.actions.isNotEmpty && allAnswerIds.contains(TextNormalizer.normalize(decision.actions.last.input))) {
          knownCountB++;
        }
      }

      expect(knownCountA, greaterThanOrEqualTo(190));
      expect(knownCountB, lessThan(knownCountA));
      expect(knownCountB, lessThan(100));
      expect(knownCountB, greaterThan(25));
    });

    test('4. Tohumlu Random ile tam deterministik davranır', () {
      final random1 = math.Random(12345);
      final random2 = math.Random(12345);

      for (int i = 0; i < 20; i++) {
        final dec1 = BotPlayer.decide(
          question: question,
          usedAnswerIds: {'ankara'},
          random: random1,
        );
        final dec2 = BotPlayer.decide(
          question: question,
          usedAnswerIds: {'ankara'},
          random: random2,
        );

        expect(dec1.actions.length, equals(dec2.actions.length));
        for (int k = 0; k < dec1.actions.length; k++) {
          expect(dec1.actions[k].input, equals(dec2.actions[k].input));
          expect(dec1.actions[k].delayMs, equals(dec2.actions[k].delayMs));
        }
      }
    });

    test('5. Bilmeyen bot: en fazla 1 yanlış deneme yapar (0 veya 1), asla 2 yanlış deneme yapmaz, sonra sessiz kalır', () {
      const config = BotConfig(
        baseKnowChance: 0.0,
        extraKnowChance: 0.0,
        wrongAnswerChance: 0.5,
      );
      final random = math.Random(42);

      int silentCount = 0;
      int oneWrongCount = 0;

      for (int i = 0; i < 150; i++) {
        final decision = BotPlayer.decide(
          question: question,
          usedAnswerIds: {},
          random: random,
          config: config,
        );

        final allAnswerIds = question.answers.map((a) => a.id).toSet();

        expect(decision.actions.length, lessThanOrEqualTo(1));
        if (decision.actions.isEmpty) {
          silentCount++;
        } else {
          oneWrongCount++;
          expect(allAnswerIds, isNot(contains(TextNormalizer.normalize(decision.actions[0].input))));
          expect(decision.actions[0].delayMs, greaterThanOrEqualTo(config.thinkMinMs));
          expect(decision.actions[0].delayMs, lessThanOrEqualTo(config.thinkMaxMs));
        }
      }

      expect(silentCount, greaterThan(20));
      expect(oneWrongCount, greaterThan(20));
    });

    test('6. Bilen bot wrongBeforeChance ile önce 1 yanlış deneme, sonra doğru cevap verir', () {
      const config = BotConfig(
        baseKnowChance: 1.0,
        extraKnowChance: 0.0,
        wrongBeforeChance: 1.0, // Her zaman önce yanlış deneme yap
        thinkMinMs: 3000,
        thinkMaxMs: 4000,
      );
      final random = math.Random(7);

      final allAnswerIds = question.answers.map((a) => a.id).toSet();

      for (int i = 0; i < 20; i++) {
        final decision = BotPlayer.decide(
          question: question,
          usedAnswerIds: {},
          random: random,
          config: config,
        );

        expect(decision.actions.length, equals(2));
        // 1. Eylem: yanlış kelime
        final firstNorm = TextNormalizer.normalize(decision.actions[0].input);
        expect(allAnswerIds, isNot(contains(firstNorm)));

        // 2. Eylem: doğru kelime
        final secondNorm = TextNormalizer.normalize(decision.actions[1].input);
        expect(allAnswerIds, contains(secondNorm));

        // Denemeler arası en az 1500 ms (minCorrectionIntervalMs)
        expect(decision.actions[1].delayMs, greaterThanOrEqualTo(BotConfig.minCorrectionIntervalMs));

        // Toplam süre thinkMin..thinkMax
        final totalDelay = decision.actions[0].delayMs + decision.actions[1].delayMs;
        expect(totalDelay, greaterThanOrEqualTo(3000));
        expect(totalDelay, lessThanOrEqualTo(4000));
      }
    });

    test('6b. Bilen bot: Süre yetersizse (< 3000ms) wrongBefore tetiklense bile ilk yanlış atılmaz, direkt doğru cevap verilir', () {
      const config = BotConfig(
        baseKnowChance: 1.0,
        extraKnowChance: 0.0,
        wrongBeforeChance: 1.0, // Her zaman yanlış deneme istemi
        thinkMinMs: 1500,
        thinkMaxMs: 2500, // < 3000ms eşiği
      );
      final random = math.Random(42);

      final allAnswerIds = question.answers.map((a) => a.id).toSet();

      for (int i = 0; i < 20; i++) {
        final decision = BotPlayer.decide(
          question: question,
          usedAnswerIds: {},
          random: random,
          config: config,
        );

        // İki mesaj için 1.5 + 1.5 = 3 sn gerektiğinden, ilk yanlış atılmamalı, doğrudan 1 doğru cevap gelmeli
        expect(decision.actions.length, equals(1));
        final norm = TextNormalizer.normalize(decision.actions.first.input);
        expect(allAnswerIds, contains(norm));
        expect(decision.actions.first.delayMs, greaterThanOrEqualTo(1500));
        expect(decision.actions.first.delayMs, lessThanOrEqualTo(2500));
      }
    });

    test('6c. Bot hiçbir koşulda aynı turda 2den fazla aksiyon üretmez', () {
      final random = math.Random(12345);

      for (int i = 0; i < 200; i++) {
        final persona = BotPersona.values[random.nextInt(BotPersona.values.length)];
        final config = BotConfig.forPersona(persona);

        final decision = BotPlayer.decide(
          question: question,
          usedAnswerIds: {},
          random: random,
          config: config,
        );

        expect(decision.actions.length, lessThanOrEqualTo(2),
            reason: 'Bir turdaki bot eylem sayısı asla 2yi geçemez!');
      }
    });

    test('7. 3 Persona tanımları tek doğruluk kaynağından ve doğru değerlerle üretilir', () {
      final dengeli = BotConfig.forPersona(BotPersona.dengeli);
      final aceleci = BotConfig.forPersona(BotPersona.aceleci);
      final dusunur = BotConfig.forPersona(BotPersona.dusunur);

      expect(dengeli.persona, equals(BotPersona.dengeli));
      expect(aceleci.persona, equals(BotPersona.aceleci));
      expect(dusunur.persona, equals(BotPersona.dusunur));

      // Aceleci daha hızlı ve daha çok hata yapar
      expect(aceleci.thinkMinMs, lessThan(dengeli.thinkMinMs));
      expect(aceleci.thinkMaxMs, lessThan(dengeli.thinkMaxMs));
      expect(aceleci.wrongAnswerChance, greaterThan(dengeli.wrongAnswerChance));

      // Düşünür daha yavaş ve daha az hata yapar
      expect(dusunur.thinkMinMs, greaterThan(dengeli.thinkMinMs));
      expect(dusunur.thinkMaxMs, greaterThan(dengeli.thinkMaxMs));
      expect(dusunur.wrongAnswerChance, lessThan(dengeli.wrongAnswerChance));
    });

    test('8. Yanlış cevap üretimi (typo ve AnswerMatcher): Asla doğru cevapla eşleşmez', () {
      final matcher = AnswerMatcher(question);
      final random = math.Random(999);

      for (int i = 0; i < 100; i++) {
        final wrongWord = BotPlayer.generateWrongAnswer(
          question: question,
          matcher: matcher,
          random: random,
        );

        final result = matcher.check(wrongWord, const {});
        expect(result.isWrong, isTrue, reason: 'Üretilen "$wrongWord" doğru sayılmamalı!');
      }
    });

    test('9. Tur içi yorulma (fatigue): 3. doğrudan sonra bilme şansı istatistiksel olarak azalır', () {
      const config = BotConfig(
        baseKnowChance: 0.50,
        extraKnowChance: 0.0,
        wrongAnswerChance: 1.0,
      );
      const samples = 300;

      int freshKnew = 0;
      final rngFresh = math.Random(42);
      for (int i = 0; i < samples; i++) {
        final dec = BotPlayer.decide(
          question: question,
          usedAnswerIds: {},
          random: rngFresh,
          config: config,
          roundBotSuccessCount: 0,
        );
        final isCorrect = dec.actions.isNotEmpty &&
            question.answers.any((a) => a.id == TextNormalizer.normalize(dec.actions.last.input));
        if (isCorrect) freshKnew++;
      }

      int fatiguedKnew = 0;
      final rngFatigued = math.Random(42);
      for (int i = 0; i < samples; i++) {
        final dec = BotPlayer.decide(
          question: question,
          usedAnswerIds: {},
          random: rngFatigued,
          config: config,
          roundBotSuccessCount: BotConfig.fatigueAnswerThreshold,
        );
        final isCorrect = dec.actions.isNotEmpty &&
            question.answers.any((a) => a.id == TextNormalizer.normalize(dec.actions.last.input));
        if (isCorrect) fatiguedKnew++;
      }

      expect(fatiguedKnew, lessThan(freshKnew));
    });

    test('10. Telafi (rubber-banding): Bot öndeyken bilme şansı düşer, bot gerideyken artar', () {
      const config = BotConfig(
        baseKnowChance: 0.50,
        extraKnowChance: 0.0,
        thinkMinMs: 3000,
        thinkMaxMs: 6000,
      );
      const samples = 300;

      int behindKnew = 0;
      final rngBehind = math.Random(123);
      for (int i = 0; i < samples; i++) {
        final dec = BotPlayer.decide(
          question: question,
          usedAnswerIds: {},
          random: rngBehind,
          config: config,
          humanScore: 2,
          botScore: 0,
        );
        final isCorrect = dec.actions.isNotEmpty &&
            question.answers.any((a) => a.id == TextNormalizer.normalize(dec.actions.last.input));
        if (isCorrect) behindKnew++;
      }

      int aheadKnew = 0;
      final rngAhead = math.Random(123);
      for (int i = 0; i < samples; i++) {
        final dec = BotPlayer.decide(
          question: question,
          usedAnswerIds: {},
          random: rngAhead,
          config: config,
          humanScore: 0,
          botScore: 2,
        );
        final isCorrect = dec.actions.isNotEmpty &&
            question.answers.any((a) => a.id == TextNormalizer.normalize(dec.actions.last.input));
        if (isCorrect) aheadKnew++;
      }

      expect(aheadKnew, lessThan(behindKnew));
    });

    test('11. Tüm personalar için binlerce örnekte gönderme anı tur bitiminden en az botLatestSubmitMarginMs (4000ms) önce kalır', () {
      const marginMs = BotConfig.botLatestSubmitMarginMs;
      expect(marginMs, 4000);

      final remainingScenarios = [20000, 12000, 8000, 5000, 4500];
      for (final persona in BotPersona.values) {
        final config = BotConfig.forPersona(persona);
        for (final remainingTurnMs in remainingScenarios) {
          final rng = math.Random(1000 + persona.index * 100 + remainingTurnMs);
          for (int i = 0; i < 1000; i++) {
            final dec = BotPlayer.decide(
              question: question,
              usedAnswerIds: {},
              random: rng,
              config: config,
              remainingTurnMs: remainingTurnMs,
            );
            int cumulativeDelayMs = 0;
            for (final action in dec.actions) {
              cumulativeDelayMs += action.delayMs;
              expect(
                cumulativeDelayMs,
                lessThanOrEqualTo(remainingTurnMs - marginMs),
                reason: 'Persona=$persona remainingTurnMs=$remainingTurnMs sample=$i',
              );
            }
          }
        }
      }
    });

    test('12. Sıkı tur süresinde sessizce düşürülmez, cevap verme oranı ve ortalama gecikme korunur', () {
      const samples = 2000;
      for (final persona in BotPersona.values) {
        final config = BotConfig.forPersona(persona);
        final rngUnbounded = math.Random(42 + persona.index);
        final rngBounded = math.Random(42 + persona.index);

        int unboundedResponses = 0;
        int unboundedDelaySum = 0;
        int boundedResponses = 0;
        int boundedDelaySum = 0;

        for (int i = 0; i < samples; i++) {
          final decUnbounded = BotPlayer.decide(
            question: question,
            usedAnswerIds: {},
            random: rngUnbounded,
            config: config,
          );
          if (decUnbounded.actions.isNotEmpty) {
            unboundedResponses++;
            unboundedDelaySum += decUnbounded.actions.fold(0, (s, a) => s + a.delayMs);
          }

          final decBounded = BotPlayer.decide(
            question: question,
            usedAnswerIds: {},
            random: rngBounded,
            config: config,
            remainingTurnMs: 20000,
          );
          if (decBounded.actions.isNotEmpty) {
            boundedResponses++;
            boundedDelaySum += decBounded.actions.fold(0, (s, a) => s + a.delayMs);
          }
        }

        final unboundedRate = unboundedResponses / samples;
        final boundedRate = boundedResponses / samples;
        final unboundedAvg = unboundedDelaySum / unboundedResponses;
        final boundedAvg = boundedDelaySum / boundedResponses;

        expect((boundedRate - unboundedRate).abs(), lessThan(0.05));
        expect((boundedAvg - unboundedAvg).abs() / unboundedAvg, lessThan(0.10));

        // Kalan süre 8000ms (maxAllowed = 4000ms) olduğunda bile bot sessizce düşürülmez
        final rngTight = math.Random(99 + persona.index);
        int tightResponses = 0;
        for (int i = 0; i < 500; i++) {
          final decTight = BotPlayer.decide(
            question: question,
            usedAnswerIds: {},
            random: rngTight,
            config: config,
            remainingTurnMs: 8000,
          );
          if (decTight.actions.isNotEmpty) {
            tightResponses++;
            final total = decTight.actions.fold(0, (s, a) => s + a.delayMs);
            expect(total, lessThanOrEqualTo(8000 - BotConfig.botLatestSubmitMarginMs));
          }
        }
        expect(tightResponses, greaterThan(200));
      }
    });

    test('13. Farklı tur süreleri ve +5 sn güçlendirici senaryosunda sınır doğru kaydırılır', () {
      final config = BotConfig.forPersona(BotPersona.dusunur); // max 9000ms

      // 15 sn'lik mod: kalan 10000ms -> en fazla 6000ms
      final rng15 = math.Random(77);
      for (int i = 0; i < 200; i++) {
        final dec = BotPlayer.decide(
          question: question,
          usedAnswerIds: {},
          random: rng15,
          config: config,
          remainingTurnMs: 10000,
        );
        final total = dec.actions.fold(0, (s, a) => s + a.delayMs);
        expect(total, lessThanOrEqualTo(6000));
      }

      // +5 sn güçlendirici ile 20 sn -> 25 sn (ör. kalan 10000ms -> 15000ms): en fazla 11000ms
      final rngPlus5 = math.Random(77);
      int maxSeen = 0;
      for (int i = 0; i < 500; i++) {
        final dec = BotPlayer.decide(
          question: question,
          usedAnswerIds: {},
          random: rngPlus5,
          config: config,
          remainingTurnMs: 15000,
        );
        final total = dec.actions.fold(0, (s, a) => s + a.delayMs);
        expect(total, lessThanOrEqualTo(11000));
        if (total > maxSeen) maxSeen = total;
      }
      // +5 sn uzatma sayesinde 6000ms üzerindeki gecikmeler de üretilebilir
      expect(maxSeen, greaterThan(6000));

      // Kalan süre <= marginMs (4000ms) ise bot hiç aksiyon üretmez
      final decExpired = BotPlayer.decide(
        question: question,
        usedAnswerIds: {},
        random: math.Random(1),
        config: config,
        remainingTurnMs: 4000,
      );
      expect(decExpired.actions, isEmpty);
    });
  });
}
