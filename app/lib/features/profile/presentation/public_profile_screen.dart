import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/icons/app_icons.dart';
import '../../../core/network/network_guard.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/display_name_resolver.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/player_avatar.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/secondary_button.dart';
import '../../../core/widgets/stat_card.dart';
import '../../achievements/domain/achievement_ui_manifest.dart';
import '../../achievements/presentation/widgets/achievement_badges_row.dart';
import '../../friends/application/friends_notifier.dart';
import '../../friends/domain/friends_models.dart';
import '../../game/application/bot_rematch_controller.dart';
import '../../game/application/match_end_rematch_state.dart';
import '../../game/domain/bot/bot_profile_generator.dart';
import '../../match_request/application/match_requests_notifier.dart';
import '../../match_request/application/match_requests_providers.dart';
import '../../match_request/domain/match_request_models.dart';
import '../../match_request/presentation/widgets/match_request_toast.dart';
import '../application/public_profile_provider.dart';
import '../domain/public_profile_model.dart';

/// Başka bir oyuncunun herkese açık profilini açan evrensel rota yardımcısı.
Future<void> openPublicProfile(BuildContext context, String uid) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PublicProfileScreen(uid: uid),
    ),
  );
}

/// Başka bir oyuncunun herkese açık profil ekranı.
class PublicProfileScreen extends ConsumerStatefulWidget {
  final String uid;
  final BotRematchController Function()? botRequestControllerFactoryForTesting;

  const PublicProfileScreen({
    super.key,
    required this.uid,
    this.botRequestControllerFactoryForTesting,
  });

  @override
  ConsumerState<PublicProfileScreen> createState() =>
      _PublicProfileScreenState();
}

class _PublicProfileScreenState extends ConsumerState<PublicProfileScreen> {
  bool? _localBlockedState;
  bool _isBusy = false;
  FriendshipStatus? _localFriendshipStatus;
  String? _localRequestId;
  bool _isFriendshipBusy = false;
  BotRematchController? _botRequestController;

  bool get _isBotProfile => BotProfileGenerator.isBotProfileUid(widget.uid);

  @override
  void dispose() {
    _botRequestController?.removeListener(_onBotRequestChanged);
    _botRequestController?.dispose();
    super.dispose();
  }

  void _onBotRequestChanged() {
    final controller = _botRequestController;
    if (controller == null || !mounted) return;
    final currentState = controller.state;
    if (currentState is MatchEndRematchDeclined ||
        currentState is MatchEndRematchExpired) {
      final isDeclined = currentState is MatchEndRematchDeclined;
      final toastMsg = isDeclined
          ? AppStrings.matchRequestDeclinedToast
          : AppStrings.matchRequestExpiredToast;
      final iconCfg = isDeclined
          ? matchRequestToastIconForEndStatus(MatchRequestEndStatus.declined)
          : null;
      ref.read(matchRequestToastProvider.notifier).showToast(
            toastMsg,
            isDanger: isDeclined,
            iconAsset: iconCfg?.assetPath,
            iconColor: iconCfg?.color,
          );
      controller.removeListener(_onBotRequestChanged);
      _botRequestController = null;
      Future.microtask(controller.dispose);
    }
    setState(() {});
  }

  void _startBotMatchRequest() {
    _botRequestController?.removeListener(_onBotRequestChanged);
    _botRequestController?.dispose();
    final controller = widget.botRequestControllerFactoryForTesting?.call() ??
        BotRematchController(isNormalEnd: true);
    controller.addListener(_onBotRequestChanged);
    _botRequestController = controller;
    controller.offerRematch();
    setState(() {});
  }

