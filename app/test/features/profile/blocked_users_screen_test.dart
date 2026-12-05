import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimens.dart';
import 'package:app/core/widgets/empty_state_card.dart';
import 'package:app/core/widgets/secondary_button.dart';
import 'package:app/features/profile/application/blocked_users_notifier.dart';
import 'package:app/features/profile/data/blocked_users_api_client.dart';
import 'package:app/features/profile/domain/blocked_user_model.dart';
import 'package:app/features/profile/presentation/blocked_users_screen.dart';

class FakeBlockedUsersApiClient implements BlockedUsersApiClient {
  List<BlockedUser> usersToReturn;
  bool unblockCalled = false;
  String? unblockedId;

  FakeBlockedUsersApiClient({this.usersToReturn = const []});

  @override
  Future<List<BlockedUser>> getBlockedUsers() async => usersToReturn;

  @override
  Future<bool> unblockUser(String id) async {
    unblockCalled = true;
    unblockedId = id;
    usersToReturn = usersToReturn.where((u) => u.id != id).toList();
    return true;
  }

  @override
  Future<BlockUserResult> blockUser(String matchId) async =>
      const BlockUserSuccess('new_block_id');

  @override
  Future<ReportUserResult> reportUser({
    required String matchId,
    required String reason,
  }) async =>
      const ReportUserSuccess();
}

class DelayedUnblockApiClient extends FakeBlockedUsersApiClient {
  final Completer<bool> completer = Completer<bool>();

  DelayedUnblockApiClient({super.usersToReturn});

  @override
  Future<bool> unblockUser(String id) async {
    unblockCalled = true;
    unblockedId = id;
    final res = await completer.future;
    usersToReturn = usersToReturn.where((u) => u.id != id).toList();
    return res;
  }
}

