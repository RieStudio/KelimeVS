import '../../../../core/utils/bot_avatar_resolver.dart';
import '../../../../core/utils/bot_frame_resolver.dart';
import '../../../achievements/domain/user_achievement.dart';
import '../../../profile/domain/public_profile_model.dart';
import 'bot_config.dart';

/// Saf Dart, platformdan bağımsız (dart:math Random kullanmayan)
/// deterministik Xorshift32 sözde rastgele sayı üreteci.
class _DeterministicRng {
  int _state;

  _DeterministicRng(int seed)
      : _state = (seed & 0xFFFFFFFF) == 0 ? 0x6D2B79F5 : (seed & 0xFFFFFFFF);

  int nextUint32() {
    var x = _state;
    x = (x ^ ((x << 13) & 0xFFFFFFFF)) & 0xFFFFFFFF;
    x = (x ^ (x >>> 17)) & 0xFFFFFFFF;
    x = (x ^ ((x << 5) & 0xFFFFFFFF)) & 0xFFFFFFFF;
    _state = x;
    return x;
  }

  int nextInt(int max) => max <= 0 ? 0 : nextUint32() % max;

  double nextDouble() => nextUint32() / 4294967296.0;
}

/// Bot rakipler için gerçek oyuncu profilinden şekil olarak ayırt edilemeyen,
/// tamamen istemci tarafında ve bot adından deterministik türetilen profil üretici.
abstract final class BotProfileGenerator {
  static const String uidPrefix = 'bot_local:';

  /// Verilen UID'nin yerel bot profili için sentetik bir UID olup olmadığını döner.
  static bool isBotProfileUid(String? uid) {
    if (uid == null) return false;
    return uid.trim().startsWith(uidPrefix);
  }

  /// Bot adından sentetik profil UID'si üretir.
  static String syntheticUid(String botName) {
    return '$uidPrefix${botName.trim()}';
  }

  /// Sentetik bot UID'sinden bot adını çıkarır; geçerli değilse null döner.
  static String? botNameFromUid(String? uid) {
    if (!isBotProfileUid(uid)) return null;
    final name = uid!.trim().substring(uidPrefix.length).trim();
    return name.isEmpty ? null : name;
  }

  /// BotFrameResolver ile aynı FNV-1a 32-bit hash değerini hesaplar.
  static int hashBotName(String botName) {
    final trimmed = botName.trim();
    if (trimmed.isEmpty) return 0;
    int hash = 0x811c9dc5;
    for (final unit in trimmed.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7FFFFFFF;
    }
    return hash;
  }

  /// Bot adına sabit şekilde karşılık gelen oyun kişiliğini (persona) döner.
  static BotPersona personaForName(String botName) {
    final seed = hashBotName(botName);
    return BotPersona.values[seed % BotPersona.values.length];
  }

  /// Verilen bot adı için deterministik [PublicProfile] üretir.
  /// Aynı [botName] her zaman aynı istatistikleri, çerçeveyi ve başarımları üretir.
  static PublicProfile generate(
    String botName, {
    bool isBlocked = false,
  }) {
    final cleanName = botName.trim().isEmpty ? 'M-100000' : botName.trim();
    final seed = hashBotName(cleanName);
    final rng = _DeterministicRng(seed ^ 0x9E3779B9);

    final persona = personaForName(cleanName);
    final frame = BotFrameResolver.resolve(cleanName);
    final avatarId = BotAvatarResolver.resolve(cleanName);

    // 1. Oynanan maç sayısı dağılımı: ~%35 yeni (5-25), ~%45 orta (25-120), ~%20 deneyimli (120-400)
    final bucket = rng.nextInt(100);
    final int played;
    if (bucket < 35) {
      played = 5 + rng.nextInt(21); // 5..25
    } else if (bucket < 80) {
      played = 25 + rng.nextInt(96); // 25..120
    } else {
      played = 120 + rng.nextInt(281); // 120..400
    }

    // 2. Persona ile tutarlı kazanma oranı aralığı
    final double targetRate;
    switch (persona) {
      case BotPersona.aceleci:
        targetRate = 0.38 + rng.nextDouble() * 0.10; // %38 - %48
      case BotPersona.dengeli:
        targetRate = 0.45 + rng.nextDouble() * 0.13; // %45 - %58
      case BotPersona.dusunur:
        targetRate = 0.52 + rng.nextDouble() * 0.16; // %52 - %68
    }

    final won = (played * targetRate).round().clamp(0, played);
    final lost = played - won;
    // Sunucudaki UserProfile.getPublicProfile formülüyle birebir aynı:
    // played === 0 ? 0 : Math.round((won / played) * 100)
    final winRate = played == 0 ? 0 : ((won / played) * 100).round();

    // 3. Mantıksal olarak tutarlı başarımlar (definitions.ts eşikleriyle uyumlu)
    final achievements = _deriveAchievements(
      played: played,
      won: won,
      targetRate: targetRate,
      rng: rng,
    );

    return PublicProfile(
      uid: syntheticUid(cleanName),
      nickname: cleanName,
      equippedFrame: frame,
      avatarId: avatarId,
      stats: PublicProfileStats(
        played: played,
        won: won,
        lost: lost,
        winRate: winRate,
      ),
      isGuest: true,
      isBlocked: isBlocked,
      blockId: isBlocked ? 'local_$cleanName' : null,
      achievements: achievements,
    );
  }

  static List<UserAchievement> _deriveAchievements({
    required int played,
    required int won,
    required double targetRate,
    required _DeterministicRng rng,
  }) {
    final ids = <String>[];

    if (played >= 1) ids.add('first_match');
    if (played >= 10) ids.add('matches_10');
    if (played >= 50) ids.add('matches_50');
    if (played >= 100) ids.add('matches_100');

    if (won >= 1) ids.add('first_win');
    if (won >= 10) ids.add('wins_10');
    if (won >= 50) ids.add('wins_50');
    if (won >= 100) ids.add('wins_100');

    // Seri başarımları: won >= eşik şartını korur ve monoton tutarlıdır (streak_10 => streak_5 => streak_3)
    bool hasStreak3 = false;
    bool hasStreak5 = false;
    bool hasStreak10 = false;

    if (won >= 3) {
      final p3 = (0.15 + (won / 80.0) * 0.55 + (targetRate - 0.35) * 0.6)
          .clamp(0.10, 0.92);
      hasStreak3 = rng.nextDouble() < p3;
    }

    if (hasStreak3 && won >= 5) {
      final p5 = (0.08 + (won / 120.0) * 0.45 + (targetRate - 0.38) * 0.5)
          .clamp(0.05, 0.78);
      hasStreak5 = rng.nextDouble() < p5;
    }

    if (hasStreak5 && won >= 10) {
      final p10 = (0.02 + (won / 250.0) * 0.25 + (targetRate - 0.45) * 0.35)
          .clamp(0.02, 0.45);
      hasStreak10 = rng.nextDouble() < p10;
    }

    if (hasStreak3) ids.add('streak_3');
    if (hasStreak5) ids.add('streak_5');
    if (hasStreak10) ids.add('streak_10');

    // Deterministik geçmiş zaman damgaları
    const baseTimestampMs = 1700000000000;
    return [
      for (int i = 0; i < ids.length; i++)
        UserAchievement(
          id: ids[i],
          unlockedAt: baseTimestampMs + (i + 1) * 86400000 + rng.nextInt(43200) * 1000,
          count: 1,
        ),
    ];
  }
}
