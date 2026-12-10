import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/utils/avatar_ids.dart';
import '../domain/economy_config.dart';
import 'profile_api_client.dart';

abstract class ProfileRepository {
  Future<String?> getNickname();
  Future<void> setNickname(String nickname);
  Future<bool> hasNickname();
  Future<int> getCoins({int defaultCoins = 100});
  Future<void> setCoins(int coins);
  Future<String> getEquippedFrame({String defaultFrame = 'classic'});
  Future<void> setEquippedFrame(String frame);
  Future<String> getAvatarId({String defaultAvatarId = AvatarIds.defaultId});
  Future<void> setAvatarId(String avatarId);
  Future<bool> isNicknameSyncPending();
  Future<void> setNicknameSyncPending(bool pending);
  Future<UserStats> getStats({String? uid});
  Future<void> setStats(String uid, UserStats stats);
  Future<EconomyConfig?> getEconomyConfig() async => null;
  Future<void> setEconomyConfig(EconomyConfig config) async {}
  Future<void> clear({String? uid});
}

class LocalProfileRepository implements ProfileRepository {
  static const String keyNickname = 'user_nickname';
  static const String keyCoins = 'user_coins';
  static const String keyEquippedFrame = 'user_equipped_frame';
  static const String keyAvatarId = 'user_avatar_id';
  static const String keyNicknameSyncPending = 'user_nickname_sync_pending';
  static const String keyLastStatsUid = 'user_stats_last_uid';
  static const String keyEconomyConfig = 'economy_config_v1';

  static String keyStatsPlayed(String uid) => 'user_stats_played_$uid';
  static String keyStatsWon(String uid) => 'user_stats_won_$uid';
  static String keyStatsLost(String uid) => 'user_stats_lost_$uid';
  static String keyStatsCorrectAnswers(String uid) => 'user_stats_correct_$uid';

  final SharedPreferences? prefs;

  const LocalProfileRepository({this.prefs});

  Future<SharedPreferences> _getPrefs() async {
    return prefs ?? await SharedPreferences.getInstance();
  }

  @override
  Future<String?> getNickname() async {
    final p = await _getPrefs();
    final name = p.getString(keyNickname)?.trim();
    if (name == null || name.isEmpty) return null;
    return name;
  }

  @override
  Future<void> setNickname(String nickname) async {
    final p = await _getPrefs();
    await p.setString(keyNickname, nickname.trim());
  }

  @override
  Future<bool> hasNickname() async {
    final nick = await getNickname();
    return nick != null && nick.isNotEmpty;
  }

  @override
  Future<int> getCoins({int defaultCoins = 100}) async {
    final p = await _getPrefs();
    return p.getInt(keyCoins) ?? defaultCoins;
  }

  @override
  Future<void> setCoins(int coins) async {
    final p = await _getPrefs();
    await p.setInt(keyCoins, coins);
  }

  @override
  Future<String> getEquippedFrame({String defaultFrame = 'classic'}) async {
    final p = await _getPrefs();
    return p.getString(keyEquippedFrame) ?? defaultFrame;
  }

  @override
  Future<void> setEquippedFrame(String frame) async {
    final p = await _getPrefs();
    await p.setString(keyEquippedFrame, frame.trim());
  }

  @override
  Future<String> getAvatarId({String defaultAvatarId = AvatarIds.defaultId}) async {
    final p = await _getPrefs();
    return AvatarIds.normalize(p.getString(keyAvatarId) ?? defaultAvatarId);
  }

  @override
  Future<void> setAvatarId(String avatarId) async {
    final p = await _getPrefs();
    await p.setString(keyAvatarId, AvatarIds.normalize(avatarId));
  }

  @override
  Future<bool> isNicknameSyncPending() async {
    final p = await _getPrefs();
    return p.getBool(keyNicknameSyncPending) ?? false;
  }

  @override
  Future<void> setNicknameSyncPending(bool pending) async {
    final p = await _getPrefs();
    if (pending) {
      await p.setBool(keyNicknameSyncPending, true);
    } else {
      await p.remove(keyNicknameSyncPending);
    }
  }

  @override
  Future<UserStats> getStats({String? uid}) async {
    final p = await _getPrefs();
    final effectiveUid = uid ?? p.getString(keyLastStatsUid);
    if (effectiveUid == null || effectiveUid.isEmpty) {
      return const UserStats();
    }
    final played = p.getInt(keyStatsPlayed(effectiveUid));
    if (played == null) {
      return const UserStats();
    }
    final won = p.getInt(keyStatsWon(effectiveUid)) ?? 0;
    final lost = p.getInt(keyStatsLost(effectiveUid)) ?? 0;
    final correct = p.getInt(keyStatsCorrectAnswers(effectiveUid)) ?? 0;
    return UserStats(
      played: played,
      won: won,
      lost: lost,
      correctAnswers: correct,
    );
  }

  @override
  Future<void> setStats(String uid, UserStats stats) async {
    final p = await _getPrefs();
    await p.setString(keyLastStatsUid, uid);
    await p.setInt(keyStatsPlayed(uid), stats.played);
    await p.setInt(keyStatsWon(uid), stats.won);
    await p.setInt(keyStatsLost(uid), stats.lost);
    await p.setInt(keyStatsCorrectAnswers(uid), stats.correctAnswers);
  }

  @override
  Future<EconomyConfig?> getEconomyConfig() async {
    try {
      final p = await _getPrefs();
      final raw = p.getString(keyEconomyConfig);
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return EconomyConfig.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> setEconomyConfig(EconomyConfig config) async {
    final p = await _getPrefs();
    await p.setString(keyEconomyConfig, jsonEncode(config.toJson()));
  }

  @override
  Future<void> clear({String? uid}) async {
    final p = await _getPrefs();
    await p.remove(keyNickname);
    await p.remove(keyCoins);
    await p.remove(keyEquippedFrame);
    await p.remove(keyAvatarId);
    await p.remove(keyNicknameSyncPending);

    final targetUid = uid ?? p.getString(keyLastStatsUid);
    if (targetUid != null && targetUid.isNotEmpty) {
      await p.remove(keyStatsPlayed(targetUid));
      await p.remove(keyStatsWon(targetUid));
      await p.remove(keyStatsLost(targetUid));
      await p.remove(keyStatsCorrectAnswers(targetUid));
    }
    await p.remove(keyLastStatsUid);
  }
}
