import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/icons/app_icons.dart';
import '../../../core/network/network_guard.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/avatar_ids.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/player_avatar.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/secondary_button.dart';
import '../application/friends_notifier.dart';
import '../domain/friends_models.dart';

/// "Arkadaş Ekle" ekranı: kullanıcının kendi kalıcı arkadaş kodunu gösterir,
/// kopyalama/paylaşma sunar, arkadaş kodu ile istek gönderir ve giden istekleri listeler.
class AddFriendScreen extends ConsumerStatefulWidget {
  final Future<void> Function(String text)? shareHandler;

  const AddFriendScreen({
    super.key,
    this.shareHandler,
  });

  @override
  ConsumerState<AddFriendScreen> createState() => _AddFriendScreenState();
}

class _AddFriendScreenState extends ConsumerState<AddFriendScreen> {
  final TextEditingController _codeController = TextEditingController();
  bool _isSubmitting = false;
  final Set<String> _cancellingIds = <String>{};

  static final RegExp _allowedBodyChar = RegExp(r'[2-9B-DF-HJ-NP-TV-Z]');

  @override
  void initState() {
    super.initState();
    _codeController.addListener(() {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = ref.read(friendsProvider);
      if (state.status != FriendsStatus.ready &&
          state.status != FriendsStatus.unavailableGuest) {
        ref.read(friendsProvider.notifier).loadFriends();
      }
    });
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  String _extractValidBody(String raw) {
    final cleaned = raw.trim().toUpperCase().replaceAll(RegExp(r'[\s-]+'), '');
    final body = cleaned.startsWith('KV') ? cleaned.substring(2) : cleaned;
    final filtered = body.split('').where((c) => _allowedBodyChar.hasMatch(c)).join();
    return filtered.length > 6 ? filtered.substring(0, 6) : filtered;
  }

  bool get _canSubmitCode =>
      !_isSubmitting && _extractValidBody(_codeController.text).length == 6;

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

  Future<void> _copyCode(String code) async {
    if (code.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: code));
    _showSnackBar(AppStrings.friendsCopiedToast);
  }

  Future<void> _shareCode(String code) async {
    if (code.isEmpty) return;
    final text = AppStrings.friendsShareCodeMessage(code);
    if (widget.shareHandler != null) {
      await widget.shareHandler!(text);
    } else {
      await Share.share(text);
    }
  }

  Future<void> _submitCode() async {
    final body = _extractValidBody(_codeController.text);
    if (body.length != 6 || _isSubmitting) return;
    if (!ensureNetworkConnected(context, ref)) return;

    FocusScope.of(context).unfocus();
    setState(() => _isSubmitting = true);

    final result = await ref
        .read(friendsProvider.notifier)
        .sendRequest(friendCode: 'KV-$body');

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    switch (result) {
      case FriendsSuccess(:final data):
        _codeController.clear();
        if (data is SendFriendRequestAutoAccepted) {
          _showSnackBar(AppStrings.friendsAutoAcceptedToast);
        } else {
          _showSnackBar(AppStrings.friendsRequestSentToast);
        }
      case FriendsError(:final failure):
        _showSnackBar(failure.message);
    }
  }

