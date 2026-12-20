import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/icons/app_icons.dart';
import '../../../core/network/network_status_provider.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/player_avatar.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/secondary_button.dart';
import '../../friends/application/friends_notifier.dart';
import '../../friends/application/room_invites_notifier.dart';
import '../../friends/domain/friends_models.dart';
import '../../profile/application/profile_notifier.dart';
import '../data/friend_match_client.dart';
import '../../match_request/application/presence_controller.dart';
import 'friend_reveal_screen.dart';
import 'widgets/versus_tiles_badge.dart';

/// "Oda Kur" ekranı: 6 haneli kodu üretir, gösterir, paylaşım menüsünü açar
/// ve rakip katıldığında maça yönlendirir.
class FriendHostScreen extends ConsumerStatefulWidget {
  final FriendMatchClient? client;
  final String? autoInviteUid;

  const FriendHostScreen({
    super.key,
    this.client,
    this.autoInviteUid,
  });

  @override
  ConsumerState<FriendHostScreen> createState() => _FriendHostScreenState();
}

class _FriendHostScreenState extends ConsumerState<FriendHostScreen>
    with WidgetsBindingObserver {
  late final FriendMatchClient _client;
  StreamSubscription<FriendMatchEvent>? _subscription;

  String? _code;
  int _remainingSeconds = 300; // 5 dakika
  Timer? _countdownTimer;
  Timer? _dotsTimer;
  int _activeDotIndex = 0;
  bool _isLoading = true;
  String? _errorMessage;
  bool _isMatched = false;
  bool _autoInviteSent = false;
  final Set<String> _invitedUids = <String>{};
  final Set<String> _invitingUids = <String>{};
  late final BannerSuppressionNotifier _suppressionNotifier;
  late final PresenceController _presenceController;

  @override
  void initState() {
    super.initState();
    _presenceController = ref.read(presenceControllerProvider.notifier);
    _presenceController.acquireBusy('friend_host');
    WidgetsBinding.instance.addObserver(this);
    _suppressionNotifier = ref.read(bannerSuppressionProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _suppressionNotifier.suppress();
      }
    });
    _client = widget.client ?? FriendMatchClient();
    _subscription = _client.events.listen(_handleEvent);

    // Üç nokta animasyonu
    _dotsTimer = Timer.periodic(const Duration(milliseconds: 350), (_) {
      if (mounted) {
        setState(() {
          _activeDotIndex = (_activeDotIndex + 1) % 3;
        });
      }
    });

    _initRoom();
  }

  void _initRoom() {
    final profile = ref.read(profileProvider);
    final nickname = (profile.nickname != null && profile.nickname!.trim().isNotEmpty)
        ? profile.nickname!.trim()
        : null;

    _client.createRoom(name: nickname);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // WhatsApp/Telegram'dan uygulamaya geri dönüldüğünde odaya devam et
    if (state == AppLifecycleState.resumed && _code != null && !_isMatched) {
      _client.resumeRoom(_code!);
    }
  }

  void _startCountdown(int expiresAt) {
    _countdownTimer?.cancel();
    final now = DateTime.now().millisecondsSinceEpoch;
    final diffSec = ((expiresAt - now) / 1000).ceil();
    _remainingSeconds = diffSec > 0 ? diffSec : 0;

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_remainingSeconds > 0) {
        setState(() {
          _remainingSeconds--;
        });
      } else {
        timer.cancel();
        _showExpiredDialog();
      }
    });
  }

  void _handleEvent(FriendMatchEvent event) {
    if (!mounted) return;

    if (event is FriendMatchRoomCreated) {
      setState(() {
        _isLoading = false;
        _code = event.code;
      });
      _startCountdown(event.expiresAt);
      _maybeSendAutoInvite(event.code);
    } else if (event is FriendMatchRoomResumed) {
      setState(() {
        _isLoading = false;
        _code = event.code;
      });
      _startCountdown(event.expiresAt);
    } else if (event is FriendMatchMatched) {
      _onMatched(event.matchId, event.opponentName, event.opponentFrame, event.opponentUid, event.opponentAvatarId, event.opponentPhotoUrl);
    } else if (event is FriendMatchRoomExpired) {
      _showExpiredDialog();
    } else if (event is FriendMatchFailed) {
      setState(() {
        _isLoading = false;
        _errorMessage = event.message;
      });
    }
  }

  Future<void> _maybeSendAutoInvite(String roomCode) async {
    final targetUid = widget.autoInviteUid?.trim();
    if (_autoInviteSent || targetUid == null || targetUid.isEmpty) return;
    _autoInviteSent = true;
    await _inviteFriend(targetUid, roomCode: roomCode);
  }

  Future<void> _inviteFriend(String targetUid, {String? roomCode}) async {
    final code = roomCode ?? _code;
    if (code == null ||
        targetUid.isEmpty ||
        _invitedUids.contains(targetUid) ||
        _invitingUids.contains(targetUid)) {
      return;
    }

    setState(() {
      _invitingUids.add(targetUid);
    });

    final result = await ref
        .read(roomInvitesProvider.notifier)
        .sendRoomInvite(toUid: targetUid, roomCode: code);
    if (!mounted) return;

    setState(() {
      _invitingUids.remove(targetUid);
      if (result is RoomInviteSent) {
        _invitedUids.add(targetUid);
      }
    });

    final message = switch (result) {
      RoomInviteSent _ => AppStrings.friendsInviteSentToast,
      RoomInviteFailed(:final message) => message,
    };

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(
              color: AppColors.card,
              fontFamily: AppTextStyles.fontNunito,
              fontWeight: FontWeight.w700,
            ),
          ),
          backgroundColor: AppColors.ink,
        ),
      );
  }

  void _onMatched(String matchId, String opponentName, String opponentFrame, [String? opponentUid, String opponentAvatarId = 'm1', String? opponentPhotoUrl]) {
    if (_isMatched) return;
    _isMatched = true;
    _countdownTimer?.cancel();
    _dotsTimer?.cancel();
    _subscription?.cancel();
    unawaited(_client.close());

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => FriendMatchRevealScreen(
          matchId: matchId,
          opponentName: opponentName,
          opponentFrame: opponentFrame,
          opponentAvatarId: opponentAvatarId,
          opponentPhotoUrl: opponentPhotoUrl,
          opponentUid: opponentUid,
          isHost: true,
        ),
      ),
    );
  }

  void _showExpiredDialog() {
    _countdownTimer?.cancel();
    _dotsTimer?.cancel();

    if (!mounted) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: AppDimens.borderRadiusDialog,
          side: const BorderSide(
            color: AppColors.ink,
            width: AppDimens.borderThick,
          ),
        ),
        title: const Text(
          AppStrings.roomExpiredTitle,
          style: AppTextStyles.cardTitle,
        ),
        content: const Text(
          AppStrings.roomExpiredMessage,
          style: AppTextStyles.bodyText,
        ),
        actions: [
          PrimaryButton(
            text: AppStrings.ok,
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              Navigator.of(context).pop();
            },
          ),
        ],
      ),
    );
  }

  void _copyCode() {
    if (_code == null) return;
    Clipboard.setData(ClipboardData(text: _code!));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text(
            AppStrings.codeCopied,
            style: TextStyle(
              color: AppColors.card,
              fontFamily: AppTextStyles.fontNunito,
              fontWeight: FontWeight.w700,
            ),
          ),
          backgroundColor: AppColors.ink,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.only(
            left: AppDimens.screenPaddingHorizontal,
            right: AppDimens.screenPaddingHorizontal,
            bottom: AppDimens.space16 + AppDimens.secondaryButtonHeight + AppDimens.space16,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  void _shareCode() {
    if (_code == null) return;
    final text = AppStrings.friendDuelShareText(_code!);
    Share.share(text);
  }

  void _cancelAndExit() {
    _countdownTimer?.cancel();
    _dotsTimer?.cancel();
    _client.cancelRoom(code: _code);
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _presenceController.releaseBusy('friend_host');
    _suppressionNotifier.unsuppress();
    WidgetsBinding.instance.removeObserver(this);
    _countdownTimer?.cancel();
    _dotsTimer?.cancel();
    _subscription?.cancel();
    if (!_isMatched) {
      _client.close();
    }
    super.dispose();
  }

  String _formatDuration(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  Widget _buildTopBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimens.screenPaddingHorizontal,
        vertical: AppDimens.space12,
      ),
      child: Row(
        children: [
          AppIconButton(
            key: const Key('friend_host_back_button'),
            icon: AppIcons.back,
            semanticLabel: AppStrings.back,
            onTap: _cancelAndExit,
          ),
          const Expanded(
            child: Text(
              AppStrings.friendDuel,
              style: AppTextStyles.screenTitle,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(width: AppDimens.iconButtonSize, height: AppDimens.iconButtonSize),
        ],
      ),
    );
  }

  Widget _buildCodeBoxes(String code) {
    final padded = code.padRight(6, '-');
    return Semantics(
      label: '${AppStrings.yourInviteCode}: $code',
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(6, (index) {
            final char = padded[index];
            return Padding(
              padding: EdgeInsets.only(
                right: index < 5 ? AppDimens.roomCodeBoxGap : 0,
              ),
              child: Container(
                key: Key('room_code_box_$index'),
                width: AppDimens.roomCodeBoxWidth,
                height: AppDimens.roomCodeBoxHeight,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(
                    AppDimens.roomCodeBoxRadius,
                  ),
                  border: Border.all(
                    color: AppColors.friendInk,
                    width: AppDimens.borderThick,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: AppColors.friendInk,
                      offset: Offset(0, 3),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: Text(
                  char,
                  style: const TextStyle(
                    fontFamily: AppTextStyles.fontFredoka,
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    color: AppColors.friendInk,
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _buildVersusSlots(bool disableAnimations) {
    final profile = ref.watch(profileProvider);
    final selfName = (profile.nickname != null && profile.nickname!.trim().isNotEmpty)
        ? profile.nickname!.trim()
        : AppStrings.friendHostYouSlot;

    final innerCardRadius = BorderRadius.circular(
      AppDimens.radiusListCard - AppDimens.borderThick,
    );

    return Container(
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: AppDimens.borderRadiusListCard,
        border: Border.all(
          color: AppColors.friendInk,
          width: AppDimens.borderThick,
        ),
        boxShadow: const [
          BoxShadow(
            color: AppColors.friendInk,
            offset: Offset(0, 3),
            blurRadius: 0,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: innerCardRadius,
        child: Stack(
          children: [
            // Kartın arkasında, tam yüksekliği kaplayan kırık dikey çatlak çizgisi
            const Positioned.fill(
              child: Center(
                child: VersusCrackLine(
                  key: Key('versus_crack_line'),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppDimens.space16,
                vertical: AppDimens.space14,
              ),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PlayerAvatar.selfMatch(
                              name: selfName,
                              frame: profile.equippedFrame,
                              avatarId: profile.avatarId,
                              photoUrl: profile.useGooglePhoto
                                  ? profile.photoUrl
                                  : null,
                              size: 48,
                              includeFramePadding: false,
                            ),
                            const SizedBox(height: AppDimens.space6),
                            const Text(
                              AppStrings.friendHostYouSlot,
                              style: TextStyle(
                                fontFamily: AppTextStyles.fontNunito,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppColors.friendInk,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: AppDimens.space8,
                        ),
                        child: SizedBox(
                          height: 48,
                          child: Center(
                            child: VersusTilesBadge(
                              key: Key('versus_tiles_badge'),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppColors.friendSubtitle,
                                  width: AppDimens.borderThin,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.person_outline_rounded,
                                color: AppColors.friendSubtitle,
                                size: 26,
                              ),
                            ),
                            const SizedBox(height: AppDimens.space6),
                            const Text(
                              AppStrings.friendHostWaitingSlot,
                              style: TextStyle(
                                fontFamily: AppTextStyles.fontNunito,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.friendSubtitle,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppDimens.space10),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(AppDimens.space8),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppDimens.space8,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text(
                              AppStrings.waitingForOpponent,
                              style: AppTextStyles.bodyText.copyWith(
                                color: AppColors.friendSubtitle,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: AppDimens.space8),
                          ...List.generate(3, (index) {
                            final isActive =
                                !disableAnimations && index == _activeDotIndex;
                            return AnimatedContainer(
                              duration: disableAnimations
                                  ? Duration.zero
                                  : const Duration(milliseconds: 250),
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              width: isActive ? 10 : 7,
                              height: isActive ? 10 : 7,
                              decoration: BoxDecoration(
                                color: index == 0
                                    ? AppColors.primary
                                    : index == 1
                                        ? AppColors.bright
                                        : AppColors.mint,
                                shape: BoxShape.circle,
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInviteFriendsSection(List<Friend> visibleFriends) {
    return Column(
      key: const Key('host_invite_friends_section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          AppStrings.friendHostInviteSectionTitle,
          style: TextStyle(
            fontFamily: AppTextStyles.fontFredoka,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppColors.friendInk,
          ),
        ),
        const SizedBox(height: AppDimens.space10),
        Container(
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: AppDimens.borderRadiusListCard,
            border: Border.all(
              color: AppColors.friendInk,
              width: AppDimens.borderThick,
            ),
            boxShadow: const [
              BoxShadow(
                color: AppColors.friendInk,
                offset: Offset(0, 4),
                blurRadius: 0,
              ),
            ],
          ),
          child: Column(
            children: [
              for (int i = 0; i < visibleFriends.length; i++) ...[
                _buildInviteFriendRow(visibleFriends[i]),
                if (i < visibleFriends.length - 1)
                  const Divider(
                    height: 1,
                    thickness: 1,
                    color: AppColors.stageEdge,
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildInviteFriendRow(Friend friend) {
    final isInvited = _invitedUids.contains(friend.uid);
    final isInviting = _invitingUids.contains(friend.uid);

    return Padding(
      key: Key('host_invite_row_${friend.uid}'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimens.space12,
        vertical: AppDimens.space10,
      ),
      child: Row(
        children: [
          PlayerAvatar.opponent(
            name: friend.nickname,
            frame: friend.frame,
            avatarId: friend.avatarId,
            photoUrl: friend.photoUrl,
            size: 40,
            includeFramePadding: false,
          ),
          const SizedBox(width: AppDimens.space10),
          Expanded(
            child: Text(
              friend.nickname,
              style: const TextStyle(
                fontFamily: AppTextStyles.fontNunito,
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.friendInk,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: AppDimens.space8),
          if (isInvited)
            SecondaryButton(
              key: Key('host_invite_button_${friend.uid}'),
              text: AppStrings.friendHostInvitedLabel,
              width: AppDimens.hostInviteButtonWidth,
              height: AppDimens.hostInviteButtonHeight,
              horizontalPadding: AppDimens.space6,
              backgroundColor: AppColors.checkboxDisabledFill,
              borderColor: AppColors.checkboxDisabledBorder,
              textColor: AppColors.friendSubtitle,
              boxShadow: const [],
              onPressed: null,
            )
          else
            PrimaryButton(
              key: Key('host_invite_button_${friend.uid}'),
              text: AppStrings.friendsInviteAction,
              width: AppDimens.hostInviteButtonWidth,
              height: AppDimens.hostInviteButtonHeight,
              fontSize: 13,
              horizontalPadding: AppDimens.space8,
              backgroundColor: AppColors.friendBlue,
              shadowColor: AppColors.actionBlueShadow,
              onPressed:
                  isInviting ? null : () => _inviteFriend(friend.uid),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWarningTime = _remainingSeconds <= 60;
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final friendsState = ref.watch(friendsProvider);
    final showInviteFriends =
        friendsState.status != FriendsStatus.unavailableGuest &&
        friendsState.snapshot.friends.isNotEmpty;
    final visibleFriends = showInviteFriends
        ? friendsState.snapshot.friends.take(20).toList(growable: false)
        : const <Friend>[];

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(context),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimens.screenPaddingHorizontal,
                  0,
                  AppDimens.screenPaddingHorizontal,
                  AppDimens.space12,
                ),
                child: _isLoading
                    ? const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(color: AppColors.primary),
                            SizedBox(height: AppDimens.space16),
                            Text(
                              AppStrings.creatingRoom,
                              style: AppTextStyles.bodyText,
                            ),
                          ],
                        ),
                      )
                    : _errorMessage != null
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.error_outline_rounded,
                                  size: 48,
                                  color: AppColors.danger,
                                ),
                                const SizedBox(height: AppDimens.space16),
                                Text(
                                  _errorMessage!,
                                  style: AppTextStyles.bodyText,
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: AppDimens.space24),
                                SecondaryButton(
                                  text: AppStrings.cancel,
                                  onPressed: _cancelAndExit,
                                ),
                              ],
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.only(
                                    top: AppDimens.space8,
                                    bottom: AppDimens.space16,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      // 1. 6 Haneli Oda Kodu + Kopyala / Paylaş
                                      Text(
                                        AppStrings.yourInviteCode,
                                        textAlign: TextAlign.center,
                                        style: AppTextStyles.sectionLabel
                                            .copyWith(
                                          fontSize: 13,
                                          letterSpacing: 1.2,
                                          color: AppColors.friendSubtitle,
                                        ),
                                      ),
                                      const SizedBox(height: AppDimens.space10),
                                      _buildCodeBoxes(_code ?? '------'),
                                      const SizedBox(height: AppDimens.space10),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.timer_outlined,
                                            size: 16,
                                            color: isWarningTime
                                                ? AppColors.danger
                                                : AppColors.friendSubtitle,
                                          ),
                                          const SizedBox(
                                            width: AppDimens.space6,
                                          ),
                                          Flexible(
                                            child: Text(
                                              '${AppStrings.codeValidity} ${_formatDuration(_remainingSeconds)}',
                                              style: AppTextStyles.bodyText
                                                  .copyWith(
                                                color: isWarningTime
                                                    ? AppColors.danger
                                                    : AppColors.friendSubtitle,
                                                fontWeight: isWarningTime
                                                    ? FontWeight.w800
                                                    : FontWeight.w600,
                                                fontSize: 14,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: AppDimens.space14),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: SecondaryButton(
                                              key: const Key(
                                                'copy_invite_code_button',
                                              ),
                                              text: AppStrings.friendsCopyAction,
                                              height: AppDimens.minTouchTarget,
                                              onPressed: _copyCode,
                                            ),
                                          ),
                                          const SizedBox(
                                            width: AppDimens.space10,
                                          ),
                                          Expanded(
                                            child: PrimaryButton(
                                              key: const Key(
                                                'share_invite_code_button',
                                              ),
                                              text: AppStrings.shareCode,
                                              height: AppDimens.minTouchTarget,
                                              backgroundColor:
                                                  AppColors.friendBlue,
                                              shadowColor:
                                                  AppColors.actionBlueShadow,
                                              onPressed: _shareCode,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: AppDimens.space16),

                                      // 2. "Sen" vs "Bekleniyor" Yuvaları
                                      _buildVersusSlots(disableAnimations),

                                      // 3. "Arkadaşını davet et" Bölümü
                                      if (showInviteFriends) ...[
                                        const SizedBox(
                                          height: AppDimens.space20,
                                        ),
                                        _buildInviteFriendsSection(
                                          visibleFriends,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: AppDimens.space8),
                              // 4. "Odayı Kapat" Butonu
                              SecondaryButton(
                                key: const Key('friend_host_close_room_button'),
                                text: AppStrings.friendHostCloseRoom,
                                onPressed: _cancelAndExit,
                              ),
                            ],
                          ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

