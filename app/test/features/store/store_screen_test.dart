import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/network/network_status_provider.dart';
import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/widgets/coin_pill.dart';
import 'package:app/core/widgets/player_avatar.dart';
import 'package:app/features/auth/data/auth_repository.dart';
import 'package:app/features/game/application/match_history_provider.dart';
import 'package:app/features/game/domain/history/match_history_entry.dart';
import 'package:app/features/game/domain/history/match_history_repository.dart';
import 'package:app/features/home/presentation/home_screen.dart';
import 'package:app/features/profile/application/profile_notifier.dart';
import 'package:app/features/profile/data/profile_api_client.dart';
import 'package:app/features/profile/data/profile_repository.dart';
import 'package:app/features/profile/domain/economy_config.dart';
import 'package:app/features/store/application/store_notifier.dart';
import 'package:app/features/store/data/store_api_client.dart';
import 'package:app/features/store/domain/models/store_item.dart';
import 'package:app/features/store/presentation/store_screen.dart';
import 'package:app/features/store/presentation/widgets/purchase_bottom_sheet.dart';
import 'package:app/features/store/presentation/widgets/store_frame_card.dart';

class FakeMatchHistoryRepository implements MatchHistoryRepository {
  @override
  Future<void> add(MatchHistoryEntry entry) async {}

  @override
  Future<List<MatchHistoryEntry>> loadRecent() async => const [];

  @override
  Future<void> clear() async {}
}

class FakeStoreApiClient implements StoreApiClient {
  int coins;
  String equippedFrame;
  final Set<String> ownedItems;
  bool shouldFailPurchase;
  bool shouldFailEquip;
  bool shouldReturnNullOnGetStore;
  int getStoreCallCount = 0;

  final List<String> equipHistory = [];
  StoreEquipResult? customEquipResult;
  StorePurchaseResult? customPurchaseResult;

  FakeStoreApiClient({
    this.coins = 500,
    this.equippedFrame = 'classic',
    Set<String>? owned,
    this.shouldFailPurchase = false,
    this.shouldFailEquip = false,
    this.shouldReturnNullOnGetStore = false,
    this.customEquipResult,
    this.customPurchaseResult,
  }) : ownedItems = owned ?? {'classic'};

  @override
  Future<StoreState?> getStore() async {
    getStoreCallCount++;
    if (shouldReturnNullOnGetStore) {
      return null;
    }
    const catalog = [
      ('classic', 'Klasik', 0),
      ('mint', 'Nane', 100),
      ('sunset', 'Gün Batımı', 150),
      ('ocean', 'Okyanus', 150),
      ('gold', 'Altın', 300),
      ('neon', 'Neon', 300),
      ('rainbow', 'Gökkuşağı', 500),
      ('diamond', 'Elmas', 800),
    ];

    final items = catalog.map((c) {
      final isOwned = ownedItems.contains(c.$1);
      return StoreItem.fromJson({
        'id': c.$1,
        'name': c.$2,
        'cost': c.$3,
        'isOwned': isOwned,
        'isEquipped': equippedFrame == c.$1,
      });
    }).toList();

    return StoreState(
      coins: coins,
      equippedFrame: equippedFrame,
      items: items,
    );
  }

  @override
  Future<StorePurchaseResult> purchaseItem(String itemId) async {
    if (customPurchaseResult != null) {
      return customPurchaseResult!;
    }
    if (shouldFailPurchase) {
      return const StorePurchaseNotEnoughCoins();
    }
    final price = itemId == 'mint' ? 100 : 300;
    if (coins < price) {
      return const StorePurchaseNotEnoughCoins();
    }
    coins -= price;
    ownedItems.add(itemId);
    return StorePurchaseSuccess(coins: coins, itemId: itemId);
  }

  @override
  Future<StoreEquipResult> equipFrame(String frameId) async {
    equipHistory.add(frameId);
    if (customEquipResult != null) {
      return customEquipResult!;
    }
    if (shouldFailEquip) {
      return const StoreEquipNotOwned();
    }
    if (!ownedItems.contains(frameId)) {
      return const StoreEquipNotOwned();
    }
    equippedFrame = frameId;
    return StoreEquipSuccess(frameId);
  }

  @override
  Future<StorePurchaseEnergyResult> purchaseEnergy(String pack) async {
    return StorePurchaseEnergySuccess(
      coins: coins,
      energy: 5,
      max: 5,
      nextEnergyAtMs: null,
      serverNowMs: DateTime.now().millisecondsSinceEpoch,
      pack: pack,
    );
  }
}

class FakeProfileApiClient implements ProfileApiClient {
  @override
  Future<UserProfileModel?> getProfile() async => null;
  @override
  Future<ProfileUpdateResult> updateNickname(String nickname) async =>
      ProfileUpdateSuccess(nickname);
  @override
  Future<bool> deleteProfile() async => true;
  @override
  Future<bool> updateAllowMatchRequests(bool allow) async => true;
  @override
  Future<DailyCalendarClaimResult> claimDailyCalendar() async =>
      const DailyCalendarClaimNetworkError();
  @override
  Future<PhotoSettingResult> setPhotoSetting({bool? enabled, bool? noticeSeen}) async => const PhotoSettingSuccess(useGooglePhoto: true, photoNoticeSeen: true);