Finder findSvgAsset(String assetName) {
  return find.byWidgetPredicate((widget) {
    if (widget is SvgPicture) {
      final loader = widget.bytesLoader;
      if (loader is SvgAssetLoader) {
        return loader.assetName == assetName;
      }
    }
    return false;
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget buildTestScreen(FakeBlockedUsersApiClient client) {
    return ProviderScope(
      overrides: [
        blockedUsersApiClientProvider.overrideWithValue(client),
      ],
      child: const MaterialApp(
        home: BlockedUsersScreen(),
      ),
    );
  }

  testWidgets('1. Engel listesi boşken boş durum kartı ve ikonu gösterilir, ortak EmptyStateCard dekorasyonunu kullanır', (tester) async {
    final client = FakeBlockedUsersApiClient(usersToReturn: []);
    await tester.pumpWidget(buildTestScreen(client));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.blockedUsersTitle), findsOneWidget);
    expect(find.text(AppStrings.emptyBlockedUsers), findsOneWidget);
    expect(find.text(AppStrings.emptyBlockedUsersSubtitle), findsOneWidget);

    final emptyCardFinder = find.byType(EmptyStateCard);
    expect(emptyCardFinder, findsOneWidget);

    // Boş durum kalkan ikonu kontrolü
    final iconFinder = findSvgAsset(BlockedUsersScreen.emptyIconAsset);
    expect(iconFinder, findsOneWidget);

    final svgWidget = tester.widget<SvgPicture>(iconFinder);
    expect(svgWidget.width, BlockedUsersScreen.emptyIconSize);
    expect(svgWidget.height, BlockedUsersScreen.emptyIconSize);
    expect(svgWidget.colorFilter, isNull);

    // İkonun dekoratif olup ExcludeSemantics ile sarmalandığı doğrulanır
    final excludedAncestor = find.ancestor(
      of: iconFinder,
      matching: find.byType(ExcludeSemantics),
    );
    expect(excludedAncestor, findsOneWidget);

    // İkonun başlığın üstünde yer aldığı ve aralarında boşluk olduğu doğrulanır
    final iconRect = tester.getRect(iconFinder);
    final titleRect = tester.getRect(find.text(AppStrings.emptyBlockedUsers));
    expect(iconRect.bottom, lessThan(titleRect.top));
    expect(titleRect.top - iconRect.bottom, closeTo(AppDimens.space16, 0.5));

    final container = tester.widget<Container>(
      find.descendant(of: emptyCardFinder, matching: find.byType(Container)).first,
    );
    final decoration = container.decoration as BoxDecoration;
    expect(decoration.color, AppColors.card);
    expect(decoration.borderRadius, AppDimens.borderRadiusListCard);
    expect(decoration.border?.top.color, AppColors.ink);
    expect(decoration.border?.top.width, AppDimens.borderThick);
    expect(decoration.boxShadow, AppDimens.shadowQuestionCard);
  });

  testWidgets('2. Engellenen kullanıcılar listelenir ve boş durum ikonu gösterilmez', (tester) async {
    final users = [
      const BlockedUser(id: 'b1', nickname: 'Ali', blockedAt: 1729000000000),
      const BlockedUser(id: 'b2', nickname: 'Veli', blockedAt: 1729100000000),
    ];
    final client = FakeBlockedUsersApiClient(usersToReturn: users);
    await tester.pumpWidget(buildTestScreen(client));
    await tester.pumpAndSettle();

    expect(find.text('Ali'), findsOneWidget);
    expect(find.text('Veli'), findsOneWidget);
    expect(find.widgetWithText(SecondaryButton, AppStrings.unblockAction), findsNWidgets(2));

    // Liste doluyken boş durum ikonu ve kartı bulunmaz
    expect(findSvgAsset(BlockedUsersScreen.emptyIconAsset), findsNothing);
    expect(find.byType(EmptyStateCard), findsNothing);
  });

  testWidgets('3. Kaldır butonuna basıldığında unblockUser çağrılır ve SnackBar gösterilir', (tester) async {
    final users = [
      const BlockedUser(id: 'b1', nickname: 'Ali', blockedAt: 1729000000000),
    ];
    final client = FakeBlockedUsersApiClient(usersToReturn: users);
    await tester.pumpWidget(buildTestScreen(client));
    await tester.pumpAndSettle();

    expect(find.text('Ali'), findsOneWidget);

    await tester.tap(find.widgetWithText(SecondaryButton, AppStrings.unblockAction));
    await tester.pumpAndSettle();

    expect(client.unblockCalled, isTrue);
    expect(client.unblockedId, 'b1');
    expect(find.text('Ali'), findsNothing);
    expect(find.text(AppStrings.unblockSuccess), findsOneWidget);
    expect(find.text(AppStrings.emptyBlockedUsers), findsOneWidget);
  });

  testWidgets('4. Boş liste yüklendikten sonra engelleme yapılınca liste yeniden açıldığında yeni engellenen görünür (autoDispose & taze veri)', (tester) async {
    final client = FakeBlockedUsersApiClient(usersToReturn: []);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          blockedUsersApiClientProvider.overrideWithValue(client),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const BlockedUsersScreen(),
                        ),
                      );
                    },
                    child: const Text('Engellenenleri Aç'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Ekranı aç: liste boştur
    await tester.tap(find.text('Engellenenleri Aç'));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.emptyBlockedUsers), findsOneWidget);
    expect(find.text('YeniEngellenen'), findsNothing);

    // 2. Geri çık (ekran kapatılır -> autoDispose tetiklenir)
    await tester.tap(find.bySemanticsLabel(AppStrings.back));
    await tester.pumpAndSettle();

    // 3. Sunucuda yeni bir engelleme gerçekleşti
    client.usersToReturn = [
      const BlockedUser(id: 'b_new', nickname: 'YeniEngellenen', blockedAt: 1729000000000),
    ];

    // 4. Ekran tekrar açılır
    await tester.tap(find.text('Engellenenleri Aç'));
    await tester.pumpAndSettle();

    // 5. autoDispose sayesinde provider yeniden build olmuş ve taze veriyi çekmiştir
    expect(find.text('YeniEngellenen'), findsOneWidget);
    expect(find.text(AppStrings.emptyBlockedUsers), findsNothing);
  });

  testWidgets('5. Provider açıkken ref.invalidate çağrılırsa liste anında yeniden çekilir', (tester) async {
    final client = FakeBlockedUsersApiClient(usersToReturn: []);
    late WidgetRef capturedRef;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          blockedUsersApiClientProvider.overrideWithValue(client),
        ],
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, child) {
              capturedRef = ref;
              return const BlockedUsersScreen();
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.emptyBlockedUsers), findsOneWidget);

    // Sunucuya yeni veri eklendi
    client.usersToReturn = [
      const BlockedUser(id: 'b_active', nickname: 'CanliEngellenen', blockedAt: 1729000000000),
    ];

    // Maç sonu ekranında olduğu gibi ref.invalidate(blockedUsersProvider) çağrılır
    capturedRef.invalidate(blockedUsersProvider);
    await tester.pumpAndSettle();

    expect(find.text('CanliEngellenen'), findsOneWidget);
    expect(find.text(AppStrings.emptyBlockedUsers), findsNothing);
  });

  testWidgets('6. Kaldır butonuna basılı tutulduğunda basma efekti (3 px kayma, gölgenin kalkması) gerçekleşir ve bırakınca eski haline döner', (tester) async {
    final users = [
      const BlockedUser(id: 'b1', nickname: 'Ali', blockedAt: 1729000000000),
    ];
    final client = FakeBlockedUsersApiClient(usersToReturn: users);
    await tester.pumpWidget(buildTestScreen(client));
    await tester.pumpAndSettle();

    final buttonFinder = find.widgetWithText(SecondaryButton, AppStrings.unblockAction);
    expect(buttonFinder, findsOneWidget);

    final innerContainerFinder = find.descendant(
      of: buttonFinder,
      matching: find.byType(Container),
    ).first;

    final initialTop = tester.getTopLeft(innerContainerFinder).dy;
    var dec = tester.widget<Container>(innerContainerFinder).decoration as BoxDecoration;
    expect(dec.boxShadow, isNotEmpty);
    expect(dec.boxShadow!.first.offset, const Offset(0, 4));

    final gesture = await tester.startGesture(tester.getCenter(buttonFinder));
    // ListView içindeki kPressTimeout (100 ms) gecikmesini ve butonun 90 ms kayma animasyonunu işlet
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 90));

    expect(tester.getTopLeft(innerContainerFinder).dy, closeTo(initialTop + 3.0, 0.01));
    dec = tester.widget<Container>(innerContainerFinder).decoration as BoxDecoration;
    expect(dec.boxShadow, isEmpty);

    await gesture.up();
    await tester.pumpAndSettle();

    expect(client.unblockCalled, isTrue);
    expect(client.unblockedId, 'b1');
  });

  testWidgets('7. Kaldır butonu devre dışı (onPressed: null) olduğunda basma efekti çalışmaz', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: SecondaryButton(
              text: AppStrings.unblockAction,
              height: 42,
              width: 84,
              onPressed: null,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final buttonFinder = find.widgetWithText(SecondaryButton, AppStrings.unblockAction);
    final innerContainerFinder = find.descendant(
      of: buttonFinder,
      matching: find.byType(Container),
    ).first;

    final initialTop = tester.getTopLeft(innerContainerFinder).dy;
    final dec = tester.widget<Container>(innerContainerFinder).decoration as BoxDecoration;
    expect(dec.boxShadow, isNotEmpty);

    final gesture = await tester.startGesture(tester.getCenter(buttonFinder));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));

    expect(tester.getTopLeft(innerContainerFinder).dy, closeTo(initialTop, 0.01));
    final pressedDec = tester.widget<Container>(innerContainerFinder).decoration as BoxDecoration;
    expect(pressedDec.boxShadow, isNotEmpty);

    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('8. Kaldır butonuna (ListView içindeki SecondaryButton) hızlı dokunulduğunda (tester.tap) basma efekti ilk karede görünür ve unblock bir kez tetiklenir', (tester) async {
    final users = [
      const BlockedUser(id: 'b2', nickname: 'Mehmet', blockedAt: 1729000000000),
    ];
    final client = DelayedUnblockApiClient(usersToReturn: users);
    await tester.pumpWidget(buildTestScreen(client));
    await tester.pumpAndSettle();

    final buttonFinder = find.widgetWithText(SecondaryButton, AppStrings.unblockAction);
    expect(buttonFinder, findsOneWidget);

    final innerContainerFinder = find.descendant(
      of: buttonFinder,
      matching: find.byType(Container),
    ).first;

    final initialTop = tester.getTopLeft(innerContainerFinder).dy;
    var dec = tester.widget<Container>(innerContainerFinder).decoration as BoxDecoration;
    expect(dec.boxShadow, isNotEmpty);

    // ListView içinde hızlı dokun (tap down & up aynı anda)
    await tester.tap(buttonFinder);
    await tester.pump();

    // Listener sayesinde ListView jest gecikmesine takılmadan ilk karede gölge kalkar
    dec = tester.widget<Container>(innerContainerFinder).decoration as BoxDecoration;
    expect(dec.boxShadow, isEmpty);

    // 90 ms sonra aşağı kayma (3 px) gerçekleşir
    await tester.pump(const Duration(milliseconds: 90));
    expect(tester.getTopLeft(innerContainerFinder).dy, closeTo(initialTop + 3.0, 0.01));

    // Async unblock işlemini tamamla ve sayfanın yerleşmesine izin ver
    client.completer.complete(true);
    await tester.pumpAndSettle();

    expect(client.unblockCalled, isTrue);
    expect(client.unblockedId, 'b2');
    expect(find.text('Mehmet'), findsNothing);
  });
}