  Future<void> _cancelOutgoing(String requestId) async {
    if (_cancellingIds.contains(requestId)) return;
    if (!ensureNetworkConnected(context, ref)) return;

    setState(() => _cancellingIds.add(requestId));
    final result = await ref
        .read(friendsProvider.notifier)
        .cancelRequest(requestId);
    if (!mounted) return;
    setState(() => _cancellingIds.remove(requestId));

    if (result is FriendsError<void>) {
      _showSnackBar(result.failure.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final friendCode = ref.watch(friendCodeProvider);
    final outgoing = ref.watch(outgoingRequestsProvider);

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(context),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  AppDimens.screenPaddingHorizontal,
                  AppDimens.space8,
                  AppDimens.screenPaddingHorizontal,
                  MediaQuery.of(context).padding.bottom + AppDimens.space24,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildMyCodeCard(friendCode),
                    const SizedBox(height: AppDimens.space16),
                    _buildOrDivider(),
                    const SizedBox(height: AppDimens.space16),
                    _buildAddByCodeCard(),
                    if (outgoing.isNotEmpty) ...[
                      const SizedBox(height: AppDimens.space20),
                      _buildOutgoingSection(outgoing),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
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
            key: const ValueKey('add_friend_back_button'),
            icon: AppIcons.back,
            size: AppDimens.friendsTopBarButtonSize,
            borderColor: AppColors.friendInk,
            iconColor: AppColors.friendInk,
            semanticLabel: AppStrings.back,
            onTap: () => Navigator.of(context).pop(),
          ),
          const Expanded(
            child: Text(
              AppStrings.friendsAddFriendTitle,
              style: AppTextStyles.screenTitle,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: AppDimens.friendsTopBarButtonSize),
        ],
      ),
    );
  }