  void _cancelBotMatchRequest() {
    _botRequestController?.cancelRematch();
    _botRequestController?.removeListener(_onBotRequestChanged);
    _botRequestController?.dispose();
    _botRequestController = null;
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    try {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final isMe = ref.read(isCurrentUserProvider(widget.uid));
        if (isMe) {
          Navigator.of(context).pop();
        }
      });
    } catch (_) {}
  }

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(
            fontFamily: AppTextStyles.fontNunito,
            fontWeight: FontWeight.w700,
          ),
        ),
        backgroundColor: AppColors.ink,
      ),
    );
  }

  Future<void> _handleBlock(BuildContext context, String nickname) async {
    if (!_isBotProfile && !ensureNetworkConnected(context, ref)) return;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.card,
          shape: RoundedRectangleBorder(
            borderRadius: AppDimens.borderRadiusDialog,
            side: const BorderSide(
              color: AppColors.ink,
              width: AppDimens.borderThick,
            ),
          ),
          title: const Text(
            AppStrings.blockDialogTitle,
            style: AppTextStyles.cardTitle,
          ),
          content: Text(
            AppStrings.blockDialogMessage(nickname),
            style: AppTextStyles.bodyText,
          ),
          actions: [
            PrimaryButton(
              text: AppStrings.blockConfirm,
              backgroundColor: AppColors.danger,
              shadowColor: AppColors.dangerDark,
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
            const SizedBox(height: AppDimens.space8),
            SecondaryButton(
              text: AppStrings.cancel,
              onPressed: () => Navigator.of(dialogContext).pop(false),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isBusy = true);
    try {
      await ref.read(publicProfileServiceProvider).blockUser(widget.uid);
      if (mounted) {
        setState(() {
          _localBlockedState = true;
          _localFriendshipStatus = FriendshipStatus.unavailable;
          _localRequestId = null;
          _isBusy = false;
        });
        try {
          unawaited(ref.read(friendsProvider.notifier).loadFriends(force: true));
        } catch (_) {}
        _showSnackBar(AppStrings.profileBlockedSuccess);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isBusy = false);
        final msg = e is PublicProfileException
            ? e.message
            : AppStrings.profileGenericError;
        _showSnackBar(msg);
      }
    }
  }

  Future<void> _handleUnblock(BuildContext context) async {
    if (!_isBotProfile && !ensureNetworkConnected(context, ref)) return;

    setState(() => _isBusy = true);
    try {
      await ref.read(publicProfileServiceProvider).unblockUser(widget.uid);
      if (mounted) {
        setState(() {
          _localBlockedState = false;
          _isBusy = false;
        });
        _showSnackBar(AppStrings.profileUnblockedSuccess);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isBusy = false);
        final msg = e is PublicProfileException
            ? e.message
            : AppStrings.unblockGenericError;
        _showSnackBar(msg);
      }
    }
  }

  ({FriendshipStatus status, String? requestId}) _resolveFriendship(
    PublicProfile profile, {
    required bool isBlocked,
    required bool isSelf,
    required bool isFriendFromStore,
    required FriendsState friendsState,
  }) {
    if (isSelf || _isBotProfile || isBlocked) {
      return (status: FriendshipStatus.unavailable, requestId: null);
    }
    if (friendsState.status == FriendsStatus.unavailableGuest) {
      return (status: FriendshipStatus.unavailable, requestId: null);
    }

    final baseStatus = _localFriendshipStatus ?? profile.friendshipStatus;
    final baseRequestId = _localRequestId ?? profile.requestId;

    if (baseStatus == FriendshipStatus.unavailable) {
      return (status: FriendshipStatus.unavailable, requestId: null);
    }

    if (isFriendFromStore) {
      return (status: FriendshipStatus.friends, requestId: null);
    }

    if (baseStatus == FriendshipStatus.none) {
      final outMatch = friendsState.snapshot.outgoing
          .where((r) => r.toUid == widget.uid)
          .cast<FriendRequestOut?>()
          .firstOrNull;
      if (outMatch != null) {
        return (status: FriendshipStatus.pendingOut, requestId: outMatch.id);
      }
      final inMatch = friendsState.snapshot.incoming
          .where((r) => r.fromUid == widget.uid)
          .cast<FriendRequestIn?>()
          .firstOrNull;
      if (inMatch != null) {
        return (status: FriendshipStatus.pendingIn, requestId: inMatch.id);
      }
    }

    return (status: baseStatus, requestId: baseRequestId);
  }

  Future<void> _handleSendFriendRequest(String nickname) async {
    if (_isFriendshipBusy) return;
    if (!ensureNetworkConnected(context, ref)) return;
    setState(() => _isFriendshipBusy = true);
    try {
      final result = await ref.read(friendsProvider.notifier).sendRequest(
            toUid: widget.uid,
            targetNickname: nickname,
          );
      if (!mounted) return;
      if (result is FriendsSuccess<SendFriendRequestOutcome>) {
        final outcome = result.data;
        if (outcome is SendFriendRequestAutoAccepted) {
          setState(() {
            _localFriendshipStatus = FriendshipStatus.friends;
            _localRequestId = null;
          });
          _showSnackBar(AppStrings.friendsAutoAcceptedToast);
        } else if (outcome is SendFriendRequestPending) {
          setState(() {
            _localFriendshipStatus = FriendshipStatus.pendingOut;
            _localRequestId = outcome.id;
          });
          _showSnackBar(AppStrings.friendsRequestSentToast);
        }
      } else if (result is FriendsError<SendFriendRequestOutcome>) {
        _showSnackBar(result.failure.message);
      }
    } finally {
      if (mounted) {
        setState(() => _isFriendshipBusy = false);
      }
    }
  }

  Future<void> _handleWithdrawFriendRequest(String? requestId) async {
    if (_isFriendshipBusy || requestId == null || requestId.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        return AlertDialog(
          key: const Key('public_profile_withdraw_request_dialog'),
          backgroundColor: AppColors.card,
          shape: RoundedRectangleBorder(
            borderRadius: AppDimens.borderRadiusDialog,
            side: const BorderSide(
              color: AppColors.ink,
              width: AppDimens.borderThick,
            ),
          ),
          title: const Text(
            AppStrings.profileWithdrawRequestTitle,
            style: AppTextStyles.cardTitle,
          ),
          content: const Text(
            AppStrings.profileWithdrawRequestMessage,
            style: AppTextStyles.bodyText,
          ),
          actions: [
            PrimaryButton(
              key: const Key('public_profile_withdraw_confirm_button'),
              text: AppStrings.profileWithdrawRequestConfirm,
              backgroundColor: AppColors.danger,
              shadowColor: AppColors.dangerDark,
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
            const SizedBox(height: AppDimens.space8),
            SecondaryButton(
              key: const Key('public_profile_withdraw_cancel_button'),
              text: AppStrings.profileDismissAction,
              onPressed: () => Navigator.of(dialogContext).pop(false),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;
    if (!ensureNetworkConnected(context, ref)) return;

    setState(() => _isFriendshipBusy = true);
    try {
      final result =
          await ref.read(friendsProvider.notifier).cancelRequest(requestId);
      if (!mounted) return;
      if (result is FriendsSuccess<void>) {
        setState(() {
          _localFriendshipStatus = FriendshipStatus.none;
          _localRequestId = null;
        });
        _showSnackBar(AppStrings.profileRequestWithdrawnToast);
      } else if (result is FriendsError<void>) {
        _showSnackBar(result.failure.message);
      }
    } finally {
      if (mounted) {
        setState(() => _isFriendshipBusy = false);
      }
    }
  }

  Future<void> _handleAcceptFriendRequest(String? requestId) async {
    if (_isFriendshipBusy || requestId == null || requestId.isEmpty) return;
    if (!ensureNetworkConnected(context, ref)) return;

    setState(() => _isFriendshipBusy = true);
    try {
      final result =
          await ref.read(friendsProvider.notifier).acceptRequest(requestId);
      if (!mounted) return;
      if (result is FriendsSuccess<Friend>) {
        setState(() {
          _localFriendshipStatus = FriendshipStatus.friends;
          _localRequestId = null;
        });
        _showSnackBar(AppStrings.friendsAutoAcceptedToast);
      } else if (result is FriendsError<Friend>) {
        _showSnackBar(result.failure.message);
      }
    } finally {
      if (mounted) {
        setState(() => _isFriendshipBusy = false);
      }
    }
  }

  Future<void> _handleDeclineFriendRequest(String? requestId) async {
    if (_isFriendshipBusy || requestId == null || requestId.isEmpty) return;
    if (!ensureNetworkConnected(context, ref)) return;

    setState(() => _isFriendshipBusy = true);
    try {
      final result =
          await ref.read(friendsProvider.notifier).declineRequest(requestId);
      if (!mounted) return;
      if (result is FriendsSuccess<void>) {
        setState(() {
          _localFriendshipStatus = FriendshipStatus.none;
          _localRequestId = null;
        });
        _showSnackBar(AppStrings.profileRequestDeclinedToast);
      } else if (result is FriendsError<void>) {
        _showSnackBar(result.failure.message);
      }
    } finally {
      if (mounted) {
        setState(() => _isFriendshipBusy = false);
      }
    }
  }

  Future<void> _handleRemoveFriend(String nickname) async {
    if (_isFriendshipBusy) return;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        return AlertDialog(
          key: const Key('public_profile_remove_friend_dialog'),
          backgroundColor: AppColors.card,
          shape: RoundedRectangleBorder(
            borderRadius: AppDimens.borderRadiusDialog,
            side: const BorderSide(
              color: AppColors.ink,
              width: AppDimens.borderThick,
            ),
          ),
          title: const Text(
            AppStrings.profileRemoveFriendAction,
            style: AppTextStyles.cardTitle,
          ),
          content: Text(
            AppStrings.profileRemoveFriendDialogMessage(nickname),
            style: AppTextStyles.bodyText,
          ),
          actions: [
            PrimaryButton(
              key: const Key('public_profile_remove_friend_confirm_button'),
              text: AppStrings.profileRemoveFriendConfirm,
              backgroundColor: AppColors.danger,
              shadowColor: AppColors.dangerDark,
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
            const SizedBox(height: AppDimens.space8),
            SecondaryButton(
              key: const Key('public_profile_remove_friend_cancel_button'),
              text: AppStrings.profileDismissAction,
              onPressed: () => Navigator.of(dialogContext).pop(false),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;
    if (!ensureNetworkConnected(context, ref)) return;

    setState(() => _isFriendshipBusy = true);
    try {
      final result =
          await ref.read(friendsProvider.notifier).removeFriend(widget.uid);
      if (!mounted) return;
      if (result is FriendsSuccess<void>) {
        setState(() {
          _localFriendshipStatus = FriendshipStatus.none;
          _localRequestId = null;
        });
        _showSnackBar(AppStrings.profileFriendRemovedToast);
      } else if (result is FriendsError<void>) {
        _showSnackBar(result.failure.message);
      }
    } finally {
      if (mounted) {
        setState(() => _isFriendshipBusy = false);
      }
    }
  }

  Widget _buildFriendshipAction({
    required FriendshipStatus status,
    required String? requestId,
    required String nickname,
  }) {
    switch (status) {
      case FriendshipStatus.unavailable:
        return const SizedBox.shrink();

      case FriendshipStatus.none:
        return PrimaryButton(
          key: const Key('public_profile_add_friend_button'),
          text: AppStrings.profileAddFriendAction,
          height: AppDimens.profileFriendshipButtonHeight,
          backgroundColor: AppColors.friendBlue,
          shadowColor: AppColors.actionBlueShadow,
          leadingIcon: const AppIcon(
            AppIcons.personAdd,
            size: 22,
            color: AppColors.card,
          ),
          onPressed: _isFriendshipBusy
              ? null
              : () => _handleSendFriendRequest(nickname),
        );

      case FriendshipStatus.pendingOut:
        return SecondaryButton(
          key: const Key('public_profile_request_sent_button'),
          text: AppStrings.profileRequestSentLabel,
          height: AppDimens.profileFriendshipButtonHeight,
          backgroundColor: AppColors.checkboxDisabledFill,
          borderColor: AppColors.checkboxDisabledBorder,
          textColor: AppColors.friendSubtitle,
          boxShadow: const [],
          onPressed: _isFriendshipBusy
              ? null
              : () => _handleWithdrawFriendRequest(requestId),
        );

      case FriendshipStatus.pendingIn:
        return Row(
          key: const Key('public_profile_pending_in_actions'),
          children: [
            Expanded(
              child: PrimaryButton(
                key: const Key('public_profile_accept_friend_button'),
                text: AppStrings.profileAcceptFriendAction,
                height: AppDimens.profileFriendshipButtonHeight,
                backgroundColor: AppColors.friendPrimary,
                shadowColor: AppColors.ink,
                onPressed: _isFriendshipBusy
                    ? null
                    : () => _handleAcceptFriendRequest(requestId),
              ),
            ),
            const SizedBox(width: AppDimens.space10),
            AppIconButton(
              key: const Key('public_profile_decline_friend_button'),
              icon: AppIcons.close,
              semanticLabel: AppStrings.friendsDeclineSemantic,
              size: AppDimens.profileFriendshipButtonHeight,
              borderColor: AppColors.ink,
              borderWidth: AppDimens.borderThick,
              boxShadow: AppDimens.shadowSecondaryButton,
              onTap: _isFriendshipBusy
                  ? null
                  : () => _handleDeclineFriendRequest(requestId),
            ),
          ],
        );

      case FriendshipStatus.friends:
        return Semantics(
          label: AppStrings.profileFriendsBadgeLabel,
          child: Container(
            key: const Key('public_profile_friends_badge'),
            height: AppDimens.profileFriendshipButtonHeight,
            decoration: BoxDecoration(
              color: AppColors.mint,
              borderRadius: AppDimens.borderRadiusButton,
              border: Border.all(
                color: AppColors.friendInk,
                width: AppDimens.borderThick,
              ),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AppIcon(
                  AppIcons.check,
                  size: 20,
                  color: AppColors.friendInk,
                ),
                SizedBox(width: AppDimens.space8),
                Text(
                  AppStrings.profileFriendsBadgeLabel,
                  style: TextStyle(
                    fontFamily: AppTextStyles.fontFredoka,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.friendInk,
                  ),
                ),
              ],
            ),
          ),
        );
    }
  }

  Widget _buildTopBar(
    BuildContext context, {
    bool canRemoveFriend = false,
    String? nickname,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimens.screenPaddingHorizontal,
        vertical: AppDimens.space12,
      ),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: AppStrings.back,
            child: AppIconButton(
              icon: AppIcons.back,
              semanticLabel: AppStrings.back,
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
          const Expanded(
            child: Text(
              AppStrings.publicProfileTitle,
              style: AppTextStyles.screenTitle,
              textAlign: TextAlign.center,
            ),
          ),
          if (!_isBotProfile)
            Semantics(
              button: true,
              label: AppStrings.more,
              child: AppIconButton(
                key: const Key('public_profile_more_button'),
                icon: AppIcons.more,
                semanticLabel: AppStrings.more,
                onTap: () => _showMoreMenu(
                  context,
                  canRemoveFriend: canRemoveFriend,
                  nickname: nickname,
                ),
              ),
            )
          else
            const SizedBox(width: 44, height: 44),
        ],
      ),
    );
  }

  void _showMoreMenu(
    BuildContext context, {
    bool canRemoveFriend = false,
    String? nickname,
  }) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppDimens.screenPaddingHorizontal,
              vertical: AppDimens.space16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (canRemoveFriend)
                  ListTile(
                    key: const Key('public_profile_remove_friend_action'),
                    leading: const Icon(
                      Icons.person_remove_outlined,
                      color: AppColors.dangerText,
                    ),
                    title: Text(
                      AppStrings.profileRemoveFriendAction,
                      style: AppTextStyles.bodyText.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.dangerText,
                      ),
                    ),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      _handleRemoveFriend(nickname ?? '');
                    },
                  ),
                ListTile(
                  key: const Key('public_profile_report_action'),
                  leading: const Icon(
                    Icons.flag_outlined,
                    color: AppColors.dangerText,
                  ),
                  title: Text(
                    AppStrings.reportUserAction,
                    style: AppTextStyles.bodyText.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.dangerText,
                    ),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _showReportReasonDialog(context);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showReportReasonDialog(BuildContext context) {
    const reasons = [
      ('inappropriate_nickname', AppStrings.reportReasonInappropriateNickname),
      ('cheating', AppStrings.reportReasonCheating),
      ('profile_photo', AppStrings.reportReasonProfilePhoto),
      ('other', AppStrings.reportReasonOther),
    ];

    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          key: const Key('public_profile_report_dialog'),
          backgroundColor: AppColors.card,
          shape: RoundedRectangleBorder(
            borderRadius: AppDimens.borderRadiusDialog,
            side: const BorderSide(
              color: AppColors.ink,
              width: AppDimens.borderThick,
            ),
          ),
          title: const Text(
            AppStrings.reportDialogTitle,
            style: AppTextStyles.cardTitle,
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (code, label) in reasons)
                ListTile(
                  key: Key('report_reason_$code'),
                  title: Text(
                    label,
                    style: AppTextStyles.bodyText.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onTap: () {
                    Navigator.of(dialogContext).pop();
                    if (code == 'other') {
                      _showOtherReportDetailsDialog(context);
                    } else {
                      _submitReport(context, code);
                    }
                  },
                ),
            ],
          ),
          actions: [
            SecondaryButton(
              text: AppStrings.cancel,
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
          ],
        );
      },
    );
  }

  void _showOtherReportDetailsDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => _ReportOtherDetailsDialog(
        onSubmit: (details) => _submitReport(context, 'other', details: details),
      ),
    );
  }

  Future<bool> _submitReport(
    BuildContext context,
    String reason, {
    String? details,
  }) async {
    if (!ensureNetworkConnected(context, ref)) return false;
    String message;
    var succeeded = false;
    try {
      await ref
          .read(publicProfileServiceProvider)
          .reportUser(widget.uid, reason, details: details);
      message = AppStrings.reportSuccess;
      succeeded = true;
    } on PublicProfileException catch (e) {
      message = e.message;
    } catch (_) {
      message = AppStrings.networkError;
    }
    if (!context.mounted) return succeeded;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(
            fontFamily: AppTextStyles.fontNunito,
            fontWeight: FontWeight.w700,
          ),
        ),
        backgroundColor: AppColors.ink,
      ),
    );
    return succeeded;
  }

  @override
  Widget build(BuildContext context) {
    final isMe = ref.watch(isCurrentUserProvider(widget.uid));
    if (isMe) {
      return const SizedBox.shrink();
    }

    final profileAsync = ref.watch(publicProfileProvider(widget.uid));
    final matchRequests = ref.watch(matchRequestsProvider);

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: profileAsync.when(
          loading: () => Column(
            children: [
              _buildTopBar(context),
              const Expanded(
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                ),
              ),
            ],
          ),
          error: (err, _) {
            final isDeletedOrNotFound = err is PublicProfileException &&
                (err.isNotFound || err.isDeleted);

            if (isDeletedOrNotFound) {
              return Column(
                children: [
                  _buildTopBar(context),
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppDimens.space24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Opacity(
                              opacity: 0.35,
                              child: PlayerAvatar.unknown(
                                size: 88,
                                borderWidth: AppDimens.borderThick,
                              ),
                            ),
                            const SizedBox(height: AppDimens.space20),
                            const Text(
                              AppStrings.profileDeletedTitle,
                              style: AppTextStyles.cardTitle,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: AppDimens.space8),
                            Text(
                              AppStrings.profileDeletedMessage,
                              style: AppTextStyles.bodyText.copyWith(
                                color: AppColors.muted,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: AppDimens.space24),
                            SecondaryButton(
                              text: AppStrings.backAction,
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }

            final errorMessage = err is PublicProfileException
                ? err.message
                : AppStrings.profileConnectionError;

            return Column(
              children: [
                _buildTopBar(context),
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppDimens.space24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            errorMessage,
                            style:
                                AppTextStyles.cardTitle.copyWith(fontSize: 18),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: AppDimens.space16),
                          SecondaryButton(
                            text: AppStrings.retry,
                            onPressed: () => ref.invalidate(
                              publicProfileProvider(widget.uid),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
          data: (profile) {
            final nickname = DisplayNameResolver.resolve(
              nickname: profile.nickname,
              uid: profile.uid,
              isGuest: profile.isGuest,
            );

            final isBlocked = _localBlockedState ?? profile.isBlocked;
            final isSelf = ref.watch(isCurrentUserProvider(widget.uid));
            final isFriendFromStore = ref.watch(isFriendProvider(widget.uid));
            final friendsState = ref.watch(friendsProvider);
            final friendship = _resolveFriendship(
              profile,
              isBlocked: isBlocked,
              isSelf: isSelf,
              isFriendFromStore: isFriendFromStore,
              friendsState: friendsState,
            );

            return SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: AppDimens.space24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildTopBar(
                    context,
                    canRemoveFriend:
                        friendship.status == FriendshipStatus.friends,
                    nickname: nickname,
                  ),
                  const SizedBox(height: AppDimens.space24),

                  // Büyük Avatar (Rakip/Diğer oyuncu için PlayerAvatar.opponent)
                  Center(
                    child: PlayerAvatar.opponent(
                      name: nickname,
                      frame: profile.equippedFrame,
                      avatarId: profile.avatarId,
                      photoUrl: profile.photoUrl,
                      size: 88,
                      borderWidth: AppDimens.borderThick,
                      includeFramePadding: true,
                    ),
                  ),
                  const SizedBox(height: AppDimens.space16),

                  // Takma Ad Metni
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppDimens.screenPaddingHorizontal,
                    ),
                    child: Center(
                      child: Text(
                        nickname,
                        style: const TextStyle(
                          fontFamily: AppTextStyles.fontFredoka,
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),

                  const SizedBox(height: AppDimens.space24),

                  // 3 İstatistik Kartı: Oynanan Maç, Galibiyet, Kazanma
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppDimens.screenPaddingHorizontal,
                    ),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: StatCard(
                              label: AppStrings.statsPlayed,
                              value: profile.stats.played.toString(),
                            ),
                          ),
                          const SizedBox(width: AppDimens.space8),
                          Expanded(
                            child: StatCard(
                              label: AppStrings.statsWon,
                              value: profile.stats.won.toString(),
                            ),
                          ),
                          const SizedBox(width: AppDimens.space8),
                          Expanded(
                            child: StatCard(
                              label: AppStrings.statsWinRate,
                              value: profile.stats.winRateDisplay,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  if (AchievementUiManifest.sortByPrestige(profile.achievements)
                      .isNotEmpty) ...[
                    const SizedBox(height: AppDimens.space10),
                    AchievementBadgesRow(
                      achievements: profile.achievements,
                    ),
                    const SizedBox(height: AppDimens.space14),
                  ] else ...[
                    const SizedBox(height: AppDimens.space24),
                  ],

                  // Aksiyon Alanı
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppDimens.screenPaddingHorizontal,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (isBlocked) ...[
                          // Engellendi Uyarı Kartı
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppDimens.space16,
                              vertical: AppDimens.space12,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.dangerSurface,
                              borderRadius: AppDimens.borderRadiusListCard,
                              border: Border.all(
                                color: AppColors.dangerSoft,
                                width: AppDimens.borderThin,
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.block_rounded,
                                  size: 20,
                                  color: AppColors.dangerText,
                                ),
                                const SizedBox(width: AppDimens.space10),
                                Expanded(
                                  child: Text(
                                    AppStrings.profileBlockedBanner,
                                    style: AppTextStyles.bodyText.copyWith(
                                      color: AppColors.dangerText,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppDimens.space16),

                          // Engeli Kaldır Butonu
                          Semantics(
                            button: true,
                            label: AppStrings.unblockAction,
                            child: SecondaryButton(
                              text: AppStrings.unblockAction,
                              onPressed: _isBusy
                                  ? null
                                  : () => _handleUnblock(context),
                            ),
                          ),
                        ] else ...[
                          // Arkadaşlık Aksiyonu (istatistiklerin altında, maç isteği/Engelle üstünde)
                          if (friendship.status !=
                              FriendshipStatus.unavailable) ...[
                            _buildFriendshipAction(
                              status: friendship.status,
                              requestId: friendship.requestId,
                              nickname: nickname,
                            ),
                            const SizedBox(height: AppDimens.space12),
                          ],

                          // Maç İsteği Alanı
                          if (_isBotProfile) ...[
                            if (_botRequestController?.state
                                is MatchEndRematchPendingSent) ...[
                              const PrimaryButton(
                                text: AppStrings.matchRequestWaitingAction,
                                onPressed: null,
                              ),
                              const SizedBox(height: AppDimens.space8),
                              SecondaryButton.danger(
                                text: AppStrings.matchRequestCancel,
                                onPressed: _cancelBotMatchRequest,
                              ),
                            ] else ...[
                              PrimaryButton(
                                text: AppStrings.matchRequestSendAction,
                                onPressed: _isBusy ? null : _startBotMatchRequest,
                              ),
                            ],
                          ] else if (matchRequests.outgoing != null &&
                              matchRequests.outgoing!.toUid == widget.uid) ...[
                            // Bu kullanıcıya bekleyen bir istek var
                            const PrimaryButton(
                              text: AppStrings.matchRequestWaitingAction,
                              onPressed: null,
                            ),
                            const SizedBox(height: AppDimens.space8),
                            SecondaryButton.danger(
                              text: AppStrings.matchRequestCancel,
                              onPressed: () {
                                ref
                                    .read(matchRequestsProvider.notifier)
                                    .cancel(matchRequests.outgoing!.id);
                              },
                            ),
                          ] else ...[
                            // Bekleyen istek yok veya başka birine istek var
                            PrimaryButton(
                              text: AppStrings.matchRequestSendAction,
                              onPressed: _isBusy
                                  ? null
                                  : () async {
                                      if (matchRequests.outgoing != null) {
                                        _showSnackBar(
                                          AppStrings
                                              .matchRequestAlreadyPendingToast,
                                        );
                                        return;
                                      }
                                      if (!ensureNetworkConnected(
                                          context, ref)) {
                                        return;
                                      }
                                      if (matchRequests.connectionState !=
                                          UserInboxConnectionState.connected) {
                                        ref
                                            .read(matchRequestToastProvider
                                                .notifier)
                                            .showToast(
                                              AppStrings
                                                  .matchRequestConnectingToast,
                                            );
                                        return;
                                      }
                                      await ref
                                          .read(matchRequestsProvider.notifier)
                                          .sendProfileRequest(
                                            toUid: widget.uid,
                                          );
                                    },
                            ),
                          ],
                          const SizedBox(height: AppDimens.space12),

                          // Engelle Butonu
                          Semantics(
                            button: true,
                            label: AppStrings.blockAction,
                            child: SecondaryButton(
                              text: AppStrings.blockAction,
                              onPressed: _isBusy
                                  ? null
                                  : () => _handleBlock(context, nickname),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

const int kReportDetailsMinLength = 3;
const int kReportDetailsMaxLength = 300;

/// Sunucu (`Array.from(text).length`) ile birebir uyumlu Unicode code point
/// (`runes.length`) uzunluk sınırlayıcı.
class UnicodeCodePointLengthLimitingFormatter extends TextInputFormatter {
  final int maxCodePoints;

  const UnicodeCodePointLengthLimitingFormatter(this.maxCodePoints);

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.runes.length <= maxCodePoints) {
      return newValue;
    }
    final truncated = String.fromCharCodes(
      newValue.text.runes.take(maxCodePoints),
    );
    int safeOffset(int offset) {
      final clamped = offset.clamp(0, truncated.length);
      if (clamped > 0 && clamped < truncated.length) {
        final unit = truncated.codeUnitAt(clamped);
        if (unit >= 0xDC00 && unit <= 0xDFFF) {
          return clamped - 1;
        }
      }
      return clamped;
    }

    return TextEditingValue(
      text: truncated,
      selection: TextSelection(
        baseOffset: safeOffset(newValue.selection.baseOffset),
        extentOffset: safeOffset(newValue.selection.extentOffset),
      ),
      composing: TextRange.empty,
    );
  }
}

class _ReportOtherDetailsDialog extends StatefulWidget {
  final Future<bool> Function(String details) onSubmit;

  const _ReportOtherDetailsDialog({required this.onSubmit});

  @override
  State<_ReportOtherDetailsDialog> createState() =>
      _ReportOtherDetailsDialogState();
}

class _ReportOtherDetailsDialogState extends State<_ReportOtherDetailsDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (_isSubmitting) return;
    final trimmed = _controller.text.trim();
    final trimmedCodePoints = trimmed.runes.length;
    if (trimmedCodePoints < kReportDetailsMinLength ||
        trimmedCodePoints > kReportDetailsMaxLength) {
      return;
    }

    setState(() => _isSubmitting = true);
    final succeeded = await widget.onSubmit(trimmed);
    if (!mounted) return;
    if (succeeded) {
      Navigator.of(context).pop();
    } else {
      setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rawCodePoints = _controller.text.runes.length;
    final trimmedCodePoints = _controller.text.trim().runes.length;
    final canSubmit = !_isSubmitting &&
        trimmedCodePoints >= kReportDetailsMinLength &&
        trimmedCodePoints <= kReportDetailsMaxLength;

    final inputBorder = OutlineInputBorder(
      borderRadius: AppDimens.borderRadiusInput,
      borderSide: const BorderSide(
        color: AppColors.ink,
        width: AppDimens.borderThin,
      ),
    );

    return PopScope(
      canPop: !_isSubmitting,
      child: AlertDialog(
        key: const Key('public_profile_report_other_dialog'),
        backgroundColor: AppColors.card,
        insetPadding: const EdgeInsets.symmetric(
          horizontal: AppDimens.space16,
          vertical: AppDimens.space16,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: AppDimens.borderRadiusDialog,
          side: const BorderSide(
            color: AppColors.ink,
            width: AppDimens.borderThick,
          ),
        ),
        title: const Text(
          AppStrings.reportOtherDialogTitle,
          style: AppTextStyles.cardTitle,
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('report_other_details_field'),
                controller: _controller,
                autofocus: true,
                enabled: !_isSubmitting,
                minLines: 3,
                maxLines: 5,
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.newline,
                inputFormatters: const [
                  UnicodeCodePointLengthLimitingFormatter(
                    kReportDetailsMaxLength,
                  ),
                ],
                style: AppTextStyles.bodyText,
                decoration: InputDecoration(
                  hintText: AppStrings.reportOtherDetailsHint,
                  hintStyle: AppTextStyles.secondaryText,
                  filled: true,
                  fillColor: AppColors.surface,
                  contentPadding: const EdgeInsets.all(AppDimens.space12),
                  border: inputBorder,
                  enabledBorder: inputBorder,
                  focusedBorder: OutlineInputBorder(
                    borderRadius: AppDimens.borderRadiusInput,
                    borderSide: const BorderSide(
                      color: AppColors.primary,
                      width: AppDimens.borderThick,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppDimens.space8),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  AppStrings.reportOtherCounter(
                    rawCodePoints,
                    kReportDetailsMaxLength,
                  ),
                  key: const Key('report_other_details_counter'),
                  style: AppTextStyles.secondaryText,
                ),
              ),
            ],
          ),
        ),
        actions: [
          Row(
            children: [
              Expanded(
                child: SecondaryButton(
                  key: const Key('report_other_cancel_button'),
                  text: AppStrings.cancel,
                  onPressed: _isSubmitting
                      ? null
                      : () => Navigator.of(context).pop(),
                ),
              ),
              const SizedBox(width: AppDimens.space10),
              Expanded(
                child: PrimaryButton(
                  key: const Key('report_other_submit_button'),
                  text: AppStrings.send,
                  height: AppDimens.secondaryButtonHeight,
                  onPressed: canSubmit ? _handleSubmit : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