  @override
  Future<AvatarUpdateResult> setAvatar(String avatarId) async =>
      AvatarUpdateSuccess(avatarId);
}

class FakeProfileRepository implements ProfileRepository {
  String? _nickname = 'Deniz';
  int _coins = 500;
  String _equippedFrame = 'classic';
  bool _syncPending = false;

  @override
  Future<String?> getNickname() async => _nickname;
  @override
  Future<void> setNickname(String nickname) async => _nickname = nickname;
  @override
  Future<bool> hasNickname() async => _nickname != null && _nickname!.isNotEmpty;
  @override
  Future<int> getCoins({int defaultCoins = 100}) async => _coins;
  @override
  Future<void> setCoins(int coins) async => _coins = coins;
  @override
  Future<String> getEquippedFrame({String defaultFrame = 'classic'}) async =>
      _equippedFrame;
  @override
  Future<void> setEquippedFrame(String frame) async => _equippedFrame = frame;
  @override
  Future<String> getAvatarId({String defaultAvatarId = 'm1'}) async => defaultAvatarId;
  @override
  Future<void> setAvatarId(String avatarId) async {}
  @override
  Future<bool> isNicknameSyncPending() async => _syncPending;
  @override
  Future<void> setNicknameSyncPending(bool pending) async =>
      _syncPending = pending;
  @override
  Future<UserStats> getStats({String? uid}) async => const UserStats();
  @override
  Future<void> setStats(String uid, UserStats stats) async {}
  @override
  Future<EconomyConfig?> getEconomyConfig() async => null;
  @override
  Future<void> setEconomyConfig(EconomyConfig config) async {}
  @override
  Future<void> clear({String? uid}) async {}
}

class FakeAuthRepository implements AuthRepository {
  @override
  bool get isAuthenticated => true;
  @override
  bool get isGoogleLinked => false;
  @override
  String? get linkedEmail => null;
  @override
  User? get currentUser => null;
  @override
  Stream<User?> authStateChanges() => const Stream.empty();
  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async => 'token';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget createStoreScreen({
  required StoreApiClient storeClient,
  ProfileRepository? profileRepo,
}) {
  final repo = profileRepo ?? FakeProfileRepository();
  return ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
      storeApiClientProvider.overrideWithValue(storeClient),
      profileApiClientProvider.overrideWithValue(FakeProfileApiClient()),
      profileRepositoryProvider.overrideWithValue(repo),
    ],
    child: const MaterialApp(
      home: StoreScreen(),
    ),
  );
}

