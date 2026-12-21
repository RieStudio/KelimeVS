import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/network_status_provider.dart';
import '../../../core/ads/ad_providers.dart';
import '../../../core/config/ad_config.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/utils/avatar_ids.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/app_progress_bar.dart';
import '../../../core/widgets/avatar_frame_registry.dart';
import '../../../core/widgets/player_avatar.dart';
import '../../game/application/match_providers.dart';
import '../../game/application/match_session.dart';
import '../../game/presentation/match_screen.dart';
import '../../match_request/application/presence_controller.dart';
import '../../online/domain/models/online_messages.dart';
import '../../profile/application/profile_notifier.dart';
import '../../profile/domain/energy_state.dart';

/// Arkadaş düellosunda ve rövanş (rematch) eşleşmelerinde ilk tur başlamadan önce gösterilen eşleşme ekranı.
///
/// Arkadaş maçı (Host/Join) veya rövanş kabulü sonrasında "matched" yanıtı alındığında bu ekrana geçilir.
/// 3.5 saniye boyunca rakibin avatarı, adı ve dolan ilerleme çubuğu gösterilir;
/// süre dolunca [MatchScreen]'e geçilir ve [OnlineMatchSession.startOnlineMatch]
/// tam bu geçiş anında tetiklenir.
/// [isFriendly] parametresi maçın türünü (arkadaş maçı veya rankli maç rövanşı) belirler.
class FriendMatchRevealScreen extends ConsumerStatefulWidget {
  final String matchId;
  final String opponentName;
  final String opponentFrame;
  final String opponentAvatarId;
  final String? opponentPhotoUrl;
  final String? opponentUid;
  final bool isHost;
  final Duration? revealDuration;
  final bool isFriendly;

  const FriendMatchRevealScreen({
    super.key,
    required this.matchId,
    required this.opponentName,
    this.opponentFrame = 'classic',
    this.opponentAvatarId = AvatarIds.defaultId,
    this.opponentPhotoUrl,
    this.opponentUid,
    this.isHost = true,
    this.revealDuration,
    this.isFriendly = true,
  });

  @override
  ConsumerState<FriendMatchRevealScreen> createState() =>
      _FriendMatchRevealScreenState();
}

