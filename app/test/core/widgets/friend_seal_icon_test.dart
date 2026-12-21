import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/core/widgets/friend_seal_icon.dart';

void main() {
  group('FriendSealIcon', () {
    testWidgets('küçük boyutta (size < 40) doğru boyutla ve gölgesiz çizilir',
        (tester) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: FriendSealIcon(size: 26),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(FriendSealIcon), findsOneWidget);
      expect(tester.getSize(find.byType(FriendSealIcon)), const Size(26, 26));
      expect(
        find.descendant(
          of: find.byType(FriendSealIcon),
          matching: find.byType(ExcludeSemantics),
        ),
        findsOneWidget,
      );

      final customPaint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(FriendSealIcon),
          matching: find.byType(CustomPaint),
        ),
      );
      final painter = customPaint.painter! as FriendSealPainter;
      expect(painter.iconSize, 26);
      expect(painter.hasShadow, isFalse);
    });

    testWidgets('büyük boyutta (size >= 40) doğru boyutla ve gölgeli çizilir',
        (tester) async {
      for (final testSize in const <double>[40, 64]) {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: FriendSealIcon(size: testSize),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byType(FriendSealIcon)),
          Size(testSize, testSize),
        );

        final customPaint = tester.widget<CustomPaint>(
          find.descendant(
            of: find.byType(FriendSealIcon),
            matching: find.byType(CustomPaint),
          ),
        );
        final painter = customPaint.painter! as FriendSealPainter;
        expect(painter.iconSize, testSize);
        expect(painter.hasShadow, isTrue);
      }
    });

    test('shouldRepaint yalnızca size veya hasShadow değişince true döner', () {
      const small = FriendSealPainter(iconSize: 26);
      const smallSame = FriendSealPainter(iconSize: 26);
      const large = FriendSealPainter(iconSize: 48);
      const forcedShadow = FriendSealPainter(iconSize: 26, hasShadow: true);

      expect(small.shouldRepaint(smallSame), isFalse);
      expect(small.shouldRepaint(large), isTrue);
      expect(small.shouldRepaint(forcedShadow), isTrue);
    });
  });
}
