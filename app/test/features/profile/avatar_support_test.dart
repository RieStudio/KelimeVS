import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app/core/utils/avatar_ids.dart';
import 'package:app/core/utils/bot_avatar_resolver.dart';
import 'package:app/core/widgets/player_avatar.dart';
import 'package:app/features/auth/application/auth_notifier.dart';
import 'package:app/features/auth/data/auth_repository.dart';
import 'package:app/features/game/data/local_match_history_repository.dart';
import 'package:app/features/game/domain/history/match_history_entry.dart';
import 'package:app/features/leaderboard/domain/models/leaderboard_models.dart';
import 'package:app/features/online/data/auth_token_provider.dart';
import 'package:app/features/online/domain/models/online_match_state.dart';
import 'package:app/features/online/domain/models/online_messages.dart';
import 'package:app/features/profile/application/profile_notifier.dart';
import 'package:app/features/profile/data/profile_api_client.dart';
import 'package:app/features/profile/data/profile_repository.dart';
import 'package:app/features/profile/domain/economy_config.dart';
import 'package:app/features/profile/domain/public_profile_model.dart';

class _FakeAuthRepo implements AuthRepository {
  @override
  bool get isAuthenticated => true;
  @override
  String? get currentUid => 'u_test';
  @override
  bool get isGuest => false;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeProfileRepo implements ProfileRepository {
  String _avatarId = AvatarIds.defaultId;
  @override
  Future<String?> getNickname() async => 'TestUser';
  @override
  Future<void> setNickname(String nickname) async {}
  @override
  Future<bool> hasNickname() async => true;
  @override
  Future<int> getCoins({int defaultCoins = 100}) async => 100;
  @override
  Future<void> setCoins(int coins) async {}
  @override
  Future<String> getEquippedFrame({String defaultFrame = 'classic'}) async =>
      'classic';
  @override
  Future<void> setEquippedFrame(String frame) async {}
  @override
  Future<String> getAvatarId({String defaultAvatarId = AvatarIds.defaultId}) async =>
      _avatarId;
  @override
  Future<void> setAvatarId(String avatarId) async {
    _avatarId = AvatarIds.normalize(avatarId);
  }
  @override
  Future<bool> isNicknameSyncPending() async => false;
  @override
  Future<void> setNicknameSyncPending(bool pending) async {}
  @override
  Future<UserStats> getStats({String? uid}) async => const UserStats();
  @override
  Future<void> setStats(String uid, UserStats stats) async {}
  @override
  Future<EconomyConfig?> getEconomyConfig() async => null;
  @override
  Future<void> setEconomyConfig(EconomyConfig config) async {}
  @override
  Future<void> clear({String? uid}) async {}
}

class _FakeProfileApiClient implements ProfileApiClient {
  AvatarUpdateResult nextAvatarResult = const AvatarUpdateSuccess('f2');
  UserProfileModel? remoteProfile = const UserProfileModel(
    uid: 'u_test',
    nickname: 'TestUser',
    coins: 100,
    avatarId: 'm1',
  );

  @override
  Future<UserProfileModel?> getProfile() async => remoteProfile;
  @override
  Future<ProfileUpdateResult> updateNickname(String nickname) async =>
      ProfileUpdateSuccess(nickname);
  @override
  Future<PhotoSettingResult> setPhotoSetting({bool? enabled, bool? noticeSeen}) async => const PhotoSettingSuccess(useGooglePhoto: true, photoNoticeSeen: true);


  @override
  Future<AvatarUpdateResult> setAvatar(String avatarId) async => nextAvatarResult;
  @override
  Future<bool> deleteProfile() async => true;
  @override
  Future<bool> updateAllowMatchRequests(bool allow) async => true;
  @override
  Future<DailyCalendarClaimResult> claimDailyCalendar() async =>
      const DailyCalendarDisabled();
}

class _FakeAuthTokenProvider implements AuthTokenProvider {
  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async => 'fake_token';
}

class _MockHttpClient implements HttpClient {
  final int statusCode;
  final String body;
  _MockHttpClient({required this.statusCode, required this.body});

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    return _MockHttpClientRequest(statusCode: statusCode, body: body);
  }