  Widget _buildMyCodeCard(String friendCode) {
    final hasCode = friendCode.isNotEmpty;

    return Container(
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
          Text(
            AppStrings.friendsYourCodeTitle,
            style: AppTextStyles.cardTitle.copyWith(color: AppColors.friendInk),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppDimens.space12),
          CustomPaint(
            painter: _DashedBorderPainter(
              color: AppColors.friendPrimary,
              radius: AppDimens.radiusInput,
              strokeWidth: AppDimens.borderThin,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppDimens.space16,
                vertical: AppDimens.space14,
              ),
              alignment: Alignment.center,
              child: hasCode
                  ? FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        friendCode,
                        key: const ValueKey('add_friend_my_code_text'),
                        style: const TextStyle(
                          fontFamily: AppTextStyles.fontFredoka,
                          fontSize: 34,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 3.0,
                          color: AppColors.friendInk,
                        ),
                      ),
                    )
                  : Container(
                      key: const ValueKey('add_friend_code_placeholder'),
                      width: 180,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.stageCenter,
                        borderRadius: AppDimens.borderRadiusBadge,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: AppDimens.space14),
          Row(
            children: [
              Expanded(
                child: SecondaryButton(
                  key: const ValueKey('add_friend_copy_button'),
                  text: AppStrings.friendsCopyAction,
                  height: AppDimens.friendsInlineCodeHeight,
                  onPressed: hasCode ? () => _copyCode(friendCode) : null,
                ),
              ),
              const SizedBox(width: AppDimens.space10),
              Expanded(
                child: PrimaryButton(
                  key: const ValueKey('add_friend_share_button'),
                  text: AppStrings.friendsShareAction,
                  height: AppDimens.friendsInlineCodeHeight,
                  fontSize: 18,
                  backgroundColor: AppColors.friendBlue,
                  shadowColor: AppColors.actionBlueShadow,
                  onPressed: hasCode ? () => _shareCode(friendCode) : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimens.space10),
          Text(
            AppStrings.friendsYourCodeDescription,
            style: AppTextStyles.bodyText.copyWith(
              fontSize: 13,
              color: AppColors.friendSubtitle,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildOrDivider() {
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 2,
            color: AppColors.friendInk.withValues(alpha: 0.15),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.space12),
          child: Text(
            AppStrings.friendsOrDivider,
            style: AppTextStyles.bodyText.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.friendSubtitle,
            ),
          ),
        ),
        Expanded(
          child: Container(
            height: 2,
            color: AppColors.friendInk.withValues(alpha: 0.15),
          ),
        ),
      ],
    );
  }

  Widget _buildAddByCodeCard() {
    return Container(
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
          Text(
            AppStrings.friendsAddByCodeTitle,
            style: AppTextStyles.cardTitle.copyWith(color: AppColors.friendInk),
          ),
          const SizedBox(height: AppDimens.space12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: AppDimens.friendsInlineCodeHeight,
                  child: TextField(
                    key: const ValueKey('add_friend_code_input'),
                    controller: _codeController,
                    textCapitalization: TextCapitalization.characters,
                    autocorrect: false,
                    enableSuggestions: false,
                    maxLength: 9,
                    inputFormatters: [
                      _FriendCodeInputFormatter(),
                    ],
                    style: const TextStyle(
                      fontFamily: AppTextStyles.fontFredoka,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.8,
                      color: AppColors.friendInk,
                    ),
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: AppStrings.friendsAddByCodePlaceholder,
                      hintStyle: AppTextStyles.bodyText.copyWith(
                        fontSize: 15,
                        color: AppColors.friendSubtitle.withValues(alpha: 0.7),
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
                      if (_canSubmitCode) _submitCode();
                    },
                  ),
                ),
              ),
              const SizedBox(width: AppDimens.space10),
              PrimaryButton(
                key: const ValueKey('add_friend_submit_button'),
                text: AppStrings.friendsAddAction,
                width: AppDimens.friendsJoinButtonWidth,
                height: AppDimens.friendsInlineCodeHeight,
                fontSize: 18,
                backgroundColor: AppColors.friendPrimary,
                shadowColor: AppColors.friendInk,
                onPressed: _canSubmitCode ? _submitCode : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOutgoingSection(List<FriendRequestOut> outgoing) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          AppStrings.friendsOutgoingSectionTitle,
          style: AppTextStyles.cardTitle.copyWith(
            fontSize: 18,
            color: AppColors.friendInk,
          ),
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
            itemCount: outgoing.length,
            separatorBuilder: (_, _) => Divider(
              height: 1,
              thickness: 1,
              color: AppColors.friendInk.withValues(alpha: 0.12),
            ),
            itemBuilder: (context, index) {
              final req = outgoing[index];
              final isBusy = _cancellingIds.contains(req.id);
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimens.space12,
                  vertical: AppDimens.space10,
                ),
                child: Row(
                  children: [
                    PlayerAvatar.opponent(
                      name: req.nickname,
                      avatarId: AvatarIds.defaultId,
                      size: AppDimens.friendsRowAvatarSize,
                    ),
                    const SizedBox(width: AppDimens.space10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            req.nickname.isNotEmpty ? req.nickname : req.toUid,
                            style: AppTextStyles.cardTitle.copyWith(
                              fontSize: 16,
                              color: AppColors.friendInk,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            AppStrings.friendsOutgoingWaitingLabel,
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
                    SecondaryButton(
                      key: ValueKey('add_friend_cancel_${req.id}'),
                      text: AppStrings.friendsCancelAction,
                      width: AppDimens.friendsAcceptButtonWidth,
                      height: AppDimens.friendsSmallButtonHeight,
                      horizontalPadding: AppDimens.space8,
                      onPressed: isBusy ? null : () => _cancelOutgoing(req.id),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _FriendCodeInputFormatter extends TextInputFormatter {
  static final RegExp _allowedChars = RegExp(r'[2-9B-DF-HJ-NP-TV-ZKV-]');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final upper = newValue.text.toUpperCase().replaceAll(' ', '');
    final filtered =
        upper.split('').where((c) => _allowedChars.hasMatch(c)).join();
    return TextEditingValue(
      text: filtered,
      selection: TextSelection.collapsed(offset: filtered.length),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  final Color color;
  final double radius;
  final double strokeWidth;

  const _DashedBorderPainter({
    required this.color,
    required this.radius,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        strokeWidth / 2,
        strokeWidth / 2,
        size.width - strokeWidth,
        size.height - strokeWidth,
      ),
      Radius.circular(radius),
    );

    final path = Path()..addRRect(rrect);
    const dashLength = 8.0;
    const gapLength = 5.0;

    for (final metric in path.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final next = (distance + dashLength).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) =>
      color != oldDelegate.color ||
      radius != oldDelegate.radius ||
      strokeWidth != oldDelegate.strokeWidth;
}
