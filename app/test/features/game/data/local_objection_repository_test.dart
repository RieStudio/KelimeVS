import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app/features/game/data/local_objection_repository.dart';
import 'package:app/features/game/data/objection_api_client.dart';
import 'package:app/features/game/domain/objection/objection.dart';
import 'package:app/features/game/domain/objection/suggestion_validator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  late LocalObjectionRepository objectionRepo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    objectionRepo = LocalObjectionRepository(prefs: prefs);
  });

  group('LocalObjectionRepository (kimliksiz model)', () {
    test('1. Başlangıçta kayıtlı itiraz yoksa boş set döner', () async {
      final objections = await objectionRepo.loadAllKeys();
      expect(objections, isEmpty);
    });

    test('2. İtiraz eklendiğinde (questionId, normalizedWord, type) anahtarı döner', () async {
      final obj = Objection(
        questionId: 'q_1',
        word: 'İstanbul',
        type: ObjectionType.shouldAccept,
        createdAtMs: 123456789,
      );

      await objectionRepo.add(obj);

      final result = await objectionRepo.loadAllKeys();
      expect(result.length, 1);
      expect(
        result.first,
        equals(
          ObjectionKey.fromRaw(
            questionId: 'q_1',
            word: 'istanbul',
            type: ObjectionType.shouldAccept,
          ),
        ),
      );
    });

    test('3. Aynı (questionId, normalizedWord, type) ikinci kez eklenmez (tekillik)', () async {
      await objectionRepo.add(Objection(
        questionId: 'q_1',
        word: 'Çilek',
        type: ObjectionType.suggestion,
        createdAtMs: 1000,
      ));
      await objectionRepo.add(Objection(
        questionId: 'q_1',
        word: '  cilek ',
        type: ObjectionType.suggestion,
        createdAtMs: 2000,
      ));

      final result = await objectionRepo.loadAllKeys();
      expect(result.length, 1);
    });

    test('4. Farklı türler aynı kelime için ayrı anahtar oluşturur', () async {
      await objectionRepo.add(Objection(
        questionId: 'q_1',
        word: 'Ankara',
        type: ObjectionType.typoInAnswer,
        createdAtMs: 100,
      ));
      await objectionRepo.add(Objection(
        questionId: 'q_1',
        word: 'Ankara',
        type: ObjectionType.shouldAccept,
        createdAtMs: 200,
      ));

      final result = await objectionRepo.loadAllKeys();
      expect(result.length, 2);
    });

    test('5. clear tüm itirazları siler', () async {
      await objectionRepo.add(Objection(
        questionId: 'q_1',
        word: 'Elma',
        type: ObjectionType.suggestion,
        createdAtMs: 100,
      ));

      await objectionRepo.clear();
      final result = await objectionRepo.loadAllKeys();
      expect(result, isEmpty);
    });
  });

  group('HttpObjectionApiClient.buildRequestBody', () {
    test('Yalnızca {questionId, word, type} alanlarını içerir; matchId/uid yoktur', () {
      final body = HttpObjectionApiClient.buildRequestBody(
        questionId: ' q_42 ',
        word: ' İzmir ',
        type: ObjectionType.typoInAnswer,
      );

      expect(body.keys.toSet(), equals({'questionId', 'word', 'type'}));
      expect(body['questionId'], 'q_42');
      expect(body['word'], 'İzmir');
      expect(body['type'], 'typo_in_answer');
      expect(body.containsKey('matchId'), isFalse);
      expect(body.containsKey('uid'), isFalse);
      expect(body.containsKey('roundIndex'), isFalse);
      expect(body.containsKey('attemptIndex'), isFalse);
      expect(body.containsKey('createdAtMs'), isFalse);
    });
  });

  group('SuggestionValidator', () {
    test('Boş, 40+ karakter, URL ve yalnızca rakam/sembol girdilerini reddeder', () {
      expect(SuggestionValidator.validate('').isValid, isFalse);
      expect(SuggestionValidator.validate('   ').isValid, isFalse);
      expect(SuggestionValidator.validate('a' * 41).isValid, isFalse);
      expect(SuggestionValidator.validate('https://example.com').isValid, isFalse);
      expect(SuggestionValidator.validate('www.test.tr').isValid, isFalse);
      expect(SuggestionValidator.validate('123456').isValid, isFalse);
      expect(SuggestionValidator.validate('!!!---').isValid, isFalse);
    });

    test('Geçerli tek/çok kelimelik cevapları temizleyip kabul eder', () {
      final res = SuggestionValidator.validate('  Kırmızı   Elma  ');
      expect(res.isValid, isTrue);
      expect(res.cleanedWord, 'Kırmızı Elma');
    });
  });
}