  @override
  Future<HttpClientRequest> postUrl(Uri url) => openUrl('POST', url);

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockHttpClientRequest implements HttpClientRequest {
  final int statusCode;
  final String body;
  _MockHttpClientRequest({required this.statusCode, required this.body});

  @override
  final HttpHeaders headers = _MockHttpHeaders();

  @override
  void add(List<int> data) {}

  @override
  Future<HttpClientResponse> close() async =>
      _MockHttpClientResponse(statusCode: statusCode, body: body);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockHttpHeaders implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MockHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  @override
  final int statusCode;
  final String body;
  _MockHttpClientResponse({required this.statusCode, required this.body});

  @override
  Stream<S> transform<S>(StreamTransformer<List<int>, S> streamTransformer) {
    return Stream<List<int>>.fromIterable([utf8.encode(body)])
        .transform(streamTransformer);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('AvatarIds.normalize', () {
    test('geçerli id değerlerini korur, eksik/bilinmeyenleri m1 yapar', () {
      for (final id in AvatarIds.all) {
        expect(AvatarIds.normalize(id), id);
        expect(AvatarIds.isValid(id), isTrue);
      }
      expect(AvatarIds.normalize(null), 'm1');
      expect(AvatarIds.normalize(''), 'm1');
      expect(AvatarIds.normalize('  '), 'm1');
      expect(AvatarIds.normalize('unknown_avatar'), 'm1');
      expect(AvatarIds.normalize('M1'), 'm1');
      expect(AvatarIds.isValid('M1'), isFalse);
      expect(AvatarIds.assetPath('f3'), 'assets/avatars/f3.webp');
      expect(AvatarIds.assetPath(null), 'assets/avatars/m1.webp');
    });
  });

  group('PlayerAvatar Widget', () {
    testWidgets('avatar görseli çerçeveyle birlikte render edilir, unknown ? gösterir', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                PlayerAvatar.selfHome(
                  name: 'Ahmet',
                  frame: 'gold_leaf',
                  avatarId: 'f2',
                  size: 64,
                ),
                PlayerAvatar.unknown(size: 64),
              ],
            ),
          ),
        ),
      );

