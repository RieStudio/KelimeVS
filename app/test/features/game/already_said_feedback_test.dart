import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/widgets/answer_bubble.dart';
import 'package:app/core/widgets/answer_input_bar.dart';
import 'package:app/features/game/application/match_ui_state.dart';
import 'package:app/features/online/domain/models/online_messages.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MatchUiState.findMatchingCorrectAttemptIndex', () {
    final attempts = [
      const RoundAttemptUiModel(
        playerId: 'me',
        text: 'yanlis',
        isCorrect: false,
      ),
      const RoundAttemptUiModel(
        playerId: 'bot',
        text: 'Beşiktaş',
        isCorrect: true,
      ),
      const RoundAttemptUiModel(
        playerId: 'me',
        text: 'Galatasaray',
        isCorrect: true,
      ),
    ];

    test('birebir eşleşen doğru balonu bulur (rakip veya kendi)', () {
      expect(
        MatchUiState.findMatchingCorrectAttemptIndex(attempts, 'Beşiktaş'),
        equals(1),
      );
      expect(
        MatchUiState.findMatchingCorrectAttemptIndex(attempts, 'Galatasaray'),
        equals(2),
      );
    });

    test('normalize karşılaştırma ile Türkçe büyük/küçük harf farkını çözer', () {
      expect(
        MatchUiState.findMatchingCorrectAttemptIndex(attempts, 'besiktas'),
        equals(1),
      );
    });

    test('yanlış balonu eşleştirmez ve bulunamazsa null döner', () {
      expect(
        MatchUiState.findMatchingCorrectAttemptIndex(attempts, 'yanlis'),
        isNull,
      );
      expect(
        MatchUiState.findMatchingCorrectAttemptIndex(attempts, 'Fenerbahçe'),
        isNull,
      );
      expect(
        MatchUiState.findMatchingCorrectAttemptIndex(attempts, null),
        isNull,
      );
    });
  });

  group('FeedbackServerMessage parsing (eski ve yeni sunucu)', () {
    test('answerDisplay varsa okunur, yoksa null kalır', () {
      final withDisplay = parseServerMessage(
        '{"t":"feedback","kind":"alreadySaid","answerDisplay":"Beşiktaş"}',
        receivedLocalMs: 1000,
      );
      expect(withDisplay, isA<FeedbackServerMessage>());
      expect((withDisplay as FeedbackServerMessage).answerDisplay, 'Beşiktaş');

      final withoutDisplay = parseServerMessage(
        '{"t":"feedback","kind":"alreadySaid"}',
        receivedLocalMs: 1000,
      );
      expect(withoutDisplay, isA<FeedbackServerMessage>());
      expect((withoutDisplay as FeedbackServerMessage).answerDisplay, isNull);
    });
  });

  group('AnswerInputBar alreadySaid banner & overflow', () {
    testWidgets('detay varken "Zaten bulundu: CEVAP", yokken fallback gösterir',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnswerInputBar(
              isMyTurn: true,
              onSubmitted: (_) {},
              feedback: MatchFeedbackType.alreadySaid,
              feedbackDetail: 'Beşiktaş',
              feedbackCounter: 1,
            ),
          ),
        ),
      );

      expect(find.text('Zaten bulundu: Beşiktaş'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnswerInputBar(
              isMyTurn: true,
              onSubmitted: (_) {},
              feedback: MatchFeedbackType.alreadySaid,
              feedbackDetail: null,
              feedbackCounter: 2,
            ),
          ),
        ),
      );

      expect(find.text(AppStrings.alreadySaid), findsOneWidget);
      expect(find.text('Bu cevap zaten bulundu'), findsOneWidget);
    });

    testWidgets('360 dp genişlik + büyük yazı ölçeğinde uzun cevap taşmaz',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(1.6),
          ),
          child: MaterialApp(
            home: Scaffold(
              body: AnswerInputBar(
                isMyTurn: true,
                onSubmitted: (_) {},
                feedback: MatchFeedbackType.alreadySaid,
                feedbackDetail:
                    'Çok Uzun Bir Cevap Metni Burada Taşma Yapmamalıdır',
                feedbackCounter: 1,
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      final textWidget = tester.widget<Text>(
        find.text(
          'Zaten bulundu: Çok Uzun Bir Cevap Metni Burada Taşma Yapmamalıdır',
        ),
      );
      expect(textWidget.maxLines, equals(1));
      expect(textWidget.overflow, equals(TextOverflow.ellipsis));
    });
  });

  group('AnswerBubble highlight & disableAnimations', () {
    testWidgets('isHighlighted true iken animasyonlar kapalıysa sabit kalır',
        (tester) async {
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Scaffold(
              body: AnswerBubble(
                text: 'Beşiktaş',
                isMe: false,
                isHighlighted: true,
              ),
            ),
          ),
        ),
      );

      final scaleWidget = tester.widget<AnimatedScale>(
        find.byType(AnimatedScale),
      );
      expect(scaleWidget.scale, equals(1.0));
      expect(scaleWidget.duration, equals(Duration.zero));
    });
  });
}
