import 'package:app/core/config/legal_documents.dart';
import 'package:app/core/legal/legal_consent_provider.dart';
import 'package:app/core/legal/legal_consent_repository.dart';
import 'package:app/core/legal/legal_consent_state.dart';
import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/widgets/game_checkbox.dart';
import 'package:app/core/widgets/primary_button.dart';
import 'package:app/features/legal/presentation/legal_consent_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LegalConsentScreen Widget Tests', () {
    Widget buildScreen({
      required FakeLegalConsentRepository repo,
      VoidCallback? onCompleted,
      Future<bool> Function(Uri)? urlLauncher,
    }) {
      return ProviderScope(
        overrides: [
          legalConsentRepositoryProvider.overrideWithValue(repo),
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: const LegalConsentState(isLoaded: true),
            ),
          ),
        ],
        child: MaterialApp(
          home: LegalConsentScreen(
            onCompleted: onCompleted,
            urlLauncher: urlLauncher,
          ),
        ),
      );
    }

    testWidgets(
      'başlangıçta kutular işaretsiz, Devam pasif; Aydınlatma Metni kutusuzdur',
      (tester) async {
        final repo = FakeLegalConsentRepository();
        await tester.pumpWidget(buildScreen(repo: repo));
        await tester.pumpAndSettle();

        // Sadece 2 kutu var (Kullanım Koşulları + 13+ yaş); Aydınlatma Metni kutusuz
        expect(find.byType(GameCheckbox), findsNWidgets(2));
        expect(
          find.byKey(const Key('legal_consent_privacy_link')),
          findsOneWidget,
        );

        final continueBtn = tester.widget<PrimaryButton>(
          find.byKey(const Key('legal_consent_continue_button')),
        );
        expect(continueBtn.onPressed, isNull);

        // Sadece Kullanım Koşulları işaretlenince hâlâ pasif
        await tester.tap(find.byKey(const Key('legal_consent_terms_checkbox')));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<PrimaryButton>(
                find.byKey(const Key('legal_consent_continue_button')),
              )
              .onPressed,
          isNull,
        );

        // İkinci kutu (13+ yaş) da işaretlenince aktif
        await tester.tap(find.byKey(const Key('legal_consent_age_checkbox')));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<PrimaryButton>(
                find.byKey(const Key('legal_consent_continue_button')),
              )
              .onPressed,
          isNotNull,
        );
      },
    );

    testWidgets('Devam tıklandığında onay servise yazılır ve onCompleted çağrılır',
        (tester) async {
      final repo = FakeLegalConsentRepository();
      var completed = false;
      await tester.pumpWidget(
        buildScreen(repo: repo, onCompleted: () => completed = true),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('legal_consent_terms_checkbox')));
      await tester.tap(find.byKey(const Key('legal_consent_age_checkbox')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('legal_consent_continue_button')));
      await tester.pumpAndSettle();

      expect(completed, isTrue);
      expect(repo.stored.acceptedVersion, LegalDocuments.legalDocsVersion);
      expect(repo.stored.ageConfirmed13Plus, isTrue);
      expect(repo.stored.acceptedAtUtcIso, isNotNull);
    });

    testWidgets('Aydınlatma Metni bağlantısı harici URL açar', (tester) async {
      final repo = FakeLegalConsentRepository();
      Uri? opened;
      await tester.pumpWidget(
        buildScreen(
          repo: repo,
          urlLauncher: (uri) async {
            opened = uri;
            return true;
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('legal_consent_privacy_link')));
      await tester.pumpAndSettle();

      expect(opened?.toString(), LegalDocuments.privacyPolicyUrl);
    });

    testWidgets('sistem geri tuşu PopScope ile engellenir', (tester) async {
      final repo = FakeLegalConsentRepository();
      await tester.pumpWidget(buildScreen(repo: repo));
      await tester.pumpAndSettle();

      final popScope = tester.widget<PopScope>(find.byType(PopScope).first);
      expect(popScope.canPop, isFalse);
      expect(find.text(AppStrings.legalConsentTitle), findsOneWidget);
    });
  });
}
