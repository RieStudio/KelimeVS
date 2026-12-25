import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/ads/ad_providers.dart';
import 'core/ads/widgets/ad_banner_slot.dart';
import 'core/audio/feedback_provider.dart';
import 'core/config/ad_config.dart';
import 'core/legal/legal_consent_provider.dart';
import 'core/legal/legal_consent_state.dart';
import 'core/network/app_build_info.dart';
import 'core/network/network_status_provider.dart';
import 'core/strings/app_strings.dart';
import 'core/text_filter/app_text_filter.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_dimens.dart';
import 'core/theme/app_text_styles.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/font_licenses.dart';
import 'core/update/app_update_notifier.dart';
import 'core/widgets/app_widgets.dart';
import 'core/widgets/avatar_frame_registry.dart';
import 'features/auth/application/auth_notifier.dart';
import 'features/auth/presentation/welcome_screen.dart';
import 'features/friends/presentation/friends_notification_overlay.dart';
import 'features/game/application/match_providers.dart';
import 'features/home/presentation/home_screen.dart';
import 'features/leaderboard/application/leaderboard_providers.dart';
import 'features/leaderboard/presentation/leaderboard_screen.dart';
import 'features/legal/presentation/ad_consent_screen.dart';
import 'features/legal/presentation/legal_consent_screen.dart';
import 'features/match_request/application/match_requests_providers.dart';
import 'features/match_request/presentation/global_match_request_overlay.dart';
import 'features/profile/application/profile_notifier.dart';
import 'features/profile/presentation/onboarding_nickname_screen.dart';
import 'features/profile/presentation/profile_screen.dart';
import 'features/store/application/store_notifier.dart';
import 'features/store/presentation/store_screen.dart';
import 'features/update/presentation/force_update_screen.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);
  registerFontLicenses();
  await AppBuildInfo.initialize();
  try {
    final blocklistJson =
        await rootBundle.loadString('assets/text_filter/blocklist.json');
    AppTextFilter.init(blocklistJson);
  } catch (_) {
    // Dosya yüklenemezse AppTextFilter dahili geri çekilme mekanizmasını kullanır.
  }
  String? authError;

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    authError = e.toString();
  }

  runApp(ProviderScope(child: KelimeVSApp(authError: authError)));
}

/// Uygulama ekran yönelimini dikey (portraitUp) modda kilitler.
Future<void> setAppOrientation() async {
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);
}

class KelimeVSApp extends ConsumerWidget {
  final String? authError;

  const KelimeVSApp({super.key, this.authError});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final networkState = ref.watch(networkStatusProvider);
    final hasInitialOnline = ref.watch(hasInitialOnlineProvider);
    final isSuppressed = ref.watch(isOfflineBannerSuppressedProvider);
    final showBanner =
        hasInitialOnline &&
        networkState.status == NetworkStatus.offline &&
        !isSuppressed;

    final routeTracker = ref.watch(rootRouteTrackerProvider);

    return MaterialApp(
      title: 'KelimeVS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      navigatorKey: rootNavigatorKey,
      navigatorObservers: [routeTracker],
      builder: (context, child) {
        Widget appWidget = child ?? const SizedBox.shrink();

        if (showBanner) {
          appWidget = Scaffold(
            resizeToAvoidBottomInset: false,
            backgroundColor: AppColors.surface,
            body: Column(
              children: [
                GlobalOfflineBanner(
                  isChecking: networkState.status == NetworkStatus.checking,
                  onRetry: () =>
                      ref.read(networkStatusProvider.notifier).refresh(),
                ),
                Expanded(
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    child: appWidget,
                  ),
                ),
              ],
            ),
          );
        }

        return GlobalMatchRequestOverlay(
          child: FriendsNotificationOverlay(child: appWidget),
        );
      },
      home: SplashGate(
        child: MainShell(initialAuthError: authError),
      ),
    );
  }
}

class BottomNavIndexNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void setIndex(int index) {
    state = index;
  }
}

final bottomNavIndexProvider = NotifierProvider<BottomNavIndexNotifier, int>(
  BottomNavIndexNotifier.new,
);

class MainShell extends ConsumerStatefulWidget {
  final String? initialAuthError;