class _FriendMatchRevealScreenState
    extends ConsumerState<FriendMatchRevealScreen> with WidgetsBindingObserver {
  late final BannerSuppressionNotifier _suppressionNotifier;
  late final DateTime _startTime;
  Timer? _revealTimer;
  bool _hasNavigated = false;
  late final PresenceController _presenceController;

  @override
  void initState() {
    super.initState();
    _presenceController = ref.read(presenceControllerProvider.notifier);
    _presenceController.acquireBusy('friend_reveal');
    WidgetsBinding.instance.addObserver(this);
    _suppressionNotifier = ref.read(bannerSuppressionProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _suppressionNotifier.suppress();
        if (AdConfig.isAdsEnabled &&
            ref.read(networkStatusProvider).status != NetworkStatus.offline) {
          final consent = ref.read(adConsentProvider);
          final adService = ref.read(adServiceProvider);
          if (consent.isSdkInitialized &&
              consent.canRequestAds &&
              !adService.isInMatchBannerReady &&
              !adService.isInMatchBannerLoading) {
            unawaited(
              adService.loadInMatchBanner(
                adUnitId: AdConfig.bannerAdUnitId,
              ),
            );
          }
        }
      }
    });

    _startTime = DateTime.now();
    _revealTimer = Timer(
      widget.revealDuration ?? AppDimens.matchmakingRevealDuration,
      _navigateToMatch,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_hasNavigated) {
      final elapsed = DateTime.now().difference(_startTime);
      final total =
          widget.revealDuration ?? AppDimens.matchmakingRevealDuration;
      if (elapsed >= total) {
        _navigateToMatch();
      }
    }
  }

  void _navigateToMatch() {
    if (_hasNavigated || !mounted) return;
    _hasNavigated = true;
    _revealTimer?.cancel();
    _revealTimer = null;

    ref
        .read(activeMatchSessionModeProvider.notifier)
        .setMode(MatchSessionMode.online);

    final safeOpponent = AppStrings.safeOpponentName(widget.opponentName);

    // Önce çevrimiçi maç oturumunu başlat ki MatchScreen ilk frame'de
    // isLoading: true ve dolu opponentName ile çizilsin.
    unawaited(
      ref.read(onlineMatchSessionProvider.notifier).startOnlineMatch(
            matchId: widget.matchId,
            opponentName: safeOpponent,
            opponentUid: widget.opponentUid,
            opponentFrame: widget.opponentFrame,
            opponentAvatarId: widget.opponentAvatarId,
            opponentPhotoUrl: widget.opponentPhotoUrl,
            isFriendly: widget.isFriendly,
          ),
    );

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => const MatchScreen(),
      ),
    );
  }

  @override
  void dispose() {
    _presenceController.releaseBusy('friend_reveal');
    _suppressionNotifier.unsuppress();
    WidgetsBinding.instance.removeObserver(this);
    _revealTimer?.cancel();
    _revealTimer = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider);
    final myNickname = profile.nickname?.trim();
    final myInitial =
        (myNickname != null && myNickname.isNotEmpty) ? myNickname : 'S';
    final selfFrame = profile.equippedFrame;

    final safeOpponentName = AppStrings.safeOpponentName(widget.opponentName);
    final opponentFrame = widget.opponentFrame;

    const avatarSize = AppDimens.avatarSearch;
    final avatarSlotSize = VisualFrameRegistry.maxFrameSizeFor(avatarSize);
    final avatarBottomInSlot = (avatarSlotSize + avatarSize) / 2.0;

    final selfOverflow = VisualFrameRegistry.getFrameOverflow(
      avatarSize: avatarSize,
      frameId: selfFrame,
    );
    final oppOverflow = VisualFrameRegistry.getFrameOverflow(
      avatarSize: avatarSize,
      frameId: opponentFrame,
    );
    final maxOverflow = math.max(selfOverflow, oppOverflow);
    final nameTopOffset =
        avatarBottomInSlot + maxOverflow + AppDimens.matchmakingNameGap;

    final duration =
        widget.revealDuration ?? AppDimens.matchmakingRevealDuration;

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.surface,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppDimens.screenPaddingHorizontal,
                        vertical: AppDimens.space12,
                      ),
                      child: Column(
                        children: [
                          const SizedBox(height: AppDimens.space16),

                          // Üst Başlık: "Düello başlıyor!"
                          Semantics(
                            header: true,
                            child: const Text(
                              AppStrings.duelStarting,
                              style: TextStyle(
                                fontFamily: AppTextStyles.fontFredoka,
                                fontSize: 30,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),

                          const Spacer(),

                          // Ortadaki Avatarlar + VS Grubu
                          RepaintBoundary(
                            key: const ValueKey('friend_reveal_avatars_group'),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.center,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Sol: Sen
                                  SizedBox(
                                    width: avatarSlotSize,
                                    height: AppDimens
                                        .matchmakingAvatarSlotHeight,
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      alignment: Alignment.topCenter,
                                      children: [
                                        SizedBox(
                                          width: avatarSlotSize,
                                          height: avatarSlotSize,
                                          child: Center(
                                            child: PlayerAvatar.selfMatch(
                                              name: myInitial,
                                              frame: selfFrame,
                                              avatarId: profile.avatarId,
                                              photoUrl: profile.photoUrl,
                                              size: avatarSize,
                                              includeFramePadding: true,
                                            ),
                                          ),
                                        ),
                                        Positioned(
                                          top: nameTopOffset,
                                          left: 0,
                                          right: 0,
                                          child: Text(
                                            AppStrings.you,
                                            style: AppTextStyles.playerName
                                                .copyWith(
                                              color: AppColors.ink,
                                              fontWeight: FontWeight.w800,
                                            ),
                                            textAlign: TextAlign.center,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  // VS Metni
                                  SizedBox(
                                    height: AppDimens
                                        .matchmakingAvatarSlotHeight,
                                    child: Align(
                                      alignment: Alignment.topCenter,
                                      child: SizedBox(
                                        height: avatarSlotSize,
                                        child: const Center(
                                          child: Padding(
                                            padding: EdgeInsets.symmetric(
                                              horizontal:
                                                  AppDimens.matchmakingVsGap,
                                            ),
                                            child: Text(
                                              AppStrings.vs,
                                              style: TextStyle(
                                                fontFamily:
                                                    AppTextStyles.fontFredoka,
                                                fontSize: 26,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.ink,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),

                                  // Sağ: Rakip (Arkadaş)
                                  SizedBox(
                                    width: avatarSlotSize,
                                    height: AppDimens
                                        .matchmakingAvatarSlotHeight,
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      alignment: Alignment.topCenter,
                                      children: [
                                        SizedBox(
                                          width: avatarSlotSize,
                                          height: avatarSlotSize,
                                          child: Center(
                                            child: PlayerAvatar.opponent(
                                              name: safeOpponentName,
                                              frame: opponentFrame,
                                              avatarId: widget.opponentAvatarId,
                                              photoUrl: widget.opponentPhotoUrl,
                                              size: avatarSize,
                                              includeFramePadding: true,
                                            ),
                                          ),
                                        ),
                                        Positioned(
                                          top: nameTopOffset,
                                          left: 0,
                                          right: 0,
                                          child: Text(
                                            safeOpponentName,
                                            style: AppTextStyles.playerName
                                                .copyWith(
                                              color: AppColors.ink,
                                              fontWeight: FontWeight.w800,
                                            ),
                                            textAlign: TextAlign.center,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          const Spacer(),

                          // Alt: 3.5 sn'de dolan metinsiz ilerleme çubuğu
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: AppDimens.space16,
                            ),
                            child: AppProgressBar.filling(
                              key: const ValueKey(
                                  'friend_reveal_progress_bar'),
                              fillDuration: duration,
                              maxWidth: 300,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Rövanş kabul edildiğinde yeni maçın eşleşme (reveal) ekranına geçiş yardımcısı.
///
/// [MatchEndView]'in yerine [FriendMatchRevealScreen] açar (`pushReplacement`),
/// böylece oyuncu geri tuşuyla maç sonu ekranına dönemez.
/// Rankli rövanşlarda (`!matched.isFriendly`) sunucudan gelen enerji bilgisini günceller
/// ve profili sunucuyla senkronize eder. Arkadaş maçı rövanşında enerjiye dokunmaz.
void openRematchReveal(
  BuildContext context,
  WidgetRef ref,
  MatchedServerMessage matched, {
  Duration? revealDuration,
}) {
  if (!context.mounted) return;

  // Rankli rövanşta sunucudan gelen enerji bilgisini güncelle / sunucuyla senkronize et
  if (!matched.isFriendly) {
    if (matched.energy != null) {
      final currentEnergy = ref.read(profileProvider).energy;
      final updatedEnergy = (currentEnergy ??
              EnergyState(
                enabled: true,
                current: matched.energy!.current,
                max: matched.energy!.max,
              ))
          .copyWith(
        enabled: true,
        current: matched.energy!.current,
        max: matched.energy!.max,
        nextEnergyAtMs: matched.energy!.nextEnergyAtMs,
      );
      ref
          .read(profileProvider.notifier)
          .updateEnergy(updatedEnergy, matched.serverNowMs);
    }
    unawaited(ref.read(profileProvider.notifier).syncWithServer());
  }

  Navigator.of(context).pushReplacement(
    MaterialPageRoute(
      builder: (_) => FriendMatchRevealScreen(
        matchId: matched.matchId,
        opponentName: matched.opponentName,
        opponentFrame: matched.opponentFrame,
        opponentAvatarId: matched.opponentAvatarId,
        opponentPhotoUrl: matched.opponentPhotoUrl,
        opponentUid: matched.opponentUid,
        isHost: true,
        isFriendly: matched.isFriendly,
        revealDuration: revealDuration,
      ),
    ),
  );
}
