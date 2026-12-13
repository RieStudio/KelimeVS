import 'dart:async';

import 'package:app/core/strings/app_strings.dart';
import 'package:app/features/auth/data/auth_repository.dart';
import 'package:app/features/game/domain/bot/bot_profile_generator.dart';
import 'package:app/features/match_request/application/match_requests_notifier.dart';
import 'package:app/features/match_request/application/match_requests_providers.dart';
import 'package:app/features/match_request/data/user_inbox_client.dart';
import 'package:app/features/online/data/auth_token_provider.dart';
import 'package:app/features/online/data/websocket_connector.dart';
import 'package:app/features/profile/application/blocked_users_notifier.dart';
import 'package:app/features/profile/application/public_profile_provider.dart';
import 'package:app/features/profile/data/blocked_users_api_client.dart';
import 'package:app/features/profile/data/local_bot_block_repository.dart';
import 'package:app/features/profile/data/public_profile_api_client.dart';
import 'package:app/features/profile/domain/blocked_user_model.dart';
import 'package:app/features/profile/domain/public_profile_model.dart';
import 'package:app/features/profile/presentation/public_profile_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SpyPublicProfileApiClient implements PublicProfileApiClient {
  int getCount = 0;
  int blockCount = 0;
  int unblockCount = 0;
  int reportCount = 0;

  @override
  Future<PublicProfile> getPublicProfile(String uid) async {
    getCount++;
    throw StateError('Should not be called for bot_local: $uid');
  }

  @override
  Future<String> blockUser(String uid) async {
    blockCount++;
    throw StateError('Should not be called for bot_local: $uid');
  }

  @override
  Future<void> unblockUser(String uid) async {
    unblockCount++;
    throw StateError('Should not be called for bot_local: $uid');
  }

  @override
  Future<String> reportUser(
    String uid,
    String reason, {
    String? details,
  }) async {
    reportCount++;
    throw StateError('Should not be called for bot_local: $uid');
  }
}

class _FakeBlockedUsersApiClient implements BlockedUsersApiClient {
  final List<BlockedUser> serverUsers;
  int unblockCalls = 0;

  _FakeBlockedUsersApiClient({this.serverUsers = const []});

  @override
  Future<List<BlockedUser>> getBlockedUsers() async => serverUsers;

  @override
  Future<bool> unblockUser(String id) async {
    unblockCalls++;
    return true;
  }

  @override
  Future<BlockUserResult> blockUser(String matchId) async =>
      const BlockUserError('unused');

  @override
  Future<ReportUserResult> reportUser({
    required String matchId,
    required String reason,
  }) async =>
      const ReportUserError('unused');
}

class _FakeUser implements User {
  @override
  final String uid;
  _FakeUser(this.uid);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthRepository implements AuthRepository {
  final User? user;
  _FakeAuthRepository(this.user);
  @override
  User? get currentUser => user;
  @override
  bool get isAuthenticated => user != null;
  @override
  Stream<User?> authStateChanges() => Stream.value(user);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SpyWebSocketConnection implements WebSocketConnection {
  final _controller = StreamController<dynamic>.broadcast();
  final List<String> sentMessages = [];

  @override
  Stream<dynamic> get stream => _controller.stream;

  @override
  int? get closeCode => null;

  @override
  String? get closeReason => null;

  @override
  void send(String data) {
    sentMessages.add(data);
  }

  @override
  Future<void> close([int? code, String? reason]) async {
    await _controller.close();
  }
}

class _FakeConnector implements WebSocketConnector {
  final WebSocketConnection conn;
  _FakeConnector(this.conn);

  @override
  Future<WebSocketConnection> connect(
    String url, {
    Map<String, dynamic>? headers,
    Duration? timeout,
  }) async =>
      conn;
}

class _FakeTokenProvider implements AuthTokenProvider {
  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async => 'tok';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Bot Profili - Ağ Güvenlik Korumaları', () {
    test('HttpPublicProfileApiClient bot_local UID için StateError fırlatır', () async {
      final client = HttpPublicProfileApiClient(
        authTokenProvider: _FakeTokenProvider(),
      );
      await expectLater(
        () => client.getPublicProfile('bot_local:M-4821'),
        throwsStateError,
      );
      await expectLater(
        () => client.blockUser('bot_local:M-4821'),
        throwsStateError,
      );
      await expectLater(
        () => client.unblockUser('bot_local:M-4821'),
        throwsStateError,
      );
      await expectLater(
        () => client.reportUser('bot_local:M-4821', 'spam'),
        throwsStateError,
      );
    });

    test('HttpBlockedUsersApiClient bot_local UID için ağa çıkmadan false döner', () async {
      final client = HttpBlockedUsersApiClient(
        authTokenProvider: _FakeTokenProvider(),
      );
      final ok = await client.unblockUser('bot_local:M-4821');
      expect(ok, isFalse);
    });

    test('MatchRequestsNotifier bot_local UID için WebSocket mesajı göndermez', () async {
      final conn = _SpyWebSocketConnection();
      final inboxClient = UserInboxClient(
        connector: _FakeConnector(conn),
        tokenProvider: _FakeTokenProvider(),
        getCurrentPresenceState: () => 'idle',
      );
      await inboxClient.connect();

      final container = ProviderContainer(
        overrides: [
          userInboxClientProvider.overrideWithValue(inboxClient),
        ],
      );
      addTearDown(container.dispose);

      container.read(matchRequestsProvider.notifier).attachClient(inboxClient);
      final sent = await container
          .read(matchRequestsProvider.notifier)
          .sendProfileRequest(toUid: 'bot_local:M-4821');

      expect(sent, isFalse);
      expect(
        conn.sentMessages.where((m) => m.contains('send_match_request')),
        isEmpty,
      );
    });
  });

