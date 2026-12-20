import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/icons/app_icons.dart';
import '../../../core/network/network_status_provider.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/primary_button.dart';
import '../../profile/application/profile_notifier.dart';
import '../data/friend_match_client.dart';
import '../../match_request/application/presence_controller.dart';
import 'friend_reveal_screen.dart';

/// "Koda Katıl" ekranı: Arkadaşının paylaştığı 6 haneli kodu girmesini sağlar.
class FriendJoinScreen extends ConsumerStatefulWidget {
  final FriendMatchClient? client;
  final String? initialCode;
  final bool autoSubmit;

  const FriendJoinScreen({
    super.key,
    this.client,
    this.initialCode,
    this.autoSubmit = false,
  });

  @override
  ConsumerState<FriendJoinScreen> createState() => _FriendJoinScreenState();
}

class _FriendJoinScreenState extends ConsumerState<FriendJoinScreen> {
  late final FriendMatchClient _client;
  StreamSubscription<FriendMatchEvent>? _subscription;

  final TextEditingController _controller = TextEditingController();
  bool _isLoading = false;
  String? _errorMessage;
  bool _isMatched = false;
  late final BannerSuppressionNotifier _suppressionNotifier;
  late final PresenceController _presenceController;

  @override
  void initState() {
    super.initState();
    _presenceController = ref.read(presenceControllerProvider.notifier);
    _presenceController.acquireBusy('friend_join');
    _suppressionNotifier = ref.read(bannerSuppressionProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _suppressionNotifier.suppress();
      }
    });
    _client = widget.client ?? FriendMatchClient();
    _subscription = _client.events.listen(_handleEvent);
    _controller.addListener(() {
      if (mounted) setState(() {});
    });

    final rawInitial = widget.initialCode;
    if (rawInitial != null && rawInitial.isNotEmpty) {
      final clean = rawInitial
          .toUpperCase()
          .replaceAll(RegExp(r'[^2-9B-DF-HJ-NP-TV-Z]'), '');
      final trimmed = clean.length > 6 ? clean.substring(0, 6) : clean;
      _controller.text = trimmed;
      _controller.selection = TextSelection.collapsed(offset: trimmed.length);
      if (widget.autoSubmit && trimmed.length == 6) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _submitCode();
          }
        });
      }
    }
  }

  void _handleEvent(FriendMatchEvent event) {
    if (!mounted) return;

    if (event is FriendMatchMatched) {
      _onMatched(event.matchId, event.opponentName, event.opponentFrame, event.opponentUid, event.opponentAvatarId, event.opponentPhotoUrl);
    } else if (event is FriendMatchFailed) {
      setState(() {
        _isLoading = false;
        _errorMessage = _mapErrorMessage(event.code, event.message);
      });
    }
  }

  String _mapErrorMessage(String code, String defaultMessage) {
    switch (code) {
      case 'room_not_found':
        return AppStrings.roomNotFound;
      case 'room_full':
        return AppStrings.roomFull;
      case 'cannot_join_own_room':
        return AppStrings.cannotJoinOwnRoom;
      case 'room_unavailable':
        return AppStrings.friendRoomUnavailable;
      case 'rate_limited':
        return AppStrings.friendRoomRateLimited;
      case 'lobby_busy':
        return AppStrings.friendRoomLobbyBusy;
      default:
        return defaultMessage;
    }
  }

  void _onMatched(String matchId, String opponentName, String opponentFrame, [String? opponentUid, String opponentAvatarId = 'm1', String? opponentPhotoUrl]) {
    if (_isMatched) return;
    _isMatched = true;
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
          isHost: false,
        ),
      ),
    );
  }

  Future<void> _submitCode() async {
    final code = _controller.text.trim().toUpperCase();
    if (code.length != 6 || _isLoading) return;

    FocusScope.of(context).unfocus();

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final profile = ref.read(profileProvider);
    final nickname = (profile.nickname != null && profile.nickname!.trim().isNotEmpty)
        ? profile.nickname!.trim()
        : null;

    await _client.joinRoom(code, name: nickname);
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData('text/plain');
    if (data == null || data.text == null) return;

    // Yalnızca izin verilen 28 karakteri filtrele
    final clean = data.text!
        .toUpperCase()
        .replaceAll(RegExp(r'[^2-9B-DF-HJ-NP-TV-Z]'), '');

    if (clean.isNotEmpty) {
      final code = clean.length > 6 ? clean.substring(0, 6) : clean;
      _controller.text = code;
      _controller.selection = TextSelection.collapsed(offset: code.length);
    }
  }

  @override
  void dispose() {
    _presenceController.releaseBusy('friend_join');
    _suppressionNotifier.unsuppress();
    _subscription?.cancel();
    _controller.dispose();
    if (!_isMatched) {
      _client.close();
    }
    super.dispose();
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
            key: const Key('friend_join_back_button'),
            icon: AppIcons.back,
            semanticLabel: AppStrings.back,
            onTap: () => Navigator.of(context).pop(),
          ),
          const Expanded(
            child: Text(
              AppStrings.joinRoom,
              style: AppTextStyles.screenTitle,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(width: AppDimens.iconButtonSize, height: AppDimens.iconButtonSize),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isValidLength = _controller.text.trim().length == 6;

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
                  AppDimens.space16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: AppDimens.space12),

                    // Açıklama
                    Text(
                      AppStrings.enterInviteCodeDescription,
                      style: AppTextStyles.bodyText.copyWith(
                        fontSize: 16,
                        color: AppColors.ink,
                        fontWeight: FontWeight.w600,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppDimens.space24),

                    // 6 Haneli Giriş Alanı
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppDimens.space16,
                        vertical: AppDimens.space8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: AppDimens.borderRadiusListCard,
                        border: Border.all(
                          color: _errorMessage != null ? AppColors.danger : AppColors.ink,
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
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const Key('friend_code_input_field'),
                              controller: _controller,
                              textCapitalization: TextCapitalization.characters,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontFamily: AppTextStyles.fontFredoka,
                                fontSize: 32,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 6,
                                color: AppColors.ink,
                              ),
                              inputFormatters: [
                                _UppercaseAndCleanFormatter(),
                              ],
                              decoration: InputDecoration(
                                hintText: '------',
                                hintStyle: TextStyle(
                                  fontFamily: AppTextStyles.fontFredoka,
                                  fontSize: 32,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 6,
                                  color: AppColors.muted.withValues(alpha: 0.4),
                                ),
                                border: InputBorder.none,
                              ),
                              onSubmitted: (_) {
                                if (isValidLength) _submitCode();
                              },
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.content_paste_rounded,
                              color: AppColors.primary,
                              size: 24,
                            ),
                            tooltip: AppStrings.pasteCode,
                            onPressed: _pasteFromClipboard,
                          ),
                        ],
                      ),
                    ),

                    // Hata Mesajı
                    if (_errorMessage != null) ...[
                      const SizedBox(height: AppDimens.space12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppDimens.space12,
                          vertical: AppDimens.space8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.dangerSoft.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: AppColors.danger,
                            width: AppDimens.borderThin,
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.info_outline_rounded,
                              color: AppColors.danger,
                              size: 20,
                            ),
                            const SizedBox(width: AppDimens.space8),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: AppTextStyles.bodyText.copyWith(
                                  color: AppColors.danger,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: AppDimens.space24),

                    // "Katıl" Butonu
                    PrimaryButton(
                      key: const Key('friend_join_button'),
                      text: _isLoading ? AppStrings.joiningRoom : AppStrings.joinMatch,
                      isLarge: true,
                      onPressed: (isValidLength && !_isLoading) ? _submitCode : null,
                    ),

                    const Spacer(),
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

/// Küçük harfleri otomatik büyük harfe çeviren, sesli/karışan harfleri eleyen
/// ve en fazla 6 karakter kabul eden süzgeç.
class _UppercaseAndCleanFormatter extends TextInputFormatter {
  static const _allowed = '23456789BCDFGHJKMNPQRSTVWXYZ';

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final upper = newValue.text.toUpperCase();
    final buffer = StringBuffer();
    for (var i = 0; i < upper.length; i++) {
      final char = upper[i];
      if (_allowed.contains(char)) {
        buffer.write(char);
      }
      if (buffer.length == 6) break;
    }
    final cleanText = buffer.toString();
    return TextEditingValue(
      text: cleanText,
      selection: TextSelection.collapsed(offset: cleanText.length),
    );
  }
}

