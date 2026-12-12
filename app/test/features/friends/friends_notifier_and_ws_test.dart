import 'dart:async';
import 'dart:convert';

import 'package:app/features/auth/application/auth_notifier.dart';
import 'package:app/features/friends/application/friends_notifier.dart';
import 'package:app/features/friends/application/room_invites_notifier.dart';
import 'package:app/features/friends/data/friends_api_client.dart';
import 'package:app/features/friends/domain/friends_models.dart';
import 'package:app/features/match_request/data/match_request_messages.dart';
import 'package:app/features/match_request/data/user_inbox_client.dart';
import 'package:app/features/online/data/auth_token_provider.dart';
import 'package:app/features/online/data/websocket_connector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestAuthNotifier extends AuthNotifier {
  final AuthUiState initial;
  _TestAuthNotifier(this.initial);

  @override
  AuthUiState build() => initial;

  void setAuth(AuthUiState next) {
    state = next;
  }
}

class _FakeFriendsApiClient implements FriendsApiClient {
  int getFriendsCalls = 0;
  int sendRequestCalls = 0;

  Future<FriendsResult<FriendsSnapshot>> Function()? onGetFriends;
  Future<FriendsResult<SendFriendRequestOutcome>> Function({
    String? toUid,
    String? friendCode,
  })? onSendRequest;
  Future<FriendsResult<Friend>> Function(String id)? onAcceptRequest;
  Future<FriendsResult<void>> Function(String id)? onDeclineRequest;
  Future<FriendsResult<void>> Function(String id)? onCancelRequest;
  Future<FriendsResult<void>> Function(String uid)? onRemoveFriend;

  @override
  Future<FriendsResult<FriendsSnapshot>> getFriends() async {
    getFriendsCalls++;
    if (onGetFriends != null) return onGetFriends!();
    return const FriendsSuccess(FriendsSnapshot(friendCode: 'KV-K7M9P2'));
  }

  @override
  Future<FriendsResult<SendFriendRequestOutcome>> sendRequest({
    String? toUid,
    String? friendCode,
  }) async {
    sendRequestCalls++;
    if (onSendRequest != null) {
      return onSendRequest!(toUid: toUid, friendCode: friendCode);
    }
    return const FriendsSuccess(SendFriendRequestPending(id: 'req_1'));
  }

  @override
  Future<FriendsResult<Friend>> acceptRequest(String requestId) async {
    if (onAcceptRequest != null) return onAcceptRequest!(requestId);
    return const FriendsSuccess(Friend(uid: 'u2', nickname: 'Zeynep', wins: 5));
  }

  @override
  Future<FriendsResult<void>> declineRequest(String requestId) async {
    if (onDeclineRequest != null) return onDeclineRequest!(requestId);
    return const FriendsSuccess(null);
  }

  @override
  Future<FriendsResult<void>> cancelRequest(String requestId) async {
    if (onCancelRequest != null) return onCancelRequest!(requestId);
    return const FriendsSuccess(null);
  }

  @override
  Future<FriendsResult<void>> removeFriend(String friendUid) async {
    if (onRemoveFriend != null) return onRemoveFriend!(friendUid);
    return const FriendsSuccess(null);
  }
}

class _FakeWsConnection implements WebSocketConnection {
  final StreamController<dynamic> incoming = StreamController<dynamic>.broadcast();
  final List<String> sent = [];
  bool closed = false;
  int? _closeCode;
  String? _closeReason;

  @override
  Stream<dynamic> get stream => incoming.stream;

  @override
  int? get closeCode => _closeCode;

  @override
  String? get closeReason => _closeReason;

  @override
  void send(String data) {
    sent.add(data);
  }

  @override
  Future<void> close([int? code, String? reason]) async {
    closed = true;
    _closeCode = code;
    _closeReason = reason;
    await incoming.close();
  }
}

