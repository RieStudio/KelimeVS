import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/widgets/question_card.dart';
import 'package:app/features/game/application/match_providers.dart';
import 'package:app/features/game/application/match_session.dart';
import 'package:app/features/game/application/match_ui_state.dart';
import 'package:app/features/game/presentation/match_screen.dart';
import 'package:app/features/matchmaking/presentation/matchmaking_screen.dart';
import 'package:app/features/online/application/online_match_session.dart';
import 'package:app/features/online/data/auth_token_provider.dart';
import 'package:app/features/online/data/online_match_client.dart';
import 'package:app/features/online/data/websocket_connector.dart';

class _TestOnlineMatchSession extends OnlineMatchSession {
  final MatchUiState initial;
  _TestOnlineMatchSession(this.initial);

  @override
  MatchUiState build() => initial;

  void emitState(MatchUiState next) {
    state = next;
  }
}

class _FixedOnlineModeNotifier extends ActiveMatchSessionModeNotifier {
  @override
  MatchSessionMode build() => MatchSessionMode.online;
}

void main() {
  group('OnlineMatchSession ilk state koruması', () {
    test('ilk state gelmediğinde sync tekrarlar ve süre sonunda isStartTimedOut üretir', () async {
      final fakeConn = FakeWebSocketConnection();
      final fakeConnector = FakeWebSocketConnector(connectionToReturn: fakeConn);
      final fakeToken = FakeAuthTokenProvider(token: 'tok');
      final client = OnlineMatchClient(
        connector: fakeConnector,
        tokenProvider: fakeToken,
      );

      final container = ProviderContainer(
        overrides: [
          onlineMatchSessionProvider.overrideWith(
            () => OnlineMatchSession(
              initialStateSyncInterval: const Duration(milliseconds: 25),
              maxInitialStateSyncRetries: 3,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(onlineMatchSessionProvider.notifier).startOnlineMatch(
            matchId: 'match_timeout_1234',
            opponentName: 'Rakip',
            isFriendly: true,
            client: client,
          );

      // 3 tekrar + 1 timeout tick + pay = ~160 ms
      await Future<void>.delayed(const Duration(milliseconds: 180));

      final uiState = container.read(onlineMatchSessionProvider);
      expect(uiState.isStartTimedOut, isTrue);
      expect(uiState.isLoading, isFalse);
      expect(uiState.errorMessage, AppStrings.matchStartTimeoutNotice);

      final syncCount =
          fakeConn.sentMessages.where((m) => m.contains('"sync"')).length;
      // 1 ilk bağlantı sync + 3 watchdog sync = 4
      expect(syncCount, greaterThanOrEqualTo(4));
    });
  });

  group('MatchScreen arkadaş maçı yükleme, voided ve startTimeout akışları', () {
    testWidgets('isLoading && matchState == null iken yükleme görünümü çıkar, boş soru kartı çıkmaz', (tester) async {
      final session = _TestOnlineMatchSession(
        const MatchUiState(
          isLoading: true,
          opponentName: 'Zeynep',
          isFriendly: true,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeMatchSessionModeProvider.overrideWith(
              _FixedOnlineModeNotifier.new,
            ),
            onlineMatchSessionProvider.overrideWith(() => session),
          ],
          child: const MaterialApp(
            home: MatchScreen(isAdsEnabledOverride: false),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('match_connecting_view')), findsOneWidget);
      expect(find.text(AppStrings.connectingToMatch), findsOneWidget);
      expect(find.text('Zeynep'), findsOneWidget);
      expect(find.byType(QuestionCard), findsNothing);
    });

    testWidgets('isFriendly == true ve isVoided == true olunca MatchmakingScreen açılmaz, ana sayfaya döner', (tester) async {
      final session = _TestOnlineMatchSession(
        const MatchUiState(
          isLoading: true,
          opponentName: 'Zeynep',
          isFriendly: true,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeMatchSessionModeProvider.overrideWith(
              _FixedOnlineModeNotifier.new,
            ),
            onlineMatchSessionProvider.overrideWith(() => session),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              const MatchScreen(isAdsEnabledOverride: false),
                        ),
                      );
                    },
                    child: const Text('Ac'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Ac'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(MatchScreen), findsOneWidget);

      session.emitState(
        const MatchUiState(
          isLoading: false,
          opponentName: 'Zeynep',
          isFriendly: true,
          isVoided: true,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(MatchmakingScreen), findsNothing);
      expect(find.byType(MatchScreen), findsNothing);
      expect(find.text('Ac'), findsOneWidget);
      expect(find.text(AppStrings.friendlyMatchVoidedNotice), findsOneWidget);
    });

    testWidgets('isStartTimedOut == true olunca ana sayfaya döner ve bilgilendirme gösterir', (tester) async {
      final session = _TestOnlineMatchSession(
        const MatchUiState(
          isLoading: true,
          opponentName: 'Zeynep',
          isFriendly: true,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeMatchSessionModeProvider.overrideWith(
              _FixedOnlineModeNotifier.new,
            ),
            onlineMatchSessionProvider.overrideWith(() => session),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              const MatchScreen(isAdsEnabledOverride: false),
                        ),
                      );
                    },
                    child: const Text('Ac'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Ac'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(MatchScreen), findsOneWidget);

      session.emitState(
        const MatchUiState(
          isLoading: false,
          opponentName: 'Zeynep',
          isFriendly: true,
          isStartTimedOut: true,
          errorMessage: AppStrings.matchStartTimeoutNotice,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(MatchScreen), findsNothing);
      expect(find.text('Ac'), findsOneWidget);
      expect(find.text(AppStrings.matchStartTimeoutNotice), findsOneWidget);
    });

    testWidgets('dereceli maçta (isFriendly == false) isVoided olunca mevcut MatchmakingScreen davranışı korunur', (tester) async {
      final session = _TestOnlineMatchSession(
        const MatchUiState(
          isLoading: true,
          opponentName: 'Rakip',
          isFriendly: false,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeMatchSessionModeProvider.overrideWith(
              _FixedOnlineModeNotifier.new,
            ),
            onlineMatchSessionProvider.overrideWith(() => session),
          ],
          child: const MaterialApp(
            home: MatchScreen(isAdsEnabledOverride: false),
          ),
        ),
      );
      await tester.pump();

      session.emitState(
        const MatchUiState(
          isLoading: false,
          opponentName: 'Rakip',
          isFriendly: false,
          isVoided: true,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(MatchmakingScreen), findsOneWidget);
    });
  });
}
