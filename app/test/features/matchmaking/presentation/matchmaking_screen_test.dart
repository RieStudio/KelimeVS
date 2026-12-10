import 'package:app/features/game/domain/bot/bot_config.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimens.dart';
import 'package:app/core/theme/app_text_styles.dart';
import 'package:app/core/widgets/app_icon_button.dart';
import 'package:app/core/widgets/avatar_frame_registry.dart';
import 'package:app/core/widgets/match_tip_card.dart';
import 'package:app/core/widgets/player_avatar.dart';
import 'package:app/core/widgets/secondary_button.dart';
import 'package:app/features/game/application/match_controller.dart';
import 'package:app/features/game/application/match_providers.dart';
import 'package:app/features/game/application/match_session.dart';
import 'package:app/features/game/application/match_ui_state.dart';
import 'package:app/features/game/domain/models.dart';
import 'package:app/features/game/presentation/match_screen.dart';
import 'package:app/features/matchmaking/presentation/matchmaking_screen.dart';
import 'package:app/features/online/application/online_match_session.dart';
import 'package:app/main.dart';
import 'package:app/features/online/data/matchmaking_client.dart';
import 'package:app/features/online/data/online_match_client.dart';
import 'package:app/features/online/domain/models/online_messages.dart';
import 'package:app/features/profile/application/profile_notifier.dart';
import 'package:app/features/profile/domain/energy_state.dart';

class FakeMatchmakingClient extends MatchmakingClient {
  final StreamController<MatchmakingEvent> controller =
      StreamController<MatchmakingEvent>.broadcast(sync: true);

  bool startCalled = false;
  String? startedWithName;
  bool cancelCalled = false;

  @override
  Stream<MatchmakingEvent> get events => controller.stream;

  @override
  Future<void> start(String name) async {
    startCalled = true;
    startedWithName = name;
    controller.add(const MatchmakingConnecting());
  }

  @override
  Future<void> cancel() async {
    cancelCalled = true;
    if (!controller.isClosed) {
      scheduleMicrotask(() {
        if (!controller.isClosed) {
          controller.add(const MatchmakingCancelled());
        }
      });
    }
  }

  @override
  Future<void> dispose() async {
    await cancel();
    await controller.close();
  }

  void emit(MatchmakingEvent event) {
    controller.add(event);
  }
}

class FakeMatchController extends MatchController {
  String? startedWithMatchId;
  String? startedWithTicketId;
  String? startedWithOpponentName;
  String? startedWithPreselectedQuestionId;
  List<Question>? startedWithQuestions;
  List<String>? startedWithQuestionOrder;
  bool startMatchCalled = false;

  @override
  MatchUiState build() => const MatchUiState();

  @override
  Future<void> startMatch({
    String? matchId,
    String? ticketId,
    List<Question>? questions,
    String? opponentName,
    String? initialTurnPlayerId,
    BotConfig? botConfig,
    String? preselectedQuestionId,
    List<String>? questionOrder,
  }) async {
    startMatchCalled = true;
    startedWithMatchId = matchId;
    startedWithTicketId = ticketId;
    startedWithOpponentName = opponentName;
    startedWithPreselectedQuestionId = preselectedQuestionId;
    startedWithQuestions = questions;
    startedWithQuestionOrder = questionOrder;
    state = state.copyWith(opponentName: opponentName ?? '', isLoading: true);
  }
}

class FakeOnlineMatchSession extends OnlineMatchSession {
  String? startedWithMatchId;
  String? startedWithOpponentName;
  String? startedWithOpponentUid;
  bool startOnlineMatchCalled = false;

  @override
  MatchUiState build() => const MatchUiState();

  @override
  Future<void> startOnlineMatch({
    required String matchId,
    required String opponentName,
    String? opponentUid,
    String opponentFrame = 'classic',
    String opponentAvatarId = 'm1',
    String? opponentPhotoUrl,
    bool isFriendly = false,
    OnlineMatchClient? client,
  }) async {
    startOnlineMatchCalled = true;
    startedWithMatchId = matchId;
    startedWithOpponentName = opponentName;
    startedWithOpponentUid = opponentUid;
    state = state.copyWith(opponentName: opponentName, isLoading: true);
  }
}

class _TestProfileNotifier extends ProfileNotifier {
  final ProfileState _state;
  _TestProfileNotifier(this._state);

  @override
  ProfileState build() => _state;
}

Widget _buildTestApp({
  required FakeMatchController botController,
  required FakeOnlineMatchSession onlineSession,
  required FakeMatchmakingClient matchmakingClient,
  bool onlineEnabled = true,
  Duration? searchDuration,
  String? initialOpponentName,
  ProfileState? profileState,
  double textScale = 1.0,
  math.Random? random,
}) {
  return ProviderScope(
    overrides: [
      matchControllerProvider.overrideWith(() => botController),
      onlineMatchSessionProvider.overrideWith(() => onlineSession),
      matchmakingClientFactoryProvider.overrideWithValue(
        () => matchmakingClient,
      ),
      onlineMatchmakingEnabledProvider.overrideWithValue(onlineEnabled),
      if (profileState != null)
        profileProvider.overrideWith(() => _TestProfileNotifier(profileState)),
    ],
    child: MaterialApp(
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        );
      },
      home: MatchmakingScreen(
        searchDuration: searchDuration,
        initialOpponentName: initialOpponentName,
        random: random,
      ),
    ),
  );
}

