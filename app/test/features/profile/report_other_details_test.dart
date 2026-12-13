import 'dart:async';

import 'package:app/core/network/network_status_provider.dart';
import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/widgets/primary_button.dart';
import 'package:app/features/auth/data/auth_repository.dart';
import 'package:app/features/profile/application/public_profile_provider.dart';
import 'package:app/features/profile/domain/public_profile_model.dart';
import 'package:app/features/profile/presentation/public_profile_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeUser implements User {
  @override
  final String uid;
  _FakeUser(this.uid);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthRepo implements AuthRepository {
  final _FakeUser _user;
  _FakeAuthRepo(String uid) : _user = _FakeUser(uid);

  @override
  User? get currentUser => _user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _OnlineNetworkNotifier extends NetworkStatusNotifier {
  @override
  NetworkState build() => const NetworkState(status: NetworkStatus.online);
}

class _RecordingPublicProfileService implements PublicProfileService {
  final List<({String uid, String reason, String? details})> reportCalls = [];
  Object? errorToThrow;
  Completer<String>? pendingCompleter;

  @override
  Future<String> reportUser(
    String uid,
    String reason, {
    String? details,
  }) async {
    reportCalls.add((uid: uid, reason: reason, details: details));
    if (pendingCompleter != null) {
      return pendingCompleter!.future;
    }
    if (errorToThrow != null) {
      throw errorToThrow!;
    }
    return 'rep_ok';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const targetProfile = PublicProfile(
    uid: 'u_target',
    nickname: 'RakipOyuncu',
    equippedFrame: 'classic',
    avatarId: 'm2',
  );

  Future<void> pumpProfile(
    WidgetTester tester,
    _RecordingPublicProfileService service, {
    EdgeInsets viewInsets = EdgeInsets.zero,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_FakeAuthRepo('u_me')),
          networkStatusProvider.overrideWith(_OnlineNetworkNotifier.new),
          publicProfileServiceProvider.overrideWithValue(service),
          publicProfileProvider('u_target')
              .overrideWith((ref) async => targetProfile),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(viewInsets: viewInsets),
              child: const PublicProfileScreen(uid: 'u_target'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openReportReasonDialog(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('public_profile_more_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('public_profile_report_action')));
    await tester.pumpAndSettle();
  }

  Future<void> openOtherDetailsDialog(WidgetTester tester) async {
    await openReportReasonDialog(tester);
    await tester.tap(find.byKey(const Key('report_reason_other')));
    await tester.pumpAndSettle();
  }

  PrimaryButton submitButtonWidget(WidgetTester tester) {
    return tester.widget<PrimaryButton>(
      find.byKey(const Key('report_other_submit_button')),
    );
  }

  group('UnicodeCodePointLengthLimitingFormatter', () {
    const formatter = UnicodeCodePointLengthLimitingFormatter(300);

    test('300 emoji (UTF-16 length 600) geçerli, 301. emoji 300 code pointte kesilir', () {
      final emojis300 = '😀' * 300;
      expect(emojis300.length, 600);
      expect(emojis300.runes.length, 300);

      final keep = formatter.formatEditUpdate(
        TextEditingValue.empty,
        TextEditingValue(
          text: emojis300,
          selection: TextSelection.collapsed(offset: emojis300.length),
        ),
      );
      expect(keep.text.runes.length, 300);

      final emojis301 = '😀' * 301;
      final truncated = formatter.formatEditUpdate(
        TextEditingValue(text: emojis300),
        TextEditingValue(
          text: emojis301,
          selection: TextSelection.collapsed(offset: emojis301.length),
        ),
      );
      expect(truncated.text.runes.length, 300);
      expect(truncated.text, emojis300);
    });

    test('ZWJ emoji dizisi (7 code point) runes ile sayılarak sunucuyla uyumlu kesilir', () {
      // 👨‍👩‍👧‍👦 = 7 Unicode code point (Array.from ile 7)
      const familyEmoji = '👨‍👩‍👧‍👦';
      expect(familyEmoji.runes.length, 7);

      const smallFormatter = UnicodeCodePointLengthLimitingFormatter(10);
      final input = '$familyEmoji$familyEmoji'; // 14 code point
      final formatted = smallFormatter.formatEditUpdate(
        TextEditingValue.empty,
        TextEditingValue(
          text: input,
          selection: TextSelection.collapsed(offset: input.length),
        ),
      );
      expect(formatted.text.runes.length, 10);
    });
  });

  group('PublicProfileScreen - Diğer raporu serbest metin akışı', () {
    testWidgets('(a) Diğer seçilince açıklama penceresi açılır, doğrudan gönderim yapılmaz',
        (tester) async {
      final service = _RecordingPublicProfileService();
      await pumpProfile(tester, service);

      await openOtherDetailsDialog(tester);

      expect(find.byKey(const Key('public_profile_report_other_dialog')), findsOneWidget);
      expect(find.text(AppStrings.reportOtherDialogTitle), findsOneWidget);
      expect(find.byKey(const Key('report_other_details_field')), findsOneWidget);
      expect(find.text('0/300'), findsOneWidget);
      expect(service.reportCalls, isEmpty);
    });

    testWidgets('(b) 0, 1, 2 karakter ve yalnız boşluk/satır sonu -> Gönder pasif; 3+ karakter -> aktif',
        (tester) async {
      final service = _RecordingPublicProfileService();
      await pumpProfile(tester, service);
      await openOtherDetailsDialog(tester);

      final field = find.byKey(const Key('report_other_details_field'));

      // 0 karakter
      expect(submitButtonWidget(tester).onPressed, isNull);

      // 1 karakter
      await tester.enterText(field, 'a');
      await tester.pump();
      expect(submitButtonWidget(tester).onPressed, isNull);

      // 2 karakter
      await tester.enterText(field, 'ab');
      await tester.pump();
      expect(submitButtonWidget(tester).onPressed, isNull);

      // Yalnız boşluk ve satır sonu
      await tester.enterText(field, '   \n\n  ');
      await tester.pump();
      expect(submitButtonWidget(tester).onPressed, isNull);

      // Trim sonrası 2 karakter
      await tester.enterText(field, '  ab  ');
      await tester.pump();
      expect(submitButtonWidget(tester).onPressed, isNull);

      // Trim sonrası 3 karakter -> aktif
      await tester.enterText(field, '  abc  ');
      await tester.pump();
      expect(submitButtonWidget(tester).onPressed, isNotNull);
    });

    testWidgets('(c) Gönder -> reportUser(uid, other, details: trim) çağrılır, başarıda pencere kapanır',
        (tester) async {
      final service = _RecordingPublicProfileService();
      await pumpProfile(tester, service);
      await openOtherDetailsDialog(tester);

      await tester.enterText(
        find.byKey(const Key('report_other_details_field')),
        '  Oyun içinde uygunsuz davranış  ',
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('report_other_submit_button')));
      await tester.pumpAndSettle();

      expect(service.reportCalls, hasLength(1));
      expect(service.reportCalls.first.uid, 'u_target');
      expect(service.reportCalls.first.reason, 'other');
      expect(
        service.reportCalls.first.details,
        'Oyun içinde uygunsuz davranış',
      );
      expect(find.byKey(const Key('public_profile_report_other_dialog')), findsNothing);
      expect(find.text(AppStrings.reportSuccess), findsOneWidget);
    });

    testWidgets('(d) Diğer 3 sebep details olmadan doğrudan gönderilir', (tester) async {
      for (final reason in [
        'inappropriate_nickname',
        'cheating',
        'profile_photo',
      ]) {
        final service = _RecordingPublicProfileService();
        await pumpProfile(tester, service);
        await openReportReasonDialog(tester);

        await tester.tap(find.byKey(Key('report_reason_$reason')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('public_profile_report_other_dialog')), findsNothing);
        expect(service.reportCalls, hasLength(1));
        expect(service.reportCalls.first.reason, reason);
        expect(service.reportCalls.first.details, isNull);
      }
    });

    testWidgets('(e) 300 karakter sınırı: 301. karakter/yapıştırma kesilir ve sayaç doğru',
        (tester) async {
      final service = _RecordingPublicProfileService();
      await pumpProfile(tester, service);
      await openOtherDetailsDialog(tester);

      final field = find.byKey(const Key('report_other_details_field'));
      final pasted350 = 'k' * 350;
      await tester.enterText(field, pasted350);
      await tester.pump();

      final textField = tester.widget<TextField>(field);
      expect(textField.controller!.text.runes.length, 300);
      expect(find.text('300/300'), findsOneWidget);

      // Emoji yapıştırma testi: 305 emoji -> 300 emoji
      await tester.enterText(field, '😀' * 305);
      await tester.pump();
      expect(textField.controller!.text.runes.length, 300);
      expect(find.text('300/300'), findsOneWidget);
    });

    testWidgets('(g) Hata durumunda metin korunur ve pencere açık kalır; gönderim sürerken çift dokunma engelli',
        (tester) async {
      final service = _RecordingPublicProfileService();
      final completer = Completer<String>();
      service.pendingCompleter = completer;

      await pumpProfile(tester, service);
      await openOtherDetailsDialog(tester);

      final field = find.byKey(const Key('report_other_details_field'));
      const typedText = 'Bu metin hatada kaybolmamalı';
      await tester.enterText(field, typedText);
      await tester.pump();

      // İlk dokunuş -> gönderim başlar, buton pasif olur
      await tester.tap(find.byKey(const Key('report_other_submit_button')));
      await tester.pump();
      expect(submitButtonWidget(tester).onPressed, isNull);

      // Çift dokunma denemesi -> ikinci çağrı olmamalı
      await tester.tap(find.byKey(const Key('report_other_submit_button')));
      await tester.pump();
      expect(service.reportCalls, hasLength(1));

      // Hata ile tamamla -> pencere açık kalır, metin korunur, hata SnackBar görünür
      completer.completeError(
        const PublicProfileException(
          kind: PublicProfileErrorKind.invalidDetails,
          message: AppStrings.reportOtherInvalidDetails,
          statusCode: 400,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('public_profile_report_other_dialog')), findsOneWidget);
      final textField = tester.widget<TextField>(field);
      expect(textField.controller!.text, typedText);
      expect(submitButtonWidget(tester).onPressed, isNotNull);
      expect(find.text(AppStrings.reportOtherInvalidDetails), findsOneWidget);
    });

    testWidgets('(h) 320 dp ve 390 dp genişlikte, klavye (viewInsets) açıkken overflow yok',
        (tester) async {
      for (final width in [320.0, 390.0]) {
        tester.view.physicalSize = Size(width, 568.0);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final service = _RecordingPublicProfileService();
        await pumpProfile(
          tester,
          service,
          viewInsets: const EdgeInsets.only(bottom: 260),
        );
        await openOtherDetailsDialog(tester);

        await tester.enterText(
          find.byKey(const Key('report_other_details_field')),
          'Kısa bir açıklama metni\nİkinci satır\nÜçüncü satır',
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('public_profile_report_other_dialog')), findsOneWidget);

        // Sonraki genişlik iterasyonu için pencereyi kapat
        await tester.tap(find.byKey(const Key('report_other_cancel_button')));
        await tester.pumpAndSettle();
      }
    });
  });
}
