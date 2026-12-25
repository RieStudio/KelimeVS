import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/audio/feedback_provider.dart';
import '../../../core/audio/feedback_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/update/app_update_notifier.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_pressable.dart';
import '../../../core/widgets/player_avatar.dart';
import '../../../core/widgets/primary_button.dart';
import '../../friend_match/data/friend_match_client.dart';
import '../../friend_match/presentation/friend_join_screen.dart';
import '../../match_request/application/presence_controller.dart';
import '../../match_request/presentation/global_match_request_overlay.dart';
import '../application/friends_notifier.dart';
import '../application/room_invites_notifier.dart';
import '../domain/friends_models.dart';
import 'friends_hub_screen.dart';

/// Kök seviyede (MaterialApp.builder içinde) gelen oda davetlerini ve
/// canlı arkadaşlık isteklerini ekran bağımsız gösteren katman.
///
/// Gösterim kuralları:
/// - `presenceControllerProvider == UserPresenceState.busy` iken (aktif maç,
///   eşleşme araması, oda kurma/katılma, maç sonu ödül akışı) her iki banner
///   da bastırılır.
/// - Oda davetleri kuyruğunda en yeni davet (`invites.last`) önce gösterilir.
/// - Arkadaşlık isteği banner'ı yalnızca canlı `friend_request_received`
///   olaylarında gösterilir (ilk yükleme/senkronizasyonda gösterilmez) ve
///   4 sn sonra kendiliğinden kapanır.
class FriendsNotificationOverlay extends ConsumerStatefulWidget {
  final Widget child;
  final bool enableCountdownTicker;
  final Duration friendRequestBannerDuration;
  final FriendMatchClient Function()? friendJoinClientFactoryForTesting;

  const FriendsNotificationOverlay({
    super.key,
    required this.child,
    this.enableCountdownTicker = true,
    this.friendRequestBannerDuration = const Duration(seconds: 4),
    this.friendJoinClientFactoryForTesting,
  });

  @override
  ConsumerState<FriendsNotificationOverlay> createState() =>
      _FriendsNotificationOverlayState();
}

