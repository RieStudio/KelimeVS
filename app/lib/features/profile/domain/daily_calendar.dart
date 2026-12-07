import 'package:flutter/foundation.dart';

@immutable
class DailyCalendarReward {
  final int coins;
  final int energy;

  const DailyCalendarReward({
    required this.coins,
    required this.energy,
  });

  static DailyCalendarReward? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final coins = _parseInt(raw['coins']);
    final energy = _parseInt(raw['energy']);
    if (coins == null || energy == null) return null;
    return DailyCalendarReward(coins: coins, energy: energy);
  }

  static int? _parseInt(dynamic val) {
    if (val is int) return val;
    if (val is num) return val.toInt();
    if (val is String) return int.tryParse(val);
    return null;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailyCalendarReward &&
          runtimeType == other.runtimeType &&
          coins == other.coins &&
          energy == other.energy;

  @override
  int get hashCode => Object.hash(coins, energy);
}

@immutable
class DailyCalendarInfo {
  final bool enabled;
  final int dayIndex;
  final bool canClaimToday;
  final bool claimedToday;
  final DailyCalendarReward todayReward;
  final List<DailyCalendarReward> rewards;
  final int? nextResetAtMs;

  const DailyCalendarInfo({
    required this.enabled,
    required this.dayIndex,
    required this.canClaimToday,
    required this.claimedToday,
    required this.todayReward,
    required this.rewards,
    this.nextResetAtMs,
  });

  /// 0-based index (0..6) of the day currently displayed as "today".
  /// When [claimedToday] is true, [dayIndex] has already advanced to the next
  /// day, so today's index is `(dayIndex + 6) % 7`.
  int get todayZeroBasedIndex {
    final normalized = ((dayIndex % 7) + 7) % 7;
    return claimedToday ? (normalized + 6) % 7 : normalized;
  }

  /// 1-based day number (1..7) shown in the header pill ("Gün N / 7").
  int get shownDayNumber => todayZeroBasedIndex + 1;

  /// Reward for tomorrow after today's claim (wraps around to day 1 after day 7).
  DailyCalendarReward? get tomorrowReward {
    if (rewards.length != 7) return null;
    final nextIdx = claimedToday
        ? ((dayIndex % 7) + 7) % 7
        : (todayZeroBasedIndex + 1) % 7;
    return rewards[nextIdx];
  }

  static DailyCalendarInfo? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final map = raw is Map<String, dynamic>
        ? raw
        : Map<String, dynamic>.from(raw);

    final rawRewards = map['rewards'];
    if (rawRewards is! List || rawRewards.length != 7) return null;

    final rewards = <DailyCalendarReward>[];
    for (final item in rawRewards) {
      final parsed = DailyCalendarReward.tryParse(item);
      if (parsed == null) return null;
      rewards.add(parsed);
    }

    final dayIndexRaw = map['dayIndex'];
    final dayIndex = dayIndexRaw is num
        ? dayIndexRaw.toInt().clamp(0, 6)
        : 0;
    final claimedToday = _parseBool(map['claimedToday']);
    final canClaimToday = _parseBool(map['canClaimToday']);
    final enabled = _parseBool(map['enabled'], defaultValue: true);

    final todayIndex = claimedToday ? (dayIndex + 6) % 7 : dayIndex;
    final todayReward = DailyCalendarReward.tryParse(map['todayReward']) ??
        rewards[todayIndex];

    final nextResetRaw = map['nextResetAtMs'];
    final nextResetAtMs = nextResetRaw is num ? nextResetRaw.toInt() : null;

    return DailyCalendarInfo(
      enabled: enabled,
      dayIndex: dayIndex,
      canClaimToday: canClaimToday,
      claimedToday: claimedToday,
      todayReward: todayReward,
      rewards: List<DailyCalendarReward>.unmodifiable(rewards),
      nextResetAtMs: nextResetAtMs,
    );
  }

  static bool _parseBool(dynamic val, {bool defaultValue = false}) {
    if (val is bool) return val;
    if (val is num) return val != 0;
    if (val is String) {
      final s = val.toLowerCase().trim();
      if (s == 'true' || s == '1') return true;
      if (s == 'false' || s == '0') return false;
    }
    return defaultValue;
  }

  DailyCalendarInfo copyWith({
    bool? enabled,
    int? dayIndex,
    bool? canClaimToday,
    bool? claimedToday,
    DailyCalendarReward? todayReward,
    List<DailyCalendarReward>? rewards,
    int? nextResetAtMs,
  }) {
    return DailyCalendarInfo(
      enabled: enabled ?? this.enabled,
      dayIndex: dayIndex ?? this.dayIndex,
      canClaimToday: canClaimToday ?? this.canClaimToday,
      claimedToday: claimedToday ?? this.claimedToday,
      todayReward: todayReward ?? this.todayReward,
      rewards: rewards ?? this.rewards,
      nextResetAtMs: nextResetAtMs ?? this.nextResetAtMs,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailyCalendarInfo &&
          runtimeType == other.runtimeType &&
          enabled == other.enabled &&
          dayIndex == other.dayIndex &&
          canClaimToday == other.canClaimToday &&
          claimedToday == other.claimedToday &&
          todayReward == other.todayReward &&
          listEquals(rewards, other.rewards) &&
          nextResetAtMs == other.nextResetAtMs;

  @override
  int get hashCode => Object.hash(
        enabled,
        dayIndex,
        canClaimToday,
        claimedToday,
        todayReward,
        Object.hashAll(rewards),
        nextResetAtMs,
      );
}
