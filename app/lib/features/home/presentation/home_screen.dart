import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/icons/app_icons.dart';
import '../../../core/network/network_guard.dart';
import '../../../core/rewards/reward_target_registry.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/update/app_update_notifier.dart';
import '../../../core/utils/display_name_resolver.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/coin_pill.dart';
import '../../../core/widgets/kelime_vs_logo.dart';
import '../../../core/widgets/match_card.dart';
import '../../../core/widgets/player_avatar.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/secondary_button.dart';
import '../../../core/widgets/section_label.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../../main.dart';
import '../../friends/application/friends_notifier.dart';
import '../../friends/presentation/friends_hub_screen.dart';
import '../../game/application/match_history_provider.dart';
import '../../match_detail/presentation/match_detail_screen.dart';
import '../../matchmaking/presentation/matchmaking_screen.dart';
import '../../profile/application/profile_notifier.dart';
import '../../profile/application/public_profile_provider.dart';
import '../../profile/presentation/daily_calendar_dialog.dart';
import '../../store/application/store_notifier.dart';
import '../../store/domain/models/store_item.dart';
import '../../store/presentation/widgets/energy_depleted_bottom_sheet.dart';

/// DESIGN.md Bölüm 7: 1) Ana Ekran
///
/// Üstte: avatar (44) + oyuncu adı + jeton hapı + ayarlar ikon butonu.
/// Logo ortalı, altında "Hızlı düşün, doğru yaz!" sloganı.
/// Butonlar: "Hızlı Maç" (ana, alt yazılı) ve "Arkadaşınla Oyna" (ikincil).
/// Altında "SON MAÇLARIM" etiketi ve son 10 maçın kaydırılabilir listesi.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  final GlobalKey _pillKey = GlobalKey();
  final GlobalKey _coinTargetKey = GlobalKey();
  final GlobalKey _energyTargetKey = GlobalKey();
  final Object _rewardTargetToken = Object();
  RewardTargetRegistry? _targetRegistry;
  Timer? _calendarAutoOpenTimer;
  bool _calendarDismissedThisSession = false;
  bool _isCalendarDialogOpen = false;
  bool _photoNoticeDismissedThisSession = false;
  bool _isPhotoNoticeDialogOpen = false;
  int? _lastSyncedResetAtMs;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _targetRegistry = ref.read(rewardTargetRegistryProvider);
    _targetRegistry!.register(
      token: _rewardTargetToken,
      pillKey: _pillKey,
      coinKey: _coinTargetKey,
      energyKey: _energyTargetKey,
      isActive: () {
        if (!mounted) return false;
        if (ref.read(bottomNavIndexProvider) != 0) return false;
        final route = ModalRoute.of(context);
        return route == null || route.isCurrent;
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduleDailyCalendarIfEligible();
    });
  }

  @override
  void dispose() {
    _targetRegistry?.unregister(_rewardTargetToken);
    _calendarAutoOpenTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      if (mounted) {
        ref.read(pendingVisualRewardProvider.notifier).clearAll();
      }
      return;
    }
    if (!mounted) return;
    final cal = ref.read(profileProvider).dailyCalendar;
    final resetAtMs = cal?.nextResetAtMs;
    if (resetAtMs != null &&
        DateTime.now().millisecondsSinceEpoch >= resetAtMs &&
        _lastSyncedResetAtMs != resetAtMs) {
      _lastSyncedResetAtMs = resetAtMs;
      _calendarDismissedThisSession = false;
      unawaited(ref.read(profileProvider.notifier).syncWithServer(force: true));
      return;
    }
    _scheduleDailyCalendarIfEligible();
  }

  bool _canAutoOpenDailyCalendar() {
    if (!mounted || _calendarDismissedThisSession || _isCalendarDialogOpen) {
      return false;
    }
    if (ref.read(appUpdateProvider).isLocked) return false;
    final profile = ref.read(profileProvider);
    if (!profile.isLoaded || !profile.hasNickname) return false;
    final cal = profile.dailyCalendar;
    if (cal == null ||
        !cal.enabled ||
        !cal.canClaimToday ||
        cal.claimedToday) {
      return false;
    }
    if (!ref.read(networkStatusProvider).isConnected) return false;
    if (ref.read(bottomNavIndexProvider) != 0) return false;
    final route = ModalRoute.of(context);
    if (route == null || !route.isCurrent) return false;
    return true;
  }

  bool _canAutoOpenPhotoNotice() {
    if (!mounted ||
        _photoNoticeDismissedThisSession ||
        _isPhotoNoticeDialogOpen ||
        _isCalendarDialogOpen ||
        _calendarAutoOpenTimer?.isActive == true) {
      return false;
    }
    if (ref.read(appUpdateProvider).isLocked) return false;
    final profile = ref.read(profileProvider);
    if (!profile.isLoaded || !profile.hasNickname || profile.isGuest) {
      return false;
    }
    if (!profile.hasGooglePhoto ||
        !profile.useGooglePhoto ||
        profile.photoBlocked ||
        profile.photoNoticeSeen) {
      return false;
    }
    if (ref.read(bottomNavIndexProvider) != 0) return false;
    final route = ModalRoute.of(context);
    if (route == null || !route.isCurrent) return false;
    return true;
  }

  Future<void> _showPhotoNoticeIfEligible() async {
    if (!_canAutoOpenPhotoNotice()) return;
    _isPhotoNoticeDialogOpen = true;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (dialogContext) {
          return AlertDialog(
            key: const Key('google_photo_notice_dialog'),
            backgroundColor: AppColors.card,
            shape: RoundedRectangleBorder(
              borderRadius: AppDimens.borderRadiusDialog,
              side: const BorderSide(
                color: AppColors.ink,
                width: AppDimens.borderThick,
              ),
            ),
            title: const Text(
              AppStrings.photoNoticeTitle,
              style: AppTextStyles.cardTitle,
            ),
            content: const Text(
              AppStrings.photoNoticeBody,
              style: AppTextStyles.bodyText,
            ),
            actions: [
              PrimaryButton(
                key: const Key('google_photo_notice_got_it'),
                text: AppStrings.photoNoticeGotIt,
                onPressed: () {
                  _photoNoticeDismissedThisSession = true;
                  Navigator.of(dialogContext).pop();
                  unawaited(
                    ref.read(profileProvider.notifier).markPhotoNoticeSeen(),
                  );
                },
              ),
              const SizedBox(height: AppDimens.space8),
              SecondaryButton(
                key: const Key('google_photo_notice_disable'),
                text: AppStrings.photoNoticeDisable,
                onPressed: () {
                  _photoNoticeDismissedThisSession = true;
                  Navigator.of(dialogContext).pop();
                  unawaited(
                    ref
                        .read(profileProvider.notifier)
                        .disableGooglePhotoFromNotice(),
                  );
                },
              ),
            ],
          );
        },
      );
    } finally {
      _photoNoticeDismissedThisSession = true;
      _isPhotoNoticeDialogOpen = false;
    }
  }

  void _scheduleDailyCalendarIfEligible() {
    if (!_canAutoOpenDailyCalendar()) {
      _calendarAutoOpenTimer?.cancel();
      _calendarAutoOpenTimer = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_showPhotoNoticeIfEligible());
        }
      });
      return;
    }
    if (_calendarAutoOpenTimer?.isActive == true) return;
    _calendarAutoOpenTimer = Timer(const Duration(milliseconds: 1500), () async {
      _calendarAutoOpenTimer = null;
      if (!_canAutoOpenDailyCalendar()) {
        unawaited(_showPhotoNoticeIfEligible());
        return;
      }
      _isCalendarDialogOpen = true;
      try {
        await DailyCalendarDialog.show(
          context,
          coinTargetKey: _coinTargetKey,
          energyTargetKey: _energyTargetKey,
          onDisabled: () {
            _calendarDismissedThisSession = true;
          },
        );
      } finally {
        _isCalendarDialogOpen = false;
        if (mounted) {
          final afterCal = ref.read(profileProvider).dailyCalendar;
          if (afterCal != null &&
              afterCal.canClaimToday &&
              !afterCal.claimedToday) {
            _calendarDismissedThisSession = true;
          }
          unawaited(_showPhotoNoticeIfEligible());
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<ProfileState>(profileProvider, (previous, next) {
      final notice = next.pendingMigrationNotice;
      if (notice != null && notice.refundedCoins > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                AppStrings.frameMigrationNotice(notice.refundedCoins),
                style: const TextStyle(
                  fontFamily: AppTextStyles.fontNunito,
                  fontWeight: FontWeight.w700,
                ),
              ),
              backgroundColor: AppColors.ink,
              duration: const Duration(seconds: 4),
            ),
          );
          ref.read(profileProvider.notifier).clearMigrationNotice();
        });
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scheduleDailyCalendarIfEligible();
      });
    });

    ref.listen<bool>(
      appUpdateProvider.select((s) => s.isLocked),
      (previous, isLocked) {
        if (isLocked) {
          _calendarAutoOpenTimer?.cancel();
          _calendarAutoOpenTimer = null;
        }
      },
    );

    ref.listen<NetworkState>(networkStatusProvider, (previous, next) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scheduleDailyCalendarIfEligible();
      });
    });

    ref.listen<int>(bottomNavIndexProvider, (previous, next) {
      if (next == 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _scheduleDailyCalendarIfEligible();
        });
      } else {
        _calendarAutoOpenTimer?.cancel();
        _calendarAutoOpenTimer = null;
      }
    });

    ref.watch(networkStatusProvider);
    final historyAsync = ref.watch(matchHistoryProvider);
    final profile = ref.watch(profileProvider);
    final pendingReward = ref.watch(pendingVisualRewardProvider);
    final displayedCoins = pendingReward.displayedCoins(profile.coins);
    final displayedEnergyCurrent =
        (profile.energy != null && profile.energy!.enabled)
            ? pendingReward.displayedEnergy(profile.energy!.current)
            : null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(bottomNavIndexProvider) != 0) return;
      final route = ModalRoute.of(context);
      if (route != null &&
          (!route.isCurrent || (route.secondaryAnimation?.value ?? 0.0) != 0.0)) {
        return;
      }
      final ctx = _pillKey.currentContext;
      if (ctx == null || !ctx.mounted) return;
      final ro = ctx.findRenderObject();
      if (ro is RenderBox && ro.attached && ro.hasSize && !ro.size.isEmpty) {
        final topLeft = ro.localToGlobal(Offset.zero);
        if (topLeft.dx.isFinite && topLeft.dy.isFinite) {
          _targetRegistry?.updateRestingPillRect(
            _rewardTargetToken,
            topLeft & ro.size,
          );
        }
      }
    });

    final currentUid = ref.watch(currentUserIdProvider);
    final nickname = DisplayNameResolver.resolve(
      nickname: profile.nickname,
      uid: currentUid,
      isGuest: profile.isGuest,
    );

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(
            left: AppDimens.screenPaddingHorizontal,
            right: AppDimens.screenPaddingHorizontal,
            bottom: AppDimens.space16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: AppDimens.space12),

              // 1. Üst Çubuk
              Row(
                children: [
                  // Oyuncu Avatarı (44 px, selfHome) ve Adı - Dokunulduğunda Profil sekmesine geçer
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: GestureDetector(
                        key: const Key('profile_avatar_button'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          ref.read(bottomNavIndexProvider.notifier).setIndex(3);
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PlayerAvatar.selfHome(
                              name: nickname,
                              frame: profile.equippedFrame,
                              avatarId: profile.avatarId,
                              photoUrl: profile.photoUrl,
                              size: AppDimens.avatarHome,
                            ),
                            const SizedBox(width: AppDimens.space8),
                            Flexible(
                              child: Text(
                                nickname,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.playerName.copyWith(
                                  color: AppColors.ink,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(width: AppDimens.space8),

                  // Sağ grup: Birleşik Jeton/Enerji Rozeti + Ayarlar İkon Butonu
                  Row(
                    key: const Key('home_top_bar_right_group'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ValueListenableBuilder<double?>(
                        valueListenable: _targetRegistry!.pillSlideProgress,
                        builder: (context, slideProgress, child) {
                          final isSliding = slideProgress != null;
                          return ExcludeSemantics(
                            excluding: isSliding,
                            child: IgnorePointer(
                              ignoring: isSliding,
                              child: Opacity(
                                opacity: isSliding ? 0.0 : 1.0,
                                child: child,
                              ),
                            ),
                          );
                        },
                        child: KeyedSubtree(
                          key: _pillKey,
                          child: CoinPill(
                            amount: displayedCoins,
                            energyCurrent: displayedEnergyCurrent,
                            energyMax: profile.energy?.max ??
                                ref.watch(economyConfigProvider).energy.max,
                            coinTargetKey: _coinTargetKey,
                            energyTargetKey: _energyTargetKey,
                            coinPulseSeq: pendingReward.coinPulseSeq,
                            energyPulseSeq: pendingReward.energyPulseSeq,
                            onCoinTap: () => _openStoreTab(ref, StoreTab.coins),
                            onEnergyTap: () =>
                                _openStoreTab(ref, StoreTab.energy),
                          ),
                        ),
                      ),

                      const SizedBox(width: AppDimens.space8),

                      // Ayarlar İkon Butonu: Kayma geçişinin ikinci yarısında yumuşakça görünür
                      ValueListenableBuilder<double?>(
                        valueListenable: _targetRegistry!.pillSlideProgress,
                        builder: (context, slideProgress, child) {
                          if (slideProgress == null) return child!;
                          final opacity =
                              ((slideProgress - 0.55) / 0.45).clamp(0.0, 1.0);
                          return IgnorePointer(
                            ignoring: opacity < 0.9,
                            child: Opacity(
                              opacity: opacity,
                              child: child,
                            ),
                          );
                        },
                        child: AppIconButton(
                          key: const Key('settings_button'),
                          icon: AppIcons.settings,
                          semanticLabel: AppStrings.settings,
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const SettingsScreen(),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: AppDimens.space20),

              // 2. Logo ve Slogan
              const Center(child: KelimeVSLogo()),
              const SizedBox(height: AppDimens.space8),
              Center(
                child: Text(
                  AppStrings.slogan,
                  style: AppTextStyles.bodyText.copyWith(
                    color: AppColors.muted,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),

              const SizedBox(height: AppDimens.space20),

              // 3. "Hızlı Maç" Ana Butonu
              PrimaryButton(
                text: AppStrings.quickMatch,
                subtitle: AppStrings.quickMatchSubtitle,
                isLarge: true,
                onPressed: () {
                  if (!ensureNetworkConnected(context, ref)) return;

                  final energy = profile.energy;
                  if (energy != null && energy.enabled && energy.current <= 0) {
                    showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) => EnergyDepletedBottomSheet(
                        energy: energy,
                        userCoins: profile.coins,
                        serverNowMs: profile.serverNowMs,
                        onEnergyPurchased: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const MatchmakingScreen(),
                            ),
                          );
                        },
                      ),
                    );
                    return;
                  }

                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const MatchmakingScreen(),
                    ),
                  );
                },
              ),

              const SizedBox(height: AppDimens.space10),

              // 4. "Arkadaşınla Oyna" İkincil Butonu + Gelen İstek Rozeti
              Builder(
                builder: (context) {
                  final incomingCount = ref.watch(incomingRequestCountProvider);
                  final badgeText = incomingCount > 9 ? '9+' : '$incomingCount';
                  final button = SecondaryButton(
                    text: AppStrings.playWithFriend,
                    onPressed: () {
                      if (!ensureNetworkConnected(context, ref)) return;

                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const FriendsHubScreen(),
                        ),
                      );
                    },
                  );

                  if (incomingCount <= 0) {
                    return button;
                  }

                  return Semantics(
                    container: true,
                    label: AppStrings.playWithFriendBadgeSemantic(incomingCount),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        button,
                        Positioned(
                          top: -6,
                          right: 8,
                          child: ExcludeSemantics(
                            child: Container(
                              key: const ValueKey('home_friends_request_badge'),
                              constraints: const BoxConstraints(
                                minWidth: 24,
                                minHeight: 24,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppDimens.space6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.friendAmberBadge,
                                borderRadius: AppDimens.borderRadiusFull,
                                border: Border.all(
                                  color: AppColors.friendInk,
                                  width: AppDimens.borderThin,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                badgeText,
                                style: const TextStyle(
                                  fontFamily: AppTextStyles.fontFredoka,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.friendInk,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),

              const SizedBox(height: AppDimens.space20),

              // 5. "SON MAÇLARIM" Bölüm Etiketi
              const SectionLabel(AppStrings.recentMatches),

              const SizedBox(height: AppDimens.space10),

              // 6. Maç Kartları Listesi (Kaydırma çubuğu gizli)
              Expanded(
                child: historyAsync.when(
                  loading: () => const Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  ),
                  error: (err, stack) => _buildEmptyState(profile),
                  data: (entries) {
                    if (entries.isEmpty) {
                      return _buildEmptyState(profile);
                    }

                    // Sıralama: finishedAtMs azalan; eşitlikte sonradan eklenen üstte (gelen listedeki index küçük olan üstte)
                    final indexedEntries = entries.asMap().entries.toList();
                    indexedEntries.sort((a, b) {
                      final cmp = b.value.finishedAtMs.compareTo(
                        a.value.finishedAtMs,
                      );
                      if (cmp != 0) return cmp;
                      return a.key.compareTo(b.key);
                    });
                    final sortedEntries = indexedEntries
                        .map((e) => e.value)
                        .toList();

                    final count = math.min(10, sortedEntries.length);

                    return ScrollConfiguration(
                      behavior: const ScrollBehavior().copyWith(
                        scrollbars: false,
                      ),
                      child: ListView.builder(
                        itemCount: count,
                        itemBuilder: (context, index) {
                          final entry = sortedEntries[index];
                          return Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppDimens.space10,
                            ),
                            child: MatchCard(
                              entry: entry,
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        MatchDetailScreen(match: entry),
                                  ),
                                );
                              },
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(ProfileState profile) {
    final hasRemoteMatches = profile.isLoaded &&
        profile.syncError == null &&
        profile.stats.played > 0;
    final message = hasRemoteMatches
        ? AppStrings.noMatchesHistoryReset
        : AppStrings.noMatchesYet;

    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        key: const Key('empty_matches_card'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: AppDimens.space20,
          vertical: AppDimens.space16,
        ),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: AppDimens.borderRadiusListCard,
          border: Border.all(
            color: AppColors.mint,
            width: AppDimens.borderThin,
          ),
        ),
        child: Text(
          message,
          style: AppTextStyles.bodyText.copyWith(
            color: AppColors.muted,
            fontWeight: FontWeight.w700,
          ),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  void _openStoreTab(WidgetRef ref, StoreTab tab) {
    ref.read(bottomNavIndexProvider.notifier).setIndex(2);
    ref.read(storeNotifierProvider.notifier).setTab(tab);
  }
}
