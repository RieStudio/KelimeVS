import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_notifier.dart';
import '../../auth/data/auth_repository.dart';
import '../../match_request/data/match_request_messages.dart';
import '../../match_request/data/user_inbox_client.dart';
import '../data/friends_api_client.dart';
import '../domain/friends_models.dart';

enum FriendsStatus {
  unavailableGuest,
  loading,
  ready,
  error,
}

@immutable
class FriendsState {
  final FriendsStatus status;
  final FriendsSnapshot snapshot;
  final FriendsFailure? lastError;

  const FriendsState({
    this.status = FriendsStatus.loading,
    this.snapshot = const FriendsSnapshot(),
    this.lastError,
  });

  FriendsState copyWith({
    FriendsStatus? status,
    FriendsSnapshot? snapshot,
    FriendsFailure? lastError,
    bool clearLastError = false,
  }) {
    return FriendsState(
      status: status ?? this.status,
      snapshot: snapshot ?? this.snapshot,
      lastError: clearLastError ? null : (lastError ?? this.lastError),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FriendsState &&
          runtimeType == other.runtimeType &&
          status == other.status &&
          snapshot == other.snapshot &&
          lastError == other.lastError;

  @override
  int get hashCode => Object.hash(status, snapshot, lastError);
}

final friendsApiClientProvider = Provider<FriendsApiClient>((ref) {
  final onDeleted = ref.watch(accountDeletedHandlerProvider);
  return HttpFriendsApiClient(onAccountDeleted: onDeleted);
});

/// Arkadaşlık verisi ve aksiyonlarını yöneten Riverpod Notifier.
class FriendsNotifier extends Notifier<FriendsState> {
  static const int minRefreshIntervalMs = 5000;

  Future<void>? _inFlightLoad;
  int _lastFetchAtMs = 0;
  int Function() _clock = () => DateTime.now().millisecondsSinceEpoch;
  StreamSubscription<UserInboxServerMessage>? _inboxMessagesSub;
  StreamSubscription<bool>? _inboxConnectionSub;
  UserInboxClient? _attachedClient;
  bool _wasConnected = false;
  bool _isDisposed = false;
  StreamController<FriendRequestIn>? _liveIncomingController;

  /// Yalnızca canlı `/ws/user` `friend_request_received` olaylarında tetiklenir
  /// (ilk yükleme veya ön plan senkronizasyonunda asla tetiklenmez).
  Stream<FriendRequestIn> get liveIncomingRequests {
    _liveIncomingController ??= StreamController<FriendRequestIn>.broadcast();
    return _liveIncomingController!.stream;
  }

  @visibleForTesting
  void setClockForTesting(int Function() clock) {
    _clock = clock;
  }

  AuthUiState? _tryReadAuth() {
    try {
      final repo = ref.read(authRepositoryProvider);
      try {
        // Kısmi sahte AuthRepository kullanan eski testlerde AuthNotifier.build
        // tetiklenmeden önce NoSuchMethodError'u yakala.
        final _ = repo.isGoogleLinked;
      } on NoSuchMethodError {
        return null;
      }
    } catch (_) {
      // authRepositoryProvider başlatılamadıysa (örn. yalnızca authNotifierProvider
      // override edilen testler) doğrudan authNotifierProvider'ı dene.
    }
    try {
      return ref.read(authNotifierProvider);
    } catch (_) {
      return null;
    }
  }

  bool get _isGuest {
    final auth = _tryReadAuth();
    return auth == null || !auth.isGoogleLinked;
  }

  bool get _isAuthenticated => _tryReadAuth()?.isAuthenticated ?? false;

  @override
  FriendsState build() {
    _isDisposed = false;
    _inFlightLoad = null;
    _lastFetchAtMs = 0;

    ref.onDispose(() {
      _isDisposed = true;
      _inboxMessagesSub?.cancel();
      _inboxConnectionSub?.cancel();
      _inboxMessagesSub = null;
      _inboxConnectionSub = null;
      _attachedClient = null;
      _liveIncomingController?.close();
      _liveIncomingController = null;
    });

    final auth = _tryReadAuth();
    if (auth == null || !auth.isAuthenticated) {
      return const FriendsState(status: FriendsStatus.loading);
    }
    if (!auth.isGoogleLinked) {
      return const FriendsState(status: FriendsStatus.unavailableGuest);
    }
    return const FriendsState(status: FriendsStatus.loading);
  }

  /// `/ws/user` istemcisini bağlar: arkadaşlık olaylarını ve yeniden bağlantı senkronizasyonunu dinler.
  void attachClient(UserInboxClient client) {
    if (_attachedClient == client) return;

    _inboxMessagesSub?.cancel();
    _inboxConnectionSub?.cancel();
    _attachedClient = client;
    _wasConnected = client.isConnected;

    _inboxMessagesSub = client.messages.listen((msg) {
      if (_isDisposed) return;
      if (msg is UserInboxFriendRequestReceivedMessage) {
        handleFriendRequestReceived(msg.request);
      } else if (msg is UserInboxFriendRequestAcceptedMessage) {
        handleFriendRequestAccepted(msg.friend);
      }
    });

    _inboxConnectionSub = client.connectionStatus.listen((isConnected) {
      if (_isDisposed) return;
      final reconnected = isConnected && !_wasConnected;
      _wasConnected = isConnected;
      if (reconnected) {
        unawaited(loadFriends(silent: true));
      }
    });
  }

  /// Arkadaş listesini ve bekleyen istekleri sunucudan yükler.
  ///
  /// - Misafir hesapta ağ çağrısı yapmaz ([FriendsStatus.unavailableGuest]).
  /// - Eşzamanlı tek istek (in-flight guard) ve en az 5 sn aralık uygular.
  Future<void> loadFriends({bool force = false, bool silent = false}) {
    if (!_isAuthenticated) {
      reset();
      return Future.value();
    }
    if (_isGuest) {
      state = const FriendsState(status: FriendsStatus.unavailableGuest);
      return Future.value();
    }

    if (_inFlightLoad != null) {
      return _inFlightLoad!;
    }

    final nowMs = _clock();
    if (!force &&
        state.status == FriendsStatus.ready &&
        _lastFetchAtMs > 0 &&
        nowMs - _lastFetchAtMs < minRefreshIntervalMs) {
      return Future.value();
    }

    final future = _performLoad(silent: silent);
    _inFlightLoad = future;
    future.whenComplete(() {
      if (identical(_inFlightLoad, future)) {
        _inFlightLoad = null;
      }
    });
    return future;
  }

  Future<void> _performLoad({required bool silent}) async {
    if (!silent && state.status != FriendsStatus.ready) {
      state = state.copyWith(
        status: FriendsStatus.loading,
        clearLastError: true,
      );
    }

    final api = ref.read(friendsApiClientProvider);
    final result = await api.getFriends();
    if (_isDisposed || !_isAuthenticated) return;

    if (result is FriendsSuccess<FriendsSnapshot>) {
      _lastFetchAtMs = _clock();
      state = FriendsState(
        status: FriendsStatus.ready,
        snapshot: result.data,
      );
    } else if (result is FriendsError<FriendsSnapshot>) {
      if (result.failure.code == FriendsErrorCode.guestFriendsUnavailable) {
        state = const FriendsState(status: FriendsStatus.unavailableGuest);
        return;
      }
      if (silent && state.status == FriendsStatus.ready) {
        state = state.copyWith(lastError: result.failure);
      } else {
        state = state.copyWith(
          status: FriendsStatus.error,
          lastError: result.failure,
        );
      }
    }
  }

  /// Arkadaşlık isteği gönderir (`toUid` veya `friendCode`).
  Future<FriendsResult<SendFriendRequestOutcome>> sendRequest({
    String? toUid,
    String? friendCode,
    String? targetNickname,
  }) async {
    if (!_isAuthenticated || _isGuest) {
      final failure = FriendsFailure(
        code: FriendsErrorCode.guestFriendsUnavailable,
        message: friendsErrorMessageForCode(
          FriendsErrorCode.guestFriendsUnavailable,
        ),
      );
      return FriendsError(failure);
    }

    final cleanUid = toUid?.trim();
    if (cleanUid != null && cleanUid.isNotEmpty) {
      if (state.snapshot.friends.any((f) => f.uid == cleanUid)) {
        final failure = FriendsFailure(
          code: FriendsErrorCode.alreadyFriends,
          message: friendsErrorMessageForCode(FriendsErrorCode.alreadyFriends),
        );
        state = state.copyWith(lastError: failure);
        return FriendsError(failure);
      }
      if (state.snapshot.outgoing.any((r) => r.toUid == cleanUid)) {
        final failure = FriendsFailure(
          code: FriendsErrorCode.requestPending,
          message: friendsErrorMessageForCode(FriendsErrorCode.requestPending),
        );
        state = state.copyWith(lastError: failure);
        return FriendsError(failure);
      }
    }

    final api = ref.read(friendsApiClientProvider);
    final result = await api.sendRequest(
      toUid: cleanUid,
      friendCode: friendCode,
    );
    if (_isDisposed) return result;

    if (result is FriendsSuccess<SendFriendRequestOutcome>) {
      final outcome = result.data;
      if (outcome is SendFriendRequestPending) {
        if (cleanUid != null && cleanUid.isNotEmpty) {
          final updatedOut = [
            FriendRequestOut(
              id: outcome.id,
              toUid: cleanUid,
              nickname: targetNickname?.trim() ?? '',
              createdAtMs: _clock(),
            ),
            ...state.snapshot.outgoing.where((r) => r.id != outcome.id),
          ];
          state = state.copyWith(
            status: FriendsStatus.ready,
            snapshot: state.snapshot.copyWith(outgoing: updatedOut),
            clearLastError: true,
          );
        } else {
          state = state.copyWith(clearLastError: true);
        }
        unawaited(loadFriends(force: true, silent: true));
      } else if (outcome is SendFriendRequestAutoAccepted) {
        _applyAcceptedFriend(outcome.friend);
        unawaited(loadFriends(force: true, silent: true));
      }
    } else if (result is FriendsError<SendFriendRequestOutcome>) {
      state = state.copyWith(lastError: result.failure);
    }

    return result;
  }

  /// Gelen arkadaşlık isteğini kabul eder (iyimser güncelleme + hata geri alma).
  Future<FriendsResult<Friend>> acceptRequest(String requestId) async {
    if (_isGuest) {
      return FriendsError(
        FriendsFailure(
          code: FriendsErrorCode.guestFriendsUnavailable,
          message: friendsErrorMessageForCode(
            FriendsErrorCode.guestFriendsUnavailable,
          ),
        ),
      );
    }

    final previous = state;
    final matching = state.snapshot.incoming
        .where((r) => r.id == requestId)
        .cast<FriendRequestIn?>()
        .firstOrNull;

    if (matching != null) {
      final optimisticFriend = Friend(
        uid: matching.fromUid,
        nickname: matching.nickname,
        avatarId: matching.avatarId,
        photoUrl: matching.photoUrl,
        frame: matching.frame,
        wins: 0,
      );
      final updatedFriends = [
        optimisticFriend,
        ...state.snapshot.friends.where((f) => f.uid != matching.fromUid),
      ];
      final updatedIn = state.snapshot.incoming
          .where((r) => r.id != requestId)
          .toList(growable: false);
      state = state.copyWith(
        snapshot: state.snapshot.copyWith(
          friends: updatedFriends,
          incoming: updatedIn,
        ),
        clearLastError: true,
      );
    }

    final api = ref.read(friendsApiClientProvider);
    final result = await api.acceptRequest(requestId);
    if (_isDisposed) return result;

    if (result is FriendsSuccess<Friend>) {
      _applyAcceptedFriend(result.data, requestId: requestId);
      unawaited(loadFriends(force: true, silent: true));
    } else if (result is FriendsError<Friend>) {
      state = previous.copyWith(lastError: result.failure);
    }

    return result;
  }

  /// Gelen arkadaşlık isteğini reddeder (iyimser güncelleme + hata geri alma).
  Future<FriendsResult<void>> declineRequest(String requestId) async {
    final previous = state;
    final updatedIn = state.snapshot.incoming
        .where((r) => r.id != requestId)
        .toList(growable: false);
    state = state.copyWith(
      snapshot: state.snapshot.copyWith(incoming: updatedIn),
      clearLastError: true,
    );

    final api = ref.read(friendsApiClientProvider);
    final result = await api.declineRequest(requestId);
    if (_isDisposed) return result;

    if (result is FriendsSuccess<void>) {
      unawaited(loadFriends(force: true, silent: true));
    } else if (result is FriendsError<void>) {
      state = previous.copyWith(lastError: result.failure);
    }

    return result;
  }

  /// Giden arkadaşlık isteğini iptal eder (iyimser güncelleme + hata geri alma).
  Future<FriendsResult<void>> cancelRequest(String requestId) async {
    final previous = state;
    final updatedOut = state.snapshot.outgoing
        .where((r) => r.id != requestId)
        .toList(growable: false);
    state = state.copyWith(
      snapshot: state.snapshot.copyWith(outgoing: updatedOut),
      clearLastError: true,
    );

    final api = ref.read(friendsApiClientProvider);
    final result = await api.cancelRequest(requestId);
    if (_isDisposed) return result;

    if (result is FriendsSuccess<void>) {
      unawaited(loadFriends(force: true, silent: true));
    } else if (result is FriendsError<void>) {
      state = previous.copyWith(lastError: result.failure);
    }

    return result;
  }

  /// Arkadaşlıktan çıkarır (iyimser güncelleme + hata geri alma).
  Future<FriendsResult<void>> removeFriend(String friendUid) async {
    final previous = state;
    final updatedFriends = state.snapshot.friends
        .where((f) => f.uid != friendUid)
        .toList(growable: false);
    state = state.copyWith(
      snapshot: state.snapshot.copyWith(friends: updatedFriends),
      clearLastError: true,
    );

    final api = ref.read(friendsApiClientProvider);
    final result = await api.removeFriend(friendUid);
    if (_isDisposed) return result;

    if (result is FriendsSuccess<void>) {
      unawaited(loadFriends(force: true, silent: true));
    } else if (result is FriendsError<void>) {
      state = previous.copyWith(lastError: result.failure);
    }

    return result;
  }

  /// `/ws/user` `friend_request_received` olayını işler (id tekrarını yok sayar).
  void handleFriendRequestReceived(FriendRequestIn request) {
    if (_isDisposed || _isGuest) return;
    if (request.id.isEmpty || request.fromUid.isEmpty) return;
    if (state.snapshot.incoming.any((r) => r.id == request.id)) return;
    if (state.snapshot.friends.any((f) => f.uid == request.fromUid)) return;

    final updatedIn = [request, ...state.snapshot.incoming];
    state = state.copyWith(
      status: state.status == FriendsStatus.loading
          ? FriendsStatus.ready
          : state.status,
      snapshot: state.snapshot.copyWith(incoming: updatedIn),
    );
    if (_liveIncomingController != null && !_liveIncomingController!.isClosed) {
      _liveIncomingController!.add(request);
    }
  }

  /// `/ws/user` `friend_request_accepted` olayını işler.
  void handleFriendRequestAccepted(Friend friend) {
    if (_isDisposed || _isGuest) return;
    if (friend.uid.isEmpty) return;
    _applyAcceptedFriend(friend);
  }

  void _applyAcceptedFriend(Friend friend, {String? requestId}) {
    final existing = state.snapshot.friends
        .where((f) => f.uid == friend.uid)
        .cast<Friend?>()
        .firstOrNull;
    final merged = existing != null && friend.wins == 0 && existing.wins > 0
        ? Friend(
            uid: friend.uid,
            nickname: friend.nickname.isNotEmpty
                ? friend.nickname
                : existing.nickname,
            avatarId: friend.avatarId,
            photoUrl: friend.photoUrl,
            frame: friend.frame,
            wins: existing.wins,
          )
        : friend;

    final updatedFriends = [
      merged,
      ...state.snapshot.friends.where((f) => f.uid != friend.uid),
    ];
    final updatedOut = state.snapshot.outgoing
        .where((r) => r.toUid != friend.uid)
        .toList(growable: false);
    final updatedIn = state.snapshot.incoming
        .where((r) => r.fromUid != friend.uid && r.id != requestId)
        .toList(growable: false);

    state = state.copyWith(
      status: state.status == FriendsStatus.loading
          ? FriendsStatus.ready
          : state.status,
      snapshot: state.snapshot.copyWith(
        friends: updatedFriends,
        outgoing: updatedOut,
        incoming: updatedIn,
      ),
      clearLastError: true,
    );
  }

  /// Çıkış, hesap silme veya hesap değiştirmede tüm yerel arkadaşlık durumunu sıfırlar.
  void reset() {
    _inFlightLoad = null;
    _lastFetchAtMs = 0;
    state = const FriendsState(status: FriendsStatus.loading);
  }
}

final friendsProvider =
    NotifierProvider<FriendsNotifier, FriendsState>(FriendsNotifier.new);

final incomingRequestCountProvider = Provider<int>((ref) {
  return ref.watch(friendsProvider.select((s) => s.snapshot.incoming.length));
});

final friendsListProvider = Provider<List<Friend>>((ref) {
  return ref.watch(friendsProvider.select((s) => s.snapshot.friends));
});

final incomingRequestsProvider = Provider<List<FriendRequestIn>>((ref) {
  return ref.watch(friendsProvider.select((s) => s.snapshot.incoming));
});

final outgoingRequestsProvider = Provider<List<FriendRequestOut>>((ref) {
  return ref.watch(friendsProvider.select((s) => s.snapshot.outgoing));
});

final friendCodeProvider = Provider<String>((ref) {
  return ref.watch(friendsProvider.select((s) => s.snapshot.friendCode));
});

final isFriendProvider = Provider.family<bool, String>((ref, uid) {
  final cleanUid = uid.trim();
  if (cleanUid.isEmpty) return false;
  return ref.watch(
    friendsProvider.select(
      (s) => s.snapshot.friends.any((f) => f.uid == cleanUid),
    ),
  );
});
