import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/widgets/player_avatar.dart';
import 'package:app/core/widgets/primary_button.dart';
import 'package:app/core/widgets/secondary_button.dart';
import 'package:app/features/achievements/domain/user_achievement.dart';
import 'package:app/features/achievements/presentation/widgets/achievement_badges_row.dart';
import 'package:app/features/achievements/presentation/widgets/achievement_detail_sheet.dart';
import 'package:app/features/auth/application/auth_notifier.dart';
import 'package:app/features/auth/data/auth_repository.dart';
import 'package:app/features/profile/application/profile_notifier.dart';
import 'package:app/features/profile/data/profile_repository.dart';
import 'package:app/features/profile/presentation/profile_screen.dart';

class _ProfileTestAuthRepo implements AuthRepository {
  @override
  bool get isAuthenticated => true;
  @override
  bool get isGoogleLinked => true;
  @override
  String? get linkedEmail => 'test@google.com';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TestAuthNotifier extends AuthNotifier {
  final bool isGoogleLinked;
  _TestAuthNotifier({this.isGoogleLinked = true});

  @override
  AuthUiState build() => AuthUiState(
        isAuthenticated: true,
        isGoogleLinked: isGoogleLinked,
        linkedEmail: isGoogleLinked ? 'test@google.com' : null,
      );
}

class _TestProfileNotifier extends ProfileNotifier {
  final ProfileState _state;
  _TestProfileNotifier(this._state);

  @override
  ProfileState build() => _state;