  group('Bot Profili - Provider ve Yerel Engelleme', () {
    test('publicProfileProvider bot_local için HTTP çağrısı yapmadan deterministik profil döner', () async {
      final spyApi = _SpyPublicProfileApiClient();
      final container = ProviderContainer(
        overrides: [
          publicProfileApiClientProvider.overrideWithValue(spyApi),
        ],
      );
      addTearDown(container.dispose);

      final profile = await container.read(
        publicProfileProvider('bot_local:M-4821').future,
      );

      expect(spyApi.getCount, 0);
      expect(profile.nickname, 'M-4821');
      expect(profile.isGuest, isTrue);
      expect(profile.isBlocked, isFalse);
      expect(profile, BotProfileGenerator.generate('M-4821'));
    });

    test('PublicProfileService.blockUser ve unblockUser bot_local için sunucuya gitmez', () async {
      final spyApi = _SpyPublicProfileApiClient();
      final fakeBlockedApi = _FakeBlockedUsersApiClient(
        serverUsers: const [
          BlockedUser(id: 'blk_1', nickname: 'RealUser', blockedAt: 100),
        ],
      );

      final container = ProviderContainer(
        overrides: [
          publicProfileApiClientProvider.overrideWithValue(spyApi),
          blockedUsersApiClientProvider.overrideWithValue(fakeBlockedApi),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(publicProfileServiceProvider)
          .blockUser('bot_local:M-5555');

      expect(spyApi.blockCount, 0);
      expect(await LocalBotBlockRepository.isBlocked('M-5555'), isTrue);

      final blockedList = await container.read(blockedUsersProvider.future);
      expect(blockedList.any((u) => u.nickname == 'M-5555'), isTrue);
      expect(blockedList.any((u) => u.nickname == 'RealUser'), isTrue);

      final unblocked = await container
          .read(blockedUsersProvider.notifier)
          .unblock('bot_local:M-5555');
      expect(unblocked, isTrue);
      expect(fakeBlockedApi.unblockCalls, 0);
      expect(await LocalBotBlockRepository.isBlocked('M-5555'), isFalse);
    });
  });

  group('Bot Profili - Widget Etkileşimi', () {
    testWidgets('PublicProfileScreen bot_local için yerel Maç İsteği ve Engelle akışını çalıştırır', (tester) async {
      final spyApi = _SpyPublicProfileApiClient();
      final fakeBlockedApi = _FakeBlockedUsersApiClient();

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            _FakeAuthRepository(_FakeUser('my_uid')),
          ),
          publicProfileApiClientProvider.overrideWithValue(spyApi),
          blockedUsersApiClientProvider.overrideWithValue(fakeBlockedApi),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: PublicProfileScreen(uid: 'bot_local:M-4821'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('M-4821'), findsOneWidget);
      expect(find.text(AppStrings.matchRequestSendAction), findsOneWidget);

      // Maç İsteği Gönder -> İstek Bekleniyor + İptal
      await tester.ensureVisible(find.text(AppStrings.matchRequestSendAction));
      await tester.tap(find.text(AppStrings.matchRequestSendAction));
      await tester.pump();
      expect(find.text(AppStrings.matchRequestWaitingAction), findsOneWidget);
      expect(find.text(AppStrings.matchRequestCancel), findsOneWidget);

      // İptal et
      await tester.ensureVisible(find.text(AppStrings.matchRequestCancel));
      await tester.tap(find.text(AppStrings.matchRequestCancel));
      await tester.pump();
      expect(find.text(AppStrings.matchRequestSendAction), findsOneWidget);

      // Engelle -> onay diyaloğu -> Engellendi
      await tester.ensureVisible(find.text(AppStrings.blockAction));
      await tester.tap(find.text(AppStrings.blockAction));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.blockDialogTitle), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(AppStrings.blockConfirm),
        ),
      );
      await tester.pumpAndSettle();

      expect(spyApi.blockCount, 0);
      expect(find.text(AppStrings.profileBlockedBanner), findsOneWidget);
      expect(find.text(AppStrings.unblockAction), findsOneWidget);
    });
  });
}
