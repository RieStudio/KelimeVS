import 'package:flutter/foundation.dart';

import '../../../core/utils/avatar_ids.dart';
import '../../../core/utils/photo_url_helper.dart';

/// Herkese açık profil ekranı ve arkadaşlık durumu için ilişki durumu.
///
/// Eski sunucudan alan hiç gelmezse (null/eksik) veya bilinmeyen bir değer
/// gelirse varsayılan olarak [FriendshipStatus.unavailable] döner; böylece
/// sunucu desteklemiyorken istemci 404 verecek "Arkadaş Ekle" aksiyonunu açmaz.
enum FriendshipStatus {
  none,
  pendingOut,
  pendingIn,
  friends,
  unavailable;

  static FriendshipStatus fromWireString(String? raw) {
    switch (raw?.trim()) {
      case 'none':
        return FriendshipStatus.none;
      case 'pending_out':
        return FriendshipStatus.pendingOut;
      case 'pending_in':
        return FriendshipStatus.pendingIn;
      case 'friends':
        return FriendshipStatus.friends;
      case 'unavailable':
      default:
        return FriendshipStatus.unavailable;
    }
  }

  String toWireString() {
    switch (this) {
      case FriendshipStatus.none:
        return 'none';
      case FriendshipStatus.pendingOut:
        return 'pending_out';
      case FriendshipStatus.pendingIn:
        return 'pending_in';
      case FriendshipStatus.friends:
        return 'friends';
      case FriendshipStatus.unavailable:
        return 'unavailable';
    }
  }
}

@immutable
class Friend {
  final String uid;
  final String nickname;
  final String avatarId;
  final String? photoUrl;
  final String frame;
  final int wins;

  const Friend({
    required this.uid,
    required this.nickname,
    this.avatarId = AvatarIds.defaultId,
    this.photoUrl,
    this.frame = 'classic',
    this.wins = 0,
  });

  factory Friend.fromJson(Map<String, dynamic> json) {
    final rawFrame = json['frame'] as String?;
    final frame = (rawFrame != null && rawFrame.trim().isNotEmpty)
        ? rawFrame.trim()
        : 'classic';
    final rawWins = (json['wins'] as num?)?.toInt() ?? 0;

    return Friend(
      uid: (json['uid'] as String?)?.trim() ?? '',
      nickname: (json['nickname'] as String?)?.trim() ?? '',
      avatarId: AvatarIds.normalize(json['avatarId'] as String?),
      photoUrl: PhotoUrlHelper.sanitize(json['photoUrl'] as String?),
      frame: frame,
      wins: rawWins < 0 ? 0 : rawWins,
    );
  }

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'nickname': nickname,
        'avatarId': avatarId,
        'photoUrl': photoUrl,
        'frame': frame,
        'wins': wins,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Friend &&
          runtimeType == other.runtimeType &&
          uid == other.uid &&
          nickname == other.nickname &&
          avatarId == other.avatarId &&
          photoUrl == other.photoUrl &&
          frame == other.frame &&
          wins == other.wins;

  @override
  int get hashCode =>
      Object.hash(uid, nickname, avatarId, photoUrl, frame, wins);
}

@immutable
class FriendRequestIn {
  final String id;
  final String fromUid;
  final String nickname;
  final String avatarId;
  final String? photoUrl;
  final String frame;
  final int createdAtMs;

  const FriendRequestIn({
    required this.id,
    required this.fromUid,
    required this.nickname,
    this.avatarId = AvatarIds.defaultId,
    this.photoUrl,
    this.frame = 'classic',
    required this.createdAtMs,
  });

