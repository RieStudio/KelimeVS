import 'package:app/core/network/network_status_provider.dart';
import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/offline_splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('OfflineSplashScreen Widget Tests', () {
    testWidgets(
        '1. Çevrimdışı açılış ekranı no_internet.svg, başlık, açıklama ve tekrar dene butonu çizer; eski Wi-Fi ikonu ve soluk daire bulunmaz',
        (tester) async {
      bool retryPressed = false;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: OfflineSplashScreen(
              onRetry: () => retryPressed = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('offline_splash_screen')), findsOneWidget);
      final svgFinder = find.byType(SvgPicture);
      expect(svgFinder, findsOneWidget);
      final svgWidget = tester.widget<SvgPicture>(svgFinder);
      expect(
        (svgWidget.bytesLoader as SvgAssetLoader).assetName,
        equals(OfflineSplashScreen.noInternetAsset),
      );

      // Eski Wi-Fi ikonu ve soluk kırmızı daire artık olmamalı
      expect(find.byIcon(Icons.wifi_off_rounded), findsNothing);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration! as BoxDecoration).shape == BoxShape.circle &&
              (w.decoration! as BoxDecoration).color == AppColors.dangerSurface,
        ),
        findsNothing,
      );

      expect(find.text(AppStrings.noInternetTitle), findsOneWidget);
      expect(find.text(AppStrings.noInternetMessage), findsOneWidget);
      expect(find.byKey(const Key('offline_splash_retry_button')), findsOneWidget);
      expect(find.text(AppStrings.retryConnection), findsOneWidget);

      await tester.tap(find.byKey(const Key('offline_splash_retry_button')));
      await tester.pump();

      expect(retryPressed, true);
    });

    testWidgets('2. OfflineSplashScreen açıkken global şerit bastırılır', (tester) async {
      late WidgetRef savedRef;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Consumer(
              builder: (context, ref, _) {
                savedRef = ref;
                return OfflineSplashScreen(onRetry: () {});
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(savedRef.read(isOfflineBannerSuppressedProvider), true);
    });

    testWidgets(
        '3. 320x640 ve 360x800 ekranlarda textScale 1.5 ile taşma olmaz; SVG dekoratif olarak ExcludeSemantics içindedir',
        (tester) async {
      for (final size in const [Size(320, 640), Size(360, 800)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final semanticsHandle = tester.ensureSemantics();
        try {
          await tester.pumpWidget(
            MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: const TextScaler.linear(1.5),
              ),
              child: ProviderScope(
                child: MaterialApp(
                  theme: AppTheme.lightTheme,
                  home: OfflineSplashScreen(onRetry: () {}),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);

          final svgFinder = find.byType(SvgPicture);
          expect(svgFinder, findsOneWidget);
          final svgWidget = tester.widget<SvgPicture>(svgFinder);
          expect(svgWidget.excludeFromSemantics, isTrue);

          final svgSize = tester.getSize(svgFinder);
          if (size.width == 360) {
            expect(svgSize.width, equals(180.0));
          } else {
            expect(svgSize.width, equals(160.0));
          }

          // SvgPicture'ın ata ExcludeSemantics widget'ı olmalı ve semantics ağacında ayrı etiket üretmemeli
          expect(
            find.ancestor(
              of: svgFinder,
              matching: find.byType(ExcludeSemantics),
            ),
            findsAtLeastNWidgets(1),
          );

          final rootNode = tester.getSemantics(
            find.byKey(const Key('offline_splash_screen')),
          );
          final labels = <String>[];
          void collectLabels(SemanticsNode node) {
            if (node.label.isNotEmpty) {
              labels.add(node.label);
            }
            node.visitChildren((child) {
              collectLabels(child);
              return true;
            });
          }
          collectLabels(rootNode);

          expect(labels, contains(AppStrings.noInternetTitle));
          expect(labels, contains(AppStrings.noInternetMessage));
          expect(
            labels.any((l) => l.contains(AppStrings.retryConnection)),
            isTrue,
          );
          expect(labels.length, equals(3));
        } finally {
          semanticsHandle.dispose();
        }
      }
    });
  });
}