      expect(find.byType(ClipOval), findsOneWidget);
      expect(find.text('?'), findsOneWidget);
    });
  });

  group('ProfileNotifier.setAvatar', () {
    test('iyimser güncelleme yapar ve sunucu onayladığında korur', () async {
      final api = _FakeProfileApiClient()
        ..nextAvatarResult = const AvatarUpdateSuccess('f3');
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(_FakeAuthRepo()),
          profileRepositoryProvider.overrideWithValue(_FakeProfileRepo()),
          profileApiClientProvider.overrideWithValue(api),
        ],
      );
      addTearDown(container.dispose);

      // İlk okuma
      container.read(profileProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final future = container.read(profileProvider.notifier).setAvatar('f3');
      // İyimser güncelleme hemen yansır
      expect(container.read(profileProvider).avatarId, 'f3');

      final res = await future;
      expect(res, isA<AvatarUpdateSuccess>());
      expect(container.read(profileProvider).avatarId, 'f3');
      expect(container.read(profileProvider).syncError, isNull);
    });

    test('sunucu hata verirse eski değere geri döner ve hatayı yüzeye çıkarır', () async {
      final api = _FakeProfileApiClient()
        ..nextAvatarResult = const AvatarUpdateNetworkError('Ağ hatası');
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(_FakeAuthRepo()),
          profileRepositoryProvider.overrideWithValue(_FakeProfileRepo()),
          profileApiClientProvider.overrideWithValue(api),
        ],
      );
      addTearDown(container.dispose);

      container.read(profileProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(container.read(profileProvider).avatarId, 'm1');

      final res = await container.read(profileProvider.notifier).setAvatar('f4');
      expect(res, isA<AvatarUpdateNetworkError>());
      expect(container.read(profileProvider).avatarId, 'm1');
      expect(container.read(profileProvider).syncError, 'Ağ hatası');
    });
  });

  group('ProfileApiClient.setAvatar', () {
    test('200 OK yanıtında AvatarUpdateSuccess, 400 yanıtında AvatarUpdateInvalid döner', () async {
      final client200 = HttpProfileApiClient(
        authTokenProvider: _FakeAuthTokenProvider(),
        clientFactory: () => _MockHttpClient(
          statusCode: 200,
          body: '{"ok":true,"avatarId":"m4"}',
        ),
      );
      final res200 = await client200.setAvatar('m4');
      expect(res200, isA<AvatarUpdateSuccess>());
      expect((res200 as AvatarUpdateSuccess).avatarId, 'm4');

      final client400 = HttpProfileApiClient(
        authTokenProvider: _FakeAuthTokenProvider(),
        clientFactory: () => _MockHttpClient(
          statusCode: 400,
          body: '{"error":"invalid_avatar"}',
        ),
      );
      final res400 = await client400.setAvatar('m4');
      expect(res400, isA<AvatarUpdateInvalid>());
    });
  });

  group('Model & Mesaj Ayrıştırma', () {
    test('PublicProfile, MatchedServerMessage, OnlineMatchState, FinalServerMessage ve LeaderboardEntry eksik avatarId için m1 döner', () {
      final pub = PublicProfile.fromJson(const {
        'uid': 'u1',
        'nickname': 'Ali',
      });
      expect(pub.avatarId, 'm1');

      final pubWith = PublicProfile.fromJson(const {
        'uid': 'u1',
        'nickname': 'Ali',
        'avatarId': 'f1',
      });
      expect(pubWith.avatarId, 'f1');

      final matched = parseServerMessage(jsonEncode({
        't': 'matched',
        'matchId': 'm_1',
        'opponentName': 'Veli',
      })) as MatchedServerMessage;
      expect(matched.opponentAvatarId, 'm1');

      final stateMsg = OnlineMatchState.fromJson(const {
        'phase': 'roundActive',
        'opponentName': 'Veli',
        'opponentAvatarId': 'f4',
      });
      expect(stateMsg.opponentAvatarId, 'f4');

      final finalMsg = parseServerMessage(jsonEncode({
        't': 'final',
        'rounds': [],
        'scores': {'me': 2, 'opponent': 1},
        'winnerIsMe': true,
        'endedBy': 'normal',
      })) as FinalServerMessage;
      expect(finalMsg.opponentAvatarId, 'm1');

      final lbEntry = LeaderboardEntry.fromJson(const {
        'rank': 1,
        'nickname': 'Zeynep',
        'wins': 10,
        'isMe': false,
      });
      expect(lbEntry.avatarId, 'm1');

      final lbEntryWith = LeaderboardEntry.fromJson(const {
        'rank': 1,
        'nickname': 'Zeynep',
        'wins': 10,
        'isMe': false,
        'avatarId': 'f3',
      });
      expect(lbEntryWith.avatarId, 'f3');
    });

    test('MatchHistoryEntry eski kayıtlarda opponentAvatarId yoksa m1 döner', () async {
      SharedPreferences.setMockInitialValues({
        'kelimego_match_history': jsonEncode([
          {
            'id': 'old_1',
            'opponentName': 'M-123456',
            'finishedAtMs': 1700000000000,
            'myScore': 2,
            'opponentScore': 0,
            'result': 'win',
            'endType': 'normal',
            'roundRecords': [],
          }
        ]),
      });
      final repo = const LocalMatchHistoryRepository();
      final list = await repo.loadRecent();
      expect(list.length, 1);
      expect(list.first.opponentAvatarId, 'm1');
    });
  });

  group('BotAvatarResolver', () {
    test('deterministik ve 10.000 ad üzerinde ~%50 m1 + tüm 8 id görülür', () {
      expect(BotAvatarResolver.resolve('M-482193'), BotAvatarResolver.resolve('M-482193'));

      final counts = <String, int>{};
      const total = 10000;
      for (var i = 0; i < total; i++) {
        final name = 'M-${100000 + i}';
        final id = BotAvatarResolver.resolve(name);
        counts[id] = (counts[id] ?? 0) + 1;
      }

      for (final id in AvatarIds.all) {
        expect(counts[id] ?? 0, greaterThan(0), reason: '$id hiç üretilmedi');
      }
      final m1Ratio = (counts['m1'] ?? 0) / total;
      expect(m1Ratio, inInclusiveRange(0.45, 0.55));
    });
  });
}
