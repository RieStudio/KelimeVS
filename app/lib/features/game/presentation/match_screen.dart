import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/ads/ad_providers.dart';
import '../../../core/ads/ad_service.dart';
import '../../../core/ads/ads_log.dart';
import '../../../core/config/ad_config.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/network/network_status_provider.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/app_widgets.dart';
import '../application/match_providers.dart';
import '../application/match_session.dart';
import '../../matchmaking/presentation/matchmaking_screen.dart';
import '../../profile/application/profile_notifier.dart';
import '../domain/match/match_state.dart';
import 'match_end_view.dart';
import 'round_end_view.dart';

/// DESIGN.md Bölüm 7: Maç Ekranı
class MatchScreen extends ConsumerStatefulWidget {
  final bool? isAdsEnabledOverride;

  const MatchScreen({super.key, this.isAdsEnabledOverride});

  @override
  ConsumerState<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends ConsumerState<MatchScreen>
    with SingleTickerProviderStateMixin {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _inputController = TextEditingController();
  late final BannerSuppressionNotifier _suppressionNotifier;
  late final AdService _adService;
  bool? _showInMatchBanner;
  int _scrollGeneration = 0;
  final Map<int, GlobalKey> _attemptKeys = {};
  int? _activeHighlightIndex;
  Timer? _highlightTimer;
  double _lastBottomInset = 0.0;
  bool _isPowerupPanelOpen = false;
  late final AnimationController _radialAnimController;
  late final Animation<double> _radialAnim;

  void _openPowerupMenu() {
    setState(() {
      _isPowerupPanelOpen = true;
    });
    _radialAnimController.forward(from: 0.0);
  }

  void _closePowerupMenu({bool immediate = false}) {
    if (!_isPowerupPanelOpen && _radialAnimController.isDismissed) return;
    if (immediate) {
      _radialAnimController.reset();
      if (mounted) {
        setState(() {
          _isPowerupPanelOpen = false;
        });
      }
      return;
    }
    _radialAnimController.reverse().then((_) {
      if (mounted) {
        setState(() {
          _isPowerupPanelOpen = false;
        });
      }
    });
  }

  void _togglePowerupMenu() {
    if (_isPowerupPanelOpen) {
      _closePowerupMenu();
    } else {
      _openPowerupMenu();
    }
  }

  @override
  void initState() {
    super.initState();
    _suppressionNotifier = ref.read(bannerSuppressionProvider.notifier);
    _adService = ref.read(adServiceProvider);
    _radialAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 160),
    );
    _radialAnim = CurvedAnimation(
      parent: _radialAnimController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _suppressionNotifier.suppress();
        // Yedek tek ön yükleme: eşleştirme ekranında başlamadıysa veya düştüyse tek sefer dene
        final adsEnabled = widget.isAdsEnabledOverride ?? AdConfig.isAdsEnabled;
        if (adsEnabled &&
            ref.read(networkStatusProvider).status != NetworkStatus.offline) {
          final consent = ref.read(adConsentProvider);
          if (consent.isSdkInitialized &&
              consent.canRequestAds &&
              !_adService.isInMatchBannerReady &&
              !_adService.isInMatchBannerLoading) {
            unawaited(
              _adService.loadInMatchBanner(
                adUnitId: AdConfig.bannerAdUnitId,
              ),
            );
          }
        }
        final mode = ref.read(activeMatchSessionModeProvider);
        if (mode == MatchSessionMode.bot) {
          final current = ref.read(matchControllerProvider);
          if (!current.isLoading &&
              (current.matchState == null ||
                  current.matchState?.phase == MatchPhase.matchFinished)) {
            ref.read(matchControllerProvider.notifier).startMatch();
          }
        }
      }
    });
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _radialAnimController.dispose();
    _suppressionNotifier.unsuppress();
    unawaited(_adService.disposeInMatchBanner());
    _scrollController.dispose();
    _inputController.dispose();
    super.dispose();
  }

  void _triggerAttemptHighlight(int index) {
    _highlightTimer?.cancel();
    setState(() {
      _activeHighlightIndex = index;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final itemCtx = _attemptKeys[index]?.currentContext;
      if (itemCtx != null && itemCtx.mounted) {
        final disableAnimations =
            MediaQuery.maybeDisableAnimationsOf(context) ?? false;
        Scrollable.ensureVisible(
          itemCtx,
          duration: disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          alignment: 0.4,
        );
      }
    });

    _highlightTimer = Timer(const Duration(milliseconds: 1350), () {
      if (mounted) {
        setState(() {
          _activeHighlightIndex = null;
        });
      }
    });
  }

  bool _resolveInMatchBannerDecision(BuildContext context) {
    final existing = _showInMatchBanner;
    if (existing != null) return existing;

    final adsEnabled = widget.isAdsEnabledOverride ?? AdConfig.isAdsEnabled;
    final screenHeight = MediaQuery.sizeOf(context).height;
    bool decision = false;
    String reason;

    if (!adsEnabled) {
      reason = 'disabled';
    } else if (ref.read(networkStatusProvider).status ==
        NetworkStatus.offline) {
      reason = 'offline';
    } else {
      final consent = ref.read(adConsentProvider);
      if (!consent.isSdkInitialized || !consent.canRequestAds) {
        reason = 'sdk_not_ready';
      } else if (screenHeight < AdConfig.inMatchBannerMinScreenHeight) {
        reason = 'height_lt_min';
      } else if (!_adService.isInMatchBannerReady) {
        reason = 'not_loaded';
      } else {
        decision = true;
        reason = 'shown';
      }
    }

    adsLog(
      'inMatchBanner decision=$decision reason=$reason '
      'height=${screenHeight.truncate()}',
    );
    _showInMatchBanner = decision;
    return decision;
  }

  void _scrollToBottom({bool immediate = false}) {
    final int currentGen = ++_scrollGeneration;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || currentGen != _scrollGeneration) return;
      if (!_scrollController.hasClients) return;

      final position = _scrollController.position;
      final target1 = position.maxScrollExtent;

      if (immediate) {
        _scrollController.jumpTo(target1);
      } else {
        _scrollController.animateTo(
          target1,
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
        );
      }

      // 2. Aşama: Yeni eklenen öğe ve ayraç render edilip maxScrollExtent
      // genişlemişse, bir sonraki frame'de güncel sınıra kaydır:
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || currentGen != _scrollGeneration) return;
        if (!_scrollController.hasClients) return;

        final updatedTarget = _scrollController.position.maxScrollExtent;
        if (_scrollController.position.pixels < updatedTarget) {
          if (immediate) {
            _scrollController.jumpTo(updatedTarget);
          } else {
            _scrollController.animateTo(
              updatedTarget,
              duration: const Duration(milliseconds: 100),
              curve: Curves.easeOut,
            );
          }
        }
      });
    });
  }

  void _showLeaveConfirmDialog() {
    showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: AppDimens.borderRadiusQuestionCard,
          side: const BorderSide(
            color: AppColors.ink,
            width: AppDimens.borderThin,
          ),
        ),
        title: const Text(
          AppStrings.leaveMatchConfirmTitle,
          style: AppTextStyles.cardTitle,
        ),
        content: const Text(
          AppStrings.leaveMatchPrompt,
          style: AppTextStyles.secondaryText,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(
              AppStrings.cancel,
              style: AppTextStyles.cardTitle,
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop(true);
              ref.read(activeMatchSessionProvider).leaveMatch();
            },
            child: Text(
              AppStrings.exit,
              style: AppTextStyles.cardTitle.copyWith(
                color: AppColors.dangerText,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      activeMatchUiStateProvider.select((s) {
        final attempts = s.displayAttempts;
        if (attempts.isEmpty) return '';
        final last = attempts.last;
        return '${attempts.length}_${last.playerId}_${last.text}_${last.isCorrect}';
      }),
      (prev, next) {
        if (next.isNotEmpty && next != prev) {
          _scrollToBottom();
        }
      },
    );

    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    if (bottomInset != _lastBottomInset) {
      _lastBottomInset = bottomInset;
      _scrollToBottom();
    }

    ref.listen<bool>(
      activeMatchUiStateProvider.select((s) => s.isVoided),
      (prev, next) {
        if (next && !(prev ?? false) && mounted) {
          final isFriendly = ref.read(activeMatchUiStateProvider).isFriendly;
          if (isFriendly) {
            final messenger = ScaffoldMessenger.maybeOf(context);
            Navigator.of(context).popUntil((route) => route.isFirst);
            messenger?.showSnackBar(
              const SnackBar(
                content: Text(AppStrings.friendlyMatchVoidedNotice),
              ),
            );
          } else {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(
                builder: (_) =>
                    const MatchmakingScreen(forceBotFallback: false),
              ),
            );
          }
        }
      },
    );

    ref.listen<bool>(
      activeMatchUiStateProvider.select((s) => s.isStartTimedOut),
      (prev, next) {
        if (next && !(prev ?? false) && mounted) {
          final messenger = ScaffoldMessenger.maybeOf(context);
          Navigator.of(context).popUntil((route) => route.isFirst);
          messenger?.showSnackBar(
            const SnackBar(
              content: Text(AppStrings.matchStartTimeoutNotice),
            ),
          );
        }
      },
    );

    ref.listen<bool>(
      activeMatchUiStateProvider.select(
        (s) => s.isDisconnectedPermanent || s.isDisconnectedReplaced,
      ),
      (prev, next) {
        if (next && !(prev ?? false) && mounted) {
          final isReplaced =
              ref.read(activeMatchUiStateProvider).isDisconnectedReplaced;
          final messenger = ScaffoldMessenger.maybeOf(context);
          Navigator.of(context).popUntil((route) => route.isFirst);
          messenger?.showSnackBar(
            SnackBar(
              content: Text(
                isReplaced
                    ? AppStrings.matchReplacedNotice
                    : AppStrings.connectionLostNotice,
              ),
            ),
          );
        }
      },
    );

    ref.listen<int>(
      activeMatchUiStateProvider.select((s) => s.powerupErrorCounter),
      (prev, next) {
        if (next > (prev ?? 0) && mounted) {
          final notice =
              ref.read(activeMatchUiStateProvider).powerupErrorNotice;
          if (notice != null && notice.isNotEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(notice),
                duration: const Duration(seconds: 2),
              ),
            );
          }
        }
      },
    );

    // Zaten bulunmuş bir cevaba eşleşen balonu vurgula ve gerekiyorsa kaydır
    ref.listen<int>(
      activeMatchUiStateProvider.select((s) => s.highlightCounter),
      (prev, next) {
        if (next > (prev ?? 0)) {
          final targetIdx =
              ref.read(activeMatchUiStateProvider).highlightedAttemptIndex;
          if (targetIdx != null) {
            _triggerAttemptHighlight(targetIdx);
          }
        }
      },
    );

    // Tur değiştiğinde veya maç bittiğinde joker menüsünü otomatik kapat
    ref.listen<String>(
      activeMatchUiStateProvider.select(
        (s) =>
            '${s.matchState?.totalRoundsPlayed}_${s.matchState?.phase}_${s.matchState?.turnPlayerId}_${s.isMatchFinished}',
      ),
      (prev, next) {
        if (prev != null && prev != next && _isPowerupPanelOpen) {
          _closePowerupMenu(immediate: true);
        }
      },
    );

    final uiState = ref.watch(activeMatchUiStateProvider);
    final matchState = uiState.matchState;

    final profile = ref.watch(profileProvider);
    final myNickname = profile.nickname?.trim();

    final decisiveRounds = matchState?.decisiveRounds ?? 0;
    final roundNumber = math.min(3, decisiveRounds + 1);

    final mode = ref.watch(activeMatchSessionModeProvider);
    final isPowerupEligibleMode =
        (mode == MatchSessionMode.online || mode == MatchSessionMode.bot) &&
            !uiState.isFriendly;
    final hasExtraTime = uiState.extraTimeCost != null;
    final hasGiveAnswer = uiState.giveAnswerCost != null;
    final showPowerups =
        isPowerupEligibleMode && (hasExtraTime || hasGiveAnswer);
    final extraTimeUsed = (uiState.extraTimeRemainingUses ?? 1) <= 0;
    final giveAnswerUsed = (uiState.giveAnswerRemainingUses ?? 1) <= 0;
    final allPowerupsUsed =
        (hasExtraTime ? extraTimeUsed : true) &&
        (hasGiveAnswer ? giveAnswerUsed : true);

    final isMyTurn = uiState.isMyTurn;
    final isBotTurn = matchState?.phase == MatchPhase.roundActive &&
        matchState?.turnPlayerId == 'bot';

    final maxSec = uiState.maxAllowedSeconds;
    final remainingSec = (uiState.remainingMs / 1000).ceil().clamp(0, maxSec);
    final timeProgress =
        (uiState.remainingMs / (maxSec * 1000.0)).clamp(0.0, 1.0);
    final canLeaveWithoutPenalty = uiState.isMatchFinished;

    final screenWidth = MediaQuery.sizeOf(context).width;
    final topPadding = MediaQuery.paddingOf(context).top;
    final menuCenterX = screenWidth -
        (AppDimens.screenPaddingHorizontal + AppDimens.iconButtonSize / 2);
    final menuCenterY =
        topPadding + AppDimens.space8 + AppDimens.iconButtonSize / 2;

    return PopScope(
      canPop: canLeaveWithoutPenalty,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (canLeaveWithoutPenalty) {
          Navigator.of(context).popUntil((route) => route.isFirst);
        } else {
          _showLeaveConfirmDialog();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.surface,
        resizeToAvoidBottomInset: true,
        body: Stack(
          children: [
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimens.screenPaddingHorizontal,
                  vertical: AppDimens.space8,
                ),
                child: Column(
                children: [
                  // 1. Üst Çubuk (Kapat İkon Butonu + "Tur N" Hapı)
                  Row(
                    children: [
                      AppIconButton(
                        icon: AppIcons.close,
                        semanticLabel: AppStrings.leaveMatch,
                        onTap: _showLeaveConfirmDialog,
                      ),
                      Expanded(
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppDimens.space16,
                              vertical: AppDimens.space6,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.card,
                              borderRadius: AppDimens.borderRadiusFull,
                              border: Border.all(
                                color: AppColors.ink,
                                width: AppDimens.borderThin,
                              ),
                            ),
                            child: Text(
                              AppStrings.round(roundNumber),
                              style: AppTextStyles.questionText.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(
                        width: AppDimens.iconButtonSize,
                        height: AppDimens.iconButtonSize,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppDimens.space12),

                  // 2. Oyuncu Kartları (Sen vs Rakip)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: PlayerCard(
                          name: AppStrings.you,
                          score: uiState.displayedScores['me'] ?? 0,
                          avatar: PlayerAvatar.selfMatch(
                            name: (myNickname != null && myNickname.isNotEmpty)
                                ? myNickname
                                : AppStrings.you,
                            frame: profile.equippedFrame,
                            avatarId: profile.avatarId,
                            photoUrl: profile.photoUrl,
                            size: AppDimens.avatarMatchCard,
                            includeFramePadding: true,
                          ),
                          isActive: isMyTurn,
                          remainingSeconds: isMyTurn ? remainingSec : null,
                          timeProgress: isMyTurn ? timeProgress : null,
                          maxSeconds: maxSec,
                          isPaused: uiState.isPaused,
                        ),
                      ),
                      const SizedBox(width: AppDimens.space8),
                      Expanded(
                        child: PlayerCard(
                          name: uiState.opponentName.isNotEmpty
                              ? uiState.opponentName
                              : AppStrings.opponent,
                          score: uiState.displayedScores['bot'] ?? 0,
                          avatar: PlayerAvatar.opponent(
                            name: uiState.opponentName,
                            frame: uiState.opponentFrame,
                            avatarId: uiState.opponentAvatarId,
                            photoUrl: uiState.opponentPhotoUrl,
                            size: AppDimens.avatarMatchCard,
                            includeFramePadding: true,
                          ),
                          isActive: isBotTurn,
                          remainingSeconds: isBotTurn ? remainingSec : null,
                          timeProgress: isBotTurn ? timeProgress : null,
                          maxSeconds: maxSec,
                          isPaused: uiState.isPaused,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppDimens.space12),

                  // 3. Soru Kartı veya Bağlantı Bekleme Görünümü
                  if (mode == MatchSessionMode.online &&
                      uiState.isLoading &&
                      matchState == null)
                    Expanded(
                      child: Center(
                        key: const Key('match_connecting_view'),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(
                              color: AppColors.primary,
                            ),
                            const SizedBox(height: AppDimens.space16),
                            Text(
                              AppStrings.connectingToMatch,
                              style: AppTextStyles.bodyText.copyWith(
                                color: AppColors.ink,
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    )
                  else ...[
                    QuestionCard(
                      text: matchState?.currentQuestion?.text ?? '',
                    ),
                    const SizedBox(height: AppDimens.space8),

                    // 4. Cevap Geçmişi Listesi
                    Expanded(
                      child: ListView.separated(
                        controller: _scrollController,
                        padding: const EdgeInsets.symmetric(
                          vertical: AppDimens.space8,
                        ),
                        itemCount: uiState.displayAttempts.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: AppDimens.bubbleSpacing),
                        itemBuilder: (context, index) {
                          final item = uiState.displayAttempts[index];
                          final bool showTail = index == 0 ||
                              uiState.displayAttempts[index - 1].playerId !=
                                  item.playerId;
                          final itemKey = _attemptKeys.putIfAbsent(
                            index,
                            () => GlobalKey(),
                          );
                          return KeyedSubtree(
                            key: itemKey,
                            child: _AnimatedBubble(
                              key: ValueKey(
                                '${item.playerId}_${item.text}_$index',
                              ),
                              text: item.text,
                              isMe: item.playerId == uiState.myPlayerId,
                              isRejected: !item.isCorrect,
                              showTail: showTail,
                              viaPowerup: item.viaPowerup,
                              isHighlighted: _activeHighlightIndex == index,
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                  const SizedBox(height: AppDimens.space8),

                  // 5. Giriş Alanı, Gönder Butonu ve (etkinken) Maç İçi Sabit Banner
                  AnswerInputBar(
                    isMyTurn: isMyTurn,
                    feedback: uiState.lastFeedback,
                    feedbackDetail: uiState.feedbackDetail,
                    feedbackCounter: uiState.feedbackCounter,
                    controller: _inputController,
                    topBanner: (_resolveInMatchBannerDecision(context) &&
                            !uiState.isMatchFinished)
                        ? Builder(
                            builder: (context) {
                              final bannerWidget =
                                  _adService.buildInMatchBannerWidget();
                              if (bannerWidget == null) {
                                return const SizedBox.shrink();
                              }
                              return SizedBox(
                                key: const Key('in_match_banner_slot'),
                                height: AdConfig.inMatchBannerHeight,
                                child: Center(child: bannerWidget),
                              );
                            },
                          )
                        : null,
                    onSubmitted: (text) {
                      ref.read(activeMatchSessionProvider).submit(text);
                    },
                  ),
                ],
              ),
            ),
          ),

            // 1.5 Bağlantı Uyarısı Şeridi (üst çubuğun hemen altında, içeriğin üstüne biner)
            if (!uiState.isMatchFinished && matchState != null)
              Positioned(
                top: topPadding + AppDimens.space8 + AppDimens.iconButtonSize + 2,
                left: 0,
                right: 0,
                child: ConnectionBanner(
                  status: uiState.kendiBaglanti,
                  opponentConnected: uiState.opponentConnected,
                ),
              ),

            // 1.6 Rakip Ek Süre Bildirimi (üst çubuk altında 2 sn gösterilen hap)
            if (uiState.opponentExtraTimeBanner != null)
              Positioned(
                top: topPadding +
                    AppDimens.space8 +
                    AppDimens.iconButtonSize +
                    4,
                left: AppDimens.screenPaddingHorizontal,
                right: AppDimens.screenPaddingHorizontal,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppDimens.space16,
                      vertical: AppDimens.space6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.coin,
                      borderRadius: AppDimens.borderRadiusFull,
                      border: Border.all(
                        color: AppColors.ink,
                        width: AppDimens.borderThin,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: AppColors.ink,
                          offset: Offset(0, 2),
                          blurRadius: 0,
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.timer,
                          size: 16,
                          color: AppColors.ink,
                        ),
                        const SizedBox(width: AppDimens.space6),
                        Text(
                          uiState.opponentExtraTimeBanner!,
                          style: AppTextStyles.cardTitle.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // 1.7 Joker Butonu ve Çeyrek Radial Menü
            if (showPowerups) ...[
              if (_isPowerupPanelOpen) ...[
                // 1. Dışarı dokunma bariyeri (Tüm ekran, şeffaf, ExcludeFocus ile klavye odağını çalmaz)
                Positioned.fill(
                  child: ExcludeFocus(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _closePowerupMenu(),
                    ),
                  ),
                ),
                // 2. Sağ üst köşeyle sınırlı kademeli dairesel arka plan bulanıklığı ve karartması
                Positioned(
                  left: menuCenterX - kPowerupBlurRadii.first,
                  top: menuCenterY - kPowerupBlurRadii.first,
                  width: kPowerupBlurRadii.first * 2,
                  height: kPowerupBlurRadii.first * 2,
                  child: ExcludeFocus(
                    child: IgnorePointer(
                      child: AnimatedBuilder(
                        animation: _radialAnim,
                        builder: (context, _) {
                          final t = _radialAnim.value;
                          return Opacity(
                            opacity: t.clamp(0.0, 1.0),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                for (final r in kPowerupBlurRadii)
                                  SizedBox(
                                    width: r * 2,
                                    height: r * 2,
                                    child: ClipOval(
                                      child: BackdropFilter(
                                        filter: ImageFilter.blur(
                                          sigmaX: kPowerupBlurRingSigma,
                                          sigmaY: kPowerupBlurRingSigma,
                                        ),
                                        child: const SizedBox.expand(),
                                      ),
                                    ),
                                  ),
                                Container(
                                  width: kPowerupBlurRadii.first * 2,
                                  height: kPowerupBlurRadii.first * 2,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: RadialGradient(
                                      colors: [
                                        AppColors.ink.withValues(alpha: 0.24),
                                        AppColors.ink.withValues(alpha: 0.16),
                                        AppColors.ink.withValues(alpha: 0.05),
                                        AppColors.ink.withValues(alpha: 0.0),
                                      ],
                                      stops: const [0.0, 0.55, 0.85, 1.0],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                // 3. Radial Menü Öğeleri (Bulanıklığın üstünde)
                ..._buildRadialMenuItems(
                  context: context,
                  cx: menuCenterX,
                  cy: menuCenterY,
                  hasExtraTime: hasExtraTime,
                  hasGiveAnswer: hasGiveAnswer,
                  isMyTurn: isMyTurn,
                  extraTimeRemainingUses:
                      uiState.extraTimeRemainingUses ??
                      ref.watch(economyConfigProvider).powerups.extraTimeMaxUses,
                  extraTimeCost:
                      uiState.extraTimeCost ??
                      ref.watch(economyConfigProvider).powerups.extraTimeCost,
                  extraTimeSeconds:
                      uiState.extraTimeSeconds ??
                      ref.watch(economyConfigProvider).powerups.extraTimeSeconds,
                  giveAnswerRemainingUses:
                      uiState.giveAnswerRemainingUses ??
                      ref.watch(economyConfigProvider).powerups.giveAnswerMaxUses,
                  giveAnswerCost:
                      uiState.giveAnswerCost ??
                      ref.watch(economyConfigProvider).powerups.giveAnswerCost,
                  isUsingPowerup: uiState.isUsingPowerup,
                  userCoins: profile.coins,
                ),
              ],
              // Jokerler Ana Butonu (Bariyerin ve bulanıklığın üstünde, sağ üstte 40x40)
              Positioned(
                top: topPadding + AppDimens.space8,
                right: AppDimens.screenPaddingHorizontal,
                child: ExcludeFocus(
                  child: _PowerupMenuButton(
                    animation: _radialAnim,
                    isOpen: _isPowerupPanelOpen,
                    allUsed: allPowerupsUsed,
                    isLoading: uiState.isUsingPowerup,
                    onTap: _togglePowerupMenu,
                  ),
                ),
              ),
            ],

            // 6. Tur Sonu Ekranı
            if (uiState.isRoundEnded)
              const Positioned.fill(
                child: RoundEndView(),
              ),

            // 7. Maç Sonucu Ekranı
            if (uiState.isMatchFinished)
              const Positioned.fill(
                child: MatchEndView(),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildRadialMenuItems({
    required BuildContext context,
    required double cx,
    required double cy,
    required bool hasExtraTime,
    required bool hasGiveAnswer,
    required bool isMyTurn,
    required int extraTimeRemainingUses,
    required int extraTimeCost,
    required int extraTimeSeconds,
    required int giveAnswerRemainingUses,
    required int giveAnswerCost,
    required bool isUsingPowerup,
    required int userCoins,
  }) {
    final screenWidth = MediaQuery.sizeOf(context).width;

    const radius = 74.0;

    // Buton 1 (Süre): Doğrudan aşağı (90°)
    const angleSure = 90.0 * (math.pi / 180.0);
    final targetX1 = cx + radius * math.cos(angleSure);
    final targetY1 = cy + radius * math.sin(angleSure);

    // Buton 2 (Cevap Ver): Sol-aşağı (142°)
    const angleCevapVer = 142.0 * (math.pi / 180.0);
    final targetX2 = cx + radius * math.cos(angleCevapVer);
    final targetY2 = cy + radius * math.sin(angleCevapVer);

    return [
      if (hasExtraTime)
        AnimatedBuilder(
          animation: _radialAnim,
          builder: (context, _) {
            final t = _radialAnim.value;
            final currentX = cx + (targetX1 - cx) * t;
            final currentY = cy + (targetY1 - cy) * t;
            final rightOffset = screenWidth - currentX;

            return Positioned(
              right: rightOffset - 26.0,
              top: currentY - 26.0,
              child: Transform.scale(
                scale: t,
                child: Opacity(
                  opacity: t.clamp(0.0, 1.0),
                  child: ExcludeFocus(
                    child: _RadialPowerupItem(
                      title: AppStrings.extraTimePowerup,
                      cost: extraTimeCost,
                      icon: SvgPicture.asset(
                        'assets/icons/powerup_time.svg',
                        width: 28,
                        height: 28,
                      ),
                      isUsed: extraTimeRemainingUses <= 0,
                      isInteractive: extraTimeRemainingUses > 0 &&
                          isMyTurn &&
                          !isUsingPowerup &&
                          userCoins >= extraTimeCost,
                      hasEnoughCoins: userCoins >= extraTimeCost,
                      isLoading: isUsingPowerup,
                      onTap: () {
                        _closePowerupMenu(immediate: true);
                        ref.read(activeMatchSessionProvider).useExtraTime();
                      },
                      onInsufficientCoins: (cost) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              AppStrings.notEnoughCoinsForExtraTime(cost),
                            ),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      },
                      notMyTurnMessage: AppStrings.notYourTurnPowerup,
                      semanticLabel: extraTimeRemainingUses <= 0
                          ? '${AppStrings.extraTimePowerup} jokeri, ${AppStrings.extraTimeUsed}'
                          : '${AppStrings.extraTimePowerup} jokeri, $extraTimeCost jeton',
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      if (hasGiveAnswer)
        AnimatedBuilder(
          animation: _radialAnim,
          builder: (context, _) {
            final t = _radialAnim.value;
            final currentX = cx + (targetX2 - cx) * t;
            final currentY = cy + (targetY2 - cy) * t;
            final rightOffset = screenWidth - currentX;

            return Positioned(
              right: rightOffset - 26.0,
              top: currentY - 26.0,
              child: Transform.scale(
                scale: t,
                child: Opacity(
                  opacity: t.clamp(0.0, 1.0),
                  child: ExcludeFocus(
                    child: _RadialPowerupItem(
                      title: AppStrings.giveAnswerPowerup,
                      cost: giveAnswerCost,
                      icon: SvgPicture.asset(
                        'assets/icons/powerup_auto_answer.svg',
                        width: 28,
                        height: 28,
                      ),
                      isUsed: giveAnswerRemainingUses <= 0,
                      isInteractive: giveAnswerRemainingUses > 0 &&
                          isMyTurn &&
                          !isUsingPowerup &&
                          userCoins >= giveAnswerCost,
                      hasEnoughCoins: userCoins >= giveAnswerCost,
                      isLoading: isUsingPowerup,
                      onTap: () {
                        _closePowerupMenu(immediate: true);
                        _inputController.clear();
                        ref.read(activeMatchSessionProvider).useGiveAnswer();
                      },
                      onInsufficientCoins: (cost) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              AppStrings.notEnoughCoinsForGiveAnswer(cost),
                            ),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      },
                      notMyTurnMessage: AppStrings.notYourTurnGiveAnswer,
                      semanticLabel: giveAnswerRemainingUses <= 0
                          ? '${AppStrings.giveAnswerPowerup} jokeri, ${AppStrings.giveAnswerUsed}'
                          : '${AppStrings.giveAnswerPowerup} jokeri, $giveAnswerCost jeton',
                    ),
                  ),
                ),
              ),
            );
          },
        ),
    ];
  }
}

/// 200 ms aşağıdan yukarı kayarak giren cevap balonu
class _AnimatedBubble extends StatefulWidget {
  final String text;
  final bool isMe;
  final bool isRejected;
  final bool showTail;
  final bool viaPowerup;
  final bool isHighlighted;

  const _AnimatedBubble({
    super.key,
    required this.text,
    required this.isMe,
    this.isRejected = false,
    this.showTail = true,
    this.viaPowerup = false,
    this.isHighlighted = false,
  });

  @override
  State<_AnimatedBubble> createState() => _AnimatedBubbleState();
}

class _AnimatedBubbleState extends State<_AnimatedBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;
  late final Animation<Offset> _offsetAnim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    )..forward();

    _offsetAnim = Tween<Offset>(
      begin: const Offset(0, 0.4),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOut,
    ));
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: _offsetAnim,
      child: AnswerBubble(
        text: widget.text,
        isMe: widget.isMe,
        isRejected: widget.isRejected,
        showTail: widget.showTail,
        viaPowerup: widget.viaPowerup,
        isHighlighted: widget.isHighlighted,
      ),
    );
  }
}

/// Joker ana butonu SVG ikonu yolu ve boyutu (~26 dp)
const String kPowerupMenuSvgPath = 'assets/icons/powerup_menu.svg';
const double kPowerupMenuIconSize = 26.0;

/// Joker menüsü açılırken ana buton ikonunun hafif yana yatma açısı (~14° sağa)
const double kPowerupMenuTiltAngle = 14.0 * (math.pi / 180.0);

/// Kullanılmış joker ikonunu siyah-beyaz (gri tonlamalı) çizmek için ITU-R BT.709 matrisi
const List<double> kGrayscaleMatrix = <double>[
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0,      0,      0,      1, 0,
];

/// Joker menüsü açıldığında sağ üst köşedeki kademeli dairesel bulanıklık halkaları yarıçapları (dp)
/// En iç halka (112 dp) butonları ve dokunma hedeflerini tamamen içine alır.
/// Dış halkalar (120, 128, 136 dp) yumuşak geçiş bandını oluşturur.
const List<double> kPowerupBlurRadii = [136.0, 128.0, 120.0, 112.0];

/// Her bir halkanın blur sigma değeri. 4 halkanın merkezde üst üste binmesiyle
/// sqrt(4 * 2.0^2) = 4.0 sigma eşdeğeri toplam bulanıklık elde edilir.
const double kPowerupBlurRingSigma = 2.0;

/// Sağ üstteki küçük Jokerler menü butonu (~40 dp)
class _PowerupMenuButton extends StatelessWidget {
  final Animation<double> animation;
  final bool isOpen;
  final bool allUsed;
  final bool isLoading;
  final VoidCallback onTap;

  const _PowerupMenuButton({
    required this.animation,
    required this.isOpen,
    required this.allUsed,
    required this.isLoading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: AppStrings.powerups,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: isLoading ? null : onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: AppDimens.minTouchTarget,
            minHeight: AppDimens.minTouchTarget,
          ),
          child: Center(
            child: Opacity(
              opacity: allUsed ? 0.5 : 1.0,
              child: AnimatedBuilder(
                animation: animation,
                builder: (context, _) {
                  final t = animation.value;
                  return Transform.translate(
                    offset: Offset(0, 2.0 * t),
                    child: Container(
                      width: AppDimens.iconButtonSize,
                      height: AppDimens.iconButtonSize,
                      decoration: BoxDecoration(
                        color: Color.lerp(AppColors.card, AppColors.coin, t),
                        borderRadius: AppDimens.borderRadiusIconBtn,
                        border: Border.all(
                          color: AppColors.ink,
                          width: AppDimens.borderThin,
                        ),
                        boxShadow: t > 0.5
                            ? null
                            : const [
                                BoxShadow(
                                  color: AppColors.ink,
                                  offset: Offset(0, 2),
                                  blurRadius: 0,
                                ),
                              ],
                      ),
                      alignment: Alignment.center,
                      child: isLoading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.ink,
                              ),
                            )
                          : Transform.rotate(
                              angle: t * kPowerupMenuTiltAngle,
                              child: SvgPicture.asset(
                                kPowerupMenuSvgPath,
                                width: kPowerupMenuIconSize,
                                height: kPowerupMenuIconSize,
                              ),
                            ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Çeyrek radial menü üzerindeki yuvarlak joker butonu (sadece ikon + uzun basış ipucu)
class _RadialPowerupItem extends StatelessWidget {
  final String title;
  final int cost;
  final Widget icon;
  final bool isUsed;
  final bool isInteractive;
  final bool hasEnoughCoins;
  final bool isLoading;
  final VoidCallback onTap;
  final void Function(int cost) onInsufficientCoins;
  final String notMyTurnMessage;
  final String semanticLabel;

  const _RadialPowerupItem({
    required this.title,
    required this.cost,
    required this.icon,
    required this.isUsed,
    required this.isInteractive,
    required this.hasEnoughCoins,
    required this.isLoading,
    required this.onTap,
    required this.onInsufficientCoins,
    required this.notMyTurnMessage,
    required this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final circle = Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isUsed
            ? AppColors.surface
            : AppColors.card,
        border: Border.all(
          color: isUsed
              ? AppColors.ink.withValues(alpha: 0.3)
              : AppColors.ink,
          width: AppDimens.borderThin,
        ),
        boxShadow: isInteractive
            ? const [
                BoxShadow(
                  color: AppColors.ink,
                  offset: Offset(0, 2),
                  blurRadius: 0,
                ),
              ]
            : null,
      ),
      alignment: Alignment.center,
      child: isLoading
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.ink,
              ),
            )
          : (isUsed
              ? ColorFiltered(
                  colorFilter: const ColorFilter.matrix(kGrayscaleMatrix),
                  child: icon,
                )
              : icon),
    );

    final positionedCircle = isUsed
        ? Transform.translate(
            offset: const Offset(0, 2),
            child: circle,
          )
        : circle;

    Widget wrappedContent;
    if (isInteractive) {
      wrappedContent = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: positionedCircle,
      );
    } else if (isUsed || isLoading) {
      wrappedContent = Opacity(
        opacity: isUsed ? 0.85 : 0.7,
        child: positionedCircle,
      );
    } else if (!hasEnoughCoins) {
      wrappedContent = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onInsufficientCoins(cost),
        child: Opacity(
          opacity: 0.5,
          child: positionedCircle,
        ),
      );
    } else {
      wrappedContent = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(notMyTurnMessage),
              duration: const Duration(seconds: 1),
            ),
          );
        },
        child: Opacity(
          opacity: 0.5,
          child: positionedCircle,
        ),
      );
    }

    final tooltipMessage = '$title · $cost${AppStrings.coinSuffix}';

    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: ExcludeFocus(
        child: Tooltip(
          message: tooltipMessage,
          triggerMode: TooltipTriggerMode.longPress,
          waitDuration: Duration.zero,
          showDuration: const Duration(seconds: 2),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: 48,
              minHeight: 48,
            ),
            child: wrappedContent,
          ),
        ),
      ),
    );
  }
}
