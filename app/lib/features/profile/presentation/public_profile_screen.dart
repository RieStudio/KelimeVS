import 'package:flutter/material.dart';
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
import '../../game/application/bot_rematch_controller.dart';
import '../../game/application/match_end_rematch_state.dart';
import '../../game/domain/bot/bot_profile_generator.dart';
import '../../match_request/application/match_requests_notifier.dart';
import '../../match_request/application/match_requests_providers.dart';
import '../../match_request/domain/match_request_models.dart';
import '../../match_request/presentation/widgets/match_request_toast.dart';
import '../application/public_profile_provider.dart';
import '../data/public_profile_api_client.dart';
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
          _isBusy = false;
        });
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

  Widget _buildTopBar(BuildContext context) {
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
                onTap: () => _showMoreMenu(context),
              ),
            )
          else
            const SizedBox(width: 44, height: 44),
        ],
      ),
    );
  }

  void _showMoreMenu(BuildContext context) {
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
                    _submitReport(context, code);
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

  Future<void> _submitReport(BuildContext context, String reason) async {
    if (!ensureNetworkConnected(context, ref)) return;
    String message;
    try {
      await ref.read(publicProfileServiceProvider).reportUser(widget.uid, reason);
      message = AppStrings.reportSuccess;
    } on PublicProfileException catch (e) {
      message = e.message;
    } catch (_) {
      message = AppStrings.networkError;
    }
    if (!context.mounted) return;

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

            return SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: AppDimens.space24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildTopBar(context),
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

                  // Misafir Rozeti
                  if (profile.isGuest) ...[
                    const SizedBox(height: AppDimens.space8),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.mint,
                            width: AppDimens.borderThin,
                          ),
                        ),
                        child: Text(
                          AppStrings.profileGuestBadge,
                          style: AppTextStyles.secondaryText.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                    ),
                  ],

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
