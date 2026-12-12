import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../match_request/data/match_request_messages.dart';
import '../../match_request/data/user_inbox_client.dart';
import '../data/friends_api_client.dart';
import '../domain/friends_models.dart';

/// `/ws/user` üzerinden gelen ephemeral oda davetlerini ve davet gönderimini yönetir.
///
/// - En fazla 5 bekleyen davet tutulur (aşılırsa en eski çıkarılır).
/// - Her davet `expiresAtMs` dolduğunda tek bir zamanlayıcıyla otomatik temizlenir.
/// - Arka plana geçildiğinde veya WS bağlantısı koptuğunda bellek içi davetler temizlenir.
class RoomInvitesNotifier extends Notifier<List<RoomInvite>> {
  static const int maxPendingInvites = 5;
  static const Duration sendTimeout = Duration(seconds: 6);

  UserInboxClient? _client;
  StreamSubscription<UserInboxServerMessage>? _messagesSub;
  StreamSubscription<bool>? _connectionSub;
  Timer? _expiryTimer;
  int Function() _clock = () => DateTime.now().millisecondsSinceEpoch;
  bool _isDisposed = false;

  final Map<String, Completer<RoomInviteResult>> _pendingSendsByToUid = {};

  @visibleForTesting
  void setClockForTesting(int Function() clock) {
    _clock = clock;
  }

  @override
  List<RoomInvite> build() {
    _isDisposed = false;
    ref.onDispose(() {
      _isDisposed = true;
      _expiryTimer?.cancel();
      _expiryTimer = null;
      _messagesSub?.cancel();
      _connectionSub?.cancel();
      _messagesSub = null;
      _connectionSub = null;
      _client = null;
      _failAllPendingSends(RoomInviteErrorCode.disconnected);
    });
    return const [];
  }

  void attachClient(UserInboxClient client) {
    if (_client == client) return;

    _messagesSub?.cancel();
    _connectionSub?.cancel();
    _client = client;

    _messagesSub = client.messages.listen(_handleServerMessage);
    _connectionSub = client.connectionStatus.listen((isConnected) {
      if (_isDisposed) return;
      if (!isConnected) {
        clear();
        _failAllPendingSends(RoomInviteErrorCode.disconnected);
      }
    });
  }

  void _handleServerMessage(UserInboxServerMessage msg) {
    if (_isDisposed) return;

    if (msg is UserInboxRoomInviteReceivedMessage) {
      handleIncomingInvite(msg.invite);
    } else if (msg is UserInboxRoomInviteSentMessage) {
      final completer = _pendingSendsByToUid.remove(msg.toUid);
      if (completer != null && !completer.isCompleted) {
        completer.complete(
          RoomInviteSent(inviteId: msg.inviteId, toUid: msg.toUid),
        );
      }
    } else if (msg is UserInboxRoomInviteErrorMessage) {
      final completer = _pendingSendsByToUid.remove(msg.toUid);
      if (completer != null && !completer.isCompleted) {
        completer.complete(
          RoomInviteFailed(
            code: msg.code,
            message: roomInviteErrorMessageForCode(msg.code),
          ),
        );
      }
    }
  }

  /// Gelen oda davetini listeye ekler (tekrar `inviteId` ve süresi dolmuş davetleri yok sayar).
  void handleIncomingInvite(RoomInvite invite) {
    if (_isDisposed) return;
    if (invite.inviteId.isEmpty ||
        invite.fromUid.isEmpty ||
        invite.roomCode.isEmpty) {
      return;
    }

    final nowMs = _clock();
    if (invite.expiresAtMs <= nowMs) return;

    final active = state
        .where((e) => e.expiresAtMs > nowMs)
        .toList(growable: true);
    if (active.any((e) => e.inviteId == invite.inviteId)) return;

    active.add(invite);
    while (active.length > maxPendingInvites) {
      active.removeAt(0);
    }

    state = List.unmodifiable(active);
    _scheduleExpiryTimer();
  }

