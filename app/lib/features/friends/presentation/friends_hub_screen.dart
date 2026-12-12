import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/icons/app_icons.dart';
import '../../../core/network/network_guard.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_pressable.dart';
import '../../../core/widgets/player_avatar.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/secondary_button.dart';
import '../../auth/application/auth_notifier.dart';
import '../../auth/domain/auth_link_result.dart';
import '../../friend_match/presentation/friend_host_screen.dart';
import '../../friend_match/presentation/friend_join_screen.dart';
import '../../profile/presentation/public_profile_screen.dart';
import '../application/friends_notifier.dart';
import '../domain/friends_models.dart';
import 'add_friend_screen.dart';

/// "Arkadaşınla Oyna" ana ekranı:
/// - Oda Kur ve satır içi Koda Katıl kartları (misafirlerde de çalışır)
/// - Gelen arkadaşlık istekleri (Kabul / Reddet)
/// - Arkadaş listesi (profil açma / odaya davet et)
/// - Misafir hesaplar için Google ile giriş yönlendirmesi
class FriendsHubScreen extends ConsumerStatefulWidget {
  static const String createRoomAsset = 'assets/icons/friend_create_room.svg';
  static const String joinRoomAsset = 'assets/icons/friend_join_code.svg';

  const FriendsHubScreen({super.key});

  @override
  ConsumerState<FriendsHubScreen> createState() => _FriendsHubScreenState();
}

class _FriendsHubScreenState extends ConsumerState<FriendsHubScreen> {
  final TextEditingController _joinCodeController = TextEditingController();
  final Set<String> _busyRequestIds = <String>{};
  bool _isLinkingGoogle = false;