  factory FriendRequestIn.fromJson(Map<String, dynamic> json) {
    final rawFrame = json['frame'] as String?;
    final frame = (rawFrame != null && rawFrame.trim().isNotEmpty)
        ? rawFrame.trim()
        : 'classic';

    return FriendRequestIn(
      id: (json['id'] as String?)?.trim() ?? '',
      fromUid: (json['fromUid'] as String?)?.trim() ?? '',
      nickname: (json['nickname'] as String?)?.trim() ?? '',
      avatarId: AvatarIds.normalize(json['avatarId'] as String?),
      photoUrl: PhotoUrlHelper.sanitize(json['photoUrl'] as String?),
      frame: frame,
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FriendRequestIn &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          fromUid == other.fromUid &&
          nickname == other.nickname &&
          avatarId == other.avatarId &&
          photoUrl == other.photoUrl &&
          frame == other.frame &&
          createdAtMs == other.createdAtMs;

  @override
  int get hashCode => Object.hash(
        id,
        fromUid,
        nickname,
        avatarId,
        photoUrl,
        frame,
        createdAtMs,
      );
}

@immutable
class FriendRequestOut {
  final String id;
  final String toUid;
  final String nickname;
  final String avatarId;
  final String? photoUrl;
  final String frame;
  final int createdAtMs;

  const FriendRequestOut({
    required this.id,
    required this.toUid,
    required this.nickname,
    this.avatarId = AvatarIds.defaultId,
    this.photoUrl,
    this.frame = 'classic',
    required this.createdAtMs,
  });

  factory FriendRequestOut.fromJson(Map<String, dynamic> json) {
    final rawFrame = json['frame'] as String?;
    final frame = (rawFrame != null && rawFrame.trim().isNotEmpty)
        ? rawFrame.trim()
        : 'classic';

    return FriendRequestOut(
      id: (json['id'] as String?)?.trim() ?? '',
      toUid: (json['toUid'] as String?)?.trim() ?? '',
      nickname: (json['nickname'] as String?)?.trim() ?? '',
      avatarId: AvatarIds.normalize(json['avatarId'] as String?),
      photoUrl: PhotoUrlHelper.sanitize(json['photoUrl'] as String?),
      frame: frame,
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FriendRequestOut &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          toUid == other.toUid &&
          nickname == other.nickname &&
          avatarId == other.avatarId &&
          photoUrl == other.photoUrl &&
          frame == other.frame &&
          createdAtMs == other.createdAtMs;

  @override
  int get hashCode =>
      Object.hash(id, toUid, nickname, avatarId, photoUrl, frame, createdAtMs);
}

@immutable
class FriendsSnapshot {
  final String friendCode;
  final List<Friend> friends;
  final List<FriendRequestIn> incoming;
  final List<FriendRequestOut> outgoing;

  const FriendsSnapshot({
    this.friendCode = '',
    this.friends = const [],
    this.incoming = const [],
    this.outgoing = const [],
  });

  factory FriendsSnapshot.fromJson(Map<String, dynamic> json) {
    final rawFriends = json['friends'] as List<dynamic>?;
    final friends = rawFriends != null
        ? rawFriends
            .whereType<Map>()
            .map((e) => Friend.fromJson(Map<String, dynamic>.from(e)))
            .where((f) => f.uid.isNotEmpty)
            .toList(growable: false)
        : const <Friend>[];

    final rawIncoming = json['incomingRequests'] as List<dynamic>?;
    final incoming = rawIncoming != null
        ? rawIncoming
            .whereType<Map>()
            .map((e) => FriendRequestIn.fromJson(Map<String, dynamic>.from(e)))
            .where((r) => r.id.isNotEmpty && r.fromUid.isNotEmpty)
            .toList(growable: false)
        : const <FriendRequestIn>[];

    final rawOutgoing = json['outgoingRequests'] as List<dynamic>?;
    final outgoing = rawOutgoing != null
        ? rawOutgoing
            .whereType<Map>()
            .map((e) => FriendRequestOut.fromJson(Map<String, dynamic>.from(e)))
            .where((r) => r.id.isNotEmpty && r.toUid.isNotEmpty)
            .toList(growable: false)
        : const <FriendRequestOut>[];

    return FriendsSnapshot(
      friendCode: (json['friendCode'] as String?)?.trim() ?? '',
      friends: friends,
      incoming: incoming,
      outgoing: outgoing,
    );
  }

  FriendsSnapshot copyWith({
    String? friendCode,
    List<Friend>? friends,
    List<FriendRequestIn>? incoming,
    List<FriendRequestOut>? outgoing,
  }) {
    return FriendsSnapshot(
      friendCode: friendCode ?? this.friendCode,
      friends: friends ?? this.friends,
      incoming: incoming ?? this.incoming,
      outgoing: outgoing ?? this.outgoing,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FriendsSnapshot &&
          runtimeType == other.runtimeType &&
          friendCode == other.friendCode &&
          listEquals(friends, other.friends) &&
          listEquals(incoming, other.incoming) &&
          listEquals(outgoing, other.outgoing);

  @override
  int get hashCode => Object.hash(
        friendCode,
        Object.hashAll(friends),
        Object.hashAll(incoming),
        Object.hashAll(outgoing),
      );
}

@immutable
class RoomInvite {
  final String inviteId;
  final String fromUid;
  final String nickname;
  final String avatarId;
  final String? photoUrl;
  final String frame;
  final String roomCode;
  final int expiresAtMs;

  const RoomInvite({
    required this.inviteId,
    required this.fromUid,
    required this.nickname,
    this.avatarId = AvatarIds.defaultId,
    this.photoUrl,
    this.frame = 'classic',
    required this.roomCode,
    required this.expiresAtMs,
  });

  factory RoomInvite.fromJson(Map<String, dynamic> json) {
    final rawFrame = json['frame'] as String?;
    final frame = (rawFrame != null && rawFrame.trim().isNotEmpty)
        ? rawFrame.trim()
        : 'classic';

    return RoomInvite(
      inviteId: (json['inviteId'] as String?)?.trim() ?? '',
      fromUid: (json['fromUid'] as String?)?.trim() ?? '',
      nickname: (json['nickname'] as String?)?.trim() ?? '',
      avatarId: AvatarIds.normalize(json['avatarId'] as String?),
      photoUrl: PhotoUrlHelper.sanitize(json['photoUrl'] as String?),
      frame: frame,
      roomCode: (json['roomCode'] as String?)?.trim().toUpperCase() ?? '',
      expiresAtMs: (json['expiresAtMs'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RoomInvite &&
          runtimeType == other.runtimeType &&
          inviteId == other.inviteId &&
          fromUid == other.fromUid &&
          nickname == other.nickname &&
          avatarId == other.avatarId &&
          photoUrl == other.photoUrl &&
          frame == other.frame &&
          roomCode == other.roomCode &&
          expiresAtMs == other.expiresAtMs;

  @override
  int get hashCode => Object.hash(
        inviteId,
        fromUid,
        nickname,
        avatarId,
        photoUrl,
        frame,
        roomCode,
        expiresAtMs,
      );
}

/// Arkadaşlık HTTP API hata kodları.
enum FriendsErrorCode {
  guestFriendsUnavailable,
  invalidFriendCode,
  friendCodeNotFound,
  friendCodeRateLimited,
  cannotAddSelf,
  friendRequestUnavailable,
  alreadyFriends,
  requestPending,
  requestCooldown,
  friendRequestRateLimited,
  outgoingRequestLimitReached,
  incomingRequestLimitReached,
  friendLimitReached,
  requestNotFound,
  serviceUnavailable,
  network,
  timeout,
  unauthorized,
  accountDeleted,
  unknown;

  static FriendsErrorCode fromServerError(String? raw) {
    switch (raw?.trim()) {
      case 'guest_friends_unavailable':
        return FriendsErrorCode.guestFriendsUnavailable;
      case 'invalid_friend_code':
        return FriendsErrorCode.invalidFriendCode;
      case 'friend_code_not_found':
        return FriendsErrorCode.friendCodeNotFound;
      case 'friend_code_rate_limited':
        return FriendsErrorCode.friendCodeRateLimited;
      case 'cannot_add_self':
        return FriendsErrorCode.cannotAddSelf;
      case 'friend_request_unavailable':
        return FriendsErrorCode.friendRequestUnavailable;
      case 'already_friends':
        return FriendsErrorCode.alreadyFriends;
      case 'request_pending':
        return FriendsErrorCode.requestPending;
      case 'request_cooldown':
        return FriendsErrorCode.requestCooldown;
      case 'friend_request_rate_limited':
        return FriendsErrorCode.friendRequestRateLimited;
      case 'outgoing_request_limit_reached':
        return FriendsErrorCode.outgoingRequestLimitReached;
      case 'incoming_request_limit_reached':
        return FriendsErrorCode.incomingRequestLimitReached;
      case 'friend_limit_reached':
        return FriendsErrorCode.friendLimitReached;
      case 'request_not_found':
        return FriendsErrorCode.requestNotFound;
      case 'service_unavailable':
        return FriendsErrorCode.serviceUnavailable;
      case 'unauthorized':
        return FriendsErrorCode.unauthorized;
      case 'account_deleted':
        return FriendsErrorCode.accountDeleted;
      default:
        return FriendsErrorCode.unknown;
    }
  }
}

@immutable
class FriendsFailure {
  final FriendsErrorCode code;
  final String message;
  final int? retryAfterSeconds;

  const FriendsFailure({
    required this.code,
    required this.message,
    this.retryAfterSeconds,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FriendsFailure &&
          runtimeType == other.runtimeType &&
          code == other.code &&
          message == other.message &&
          retryAfterSeconds == other.retryAfterSeconds;

  @override
  int get hashCode => Object.hash(code, message, retryAfterSeconds);

  @override
  String toString() =>
      'FriendsFailure(code: $code, message: $message, retryAfterSeconds: $retryAfterSeconds)';
}

/// Arkadaşlık API sonuç sarmalayıcısı.
sealed class FriendsResult<T> {
  const FriendsResult();
}

class FriendsSuccess<T> extends FriendsResult<T> {
  final T data;

  const FriendsSuccess(this.data);
}

class FriendsError<T> extends FriendsResult<T> {
  final FriendsFailure failure;

  const FriendsError(this.failure);
}

/// `POST /friends/requests` başarı sonucu: bekleyen istek veya karşılıklı otomatik kabul.
sealed class SendFriendRequestOutcome {
  const SendFriendRequestOutcome();
}

class SendFriendRequestPending extends SendFriendRequestOutcome {
  final String id;

  const SendFriendRequestPending({required this.id});
}

class SendFriendRequestAutoAccepted extends SendFriendRequestOutcome {
  final Friend friend;

  const SendFriendRequestAutoAccepted({required this.friend});
}

/// Oda daveti hata kodları (`/ws/user` + istemci yerel durumları).
enum RoomInviteErrorCode {
  notFriends,
  friendOffline,
  friendBusy,
  roomNotActive,
  inviteRateLimited,
  inviteUnavailable,
  disconnected,
  timeout,
  unknown;

  static RoomInviteErrorCode fromWireString(String? raw) {
    switch (raw?.trim()) {
      case 'not_friends':
        return RoomInviteErrorCode.notFriends;
      case 'friend_offline':
        return RoomInviteErrorCode.friendOffline;
      case 'friend_busy':
        return RoomInviteErrorCode.friendBusy;
      case 'room_not_active':
        return RoomInviteErrorCode.roomNotActive;
      case 'invite_rate_limited':
        return RoomInviteErrorCode.inviteRateLimited;
      case 'invite_unavailable':
        return RoomInviteErrorCode.inviteUnavailable;
      default:
        return RoomInviteErrorCode.unknown;
    }
  }
}

/// `sendRoomInvite` dönüş tipi.
sealed class RoomInviteResult {
  const RoomInviteResult();
}

class RoomInviteSent extends RoomInviteResult {
  final String inviteId;
  final String toUid;

  const RoomInviteSent({required this.inviteId, required this.toUid});
}

class RoomInviteFailed extends RoomInviteResult {
  final RoomInviteErrorCode code;
  final String message;

  const RoomInviteFailed({required this.code, required this.message});
}