  const MainShell({super.key, this.initialAuthError});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell>
    with WidgetsBindingObserver {
  StreamSubscription<User?>? _authSubscription;
  bool _hasVisitedLeaderboard = false;
  bool _hasInitialOnline = false;
  bool _isOfflineSplashShown = false;
  UserInboxLifecycleCoordinator? _userInboxCoordinator;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initAuth();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _reconcilePendingMatches();
      _processPendingSoloMatches();
      _userInboxCoordinator = ref.read(userInboxLifecycleCoordinatorProvider);
      _userInboxCoordinator?.start();
      if (mounted) {
        VisualFrameRegistry.precacheFrames(context);
        unawaited(ref.read(feedbackServiceProvider).preload());
        unawaited(ref.read(appUpdateProvider.notifier).checkOnColdStart());
        if (ref.read(networkStatusProvider).status == NetworkStatus.online) {
          _initAds();
        }
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      if (mounted) {
        ref.read(pendingVisualRewardProvider.notifier).clearAll();
      }
      return;
    }
    if (state == AppLifecycleState.resumed) {
      ref.read(networkStatusProvider.notifier).onAppResumed();
      unawaited(ref.read(appUpdateProvider.notifier).onAppResumed());
      _reconcilePendingMatches();
      ref.read(profileProvider.notifier).retryPendingNicknameSync();
      _processPendingSoloMatches();
      unawaited(ref.read(adRewardControllerProvider.notifier).retryPendingClaim());
      if (!ref.read(appUpdateProvider).isLocked &&
          ref.read(networkStatusProvider).status != NetworkStatus.offline &&
          ref.read(legalConsentProvider).isAdPreferenceSelected) {
        final consent = ref.read(adConsentProvider);
        if (!consent.isSdkInitialized) {
          unawaited(ref.read(adConsentProvider.notifier).initialize());
        } else if (consent.canRequestAds && AdConfig.bannerAdUnitId.isNotEmpty) {
          unawaited(
            ref.read(adServiceProvider).retryBannerIfNeeded(
                  adUnitId: AdConfig.bannerAdUnitId,
                ),
          );
        }
      }
      unawaited(ref.read(adRewardControllerProvider.notifier).preloadIfReady());
    }
  }

  void _reconcilePendingMatches() {
    ref.read(matchReconcilerProvider).reconcile();
  }

  void _processPendingSoloMatches() {
    unawaited(ref.read(soloMatchQueueManagerProvider).processQueue());
  }

  Future<void> _initAuth() async {
    try {
      if (Firebase.apps.isNotEmpty) {
        _authSubscription ??= FirebaseAuth.instance.authStateChanges().listen((
          _,
        ) {
          if (mounted) setState(() {});
        });
      }
    } catch (_) {}
  }

  void _initAds() {
    if (!ref.read(legalConsentProvider).isAdPreferenceSelected) return;
    unawaited(ref.read(adConsentProvider.notifier).initialize());
    unawaited(ref.read(adRewardControllerProvider.notifier).retryPendingClaim());
  }

  Future<void> _retryStartupSequence() async {
    await _initAuth();
    if (mounted) {
      _initAds();
      ref.read(profileProvider.notifier).syncWithServer(force: true);
      ref.read(matchReconcilerProvider).reconcile();
    }
  }

  void _onNetworkRestored() {
    _initAds();
    final consent = ref.read(adConsentProvider);
    if (ref.read(legalConsentProvider).isAdPreferenceSelected &&
        consent.isSdkInitialized &&
        consent.canRequestAds &&
        AdConfig.bannerAdUnitId.isNotEmpty) {
      unawaited(
        ref.read(adServiceProvider).retryBannerIfNeeded(
              adUnitId: AdConfig.bannerAdUnitId,
            ),
      );
    }
    ref.read(profileProvider.notifier).syncWithServer();
    ref.invalidate(leaderboardNotifierProvider);
    ref.read(matchReconcilerProvider).reconcile();
    _processPendingSoloMatches();
    unawaited(ref.read(storeNotifierProvider.notifier).refreshIfEmpty());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _userInboxCoordinator?.dispose();
    _authSubscription?.cancel();
    super.dispose();
  }

  static const List<AppNavItem> _navItems = [
    AppNavItem(
      svgAsset: AppBottomNavBar.homeAsset,
      label: AppStrings.navHome,
    ),
    AppNavItem(
      svgAsset: AppBottomNavBar.leaderboardAsset,
      label: AppStrings.navLeaderboard,
    ),
    AppNavItem(
      svgAsset: AppBottomNavBar.storeAsset,
      label: AppStrings.navShop,
    ),
    AppNavItem(
      svgAsset: AppBottomNavBar.profileAsset,
      label: AppStrings.navProfile,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final networkState = ref.watch(networkStatusProvider);

    // Ağ bağlantısı değişimlerini dinle
    ref.listen<NetworkState>(networkStatusProvider, (prev, next) {
      if (next.status == NetworkStatus.online) {
        if (!_hasInitialOnline) {
          setState(() {
            _hasInitialOnline = true;
            _isOfflineSplashShown = false;
          });
          _retryStartupSequence();
        } else if (prev?.status == NetworkStatus.offline) {
          _onNetworkRestored();
        }
      } else if (!_hasInitialOnline &&
          next.status == NetworkStatus.offline &&
          !_isOfflineSplashShown) {
        setState(() {
          _isOfflineSplashShown = true;
        });
      }
    });

    if (networkState.status == NetworkStatus.online && !_hasInitialOnline) {
      _hasInitialOnline = true;
      _isOfflineSplashShown = false;
    } else if (!_hasInitialOnline && networkState.status == NetworkStatus.offline) {
      _isOfflineSplashShown = true;
    }

    // DESIGN.md 6b: Açılışta internet yoksa tam ekran OfflineSplashScreen
    if (!_hasInitialOnline &&
        (networkState.status == NetworkStatus.offline ||
            (_isOfflineSplashShown &&
                networkState.status == NetworkStatus.checking))) {
      return OfflineSplashScreen(
        isChecking: networkState.status == NetworkStatus.checking,
        onRetry: () => ref.read(networkStatusProvider.notifier).refresh(),
      );
    }

    // Yasal onay/reklam tercihi yüklendiğinde tercih zaten varsa reklamları başlat
    ref.listen<LegalConsentState>(legalConsentProvider, (prev, next) {
      if (next.isAdPreferenceSelected &&
          !(prev?.isAdPreferenceSelected ?? false) &&
          ref.read(networkStatusProvider).status == NetworkStatus.online) {
        _initAds();
      }
    });

    // İlk bağlantı durumu henüz netleşmemişken ara ekran (WelcomeScreen vb.) çakmasın
    if (!_hasInitialOnline && networkState.status == NetworkStatus.checking) {
      return const Scaffold(
        backgroundColor: AppColors.surface,
        body: Center(
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
          ),
        ),
      );
    }

    // Zorunlu Google Play güncelleme kilidi (yalnızca bellekte tutulur)
    final isUpdateLocked = ref.watch(appUpdateProvider.select((s) => s.isLocked));
    if (isUpdateLocked) {
      return const ForceUpdateScreen();
    }

    // Yasal onay/reklam kişiselleştirme kapıları (hem yeni hem mevcut kullanıcılar)
    final legalConsent = ref.watch(legalConsentProvider);
    if (!legalConsent.isLoaded) {
      return const Scaffold(
        backgroundColor: AppColors.surface,
        body: Center(
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
          ),
        ),
      );
    }
    if (legalConsent.needsLegalConsent) {
      return const LegalConsentScreen();
    }
    if (legalConsent.needsAdConsent) {
      return const AdConsentScreen();
    }