  /// Belirli bir daveti kullanıcı kapattığında listeden kaldırır.
  void dismiss(String inviteId) {
    if (_isDisposed) return;
    final next = state.where((e) => e.inviteId != inviteId).toList();
    if (next.length != state.length) {
      state = List.unmodifiable(next);
      _scheduleExpiryTimer();
    }
  }

  /// Tüm bekleyen davetleri temizler (arka plan, WS kopması, çıkış).
  void clear() {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    if (!_isDisposed && state.isNotEmpty) {
      state = const [];
    }
  }

  /// Arkadaşa `/ws/user` üzerinden oda daveti gönderir ve 6 sn içinde yanıt bekler.
  Future<RoomInviteResult> sendRoomInvite({
    required String toUid,
    required String roomCode,
    Duration? timeout,
  }) async {
    final cleanUid = toUid.trim();
    final cleanCode = roomCode.trim().toUpperCase();
    final client = _client;

    if (client == null || !client.isConnected) {
      return RoomInviteFailed(
        code: RoomInviteErrorCode.disconnected,
        message: roomInviteErrorMessageForCode(RoomInviteErrorCode.disconnected),
      );
    }

    // Aynı toUid için önceki bekleyen istek varsa kapat
    final existing = _pendingSendsByToUid.remove(cleanUid);
    if (existing != null && !existing.isCompleted) {
      existing.complete(
        RoomInviteFailed(
          code: RoomInviteErrorCode.timeout,
          message: roomInviteErrorMessageForCode(RoomInviteErrorCode.timeout),
        ),
      );
    }

    final completer = Completer<RoomInviteResult>();
    _pendingSendsByToUid[cleanUid] = completer;

    final sent = client.send(
      UserInboxRoomInviteSendMessage(toUid: cleanUid, roomCode: cleanCode),
    );
    if (!sent) {
      _pendingSendsByToUid.remove(cleanUid);
      return RoomInviteFailed(
        code: RoomInviteErrorCode.disconnected,
        message: roomInviteErrorMessageForCode(RoomInviteErrorCode.disconnected),
      );
    }

    try {
      return await completer.future.timeout(timeout ?? sendTimeout);
    } on TimeoutException {
      if (identical(_pendingSendsByToUid[cleanUid], completer)) {
        _pendingSendsByToUid.remove(cleanUid);
      }
      return RoomInviteFailed(
        code: RoomInviteErrorCode.timeout,
        message: roomInviteErrorMessageForCode(RoomInviteErrorCode.timeout),
      );
    }
  }

  void _scheduleExpiryTimer() {
    _expiryTimer?.cancel();
    _expiryTimer = null;

    if (state.isEmpty) return;

    final nowMs = _clock();
    int earliest = state.first.expiresAtMs;
    for (final inv in state) {
      if (inv.expiresAtMs < earliest) {
        earliest = inv.expiresAtMs;
      }
    }

    final delayMs = earliest - nowMs;
    if (delayMs <= 0) {
      _pruneExpired();
      return;
    }

    _expiryTimer = Timer(Duration(milliseconds: delayMs), _pruneExpired);
  }

  void _pruneExpired() {
    if (_isDisposed) return;
    final nowMs = _clock();
    final remaining = state.where((e) => e.expiresAtMs > nowMs).toList();
    if (remaining.length != state.length) {
      state = List.unmodifiable(remaining);
    }
    _scheduleExpiryTimer();
  }

  void _failAllPendingSends(RoomInviteErrorCode code) {
    final entries = _pendingSendsByToUid.values.toList(growable: false);
    _pendingSendsByToUid.clear();
    final failure = RoomInviteFailed(
      code: code,
      message: roomInviteErrorMessageForCode(code),
    );
    for (final c in entries) {
      if (!c.isCompleted) {
        c.complete(failure);
      }
    }
  }
}

final roomInvitesProvider =
    NotifierProvider<RoomInvitesNotifier, List<RoomInvite>>(
  RoomInvitesNotifier.new,
);
