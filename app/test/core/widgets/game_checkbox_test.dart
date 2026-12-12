import 'dart:ui' show CheckedState, Tristate;

import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/widgets/game_checkbox.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GameCheckbox Widget Tests', () {
    testWidgets('(a) value false/true için çizilir ve Semantics checked doğrudur',
        (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  GameCheckbox(
                    key: const Key('cb_false'),
                    value: false,
                    onChanged: (_) {},
                    semanticLabel: 'Kapalı kutu',
                  ),
                  GameCheckbox(
                    key: const Key('cb_true'),
                    value: true,
                    onChanged: (_) {},
                    semanticLabel: 'Açık kutu',
                  ),
                ],
              ),
            ),
          ),
        );

        final falseNode = tester.getSemantics(find.byKey(const Key('cb_false')));
        expect(falseNode.flagsCollection.isChecked, equals(CheckedState.isFalse));
        expect(falseNode.flagsCollection.isEnabled, equals(Tristate.isTrue));
        expect(falseNode.label, equals('Kapalı kutu'));

        final trueNode = tester.getSemantics(find.byKey(const Key('cb_true')));
        expect(trueNode.flagsCollection.isChecked, equals(CheckedState.isTrue));
        expect(trueNode.flagsCollection.isEnabled, equals(Tristate.isTrue));
        expect(trueNode.label, equals('Açık kutu'));
      } finally {
        semanticsHandle.dispose();
      }
    });

    testWidgets(
        '(b) dokunma onChanged tetikler, onChanged null iken tetiklemez ve devre dışı renkler uygulanır',
        (tester) async {
      bool? lastValue;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                GameCheckbox(
                  key: const Key('cb_enabled'),
                  value: false,
                  onChanged: (v) => lastValue = v,
                ),
                const GameCheckbox(
                  key: const Key('cb_disabled'),
                  value: true,
                  onChanged: null,
                ),
              ],
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('cb_enabled')));
      await tester.pumpAndSettle();
      expect(lastValue, isTrue);

      await tester.tap(find.byKey(const Key('cb_disabled')));
      await tester.pumpAndSettle();
      expect(lastValue, isTrue);

      final disabledBox = tester.widget<Container>(
        find.descendant(
          of: find.byKey(const Key('cb_disabled')),
          matching: find.byWidgetPredicate(
            (w) =>
                w is Container &&
                w.decoration is BoxDecoration &&
                (w.decoration! as BoxDecoration).color ==
                    AppColors.checkboxDisabledFill,
          ),
        ),
      );
      final dec = disabledBox.decoration! as BoxDecoration;
      expect(dec.color, equals(AppColors.checkboxDisabledFill));
      expect((dec.border! as Border).top.color, equals(AppColors.checkboxDisabledBorder));
    });

    testWidgets('(c) 28 dp kutu için 44x44 dp dokunma alanı sağlar', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: GameCheckbox(
                value: false,
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      );

      final size = tester.getSize(find.byType(GameCheckbox));
      expect(size.width, equals(44.0));
      expect(size.height, equals(44.0));
    });

    testWidgets('(f) disableAnimations true iken animasyon beklemeden doğrudan son hâle geçer',
        (tester) async {
      bool checked = false;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  return GameCheckbox(
                    value: checked,
                    onChanged: (v) => setState(() => checked = v),
                  );
                },
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byType(GameCheckbox));
      await tester.pump(); // Tek kare, animasyon süresi beklenmeden

      expect(checked, isTrue);
      final box = tester.widget<Container>(
        find.descendant(
          of: find.byType(GameCheckbox),
          matching: find.byWidgetPredicate(
            (w) =>
                w is Container &&
                w.decoration is BoxDecoration &&
                (w.decoration! as BoxDecoration).color == AppColors.primary,
          ),
        ),
      );
      expect(box, isNotNull);
    });
  });
}
