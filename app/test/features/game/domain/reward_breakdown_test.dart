import 'package:flutter_test/flutter_test.dart';

import 'package:app/features/game/domain/reward_breakdown.dart';
import 'package:app/features/profile/domain/economy_config.dart';

void main() {
  group('RewardBreakdown.tryParse', () {
    test('tam geçerli haritayı doğru ayrıştırır', () {
      final parsed = RewardBreakdown.tryParse({
        'base': 24,
        'firstWin': 20,
        'streak': 10,
        'comeback': 8,
        'tempoPercent': 100,
        'matchIndexToday': 3,
      });

      expect(
        parsed,
        const RewardBreakdown(
          base: 24,
          firstWin: 20,
          streak: 10,
          comeback: 8,
          tempoPercent: 100,
          matchIndexToday: 3,
        ),
      );
      expect(parsed?.total, 62);
    });

    test('null ve map olmayan değerlerde null döner', () {
      expect(RewardBreakdown.tryParse(null), isNull);
      expect(RewardBreakdown.tryParse('invalid'), isNull);
      expect(RewardBreakdown.tryParse(123), isNull);
      expect(RewardBreakdown.tryParse([1, 2, 3]), isNull);
    });

    test('eksik alan olduğunda null döner', () {
      expect(RewardBreakdown.tryParse(<String, dynamic>{}), isNull);
      expect(
        RewardBreakdown.tryParse({
          'base': 24,
          'firstWin': 20,
          'streak': 0,
          'comeback': 0,
          'tempoPercent': 100,
          // matchIndexToday eksik
        }),
        isNull,
      );
    });

    test('bozuk tipli veya negatif değerlerde null döner', () {
      expect(
        RewardBreakdown.tryParse({
          'base': 'yirmi dört',
          'firstWin': 20,
          'streak': 0,
          'comeback': 0,
          'tempoPercent': 100,
          'matchIndexToday': 1,
        }),
        isNull,
      );
      expect(
        RewardBreakdown.tryParse({
          'base': -5,
          'firstWin': 0,
          'streak': 0,
          'comeback': 0,
          'tempoPercent': 100,
          'matchIndexToday': 1,
        }),
        isNull,
      );
      expect(
        RewardBreakdown.tryParse({
          'base': 24,
          'firstWin': 0,
          'streak': 0,
          'comeback': 0,
          'tempoPercent': 0,
          'matchIndexToday': 1,
        }),
        isNull,
      );
    });

    test('streakAfter ve lossStreakAfter: var, yok ve bozuk durumlarını doğru ayrıştırır', () {
      final withStreaks = RewardBreakdown.tryParse({
        'base': 24,
        'firstWin': 20,
        'streak': 0,
        'comeback': 0,
        'tempoPercent': 100,
        'matchIndexToday': 1,
        'streakAfter': 2,
        'lossStreakAfter': 0,
      });
      expect(withStreaks?.streakAfter, 2);
      expect(withStreaks?.lossStreakAfter, 0);

      final withoutStreaks = RewardBreakdown.tryParse({
        'base': 24,
        'firstWin': 20,
        'streak': 0,
        'comeback': 0,
        'tempoPercent': 100,
        'matchIndexToday': 1,
      });
      expect(withoutStreaks, isNotNull);
      expect(withoutStreaks?.streakAfter, isNull);
      expect(withoutStreaks?.lossStreakAfter, isNull);

      final malformedStreaks = RewardBreakdown.tryParse({
        'base': 12,
        'firstWin': 0,
        'streak': 0,
        'comeback': 0,
        'tempoPercent': 100,
        'matchIndexToday': 2,
        'streakAfter': 'bozuk',
        'lossStreakAfter': -3,
      });
      expect(malformedStreaks, isNotNull);
      expect(malformedStreaks?.streakAfter, isNull);
      expect(malformedStreaks?.lossStreakAfter, isNull);
    });
  });

  group('EconomyConfig Economy v2 alanları', () {
    test('eksik alanlarda v2 varsayılanlarına düşer (20/10/15/8, 15-30-70-40)', () {
      final cfg = EconomyConfig.fromJson({
        'version': 2,
        'coins': {'win': 24, 'loss': 12, 'disconnectWin': 24},
      });
      expect(cfg.coins.firstWinBonus, 20);
      expect(cfg.coins.streak3Bonus, 10);
      expect(cfg.coins.streak5Bonus, 15);
      expect(cfg.coins.comebackBonus, 8);
      expect(cfg.coins.tempo.fullMatches, 15);
      expect(cfg.coins.tempo.reducedMatches, 30);
      expect(cfg.coins.tempo.reducedPercent, 70);
      expect(cfg.coins.tempo.floorPercent, 40);
    });

    test('tam v2 coins ve tempo alanlarını doğru ayrıştırır', () {
      final cfg = EconomyConfig.fromJson({
        'version': 2,
        'coins': {
          'win': 24,
          'loss': 12,
          'disconnectWin': 24,
          'firstWinBonus': 25,
          'streak3Bonus': 12,
          'streak5Bonus': 18,
          'comebackBonus': 9,
          'tempo': {
            'fullMatches': 10,
            'reducedMatches': 20,
            'reducedPercent': 60,
            'floorPercent': 30,
          },
        },
      });
      expect(cfg.coins.firstWinBonus, 25);
      expect(cfg.coins.streak3Bonus, 12);
      expect(cfg.coins.streak5Bonus, 18);
      expect(cfg.coins.comebackBonus, 9);
      expect(cfg.coins.tempo.fullMatches, 10);
      expect(cfg.coins.tempo.reducedMatches, 20);
      expect(cfg.coins.tempo.reducedPercent, 60);
      expect(cfg.coins.tempo.floorPercent, 30);
    });
  });
}