class _FriendsNotificationOverlayState
    extends ConsumerState<FriendsNotificationOverlay> {
  StreamSubscription<FriendRequestIn>? _liveRequestSub;
  FriendRequestIn? _activeFriendRequest;
  Timer? _friendRequestTimer;
  String? _lastSoundedInviteId;

  @override
  void initState() {
    super.initState();
    _subscribeLiveFriendRequests();
  }

  void _subscribeLiveFriendRequests() {
    _liveRequestSub?.cancel();
    _liveRequestSub = ref
        .read(friendsProvider.notifier)
        .liveIncomingRequests
        .listen(_onLiveFriendRequest);
  }

  void _onLiveFriendRequest(FriendRequestIn request) {
    if (!mounted) return;
    final presence = ref.read(presenceControllerProvider);
    if (presence == UserPresenceState.busy ||
        ref.read(appUpdateProvider).isLocked) {
      // Meşgul ekranlarda veya zorunlu güncelleme kilidinde banner bastırılır; istek sessizce rozete düşer.
      return;
    }

    _friendRequestTimer?.cancel();
    setState(() {
      _activeFriendRequest = request;
    });
    _playFeedback(GameSoundEvent.toggle);

    _friendRequestTimer = Timer(widget.friendRequestBannerDuration, () {
      if (!mounted) return;
      if (_activeFriendRequest?.id == request.id) {
        setState(() {
          _activeFriendRequest = null;
        });
      }
    });
  }

  void _playFeedback(GameSoundEvent event) {
    try {
      ref.read(feedbackServiceProvider).play(event);
    } catch (_) {}
  }

  void _dismissFriendRequestBanner() {
    _friendRequestTimer?.cancel();
    _friendRequestTimer = null;
    if (_activeFriendRequest != null && mounted) {
      setState(() {
        _activeFriendRequest = null;
      });
    }
  }

  void _openFriendsHub() {
    _dismissFriendRequestBanner();
    FocusManager.instance.primaryFocus?.unfocus();
    final navState = rootNavigatorKey.currentState;
    if (navState == null) return;
    navState.push(
      MaterialPageRoute<void>(
        builder: (_) => const FriendsHubScreen(),
      ),
    );
  }

  void _acceptRoomInvite(RoomInvite invite) {
    ref.read(roomInvitesProvider.notifier).dismiss(invite.inviteId);
    FocusManager.instance.primaryFocus?.unfocus();
    final navState = rootNavigatorKey.currentState;
    if (navState == null) return;
    navState.push(
      MaterialPageRoute<void>(
        builder: (_) => FriendJoinScreen(
          client: widget.friendJoinClientFactoryForTesting?.call(),
          initialCode: invite.roomCode,
          autoSubmit: true,
        ),
      ),
    );
  }

  void _dismissRoomInvite(RoomInvite invite) {
    ref.read(roomInvitesProvider.notifier).dismiss(invite.inviteId);
  }

  @override
  void dispose() {
    _liveRequestSub?.cancel();
    _liveRequestSub = null;
    _friendRequestTimer?.cancel();
    _friendRequestTimer = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final presence = ref.watch(presenceControllerProvider);
    final isUpdateLocked = ref.watch(appUpdateProvider.select((s) => s.isLocked));
    final isBusy = presence == UserPresenceState.busy || isUpdateLocked;
    final invites = ref.watch(roomInvitesProvider);
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    // En yeni davet kuyruğun sonundadır (handleIncomingInvite sona ekler).
    final RoomInvite? activeInvite =
        (!isBusy && invites.isNotEmpty) ? invites.last : null;

    if (activeInvite != null && activeInvite.inviteId != _lastSoundedInviteId) {
      _lastSoundedInviteId = activeInvite.inviteId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (ref.read(presenceControllerProvider) != UserPresenceState.busy &&
            !ref.read(appUpdateProvider).isLocked) {
          _playFeedback(GameSoundEvent.opponentFound);
        }
      });
    } else if (invites.isEmpty) {
      _lastSoundedInviteId = null;
    }

    final FriendRequestIn? activeRequest =
        (!isBusy && activeInvite == null) ? _activeFriendRequest : null;

    final bool hasBanner = activeInvite != null || activeRequest != null;

    return Stack(
      children: [
        widget.child,
        if (hasBanner)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimens.space12,
                  AppDimens.space8,
                  AppDimens.space12,
                  0,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppDimens.friendBannerMaxWidth,
                    ),
                    child: AnimatedSlide(
                      offset: Offset.zero,
                      duration: disableAnimations
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      child: activeInvite != null
                          ? FriendsNotificationBanner.roomInvite(
                              key: Key(
                                'room_invite_banner_${activeInvite.inviteId}',
                              ),
                              invite: activeInvite,
                              onJoin: () => _acceptRoomInvite(activeInvite),
                              onDismiss: () => _dismissRoomInvite(activeInvite),
                              enableCountdownTicker:
                                  widget.enableCountdownTicker,
                            )
                          : FriendsNotificationBanner.friendRequest(
                              key: Key(
                                'friend_request_banner_${activeRequest!.id}',
                              ),
                              request: activeRequest,
                              onTap: _openFriendsHub,
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Gelen oda daveti ve canlı arkadaşlık isteği için ortak bildirim bandı.
/// `IncomingMatchRequestBanner` görsel stilini (beyaz kart, koyu kalın
/// çerçeve, sert gölge, `PlayerAvatar`, canlı erişilebilirlik bölgesi) paylaşır.
class FriendsNotificationBanner extends StatefulWidget {
  final String nickname;
  final String avatarId;
  final String? photoUrl;
  final String frame;
  final String title;
  final VoidCallback? onTap;
  final VoidCallback? onJoin;
  final VoidCallback? onDismiss;
  final int? expiresAtMs;
  final String? trackingId;
  final bool enableCountdownTicker;

  const FriendsNotificationBanner._({
    super.key,
    required this.nickname,
    required this.avatarId,
    required this.photoUrl,
    required this.frame,
    required this.title,
    this.onTap,
    this.onJoin,
    this.onDismiss,
    this.expiresAtMs,
    this.trackingId,
    this.enableCountdownTicker = true,
  });

  factory FriendsNotificationBanner.roomInvite({
    Key? key,
    required RoomInvite invite,
    required VoidCallback onJoin,
    required VoidCallback onDismiss,
    bool enableCountdownTicker = true,
  }) {
    return FriendsNotificationBanner._(
      key: key,
      nickname: invite.nickname,
      avatarId: invite.avatarId,
      photoUrl: invite.photoUrl,
      frame: invite.frame,
      title: AppStrings.roomInviteBannerTitle(invite.nickname),
      onJoin: onJoin,
      onDismiss: onDismiss,
      expiresAtMs: invite.expiresAtMs,
      trackingId: invite.inviteId,
      enableCountdownTicker: enableCountdownTicker,
    );
  }

  factory FriendsNotificationBanner.friendRequest({
    Key? key,
    required FriendRequestIn request,
    required VoidCallback onTap,
  }) {
    return FriendsNotificationBanner._(
      key: key,
      nickname: request.nickname,
      avatarId: request.avatarId,
      photoUrl: request.photoUrl,
      frame: request.frame,
      title: AppStrings.friendRequestBannerTitle(request.nickname),
      onTap: onTap,
      trackingId: request.id,
      enableCountdownTicker: false,
    );
  }

  @override
  State<FriendsNotificationBanner> createState() =>
      _FriendsNotificationBannerState();
}

class _FriendsNotificationBannerState extends State<FriendsNotificationBanner>
    with SingleTickerProviderStateMixin {
  Ticker? _ticker;
  Timer? _steppedTimer;
  int _initialSpanMs = 1;
  double _progress = 1.0;
  bool _animationsDisabled = false;

  @override
  void initState() {
    super.initState();
    _resetInitialSpan();
  }

  void _resetInitialSpan() {
    final expiresAtMs = widget.expiresAtMs;
    if (expiresAtMs == null) {
      _initialSpanMs = 1;
      _progress = 1.0;
      return;
    }
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final remaining = expiresAtMs - nowMs;
    _initialSpanMs = remaining.clamp(1000, 300000);
    _progress = remaining <= 0 ? 0.0 : 1.0;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.expiresAtMs == null || !widget.enableCountdownTicker) {
      _updateProgress();
      return;
    }
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_ticker == null && _steppedTimer == null) {
      _animationsDisabled = disableAnimations;
      _setupTicker();
    } else if (_animationsDisabled != disableAnimations) {
      _animationsDisabled = disableAnimations;
      _setupTicker();
    }
  }

  @override
  void didUpdateWidget(covariant FriendsNotificationBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trackingId != widget.trackingId ||
        oldWidget.expiresAtMs != widget.expiresAtMs) {
      _resetInitialSpan();
      if (widget.expiresAtMs != null && widget.enableCountdownTicker) {
        _setupTicker();
      } else {
        _stopTickers();
      }
    }
  }

  void _stopTickers() {
    _ticker?.dispose();
    _ticker = null;
    _steppedTimer?.cancel();
    _steppedTimer = null;
  }

  void _setupTicker() {
    _stopTickers();
    _updateProgress();
    if (_animationsDisabled) {
      _steppedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) _updateProgress();
      });
    } else {
      _ticker = createTicker((_) {
        if (mounted) _updateProgress();
      });
      _ticker?.start();
    }
  }

  void _updateProgress() {
    final expiresAtMs = widget.expiresAtMs;
    if (expiresAtMs == null) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final remaining = expiresAtMs - nowMs;
    final next = (remaining / _initialSpanMs).clamp(0.0, 1.0);
    if ((next - _progress).abs() > 0.002 || remaining <= 0) {
      setState(() {
        _progress = next;
      });
    }
    if (remaining <= 0) {
      _stopTickers();
    }
  }

  @override
  void dispose() {
    _stopTickers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isRoomInvite = widget.onJoin != null;

    final cardContent = Material(
      color: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(AppDimens.friendBannerRadius),
          border: Border.all(
            color: AppColors.ink,
            width: AppDimens.borderThick,
          ),
          boxShadow: const [
            BoxShadow(
              color: AppColors.ink,
              offset: Offset(0, 3),
              blurRadius: 0,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppDimens.friendBannerRadius - 3),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: AppDimens.space12,
                  vertical: isRoomInvite ? AppDimens.space10 : AppDimens.space10,
                ),
                child: Row(
                  children: [
                    PlayerAvatar.opponent(
                      name: widget.nickname,
                      frame: widget.frame,
                      avatarId: widget.avatarId,
                      photoUrl: widget.photoUrl,
                      size: isRoomInvite ? 40 : 34,
                      includeFramePadding: false,
                    ),
                    const SizedBox(width: AppDimens.space10),
                    Expanded(
                      child: Text(
                        widget.title,
                        style: TextStyle(
                          fontFamily: AppTextStyles.fontFredoka,
                          fontSize: isRoomInvite ? 14 : 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                          decoration: TextDecoration.none,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isRoomInvite) ...[
                      const SizedBox(width: AppDimens.space8),
                      PrimaryButton(
                        key: const Key('room_invite_banner_join_button'),
                        text: AppStrings.friendsJoinAction,
                        width: 72,
                        height: 40,
                        fontSize: 13,
                        horizontalPadding: AppDimens.space8,
                        backgroundColor: AppColors.friendPrimary,
                        shadowColor: AppColors.ink,
                        onPressed: widget.onJoin,
                      ),
                      const SizedBox(width: AppDimens.space6),
                      AppIconButton(
                        key: const Key('room_invite_banner_dismiss_button'),
                        icon: AppIcons.close,
                        semanticLabel: AppStrings.roomInviteDismissSemantic,
                        size: 40,
                        borderColor: AppColors.ink,
                        onTap: widget.onDismiss,
                      ),
                    ],
                  ],
                ),
              ),
              if (widget.expiresAtMs != null)
                SizedBox(
                  height: AppDimens.friendBannerProgressHeight,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: _progress,
                      child: Container(
                        key: const Key('room_invite_banner_progress_bar'),
                        color: _progress <= 0.2
                            ? AppColors.danger
                            : AppColors.friendPrimary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    return Semantics(
      liveRegion: true,
      button: widget.onTap != null,
      label: widget.title,
      child: widget.onTap != null
          ? AppPressable(
              key: const Key('friend_request_banner_tap_area'),
              onTap: widget.onTap,
              actionDelay: Duration.zero,
              ensureMinTouchTarget: false,
              builder: (_, _) => cardContent,
            )
          : cardContent,
    );
  }
}