  @override
  void initState() {
    super.initState();
    _joinCodeController.addListener(() {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(friendsProvider.notifier).loadFriends();
      }
    });
  }

  @override
  void dispose() {
    _joinCodeController.dispose();
    super.dispose();
  }

  String get _cleanedJoinCode => _joinCodeController.text
      .trim()
      .toUpperCase()
      .replaceAll(RegExp(r'[^2-9B-DF-HJ-NP-TV-Z]'), '');

  bool get _canJoinWithCode => _cleanedJoinCode.length == 6;

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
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

  void _openCreateRoom() {
    if (!ensureNetworkConnected(context, ref)) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const FriendHostScreen(),
      ),
    );
  }

  void _submitJoinCode() {
    final code = _cleanedJoinCode;
    if (code.length != 6) return;
    if (!ensureNetworkConnected(context, ref)) return;

    FocusScope.of(context).unfocus();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FriendJoinScreen(
          initialCode: code,
          autoSubmit: true,
        ),
      ),
    );
  }

  void _openInviteRoom(String friendUid) {
    if (!ensureNetworkConnected(context, ref)) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FriendHostScreen(autoInviteUid: friendUid),
      ),
    );
  }

  void _openAddFriendOrLinkGoogle(bool isGuest) {
    if (isGuest) {
      _handleLinkGoogle();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const AddFriendScreen(),
      ),
    );
  }

  Future<void> _handleLinkGoogle() async {
    if (_isLinkingGoogle) return;
    if (!ensureNetworkConnected(context, ref)) return;

    setState(() => _isLinkingGoogle = true);
    final result = await ref.read(authNotifierProvider.notifier).linkGoogle();
    if (!mounted) return;
    setState(() => _isLinkingGoogle = false);

    if (result is AuthLinkSuccess) {
      await ref.read(friendsProvider.notifier).loadFriends(force: true);
      return;
    }
    if (result is AuthLinkCanceled) {
      return;
    }
    if (result is AuthLinkConflict) {
      _showConflictDialog(result.credential);
      return;
    }
    if (result is AuthLinkError) {
      _showSnackBar(
        result.isNetworkError ? AppStrings.networkError : result.message,
      );
    }
  }

  void _showConflictDialog(AuthCredential credential) {
    showDialog<void>(
      context: context,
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
            AppStrings.linkConflictDialogTitle,
            style: AppTextStyles.cardTitle,
          ),
          content: const Text(
            AppStrings.linkConflictDialogMessage,
            style: AppTextStyles.bodyText,
          ),
          actions: [
            PrimaryButton(
              text: AppStrings.continueAction,
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                try {
                  await ref
                      .read(authNotifierProvider.notifier)
                      .resolveConflict(credential);
                  if (mounted) {
                    await ref
                        .read(friendsProvider.notifier)
                        .loadFriends(force: true);
                  }
                } catch (_) {
                  if (mounted) {
                    _showSnackBar(AppStrings.authGenericError);
                  }
                }
              },
            ),
            const SizedBox(height: AppDimens.space8),
            SecondaryButton(
              text: AppStrings.cancel,
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
          ],
        );
      },
    );
  }

  Future<void> _handleAccept(String requestId) async {
    if (_busyRequestIds.contains(requestId)) return;
    if (!ensureNetworkConnected(context, ref)) return;

    setState(() => _busyRequestIds.add(requestId));
    final result = await ref
        .read(friendsProvider.notifier)
        .acceptRequest(requestId);
    if (!mounted) return;
    setState(() => _busyRequestIds.remove(requestId));

    if (result is FriendsError<Friend>) {
      _showSnackBar(result.failure.message);
    }
  }

  Future<void> _handleDecline(String requestId) async {
    if (_busyRequestIds.contains(requestId)) return;
    if (!ensureNetworkConnected(context, ref)) return;

    setState(() => _busyRequestIds.add(requestId));
    final result = await ref
        .read(friendsProvider.notifier)
        .declineRequest(requestId);
    if (!mounted) return;
    setState(() => _busyRequestIds.remove(requestId));

    if (result is FriendsError<void>) {
      _showSnackBar(result.failure.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final friendsState = ref.watch(friendsProvider);
    final isGuest = friendsState.status == FriendsStatus.unavailableGuest;

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(context, isGuest: isGuest),
            Expanded(
              child: RefreshIndicator(
                color: AppColors.friendPrimary,
                onRefresh: () =>
                    ref.read(friendsProvider.notifier).loadFriends(force: true),
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    AppDimens.screenPaddingHorizontal,
                    AppDimens.space8,
                    AppDimens.screenPaddingHorizontal,
                    MediaQuery.of(context).padding.bottom + AppDimens.space24,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildCreateRoomCard(),
                      const SizedBox(height: AppDimens.space12),
                      _buildJoinRoomCard(),
                      const SizedBox(height: AppDimens.space20),
                      _buildFriendsBody(friendsState),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context, {required bool isGuest}) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimens.screenPaddingHorizontal,
        vertical: AppDimens.space12,
      ),
      child: Row(
        children: [
          AppIconButton(
            key: const ValueKey('friends_hub_back_button'),
            icon: AppIcons.back,
            size: AppDimens.friendsTopBarButtonSize,
            borderColor: AppColors.friendInk,
            iconColor: AppColors.friendInk,
            semanticLabel: AppStrings.back,
            onTap: () => Navigator.of(context).pop(),
          ),
          const Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: AppDimens.space8),
              child: Text(
                AppStrings.playWithFriend,
                style: AppTextStyles.screenTitle,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          AppIconButton(
            key: const ValueKey('friends_hub_add_button'),
            icon: AppIcons.personAdd,
            size: AppDimens.friendsTopBarButtonSize,
            backgroundColor: AppColors.friendBlue,
            borderColor: AppColors.friendInk,
            iconColor: AppColors.card,
            boxShadow: const [
              BoxShadow(
                color: AppColors.actionBlueShadow,
                offset: Offset(0, 3),
                blurRadius: 0,
              ),
            ],
            semanticLabel: AppStrings.friendsAddButtonSemantic,
            onTap: () => _openAddFriendOrLinkGoogle(isGuest),
          ),
        ],
      ),
    );
  }

  Widget _buildCreateRoomCard() {
    return Semantics(
      button: true,
      label: '${AppStrings.createRoom}, ${AppStrings.friendsCreateRoomDescription}',
      child: AppPressable(
        key: const ValueKey('friends_hub_create_room_card'),
        pressOffset: 3.0,
        onTap: _openCreateRoom,
        builder: (context, isPressed) {
          return Container(
            constraints: const BoxConstraints(
              minHeight: AppDimens.friendsActionCardMinHeight,
            ),
            padding: const EdgeInsets.all(AppDimens.space16),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: AppDimens.borderRadiusCardLarge,
              border: Border.all(
                color: AppColors.friendInk,
                width: AppDimens.borderThick,
              ),
              boxShadow: isPressed
                  ? const []
                  : const [
                      BoxShadow(
                        color: AppColors.friendInk,
                        offset: Offset(0, 4),
                        blurRadius: 0,
                      ),
                    ],
            ),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: SvgPicture.asset(
                    FriendsHubScreen.createRoomAsset,
                    width: AppDimens.friendsActionIconSize,
                    height: AppDimens.friendsActionIconSize,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(width: AppDimens.space14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        AppStrings.createRoom,
                        style: TextStyle(
                          fontFamily: AppTextStyles.fontFredoka,
                          fontSize: 23,
                          fontWeight: FontWeight.w700,
                          color: AppColors.friendInk,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: AppDimens.space4),
                      Text(
                        AppStrings.friendsCreateRoomDescription,
                        style: AppTextStyles.bodyText.copyWith(
                          fontSize: 14,
                          color: AppColors.friendSubtitle,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppDimens.space8),
                const ExcludeSemantics(
                  child: AppIcon(
                    AppIcons.arrowList,
                    color: AppColors.friendInk,
                    size: 24,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildJoinRoomCard() {
    return Container(
      key: const ValueKey('friends_hub_join_room_card'),
      padding: const EdgeInsets.all(AppDimens.space16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: AppDimens.borderRadiusCardLarge,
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ExcludeSemantics(
                child: SvgPicture.asset(
                  FriendsHubScreen.joinRoomAsset,
                  width: AppDimens.friendsActionIconSize,
                  height: AppDimens.friendsActionIconSize,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(width: AppDimens.space14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      AppStrings.joinRoom,
                      style: TextStyle(
                        fontFamily: AppTextStyles.fontFredoka,
                        fontSize: 23,
                        fontWeight: FontWeight.w700,
                        color: AppColors.friendInk,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: AppDimens.space4),
                    Text(
                      AppStrings.friendsJoinRoomDescription,
                      style: AppTextStyles.bodyText.copyWith(
                        fontSize: 14,
                        color: AppColors.friendSubtitle,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimens.space12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: AppDimens.friendsInlineCodeHeight,
                  child: TextField(
                    key: const ValueKey('friends_hub_join_code_input'),
                    controller: _joinCodeController,
                    textCapitalization: TextCapitalization.characters,
                    autocorrect: false,
                    enableSuggestions: false,
                    maxLength: 6,
                    inputFormatters: [
                      _RoomCodeInputFormatter(),
                    ],
                    style: const TextStyle(
                      fontFamily: AppTextStyles.fontFredoka,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 3.0,
                      color: AppColors.friendInk,
                    ),
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: AppStrings.friendsCodeInputHint,
                      hintStyle: AppTextStyles.bodyText.copyWith(
                        fontSize: 15,
                        letterSpacing: 1.5,
                        color: AppColors.friendSubtitle.withValues(alpha: 0.6),
                      ),
                      filled: true,
                      fillColor: AppColors.surface,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppDimens.space12,
                        vertical: AppDimens.space10,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: AppDimens.borderRadiusInput,
                        borderSide: const BorderSide(
                          color: AppColors.friendInk,
                          width: AppDimens.borderThin,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: AppDimens.borderRadiusInput,
                        borderSide: const BorderSide(
                          color: AppColors.friendPrimary,
                          width: AppDimens.borderThick,
                        ),
                      ),
                    ),
                    onSubmitted: (_) {
                      if (_canJoinWithCode) _submitJoinCode();
                    },
                  ),
                ),
              ),
              const SizedBox(width: AppDimens.space10),
              PrimaryButton(
                key: const ValueKey('friends_hub_join_button'),
                text: AppStrings.friendsJoinAction,
                width: AppDimens.friendsJoinButtonWidth,
                height: AppDimens.friendsInlineCodeHeight,
                fontSize: 18,
                backgroundColor: AppColors.friendBlue,
                shadowColor: AppColors.actionBlueShadow,
                onPressed: _canJoinWithCode ? _submitJoinCode : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFriendsBody(FriendsState friendsState) {
    switch (friendsState.status) {
      case FriendsStatus.unavailableGuest:
        return _buildGuestCard();
      case FriendsStatus.loading:
        return _buildLoadingCard();
      case FriendsStatus.error:
        return _buildErrorCard(friendsState.lastError);
      case FriendsStatus.ready:
        final incoming = friendsState.snapshot.incoming;
        final friends = friendsState.snapshot.friends;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (incoming.isNotEmpty) ...[
              _buildIncomingSection(incoming),
              const SizedBox(height: AppDimens.space20),
            ],
            _buildFriendsSection(friends),
          ],
        );
    }
  }

  Widget _buildGuestCard() {
    return Container(
      key: const ValueKey('friends_hub_guest_card'),
      padding: const EdgeInsets.all(AppDimens.space20),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: AppDimens.borderRadiusCardLarge,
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            AppStrings.friendsGuestCardMessage,
            style: AppTextStyles.cardTitle.copyWith(
              fontSize: 17,
              color: AppColors.friendInk,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppDimens.space14),
          PrimaryButton(
            key: const ValueKey('friends_hub_guest_google_button'),
            text: AppStrings.linkGoogle,
            height: AppDimens.friendsInlineCodeHeight,
            fontSize: 18,
            backgroundColor: AppColors.friendPrimary,
            shadowColor: AppColors.friendInk,
            onPressed: _isLinkingGoogle ? null : _handleLinkGoogle,
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingCard() {
    return Container(
      key: const ValueKey('friends_hub_loading_card'),
      padding: const EdgeInsets.all(AppDimens.space24),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: AppDimens.borderRadiusCardLarge,
        border: Border.all(
          color: AppColors.friendInk,
          width: AppDimens.borderThick,
        ),
      ),
      child: const Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(
            strokeWidth: 3,
            color: AppColors.friendPrimary,
          ),
        ),
      ),
    );
  }

  Widget _buildErrorCard(FriendsFailure? error) {
    return Container(
      key: const ValueKey('friends_hub_error_card'),
      padding: const EdgeInsets.all(AppDimens.space20),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: AppDimens.borderRadiusCardLarge,
        border: Border.all(
          color: AppColors.friendInk,
          width: AppDimens.borderThick,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            error?.message ?? AppStrings.friendsGenericError,
            style: AppTextStyles.bodyText.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.friendInk,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppDimens.space12),
          SecondaryButton(
            key: const ValueKey('friends_hub_retry_button'),
            text: AppStrings.retry,
            height: AppDimens.friendsInlineCodeHeight,
            onPressed: () =>
                ref.read(friendsProvider.notifier).loadFriends(force: true),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, int count, {bool isAmber = false}) {
    return Row(
      children: [
        Flexible(
          child: Text(
            title,
            style: AppTextStyles.cardTitle.copyWith(
              fontSize: 19,
              color: AppColors.friendInk,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: AppDimens.space8),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimens.space10,
            vertical: AppDimens.space4,
          ),
          decoration: BoxDecoration(
            color: isAmber ? AppColors.friendAmberBadge : AppColors.mint,
            borderRadius: AppDimens.borderRadiusFull,
            border: Border.all(
              color: AppColors.friendInk,
              width: AppDimens.borderThin,
            ),
          ),
          child: Text(
            '$count',
            style: const TextStyle(
              fontFamily: AppTextStyles.fontFredoka,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.friendInk,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildIncomingSection(List<FriendRequestIn> incoming) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSectionHeader(
          AppStrings.friendsRequestsSectionTitle,
          incoming.length,
          isAmber: true,
        ),
        const SizedBox(height: AppDimens.space10),
        Container(
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: AppDimens.borderRadiusCardLarge,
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
          child: ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: incoming.length,
            separatorBuilder: (_, _) => Divider(
              height: 1,
              thickness: 1,
              color: AppColors.friendInk.withValues(alpha: 0.12),
            ),
            itemBuilder: (context, index) {
              final req = incoming[index];
              final isBusy = _busyRequestIds.contains(req.id);
              return ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AppDimens.friendsRowMinHeight,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDimens.space12,
                    vertical: AppDimens.space10,
                  ),
                  child: Row(
                    children: [
                      PlayerAvatar.opponent(
                        name: req.nickname,
                        avatarId: req.avatarId,
                        photoUrl: req.photoUrl,
                        frame: req.frame,
                        size: AppDimens.friendsRowAvatarSize,
                        includeFramePadding: true,
                      ),
                      const SizedBox(width: AppDimens.space10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              req.nickname,
                              style: AppTextStyles.cardTitle.copyWith(
                                fontSize: 16,
                                color: AppColors.friendInk,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              AppStrings.friendsAddedYouSubtitle,
                              style: AppTextStyles.bodyText.copyWith(
                                fontSize: 13,
                                color: AppColors.friendSubtitle,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppDimens.space8),
                      PrimaryButton(
                        key: ValueKey('friends_hub_accept_${req.id}'),
                        text: AppStrings.friendsAcceptAction,
                        width: AppDimens.friendsAcceptButtonWidth,
                        height: AppDimens.friendsSmallButtonHeight,
                        fontSize: 15,
                        backgroundColor: AppColors.friendPrimary,
                        shadowColor: AppColors.friendInk,
                        onPressed:
                            isBusy ? null : () => _handleAccept(req.id),
                      ),
                      const SizedBox(width: AppDimens.space6),
                      Opacity(
                        opacity: isBusy ? 0.55 : 1.0,
                        child: AppIconButton(
                          key: ValueKey('friends_hub_decline_${req.id}'),
                          icon: AppIcons.close,
                          size: AppDimens.friendsDeclineButtonSize,
                          borderColor: AppColors.friendInk,
                          iconColor: AppColors.friendInk,
                          semanticLabel: AppStrings.friendsDeclineSemantic,
                          onTap:
                              isBusy ? null : () => _handleDecline(req.id),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFriendsSection(List<Friend> friends) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSectionHeader(AppStrings.friendsListSectionTitle, friends.length),
        const SizedBox(height: AppDimens.space10),
        if (friends.isEmpty)
          Container(
            key: const ValueKey('friends_hub_empty_card'),
            padding: const EdgeInsets.all(AppDimens.space20),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: AppDimens.borderRadiusCardLarge,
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
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  AppStrings.friendsEmptyMessage,
                  style: AppTextStyles.bodyText.copyWith(
                    color: AppColors.friendSubtitle,
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppDimens.space14),
                PrimaryButton(
                  key: const ValueKey('friends_hub_empty_add_button'),
                  text: AppStrings.friendsAddFriendTitle,
                  height: AppDimens.friendsInlineCodeHeight,
                  fontSize: 18,
                  backgroundColor: AppColors.friendPrimary,
                  shadowColor: AppColors.friendInk,
                  onPressed: () => _openAddFriendOrLinkGoogle(false),
                ),
              ],
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: AppDimens.borderRadiusCardLarge,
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
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: friends.length,
              separatorBuilder: (_, _) => Divider(
                height: 1,
                thickness: 1,
                color: AppColors.friendInk.withValues(alpha: 0.12),
              ),
              itemBuilder: (context, index) {
                final friend = friends[index];
                return ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: AppDimens.friendsRowMinHeight,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppDimens.space12,
                      vertical: AppDimens.space10,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            key: ValueKey('friends_hub_row_${friend.uid}'),
                            borderRadius: AppDimens.borderRadiusBadge,
                            onTap: () => openPublicProfile(context, friend.uid),
                            child: Row(
                              children: [
                                PlayerAvatar.opponent(
                                  name: friend.nickname,
                                  avatarId: friend.avatarId,
                                  photoUrl: friend.photoUrl,
                                  frame: friend.frame,
                                  size: AppDimens.friendsRowAvatarSize,
                                  includeFramePadding: true,
                                ),
                                const SizedBox(width: AppDimens.space10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        friend.nickname,
                                        style: AppTextStyles.cardTitle.copyWith(
                                          fontSize: 16,
                                          color: AppColors.friendInk,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        AppStrings.friendsWinsCount(friend.wins),
                                        style: AppTextStyles.bodyText.copyWith(
                                          fontSize: 13,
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
                          ),
                        ),
                        const SizedBox(width: AppDimens.space8),
                        PrimaryButton(
                          key: ValueKey('friends_hub_invite_${friend.uid}'),
                          text: AppStrings.friendsInviteAction,
                          width: AppDimens.friendsInviteButtonWidth,
                          height: AppDimens.friendsSmallButtonHeight,
                          fontSize: 15,
                          backgroundColor: AppColors.friendBlue,
                          shadowColor: AppColors.actionBlueShadow,
                          onPressed: () => _openInviteRoom(friend.uid),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _RoomCodeInputFormatter extends TextInputFormatter {
  static final RegExp _allowedChars = RegExp(r'[2-9B-DF-HJ-NP-TV-Z]');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final upper = newValue.text.toUpperCase();
    final filtered =
        upper.split('').where((c) => _allowedChars.hasMatch(c)).join();
    final trimmed = filtered.length > 6 ? filtered.substring(0, 6) : filtered;
    return TextEditingValue(
      text: trimmed,
      selection: TextSelection.collapsed(offset: trimmed.length),
    );
  }
}