void main() {
  testWidgets(
    '1. Eşleşme ekranı başlangıç durumu: avatarlar, başlık, ipucu, vazgeç butonu ve MatchmakingClient.start çağrısı',
    (tester) async {
      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      await tester.pumpWidget(
        _buildTestApp(
          botController: botController,
          onlineSession: onlineSession,
          matchmakingClient: mmClient,
          initialOpponentName: 'Deniz',
          random: math.Random(1),
        ),
      );
      await tester.pump();

      expect(mmClient.startCalled, isTrue);
      expect(mmClient.startedWithName, AppStrings.defaultPlayerName);

      // Kendi avatarı ve bilinmeyen rakip avatarı
      expect(find.byType(ClipOval), findsOneWidget);
      expect(find.text(AppStrings.vs), findsOneWidget);
      expect(find.text(AppStrings.questionMark), findsOneWidget);

      // Başlık ve alt yazı ("Birazdan başlıyoruz" kaldırılmıştır)
      expect(find.text(AppStrings.searchingOpponent), findsOneWidget);
      expect(find.text('Birazdan başlıyoruz'), findsNothing);

      // İpucu kartı
      expect(find.text(AppStrings.searchTipTitle), findsOneWidget);
      expect(find.byType(MatchTipCard), findsOneWidget);

      // Vazgeç butonu (kırmızı stil tokenleri: kart dolgu, danger kenarlık ve yazı, dangerShadow gölge)
      final cancelButtonFinder = find.widgetWithText(
        SecondaryButton,
        AppStrings.cancel,
      );
      expect(cancelButtonFinder, findsOneWidget);
      final cancelButton = tester.widget<SecondaryButton>(cancelButtonFinder);
      expect(cancelButton.backgroundColor, AppColors.card);
      expect(cancelButton.borderColor, AppColors.danger);
      expect(cancelButton.textColor, AppColors.danger);
      expect(cancelButton.boxShadow?.first.color, AppColors.dangerShadow);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '2. Vazgeç butonuna basıldığında MatchmakingClient.cancel çağrılır, zamanlayıcılar iptal edilir ve ekran kapanır',
    (tester) async {
      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            matchControllerProvider.overrideWith(() => botController),
            onlineMatchSessionProvider.overrideWith(() => onlineSession),
            matchmakingClientFactoryProvider.overrideWithValue(() => mmClient),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () {
                  Navigator.of(ctx).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          const MatchmakingScreen(initialOpponentName: 'Deniz'),
                    ),
                  );
                },
                child: const Text('Go'),
              ),
            ),
          ),
        ),
      );

      // Ekranı aç
      await tester.tap(find.text('Go'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(MatchmakingScreen), findsOneWidget);
      expect(mmClient.startCalled, isTrue);

      // Vazgeç butonuna bas
      await tester.tap(find.widgetWithText(SecondaryButton, AppStrings.cancel));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(mmClient.cancelCalled, isTrue);
      expect(find.byType(MatchmakingScreen), findsNothing);
      expect(find.text('Go'), findsOneWidget);
      expect(botController.startMatchCalled, isFalse);
      expect(onlineSession.startOnlineMatchCalled, isFalse);
      await tester.pump(const Duration(seconds: 4));
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '3. MatchmakingMatched gelince min arama süresi (1500 ms) tamamlanınca rakip görünür, 2000 ms tanıtımdan sonra OnlineMatchSession ile maça geçer',
    (tester) async {
      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      await tester.pumpWidget(
        _buildTestApp(
          botController: botController,
          onlineSession: onlineSession,
          matchmakingClient: mmClient,
          initialOpponentName: 'Deniz',
          random: math.Random(1),
        ),
      );
      await tester.pump();

      expect(find.text(AppStrings.questionMark), findsOneWidget);
      expect(find.text('Gerçek Rakip'), findsNothing);

      // Sunucu 100 ms'de eşleşme buldu
      await tester.pump(const Duration(milliseconds: 100));
      mmClient.emit(
        const MatchmakingMatched(
          matchId: 'match_online_42',
          opponentName: 'Gerçek Rakip',
        ),
      );
      await tester.pump();

      // Henüz 1.5 sn dolmadığı için hala aranıyor ve "?" görünür
      expect(find.text(AppStrings.questionMark), findsOneWidget);
      expect(find.text('Gerçek Rakip'), findsNothing);
      expect(find.text(AppStrings.searchingOpponent), findsOneWidget);

      // 1.5 sn arama süresi tamamlanınca rakip adı, avatarı ve "Rakip bulundu!" görünür
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Gerçek Rakip'), findsOneWidget);
      expect(find.text(AppStrings.questionMark), findsNothing);
      expect(find.text(AppStrings.opponentFound), findsOneWidget);

      // 3500 ms tanıtım süresini ilerlet -> MatchScreen açılır ve OnlineMatchSession başlatılır
      await tester.pump(const Duration(milliseconds: 3550));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(MatchScreen), findsOneWidget);
      expect(onlineSession.startOnlineMatchCalled, isTrue);
      expect(onlineSession.startedWithMatchId, 'match_online_42');
      expect(onlineSession.startedWithOpponentName, 'Gerçek Rakip');
      expect(botController.startMatchCalled, isFalse);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(MatchScreen)),
      );
      expect(
        container.read(activeMatchSessionModeProvider),
        MatchSessionMode.online,
      );
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '4. MatchmakingNoOpponent sunucu biletiyle gelince biletli bot maçına geçer',
    (tester) async {
      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            matchControllerProvider.overrideWith(() => botController),
            onlineMatchSessionProvider.overrideWith(() => onlineSession),
            matchmakingClientFactoryProvider.overrideWithValue(
              () => mmClient,
            ),
          ],
          child: const MaterialApp(
            home: MatchmakingScreen(initialOpponentName: 'Deniz'),
          ),
        ),
      );
      await tester.pump();

      // Olayı tetikle (biletli no_opponent)
      mmClient.emit(
        const MatchmakingNoOpponent(
          ticketId: 'ticket_test_123',
          matchId: 'bot:test_12345678',
          issuedAt: 1700000000,
        ),
      );
      await tester.pump();

      // Minimum arama süresi (1500 ms) tamamlanana kadar bot adı henüz açılmaz
      expect(find.text(AppStrings.questionMark), findsOneWidget);
      expect(find.text('Deniz'), findsNothing);

      await tester.pump(const Duration(milliseconds: 1550));

      // Rakip adı görünür (bot ibaresi yok) ve başlık "Rakip bulundu!" olur
      expect(find.text('Deniz'), findsOneWidget);
      expect(find.textContaining('Bot'), findsNothing);
      expect(find.text(AppStrings.questionMark), findsNothing);
      expect(find.text(AppStrings.opponentFound), findsOneWidget);

      // 3500 ms tanıtım sonrası yerel bot MatchController ile MatchScreen açılır
      await tester.pump(const Duration(milliseconds: 3550));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(MatchScreen), findsOneWidget);
      expect(botController.startMatchCalled, isTrue);
      expect(botController.startedWithOpponentName, 'Deniz');
      expect(botController.startedWithMatchId, 'bot:test_12345678');
      expect(botController.startedWithTicketId, 'ticket_test_123');
      expect(onlineSession.startOnlineMatchCalled, isFalse);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(MatchScreen)),
      );
      expect(
        container.read(activeMatchSessionModeProvider),
        MatchSessionMode.bot,
      );
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '4a. MatchmakingNoOpponent geçerli 8 soloQuestions ile gelince MatchController bu sorularla başlar',
    (tester) async {
      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      final serverSoloQuestions = List.generate(
        8,
        (i) => Question(
          id: 'srv_solo_$i',
          categoryId: 'solo',
          text: 'Sunucu Sorusu $i',
          answers: [
            Answer(
              id: 'cevap $i',
              display: 'Cevap $i',
              aliases: ['cevap $i'],
            ),
          ],
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            matchControllerProvider.overrideWith(() => botController),
            onlineMatchSessionProvider.overrideWith(() => onlineSession),
            matchmakingClientFactoryProvider.overrideWithValue(
              () => mmClient,
            ),
          ],
          child: const MaterialApp(
            home: MatchmakingScreen(initialOpponentName: 'Deniz'),
          ),
        ),
      );
      await tester.pump();

      mmClient.emit(
        MatchmakingNoOpponent(
          ticketId: 'ticket_srv_q',
          matchId: 'bot:srv_q_1234',
          issuedAt: 1700000000,
          soloQuestions: serverSoloQuestions,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1550));
      await tester.pump(const Duration(milliseconds: 500));
      // Ön izleme kartı sunucudan gelen ilk soruyu göstermelidir
      expect(find.text('Sunucu Sorusu 0'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 3050));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(MatchScreen), findsOneWidget);
      expect(botController.startMatchCalled, isTrue);
      expect(botController.startedWithQuestions, serverSoloQuestions);
      expect(
        botController.startedWithPreselectedQuestionId,
        serverSoloQuestions.first.id,
      );
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '4b. MatchmakingUnavailable veya Failed gelince bot maçı başlatmaz, bağlantı hatasıyla kapanır',
    (tester) async {
      for (final failureEvent in <MatchmakingEvent>[
        const MatchmakingUnavailable('content_unavailable'),
        const MatchmakingFailed('server_timeout'),
      ]) {
        final botController = FakeMatchController();
        final onlineSession = FakeOnlineMatchSession();
        final mmClient = FakeMatchmakingClient();

        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey(failureEvent.runtimeType.toString() + (failureEvent is MatchmakingFailed ? failureEvent.reason : '')),
            overrides: [
              matchControllerProvider.overrideWith(() => botController),
              onlineMatchSessionProvider.overrideWith(() => onlineSession),
              matchmakingClientFactoryProvider.overrideWithValue(
                () => mmClient,
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => ElevatedButton(
                    onPressed: () {
                      Navigator.of(ctx).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              const MatchmakingScreen(initialOpponentName: 'Deniz'),
                        ),
                      );
                    },
                    child: const Text('Go'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Go'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // Hata olayını tetikle
        mmClient.emit(failureEvent);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        // Maç ekranı başlatılmamış olmalı ve bağlantı uyarısı gösterilmeli
        expect(botController.startMatchCalled, isFalse);
        expect(onlineSession.startOnlineMatchCalled, isFalse);
        expect(find.byType(MatchScreen), findsNothing);
        expect(find.text(AppStrings.connectionLostNotice), findsOneWidget);
      }
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '5. ONLINE_MATCHMAKING=false (devre kesici) iken sunucuya hiç gitmeden min arama ve tanıtım süresiyle doğrudan botlu maça geçer',
    (tester) async {
      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      await tester.pumpWidget(
        _buildTestApp(
          botController: botController,
          onlineSession: onlineSession,
          matchmakingClient: mmClient,
          onlineEnabled: false,
          searchDuration: const Duration(milliseconds: 200),
          initialOpponentName: 'Zeynep',
        ),
      );
      await tester.pump();

      // Sunucu istemcisi hiç başlatılmamalı
      expect(mmClient.startCalled, isFalse);

      // searchDuration (200 ms) geçse bile min arama süresi (1500 ms) dolmadan rakip gösterilmez
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Zeynep'), findsNothing);
      expect(find.text(AppStrings.questionMark), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Zeynep'), findsOneWidget);
      expect(find.text(AppStrings.opponentFound), findsOneWidget);

      // 3500 ms tanıtım sonrası maça geçer
      await tester.pump(const Duration(milliseconds: 3550));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(MatchScreen), findsOneWidget);
      expect(botController.startMatchCalled, isTrue);
      expect(botController.startedWithOpponentName, 'Zeynep');
      expect(onlineSession.startOnlineMatchCalled, isFalse);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '6. MatchmakingMatched mesajında energy geldiğinde profileProvider enerjiyi anında günceller',
    (tester) async {
      final mmClient = FakeMatchmakingClient();
      final container = ProviderContainer(
        overrides: [
          matchmakingClientFactoryProvider.overrideWithValue(() => mmClient),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: MatchmakingScreen()),
        ),
      );
      await tester.pump();

      // Başlangıçta enerji 5
      container
          .read(profileProvider.notifier)
          .updateEnergy(const EnergyState(enabled: true, current: 5, max: 5));
      expect(container.read(profileProvider).energy?.current, 5);

      // Sunucudan matched mesajı ve güncel enerji (4) gelir
      mmClient.emit(
        const MatchmakingMatched(
          matchId: 'match_999',
          opponentName: 'Ahmet',
          opponentFrame: 'gold',
          energy: MatchedEnergyInfo(
            current: 4,
            max: 5,
            nextEnergyAtMs: 1729556400000,
          ),
          serverNowMs: 1729555200000,
        ),
      );
      await tester.pump();

      // Profil durumu anında 4'e güncellenmeli
      final profile = container.read(profileProvider);
      expect(profile.energy, isNotNull);
      expect(profile.energy!.current, 4);
      expect(profile.energy!.max, 5);
      expect(profile.energy!.nextEnergyAtMs, 1729556400000);
      expect(profile.serverNowMs, 1729555200000);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    'İpucu kartı: initState içinde bir kez seçilir ve ekran rebuild olduğunda değişmez',
    (tester) async {
      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      await tester.pumpWidget(
        _buildTestApp(
          botController: botController,
          onlineSession: onlineSession,
          matchmakingClient: mmClient,
          searchDuration: const Duration(seconds: 30),
        ),
      );
      await tester.pump();

      final tipCardFinder = find.byType(MatchTipCard);
      expect(tipCardFinder, findsOneWidget);
      final tipBefore = tester.widget<MatchTipCard>(tipCardFinder).tip;
      expect(tipBefore, isNotEmpty);

      // Nokta animasyonunun tetiklediği setState rebuild'leri
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 350));

      final tipAfter = tester.widget<MatchTipCard>(tipCardFinder).tip;
      expect(tipAfter, equals(tipBefore));
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '7. Yığın boşken (canPop == false) Vazgeç butonuna basılınca siyah ekran yerine MainShell\'e döner',
    (tester) async {
      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            matchControllerProvider.overrideWith(() => botController),
            onlineMatchSessionProvider.overrideWith(() => onlineSession),
            matchmakingClientFactoryProvider.overrideWithValue(() => mmClient),
            onlineMatchmakingEnabledProvider.overrideWithValue(true),
          ],
          child: const MaterialApp(
            home: MatchmakingScreen(),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(MatchmakingScreen), findsOneWidget);

      // canPop == false iken Vazgeç'e bas
      await tester.tap(find.widgetWithText(SecondaryButton, AppStrings.cancel));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Siyah ekran oluşmaz, MainShell açılır
      expect(find.byType(MatchmakingScreen), findsNothing);
      expect(find.byType(MainShell), findsOneWidget);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '8. Sistem geri hareketi (PopScope) tetiklendiğinde _cancelAndExit çalışır, client iptal edilir ve ekran kapanır',
    (tester) async {
      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      // Üstte bir sayfa var gibi push edilmiş MaterialApp
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            matchControllerProvider.overrideWith(() => botController),
            onlineMatchSessionProvider.overrideWith(() => onlineSession),
            matchmakingClientFactoryProvider.overrideWithValue(() => mmClient),
            onlineMatchmakingEnabledProvider.overrideWithValue(true),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const MatchmakingScreen()),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(MatchmakingScreen), findsOneWidget);

      // Sistem geri hareketini simüle et
      final didPop = await tester.binding.handlePopRoute();
      expect(didPop, isTrue);
      await tester.pump();
      await tester.pumpAndSettle();

      expect(mmClient.cancelCalled, isTrue);
      expect(find.byType(MatchmakingScreen), findsNothing);
      expect(find.text('Open'), findsOneWidget);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '17. Sol avatar vine çerçeveli, sağ "?" veya klasik/görsel çerçeveliyken VS iki avatarın merkezine eşit uzaklıktadır ve 360 dp altında taşmaz',
    (tester) async {
      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // textScale 1.3 ve 360 dp genişlik altında test et
      await tester.pumpWidget(
        _buildTestApp(
          botController: botController,
          onlineSession: onlineSession,
          matchmakingClient: mmClient,
          textScale: 1.3,
          profileState: const ProfileState(
            nickname: 'Arif',
            equippedFrame: 'vine',
          ),
        ),
      );
      await tester.pump();

      // Taşma (overflow) hatası yok
      expect(tester.takeException(), isNull);

      // 1. Sol vine, sağ "?" yer tutucu
      var vsCenter = tester.getCenter(find.text(AppStrings.vs));
      var leftCenter = tester.getCenter(find.byType(PlayerAvatar).first);
      var rightCenter = tester.getCenter(find.byType(PlayerAvatar).last);

      var leftDist = (vsCenter.dx - leftCenter.dx).abs();
      var rightDist = (rightCenter.dx - vsCenter.dx).abs();
      expect((leftDist - rightDist).abs(), lessThanOrEqualTo(1.0));
      expect((leftCenter.dy - vsCenter.dy).abs(), lessThanOrEqualTo(1.0));
      expect((rightCenter.dy - vsCenter.dy).abs(), lessThanOrEqualTo(1.0));

      // 2. Rakip bulundu: klasik çerçeveli
      mmClient.emit(
        const MatchmakingMatched(
          matchId: 'm1',
          opponentName: 'M-1234',
          opponentFrame: 'classic',
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);

      vsCenter = tester.getCenter(find.text(AppStrings.vs));
      leftCenter = tester.getCenter(find.byType(PlayerAvatar).first);
      rightCenter = tester.getCenter(find.byType(PlayerAvatar).last);

      leftDist = (vsCenter.dx - leftCenter.dx).abs();
      rightDist = (rightCenter.dx - vsCenter.dx).abs();
      expect((leftDist - rightDist).abs(), lessThanOrEqualTo(1.0));
      expect((leftCenter.dy - vsCenter.dy).abs(), lessThanOrEqualTo(1.0));
      expect((rightCenter.dy - vsCenter.dy).abs(), lessThanOrEqualTo(1.0));

      // 3. Rakip bulundu: görsel çerçeveli (ör. gear)
      mmClient.emit(
        const MatchmakingMatched(
          matchId: 'm2',
          opponentName: 'M-5678',
          opponentFrame: 'gear',
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);

      vsCenter = tester.getCenter(find.text(AppStrings.vs));
      leftCenter = tester.getCenter(find.byType(PlayerAvatar).first);
      rightCenter = tester.getCenter(find.byType(PlayerAvatar).last);

      leftDist = (vsCenter.dx - leftCenter.dx).abs();
      rightDist = (rightCenter.dx - vsCenter.dx).abs();
      expect((leftDist - rightDist).abs(), lessThanOrEqualTo(1.0));
      expect((leftCenter.dy - vsCenter.dy).abs(), lessThanOrEqualTo(1.0));
      expect((rightCenter.dy - vsCenter.dy).abs(), lessThanOrEqualTo(1.0));
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '18. Tanıtım anında Vazgeç butonu ve üst kapat butonu gizlenir, sistem geri tuşu engellenir',
    (tester) async {
      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            matchControllerProvider.overrideWith(() => botController),
            onlineMatchSessionProvider.overrideWith(() => onlineSession),
            matchmakingClientFactoryProvider.overrideWithValue(() => mmClient),
            onlineMatchmakingEnabledProvider.overrideWithValue(true),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const MatchmakingScreen(initialOpponentName: 'Deniz'),
                      ),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(MatchmakingScreen), findsOneWidget);

      // Arama aşamasında: Vazgeç butonu ve kapat butonu görünür, aktiftir
      expect(find.widgetWithText(SecondaryButton, AppStrings.cancel), findsOneWidget);
      expect(find.byType(AppIconButton), findsOneWidget);

      // Rakip bulundu
      mmClient.emit(
        const MatchmakingMatched(
          matchId: 'match_test_reveal',
          opponentName: 'Deniz',
        ),
      );
      await tester.pump();

      // Min arama süresini ilerlet ve tanıtımı başlat
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text(AppStrings.opponentFound), findsOneWidget);

      // Tanıtım aşamasında: Vazgeç butonu ve üst kapat butonu GİZLENMİŞTİR
      expect(find.widgetWithText(SecondaryButton, AppStrings.cancel), findsNothing);
      expect(find.byType(AppIconButton), findsNothing);

      // Sistem geri hareketini (PopScope) tetikle: canPop false ve _isOpponentFound true olduğu için ekran kapanmamalıdır
      await tester.binding.handlePopRoute();
      await tester.pump();

      expect(mmClient.cancelCalled, isFalse);
      expect(find.byType(MatchmakingScreen), findsOneWidget);

      // 3.5 sn tanıtım tamamlanınca maça geçer
      await tester.pump(const Duration(milliseconds: 3500));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(MatchScreen), findsOneWidget);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '19. Rakip bulundu durumunda MatchTipCard yumuşak solma ile kaldırılır (findsNothing) ve "Birazdan başlıyoruz" hiçbir durumda görünmez',
    (tester) async {
      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      await tester.pumpWidget(
        _buildTestApp(
          botController: botController,
          onlineSession: onlineSession,
          matchmakingClient: mmClient,
          initialOpponentName: 'Deniz',
          random: math.Random(1),
        ),
      );
      await tester.pump();

      // 1. Arama Durumu: İpucu kartı var, "Birazdan başlıyoruz" YOK
      expect(find.byType(MatchTipCard), findsOneWidget);
      expect(find.text('Birazdan başlıyoruz'), findsNothing);

      // Rakip bulundu
      mmClient.emit(
        const MatchmakingMatched(
          matchId: 'match_19',
          opponentName: 'Deniz',
        ),
      );
      await tester.pump();

      // Min arama süresini tamamla ve tanıtımı başlat
      await tester.pump(const Duration(milliseconds: 1550));
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text(AppStrings.opponentFound), findsOneWidget);

      // 2. Bulundu Durumu: MatchTipCard kaldırılmıştır (findsNothing), "Birazdan başlıyoruz" yine YOK
      expect(find.byType(MatchTipCard), findsNothing);
      expect(find.text('Birazdan başlıyoruz'), findsNothing);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '20. Rakip bulundu durumunda "Sen" ve rakip adı ortak taban çizgisinde aynı dikey hizadadır, klasik çerçevede boşluk hesaplanan sabite uygundur',
    (tester) async {
      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      await tester.pumpWidget(
        _buildTestApp(
          botController: botController,
          onlineSession: onlineSession,
          matchmakingClient: mmClient,
          profileState: const ProfileState(
            nickname: 'Ahmet',
            equippedFrame: 'classic',
          ),
        ),
      );
      await tester.pump();

      mmClient.emit(
        const MatchmakingMatched(
          matchId: 'match_20_classic',
          opponentName: 'M-1234',
          opponentFrame: 'classic',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1550));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text(AppStrings.you), findsOneWidget);
      expect(find.text('M-1234'), findsOneWidget);

      final classicSenTop = tester.getTopLeft(find.text(AppStrings.you));
      final classicOppTop = tester.getTopLeft(find.text('M-1234'));

      // İki isim ortak taban çizgisinde tam aynı dikey hizadadır
      expect((classicSenTop.dy - classicOppTop.dy).abs(), lessThanOrEqualTo(0.5));

      // Klasik çerçevede avatar alt kenarı ile isim arası mesafe: tam AppDimens.matchmakingNameGap (8 dp)
      final leftAvatarCenter = tester.getCenter(find.byType(PlayerAvatar).first);
      final avatarCircleBottom = leftAvatarCenter.dy + (AppDimens.avatarSearch / 2.0);
      final classicGap = classicSenTop.dy - avatarCircleBottom;
      expect((classicGap - AppDimens.matchmakingNameGap).abs(), lessThanOrEqualTo(0.5));
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '21. Görsel çerçevede (vine) ad ile avatar arası boşluk klasik çerçeveye göre daha geniştir',
    (tester) async {
      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      await tester.pumpWidget(
        _buildTestApp(
          botController: botController,
          onlineSession: onlineSession,
          matchmakingClient: mmClient,
          profileState: const ProfileState(
            nickname: 'Ahmet',
            equippedFrame: 'vine',
          ),
        ),
      );
      await tester.pump();

      mmClient.emit(
        const MatchmakingMatched(
          matchId: 'match_21_vine',
          opponentName: 'M-5678',
          opponentFrame: 'classic',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1550));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text(AppStrings.you), findsOneWidget);
      expect(find.text('M-5678'), findsOneWidget);

      final vineSenTop = tester.getTopLeft(find.text(AppStrings.you));
      final vineOppTop = tester.getTopLeft(find.text('M-5678'));

      // İki isim ortak taban çizgisinde tam aynı dikey hizadadır
      expect((vineSenTop.dy - vineOppTop.dy).abs(), lessThanOrEqualTo(0.5));

      // Sarmaşık çerçevede boşluk: çerçevenin taşma payı + AppDimens.matchmakingNameGap
      final vineAvatarCenter = tester.getCenter(find.byType(PlayerAvatar).first);
      final vineCircleBottom = vineAvatarCenter.dy + (AppDimens.avatarSearch / 2.0);
      final vineGap = vineSenTop.dy - vineCircleBottom;
      final vineOverflow = VisualFrameRegistry.getFrameOverflow(
        avatarSize: AppDimens.avatarSearch,
        frameId: 'vine',
      );
      final expectedVineGap = vineOverflow + AppDimens.matchmakingNameGap;

      expect((vineGap - expectedVineGap).abs(), lessThanOrEqualTo(0.5));
      expect(vineGap, greaterThan(AppDimens.matchmakingNameGap));
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '22. Avatar satırının dikey konumu (dy) arama ve bulundu durumlarında yukarı kayarak soru kartına yer açar',
    (tester) async {
      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      await tester.pumpWidget(
        _buildTestApp(
          botController: botController,
          onlineSession: onlineSession,
          matchmakingClient: mmClient,
          initialOpponentName: 'Deniz',
          random: math.Random(1),
        ),
      );
      await tester.pump();

      // Arama aşamasındaki avatar ve başlık dikey konumu
      final searchAvatarTop = tester.getTopLeft(find.byType(PlayerAvatar).first).dy;
      final searchTitleTop = tester.getTopLeft(find.text(AppStrings.searchingOpponent)).dy;

      // Rakip bulundu
      mmClient.emit(
        const MatchmakingMatched(
          matchId: 'match_22',
          opponentName: 'Deniz',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1550));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text(AppStrings.opponentFound), findsOneWidget);

      // Bulundu aşamasındaki avatar ve başlık dikey konumu
      final foundAvatarTop = tester.getTopLeft(find.byType(PlayerAvatar).first).dy;
      final foundTitleTop = tester.getTopLeft(find.text(AppStrings.opponentFound)).dy;

      // Tasarım gereği avatarlar ve başlık soru kartına yer açmak için yumuşakça yukarı kaymıştır
      expect(foundAvatarTop, lessThan(searchAvatarTop));
      expect(foundTitleTop, lessThan(searchTitleTop));
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '23. Çevrim içi eşleşmede matched gelince arama süresi bitmeden vazgeç kilitlenir ve PopScope engellenir',
    (tester) async {
      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            matchControllerProvider.overrideWith(() => botController),
            onlineMatchSessionProvider.overrideWith(() => onlineSession),
            matchmakingClientFactoryProvider.overrideWithValue(() => mmClient),
            onlineMatchmakingEnabledProvider.overrideWithValue(true),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () {
                  Navigator.of(ctx).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          const MatchmakingScreen(initialOpponentName: 'Deniz'),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Arama aşamasında: buton aktiftir
      var cancelButton = tester.widget<SecondaryButton>(
        find.widgetWithText(SecondaryButton, AppStrings.cancel),
      );
      expect(cancelButton.onPressed, isNotNull);

      // Sunucudan matched gelir (minimum 1500 ms arama süresi bitmedi!)
      mmClient.emit(
        const MatchmakingMatched(
          matchId: 'match_lock_test',
          opponentName: 'Deniz',
        ),
      );
      await tester.pump();

      // Henüz arama aşamasında ("?" görünüyor, henüz tanıtım başlamadı)
      expect(find.text(AppStrings.questionMark), findsOneWidget);

      // BUTON KİLİTLENMİŞTİR: onPressed null, görsel olarak soluk (opacity 0.5)
      cancelButton = tester.widget<SecondaryButton>(
        find.widgetWithText(SecondaryButton, AppStrings.cancel),
      );
      expect(cancelButton.onPressed, isNull);

      final animatedOpacity = tester.widget<AnimatedOpacity>(
        find.ancestor(
          of: find.widgetWithText(SecondaryButton, AppStrings.cancel),
          matching: find.byType(AnimatedOpacity),
        ).first,
      );
      expect(animatedOpacity.opacity, 0.5);

      // Butona dokunulsa bile iptal tetiklenmez
      await tester.tap(find.widgetWithText(SecondaryButton, AppStrings.cancel), warnIfMissed: false);
      await tester.pump();
      expect(mmClient.cancelCalled, isFalse);
      expect(find.byType(MatchmakingScreen), findsOneWidget);

      // PopScope (sistem geri) tetiklense bile ekran kapanmaz
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(MatchmakingScreen), findsOneWidget);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '24. Bot maçında arama bitene kadar vazgeç kilitlenmez ve basılınca ekran başarıyla kapanır',
    (tester) async {
      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            matchControllerProvider.overrideWith(() => botController),
            onlineMatchSessionProvider.overrideWith(() => onlineSession),
            matchmakingClientFactoryProvider.overrideWithValue(() => mmClient),
            onlineMatchmakingEnabledProvider.overrideWithValue(false),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () {
                  Navigator.of(ctx).push(
                    MaterialPageRoute(
                      builder: (_) => const MatchmakingScreen(
                        searchDuration: Duration(milliseconds: 3000),
                        initialOpponentName: 'Deniz',
                      ),
                    ),
                  );
                },
                child: const Text('OpenBot'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('OpenBot'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Bot arama aşamasında: buton kilitli DEĞİLDİR, aktiftir
      final botCancelButton = tester.widget<SecondaryButton>(
        find.widgetWithText(SecondaryButton, AppStrings.cancel),
      );
      expect(botCancelButton.onPressed, isNotNull);

      // Bot maçında vazgeç basılınca ekran başarıyla kapanır
      await tester.tap(find.widgetWithText(SecondaryButton, AppStrings.cancel));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(MatchmakingScreen), findsNothing);
      expect(find.text('OpenBot'), findsOneWidget);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '25a. Online maçta firstQuestion gelirse Soru Kartı 1. TUR KATEGORİSİ ile gösterilir',
    (tester) async {
      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      await tester.pumpWidget(
        _buildTestApp(
          botController: botController,
          onlineSession: onlineSession,
          matchmakingClient: mmClient,
          initialOpponentName: 'Deniz',
          random: math.Random(1),
        ),
      );
      await tester.pump();

      mmClient.emit(
        const MatchmakingMatched(
          matchId: 'match_with_q',
          opponentName: 'Deniz',
          firstQuestion: FirstQuestionPreview(
            id: 'q_preview_1',
            text: 'Afrika Ülkeleri',
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1550));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text(AppStrings.opponentFound), findsOneWidget);
      expect(find.byKey(const ValueKey('first_question_card')), findsOneWidget);
      // "1. TUR KATEGORİSİ" rozeti kaldırılmıştır, yalnızca kategori metni görünür
      expect(find.text(AppStrings.firstRoundCategory), findsNothing);
      expect(find.text('Afrika Ülkeleri'), findsOneWidget);

      // İlerleme çubuğu da görünür ve 14 dp yüksekliktedir
      expect(find.byKey(const ValueKey('matchmaking_progress_bar')), findsOneWidget);
      final barSize = tester.getSize(find.byKey(const ValueKey('matchmaking_progress_bar')));
      expect(barSize.height, 14.0);

      // 3.5 sn tanıtım tamamlanınca maça geçer
      await tester.pump(const Duration(milliseconds: 3550));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(MatchScreen), findsOneWidget);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '25b. Online maçta firstQuestion gelmezse (null) soru kartı HİÇ GÖSTERİLMEZ ve maça sorunsuz geçer',
    (tester) async {
      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      await tester.pumpWidget(
        _buildTestApp(
          botController: botController,
          onlineSession: onlineSession,
          matchmakingClient: mmClient,
          initialOpponentName: 'Deniz',
          random: math.Random(1),
        ),
      );
      await tester.pump();

      mmClient.emit(
        const MatchmakingMatched(
          matchId: 'match_no_q',
          opponentName: 'Deniz',
          firstQuestion: null,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1550));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text(AppStrings.opponentFound), findsOneWidget);
      // firstQuestion null olduğu için soru kartı HİÇ GÖSTERİLMEZ
      expect(find.byKey(const ValueKey('first_question_card')), findsNothing);
      expect(find.text(AppStrings.firstRoundCategory), findsNothing);

      // İlerleme çubuğu yine gösterilir ve akış maça sorunsuz geçer
      expect(find.byKey(const ValueKey('matchmaking_progress_bar')), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 3550));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(MatchScreen), findsOneWidget);
      expect(onlineSession.startOnlineMatchCalled, isTrue);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '26. 360 dp ekranda ve textScale 1.3 iken 3 satırlı uzun kategori metni taşma yapmaz (zero overflow)',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      await tester.pumpWidget(
        _buildTestApp(
          botController: botController,
          onlineSession: onlineSession,
          matchmakingClient: mmClient,
          textScale: 1.3,
          initialOpponentName: 'Deniz',
        ),
      );
      await tester.pump();

      mmClient.emit(
        const MatchmakingMatched(
          matchId: 'match_overflow_test',
          opponentName: 'Deniz',
          firstQuestion: FirstQuestionPreview(
            id: 'q_long',
            text: "Güneydoğu Anadolu Bölgesi'ndeki Tarihi ve Turistik Mekanlar",
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1550));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text(AppStrings.opponentFound), findsOneWidget);
      expect(find.byKey(const ValueKey('first_question_card')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '27. Ekran 1 (Arama) sol avatarın altında kullanıcının adı görünür; Ekran 2 (Bulundu) Sen olarak değişir ve rakip adı görünür',
    (tester) async {
      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      await tester.pumpWidget(
        _buildTestApp(
          botController: botController,
          onlineSession: onlineSession,
          matchmakingClient: mmClient,
          profileState: const ProfileState(
            nickname: 'Canan',
            equippedFrame: 'classic',
          ),
          initialOpponentName: 'M-1234',
        ),
      );
      await tester.pump();

      // Ekran 1 (Arama): Kendi kullanıcı adımız ("Canan") sol avatarın altında görünür
      expect(find.text('Canan'), findsOneWidget);
      expect(find.text(AppStrings.you), findsNothing);
      expect(find.text('M-1234'), findsNothing);
      expect(find.text(AppStrings.questionMark), findsOneWidget);

      mmClient.emit(
        const MatchmakingMatched(
          matchId: 'match_names_test',
          opponentName: 'M-1234',
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1550));
      await tester.pump(const Duration(milliseconds: 400));

      // Ekran 2 (Bulundu): Kendi adımız "Sen"e dönüşür, sağda ise rakibin adı ("M-1234") görünür
      expect(find.text(AppStrings.you), findsOneWidget);
      expect(find.text('Canan'), findsNothing);
      expect(find.text('M-1234'), findsOneWidget);
      expect(find.text(AppStrings.questionMark), findsNothing);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '28. Eşleşme ekranı: bulundu durumunda başlık avatarların üstünde, soru kartı dikey ortada, etiket üstte ve arama durumu korunur',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      await tester.pumpWidget(
        _buildTestApp(
          botController: botController,
          onlineSession: onlineSession,
          matchmakingClient: mmClient,
          initialOpponentName: 'Deniz',
          random: math.Random(1),
        ),
      );
      await tester.pump();

      // 1) Arama durumu:
      // Başlık ("Rakip aranıyor...") avatarların ALTINDADIR
      final searchTitleTop = tester.getTopLeft(find.text(AppStrings.searchingOpponent)).dy;
      final searchAvatarsBottom = tester.getBottomLeft(find.byType(PlayerAvatar).first).dy;
      expect(searchTitleTop, greaterThan(searchAvatarsBottom));

      // Uygun dikey alan = Üst barın alt kenarı (topBarBottom) ile İpucu kartının üst kenarı (tipCardTop) arası
      final topBarBottom = tester.getBottomLeft(find.byType(AppIconButton)).dy;
      final tipCardTop = tester.getTopLeft(find.byKey(const ValueKey('matchmaking_tip_card'))).dy;
      final eligibleCenterY = (topBarBottom + tipCardTop) / 2.0;

      final groupTop = tester.getTopLeft(find.byKey(const ValueKey('matchmaking_group'))).dy;
      final groupBottom = tester.getBottomLeft(find.byKey(const ValueKey('matchmaking_group'))).dy;
      final groupCenterY = (groupTop + groupBottom) / 2.0;

      // Grup dikey merkezi, uygun alan merkezine ±10 dp yakınlıktadır (ipucu kartının 1 veya 2 satır olmasına göre ±1.5 dp esneklik)
      expect((groupCenterY - eligibleCenterY).abs(), lessThanOrEqualTo(10.0));

      // 2) Eşleşme bulundu: geçiş başlar
      mmClient.emit(
        const MatchmakingMatched(
          matchId: 'match_test_28',
          opponentName: 'Deniz',
          firstQuestion: FirstQuestionPreview(
            id: 'q_28',
            text: 'Müzik Enstrümanları',
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1550));

      // Geçiş animasyonunun ara anı (200 ms) - geçiş sırasında sıfır overflow
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);

      // Geçiş tamamlanır (toplam 400 ms <= 500 ms)
      await tester.pump(const Duration(milliseconds: 200));

      // 3) Bulundu durumu:
      // a) "Rakip bulundu!" başlığı avatarların ÜSTÜNDEDİR
      final foundTitleTop = tester.getTopLeft(find.text(AppStrings.opponentFound)).dy;
      final foundAvatarTop = tester.getTopLeft(find.byType(PlayerAvatar).first).dy;
      expect(foundTitleTop, lessThan(foundAvatarTop));

      // b) İsim satırları ("Sen" ve "Deniz") aynı dikey taban çizgisindedir
      final senTop = tester.getTopLeft(find.text(AppStrings.you)).dy;
      final oppTop = tester.getTopLeft(find.text('Deniz')).dy;
      expect((senTop - oppTop).abs(), lessThanOrEqualTo(1.0));

      // c) Soru kartının hemen üstünde "İlk soru" etiketi yer alır ve ortak stili kullanır
      final labelFinder = find.text(AppStrings.firstQuestionLabel);
      expect(labelFinder, findsOneWidget);
      final labelWidget = tester.widget<Text>(labelFinder);
      expect(labelWidget.style, equals(AppTextStyles.questionPreviewLabel));
      expect(labelWidget.style?.fontSize, AppDimens.questionPreviewLabelFontSize);
      expect(labelWidget.style?.color, AppColors.questionPreviewLabel);
      final labelBottom = tester.getBottomLeft(labelFinder).dy;
      final cardTop = tester.getTopLeft(find.byKey(const ValueKey('first_question_card'))).dy;
      expect(labelBottom, lessThan(cardTop));
      expect(cardTop - labelBottom, closeTo(AppDimens.space6, 0.5));

      // d) Soru kartı bloğunun dikey merkezi, avatarların altı ile ilerleme çubuğunun üstü arasındaki alanın merkezine ±8 dp yakındır
      final avatarsBottom = tester.getBottomLeft(find.byKey(const ValueKey('matchmaking_avatars_group'))).dy;
      final progressBarTop = tester.getTopLeft(find.byKey(const ValueKey('matchmaking_progress_bar'))).dy;
      final betweenCenterY = (avatarsBottom + progressBarTop) / 2.0;

      final cardBlockTop = tester.getTopLeft(find.byKey(const ValueKey('first_question_card_block'))).dy;
      final cardBlockBottom = tester.getBottomLeft(find.byKey(const ValueKey('first_question_card_block'))).dy;
      final cardBlockCenterY = (cardBlockTop + cardBlockBottom) / 2.0;

      expect((cardBlockCenterY - betweenCenterY).abs(), lessThanOrEqualTo(8.0));

      // Soru kartı ve ilerleme çubuğu görünür
      expect(find.byKey(const ValueKey('first_question_card')), findsOneWidget);
      expect(find.byKey(const ValueKey('matchmaking_progress_bar')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  testWidgets(
    '29. 360x640 ekranda ve textScale 1.3 iken geçiş ve yerleşimde hiçbir taşma olmaz',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final botController = FakeMatchController();
      final onlineSession = FakeOnlineMatchSession();
      final mmClient = FakeMatchmakingClient();

      await tester.pumpWidget(
        _buildTestApp(
          botController: botController,
          onlineSession: onlineSession,
          matchmakingClient: mmClient,
          textScale: 1.3,
          initialOpponentName: 'Deniz',
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);

      mmClient.emit(
        const MatchmakingMatched(
          matchId: 'match_test_29',
          opponentName: 'Deniz',
          firstQuestion: FirstQuestionPreview(
            id: 'q_29',
            text: 'Uzun Kategori Başlığı Test Metni',
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1550));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text(AppStrings.opponentFound), findsOneWidget);
      expect(find.byKey(const ValueKey('first_question_card')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );
}
