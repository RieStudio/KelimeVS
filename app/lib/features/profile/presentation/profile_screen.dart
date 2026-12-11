import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/audio/feedback_provider.dart';
import '../../../core/audio/feedback_service.dart';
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
import '../../auth/application/auth_notifier.dart';
import '../../auth/domain/auth_link_result.dart';
import '../application/profile_notifier.dart';
import '../application/public_profile_provider.dart';
import '../data/profile_api_client.dart';
import '../domain/nickname_validator.dart';
import 'blocked_users_screen.dart';
import 'widgets/avatar_picker_bottom_sheet.dart';

/// Faz 5.1 & 5.2: Profil Ekranı
///
/// Başlık: "Profil"
/// Avatar: 88 px selfHome avatarı.
/// Takma ad görünümü ve "Adı Değiştir" eylemi.
/// İstatistikler: 3 kart (Oynanan, Doğru, Kazanma Oranı).
/// Google ile bağlama, bağlı hesap kartı ve çıkış yap eylemleri.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    try {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(profileProvider.notifier).syncWithServer();
        }
      });
    } catch (_) {
      // Test ortamında WidgetsBinding başlatılmamış olabilir.
    }
  }

  void _showAvatarPicker(
    BuildContext context,
    String currentAvatarId, {
    required bool isPhotoActive,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AvatarPickerBottomSheet(
        selectedAvatarId: currentAvatarId,
        isPhotoActive: isPhotoActive,
        onSelect: (selectedId) {
          unawaited(_applySelectedAvatar(selectedId, messenger));
        },
      ),
    );
  }

  Future<void> _toggleUseGooglePhoto(
    bool enabled,
    ScaffoldMessengerState? messenger,
  ) async {
    unawaited(ref.read(feedbackServiceProvider).play(GameSoundEvent.toggle));
    final res =
        await ref.read(profileProvider.notifier).setUseGooglePhoto(enabled);
    if (res is PhotoSettingError || res is PhotoSettingGuestUnavailable) {
      final msg = res is PhotoSettingError
          ? res.message
          : AppStrings.photoSettingError;
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            msg,
            style: AppTextStyles.secondaryText.copyWith(color: AppColors.card),
          ),
          backgroundColor: AppColors.ink,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _applySelectedAvatar(
    String selectedId,
    ScaffoldMessengerState? messenger,
  ) async {
    final res = await ref.read(profileProvider.notifier).setAvatar(selectedId);
    if (res is AvatarUpdateInvalid || res is AvatarUpdateNetworkError) {
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            AppStrings.avatarUpdateError,
            style: AppTextStyles.secondaryText.copyWith(color: AppColors.card),
          ),
          backgroundColor: AppColors.ink,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      unawaited(ref.read(feedbackServiceProvider).play(GameSoundEvent.toggle));
    }
  }

  void _showChangeNicknameDialog(BuildContext context, String currentNickname) {
    if (!ensureNetworkConnected(context, ref)) return;
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        return _ChangeNicknameDialog(
          currentNickname: currentNickname,
          onSave: (newNickname) async {
            await ref.read(profileProvider.notifier).setNickname(newNickname);
          },
        );
      },
    );
  }

  Future<void> _handleLinkGoogle(BuildContext context) async {
    if (!ensureNetworkConnected(context, ref)) return;
    final result = await ref.read(authNotifierProvider.notifier).linkGoogle();

    if (!context.mounted) return;

    if (result is AuthLinkCanceled) {
      // Kullanıcı Google penceresini kapatırsa sessizce dön
      return;
    }

    if (result is AuthLinkConflict) {
      // Çakışma diyaloğu göster
      _showConflictDialog(context, ref, result.credential);
      return;
    }

    if (result is AuthLinkError) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.isNetworkError ? AppStrings.networkError : result.message,
            style: const TextStyle(
              fontFamily: AppTextStyles.fontNunito,
              fontWeight: FontWeight.w700,
            ),
          ),
          backgroundColor: AppColors.ink,
        ),
      );
    }
  }

  void _showConflictDialog(
    BuildContext context,
    WidgetRef ref,
    AuthCredential credential,
  ) {
    showDialog<void>(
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
                  if (context.mounted) {
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  }
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          AppStrings.networkError,
                          style: TextStyle(
                            fontFamily: AppTextStyles.fontNunito,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        backgroundColor: AppColors.ink,
                      ),
                    );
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

  final GlobalKey _moreButtonKey = GlobalKey();

  Future<void> _showMoreMenu(BuildContext context) async {
    final renderBox =
        _moreButtonKey.currentContext?.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (renderBox == null || overlay == null) return;

    final authState = ref.read(authNotifierProvider);
    final profile = ref.read(profileProvider);
    final showGooglePhotoOption = !profile.isGuest && profile.hasGooglePhoto;
    final messenger = ScaffoldMessenger.maybeOf(context);

    final position = RelativeRect.fromRect(
      Rect.fromPoints(
        renderBox.localToGlobal(
          Offset(0, renderBox.size.height + 4),
          ancestor: overlay,
        ),
        renderBox.localToGlobal(
          renderBox.size.bottomRight(const Offset(0, 4)),
          ancestor: overlay,
        ),
      ),
      Offset.zero & overlay.size,
    );

    final selected = await showMenu<String>(
      context: context,
      position: position,
      color: AppColors.card,
      elevation: 4,
      shadowColor: AppColors.ink.withValues(alpha: 0.15),
      shape: RoundedRectangleBorder(
        borderRadius: AppDimens.borderRadiusListCard,
        side: const BorderSide(
          color: AppColors.mint,
          width: AppDimens.borderThin,
        ),
      ),
      items: [
        if (showGooglePhotoOption)
          _GooglePhotoMenuEntry(
            key: const Key('profile_menu_google_photo'),
            onToggle: (nextEnabled) => unawaited(
              _toggleUseGooglePhoto(nextEnabled, messenger),
            ),
          ),
        if (showGooglePhotoOption) const _ProfileMenuDivider(),
        PopupMenuItem<String>(
          key: const Key('profile_menu_blocked_users'),
          value: 'blocked_users',
          height: 44,
          child: Semantics(
            label: AppStrings.blockedUsersTitle,
            child: const Text(
              AppStrings.blockedUsersTitle,
              style: TextStyle(
                fontFamily: AppTextStyles.fontNunito,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ),
        ),
        const _ProfileMenuDivider(),
        if (authState.isGoogleLinked)
          PopupMenuItem<String>(
            value: 'sign_out',
            height: 44,
            child: Semantics(
              label: AppStrings.signOut,
              child: Text(
                AppStrings.signOut,
                style: TextStyle(
                  fontFamily: AppTextStyles.fontNunito,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
            ),
          ),
        if (authState.isGoogleLinked) const _ProfileMenuDivider(),
        PopupMenuItem<String>(
          value: 'delete_account',
          height: 44,
          child: Semantics(
            label: AppStrings.deleteAccount,
            child: Text(
              AppStrings.deleteAccount,
              style: TextStyle(
                fontFamily: AppTextStyles.fontNunito,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.dangerText,
              ),
            ),
          ),
        ),
      ],
    );

    if (!context.mounted || selected == null) return;

    if (selected == 'blocked_users') {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => const BlockedUsersScreen(),
        ),
      );
    } else if (selected == 'sign_out') {
      _showSignOutDialog(context, ref);
    } else if (selected == 'delete_account') {
      _showDeleteAccountDialog(context, ref);
    }
  }

  void _showSignOutDialog(BuildContext context, WidgetRef ref) {
    showDialog<void>(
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
            AppStrings.signOutDialogTitle,
            style: AppTextStyles.cardTitle,
          ),
          content: const Text(
            AppStrings.signOutDialogMessage,
            style: AppTextStyles.bodyText,
          ),
          actions: [
            PrimaryButton(
              text: AppStrings.signOut,
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                await ref.read(authNotifierProvider.notifier).signOut();
                if (context.mounted) {
                  Navigator.of(context).popUntil((route) => route.isFirst);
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

  void _showDeleteAccountDialog(BuildContext context, WidgetRef ref) {
    final authState = ref.read(authNotifierProvider);
    final dialogMessage = authState.isGoogleLinked
        ? '${AppStrings.deleteAccountDialogMessage}\n\n${AppStrings.deleteAccountGoogleReauthNote}'
        : AppStrings.deleteAccountDialogMessage;

    showDialog<void>(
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
            AppStrings.deleteAccountDialogTitle,
            style: AppTextStyles.cardTitle,
          ),
          content: Text(dialogMessage, style: AppTextStyles.bodyText),
          actions: [
            PrimaryButton(
              text: AppStrings.deleteAccountConfirm,
              backgroundColor: AppColors.danger,
              shadowColor: AppColors.dangerDark,
              onPressed: () async {
                if (!ensureNetworkConnected(context, ref)) return;
                Navigator.of(dialogContext).pop();
                await _handleDeleteAccount(context, ref);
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

  Future<void> _handleDeleteAccount(BuildContext context, WidgetRef ref) async {
    final success = await ref
        .read(authNotifierProvider.notifier)
        .deleteAccount();

    if (!context.mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            AppStrings.deleteAccountSuccess,
            style: TextStyle(
              fontFamily: AppTextStyles.fontNunito,
              fontWeight: FontWeight.w700,
            ),
          ),
          backgroundColor: AppColors.ink,
        ),
      );
      Navigator.of(context).popUntil((route) => route.isFirst);
    } else {
      final error = ref.read(authNotifierProvider).errorMessage;
      if (error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error,
              style: const TextStyle(
                fontFamily: AppTextStyles.fontNunito,
                fontWeight: FontWeight.w700,
              ),
            ),
            backgroundColor: AppColors.ink,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider);
    final authState = ref.watch(authNotifierProvider);
    final currentUid = ref.watch(currentUserIdProvider);

    final nickname = DisplayNameResolver.resolve(
      nickname: profile.nickname,
      uid: currentUid,
      isGuest: profile.isGuest,
    );

    final canPop = !(ModalRoute.of(context)?.isFirst ?? true);

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            vertical: AppDimens.space12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimens.screenPaddingHorizontal,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Üst Çubuk
                    Row(
                      children: [
                        if (canPop)
                          AppIconButton(
                            key: const Key('profile_back_button'),
                            icon: AppIcons.back,
                            semanticLabel: AppStrings.back,
                            onTap: () => Navigator.of(context).maybePop(),
                          )
                        else
                          const SizedBox(width: 44, height: 44),
                        const Expanded(
                          child: Text(
                            AppStrings.profileTitle,
                            style: AppTextStyles.screenTitle,
                            textAlign: TextAlign.center,
                          ),
                        ),
                        AppIconButton(
                          key: _moreButtonKey,
                          icon: AppIcons.more,
                          semanticLabel: AppStrings.more,
                          onTap: authState.isLoading
                              ? null
                              : () => _showMoreMenu(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppDimens.space24),

                    // Büyük Avatar (Dokunulabilir + Düzenle Rozeti)
                    Center(
                      child: Semantics(
                        button: true,
                        label: AppStrings.changeAvatarSemantics,
                        child: GestureDetector(
                          key: const Key('profile_avatar_edit_button'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _showAvatarPicker(
                            context,
                            profile.avatarId,
                            isPhotoActive: profile.isGooglePhotoActive,
                          ),
                          child: Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: [
                              PlayerAvatar.selfHome(
                                name: nickname,
                                frame: profile.equippedFrame,
                                avatarId: profile.avatarId,
                                photoUrl: profile.photoUrl,
                                size: 88,
                                borderWidth: AppDimens.borderThick,
                                includeFramePadding: true,
                              ),
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: IgnorePointer(
                                  child: Container(
                                    key: const Key('profile_avatar_edit_badge'),
                                    width: 28,
                                    height: 28,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: AppColors.card,
                                      border: Border.all(
                                        color: AppColors.ink,
                                        width: 2.0,
                                      ),
                                    ),
                                    child: const Center(
                                      child: AppIcon(
                                        AppIcons.edit,
                                        size: 14,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppDimens.space16),

                    // Takma Ad Metni
                    Center(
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
                    const SizedBox(height: AppDimens.space24),

                    // Adı Değiştir Butonu VEYA Misafir Bilgi & Giriş Yönlendirmesi
                    if (authState.isGoogleLinked) ...[
                      SecondaryButton(
                        text: AppStrings.changeNickname,
                        onPressed: () =>
                            _showChangeNicknameDialog(context, nickname),
                      ),
                    ] else ...[
                      Container(
                        padding: const EdgeInsets.all(AppDimens.space16),
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: AppDimens.borderRadiusListCard,
                          border: Border.all(
                            color: AppColors.ink,
                            width: AppDimens.borderThin,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: AppColors.ink,
                              offset: Offset(0, 3),
                              blurRadius: 0,
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.info_outline_rounded,
                                  size: 20,
                                  color: AppColors.ink,
                                ),
                                const SizedBox(width: AppDimens.space8),
                                Expanded(
                                  child: Text(
                                    AppStrings.guestNicknameInfo,
                                    style: AppTextStyles.bodyText.copyWith(
                                      fontSize: 13,
                                      color: AppColors.ink,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppDimens.space12),
                            SecondaryButton(
                              text: AppStrings.linkGoogle,
                              onPressed: authState.isLoading
                                  ? null
                                  : () => _handleLinkGoogle(context),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: AppDimens.space16),

                    // Oyuncu İstatistikleri (3 Kart: Oynanan, Doğru, Kazanma Oranı)
                    _ProfileStatsRow(stats: profile.stats),
                  ],
                ),
              ),

              if (AchievementUiManifest.sortByPrestige(profile.achievements)
                  .isNotEmpty) ...[
                const SizedBox(height: AppDimens.space8),
                AchievementBadgesRow(
                  achievements: profile.achievements,
                ),
                const SizedBox(height: AppDimens.space8),
              ] else ...[
                const SizedBox(height: AppDimens.space16),
              ],

              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimens.screenPaddingHorizontal,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Bağlı Hesap Kartı (Yalnızca Google bağlıysa)
                    if (authState.isGoogleLinked) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppDimens.space16,
                          vertical: AppDimens.space12,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: AppDimens.borderRadiusListCard,
                          border: Border.all(
                            color: AppColors.mint,
                            width: AppDimens.borderThin,
                          ),
                        ),
                        child: Row(
                          children: [
                            SvgPicture.asset(
                              'assets/icons/account_linked_game.svg',
                              width: 44,
                              height: 44,
                            ),
                            const SizedBox(width: AppDimens.space12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    AppStrings.linkedAccount,
                                    style: AppTextStyles.sectionLabel,
                                  ),
                                  const SizedBox(height: AppDimens.space4),
                                  Text(
                                    authState.linkedEmail ?? '',
                                    style: AppTextStyles.playerName.copyWith(
                                      color: AppColors.ink,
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
                    ],

                    const SizedBox(height: AppDimens.space24),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChangeNicknameDialog extends StatefulWidget {
  final String currentNickname;
  final Future<void> Function(String) onSave;

  const _ChangeNicknameDialog({
    required this.currentNickname,
    required this.onSave,
  });

  @override
  State<_ChangeNicknameDialog> createState() => _ChangeNicknameDialogState();
}

class _ChangeNicknameDialogState extends State<_ChangeNicknameDialog> {
  late final TextEditingController _controller;
  String? _errorMessage;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentNickname);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTextChanged(String value) {
    setState(() {
      if (value.trim().isEmpty) {
        _errorMessage = null;
      } else {
        final result = NicknameValidator.validate(value);
        _errorMessage = result.isValid ? null : result.errorMessage;
      }
    });
  }

  bool get _isValid {
    final text = _controller.text.trim();
    if (text.isEmpty) return false;
    return NicknameValidator.validate(text).isValid;
  }

  Future<void> _handleSave() async {
    if (!_isValid || _isSaving) return;

    final validation = NicknameValidator.validate(_controller.text);
    if (!validation.isValid || validation.normalized == null) {
      setState(() {
        _errorMessage = validation.errorMessage;
      });
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      await widget.onSave(validation.normalized!);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorMessage = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentLength = _controller.text.length;

    return Dialog(
      backgroundColor: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: AppDimens.borderRadiusDialog,
        side: const BorderSide(
          color: AppColors.ink,
          width: AppDimens.borderThick,
        ),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: AppDimens.space20),
      child: Padding(
        padding: const EdgeInsets.all(AppDimens.space20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              AppStrings.newNicknamePrompt,
              style: AppTextStyles.cardTitle,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppDimens.space16),

            // Giriş Alanı
            Container(
              height: AppDimens.inputHeight,
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: AppDimens.borderRadiusInput,
                border: Border.all(
                  color: _errorMessage != null
                      ? AppColors.dangerSoft
                      : AppColors.ink,
                  width: AppDimens.borderThick,
                ),
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: AppDimens.space16,
              ),
              alignment: Alignment.center,
              child: TextField(
                controller: _controller,
                onChanged: _onTextChanged,
                onSubmitted: (_) => _handleSave(),
                autofocus: true,
                autocorrect: false,
                enableSuggestions: false,
                maxLength: 16,
                style: AppTextStyles.inputField,
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  counterText: '',
                  hintText: AppStrings.nicknameHint,
                  hintStyle: TextStyle(
                    fontFamily: AppTextStyles.fontNunito,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.muted,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppDimens.space6),

            // Kural ipucu / hata mesajı ve sayaç
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    _errorMessage ?? AppStrings.nicknameRuleHint,
                    style: TextStyle(
                      fontFamily: AppTextStyles.fontNunito,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _errorMessage != null
                          ? AppColors.dangerText
                          : AppColors.muted,
                    ),
                  ),
                ),
                const SizedBox(width: AppDimens.space8),
                Text(
                  '$currentLength/16',
                  style: const TextStyle(
                    fontFamily: AppTextStyles.fontNunito,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppDimens.space24),

            // Butonlar: Kaydet ve Vazgeç
            PrimaryButton(
              text: AppStrings.save,
              onPressed: _isValid && !_isSaving ? _handleSave : null,
            ),
            const SizedBox(height: AppDimens.space8),
            SecondaryButton(
              text: AppStrings.cancel,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileStatsRow extends StatelessWidget {
  final UserStats stats;

  const _ProfileStatsRow({required this.stats});

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: StatCard(
              label: AppStrings.statsPlayed,
              value: stats.played.toString(),
            ),
          ),
          const SizedBox(width: AppDimens.space8),
          Expanded(
            child: StatCard(
              label: AppStrings.statsCorrectAnswers,
              value: stats.correctAnswers.toString(),
            ),
          ),
          const SizedBox(width: AppDimens.space8),
          Expanded(
            child: StatCard(
              label: AppStrings.statsWinRate,
              value: stats.winRateDisplay,
            ),
          ),
        ],
      ),
    );
  }
}

/// DESIGN.md token'larına uygun ince açılır menü ayırıcısı (1 px mint)
class _ProfileMenuDivider extends PopupMenuEntry<Never> {
  const _ProfileMenuDivider();

  @override
  final double height = 1.0;

  @override
  bool represents(void value) => false;

  @override
  State<_ProfileMenuDivider> createState() => _ProfileMenuDividerState();
}

class _ProfileMenuDividerState extends State<_ProfileMenuDivider> {
  @override
  Widget build(BuildContext context) {
    return const Divider(height: 1, thickness: 1, color: AppColors.mint);
  }
}

class _GooglePhotoMenuEntry extends PopupMenuEntry<Never> {
  final ValueChanged<bool> onToggle;

  const _GooglePhotoMenuEntry({
    super.key,
    required this.onToggle,
  });

  @override
  final double height = 52.0;

  @override
  bool represents(void value) => false;

  @override
  State<_GooglePhotoMenuEntry> createState() => _GooglePhotoMenuEntryState();
}

class _GooglePhotoMenuEntryState extends State<_GooglePhotoMenuEntry> {
  @override
  Widget build(BuildContext context) {
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return Consumer(
      builder: (context, ref, _) {
        final profile = ref.watch(profileProvider);
        final isBlocked = profile.photoBlocked;
        final isChecked = !isBlocked && profile.useGooglePhoto;
        final animDuration =
            disableAnimations ? Duration.zero : const Duration(milliseconds: 160);

        void handleToggle() {
          if (isBlocked) return;
          widget.onToggle(!profile.useGooglePhoto);
        }

        return Semantics(
          container: true,
          label: AppStrings.useGooglePhotoLabel,
          checked: isChecked,
          enabled: !isBlocked,
          hint: isBlocked ? AppStrings.photoBlockedNotice : null,
          onTap: isBlocked ? null : handleToggle,
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.only(
                left: AppDimens.space16,
                right: AppDimens.space8,
                top: AppDimens.space4,
                bottom: AppDimens.space4,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          AppStrings.useGooglePhotoLabel,
                          style: TextStyle(
                            fontFamily: AppTextStyles.fontNunito,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: isBlocked ? AppColors.muted : AppColors.ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppDimens.space8),
                      GestureDetector(
                        key: const Key('profile_menu_google_photo_checkbox'),
                        behavior: HitTestBehavior.opaque,
                        onTap: isBlocked ? null : handleToggle,
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: Center(
                            child: Opacity(
                              opacity: isBlocked ? 0.45 : 1.0,
                              child: AnimatedContainer(
                                key: const Key(
                                  'profile_menu_google_photo_checkbox_visual',
                                ),
                                duration: animDuration,
                                curve: Curves.easeOut,
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isChecked
                                      ? AppColors.primary
                                      : Colors.transparent,
                                  border: Border.all(
                                    color: isBlocked
                                        ? AppColors.muted
                                        : AppColors.ink,
                                    width: AppDimens.borderThin,
                                  ),
                                ),
                                child: isChecked
                                    ? const Icon(
                                        Icons.check_rounded,
                                        size: 18,
                                        color: AppColors.card,
                                      )
                                    : null,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (isBlocked)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppDimens.space4),
                      child: Text(
                        AppStrings.photoBlockedNotice,
                        key: const Key('profile_menu_photo_blocked_notice'),
                        style: AppTextStyles.secondaryText.copyWith(
                          fontSize: 12,
                          color: AppColors.dangerText,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
