import 'dart:math' as math;

import 'package:app/core/utils/bot_frame_resolver.dart';
import 'package:app/features/game/domain/bot/bot_config.dart';
import 'package:app/features/game/domain/bot/bot_opponent_names.dart';
import 'package:app/features/game/domain/bot/bot_profile_generator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BotProfileGenerator - Determinizm ve Kimlik', () {
    test('aynı botName çağrı sırasından bağımsız olarak her zaman aynı profili üretir', () {
      final first = BotProfileGenerator.generate('M-4821');
      // Arada başka adlar üretilse bile M-4821 sonucu değişmemeli
      BotProfileGenerator.generate('M-1001');
      BotProfileGenerator.generate('M-9999');
      final second = BotProfileGenerator.generate('M-4821');

      expect(second.uid, first.uid);
      expect(second.nickname, 'M-4821');
      expect(second.isGuest, isTrue);
      expect(second.equippedFrame, BotFrameResolver.resolve('M-4821'));
      expect(second.stats, first.stats);
      expect(second.achievements, first.achievements);
      expect(
        BotProfileGenerator.personaForName('M-4821'),
        BotProfileGenerator.personaForName('M-4821'),
      );
    });

    test('farklı bot adları çoğunlukla farklı profiller üretir', () {
      final signatures = <String>{};
      for (int i = 1000; i < 1100; i++) {
        final p = BotProfileGenerator.generate('M-$i');
        signatures.add(
          '${p.stats.played}:${p.stats.won}:${p.equippedFrame}:${p.achievements.length}',
        );
      }
      expect(signatures.length, greaterThan(80));
    });

    test('sentetik UID yardımcıları doğru ayrıştırır', () {
      expect(BotProfileGenerator.isBotProfileUid('bot_local:M-4821'), isTrue);
      expect(BotProfileGenerator.isBotProfileUid('user_123'), isFalse);
      expect(BotProfileGenerator.isBotProfileUid(null), isFalse);
      expect(BotProfileGenerator.botNameFromUid('bot_local:M-4821'), 'M-4821');
      expect(BotProfileGenerator.botNameFromUid('user_123'), isNull);
    });
  });

  group('BotProfileGenerator - Tutarlılık ve Dağılım (1000 örneklem)', () {
    test('tüm örneklerde won + lost = played, winRate formülü, persona aralıkları ve başarımlar tutarlıdır', () {
      int newCount = 0;
      int midCount = 0;
      int expCount = 0;
      final personaCounts = <BotPersona, int>{
        for (final p in BotPersona.values) p: 0,
      };

      for (int i = 1000; i < 2000; i++) {
        final name = 'M-$i';
        final profile = BotProfileGenerator.generate(name);
        final stats = profile.stats;
        final persona = BotProfileGenerator.personaForName(name);
        personaCounts[persona] = personaCounts[persona]! + 1;

        expect(stats.played, inInclusiveRange(5, 400));
        expect(stats.won + stats.lost, stats.played);
        expect(
          stats.winRate,
          stats.played == 0 ? 0 : ((stats.won / stats.played) * 100).round(),
        );

        // Dağılım bantları
        if (stats.played <= 25) {
          newCount++;
        } else if (stats.played <= 120) {
          midCount++;
        } else {
          expCount++;
        }

        // Persona kazanma oranı aralığı (yuvarlama payı +-1 puan ile)
        final rawRatio = stats.won / stats.played;
        switch (persona) {
          case BotPersona.aceleci:
            expect(rawRatio, inInclusiveRange(0.32, 0.54));
          case BotPersona.dengeli:
            expect(rawRatio, inInclusiveRange(0.39, 0.64));
          case BotPersona.dusunur:
            expect(rawRatio, inInclusiveRange(0.46, 0.74));
        }

        // Başarım tutarlılığı
        final achIds = profile.achievements.map((a) => a.id).toSet();
        expect(achIds.contains('first_match'), stats.played >= 1);
        expect(achIds.contains('matches_10'), stats.played >= 10);
        expect(achIds.contains('matches_50'), stats.played >= 50);
        expect(achIds.contains('matches_100'), stats.played >= 100);

        expect(achIds.contains('first_win'), stats.won >= 1);
        expect(achIds.contains('wins_10'), stats.won >= 10);
        expect(achIds.contains('wins_50'), stats.won >= 50);
        expect(achIds.contains('wins_100'), stats.won >= 100);

        if (achIds.contains('streak_10')) {
          expect(stats.won, greaterThanOrEqualTo(10));
          expect(achIds.contains('streak_5'), isTrue);
          expect(achIds.contains('streak_3'), isTrue);
        }
        if (achIds.contains('streak_5')) {
          expect(stats.won, greaterThanOrEqualTo(5));
          expect(achIds.contains('streak_3'), isTrue);
        }
        if (achIds.contains('streak_3')) {
          expect(stats.won, greaterThanOrEqualTo(3));
        }
      }

      // 1000 örneklemde ~%35 / ~%45 / ~%20 bantlarına yakınlık
      expect(newCount, inInclusiveRange(270, 430));
      expect(midCount, inInclusiveRange(370, 530));
      expect(expCount, inInclusiveRange(130, 270));

      // Tüm personalar dengeli dağılmış olmalı
      for (final count in personaCounts.values) {
        expect(count, greaterThan(250));
      }
    });

    test('BotOpponentNames engellenen adları dışlar', () {
      final probeRng = math.Random(42);
      final blocked = <String>[
        for (int i = 0; i < 100; i++) 'M-${100000 + probeRng.nextInt(900000)}',
        'M-100000',
        'M-100001',
      ];
      final picked = BotOpponentNames.pickOpponentName(
        random: math.Random(42),
        blockedNames: blocked,
      );
      expect(picked, 'M-100002');
    });
  });
}
