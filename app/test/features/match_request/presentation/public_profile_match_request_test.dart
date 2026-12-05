import 'dart:math' as math;

import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/widgets/primary_button.dart';
import 'package:app/core/widgets/secondary_button.dart';
import 'package:app/features/auth/data/auth_repository.dart';
import 'package:app/features/friend_match/presentation/friend_reveal_screen.dart';
import 'package:app/features/game/application/bot_rematch_controller.dart';
import 'package:app/features/match_request/application/match_requests_notifier.dart';
import 'package:app/features/match_request/application/match_requests_providers.dart';
import 'package:app/features/match_request/data/user_inbox_client.dart';
import 'package:app/features/match_request/domain/match_request_models.dart';
import 'package:app/features/match_request/domain/match_request_reducer.dart';
import 'package:app/features/match_request/presentation/global_match_request_overlay.dart';
import 'package:app/features/online/data/auth_token_provider.dart';
import 'package:app/features/online/data/websocket_connector.dart';
import 'package:app/features/profile/application/public_profile_provider.dart';
import 'package:app/features/profile/data/public_profile_api_client.dart';
import 'package:app/features/profile/domain/public_profile_model.dart';
import 'package:app/features/profile/presentation/public_profile_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _StubRandom implements math.Random {
  final double _doubleValue;
  final int _intValue;

  _StubRandom({required double doubleValue, int intValue = 0})
      : _doubleValue = doubleValue,
        _intValue = intValue;

  @override
  bool nextBool() => _doubleValue < 0.5;

  @override
  double nextDouble() => _doubleValue;

  @override
  int nextInt(int max) => _intValue % max;
}

class FakeUser implements User {
  @override
  final String uid;
  FakeUser(this.uid);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeAuthRepository implements AuthRepository {
  final User? user;
  FakeAuthRepository([this.user]);

  @override
  User? get currentUser => user;

  @override
  bool get isAuthenticated => user != null;

  @override
  Stream<User?> authStateChanges() => Stream.value(user);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakePublicProfileApiClient implements PublicProfileApiClient {
  final PublicProfile? profileToReturn;
  FakePublicProfileApiClient({this.profileToReturn});

  @override
  Future<PublicProfile> getPublicProfile(String uid) async {
    return profileToReturn ??
        PublicProfile(
          uid: uid,
          nickname: 'Alice',
          equippedFrame: 'classic',
          stats: const PublicProfileStats(
            played: 10,
            won: 7,
            lost: 3,
            winRate: 70,
          ),
        );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('PublicProfileScreen Match Request Action Tests', () {
    late FakeWebSocketConnection fakeConnection;
    late FakeWebSocketConnector fakeConnector;
    late FakeAuthTokenProvider fakeTokenProvider;

    setUp(() {
      fakeConnection = FakeWebSocketConnection();
      fakeConnector = FakeWebSocketConnector(connectionToReturn: fakeConnection);
      fakeTokenProvider = FakeAuthTokenProvider(token: 'valid_token');
    });

    Widget createTestWidget({
      required ProviderContainer container,
      required String targetUid,
    }) {
      return UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          navigatorKey: rootNavigatorKey,
          builder: (context, child) =>
              GlobalMatchRequestOverlay(child: child ?? const SizedBox.shrink()),
          home: PublicProfileScreen(uid: targetUid),
        ),
      );
    }

    testWidgets('başkasının profilinde "Maç İsteği Gönder" butonu görünür ve basılınca istek gönderir',
        (tester) async {
      final client = UserInboxClient(
        connector: fakeConnector,
        tokenProvider: fakeTokenProvider,
        pingInterval: const Duration(minutes: 5),
        getCurrentPresenceState: () => 'idle',
      );

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuthRepository(FakeUser('my_uid'))),
          publicProfileApiClientProvider.overrideWithValue(FakePublicProfileApiClient()),
          userInboxClientProvider.overrideWithValue(client),
        ],
      );

      try {
        await client.connect();
        container.read(matchRequestsProvider.notifier).attachClient(client);

        await tester.pumpWidget(
          createTestWidget(container: container, targetUid: 'u_target_alice'),
        );
        await tester.pumpAndSettle();

        expect(find.text(AppStrings.matchRequestSendAction), findsOneWidget);
        expect(find.text(AppStrings.blockAction), findsOneWidget);

        // Butona dokun
        await tester.tap(find.text(AppStrings.matchRequestSendAction));
        await tester.pump();

        // Sokete istek gönderilmiş olmalı
        expect(fakeConnection.sentMessages, contains(
          '{"t":"send_match_request","origin":"profile","toUid":"u_target_alice"}',
        ));
      } finally {
        await client.close();
        container.dispose();
      }
    });