  @override
  Future<bool> syncWithServer({bool force = false}) async => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      LocalProfileRepository.keyNickname: 'Mehmet',
    });
  });

  Widget buildTestScreen({bool isGoogleLinked = true}) {
    return ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(_ProfileTestAuthRepo()),
        authNotifierProvider.overrideWith(() => _TestAuthNotifier(isGoogleLinked: isGoogleLinked)),
      ],
      child: const MaterialApp(
        home: ProfileScreen(),
      ),
    );
  }

  testWidgets('1. Profil ekranı: Başlık, mevcut takma ad ve Adı Değiştir butonu görüntülenir', (tester) async {
    await tester.pumpWidget(buildTestScreen());
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.profileTitle), findsOneWidget);
    expect(find.text('Mehmet'), findsOneWidget);
    expect(find.byType(PlayerAvatar), findsOneWidget);
    expect(find.text(AppStrings.changeNickname), findsOneWidget);
  });

  testWidgets('2. "Adı Değiştir" butonuna basılınca diyalog açılır ve yeni geçerli ad kaydedilir', (tester) async {
    await tester.pumpWidget(buildTestScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(SecondaryButton, AppStrings.changeNickname));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.newNicknamePrompt), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);

    // Geçersiz ad gir (küfür)
    await tester.enterText(find.byType(TextField), 'salak');
    await tester.pumpAndSettle();

    expect(find.text('Bu takma ad uygunsuz ifadeler içeriyor.'), findsOneWidget);
    var saveButton = tester.widget<PrimaryButton>(
      find.widgetWithText(PrimaryButton, AppStrings.save),
    );
    expect(saveButton.onPressed, isNull);

    // Geçerli yeni ad gir
    await tester.enterText(find.byType(TextField), 'Baris_34');
    await tester.pumpAndSettle();

    saveButton = tester.widget<PrimaryButton>(
      find.widgetWithText(PrimaryButton, AppStrings.save),
    );
    expect(saveButton.onPressed, isNotNull);

    await tester.tap(find.widgetWithText(PrimaryButton, AppStrings.save));
    await tester.pumpAndSettle();

    // Diyalog kapanmalı ve ekranda yeni ad görünmeli
    expect(find.text(AppStrings.newNicknamePrompt), findsNothing);
    expect(find.text('Baris_34'), findsOneWidget);
    expect(find.byType(PlayerAvatar), findsOneWidget);

    // Depoyu doğrula
    const repo = LocalProfileRepository();
    final updated = await repo.getNickname();
    expect(updated, 'Baris_34');
  });

  testWidgets('3. Bağlı hesap kartında account_linked_game.svg ikonu (renkli, check olmadan) gösterilir', (tester) async {
    await tester.pumpWidget(buildTestScreen(isGoogleLinked: true));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.linkedAccount), findsOneWidget);
    expect(find.text('test@google.com'), findsOneWidget);

    final svgFinder = find.byWidgetPredicate(
      (w) =>
          w is SvgPicture &&
          w.bytesLoader is SvgAssetLoader &&
          (w.bytesLoader as SvgAssetLoader).assetName ==
              'assets/icons/account_linked_game.svg',
    );
    expect(svgFinder, findsOneWidget);
    final svg = tester.widget<SvgPicture>(svgFinder);
    expect(svg.width, 44);
    expect(svg.height, 44);
    expect(svg.colorFilter, isNull);
    expect(find.byIcon(Icons.check), findsNothing);
  });

  testWidgets('4. Kendi profilinde başarım yoksa rozet satırı hiç çizilmez', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_ProfileTestAuthRepo()),
          authNotifierProvider.overrideWith(() => _TestAuthNotifier()),
          profileProvider.overrideWith(
            () => _TestProfileNotifier(
              const ProfileState(
                nickname: 'Mehmet',
                isLoaded: true,
                achievements: [],
              ),
            ),
          ),
        ],
        child: const MaterialApp(home: ProfileScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AchievementBadgesRow), findsNothing);
  });

  testWidgets('5. Kendi profilinde 5 rozette kaydırma+solma görünür ve dokununca detay sheet açılır', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.reset());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_ProfileTestAuthRepo()),
          authNotifierProvider.overrideWith(() => _TestAuthNotifier()),
          profileProvider.overrideWith(
            () => _TestProfileNotifier(
              const ProfileState(
                nickname: 'Mehmet',
                isLoaded: true,
                achievements: [
                  UserAchievement(id: 'first_match', unlockedAt: 1700000000000),
                  UserAchievement(id: 'first_win', unlockedAt: 1700000100000),
                  UserAchievement(id: 'matches_10', unlockedAt: 1700000200000),
                  UserAchievement(id: 'streak_3', unlockedAt: 1700000300000, count: 4),
                  UserAchievement(id: 'wins_10', unlockedAt: 1700000400000),
                ],
              ),
            ),
          ),
        ],
        child: const MaterialApp(home: ProfileScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AchievementBadgesRow), findsOneWidget);
    expect(find.byType(ShaderMask), findsOneWidget);
    expect(find.text('x4'), findsOneWidget);

    // Satır ekran genişliğinde (360 dp) olmalı ve ilk rozet soldan 20 px içeride başlamalı
    expect(tester.getSize(find.byType(AchievementBadgesRow)).width, 360.0);
    final firstBadge = find.bySemanticsLabel(
      AppStrings.achievementBadgeSemantic('Yükselen Yıldız', 1),
    );
    expect(tester.getTopLeft(firstBadge).dx, 20.0);

    // En sağa kaydırınca ofset sıfırlanmamalı
    final rowScrollable = tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(AchievementBadgesRow),
        matching: find.byType(Scrollable),
      ),
    );
    final maxExtent = rowScrollable.position.maxScrollExtent;
    expect(maxExtent, greaterThan(0.0));
    await tester.drag(
      find.descendant(
        of: find.byType(AchievementBadgesRow),
        matching: find.byType(ListView),
      ),
      Offset(-maxExtent - 50, 0),
    );
    await tester.pumpAndSettle();
    expect(rowScrollable.position.pixels, closeTo(maxExtent, 1.0));

    await tester.tap(find.bySemanticsLabel(AppStrings.achievementBadgeSemantic('Üçlü Seri', 4)));
    await tester.pumpAndSettle();

    expect(find.byType(AchievementDetailSheet), findsOneWidget);
    expect(find.text('Üçlü Seri'), findsOneWidget);
    expect(find.text('x4 kez kazanıldı'), findsOneWidget);
  });

  testWidgets('6. Kök rotada avatar seçici açıkken ve kapandıktan sonra geri butonu görünmez', (tester) async {
    await tester.pumpWidget(buildTestScreen());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('profile_back_button')), findsNothing);

    await tester.tap(find.byKey(const Key('profile_avatar_edit_button')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('avatar_option_f2')));
    await tester.pump();
    expect(find.byKey(const Key('profile_back_button')), findsNothing);

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('profile_back_button')), findsNothing);
  });

  testWidgets('7. Kök rotada Google fotoğraf menüsü açıkken profil güncellenince geri butonu çıkmaz', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_ProfileTestAuthRepo()),
          authNotifierProvider.overrideWith(() => _TestAuthNotifier(isGoogleLinked: true)),
          profileProvider.overrideWith(
            () => _TestProfileNotifier(
              const ProfileState(
                nickname: 'Mehmet',
                isLoaded: true,
                isGuest: false,
                hasGooglePhoto: true,
                useGooglePhoto: true,
                photoUrl: 'https://example.com/photo.jpg',
              ),
            ),
          ),
        ],
        child: const MaterialApp(home: ProfileScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('profile_back_button')), findsNothing);

    await tester.tap(find.bySemanticsLabel(AppStrings.more));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('profile_menu_google_photo_checkbox')));
    await tester.pump();
    expect(find.byKey(const Key('profile_back_button')), findsNothing);

    // Menüyü dışarı dokunarak kapat
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('profile_back_button')), findsNothing);
  });

  testWidgets('8. Kök rotada takma ad diyaloğu açıkken ve kapandıktan sonra geri butonu çıkmaz', (tester) async {
    await tester.pumpWidget(buildTestScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(SecondaryButton, AppStrings.changeNickname));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'YeniAd_42');
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(PrimaryButton, AppStrings.save));
    await tester.pump();
    expect(find.byKey(const Key('profile_back_button')), findsNothing);

    await tester.pumpAndSettle();
    expect(find.text('YeniAd_42'), findsOneWidget);
    expect(find.byKey(const Key('profile_back_button')), findsNothing);
  });

  testWidgets('9. Push edilmiş ProfileScreen rotasında geri butonu görünür ve önceki rotaya döner', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_ProfileTestAuthRepo()),
          authNotifierProvider.overrideWith(() => _TestAuthNotifier()),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ProfileScreen(),
                      ),
                    );
                  },
                  child: const Text('Open Profile'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Profile'));
    await tester.pumpAndSettle();

    final backButton = find.byKey(const Key('profile_back_button'));
    expect(backButton, findsOneWidget);

    await tester.tap(backButton);
    await tester.pumpAndSettle();

    expect(find.text('Open Profile'), findsOneWidget);
    expect(find.byType(ProfileScreen), findsNothing);
  });

  testWidgets('10. Kök rotada maybePop çağrısı kök rotayı pop etmez ve çökmez', (tester) async {
    await tester.pumpWidget(buildTestScreen());
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(ProfileScreen));
    final didPop = await Navigator.of(context).maybePop();
    await tester.pumpAndSettle();

    expect(didPop, isFalse);
    expect(find.byType(ProfileScreen), findsOneWidget);
  });
}
