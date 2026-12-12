import 'dart:convert';
import 'dart:io';

import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/utils/avatar_ids.dart';
import 'package:app/features/friends/data/friends_api_client.dart';
import 'package:app/features/friends/domain/friends_models.dart';
import 'package:app/features/online/data/auth_token_provider.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuthTokenProvider implements AuthTokenProvider {
  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async => 'dev:u1';
}

void main() {
  group('Friends Models Parsing', () {
    test('(a) geçerli ve bozuk/eksik JSON alanlarını güvenle ayrıştırır, photoUrl doğrular', () {
      final snapshot = FriendsSnapshot.fromJson({
        'friendCode': '  KV-K7M9P2  ',
        'friends': [
          {
            'uid': 'u2',
            'nickname': 'Zeynep',
            'avatarId': 'f1',
            'photoUrl': 'https://lh3.googleusercontent.com/a/valid=s96-c',
            'frame': 'mint',
            'wins': 14,
          },
          {
            'uid': 'u3',
            'nickname': 'Ali',
            'avatarId': 'invalid_avatar',
            'photoUrl': 'https://evil.example.com/p.jpg',
            'frame': '',
            'wins': -5,
          },
          {
            // uid eksik -> atlanmalı
            'nickname': 'Bozuk',
          },
        ],
        'incomingRequests': [
          {
            'id': 'req_1',
            'fromUid': 'u4',
            'nickname': 'Ece',
            'avatarId': 'f2',
            'photoUrl': 'http://lh3.googleusercontent.com/not-https',
            'frame': 'classic',
            'createdAtMs': 1730000000000,
          },
        ],
        'outgoingRequests': [
          {
            'id': 'req_2',
            'toUid': 'u5',
            'nickname': 'Can',
            'createdAtMs': 1730000001000,
          },
        ],
      });

      expect(snapshot.friendCode, 'KV-K7M9P2');
      expect(snapshot.friends, hasLength(2));
      expect(
        snapshot.friends[0].photoUrl,
        'https://lh3.googleusercontent.com/a/valid=s96-c',
      );
      expect(snapshot.friends[0].wins, 14);

      expect(snapshot.friends[1].avatarId, AvatarIds.defaultId);
      expect(snapshot.friends[1].photoUrl, isNull);
      expect(snapshot.friends[1].frame, 'classic');
      expect(snapshot.friends[1].wins, 0);

      expect(snapshot.incoming, hasLength(1));
      expect(snapshot.incoming[0].photoUrl, isNull);
      expect(snapshot.outgoing, hasLength(1));
      expect(snapshot.outgoing[0].toUid, 'u5');
    });

    test('FriendshipStatus eksik veya bilinmeyen değerlerde unavailable döner', () {
      expect(FriendshipStatus.fromWireString(null), FriendshipStatus.unavailable);
      expect(FriendshipStatus.fromWireString(''), FriendshipStatus.unavailable);
      expect(FriendshipStatus.fromWireString('legacy_val'), FriendshipStatus.unavailable);
      expect(FriendshipStatus.fromWireString('none'), FriendshipStatus.none);
      expect(FriendshipStatus.fromWireString('pending_out'), FriendshipStatus.pendingOut);
      expect(FriendshipStatus.fromWireString('pending_in'), FriendshipStatus.pendingIn);
      expect(FriendshipStatus.fromWireString('friends'), FriendshipStatus.friends);
    });
  });

  group('Error Code Mapping & Turkish Messages', () {
    test('(b) tüm sunucu hata kodları enum ve temiz Türkçe mesajlara eşlenir', () {
      const mapping = <String, FriendsErrorCode>{
        'guest_friends_unavailable': FriendsErrorCode.guestFriendsUnavailable,
        'invalid_friend_code': FriendsErrorCode.invalidFriendCode,
        'friend_code_not_found': FriendsErrorCode.friendCodeNotFound,
        'friend_code_rate_limited': FriendsErrorCode.friendCodeRateLimited,
        'cannot_add_self': FriendsErrorCode.cannotAddSelf,
        'friend_request_unavailable': FriendsErrorCode.friendRequestUnavailable,
        'already_friends': FriendsErrorCode.alreadyFriends,
        'request_pending': FriendsErrorCode.requestPending,
        'request_cooldown': FriendsErrorCode.requestCooldown,
        'friend_request_rate_limited': FriendsErrorCode.friendRequestRateLimited,
        'outgoing_request_limit_reached': FriendsErrorCode.outgoingRequestLimitReached,
        'incoming_request_limit_reached': FriendsErrorCode.incomingRequestLimitReached,
        'friend_limit_reached': FriendsErrorCode.friendLimitReached,
        'request_not_found': FriendsErrorCode.requestNotFound,
        'service_unavailable': FriendsErrorCode.serviceUnavailable,
        'unauthorized': FriendsErrorCode.unauthorized,
        'account_deleted': FriendsErrorCode.accountDeleted,
      };

      for (final entry in mapping.entries) {
        final code = FriendsErrorCode.fromServerError(entry.key);
        expect(code, entry.value);
        final msg = friendsErrorMessageForCode(code);
        expect(msg.trim(), isNotEmpty);
        final lower = msg.toLowerCase();
        expect(lower, isNot(contains('bot')));
        expect(lower, isNot(contains('yapay zeka')));
        expect(lower, isNot(contains('alıştırma maçı')));
      }

      // Engel durumunda nötr mesaj kontrolü
      expect(
        friendsErrorMessageForCode(FriendsErrorCode.friendRequestUnavailable),
        AppStrings.friendsRequestUnavailableError,
      );
      expect(
        AppStrings.friendsRequestUnavailableError.toLowerCase(),
        isNot(contains('engel')),
      );

      for (final code in RoomInviteErrorCode.values) {
        final msg = roomInviteErrorMessageForCode(code);
        expect(msg.trim(), isNotEmpty);
      }
    });

    test('(k) eski sunucuda 404 yanıtı çökmeden serviceUnavailable olarak döner', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((req) {
        req.response.statusCode = 404;
        req.response.write('Not Found');
        req.response.close();
      });

      final client = HttpFriendsApiClient(
        authTokenProvider: _FakeAuthTokenProvider(),
        serverUrl: 'http://127.0.0.1:${server.port}',
      );

      final result = await client.getFriends();
      expect(result, isA<FriendsError<FriendsSnapshot>>());
      final err = result as FriendsError<FriendsSnapshot>;
      expect(err.failure.code, FriendsErrorCode.serviceUnavailable);
    });

    test('sendRequest hem 201 pending hem 200 accepted yanıtlarını ayrıştırır', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      var callIndex = 0;
      server.listen((req) async {
        callIndex++;
        if (callIndex == 1) {
          req.response.statusCode = 201;
          req.response.write(jsonEncode({'id': 'req_1', 'status': 'pending'}));
        } else {
          req.response.statusCode = 200;
          req.response.write(
            jsonEncode({
              'status': 'accepted',
              'friend': {
                'uid': 'u2',
                'nickname': 'Zeynep',
                'avatarId': 'f1',
                'photoUrl': null,
                'frame': 'classic',
                'wins': 8,
              },
            }),
          );
        }
        await req.response.close();
      });

      final client = HttpFriendsApiClient(
        authTokenProvider: _FakeAuthTokenProvider(),
        serverUrl: 'http://127.0.0.1:${server.port}',
      );

      final r1 = await client.sendRequest(toUid: 'u2');
      expect(r1, isA<FriendsSuccess<SendFriendRequestOutcome>>());
      expect(
        (r1 as FriendsSuccess<SendFriendRequestOutcome>).data,
        isA<SendFriendRequestPending>(),
      );

      final r2 = await client.sendRequest(friendCode: 'KV-K7M9P2');
      expect(r2, isA<FriendsSuccess<SendFriendRequestOutcome>>());
      final autoAcc = (r2 as FriendsSuccess<SendFriendRequestOutcome>).data
          as SendFriendRequestAutoAccepted;
      expect(autoAcc.friend.uid, 'u2');
      expect(autoAcc.friend.wins, 8);
    });
  });
}