    testWidgets('bu kişiye giden istek beklerken "İstek Bekleniyor" (disabled) ve "İptal" görünür',
        (tester) async {
      final client = UserInboxClient(
        connector: fakeConnector,
        tokenProvider: fakeTokenProvider,
        pingInterval: const Duration(minutes: 5),
        getCurrentPresenceState: () => 'idle',
      );

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuthRepository(FakeUser('my_uid'))),
          publicProfileApiClientProvider.overrideWithValue(FakePublicProfileApiClient()),
          userInboxClientProvider.overrideWithValue(client),
        ],
      );

      try {
        await client.connect();
        container.read(matchRequestsProvider.notifier).attachClient(client);

        // Bu kişiye bekleyen giden istek ver
        container.read(matchRequestsProvider.notifier).state =
            MatchRequestsState(
          connectionState: UserInboxConnectionState.connected,
          outgoing: OutgoingMatchRequest(
            id: 'out_req_alice',
            toUid: 'u_target_alice',
            toNickname: 'Alice',
            type: MatchRequestType.friendly,
            origin: MatchRequestOrigin.profile,
            expiresAtMs: DateTime.now().millisecondsSinceEpoch + 45000,
          ),
        );

        await tester.pumpWidget(
          createTestWidget(container: container, targetUid: 'u_target_alice'),
        );
        await tester.pumpAndSettle();

        expect(find.text(AppStrings.matchRequestWaitingAction), findsOneWidget);
        expect(find.text(AppStrings.matchRequestCancel), findsOneWidget);

        final cancelButton = tester.widget<SecondaryButton>(
          find.widgetWithText(SecondaryButton, AppStrings.matchRequestCancel),
        );
        expect(cancelButton.textColor, AppColors.dangerText);
        expect(cancelButton.borderColor, AppColors.danger);
        expect(cancelButton.backgroundColor, AppColors.card);

        // İptal butonuna basıldığında sokete iptal mesajı gitmeli
        await tester.tap(find.text(AppStrings.matchRequestCancel));
        await tester.pump();

        expect(fakeConnection.sentMessages, contains(
          '{"t":"cancel_match_request","id":"out_req_alice"}',
        ));
      } finally {
        await client.close();
        container.dispose();
      }
    });

    testWidgets('başka birine giden istek varken butona dokunulursa uyarı mesajı verilir',
        (tester) async {
      final client = UserInboxClient(
        connector: fakeConnector,
        tokenProvider: fakeTokenProvider,
        pingInterval: const Duration(minutes: 5),
        getCurrentPresenceState: () => 'idle',
      );

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuthRepository(FakeUser('my_uid'))),
          publicProfileApiClientProvider.overrideWithValue(FakePublicProfileApiClient()),
          userInboxClientProvider.overrideWithValue(client),
        ],
      );

      try {
        await client.connect();
        container.read(matchRequestsProvider.notifier).attachClient(client);

        // Başka birine bekleyen istek ver
        container.read(matchRequestsProvider.notifier).state =
            MatchRequestsState(
          connectionState: UserInboxConnectionState.connected,
          outgoing: OutgoingMatchRequest(
            id: 'out_req_bob',
            toUid: 'u_target_bob',
            toNickname: 'Bob',
            type: MatchRequestType.friendly,
            origin: MatchRequestOrigin.profile,
            expiresAtMs: DateTime.now().millisecondsSinceEpoch + 45000,
          ),
        );

        await tester.pumpWidget(
          createTestWidget(container: container, targetUid: 'u_target_alice'),
        );
        await tester.pumpAndSettle();

        expect(find.text(AppStrings.matchRequestSendAction), findsOneWidget);

        await tester.tap(find.text(AppStrings.matchRequestSendAction));
        await tester.pump();

        // SnackBar uyarısı çıkmalı
        expect(find.text(AppStrings.matchRequestAlreadyPendingToast), findsOneWidget);
      } finally {
        await client.close();
        container.dispose();
      }
    });

    testWidgets('soket bağlantısı kopukken butona dokunulursa "Bağlantı kuruluyor" tostu verilir',
        (tester) async {
      final client = UserInboxClient(
        connector: fakeConnector,
        tokenProvider: fakeTokenProvider,
        pingInterval: const Duration(minutes: 5),
        getCurrentPresenceState: () => 'idle',
      );

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuthRepository(FakeUser('my_uid'))),
          publicProfileApiClientProvider.overrideWithValue(FakePublicProfileApiClient()),
          userInboxClientProvider.overrideWithValue(client),
        ],
      );

      try {
        // Bağlanmadık, disconnected durumunda
        container.read(matchRequestsProvider.notifier).attachClient(client);
        container.read(matchRequestsProvider.notifier).state =
            const MatchRequestsState(
          connectionState: UserInboxConnectionState.disconnected,
        );

        await tester.pumpWidget(
          createTestWidget(container: container, targetUid: 'u_target_alice'),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text(AppStrings.matchRequestSendAction));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text(AppStrings.matchRequestConnectingToast), findsOneWidget);
      } finally {
        await client.close();
        container.dispose();
      }
    });

    testWidgets('oyuncu engellenmişse maç isteği butonu gösterilmez (engelli görünümü)',
        (tester) async {
      final client = UserInboxClient(
        connector: fakeConnector,
        tokenProvider: fakeTokenProvider,
        pingInterval: const Duration(minutes: 5),
        getCurrentPresenceState: () => 'idle',
      );

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuthRepository(FakeUser('my_uid'))),
          publicProfileApiClientProvider.overrideWithValue(
            FakePublicProfileApiClient(
              profileToReturn: const PublicProfile(
                uid: 'u_target_alice',
                nickname: 'Alice',
                equippedFrame: 'classic',
                stats: PublicProfileStats(
                  played: 10,
                  won: 7,
                  lost: 3,
                  winRate: 70,
                ),
                isBlocked: true,
              ),
            ),
          ),
          userInboxClientProvider.overrideWithValue(client),
        ],
      );

      try {
        await tester.pumpWidget(
          createTestWidget(container: container, targetUid: 'u_target_alice'),
        );
        await tester.pumpAndSettle();

        expect(find.text(AppStrings.matchRequestSendAction), findsNothing);
        expect(find.text(AppStrings.matchRequestWaitingAction), findsNothing);
        expect(find.text(AppStrings.profileBlockedBanner), findsOneWidget);
        expect(find.text(AppStrings.unblockAction), findsOneWidget);
      } finally {
        await client.close();
        container.dispose();
      }
    });

    testWidgets('gerçek oyuncu: red gelince toast çıkar, buton sıfırlanır ve ikinci kez istek gönderilebilir',
        (tester) async {
      final client = UserInboxClient(
        connector: fakeConnector,
        tokenProvider: fakeTokenProvider,
        pingInterval: const Duration(minutes: 5),
        getCurrentPresenceState: () => 'idle',
      );

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuthRepository(FakeUser('my_uid'))),
          publicProfileApiClientProvider.overrideWithValue(FakePublicProfileApiClient()),
          userInboxClientProvider.overrideWithValue(client),
        ],
      );

      try {
        await client.connect();
        container.read(matchRequestsProvider.notifier).attachClient(client);

        await tester.pumpWidget(
          createTestWidget(container: container, targetUid: 'u_target_alice'),
        );
        await tester.pumpAndSettle();

        // 1. Tur: İstek gönder
        await tester.tap(find.text(AppStrings.matchRequestSendAction));
        await tester.pump();

        fakeConnection.emitIncoming(
          '{"t":"match_request_sent","id":"req_1","toUid":"u_target_alice","toNickname":"Alice","type":"friendly","origin":"profile","expiresAtMs":90000}',
        );
        await tester.pump();

        expect(find.text(AppStrings.matchRequestWaitingAction), findsOneWidget);
        final waitingBtn = tester.widget<PrimaryButton>(
          find.widgetWithText(PrimaryButton, AppStrings.matchRequestWaitingAction),
        );
        expect(waitingBtn.onPressed, isNull);

        // Red mesajı gelince
        fakeConnection.emitIncoming(
          '{"t":"match_request_status","id":"req_1","status":"declined"}',
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text(AppStrings.matchRequestDeclinedToast), findsOneWidget);
        expect(find.text(AppStrings.matchRequestSendAction), findsOneWidget);

        // 2. Tur: Yeniden istek gönderilebilmeli
        fakeConnection.sentMessages.clear();
        await tester.tap(find.text(AppStrings.matchRequestSendAction));
        await tester.pump();

        expect(fakeConnection.sentMessages, contains(
          '{"t":"send_match_request","origin":"profile","toUid":"u_target_alice"}',
        ));

        fakeConnection.emitIncoming(
          '{"t":"match_request_sent","id":"req_2","toUid":"u_target_alice","toNickname":"Alice","type":"friendly","origin":"profile","expiresAtMs":140000}',
        );
        await tester.pump();
        expect(find.text(AppStrings.matchRequestWaitingAction), findsOneWidget);

        // Toast timer'ını temizle
        await tester.pump(const Duration(seconds: 4));
      } finally {
        await client.close();
        container.dispose();
      }
    });

    testWidgets('gerçek oyuncu: zaman aşımı ve iptal durumlarında buton sıfırlanır',
        (tester) async {
      final client = UserInboxClient(
        connector: fakeConnector,
        tokenProvider: fakeTokenProvider,
        pingInterval: const Duration(minutes: 5),
        getCurrentPresenceState: () => 'idle',
      );

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuthRepository(FakeUser('my_uid'))),
          publicProfileApiClientProvider.overrideWithValue(FakePublicProfileApiClient()),
          userInboxClientProvider.overrideWithValue(client),
        ],
      );

      try {
        await client.connect();
        container.read(matchRequestsProvider.notifier).attachClient(client);

        await tester.pumpWidget(
          createTestWidget(container: container, targetUid: 'u_target_alice'),
        );
        await tester.pumpAndSettle();

        // Zaman aşımı (sunucu status mesajı ile)
        fakeConnection.emitIncoming(
          '{"t":"match_request_sent","id":"req_exp","toUid":"u_target_alice","toNickname":"Alice","type":"friendly","origin":"profile","expiresAtMs":90000}',
        );
        await tester.pump();
        expect(find.text(AppStrings.matchRequestWaitingAction), findsOneWidget);

        fakeConnection.emitIncoming(
          '{"t":"match_request_status","id":"req_exp","status":"expired"}',
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text(AppStrings.matchRequestExpiredToast), findsOneWidget);
        expect(find.text(AppStrings.matchRequestSendAction), findsOneWidget);

        // İptal durumu
        fakeConnection.emitIncoming(
          '{"t":"match_request_sent","id":"req_can","toUid":"u_target_alice","toNickname":"Alice","type":"friendly","origin":"profile","expiresAtMs":150000}',
        );
        await tester.pump();
        expect(find.text(AppStrings.matchRequestWaitingAction), findsOneWidget);

        fakeConnection.emitIncoming(
          '{"t":"match_request_status","id":"req_can","status":"cancelled"}',
        );
        await tester.pump();
        expect(find.text(AppStrings.matchRequestSendAction), findsOneWidget);

        await tester.pump(const Duration(seconds: 4));
      } finally {
        await client.close();
        container.dispose();
      }
    });

    testWidgets('gerçek oyuncu: sunucu zaman aşımı mesajı gelmese bile 45 sn sonunda yerel zamanlayıcı butonu sıfırlar',
        (tester) async {
      final client = UserInboxClient(
        connector: fakeConnector,
        tokenProvider: fakeTokenProvider,
        pingInterval: const Duration(minutes: 5),
        getCurrentPresenceState: () => 'idle',
      );

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuthRepository(FakeUser('my_uid'))),
          publicProfileApiClientProvider.overrideWithValue(FakePublicProfileApiClient()),
          userInboxClientProvider.overrideWithValue(client),
        ],
      );

      try {
        await client.connect();
        client.isSnapshotPhase = false;
        container.read(matchRequestsProvider.notifier).attachClient(client);

        await tester.pumpWidget(
          createTestWidget(container: container, targetUid: 'u_target_alice'),
        );
        await tester.pumpAndSettle();

        final expiresAtMs = DateTime.now().millisecondsSinceEpoch + 45000;
        fakeConnection.emitIncoming(
          '{"t":"match_request_sent","id":"req_local_exp","toUid":"u_target_alice","toNickname":"Alice","type":"friendly","origin":"profile","expiresAtMs":$expiresAtMs}',
        );
        await tester.pump();
        expect(find.text(AppStrings.matchRequestWaitingAction), findsOneWidget);

        // 46 saniye ilerlet (yerel zamanlayıcı 45.5 sn'de tetiklenir, toast 3.2 sn görünür)
        await tester.pump(const Duration(seconds: 46));
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text(AppStrings.matchRequestExpiredToast), findsOneWidget);
        expect(find.text(AppStrings.matchRequestSendAction), findsOneWidget);

        await tester.pump(const Duration(seconds: 4));
      } finally {
        await client.close();
        container.dispose();
      }
    });

    testWidgets('gerçek oyuncu: istek kabul edilince maça geçiş yapılır',
        (tester) async {
      final client = UserInboxClient(
        connector: fakeConnector,
        tokenProvider: fakeTokenProvider,
        pingInterval: const Duration(minutes: 5),
        getCurrentPresenceState: () => 'idle',
      );

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuthRepository(FakeUser('my_uid'))),
          publicProfileApiClientProvider.overrideWithValue(FakePublicProfileApiClient()),
          userInboxClientProvider.overrideWithValue(client),
        ],
      );

      try {
        await client.connect();
        container.read(matchRequestsProvider.notifier).attachClient(client);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              navigatorKey: rootNavigatorKey,
              builder: (context, child) => GlobalMatchRequestOverlay(
                revealDurationForTesting: const Duration(milliseconds: 100),
                child: child ?? const SizedBox.shrink(),
              ),
              home: const PublicProfileScreen(uid: 'u_target_alice'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        fakeConnection.emitIncoming(
          '{"t":"match_request_sent","id":"req_acc","toUid":"u_target_alice","toNickname":"Alice","type":"friendly","origin":"profile","expiresAtMs":90000}',
        );
        await tester.pump();

        fakeConnection.emitIncoming(
          '{"t":"matched","matchId":"m_999","opponentName":"Alice","opponentFrame":"classic","opponentUid":"u_target_alice","isFriendly":true}',
        );
        await tester.pump();
        await tester.pump();

        expect(find.byType(FriendMatchRevealScreen), findsOneWidget);
        expect(container.read(matchRequestsProvider).outgoing, isNull);
        await tester.pump(const Duration(milliseconds: 200));
      } finally {
        await client.close();
        container.dispose();
      }
    });

    testWidgets('gerçek oyuncu: bekleyen istek varken profil kapatılıp yeniden açılınca buton durumu korunur',
        (tester) async {
      final client = UserInboxClient(
        connector: fakeConnector,
        tokenProvider: fakeTokenProvider,
        pingInterval: const Duration(minutes: 5),
        getCurrentPresenceState: () => 'idle',
      );

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuthRepository(FakeUser('my_uid'))),
          publicProfileApiClientProvider.overrideWithValue(FakePublicProfileApiClient()),
          userInboxClientProvider.overrideWithValue(client),
        ],
      );

      try {
        await client.connect();
        client.isSnapshotPhase = false;
        container.read(matchRequestsProvider.notifier).attachClient(client);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              navigatorKey: rootNavigatorKey,
              builder: (context, child) => GlobalMatchRequestOverlay(
                child: child ?? const SizedBox.shrink(),
              ),
              home: Builder(
                builder: (context) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () => openPublicProfile(context, 'u_target_alice'),
                    child: const Text('Open Profile'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Profili aç ve istek gönder
        await tester.tap(find.text('Open Profile'));
        await tester.pumpAndSettle();

        final expiresAtMs = DateTime.now().millisecondsSinceEpoch + 45000;
        fakeConnection.emitIncoming(
          '{"t":"match_request_sent","id":"req_reopen","toUid":"u_target_alice","toNickname":"Alice","type":"friendly","origin":"profile","expiresAtMs":$expiresAtMs}',
        );
        await tester.pump();
        expect(find.text(AppStrings.matchRequestWaitingAction), findsOneWidget);

        // Profili kapat
        await tester.tap(find.bySemanticsLabel(AppStrings.back).first);
        await tester.pumpAndSettle();

        // Profili tekrar aç -> hâlâ "İstek Bekleniyor" olmalı
        await tester.tap(find.text('Open Profile'));
        await tester.pumpAndSettle();
        expect(find.text(AppStrings.matchRequestWaitingAction), findsOneWidget);
      } finally {
        await client.close();
        container.dispose();
      }
    });

    testWidgets('bot profili: red gelince toast çıkar, buton sıfırlanır ve ikinci tur çalışır',
        (tester) async {
      final client = UserInboxClient(
        connector: fakeConnector,
        tokenProvider: fakeTokenProvider,
        pingInterval: const Duration(minutes: 5),
        getCurrentPresenceState: () => 'idle',
      );

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuthRepository(FakeUser('my_uid'))),
          userInboxClientProvider.overrideWithValue(client),
        ],
      );

      try {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              navigatorKey: rootNavigatorKey,
              builder: (context, child) => GlobalMatchRequestOverlay(
                child: child ?? const SizedBox.shrink(),
              ),
              home: PublicProfileScreen(
                uid: 'bot_local:M-1000',
                botRequestControllerFactoryForTesting: () => BotRematchController(
                  isNormalEnd: true,
                  random: _StubRandom(doubleValue: 0.1, intValue: 0), // 5 sn sonra red
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Tur
        await tester.tap(find.text(AppStrings.matchRequestSendAction));
        await tester.pump();
        expect(find.text(AppStrings.matchRequestWaitingAction), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text(AppStrings.matchRequestDeclinedToast), findsOneWidget);
        expect(find.text(AppStrings.matchRequestSendAction), findsOneWidget);

        // 2. Tur
        await tester.tap(find.text(AppStrings.matchRequestSendAction));
        await tester.pump();
        expect(find.text(AppStrings.matchRequestWaitingAction), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text(AppStrings.matchRequestSendAction), findsOneWidget);

        await tester.pump(const Duration(seconds: 4));
      } finally {
        await client.close();
        container.dispose();
      }
    });

    testWidgets('bot profili: yanıtsız kalınca (zaman aşımı) toast çıkar ve buton sıfırlanır',
        (tester) async {
      final client = UserInboxClient(
        connector: fakeConnector,
        tokenProvider: fakeTokenProvider,
        pingInterval: const Duration(minutes: 5),
        getCurrentPresenceState: () => 'idle',
      );

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuthRepository(FakeUser('my_uid'))),
          userInboxClientProvider.overrideWithValue(client),
        ],
      );

      try {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              navigatorKey: rootNavigatorKey,
              builder: (context, child) => GlobalMatchRequestOverlay(
                child: child ?? const SizedBox.shrink(),
              ),
              home: PublicProfileScreen(
                uid: 'bot_local:M-1000',
                botRequestControllerFactoryForTesting: () => BotRematchController(
                  isNormalEnd: true,
                  random: _StubRandom(doubleValue: 0.95), // sessiz zaman aşımı (45 sn)
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text(AppStrings.matchRequestSendAction));
        await tester.pump();
        expect(find.text(AppStrings.matchRequestWaitingAction), findsOneWidget);

        await tester.pump(const Duration(seconds: 45));
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text(AppStrings.matchRequestExpiredToast), findsOneWidget);
        expect(find.text(AppStrings.matchRequestSendAction), findsOneWidget);

        await tester.pump(const Duration(seconds: 4));
      } finally {
        await client.close();
        container.dispose();
      }
    });

    testWidgets('bot profili: iptal edilince buton hemen Maç İsteği Gönder durumuna döner',
        (tester) async {
      final client = UserInboxClient(
        connector: fakeConnector,
        tokenProvider: fakeTokenProvider,
        pingInterval: const Duration(minutes: 5),
        getCurrentPresenceState: () => 'idle',
      );

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuthRepository(FakeUser('my_uid'))),
          userInboxClientProvider.overrideWithValue(client),
        ],
      );

      try {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              navigatorKey: rootNavigatorKey,
              builder: (context, child) => GlobalMatchRequestOverlay(
                child: child ?? const SizedBox.shrink(),
              ),
              home: PublicProfileScreen(
                uid: 'bot_local:M-1000',
                botRequestControllerFactoryForTesting: () => BotRematchController(
                  isNormalEnd: true,
                  random: _StubRandom(doubleValue: 0.95),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text(AppStrings.matchRequestSendAction));
        await tester.pump();
        expect(find.text(AppStrings.matchRequestWaitingAction), findsOneWidget);

        await tester.ensureVisible(find.text(AppStrings.matchRequestCancel));
        await tester.tap(find.text(AppStrings.matchRequestCancel));
        await tester.pump();
        expect(find.text(AppStrings.matchRequestSendAction), findsOneWidget);
      } finally {
        await client.close();
        container.dispose();
      }
    });
  });
}
