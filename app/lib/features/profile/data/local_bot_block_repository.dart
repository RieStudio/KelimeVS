import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../game/domain/bot/bot_profile_generator.dart';
import '../domain/blocked_user_model.dart';

/// Bot rakiplerin engelleme bilgisini yalnızca istemci tarafında (SharedPreferences)
/// saklayan yerel depo. Sunucuya hiçbir istek göndermez.
abstract final class LocalBotBlockRepository {
  static const String storageKey = 'kelimevs_blocked_bots';

  /// Engellenmiş bot kayıtlarını yükler.
  static Future<List<BlockedUser>> loadBlockedBots([
    SharedPreferences? prefs,
  ]) async {
    try {
      final p = prefs ??
          await SharedPreferences.getInstance()
              .timeout(const Duration(milliseconds: 500));
      return loadBlockedBotsSync(p);
    } catch (_) {
      return const [];
    }
  }

  /// Senkron SharedPreferences örneğinden engellenmiş bot kayıtlarını okur.
  static List<BlockedUser> loadBlockedBotsSync(SharedPreferences prefs) {
    final raw = prefs.getStringList(storageKey);
    if (raw == null || raw.isEmpty) return const [];

    final list = <BlockedUser>[];
    for (final item in raw) {
      try {
        final decoded = jsonDecode(item);
        if (decoded is Map<String, dynamic>) {
          final name = (decoded['nickname'] as String?)?.trim() ?? '';
          final blockedAt = (decoded['blockedAt'] as num?)?.toInt() ?? 0;
          if (name.isNotEmpty) {
            list.add(
              BlockedUser(
                id: BotProfileGenerator.syntheticUid(name),
                nickname: name,
                blockedAt: blockedAt,
              ),
            );
          }
        }
      } catch (_) {
        // Bozuk kayıt varsa yoksay
      }
    }
    return list;
  }

  /// Engellenmiş bot adlarının küçük/büyük harf duyarsız listesini döner.
  static List<String> loadBlockedNamesSync(SharedPreferences prefs) {
    return loadBlockedBotsSync(prefs).map((e) => e.nickname).toList();
  }

  /// Belirtilen bot adının engelli olup olmadığını kontrol eder.
  static Future<bool> isBlocked(
    String botName, [
    SharedPreferences? prefs,
  ]) async {
    final normalized = botName.trim().toUpperCase();
    if (normalized.isEmpty) return false;
    final list = await loadBlockedBots(prefs);
    return list.any((e) => e.nickname.trim().toUpperCase() == normalized);
  }

  /// Bot adını yerel engelliler listesine ekler.
  static Future<void> block(
    String botName, {
    SharedPreferences? prefs,
    int? blockedAtMs,
  }) async {
    final clean = botName.trim();
    if (clean.isEmpty) return;

    final p = prefs ?? await SharedPreferences.getInstance();
    final current = List<BlockedUser>.from(loadBlockedBotsSync(p));
    final normalized = clean.toUpperCase();
    if (current.any((e) => e.nickname.trim().toUpperCase() == normalized)) {
      return;
    }

    current.add(
      BlockedUser(
        id: BotProfileGenerator.syntheticUid(clean),
        nickname: clean,
        blockedAt: blockedAtMs ?? DateTime.now().millisecondsSinceEpoch,
      ),
    );
    await _save(p, current);
  }

  /// Bot adını yerel engelliler listesinden kaldırır.
  static Future<bool> unblock(
    String botName, {
    SharedPreferences? prefs,
  }) async {
    final normalized = botName.trim().toUpperCase();
    if (normalized.isEmpty) return false;

    final p = prefs ?? await SharedPreferences.getInstance();
    final current = List<BlockedUser>.from(loadBlockedBotsSync(p));
    final before = current.length;
    current.removeWhere((e) => e.nickname.trim().toUpperCase() == normalized);
    if (current.length == before) return false;

    await _save(p, current);
    return true;
  }

  static Future<void> _save(
    SharedPreferences prefs,
    List<BlockedUser> items,
  ) async {
    final encoded = items
        .map(
          (e) => jsonEncode({
            'nickname': e.nickname,
            'blockedAt': e.blockedAt,
          }),
        )
        .toList();
    await prefs.setStringList(storageKey, encoded);
  }
}
