import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/widgets/answer_bubble.dart';
import 'package:app/core/widgets/match_card.dart';
import 'package:app/core/widgets/result_badge.dart';
import 'package:app/features/game/application/match_controller.dart';
import 'package:app/features/game/application/match_history_provider.dart';
import 'package:app/features/game/application/match_providers.dart';
import 'package:app/features/game/application/match_ui_state.dart';
import 'package:app/features/game/application/objection_provider.dart';
import 'package:app/features/game/data/local_match_history_repository.dart';
import 'package:app/features/game/data/local_objection_repository.dart';
import 'package:app/features/game/data/objection_api_client.dart';
import 'package:app/features/game/domain/history/match_history_entry.dart';
import 'package:app/features/game/domain/match/match_events.dart';
import 'package:app/features/game/domain/match/match_state.dart';
import 'package:app/features/game/domain/objection/objection.dart';
import 'package:app/features/game/domain/text_filter.dart';
import 'package:app/features/game/presentation/match_end_view.dart';
import 'package:app/features/home/presentation/home_screen.dart';
import 'package:app/features/match_detail/presentation/match_detail_screen.dart';

class CensoringTestFilter implements TextFilter {
  const CensoringTestFilter();
  @override
  String apply(String text) {
    if (text == 'kufur') return '***';
    return text;
  }
}

class _RecordedObjectionCall {
  final String questionId;
  final String word;
  final ObjectionType type;
  final Map<String, String> requestBody;

  const _RecordedObjectionCall({
    required this.questionId,
    required this.word,
    required this.type,
    required this.requestBody,
  });
}

class _FakeObjectionApiClient implements ObjectionApiClient {
  final List<_RecordedObjectionCall> calls = [];
  ObjectionSubmitResult nextResult = const ObjectionSubmitSuccess();