void main() {
  group('StoreScreen Tests', () {
    testWidgets('renders title, CoinPill and all catalog items',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeClient = FakeStoreApiClient(coins: 500);
      await tester.pumpWidget(createStoreScreen(storeClient: fakeClient));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.storeTitle), findsOneWidget);
      expect(find.text('500'), findsOneWidget);
      expect(find.text(AppStrings.avatarFramesSection), findsOneWidget);

      // Frame cards exist, but frame names are not displayed visually
      expect(find.byKey(const ValueKey('store_frame_classic')), findsOneWidget);
      expect(find.byKey(const ValueKey('store_frame_mint')), findsOneWidget);
      expect(find.byKey(const ValueKey('store_frame_sunset')), findsOneWidget);
      expect(find.text(AppStrings.frameClassic), findsNothing);
      expect(find.text(AppStrings.frameMint), findsNothing);
      expect(find.text(AppStrings.frameSunset), findsNothing);

      // Klasik should show "Kuşanıldı"
      expect(find.text(AppStrings.equippedStatus), findsOneWidget);

      // Fiyat haplarında "0" görünmemeli, gerçek fiyatlar görünmeli
      expect(find.text('100'), findsOneWidget);
      expect(find.text('150'), findsNWidgets(2));
      expect(find.text('0'), findsNothing);
    });

    testWidgets('tapping buy opens PurchaseBottomSheet and completes purchase',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeClient = FakeStoreApiClient(coins: 500);
      await tester.pumpWidget(createStoreScreen(storeClient: fakeClient));
      await tester.pumpAndSettle();

      // Find Mint card (100 coins)
      final mintCard = find.byKey(const ValueKey('store_frame_mint'));
      expect(mintCard, findsOneWidget);

      // Tap buy on Mint
      final buyButton = find.descendant(
        of: mintCard,
        matching: find.byKey(const ValueKey('buy_mint')),
      );
      expect(buyButton, findsOneWidget);
      await tester.tap(buyButton);
      await tester.pumpAndSettle();

      // PurchaseBottomSheet should be open
      expect(find.byType(PurchaseBottomSheet), findsOneWidget);
      expect(find.text('100${AppStrings.coinSuffix}'), findsOneWidget);

      // Tap confirm button in sheet
      final confirmButton =
          find.text('${AppStrings.buyAction} (100${AppStrings.coinSuffix})');
      expect(confirmButton, findsOneWidget);
      await tester.tap(confirmButton);
      await tester.pumpAndSettle();

      // Modal closed, coins deducted to 400, OTOMATİK KUŞANMA YOK: kuşanılan hala classic
      expect(find.byType(PurchaseBottomSheet), findsNothing);
      expect(fakeClient.coins, equals(400));
      expect(fakeClient.equippedFrame, equals('classic'));
      expect(find.text('400'), findsOneWidget);
      expect(find.text(AppStrings.framePurchasedSuccess), findsOneWidget);

      // Kart artık Kuşan durumuna geçer
      final equipButton = find.descendant(
        of: mintCard,
        matching: find.text(AppStrings.equipAction),
      );
      expect(equipButton, findsOneWidget);
    });

    testWidgets(
        'satın alma sonrası otomatik kuşanma olmaz; ardından kuşanılınca mağaza, profil ve ana ekran tutarlıdır',
        (tester) async {
      final fakeClient = FakeStoreApiClient(coins: 500);
      final repo = FakeProfileRepository();

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
          storeApiClientProvider.overrideWithValue(fakeClient),
          profileApiClientProvider.overrideWithValue(FakeProfileApiClient()),
          profileRepositoryProvider.overrideWithValue(repo),
          matchHistoryRepositoryProvider
              .overrideWithValue(FakeMatchHistoryRepository()),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: StoreScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final mintCard = find.byKey(const ValueKey('store_frame_mint'));
      final classicCard = find.byKey(const ValueKey('store_frame_classic'));

      // 1. Mint satın al
      final buyButton = find.descendant(
        of: mintCard,
        matching: find.byKey(const ValueKey('buy_mint')),
      );
      await tester.ensureVisible(buyButton);
      await tester.pumpAndSettle();
      await tester.tap(buyButton);
      await tester.pumpAndSettle();

      await tester
          .tap(find.text('${AppStrings.buyAction} (100${AppStrings.coinSuffix})'));
      await tester.pumpAndSettle();

      // Satın alma sonrası:
      // a. Bakiye 400'e indi
      expect(fakeClient.coins, equals(400));
      expect(container.read(profileProvider).coins, equals(400));
      // b. Otomatik kuşanma yok: Kuşanılan çerçeve HALA 'classic'
      expect(fakeClient.equippedFrame, equals('classic'));
      expect(container.read(profileProvider).equippedFrame, equals('classic'));
      expect(await repo.getEquippedFrame(), equals('classic'));
      // c. Mağazada Mint kartı 'Kuşan' butonuna geçti, Klasik kartı 'Kuşanıldı'
      final mintEquipButton = find.descendant(
        of: mintCard,
        matching: find.text(AppStrings.equipAction),
      );
      expect(mintEquipButton, findsOneWidget);
      expect(
        find.descendant(
          of: classicCard,
          matching: find.text(AppStrings.equippedStatus),
        ),
        findsOneWidget,
      );

      // 2. Şimdi Mint'i kuşan
      await tester.ensureVisible(mintEquipButton);
      await tester.pumpAndSettle();
      await tester.tap(mintEquipButton);
      await tester.pumpAndSettle();

      // Kuşanma sonrası:
      // a. fakeClient'ta çerçeve artık 'mint'
      expect(fakeClient.equippedFrame, equals('mint'));
      // b. Profil state'inde çerçeve artık 'mint'
      expect(container.read(profileProvider).equippedFrame, equals('mint'));
      expect(await repo.getEquippedFrame(), equals('mint'));
      // c. Mağazada Mint kartı 'Kuşanıldı', Klasik kartı 'Kuşan'
      expect(
        find.descendant(
          of: mintCard,
          matching: find.text(AppStrings.equippedStatus),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: classicCard,
          matching: find.text(AppStrings.equipAction),
        ),
        findsOneWidget,
      );
      expect(find.text(AppStrings.frameEquippedSuccess), findsOneWidget);

      // 3. Ana ekranı render et ve avatarın Nane çerçevesini kullandığını doğrula
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: HomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Ana ekrandaki avatar Nane çerçeveli olmalıdır
      final avatarFinder = find.byType(PlayerAvatar);
      expect(avatarFinder, findsOneWidget);
      final avatarWidget = tester.widget<PlayerAvatar>(avatarFinder);
      expect(avatarWidget.frame, equals('mint'));
      expect(avatarWidget.name, equals('Deniz'));
      expect(find.text('400'), findsOneWidget); // HomeScreen CoinPill bakiyesi de 400 olmalı
    });

    testWidgets('equipping an owned frame updates state and shows SnackBar',
        (tester) async {
      final fakeClient = FakeStoreApiClient(
        coins: 300,
        equippedFrame: 'classic',
        owned: {'classic', 'mint'},
      );
      await tester.pumpWidget(createStoreScreen(storeClient: fakeClient));
      await tester.pumpAndSettle();

      // Mint frame should show "Kuşan" button
      final mintCard = find.byKey(const ValueKey('store_frame_mint'));
      expect(mintCard, findsOneWidget);

      final equipButton = find.descendant(
        of: mintCard,
        matching: find.text(AppStrings.equipAction),
      );
      expect(equipButton, findsOneWidget);

      await tester.ensureVisible(equipButton);
      await tester.pumpAndSettle();
      await tester.tap(equipButton);
      await tester.pumpAndSettle();

      expect(fakeClient.equippedFrame, equals('mint'));
      expect(find.text(AppStrings.frameEquippedSuccess), findsOneWidget);
    });

    testWidgets('unowned item card displays non-zero price and bottom sheet shows matching price',
        (tester) async {
      final fakeClient = FakeStoreApiClient(coins: 500);
      await tester.pumpWidget(createStoreScreen(storeClient: fakeClient));
      await tester.pumpAndSettle();

      final mintCard = find.byKey(const ValueKey('store_frame_mint'));
      expect(mintCard, findsOneWidget);

      // Kart üzerindeki hapta 100 yazmalı, 0 olmamalı
      expect(
        find.descendant(of: mintCard, matching: find.text('100')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: mintCard, matching: find.text('0')),
        findsNothing,
      );

      // Karta tıkla -> PurchaseBottomSheet açılır
      await tester.tap(mintCard);
      await tester.pumpAndSettle();

      expect(find.byType(PurchaseBottomSheet), findsOneWidget);
      expect(find.text('100${AppStrings.coinSuffix}'), findsOneWidget);
      expect(find.text('${AppStrings.buyAction} (100${AppStrings.coinSuffix})'),
          findsOneWidget);
    });

    testWidgets(
        'switching between multiple owned frames (classic -> mint -> gold -> mint -> classic) updates state and sends requests without blocking',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeClient = FakeStoreApiClient(
        coins: 1000,
        equippedFrame: 'classic',
        owned: {'classic', 'mint', 'gold'},
      );
      await tester.pumpWidget(createStoreScreen(storeClient: fakeClient));
      await tester.pumpAndSettle();

      final mintCard = find.byKey(const ValueKey('store_frame_mint'));
      final goldCard = find.byKey(const ValueKey('store_frame_gold'));
      final classicCard = find.byKey(const ValueKey('store_frame_classic'));

      // 1. mint kuşan
      final equipMint = find.descendant(
        of: mintCard,
        matching: find.text(AppStrings.equipAction),
      );
      expect(equipMint, findsOneWidget);
      await tester.ensureVisible(equipMint);
      await tester.pumpAndSettle();
      await tester.tap(equipMint);
      await tester.pumpAndSettle();

      expect(fakeClient.equippedFrame, equals('mint'));
      expect(fakeClient.equipHistory, equals(['mint']));
      expect(find.text(AppStrings.frameEquippedSuccess), findsOneWidget);

      // 2. gold kuşan
      final equipGold = find.descendant(
        of: goldCard,
        matching: find.text(AppStrings.equipAction),
      );
      expect(equipGold, findsOneWidget);
      await tester.ensureVisible(equipGold);
      await tester.pumpAndSettle();
      await tester.tap(equipGold);
      await tester.pumpAndSettle();

      expect(fakeClient.equippedFrame, equals('gold'));
      expect(fakeClient.equipHistory, equals(['mint', 'gold']));

      // 3. tekrar mint kuşan
      final equipMintAgain = find.descendant(
        of: mintCard,
        matching: find.text(AppStrings.equipAction),
      );
      expect(equipMintAgain, findsOneWidget);
      await tester.ensureVisible(equipMintAgain);
      await tester.pumpAndSettle();
      await tester.tap(equipMintAgain);
      await tester.pumpAndSettle();

      expect(fakeClient.equippedFrame, equals('mint'));
      expect(fakeClient.equipHistory, equals(['mint', 'gold', 'mint']));

      // 4. classic kuşan
      final equipClassic = find.descendant(
        of: classicCard,
        matching: find.text(AppStrings.equipAction),
      );
      expect(equipClassic, findsOneWidget);
      await tester.ensureVisible(equipClassic);
      await tester.pumpAndSettle();
      await tester.tap(equipClassic);
      await tester.pumpAndSettle();

      expect(fakeClient.equippedFrame, equals('classic'));
      expect(
          fakeClient.equipHistory, equals(['mint', 'gold', 'mint', 'classic']));
    });

    testWidgets('tapping CoinPill switches tab to StoreTab.coins without pushing a new screen', (tester) async {
      final fakeClient = FakeStoreApiClient(coins: 500);
      late ProviderContainer container;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storeApiClientProvider.overrideWithValue(fakeClient),
            matchHistoryRepositoryProvider.overrideWithValue(FakeMatchHistoryRepository()),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              container = ProviderScope.containerOf(context);
              return const MaterialApp(
                home: Scaffold(body: StoreScreen()),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Başlangıçta çerçeveler sekmesi varsayılandır
      expect(container.read(storeNotifierProvider).selectedTab, StoreTab.frames);

      // Üst bardaki CoinPill'e dokun
      final coinPillFinder = find.byType(CoinPill);
      expect(coinPillFinder, findsOneWidget);
      await tester.tap(coinPillFinder);
      await tester.pumpAndSettle();

      // Sekme StoreTab.coins'e geçmiş olmalıdır ve yeni ekran push edilmemiştir
      expect(container.read(storeNotifierProvider).selectedTab, StoreTab.coins);
      expect(find.byType(StoreScreen), findsOneWidget);
    });

    testWidgets(
        'equipping error shows specific Turkish error message instead of generic fallback',
        (tester) async {
      final fakeClient = FakeStoreApiClient(
        coins: 500,
        equippedFrame: 'classic',
        owned: {'classic', 'mint'},
        customEquipResult:
            const StoreEquipInvalidFrame(AppStrings.storeInvalidFrameError),
      );
      await tester.pumpWidget(createStoreScreen(storeClient: fakeClient));
      await tester.pumpAndSettle();

      final mintCard = find.byKey(const ValueKey('store_frame_mint'));
      final equipMint = find.descendant(
        of: mintCard,
        matching: find.text(AppStrings.equipAction),
      );
      await tester.ensureVisible(equipMint);
      await tester.pumpAndSettle();
      await tester.tap(equipMint);
      await tester.pumpAndSettle();

      // Spesifik hata mesajı görünmeli
      expect(find.text(AppStrings.storeInvalidFrameError), findsOneWidget);
      expect(find.text(AppStrings.storeGenericError), findsNothing);
    });

    testWidgets(
        'çerçeve kartında ad metni görünmüyor, buton görünüyor, Semantics etiketi ad içeriyor ve 360 dp genişlikte taşma olmadan eşit yükseklikte çiziliyor',
        (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final semanticsHandle = tester.ensureSemantics();
      try {
        final fakeClient = FakeStoreApiClient(
          coins: 500,
          equippedFrame: 'classic',
          owned: {'classic', 'gold'},
        );
        await tester.pumpWidget(createStoreScreen(storeClient: fakeClient));
        await tester.pumpAndSettle();

        // 1. Kartlarda çerçeve adları görsel olarak görünmemeli
        expect(find.text(AppStrings.frameClassic), findsNothing);
        expect(find.text(AppStrings.frameMint), findsNothing);
        expect(find.text(AppStrings.frameSunset), findsNothing);
        expect(find.text(AppStrings.frameGold), findsNothing);

        // 2. Butonlar görünür ve çalışır olmalı
        final classicCard = find.byKey(const ValueKey('store_frame_classic'));
        final mintCard = find.byKey(const ValueKey('store_frame_mint'));
        expect(classicCard, findsOneWidget);
        expect(mintCard, findsOneWidget);

        expect(
          find.descendant(
            of: classicCard,
            matching: find.text(AppStrings.equippedStatus),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: mintCard,
            matching: find.text('100'),
          ),
          findsOneWidget,
        );

        // 3. Semantics etiketleri çerçeve adını ve durumu içermeli
        final classicSemantics = tester.getSemantics(classicCard);
        expect(classicSemantics.label, contains(AppStrings.frameClassic));
        expect(classicSemantics.label, contains(AppStrings.equippedStatus));

        final mintSemantics = tester.getSemantics(mintCard);
        expect(mintSemantics.label, contains(AppStrings.frameMint));
        expect(mintSemantics.label, contains('100'));

        // 4. 360 dp genişlikte kartlar eşit yükseklikte ve taşmasız olmalı
        final classicRect = tester.getRect(classicCard);
        final mintRect = tester.getRect(mintCard);
        expect(classicRect.height, equals(mintRect.height));
        expect(classicRect.top, equals(mintRect.top));
        expect(tester.takeException(), isNull);
      } finally {
        semanticsHandle.dispose();
      }
    });

    testWidgets(
        'yeni kart tasarımı: kuşanılan kartta onay rozeti ve primary vurgu var, diğer kartlarda çizgi/gölge aynı, 360 dp + textScale 1.5 taşmaz ve rozet kırpılmaz',
        (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeClient = FakeStoreApiClient(
        coins: 500,
        equippedFrame: 'classic',
        owned: {'classic', 'sunset'},
      );
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 780),
            textScaler: TextScaler.linear(1.5),
          ),
          child: createStoreScreen(storeClient: fakeClient),
        ),
      );
      await tester.pumpAndSettle();

      // Kuşanıldı (classic), Satın Al (mint) ve Kuşan (sunset) kartlarını kontrol et
      final checks = <(String, String, Key, bool)>[
        ('classic', 'store_frame_classic', const ValueKey('equipped'), true),
        ('mint', 'store_frame_mint', const ValueKey('buy_mint'), false),
        ('sunset', 'store_frame_sunset', const ValueKey('equip'), false),
      ];

      final scrollRect = tester.getRect(find.byType(CustomScrollView));

      for (final (id, cardKey, buttonKey, isEquipped) in checks) {
        final cardFinder = find.byKey(ValueKey(cardKey));
        final bodyFinder = find.byKey(ValueKey('card_body_$id'));
        final stageFinder = find.byKey(ValueKey('stage_$id'));
        final shadowFinder = find.byKey(ValueKey('stage_shadow_$id'));
        final buttonFinder = find.descendant(
          of: cardFinder,
          matching: find.byKey(buttonKey),
        );
        final badgeFinder = find.byKey(ValueKey('equipped_badge_$id'));

        expect(cardFinder, findsOneWidget);
        expect(bodyFinder, findsOneWidget);
        expect(stageFinder, findsOneWidget);
        expect(shadowFinder, findsOneWidget);
        expect(buttonFinder, findsOneWidget);

        final cardRect = tester.getRect(cardFinder);
        final buttonRect = tester.getRect(buttonFinder);

        // Kart yüksekliği 360 dp genişlikte 175-190 dp aralığında olmalı
        expect(cardRect.height, inInclusiveRange(175.0, 190.0));

        // Buton yüksekliği >= 44 dp ve kart iç genişliğinde olmalı
        expect(buttonRect.height, greaterThanOrEqualTo(44.0));
        expect(buttonRect.width, closeTo(cardRect.width - 22.0, 0.5));

        // Kart gövdesi çizgi ve kalınlık gölgesi kontrolü
        final bodyContainer = tester.widget<Container>(bodyFinder);
        final decoration = bodyContainer.decoration! as BoxDecoration;
        expect(decoration.color, equals(AppColors.card));

        final border = decoration.border! as Border;
        final expectedAccent = isEquipped ? AppColors.primary : AppColors.ink;
        expect(border.top.color, equals(expectedAccent));
        expect(border.top.width, equals(3.0));
        expect(decoration.boxShadow!.last.color, equals(expectedAccent));
        expect(decoration.boxShadow!.last.offset, equals(const Offset(0, 4)));
        expect(decoration.boxShadow!.last.blurRadius, equals(0.0));

        // Sahne radyal gradyanı tüm kartlarda aynı
        final stageContainer = tester.widget<Container>(stageFinder);
        final stageGradient =
            (stageContainer.decoration! as BoxDecoration).gradient!
                as RadialGradient;
        expect(stageGradient.colors.first, equals(AppColors.stageCenter));
        expect(stageGradient.colors.last, equals(AppColors.stageEdge));

        // Onay rozeti yalnızca kuşanılan kartta olmalı ve scroll alanında kırpılmamalı
        if (isEquipped) {
          expect(badgeFinder, findsOneWidget);
          final badgeRect = tester.getRect(badgeFinder);
          expect(badgeRect.width, equals(26.0));
          expect(badgeRect.height, equals(26.0));
          expect(badgeRect.top, greaterThanOrEqualTo(scrollRect.top));
          expect(badgeRect.right, lessThanOrEqualTo(scrollRect.right));
        } else {
          expect(badgeFinder, findsNothing);
        }
      }

      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Kuşan, Kuşanıldı ve Satın Al butonları birebir aynı boyutta; rozet ve zemin gölgesi hit-testi engellemiyor',
        (tester) async {
      var equipCalls = 0;
      var buyCalls = 0;
      var previewCalls = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  SizedBox(
                    width: 154,
                    height: 181,
                    child: StoreFrameCard(
                      key: const ValueKey('card_equipped'),
                      item: const StoreItem(
                        id: 'classic',
                        name: 'Klasik',
                        price: 0,
                        owned: true,
                        isEquipped: true,
                      ),
                      userCoins: 500,
                      playerName: 'Deniz',
                      onEquip: () => equipCalls++,
                      onBuy: () => buyCalls++,
                      onPreview: () => previewCalls++,
                    ),
                  ),
                  SizedBox(
                    width: 154,
                    height: 181,
                    child: StoreFrameCard(
                      key: const ValueKey('card_equip'),
                      item: const StoreItem(
                        id: 'sunset',
                        name: 'Gün Batımı',
                        price: 150,
                        owned: true,
                        isEquipped: false,
                      ),
                      userCoins: 500,
                      playerName: 'Deniz',
                      onEquip: () => equipCalls++,
                      onBuy: () => buyCalls++,
                      onPreview: () => previewCalls++,
                    ),
                  ),
                  SizedBox(
                    width: 154,
                    height: 181,
                    child: StoreFrameCard(
                      key: const ValueKey('card_buy'),
                      item: const StoreItem(
                        id: 'mint',
                        name: 'Nane',
                        price: 100,
                        owned: false,
                        isEquipped: false,
                      ),
                      userCoins: 500,
                      playerName: 'Deniz',
                      onEquip: () => equipCalls++,
                      onBuy: () => buyCalls++,
                      onPreview: () => previewCalls++,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      // Kuşan, Kuşanıldı ve Satın Al butonlarının boyutu birebir aynı (yükseklik == 44 dp)
      final equippedSize = tester.getSize(
        find.descendant(
          of: find.byKey(const ValueKey('card_equipped')),
          matching: find.byKey(const ValueKey('equipped')),
        ),
      );
      final equipSize = tester.getSize(
        find.descendant(
          of: find.byKey(const ValueKey('card_equip')),
          matching: find.byKey(const ValueKey('equip')),
        ),
      );
      final buySize = tester.getSize(
        find.descendant(
          of: find.byKey(const ValueKey('card_buy')),
          matching: find.byKey(const ValueKey('buy_mint')),
        ),
      );
      expect(equippedSize.height, equals(44.0));
      expect(equipSize, equals(equippedSize));
      expect(buySize, equals(equippedSize));

      // Sahne zemin gölgesi ve onay rozeti hit-testi engellememeli -> sahneye basınca onPreview çağrılmalı
      await tester.tapAt(
        tester.getCenter(find.byKey(const ValueKey('stage_shadow_classic'))),
      );
      await tester.pumpAndSettle();
      expect(previewCalls, equals(1));

      final stageClassicRect =
          tester.getRect(find.byKey(const ValueKey('stage_classic')));
      await tester.tapAt(
        Offset(stageClassicRect.right - 6, stageClassicRect.top + 6),
      );
      await tester.pumpAndSettle();
      expect(previewCalls, equals(2));
      previewCalls = 0;

      // 1. Kuşanıldı butonuna basınca hiçbir işlem tetiklenmemeli
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('card_equipped')),
          matching: find.byKey(const ValueKey('equipped')),
        ),
      );
      await tester.pumpAndSettle();
      expect(equipCalls, equals(0));
      expect(buyCalls, equals(0));
      expect(previewCalls, equals(0));

      // 2. Kuşan butonuna basınca onEquip çağrılmalı
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('card_equip')),
          matching: find.byKey(const ValueKey('equip')),
        ),
      );
      await tester.pumpAndSettle();
      expect(equipCalls, equals(1));

      // 3. Satın Al butonuna basınca onBuy çağrılmalı
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('card_buy')),
          matching: find.byKey(const ValueKey('buy_mint')),
        ),
      );
      await tester.pumpAndSettle();
      expect(buyCalls, equals(1));
    });

    testWidgets(
        'Kuşan ve Satın Al butonlarında basılınca parlama şeridi yüzeyle birlikte 4 dp aşağı iner; Kuşanıldı ve yükleniyor durumları bozulmaz',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                SizedBox(
                  width: 154,
                  height: 181,
                  child: StoreFrameCard(
                    key: const ValueKey('card_equip'),
                    item: const StoreItem(
                      id: 'sunset',
                      name: 'Gün Batımı',
                      price: 150,
                      owned: true,
                      isEquipped: false,
                    ),
                    userCoins: 500,
                    playerName: 'Deniz',
                    onEquip: () {},
                  ),
                ),
                SizedBox(
                  width: 154,
                  height: 181,
                  child: StoreFrameCard(
                    key: const ValueKey('card_buy'),
                    item: const StoreItem(
                      id: 'mint',
                      name: 'Nane',
                      price: 100,
                      owned: false,
                      isEquipped: false,
                    ),
                    userCoins: 500,
                    playerName: 'Deniz',
                    onBuy: () {},
                  ),
                ),
                const SizedBox(
                  width: 154,
                  height: 181,
                  child: StoreFrameCard(
                    key: ValueKey('card_loading'),
                    item: StoreItem(
                      id: 'gold',
                      name: 'Altın',
                      price: 300,
                      owned: false,
                      isEquipped: false,
                    ),
                    userCoins: 500,
                    playerName: 'Deniz',
                    isLoading: true,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      for (final (cardKey, btnKey) in const [
        ('card_equip', 'equip'),
        ('card_buy', 'buy_mint'),
      ]) {
        final buttonFinder = find.descendant(
          of: find.byKey(ValueKey(cardKey)),
          matching: find.byKey(ValueKey(btnKey)),
        );
        final faceFinder = find.descendant(
          of: buttonFinder,
          matching: find.byType(AnimatedPositioned),
        );
        final highlightFinder = find.descendant(
          of: buttonFinder,
          matching: find.byType(ColoredBox),
        );

        final initialFaceTop = tester.getTopLeft(faceFinder).dy;
        final initialHighlightTop = tester.getTopLeft(highlightFinder).dy;
        expect(initialHighlightTop, equals(initialFaceTop));

        final gesture = await tester.startGesture(
          tester.getCenter(buttonFinder),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        final pressedFaceTop = tester.getTopLeft(faceFinder).dy;
        final pressedHighlightTop = tester.getTopLeft(highlightFinder).dy;
        expect(pressedFaceTop - initialFaceTop, closeTo(4.0, 0.01));
        expect(pressedHighlightTop - initialHighlightTop, closeTo(4.0, 0.01));
        expect(pressedHighlightTop, equals(pressedFaceTop));

        await gesture.up();
        await tester.pump(const Duration(milliseconds: 120));
        await tester.pump(const Duration(milliseconds: 120));

        expect(tester.getTopLeft(faceFinder).dy, equals(initialFaceTop));
        expect(
          tester.getTopLeft(highlightFinder).dy,
          equals(initialHighlightTop),
        );
      }

      // Yükleniyor durumu bozulmadan çizilir
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('card_loading')),
          matching: find.byKey(const ValueKey('loading')),
        ),
        findsOneWidget,
      );
    });

    testWidgets(
        'disableAnimations true iken Kuşan butonu animasyonsuz anında çöker ve parlama şeridi yüzeyle aynı konumda kalır',
        (tester) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 154,
                height: 181,
                child: StoreFrameCard(
                  item: const StoreItem(
                    id: 'sunset',
                    name: 'Gün Batımı',
                    price: 150,
                    owned: true,
                    isEquipped: false,
                  ),
                  userCoins: 500,
                  playerName: 'Deniz',
                  onEquip: () {},
                ),
              ),
            ),
          ),
        ),
      );

      final buttonFinder = find.byKey(const ValueKey('equip'));
      final faceFinder = find.descendant(
        of: buttonFinder,
        matching: find.byType(AnimatedPositioned),
      );
      final highlightFinder = find.descendant(
        of: buttonFinder,
        matching: find.byType(ColoredBox),
      );

      final initialFaceTop = tester.getTopLeft(faceFinder).dy;
      final gesture = await tester.startGesture(
        tester.getCenter(buttonFinder),
      );
      await tester.pump(); // Tek kare, bekleme süresi olmadan

      expect(tester.getTopLeft(faceFinder).dy - initialFaceTop, equals(4.0));
      expect(
        tester.getTopLeft(highlightFinder).dy,
        equals(tester.getTopLeft(faceFinder).dy),
      );

      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets(
      'ilk yüklemede mağaza verisi alınamazsa hata görünümü çıkar ve Tekrar Dene ile yeniden yüklenir',
      (tester) async {
        final fakeClient = FakeStoreApiClient(
          shouldReturnNullOnGetStore: true,
        );
        await tester.pumpWidget(createStoreScreen(storeClient: fakeClient));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('store_error')), findsOneWidget);
        expect(find.text(AppStrings.storeLoadError), findsOneWidget);
        expect(find.text(AppStrings.networkError), findsOneWidget);
        expect(fakeClient.getStoreCallCount, equals(1));

        // Ağ düzelir ve kullanıcı "Tekrar Dene"ye basar
        fakeClient.shouldReturnNullOnGetStore = false;
        await tester.tap(find.text(AppStrings.retry));
        await tester.pumpAndSettle();

        expect(fakeClient.getStoreCallCount, equals(2));
        expect(find.byKey(const Key('store_error')), findsNothing);
        expect(
          find.byKey(const ValueKey('store_frame_classic')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'çerçeve satın almada StorePurchaseNetworkError özel ağ hatası mesajını gösterir',
      (tester) async {
        final fakeClient = FakeStoreApiClient(
          coins: 500,
          customPurchaseResult: const StorePurchaseNetworkError(
            AppStrings.storeNetworkError,
          ),
        );
        await tester.pumpWidget(createStoreScreen(storeClient: fakeClient));
        await tester.pumpAndSettle();

        final mintCard = find.byKey(const ValueKey('store_frame_mint'));
        final buyButton = find.descendant(
          of: mintCard,
          matching: find.byKey(const ValueKey('buy_mint')),
        );
        await tester.ensureVisible(buyButton);
        await tester.pumpAndSettle();
        await tester.tap(buyButton);
        await tester.pumpAndSettle();

        await tester.tap(
          find.text('${AppStrings.buyAction} (100${AppStrings.coinSuffix})'),
        );
        await tester.pumpAndSettle();

        expect(find.text(AppStrings.storeNetworkError), findsOneWidget);
        expect(find.text(AppStrings.storeGenericError), findsNothing);
      },
    );

    testWidgets(
      'çevrimdışıyken mağaza verisi yoksa _StoreErrorView gösterilmez',
      (tester) async {
        final fakeClient = FakeStoreApiClient(
          shouldReturnNullOnGetStore: true,
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
              storeApiClientProvider.overrideWithValue(fakeClient),
              profileApiClientProvider.overrideWithValue(FakeProfileApiClient()),
              profileRepositoryProvider.overrideWithValue(
                FakeProfileRepository(),
              ),
              networkStatusProvider.overrideWith(
                () => _OfflineNetworkStatusNotifier(),
              ),
            ],
            child: const MaterialApp(home: StoreScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('store_error')), findsNothing);
        expect(find.text(AppStrings.storeLoadError), findsNothing);
      },
    );
  });
}

class _OfflineNetworkStatusNotifier extends NetworkStatusNotifier {
  @override
  NetworkState build() => const NetworkState(status: NetworkStatus.offline);
}

