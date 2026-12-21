import 'package:app/core/ads/ad_providers.dart';
import 'package:app/core/ads/ad_service.dart';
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
  group('LegalConsentScreen (Tek Ekran) Widget Tests', () {
    Widget buildScreen({
      required FakeLegalConsentRepository repo,
      FakeAdService? fakeAds,
      VoidCallback? onCompleted,
      Future<bool> Function(Uri)? urlLauncher,
    }) {
      final adService = fakeAds ??
          FakeAdService(
            initialAdPreference: AdPersonalizationPreference.unset,
          );
      return ProviderScope(
        overrides: [
          legalConsentRepositoryProvider.overrideWithValue(repo),
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: const LegalConsentState(isLoaded: true),
            ),
          ),
          adServiceProvider.overrideWithValue(adService),
          adConsentProvider.overrideWith(
            () => AdConsentNotifier(isAdsEnabledOverride: () => true),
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
      'başlangıçta kutular işaretsiz, Devam pasif; zorunlu tek kutuyla aktif olur; Aydınlatma Metni kutusuzdur',
      (tester) async {
        final repo = FakeLegalConsentRepository();
        await tester.pumpWidget(buildScreen(repo: repo));
        await tester.pumpAndSettle();

        // 2 kutu var: 1) Zorunlu (Kullanım Koşulları + 13+), 2) İsteğe bağlı (Reklam)
        // Aydınlatma Metni kutusuzdur
        expect(find.byType(GameCheckbox), findsNWidgets(2));
        expect(
          find.byKey(const Key('legal_consent_privacy_link')),
          findsOneWidget,
        );

        expect(
          tester
              .widget<PrimaryButton>(
                find.byKey(const Key('legal_consent_continue_button')),
              )
              .onPressed,
          isNull,
        );

        // Sadece isteğe bağlı reklam kutusu işaretlenirse Devam hâlâ pasif
        await tester.tap(find.byKey(const Key('legal_consent_ads_checkbox')));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<PrimaryButton>(
                find.byKey(const Key('legal_consent_continue_button')),
              )
              .onPressed,
          isNull,
        );

        // Zorunlu kutu işaretlenince Devam aktif olur
        await tester.tap(find.byKey(const Key('legal_consent_terms_checkbox')));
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

    testWidgets(
      'reklam kutusu işaretsiz devam edilirse nonPersonalized (npa=1) kaydedilir ve SDK başlar',
      (tester) async {
        final repo = FakeLegalConsentRepository();
        final fakeAds = FakeAdService(
          initialAdPreference: AdPersonalizationPreference.unset,
        );
        var completed = false;
        await tester.pumpWidget(
          buildScreen(
            repo: repo,
            fakeAds: fakeAds,
            onCompleted: () => completed = true,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('legal_consent_terms_checkbox')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('legal_consent_continue_button')));
        await tester.pumpAndSettle();

        expect(completed, isTrue);
        expect(repo.stored.acceptedVersion, LegalDocuments.legalDocsVersion);
        expect(repo.stored.ageConfirmed13Plus, isTrue);
        expect(repo.stored.acceptedAtUtcIso, isNotNull);
        expect(
          repo.stored.adPreference,
          AdPersonalizationPreference.nonPersonalized,
        );
        expect(
          fakeAds.adPersonalizationPreference,
          AdPersonalizationPreference.nonPersonalized,
        );
        expect(fakeAds.initializeCallCount, 1);
      },
    );

    testWidgets(
      'reklam kutusu işaretli devam edilirse personalized kaydedilir ve SDK başlar',
      (tester) async {
        final repo = FakeLegalConsentRepository();
        final fakeAds = FakeAdService(
          initialAdPreference: AdPersonalizationPreference.unset,
        );
        await tester.pumpWidget(
          buildScreen(repo: repo, fakeAds: fakeAds),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('legal_consent_terms_checkbox')));
        await tester.tap(find.byKey(const Key('legal_consent_ads_checkbox')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('legal_consent_continue_button')));
        await tester.pumpAndSettle();

        expect(
          repo.stored.adPreference,
          AdPersonalizationPreference.personalized,
        );
        expect(
          fakeAds.adPersonalizationPreference,
          AdPersonalizationPreference.personalized,
        );
        expect(fakeAds.initializeCallCount, 1);
      },
    );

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
