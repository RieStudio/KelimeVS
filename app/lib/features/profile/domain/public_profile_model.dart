import 'package:flutter/foundation.dart';

import '../../../core/utils/avatar_ids.dart';
import '../../../core/utils/photo_url_helper.dart';
import '../../achievements/domain/user_achievement.dart';
import '../../friends/domain/friends_models.dart';

@immutable
class PublicProfileStats {
  final int played;
  final int won;
  final int lost;
  final int winRate;

  const PublicProfileStats({
    this.played = 0,
    this.won = 0,
    this.lost = 0,
    this.winRate = 0,
  });

  String get winRateDisplay {
    if (played <= 0) return '—';
    return '%$winRate';
  }

  factory PublicProfileStats.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const PublicProfileStats();
    final played = (json['played'] as num?)?.toInt() ?? 0;
    final won = (json['won'] as num?)?.toInt() ?? 0;
    final lost = (json['lost'] as num?)?.toInt() ?? 0;
    final winRate = (json['winRate'] as num?)?.toInt() ??
        (played > 0 ? ((won / played) * 100).round() : 0);
    return PublicProfileStats(
      played: played,
      won: won,
      lost: lost,
      winRate: winRate,
    );
  }

  Map<String, dynamic> toJson() => {
        'played': played,
        'won': won,
        'lost': lost,
        'winRate': winRate,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PublicProfileStats &&
          runtimeType == other.runtimeType &&
          played == other.played &&
          won == other.won &&
          lost == other.lost &&
          winRate == other.winRate;

  @override
  int get hashCode => Object.hash(played, won, lost, winRate);

  @override
  String toString() =>
      'PublicProfileStats(played: $played, won: $won, lost: $lost, winRate: $winRate)';
}

@immutable
class PublicProfile {
  final String uid;
  final String nickname;
  final String equippedFrame;
  final String avatarId;
  final String? photoUrl;
  final PublicProfileStats stats;
  final bool isGuest;
  final bool isBlocked;
  final String? blockId;
  final List<UserAchievement> achievements;
  final FriendshipStatus friendshipStatus;
  final String? requestId;

  const PublicProfile({
    required this.uid,
    required this.nickname,
    this.equippedFrame = 'classic',
    this.avatarId = AvatarIds.defaultId,
    this.photoUrl,
    this.stats = const PublicProfileStats(),
    this.isGuest = false,
    this.isBlocked = false,
    this.blockId,
    this.achievements = const [],
    this.friendshipStatus = FriendshipStatus.unavailable,
    this.requestId,
  });