class _FakeWsConnector implements WebSocketConnector {
  final _FakeWsConnection conn;
  _FakeWsConnector(this.conn);

  @override
  Future<WebSocketConnection> connect(
    String url, {
    Map<String, dynamic>? headers,
    Duration? timeout,
  }) async {
    return conn;
  }
}

class _FakeTokenProvider implements AuthTokenProvider {
  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async => 'dev:u1';
}

void main() {
  ProviderContainer makeContainer({
    required _FakeFriendsApiClient api,
    AuthUiState auth = const AuthUiState(
      isAuthenticated: true,
      isGoogleLinked: true,
    ),
  }) {
    final container = ProviderContainer(
      overrides: [
        authNotifierProvider.overrideWith(() => _TestAuthNotifier(auth)),
        friendsApiClientProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  group('FriendsNotifier Tests', () {
    test('(c) misafir hesapta ağ çağrısı yapılmaz ve durum unavailableGuest olur', () async {
      final api = _FakeFriendsApiClient();
      final container = makeContainer(
        api: api,
        auth: const AuthUiState(isAuthenticated: true, isGoogleLinked: false),
      );

      final notifier = container.read(friendsProvider.notifier);
      await notifier.loadFriends(force: true);

      expect(api.getFriendsCalls, 0);
      expect(container.read(friendsProvider).status, FriendsStatus.unavailableGuest);

      final sendRes = await notifier.sendRequest(toUid: 'u2');
      expect(api.sendRequestCalls, 0);
      expect(sendRes, isA<FriendsError<SendFriendRequestOutcome>>());
      expect(
        (sendRes as FriendsError<SendFriendRequestOutcome>).failure.code,
        FriendsErrorCode.guestFriendsUnavailable,
      );
    });

    test('(d) in-flight guard ve 5 sn yenileme aralığı çalışır', () async {
      final api = _FakeFriendsApiClient();
      final completer = Completer<FriendsResult<FriendsSnapshot>>();
      api.onGetFriends = () => completer.future;

      final container = makeContainer(api: api);
      final notifier = container.read(friendsProvider.notifier);
      var nowMs = 10000;
      notifier.setClockForTesting(() => nowMs);

      final f1 = notifier.loadFriends();
      final f2 = notifier.loadFriends();
      expect(api.getFriendsCalls, 1);

      completer.complete(
        const FriendsSuccess(FriendsSnapshot(friendCode: 'KV-K7M9P2')),
      );
      await Future.wait([f1, f2]);

      // 3 sn sonra -> 5 sn dolmadığı için yeni ağ çağrısı yok
      api.onGetFriends = () async =>
          const FriendsSuccess(FriendsSnapshot(friendCode: 'KV-K7M9P2'));
      nowMs += 3000;
      await notifier.loadFriends();
      expect(api.getFriendsCalls, 1);

      // 5 sn dolunca -> yeni ağ çağrısı yapılır
      nowMs += 2500;
      await notifier.loadFriends();
      expect(api.getFriendsCalls, 2);
    });

    test('(e) sendRequest pending, otomatik kabul ve yerel çift istek engeli', () async {
      final api = _FakeFriendsApiClient();
      api.onGetFriends = () async => const FriendsSuccess(
            FriendsSnapshot(
              friendCode: 'KV-K7M9P2',
              friends: [Friend(uid: 'u_friend', nickname: 'Dost')],
            ),
          );

      final container = makeContainer(api: api);
      final notifier = container.read(friendsProvider.notifier);
      await notifier.loadFriends(force: true);

      // Zaten arkadaş -> ağa gitmeden alreadyFriends
      final alreadyRes = await notifier.sendRequest(toUid: 'u_friend');
      expect(api.sendRequestCalls, 0);
      expect(
        (alreadyRes as FriendsError<SendFriendRequestOutcome>).failure.code,
        FriendsErrorCode.alreadyFriends,
      );

      // Yeni pending istek
      api.onSendRequest = ({toUid, friendCode}) async =>
          const FriendsSuccess(SendFriendRequestPending(id: 'req_10'));
      final pendRes = await notifier.sendRequest(
        toUid: 'u_new',
        targetNickname: 'Yeni',
      );
      expect(pendRes, isA<FriendsSuccess<SendFriendRequestOutcome>>());
      expect(container.read(outgoingRequestsProvider).any((r) => r.toUid == 'u_new'), true);

      // Aynı kişiye ikinci istek -> ağa gitmeden requestPending
      final callsBefore = api.sendRequestCalls;
      final dupRes = await notifier.sendRequest(toUid: 'u_new');
      expect(api.sendRequestCalls, callsBefore);
      expect(
        (dupRes as FriendsError<SendFriendRequestOutcome>).failure.code,
        FriendsErrorCode.requestPending,
      );

      // Otomatik kabul -> arkadaş listesine eklenir
      api.onSendRequest = ({toUid, friendCode}) async => const FriendsSuccess(
            SendFriendRequestAutoAccepted(
              friend: Friend(uid: 'u_auto', nickname: 'OtoKabul', wins: 9),
            ),
          );
      final autoRes = await notifier.sendRequest(toUid: 'u_auto');
      expect(autoRes, isA<FriendsSuccess<SendFriendRequestOutcome>>());
      expect(container.read(isFriendProvider('u_auto')), true);
    });

    test('(f) accept/decline/cancel/remove iyimser güncelleme ve hata durumunda geri alma', () async {
      final api = _FakeFriendsApiClient();
      final initialSnap = const FriendsSnapshot(
        friendCode: 'KV-K7M9P2',
        friends: [Friend(uid: 'u_f1', nickname: 'Ark1', wins: 2)],
        incoming: [
          FriendRequestIn(
            id: 'in_1',
            fromUid: 'u_in1',
            nickname: 'Gelen1',
            createdAtMs: 1000,
          ),
          FriendRequestIn(
            id: 'in_2',
            fromUid: 'u_in2',
            nickname: 'Gelen2',
            createdAtMs: 1001,
          ),
        ],
        outgoing: [
          FriendRequestOut(
            id: 'out_1',
            toUid: 'u_out1',
            nickname: 'Giden1',
            createdAtMs: 1002,
          ),
        ],
      );
      api.onGetFriends = () async => FriendsSuccess(initialSnap);

      final container = makeContainer(api: api);
      final notifier = container.read(friendsProvider.notifier);
      await notifier.loadFriends(force: true);

      // Accept hatası -> geri alma
      api.onAcceptRequest = (_) async => FriendsError(
            FriendsFailure(
              code: FriendsErrorCode.serviceUnavailable,
              message: friendsErrorMessageForCode(FriendsErrorCode.serviceUnavailable),
            ),
          );
      await notifier.acceptRequest('in_1');
      expect(container.read(incomingRequestsProvider).any((r) => r.id == 'in_1'), true);
      expect(container.read(isFriendProvider('u_in1')), false);

      // Decline hatası -> geri alma
      api.onDeclineRequest = (_) async => FriendsError(
            FriendsFailure(
              code: FriendsErrorCode.network,
              message: friendsErrorMessageForCode(FriendsErrorCode.network),
            ),
          );
      await notifier.declineRequest('in_2');
      expect(container.read(incomingRequestsProvider).any((r) => r.id == 'in_2'), true);

      // Cancel hatası -> geri alma
      api.onCancelRequest = (_) async => FriendsError(
            FriendsFailure(
              code: FriendsErrorCode.network,
              message: friendsErrorMessageForCode(FriendsErrorCode.network),
            ),
          );
      await notifier.cancelRequest('out_1');
      expect(container.read(outgoingRequestsProvider).any((r) => r.id == 'out_1'), true);

      // Remove hatası -> geri alma
      api.onRemoveFriend = (_) async => FriendsError(
            FriendsFailure(
              code: FriendsErrorCode.network,
              message: friendsErrorMessageForCode(FriendsErrorCode.network),
            ),
          );
      await notifier.removeFriend('u_f1');
      expect(container.read(isFriendProvider('u_f1')), true);
    });

    test('(g) çıkışta / reset çağrısında state tamamen temizlenir', () async {
      final api = _FakeFriendsApiClient();
      api.onGetFriends = () async => const FriendsSuccess(
            FriendsSnapshot(
              friendCode: 'KV-K7M9P2',
              friends: [Friend(uid: 'u2', nickname: 'Zeynep')],
            ),
          );
      final container = makeContainer(api: api);
      final notifier = container.read(friendsProvider.notifier);
      await notifier.loadFriends(force: true);
      expect(container.read(friendsListProvider), hasLength(1));

      notifier.reset();
      expect(container.read(friendsListProvider), isEmpty);
      expect(container.read(friendCodeProvider), '');
    });

    test('(h) WS friend_request_received/accepted olayları (tekrar id yok sayma ve rozet sayacı)', () async {
      final api = _FakeFriendsApiClient();
      final container = makeContainer(api: api);
      final notifier = container.read(friendsProvider.notifier);

      final conn = _FakeWsConnection();
      final inbox = UserInboxClient(
        connector: _FakeWsConnector(conn),
        tokenProvider: _FakeTokenProvider(),
        getCurrentPresenceState: () => 'idle',
      );
      addTearDown(inbox.dispose);

      notifier.attachClient(inbox);
      await inbox.connect();

      final incomingJson = jsonEncode({
        't': 'friend_request_received',
        'id': 'req_ws_1',
        'fromUid': 'u9',
        'nickname': 'Selin',
        'avatarId': 'f1',
        'photoUrl': null,
        'frame': 'classic',
        'createdAtMs': 1730000000000,
      });

      conn.incoming.add(incomingJson);
      conn.incoming.add(incomingJson); // Tekrar id yok sayılmalı
      await Future<void>.delayed(Duration.zero);

      expect(container.read(incomingRequestCountProvider), 1);

      conn.incoming.add(
        jsonEncode({
          't': 'friend_request_accepted',
          'uid': 'u9',
          'nickname': 'Selin',
          'avatarId': 'f1',
          'photoUrl': null,
          'frame': 'classic',
        }),
      );
      await Future<void>.delayed(Duration.zero);

      expect(container.read(incomingRequestCountProvider), 0);
      expect(container.read(isFriendProvider('u9')), true);
    });
  });

  group('RoomInvitesNotifier Tests', () {
    test('(i) room_invite_received: liste, tekrar id, 5 üst sınır, süre dolumu ve dismiss', () async {
      final api = _FakeFriendsApiClient();
      final container = makeContainer(api: api);
      final invitesNotifier = container.read(roomInvitesProvider.notifier);

      var nowMs = 100000;
      invitesNotifier.setClockForTesting(() => nowMs);

      for (var i = 1; i <= 6; i++) {
        invitesNotifier.handleIncomingInvite(
          RoomInvite(
            inviteId: 'inv_$i',
            fromUid: 'u$i',
            nickname: 'Ark$i',
            roomCode: 'K7M9P2',
            expiresAtMs: nowMs + 10000 * i,
          ),
        );
      }

      // En fazla 5 tutulur (inv_1 çıkarılmış olmalı)
      final list = container.read(roomInvitesProvider);
      expect(list, hasLength(5));
      expect(list.first.inviteId, 'inv_2');

      // Aynı inviteId tekrarını yok say
      invitesNotifier.handleIncomingInvite(
        RoomInvite(
          inviteId: 'inv_2',
          fromUid: 'u2',
          nickname: 'Ark2',
          roomCode: 'K7M9P2',
          expiresAtMs: nowMs + 20000,
        ),
      );
      expect(container.read(roomInvitesProvider), hasLength(5));

      // dismiss
      invitesNotifier.dismiss('inv_3');
      expect(container.read(roomInvitesProvider).any((e) => e.inviteId == 'inv_3'), false);

      // Süre dolumu testi (gerçek kısa timer ile)
      invitesNotifier.clear();
      final realNow = DateTime.now().millisecondsSinceEpoch;
      invitesNotifier.setClockForTesting(() => DateTime.now().millisecondsSinceEpoch);
      invitesNotifier.handleIncomingInvite(
        RoomInvite(
          inviteId: 'inv_short',
          fromUid: 'u9',
          nickname: 'Hizli',
          roomCode: 'K7M9P2',
          expiresAtMs: realNow + 60,
        ),
      );
      expect(container.read(roomInvitesProvider), hasLength(1));
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(container.read(roomInvitesProvider), isEmpty);
    });

    test('(j) sendRoomInvite başarı, sunucu hatası ve WS bağlı değilken disconnected döner', () async {
      final api = _FakeFriendsApiClient();
      final container = makeContainer(api: api);
      final invitesNotifier = container.read(roomInvitesProvider.notifier);

      // WS bağlı değil -> hemen disconnected
      final disRes = await invitesNotifier.sendRoomInvite(
        toUid: 'u2',
        roomCode: 'K7M9P2',
      );
      expect(disRes, isA<RoomInviteFailed>());
      expect((disRes as RoomInviteFailed).code, RoomInviteErrorCode.disconnected);

      // WS bağla
      final conn = _FakeWsConnection();
      final inbox = UserInboxClient(
        connector: _FakeWsConnector(conn),
        tokenProvider: _FakeTokenProvider(),
        getCurrentPresenceState: () => 'idle',
      );
      addTearDown(inbox.dispose);
      invitesNotifier.attachClient(inbox);
      await inbox.connect();

      // Başarı senaryosu
      final sendFut = invitesNotifier.sendRoomInvite(
        toUid: 'u2',
        roomCode: 'K7M9P2',
      );
      await Future<void>.delayed(Duration.zero);
      conn.incoming.add(
        jsonEncode({'t': 'room_invite_sent', 'inviteId': 'inv_ok', 'toUid': 'u2'}),
      );
      final okRes = await sendFut;
      expect(okRes, isA<RoomInviteSent>());
      expect((okRes as RoomInviteSent).inviteId, 'inv_ok');

      // Hata senaryosu
      final errFut = invitesNotifier.sendRoomInvite(
        toUid: 'u3',
        roomCode: 'K7M9P2',
      );
      await Future<void>.delayed(Duration.zero);
      conn.incoming.add(
        jsonEncode({'t': 'room_invite_error', 'toUid': 'u3', 'code': 'friend_busy'}),
      );
      final errRes = await errFut;
      expect(errRes, isA<RoomInviteFailed>());
      expect((errRes as RoomInviteFailed).code, RoomInviteErrorCode.friendBusy);

      // Zaman aşımı senaryosu
      final timeoutRes = await invitesNotifier.sendRoomInvite(
        toUid: 'u_timeout',
        roomCode: 'K7M9P2',
        timeout: const Duration(milliseconds: 30),
      );
      expect(timeoutRes, isA<RoomInviteFailed>());
      expect((timeoutRes as RoomInviteFailed).code, RoomInviteErrorCode.timeout);

      // Parse doğrulama
      final parsed = parseUserInboxServerMessage(
        jsonEncode({
          't': 'room_invite_received',
          'inviteId': 'inv_99',
          'fromUid': 'u2',
          'nickname': 'Zeynep',
          'avatarId': 'f1',
          'photoUrl': null,
          'frame': 'classic',
          'roomCode': 'K7M9P2',
          'expiresAtMs': 9999999999999,
        }),
      );
      expect(parsed, isA<UserInboxRoomInviteReceivedMessage>());
    });
  });
}