    final authState = ref.watch(authNotifierProvider);
    if (!authState.isAuthenticated) {
      return const WelcomeScreen();
    }

    final profile = ref.watch(profileProvider);
    if (profile.syncError != null && !profile.hasNickname) {
      return Scaffold(
        key: const Key('profile_load_error_screen'),
        backgroundColor: AppColors.surface,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppDimens.screenPaddingHorizontal,
            ),
            child: Column(
              children: [
                const Spacer(flex: 2),
                Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    color: AppColors.dangerSurface,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.dangerSoft,
                      width: AppDimens.borderThin,
                    ),
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.cloud_off_rounded,
                      size: 48,
                      color: AppColors.danger,
                    ),
                  ),
                ),
                const SizedBox(height: AppDimens.space24),
                Text(
                  AppStrings.profileLoadErrorTitle,
                  style: AppTextStyles.screenTitle.copyWith(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppDimens.space12),
                Text(
                  AppStrings.profileLoadErrorMessage,
                  style: AppTextStyles.bodyText.copyWith(
                    color: AppColors.muted,
                    fontSize: 15,
                    height: 1.4,
                  ),
                  textAlign: TextAlign.center,
                ),
                const Spacer(flex: 3),
                PrimaryButton(
                  key: const Key('profile_load_retry_button'),
                  text: AppStrings.retry,
                  onPressed: profile.isSyncing
                      ? null
                      : () =>
                          ref.read(profileProvider.notifier).syncWithServer(force: true),
                ),
                const SizedBox(height: AppDimens.space24),
              ],
            ),
          ),
        ),
      );
    }

    if (!profile.isLoaded ||
        authState.isLoading ||
        (profile.isSyncing && !profile.hasNickname)) {
      return const Scaffold(
        backgroundColor: AppColors.surface,
        body: Center(
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
          ),
        ),
      );
    }

    if (!profile.hasNickname) {
      final authState = ref.watch(authNotifierProvider);
      if (authState.isGoogleLinked) {
        return const OnboardingNicknameScreen();
      }
      return const WelcomeScreen();
    }

    ref.listen<int>(bottomNavIndexProvider, (prev, next) {
      if (next == 1 && _hasVisitedLeaderboard) {
        ref.read(leaderboardNotifierProvider.notifier).refresh();
      }
      if (next == 3 && prev != 3) {
        ref.read(profileProvider.notifier).syncWithServer();
      }
    });

    final currentIndex = ref.watch(bottomNavIndexProvider);
    if (currentIndex == 1 && !_hasVisitedLeaderboard) {
      _hasVisitedLeaderboard = true;
    }

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: IndexedStack(
        index: currentIndex,
        children: [
          const HomeScreen(),
          _hasVisitedLeaderboard
              ? const LeaderboardScreen()
              : const SizedBox.shrink(
                  key: Key('leaderboard_unvisited_placeholder'),
                ),
          const StoreScreen(),
          const ProfileScreen(),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AdBannerSlot(
            isVisibleForTab: AdConfig.bannerTabIndices.contains(currentIndex),
          ),
          AppBottomNavBar(
            currentIndex: currentIndex,
            onTap: (index) {
              if (index == 1 && currentIndex == 1 && _hasVisitedLeaderboard) {
                ref.read(leaderboardNotifierProvider.notifier).refresh();
              }
              ref.read(bottomNavIndexProvider.notifier).setIndex(index);
            },
            items: _navItems,
          ),
        ],
      ),
    );
  }
}