  factory PublicProfile.fromJson(Map<String, dynamic> json) {
    final statsRaw = json['stats'];
    final stats = statsRaw is Map<String, dynamic>
        ? PublicProfileStats.fromJson(statsRaw)
        : const PublicProfileStats();

    final rawFrame = json['equippedFrame'] as String?;
    final frame = (rawFrame != null && rawFrame.trim().isNotEmpty)
        ? rawFrame.trim()
        : 'classic';

    final rawAchievements = json['achievements'] as List<dynamic>?;
    final achievements = rawAchievements != null
        ? rawAchievements
            .whereType<Map>()
            .map((e) => UserAchievement.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <UserAchievement>[];

    return PublicProfile(
      uid: (json['uid'] as String?)?.trim() ?? '',
      nickname: (json['nickname'] as String?)?.trim() ?? '',
      equippedFrame: frame,
      avatarId: AvatarIds.normalize(json['avatarId'] as String?),
      photoUrl: PhotoUrlHelper.sanitize(json['photoUrl'] as String?),
      stats: stats,
      isGuest: json['isGuest'] == true,
      isBlocked: json['isBlocked'] == true,
      blockId: json['blockId'] as String?,
      achievements: achievements,
      friendshipStatus: FriendshipStatus.fromWireString(
        json['friendshipStatus'] as String?,
      ),
      requestId: (json['requestId'] as String?)?.trim().isNotEmpty == true
          ? (json['requestId'] as String).trim()
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'nickname': nickname,
        'equippedFrame': equippedFrame,
        'avatarId': avatarId,
        if (photoUrl != null) 'photoUrl': photoUrl,
        'stats': stats.toJson(),
        'isGuest': isGuest,
        'isBlocked': isBlocked,
        if (blockId != null) 'blockId': blockId,
        'achievements': achievements.map((a) => a.toJson()).toList(),
        'friendshipStatus': friendshipStatus.toWireString(),
        if (requestId != null) 'requestId': requestId,
      };

  PublicProfile copyWith({
    String? uid,
    String? nickname,
    String? equippedFrame,
    String? avatarId,
    String? photoUrl,
    bool clearPhotoUrl = false,
    PublicProfileStats? stats,
    bool? isGuest,
    bool? isBlocked,
    String? blockId,
    bool clearBlockId = false,
    List<UserAchievement>? achievements,
    FriendshipStatus? friendshipStatus,
    String? requestId,
    bool clearRequestId = false,
  }) {
    return PublicProfile(
      uid: uid ?? this.uid,
      nickname: nickname ?? this.nickname,
      equippedFrame: equippedFrame ?? this.equippedFrame,
      avatarId: avatarId ?? this.avatarId,
      photoUrl: clearPhotoUrl ? null : (photoUrl ?? this.photoUrl),
      stats: stats ?? this.stats,
      isGuest: isGuest ?? this.isGuest,
      isBlocked: isBlocked ?? this.isBlocked,
      blockId: clearBlockId ? null : (blockId ?? this.blockId),
      achievements: achievements ?? this.achievements,
      friendshipStatus: friendshipStatus ?? this.friendshipStatus,
      requestId: clearRequestId ? null : (requestId ?? this.requestId),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PublicProfile &&
          runtimeType == other.runtimeType &&
          uid == other.uid &&
          nickname == other.nickname &&
          equippedFrame == other.equippedFrame &&
          avatarId == other.avatarId &&
          photoUrl == other.photoUrl &&
          stats == other.stats &&
          isGuest == other.isGuest &&
          isBlocked == other.isBlocked &&
          blockId == other.blockId &&
          listEquals(achievements, other.achievements) &&
          friendshipStatus == other.friendshipStatus &&
          requestId == other.requestId;

  @override
  int get hashCode => Object.hash(
        uid,
        nickname,
        equippedFrame,
        avatarId,
        photoUrl,
        stats,
        isGuest,
        isBlocked,
        blockId,
        Object.hashAll(achievements),
        friendshipStatus,
        requestId,
      );

  @override
  String toString() =>
      'PublicProfile(uid: $uid, nickname: $nickname, equippedFrame: $equippedFrame, avatarId: $avatarId, stats: $stats, isGuest: $isGuest, isBlocked: $isBlocked, blockId: $blockId, achievements: ${achievements.length}, friendshipStatus: $friendshipStatus, requestId: $requestId)';
}

enum PublicProfileErrorKind {
  notFound,
  deleted,
  alreadyReported,
  dailyLimit,
  blockLimit,
  cannotBlockSelf,
  cannotReportSelf,
  invalidReason,
  invalidDetails,
  invalidUid,
  unauthorized,
  networkOrTimeout,
  unknown,
}

class PublicProfileException implements Exception {
  final PublicProfileErrorKind kind;
  final String message;
  final int? statusCode;
  final Object? cause;

  const PublicProfileException({
    required this.kind,
    required this.message,
    this.statusCode,
    this.cause,
  });

  bool get isNotFound => kind == PublicProfileErrorKind.notFound;
  bool get isDeleted => kind == PublicProfileErrorKind.deleted;
  bool get isAlreadyReported => kind == PublicProfileErrorKind.alreadyReported;
  bool get isDailyLimit => kind == PublicProfileErrorKind.dailyLimit;
  bool get isBlockLimit => kind == PublicProfileErrorKind.blockLimit;
  bool get isCannotBlockSelf => kind == PublicProfileErrorKind.cannotBlockSelf;
  bool get isCannotReportSelf => kind == PublicProfileErrorKind.cannotReportSelf;
  bool get isInvalidDetails => kind == PublicProfileErrorKind.invalidDetails;
  bool get isUnauthorized => kind == PublicProfileErrorKind.unauthorized;
  bool get isNetworkOrTimeout => kind == PublicProfileErrorKind.networkOrTimeout;

  @override
  String toString() =>
      'PublicProfileException($kind, "$message", statusCode: $statusCode)';
}
