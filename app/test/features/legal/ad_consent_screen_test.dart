import 'package:app/core/ads/ad_providers.dart';
import 'package:app/core/ads/ad_service.dart';
import 'package:app/core/config/legal_documents.dart';
import 'package:app/core/legal/legal_consent_provider.dart';
import 'package:app/core/legal/legal_consent_repository.dart';
import 'package:app/core/legal/legal_consent_state.dart';
import 'package:app/core/widgets/secondary_button.dart';
import 'package:app/features/legal/presentation/ad_consent_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AdConsentScreen Widget Tests', () {
    Widget buildScreen({
      required FakeLegalConsentRepository repo,
      required FakeAdService fakeAdService,
      ValueChanged<AdPersonalizationPreference>? onSelected,
      Future<bool> Function(Uri)? urlLauncher,
    }) {
      return ProviderScope(
        overrides: [
          legalConsentRepositoryProvider.overrideWithValue(repo),
          legalConsentProvider.overrideWith(
            () => LegalConsentNotifier(
              initialStateOverride: LegalConsentState.accepted(
                adPreference: AdPersonalizationPreference.unset,
              ),
            ),
          ),
          adServiceProvider.overrideWithValue(fakeAdService),
          adConsentProvider.overrideWith(
            () => AdConsentNotifier(isAdsEnabledOverride: () => true),
          ),
        ],
        child: MaterialApp(
          home: AdConsentScreen(
            onSelected: onSelected,
            urlLauncher: urlLauncher,
          ),
        ),
      );
    }

    testWidgets('iki seçenek eşit boyut ve stilde SecondaryButton olarak sunulur',
        (tester) async {
      final repo = FakeLegalConsentRepository(
        initialState: LegalConsentState.accepted(
          adPreference: AdPersonalizationPreference.unset,
        ),
      );
      final fakeAds = FakeAdService(
        initialAdPreference: AdPersonalizationPreference.unset,
      );

      await tester.pumpWidget(
        buildScreen(repo: repo, fakeAdService: fakeAds),
      );
      await tester.pumpAndSettle();

      final personalizedFinder =
          find.byKey(const Key('ad_consent_personalized_button'));
      final nonPersonalizedFinder =
          find.byKey(const Key('ad_consent_non_personalized_button'));

      expect(personalizedFinder, findsOneWidget);
      expect(nonPersonalizedFinder, findsOneWidget);

      final btn1 = tester.widget<SecondaryButton>(personalizedFinder);
      final btn2 = tester.widget<SecondaryButton>(nonPersonalizedFinder);
      expect(btn1.height, btn2.height);
      expect(btn1.backgroundColor, btn2.backgroundColor);
      expect(btn1.borderColor, btn2.borderColor);
      expect(btn1.textColor, btn2.textColor);
      expect(
        tester.getSize(personalizedFinder),
        tester.getSize(nonPersonalizedFinder),
      );
    });

    testWidgets('kişiselleştirilmemiş seçimi servise yazılır ve reklamı başlatır',
        (tester) async {
      final repo = FakeLegalConsentRepository(
        initialState: LegalConsentState.accepted(
          adPreference: AdPersonalizationPreference.unset,
        ),
      );
      final fakeAds = FakeAdService(
        initialAdPreference: AdPersonalizationPreference.unset,
      );
      AdPersonalizationPreference? chosen;

      await tester.pumpWidget(
        buildScreen(
          repo: repo,
          fakeAdService: fakeAds,
          onSelected: (pref) => chosen = pref,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('ad_consent_non_personalized_button')),
      );
      await tester.pumpAndSettle();

      expect(chosen, AdPersonalizationPreference.nonPersonalized);
      expect(
        repo.stored.adPreference,
        AdPersonalizationPreference.nonPersonalized,
      );
      expect(
        fakeAds.adPersonalizationPreference,
        AdPersonalizationPreference.nonPersonalized,
      );
      expect(fakeAds.initializeCallCount, 1);
    });

    testWidgets('Aydınlatma Metni bağlantısı harici URL açar', (tester) async {
      final repo = FakeLegalConsentRepository();
      final fakeAds = FakeAdService();
      Uri? opened;

      await tester.pumpWidget(
        buildScreen(
          repo: repo,
          fakeAdService: fakeAds,
          urlLauncher: (uri) async {
            opened = uri;
            return true;
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('ad_consent_privacy_link')));
      await tester.pumpAndSettle();

      expect(opened?.toString(), LegalDocuments.privacyPolicyUrl);
    });
  });
}