  @override
  Future<ObjectionSubmitResult> submitObjection({
    required String questionId,
    required String word,
    required ObjectionType type,
  }) async {
    calls.add(
      _RecordedObjectionCall(
        questionId: questionId,
        word: word,
        type: type,
        requestBody: HttpObjectionApiClient.buildRequestBody(
          questionId: questionId,
          word: word,
          type: type,
        ),
      ),
    );
    return nextResult;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  late LocalObjectionRepository objectionRepo;
  late LocalMatchHistoryRepository historyRepo;
  late _FakeObjectionApiClient fakeApiClient;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    objectionRepo = LocalObjectionRepository(prefs: prefs);
    fakeApiClient = _FakeObjectionApiClient();
    historyRepo = LocalMatchHistoryRepository(
      prefs: prefs,
      objectionRepository: objectionRepo,
    );
  });

  Widget createDetailTestWidget({
    required MatchHistoryEntry match,
    TextFilter textFilter = const PassthroughTextFilter(),
    ObjectionApiClient? apiClient,
  }) {
    return ProviderScope(
      overrides: [
        objectionRepositoryProvider.overrideWithValue(objectionRepo),
        objectionApiClientProvider.overrideWithValue(apiClient ?? fakeApiClient),
        matchHistoryRepositoryProvider.overrideWithValue(historyRepo),
        textFilterProvider.overrideWithValue(textFilter),
      ],
      child: MaterialApp(
        home: MatchDetailScreen(match: match),
      ),
    );
  }

  MatchHistoryEntry createSampleMatch({
    String id = 'test_match_1',
    String? matchId,
    String opponentName = 'Zeynep',
    int myScore = 2,
    int opponentScore = 1,
    MatchResult result = MatchResult.win,
    MatchEndType endType = MatchEndType.normal,
    MatchEndReason? endReason,
    String? forfeitedPlayerId,
    List<RoundRecord>? rounds,
    List<String>? questionTexts,
    bool isFinal = true,
    bool isFriendly = false,
  }) {
    final sampleRounds = rounds ??
        [
          // Tur 1: Kazandım
          const RoundRecord(
            questionId: 'q1',
            starterPlayerId: 'me',
            winnerId: 'me',
            reason: RoundEndReason.timeout,
            attempts: [
              TurnAttempt(
                playerId: 'me',
                rawInput: 'Ispanak',
                resultType: AttemptResultType.correct,
                nowMs: 1000,
              ),
              TurnAttempt(
                playerId: 'bot',
                rawInput: 'Pırasa',
                resultType: AttemptResultType.correct,
                nowMs: 2000,
              ),
            ],
          ),
          // Tur 2: Kaybettim
          const RoundRecord(
            questionId: 'q2',
            starterPlayerId: 'bot',
            winnerId: 'bot',
            reason: RoundEndReason.timeout,
            attempts: [
              TurnAttempt(
                playerId: 'bot',
                rawInput: 'Almanya',
                resultType: AttemptResultType.correct,
                nowMs: 3000,
              ),
              TurnAttempt(
                playerId: 'me',
                rawInput: 'Amerika',
                resultType: AttemptResultType.wrong,
                nowMs: 4000,
              ),
            ],
          ),
          // Tur 3: Kazandım
          const RoundRecord(
            questionId: 'q3',
            starterPlayerId: 'me',
            winnerId: 'me',
            reason: RoundEndReason.timeout,
            attempts: [
              TurnAttempt(
                playerId: 'me',
                rawInput: 'Boğa',
                resultType: AttemptResultType.correct,
                nowMs: 5000,
              ),
              TurnAttempt(
                playerId: 'bot',
                rawInput: 'Baykuş',
                resultType: AttemptResultType.correct,
                nowMs: 6000,
              ),
              TurnAttempt(
                playerId: 'me',
                rawInput: 'Bülbül',
                resultType: AttemptResultType.correct,
                nowMs: 7000,
              ),
              TurnAttempt(
                playerId: 'bot',
                rawInput: 'Balık',
                resultType: AttemptResultType.correct,
                nowMs: 8000,
              ),
              TurnAttempt(
                playerId: 'me',
                rawInput: 'Börtlen',
                resultType: AttemptResultType.wrong,
                nowMs: 9000,
              ),
            ],
          ),
        ];

    return MatchHistoryEntry(
      id: id,
      matchId: matchId,
      opponentName: opponentName,
      finishedAtMs: 100000,
      myScore: myScore,
      opponentScore: opponentScore,
      result: result,
      endType: endType,
      endReason: endReason,
      forfeitedPlayerId: forfeitedPlayerId,
      roundRecords: sampleRounds,
      roundQuestionTexts: questionTexts ??
          const ['Kışlık sebzeler', 'G20 ülkeleri', 'B ile başlayan hayvanlar'],
      isFinal: isFinal,
      isFriendly: isFriendly,
    );
  }

  group('MatchDetailScreen - Özet Kartı ve Üst Bar', () {
    testWidgets('1. Üst bar başlığı ve geri ikonu doğru çizilir', (tester) async {
      final match = createSampleMatch();
      await tester.pumpWidget(createDetailTestWidget(match: match));

      expect(find.text(AppStrings.matchDetail), findsOneWidget);
      expect(find.bySemanticsLabel(AppStrings.back), findsOneWidget);
    });

    testWidgets('2. Özet kartı skor, oyuncu isimleri ve sonucu doğru gösterir', (tester) async {
      final match = createSampleMatch(
        opponentName: 'Zeynep',
        myScore: 2,
        opponentScore: 1,
        result: MatchResult.win,
      );
      await tester.pumpWidget(createDetailTestWidget(match: match));

      expect(find.text(AppStrings.you), findsOneWidget);
      expect(find.text('Zeynep'), findsOneWidget);
      expect(find.text('2 – 1'), findsOneWidget);
      expect(find.text(AppStrings.won), findsAtLeastNWidgets(1));
      expect(find.text(AppStrings.friendMatchNote), findsNothing);
    });

    testWidgets('2b. Arkadaş maçında (isFriendly: true) özet kartında "Arkadaş maçı" notu gösterilir, normal maçta gösterilmez', (tester) async {
      final friendlyMatch = createSampleMatch(
        opponentName: 'Can',
        myScore: 2,
        opponentScore: 0,
        result: MatchResult.win,
        isFriendly: true,
      );
      await tester.pumpWidget(createDetailTestWidget(match: friendlyMatch));

      expect(find.text(AppStrings.friendMatchNote), findsOneWidget);
      expect(find.text('Can'), findsOneWidget);
      expect(find.text('2 – 0'), findsOneWidget);
    });

    testWidgets('3. Terk edilen maçta terk notu görünür', (tester) async {
      final forfeitMatch = createSampleMatch(
        endType: MatchEndType.forfeit,
        result: MatchResult.win,
        forfeitedPlayerId: 'bot',
      );
      await tester.pumpWidget(createDetailTestWidget(match: forfeitMatch));

      expect(find.text(AppStrings.opponentLeftMatch), findsOneWidget);
    });

    testWidgets('3b. baglantiKoptu durumunda "Bağlantın koptu" notu görünür', (tester) async {
      final discMatch = createSampleMatch(
        endType: MatchEndType.forfeit,
        endReason: MatchEndReason.baglantiKoptu,
        result: MatchResult.lose,
        forfeitedPlayerId: 'me',
      );
      await tester.pumpWidget(createDetailTestWidget(match: discMatch));

      expect(find.text(AppStrings.yourConnectionLost), findsOneWidget);
    });

    testWidgets('3c. rakipBaglantiKoptu durumunda "Rakibin bağlantısı koptu" notu görünür', (tester) async {
      final oppDiscMatch = createSampleMatch(
        endType: MatchEndType.forfeit,
        endReason: MatchEndReason.rakipBaglantiKoptu,
        result: MatchResult.win,
        forfeitedPlayerId: 'bot',
      );
      await tester.pumpWidget(createDetailTestWidget(match: oppDiscMatch));

      expect(find.text(AppStrings.opponentConnectionLost), findsOneWidget);
    });

    testWidgets('3d. Ben maçı terk ettiğimde "Maçı terk ettin" notu görünür', (tester) async {
      final leaveMatch = createSampleMatch(
        endType: MatchEndType.forfeit,
        endReason: MatchEndReason.terk,
        result: MatchResult.lose,
        forfeitedPlayerId: 'me',
      );
      await tester.pumpWidget(createDetailTestWidget(match: leaveMatch));

      expect(find.text(AppStrings.youLeftMatch), findsOneWidget);
    });

    testWidgets('3e. isFinal=false olan baglantiKoptu durumunda "Skor, bağlantı kopmadan önceki duruma göredir." notu görünür', (tester) async {
      final tempMatch = createSampleMatch(
        endType: MatchEndType.forfeit,
        endReason: MatchEndReason.baglantiKoptu,
        result: MatchResult.lose,
        forfeitedPlayerId: 'me',
        isFinal: false,
      );
      await tester.pumpWidget(createDetailTestWidget(match: tempMatch));

      expect(find.text(AppStrings.yourConnectionLost), findsOneWidget);
      expect(find.text(AppStrings.scoreBeforeDisconnectNote), findsOneWidget);
    });

    testWidgets('3f. isFinal=true olan baglantiKoptu durumunda "Skor, bağlantı kopmadan önceki duruma göredir." notu GÖRÜNMEZ', (tester) async {
      final finalizedMatch = createSampleMatch(
        endType: MatchEndType.forfeit,
        endReason: MatchEndReason.baglantiKoptu,
        result: MatchResult.lose,
        forfeitedPlayerId: 'me',
        isFinal: true,
      );
      await tester.pumpWidget(createDetailTestWidget(match: finalizedMatch));

      expect(find.text(AppStrings.yourConnectionLost), findsOneWidget);
      expect(find.text(AppStrings.scoreBeforeDisconnectNote), findsNothing);
    });
  });

  group('MatchDetailScreen - Tur Kartları Başlangıç Durumu ve Açma/Kapama', () {
    testWidgets('4. Ekran açıldığında hiçbir tur açık değildir (tüm turlar kapalı gelir)', (tester) async {
      // Tur 1: Kazandım, Tur 2: Kaybettim, Tur 3: Kazandım
      final match = createSampleMatch();
      await tester.pumpWidget(createDetailTestWidget(match: match));
      await tester.pumpAndSettle();

      // Hiçbir turun içeriğindeki denemeler görünür olmamalıdır
      expect(find.text('Ispanak'), findsNothing);
      expect(find.text('Amerika'), findsNothing);
      expect(find.text('Börtlen'), findsNothing);

      // Kart başlıkları (tur özeti ve sorular) kapalıyken de görünür olmalıdır
      expect(find.textContaining('TUR 1 ·'), findsOneWidget);
      expect(find.textContaining('TUR 2 ·'), findsOneWidget);
      expect(find.textContaining('TUR 3 ·'), findsOneWidget);
      expect(find.text('Kışlık sebzeler'), findsOneWidget);
      expect(find.text('G20 ülkeleri'), findsOneWidget);
      expect(find.text('B ile başlayan hayvanlar'), findsOneWidget);
    });

    testWidgets('5. Özel durumlarda ve tek turlu maçlarda da başlangıçta tüm turlar kapalıdır', (tester) async {
      final singleRoundMatch = createSampleMatch(
        isFriendly: true,
        rounds: [
          const RoundRecord(
            questionId: 'q1',
            starterPlayerId: 'me',
            winnerId: 'me',
            reason: RoundEndReason.timeout,
            attempts: [
              TurnAttempt(
                playerId: 'me',
                rawInput: 'Cevap1',
                resultType: AttemptResultType.correct,
                nowMs: 1000,
              ),
            ],
          ),
        ],
        questionTexts: ['Soru 1'],
      );

      await tester.pumpWidget(createDetailTestWidget(match: singleRoundMatch));
      await tester.pumpAndSettle();

      // Tek tur olmasına ve arkadaş maçı olmasına rağmen başlangıçta içerik görünmemelidir
      expect(find.text('Cevap1'), findsNothing);
      expect(find.textContaining('TUR 1 ·'), findsOneWidget);
      expect(find.text('Soru 1'), findsOneWidget);
    });

    testWidgets('6. Ekran açıldığında hiçbir tur açık değil, bir tura dokununca açılıyor, tekrar dokununca kapanıyor', (tester) async {
      final match = createSampleMatch();
      await tester.pumpWidget(createDetailTestWidget(match: match));
      await tester.pumpAndSettle();

      // Başlangıçta hiçbir tur açık değil
      expect(find.text('Ispanak'), findsNothing);
      expect(find.text('Amerika'), findsNothing);
      expect(find.text('Börtlen'), findsNothing);

      // Tur 2 kartının başlığına dokun -> Açılır ve 'Amerika' görünür
      await tester.tap(find.textContaining('TUR 2'));
      await tester.pumpAndSettle();

      expect(find.text('Amerika'), findsOneWidget);
      expect(find.text('Ispanak'), findsNothing);
      expect(find.text('Börtlen'), findsNothing);

      // Tekrar dokunup kapat -> Kapanır ve 'Amerika' gizlenir
      await tester.tap(find.textContaining('TUR 2'));
      await tester.pumpAndSettle();

      expect(find.text('Amerika'), findsNothing);
      expect(find.text('Ispanak'), findsNothing);
      expect(find.text('Börtlen'), findsNothing);
    });

    testWidgets('7. Berabere ve yarım kalan tur etiketleri üst satırda doğru metinlerle çizilir', (tester) async {
      final neutralMatch = createSampleMatch(
        rounds: [
          const RoundRecord(
            questionId: 'q1',
            starterPlayerId: 'me',
            winnerId: null,
            reason: RoundEndReason.exhausted,
            attempts: [],
          ),
          const RoundRecord(
            questionId: 'q2',
            starterPlayerId: 'me',
            winnerId: null,
            reason: RoundEndReason.forfeit,
            attempts: [],
          ),
        ],
        questionTexts: ['Soru 1', 'Soru 2'],
      );

      await tester.pumpWidget(createDetailTestWidget(match: neutralMatch));
      await tester.pumpAndSettle();

      expect(find.textContaining(AppStrings.roundLabelDraw), findsOneWidget);
      expect(find.textContaining(AppStrings.roundLabelIncomplete), findsOneWidget);

      // Tur kartlarında ayrı ResultBadge yoktur; yalnızca üstteki özet kartında 1 adet ResultBadge vardır
      expect(find.byType(ResultBadge), findsOneWidget);
    });

    testWidgets('7b. Terk edilen turda winnerId rakip olsa bile tur etiketi "YARIM KALDI" olur ve maç sonucu "Kaybettin" kalır', (tester) async {
      final forfeitMatch = createSampleMatch(
        result: MatchResult.lose,
        endType: MatchEndType.forfeit,
        forfeitedPlayerId: 'me',
        myScore: 0,
        opponentScore: 1,
        rounds: [
          const RoundRecord(
            questionId: 'q1',
            starterPlayerId: 'me',
            winnerId: 'bot',
            reason: RoundEndReason.forfeit,
            attempts: [],
          ),
        ],
        questionTexts: ['Soru 1'],
      );

      await tester.pumpWidget(createDetailTestWidget(match: forfeitMatch));
      await tester.pumpAndSettle();

      // Tur etiketi YARIM KALDI olmalı ("KAYBETTİN" yazmamalı)
      expect(find.textContaining('TUR 1 · ${AppStrings.roundLabelIncomplete}'), findsOneWidget);
      expect(find.textContaining(AppStrings.roundLabelLost), findsNothing);

      // Üst özet kartında maç sonucu "Kaybettin" ve "Maçı terk ettin" olarak kalmalıdır
      expect(find.text('Kaybettin'), findsOneWidget);
      expect(find.text(AppStrings.youLeftMatch), findsOneWidget);
    });
  });

  group('MatchDetailScreen - Denemeler ve İtiraz Kutusu', () {
    testWidgets('8. Turda hiç deneme yoksa "Bu turda deneme yok" yazar', (tester) async {
      final emptyRoundMatch = createSampleMatch(
        rounds: [
          const RoundRecord(
            questionId: 'q1',
            starterPlayerId: 'me',
            winnerId: 'me',
            reason: RoundEndReason.forfeit,
            attempts: [],
          ),
        ],
        questionTexts: ['Soru 1'],
      );

      await tester.pumpWidget(createDetailTestWidget(match: emptyRoundMatch));
      await tester.pumpAndSettle();

      // Başlangıçta tur kapalıdır
      expect(find.text(AppStrings.noAttemptsInRound), findsNothing);

      // Tur 1 kartına dokunup aç
      await tester.tap(find.textContaining('TUR 1'));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.noAttemptsInRound), findsOneWidget);
    });

    testWidgets('8b. Boş metinli deneme içeren kayıt ekranda balon ve itiraz kutusu üretmez', (tester) async {
      final emptyAttemptMatch = createSampleMatch(
        rounds: [
          const RoundRecord(
            questionId: 'q1',
            starterPlayerId: 'me',
            winnerId: 'bot',
            reason: RoundEndReason.timeout,
            attempts: [
              TurnAttempt(
                playerId: 'me',
                rawInput: '   ',
                resultType: AttemptResultType.wrong,
                nowMs: 1000,
              ),
              TurnAttempt(
                playerId: 'me',
                rawInput: '',
                resultType: AttemptResultType.timeout,
                nowMs: 2000,
              ),
            ],
          ),
        ],
        questionTexts: ['Soru 1'],
      );

      await tester.pumpWidget(createDetailTestWidget(match: emptyAttemptMatch));
      await tester.pumpAndSettle();

      // Tur 1 kartına dokunup aç
      await tester.tap(find.textContaining('TUR 1'));
      await tester.pumpAndSettle();

      // Boş denemeler filtrelendiği için tur boş durumunu göstermelidir
      expect(find.text(AppStrings.noAttemptsInRound), findsOneWidget);
      // Hiçbir balon çizilmemeli
      expect(find.byType(AnswerBubble), findsNothing);
      // İtiraz uyarısı çıkmamalı
      expect(find.textContaining('kabul edilmedi'), findsNothing);
      expect(find.text(AppStrings.shouldAcceptAction), findsNothing);
    });

    testWidgets('8c. Maç Detayı ekranında hem kendi hem rakibin yakın denemeleri (isClose=true) görünür', (tester) async {
      final closeAttemptMatch = createSampleMatch(
        rounds: [
          const RoundRecord(
            questionId: 'q1',
            starterPlayerId: 'me',
            winnerId: 'me',
            reason: RoundEndReason.timeout,
            attempts: [
              TurnAttempt(
                playerId: 'me',
                rawInput: 'aude',
                resultType: AttemptResultType.nearMiss,
                nowMs: 1000,
                isClose: true,
                hintShown: true,
              ),
              TurnAttempt(
                playerId: 'bot',
                rawInput: 'ferari',
                resultType: AttemptResultType.wrong,
                nowMs: 2000,
                isClose: true,
                hintShown: false,
              ),
            ],
          ),
        ],
        questionTexts: ['Soru 1'],
      );

      await tester.pumpWidget(createDetailTestWidget(match: closeAttemptMatch));
      await tester.pumpAndSettle();

      // Başlangıçta kapalı olduğu için denemeler görünmez
      expect(find.text('aude'), findsNothing);
      expect(find.text('ferari'), findsNothing);

      // Tur 1 kartına dokunup aç
      await tester.tap(find.textContaining('TUR 1'));
      await tester.pumpAndSettle();

      // İki deneme de görünür olmalı
      expect(find.text('aude'), findsOneWidget);
      expect(find.text('ferari'), findsOneWidget);
    });

    testWidgets('9. Rakibin denemeleri TextFilter filtresinden geçer', (tester) async {
      final filteredMatch = createSampleMatch(
        rounds: [
          const RoundRecord(
            questionId: 'q1',
            starterPlayerId: 'me',
            winnerId: 'me',
            reason: RoundEndReason.timeout,
            attempts: [
              TurnAttempt(
                playerId: 'bot',
                rawInput: 'kufur',
                resultType: AttemptResultType.wrong,
                nowMs: 1000,
              ),
            ],
          ),
        ],
        questionTexts: ['Soru 1'],
      );

      await tester.pumpWidget(createDetailTestWidget(
        match: filteredMatch,
        textFilter: const CensoringTestFilter(),
      ));
      await tester.pumpAndSettle();

      // Tur 1 kartına dokunup aç
      await tester.tap(find.textContaining('TUR 1'));
      await tester.pumpAndSettle();

      // kufur sansürlenmiş olmalı
      expect(find.text('***'), findsOneWidget);
      expect(find.text('kufur'), findsNothing);
    });

    testWidgets('10. Varsayılan seçili son reddedilen cevaptır ve B giriş noktası (should_accept) çalışır', (tester) async {
      final match = createSampleMatch();
      await tester.pumpWidget(createDetailTestWidget(match: match));
      await tester.pumpAndSettle();

      // Tur 2 kartına dokunup aç ('Amerika' yanlış cevabım)
      await tester.tap(find.textContaining('TUR 2'));
      await tester.pumpAndSettle();

      expect(find.text('“Amerika” kabul edilmedi. Sence doğru muydu?'), findsOneWidget);
      expect(find.text(AppStrings.shouldAcceptAction), findsOneWidget);

      // "Bu doğru sayılmalıydı" eylemine tıkla
      await tester.tap(find.text(AppStrings.shouldAcceptAction));
      await tester.pumpAndSettle();

      // API çağrısı yalnızca {questionId, word, type} gövdesiyle yapılmış olmalı
      expect(fakeApiClient.calls, hasLength(1));
      expect(fakeApiClient.calls.first.questionId, 'q2');
      expect(fakeApiClient.calls.first.word, 'Amerika');
      expect(fakeApiClient.calls.first.type, ObjectionType.shouldAccept);
      expect(fakeApiClient.calls.first.requestBody.keys.toSet(), {'questionId', 'word', 'type'});
      expect(fakeApiClient.calls.first.requestBody.containsKey('matchId'), isFalse);
      expect(fakeApiClient.calls.first.requestBody.containsKey('uid'), isFalse);

      // UI "Bildirildi"ye dönmeli ve teşekkür SnackBar görünmeli
      expect(find.text(AppStrings.objectionSent), findsOneWidget);
      expect(find.text(AppStrings.shouldAcceptAction), findsNothing);
      expect(find.text(AppStrings.objectionThanks), findsOneWidget);

      // Repository'ye kaydedilmiş olmalı
      final saved = await objectionRepo.loadAllKeys();
      expect(saved, hasLength(1));
      expect(
        saved.first,
        equals(ObjectionKey.fromRaw(
          questionId: 'q2',
          word: 'Amerika',
          type: ObjectionType.shouldAccept,
        )),
      );
    });

    testWidgets('11. Önceden yapılmış itiraz ekranda "Bildirildi" olarak açılır (tekrar engeli)', (tester) async {
      final match = createSampleMatch();
      // Önceden itiraz ekle (q2, Amerika, should_accept)
      await objectionRepo.add(Objection(
        questionId: 'q2',
        word: 'Amerika',
        type: ObjectionType.shouldAccept,
        createdAtMs: 1000,
      ));

      await tester.pumpWidget(createDetailTestWidget(match: match));
      await tester.pumpAndSettle();

      // Tur 2 kartına dokunup aç
      await tester.tap(find.textContaining('TUR 2'));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.objectionSent), findsOneWidget);
      expect(find.text(AppStrings.shouldAcceptAction), findsNothing);
    });

    testWidgets('12. alreadySaid cevabında "Bu cevap daha önce söylenmişti" yazar ve link olmaz', (tester) async {
      final repeatedMatch = createSampleMatch(
        rounds: [
          const RoundRecord(
            questionId: 'q1',
            starterPlayerId: 'me',
            winnerId: 'bot',
            reason: RoundEndReason.timeout,
            attempts: [
              TurnAttempt(
                playerId: 'me',
                rawInput: 'tekrar_kelime',
                resultType: AttemptResultType.repeated,
                nowMs: 1000,
              ),
            ],
          ),
        ],
        questionTexts: ['Soru 1'],
      );

      await tester.pumpWidget(createDetailTestWidget(match: repeatedMatch));
      await tester.pumpAndSettle();

      // Tur 1 kartına dokunup aç
      await tester.tap(find.textContaining('TUR 1'));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.alreadySaidNotice), findsOneWidget);
      expect(find.text(AppStrings.shouldAcceptAction), findsNothing);
    });

    testWidgets('13. Kullanıcı başka bir kırmızı cevabına dokununca seçim o cevaba geçer', (tester) async {
      final multiRejectMatch = createSampleMatch(
        rounds: [
          const RoundRecord(
            questionId: 'q1',
            starterPlayerId: 'me',
            winnerId: 'bot',
            reason: RoundEndReason.timeout,
            attempts: [
              TurnAttempt(
                playerId: 'me',
                rawInput: 'red1',
                resultType: AttemptResultType.wrong,
                nowMs: 1000,
              ),
              TurnAttempt(
                playerId: 'me',
                rawInput: 'red2',
                resultType: AttemptResultType.wrong,
                nowMs: 2000,
              ),
            ],
          ),
        ],
        questionTexts: ['Soru 1'],
      );

      await tester.pumpWidget(createDetailTestWidget(match: multiRejectMatch));
      await tester.pumpAndSettle();

      // Tur 1 kartına dokunup aç
      await tester.tap(find.textContaining('TUR 1'));
      await tester.pumpAndSettle();

      // Varsayılan olarak sonuncu olan 'red2' seçili
      expect(find.text('“red2” kabul edilmedi. Sence doğru muydu?'), findsOneWidget);

      // 'red1' balonuna dokun
      await tester.tap(find.text('red1'));
      await tester.pumpAndSettle();

      // Şimdi 'red1' seçili olmalı
      expect(find.text('“red1” kabul edilmedi. Sence doğru muydu?'), findsOneWidget);
    });
  });

  group('MatchDetailScreen - Giriş Noktaları Entegrasyonu', () {
    testWidgets('14. HomeScreen üzerinde MatchCard dokunulduğunda MatchDetailScreen açılır', (tester) async {
      final entry = createSampleMatch();
      await historyRepo.add(entry);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            matchHistoryRepositoryProvider.overrideWithValue(historyRepo),
            objectionRepositoryProvider.overrideWithValue(objectionRepo),
          ],
          child: const MaterialApp(
            home: HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(MatchCard), findsOneWidget);

      // MatchCard'a tıkla
      await tester.tap(find.byType(MatchCard));
      await tester.pumpAndSettle();

      // MatchDetailScreen açılmış olmalı
      expect(find.byType(MatchDetailScreen), findsOneWidget);
      expect(find.text(AppStrings.matchDetail), findsOneWidget);
    });

    testWidgets('15. MatchEndView "Maç Detayı" butonuna dokunulduğunda MatchDetailScreen açılır', (tester) async {
      final entry = createSampleMatch();
      await historyRepo.add(entry);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            matchHistoryRepositoryProvider.overrideWithValue(historyRepo),
            objectionRepositoryProvider.overrideWithValue(objectionRepo),
            matchControllerProvider.overrideWith(
              () => _FakeMatchController(
                MatchUiState(
                  lastSavedMatch: entry,
                  summary: MatchSummary(
                    scores: {'me': entry.myScore, 'bot': entry.opponentScore},
                    winnerId: entry.result == MatchResult.win ? 'me' : 'bot',
                    roundHistory: entry.roundRecords,
                  ),
                ),
              ),
            ),
          ],
          child: const MaterialApp(
            home: MatchEndView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.matchDetail), findsOneWidget);

      // "Maç Detayı" butonuna bas
      await tester.tap(find.text(AppStrings.matchDetail));
      await tester.pumpAndSettle();

      expect(find.byType(MatchDetailScreen), findsOneWidget);
    });

    testWidgets('14. Maç Detayı ekranında WhatsApp tarzı çentik gruplaması uygulanır', (tester) async {
      final groupedMatch = createSampleMatch(
        rounds: [
          const RoundRecord(
            questionId: 'q1',
            starterPlayerId: 'me',
            winnerId: 'me',
            reason: RoundEndReason.timeout,
            attempts: [
              TurnAttempt(
                playerId: 'me',
                rawInput: 'cevap1',
                resultType: AttemptResultType.correct,
                nowMs: 1000,
              ),
              TurnAttempt(
                playerId: 'me',
                rawInput: 'cevap2',
                resultType: AttemptResultType.wrong,
                nowMs: 2000,
              ),
              TurnAttempt(
                playerId: 'opponent',
                rawInput: 'cevap3',
                resultType: AttemptResultType.correct,
                nowMs: 3000,
              ),
              TurnAttempt(
                playerId: 'opponent',
                rawInput: 'cevap4',
                resultType: AttemptResultType.wrong,
                nowMs: 4000,
              ),
            ],
          ),
        ],
        questionTexts: ['Soru 1'],
      );

      await tester.pumpWidget(createDetailTestWidget(match: groupedMatch));
      await tester.pumpAndSettle();

      // Tur 1 kartına dokunup aç
      await tester.tap(find.textContaining('TUR 1'));
      await tester.pumpAndSettle();

      final bubbles = tester.widgetList<AnswerBubble>(find.byType(AnswerBubble)).toList();
      expect(bubbles.length, 4);

      // 0: 'me' (ilk) -> showTail: true
      expect(bubbles[0].showTail, isTrue);
      // 1: 'me' (devam) -> showTail: false
      expect(bubbles[1].showTail, isFalse);
      // 2: 'opponent' (yeni gönderici ilk) -> showTail: true
      expect(bubbles[2].showTail, isTrue);
      // 3: 'opponent' (devam) -> showTail: false
      expect(bubbles[3].showTail, isFalse);
    });

    testWidgets('18. A giriş noktası: Rakibin doğru cevap balonuna dokununca typo_in_answer bildirilir', (tester) async {
      final match = createSampleMatch(
        rounds: [
          const RoundRecord(
            questionId: 'q_typo',
            starterPlayerId: 'me',
            winnerId: 'me',
            reason: RoundEndReason.timeout,
            attempts: [
              TurnAttempt(
                playerId: 'bot',
                rawInput: 'istambul',
                displayText: 'İstambul',
                resultType: AttemptResultType.correct,
                nowMs: 1000,
              ),
            ],
          ),
        ],
        questionTexts: ['Türkiye şehirleri'],
      );

      await tester.pumpWidget(createDetailTestWidget(match: match));
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('TUR 1'));
      await tester.pumpAndSettle();

      // Rakibin doğru cevap balonuna dokun
      await tester.tap(find.text('İstambul'));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.typoInAnswerPrompt), findsOneWidget);
      expect(find.text(AppStrings.reportTypoAction), findsOneWidget);

      await tester.tap(find.text(AppStrings.reportTypoAction));
      await tester.pumpAndSettle();

      expect(fakeApiClient.calls, hasLength(1));
      expect(fakeApiClient.calls.first.questionId, 'q_typo');
      expect(fakeApiClient.calls.first.word, 'İstambul');
      expect(fakeApiClient.calls.first.type, ObjectionType.typoInAnswer);
      expect(find.text(AppStrings.objectionSent), findsOneWidget);
      expect(find.text(AppStrings.objectionThanks), findsOneWidget);
    });

    testWidgets('19. C giriş noktası: Bir önerim var paneli boş/çöp girdiyi engeller, geçerli öneriyi gönderir ve tekrarı engeller', (tester) async {
      final match = createSampleMatch();
      await tester.pumpWidget(createDetailTestWidget(match: match));
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('TUR 1'));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.suggestionAction), findsOneWidget);

      // Alt paneli aç
      await tester.tap(find.text(AppStrings.suggestionAction));
      await tester.pumpAndSettle();

      // Boş gönderim engeli
      await tester.tap(find.text(AppStrings.suggestionSubmit));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.suggestionEmptyError), findsOneWidget);
      expect(fakeApiClient.calls, isEmpty);

      // URL / çöp gönderim engeli
      await tester.enterText(find.byType(TextField), 'https://spam.com');
      await tester.tap(find.text(AppStrings.suggestionSubmit));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.suggestionInvalidError), findsOneWidget);
      expect(fakeApiClient.calls, isEmpty);

      // Geçerli öneri gönder
      await tester.enterText(find.byType(TextField), 'Brokoli');
      await tester.tap(find.text(AppStrings.suggestionSubmit));
      await tester.pumpAndSettle();

      expect(fakeApiClient.calls, hasLength(1));
      expect(fakeApiClient.calls.first.questionId, 'q1');
      expect(fakeApiClient.calls.first.word, 'Brokoli');
      expect(fakeApiClient.calls.first.type, ObjectionType.suggestion);
      expect(find.text(AppStrings.objectionThanks), findsOneWidget);

      // Aynı öneriyi tekrar göndermeyi dene -> yerel tekrar engeli
      await tester.tap(find.text(AppStrings.suggestionAction));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'brokoli');
      await tester.tap(find.text(AppStrings.suggestionSubmit));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.objectionAlreadySentError), findsOneWidget);
      expect(fakeApiClient.calls, hasLength(1));
    });

    testWidgets('20. Ağ hatasında Bildirildi işaretlenmez ve tekrar denenebilir', (tester) async {
      fakeApiClient.nextResult = const ObjectionSubmitError(AppStrings.objectionNetworkError);
      final match = createSampleMatch();
      await tester.pumpWidget(createDetailTestWidget(match: match));
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('TUR 2'));
      await tester.pumpAndSettle();

      await tester.tap(find.text(AppStrings.shouldAcceptAction));
      await tester.pumpAndSettle();

      // Hata mesajı görünmeli, "Bildirildi" OLMAMALI, eylem tekrar denenebilir olmalı
      expect(find.text(AppStrings.objectionNetworkError), findsOneWidget);
      expect(find.text(AppStrings.objectionSent), findsNothing);
      expect(find.text(AppStrings.shouldAcceptAction), findsOneWidget);

      // İkinci denemede başarılı olsun
      fakeApiClient.nextResult = const ObjectionSubmitSuccess();
      await tester.tap(find.text(AppStrings.shouldAcceptAction));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.objectionSent), findsOneWidget);
      expect(fakeApiClient.calls, hasLength(2));
    });

    testWidgets('21. questionId boşsa A, B ve C eylemleri gizlenir', (tester) async {
      final noQuestionIdMatch = createSampleMatch(
        rounds: [
          const RoundRecord(
            questionId: '',
            starterPlayerId: 'me',
            winnerId: 'bot',
            reason: RoundEndReason.timeout,
            attempts: [
              TurnAttempt(
                playerId: 'me',
                rawInput: 'Ispanak',
                resultType: AttemptResultType.correct,
                nowMs: 1000,
              ),
              TurnAttempt(
                playerId: 'me',
                rawInput: 'Yanlis',
                resultType: AttemptResultType.wrong,
                nowMs: 2000,
              ),
            ],
          ),
        ],
        questionTexts: ['Soru 1'],
      );

      await tester.pumpWidget(createDetailTestWidget(match: noQuestionIdMatch));
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('TUR 1'));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.shouldAcceptAction), findsNothing);
      expect(find.text(AppStrings.suggestionAction), findsNothing);

      // Doğru balona dokunulsa bile typo eylemi açılmamalı
      await tester.tap(find.text('Ispanak'));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.typoInAnswerPrompt), findsNothing);
    });
  });
}

class _FakeMatchController extends MatchController {
  final MatchUiState _initialState;

  _FakeMatchController(this._initialState);

  @override
  MatchUiState build() => _initialState;
}
