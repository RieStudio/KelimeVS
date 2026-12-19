import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/ads/ad_providers.dart';
import '../../../core/ads/ad_rewards_state.dart';
import '../../../core/ads/ad_service.dart';
import '../../../core/ads/widgets/rewarded_ad_button.dart';
import '../../../core/audio/feedback_provider.dart';
import '../../../core/audio/feedback_service.dart';
import '../../../core/config/ad_config.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/legal/ad_consent_guard.dart';
import '../../../core/legal/legal_consent_provider.dart';
import '../../../core/network/network_guard.dart';
import '../../../core/rewards/coin_pill_slide_overlay.dart';
import '../../../core/rewards/reward_flight_overlay.dart';
import '../../../core/rewards/reward_target_registry.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/opponent_name_sanitizer.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/coin_icon.dart';
import '../../../core/widgets/coin_pill.dart';
import '../../../core/widgets/energy_icon.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/match_result_icon.dart';
import '../../../core/widgets/secondary_button.dart';
import '../../achievements/application/achievement_notification_service.dart';
import '../../match_detail/presentation/match_detail_screen.dart';
import '../../match_request/application/match_requests_notifier.dart';
import '../../match_request/application/match_requests_providers.dart';
import '../../match_request/domain/match_request_models.dart';
import '../../match_request/domain/match_request_reducer.dart';
import '../../profile/application/profile_notifier.dart';
import '../../store/presentation/widgets/energy_depleted_bottom_sheet.dart';
import '../application/bot_rematch_controller.dart';
import '../application/match_end_rematch_state.dart';
import '../application/match_history_provider.dart';
import '../application/match_providers.dart';
import '../application/match_session.dart';
import '../domain/energy_breakdown.dart';
import '../domain/history/match_history_entry.dart';
import '../domain/reward_breakdown.dart';

/// DESIGN.md Bölüm 7: 5) Maç Sonu Ekranı
///
/// Sol üstte kapat (ana ekrana döner).
/// Ortada MatchResultIcon (kazandın: match_win.svg, kaybettin: match_lose.svg), başlık,
/// terk notu (varsa), skor ("Sen 2 – 1 Rakip"), jeton ödülü kartı.
/// Altta Rövanş eylem alanı ve "Maç Detayı" (ikincil buton).
class MatchEndView extends ConsumerStatefulWidget {
  const MatchEndView({super.key});

  @override
  ConsumerState<MatchEndView> createState() => _MatchEndViewState();
}

class _MatchEndViewState extends ConsumerState<MatchEndView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;
  late final Animation<double> _fadeAnim;

  BotRematchController? _botRematchController;
  InlineHandledRematchNotifier? _inlineHandledNotifier;
  bool _isOnline = false;
  String? _registeredOpponentUid;

  // Çevrim içi maç sonu durum yönetimi
  MatchEndRematchState? _terminalState;
  bool _hasSentOrAcceptedRematch = false;
  bool _isStarting = false;
  bool _awaitingResponseForSend = false;
  String? _lastActiveRequestId;
  Timer? _countdownTicker;
  final Set<String> _handledAchievementKeys = {};
  int? _winDoubleClaimedAmount;

  // Jeton/enerji hedef kaydı ve uçuş animasyonu durumu
  final GlobalKey _pillKey = GlobalKey();
  final GlobalKey _coinTargetKey = GlobalKey();
  final GlobalKey _energyTargetKey = GlobalKey();
  final GlobalKey _rewardCoinSourceKey = GlobalKey();
  final GlobalKey _rewardEnergySourceKey = GlobalKey();
  final GlobalKey _winDoubleSourceKey = GlobalKey();
  final Object _rewardTargetToken = Object();
  late final RewardTargetRegistry _targetRegistry;
  late final PendingVisualRewardNotifier _pendingNotifier;
  bool _matchRewardFlightScheduled = false;
  bool _matchRewardHeld = false;
  Timer? _disabledAnimRewardTimer;
  bool _pillSlideLaunched = false;
  Offset? _lastKnownRewardCoinSource;
  Offset? _lastKnownRewardEnergySource;
  Offset? _lastKnownWinDoubleSource;

  /// Rakip adını sanitize eder (ortak [OpponentNameSanitizer] sınıfını kullanır).
  static String _sanitizeOpponentName(String? raw, {String? opponentUid}) =>
      OpponentNameSanitizer.sanitize(raw, opponentUid: opponentUid);

  void _triggerAchievementsIfNeeded(List<String> achievements) {
    if (achievements.isEmpty) return;
    final uiState = ref.read(activeMatchUiStateProvider);
    final matchId = uiState.lastSavedMatch?.matchId ?? 'match';
    final dedupKey = '$matchId:${achievements.join(',')}';
    if (_handledAchievementKeys.contains(dedupKey)) return;
    _handledAchievementKeys.add(dedupKey);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(achievementNotificationProvider.notifier).showAll(
          achievements,
          initialDelay: const Duration(milliseconds: 600),
        );
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _targetRegistry = ref.read(rewardTargetRegistryProvider);
    _pendingNotifier = ref.read(pendingVisualRewardProvider.notifier);
    _targetRegistry.register(
      token: _rewardTargetToken,
      pillKey: _pillKey,
      coinKey: _coinTargetKey,
      energyKey: _energyTargetKey,
      isActive: () {
        if (!mounted) return false;
        final route = ModalRoute.of(context);
        return route == null || route.isCurrent;
      },
    );
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _fadeAnim = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOut,
    );
    _animController.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isOnline =
        ref.read(activeMatchSessionModeProvider) == MatchSessionMode.online;

    if (_isOnline) {
      _inlineHandledNotifier =
          ref.read(inlineHandledRematchOpponentUidProvider.notifier);
      final uiState = ref.read(activeMatchUiStateProvider);
      final oppUid = uiState.lastSavedMatch?.opponentUid;
      if (oppUid != null && oppUid.isNotEmpty && _registeredOpponentUid != oppUid) {
        _registeredOpponentUid = oppUid;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _inlineHandledNotifier?.setUid(oppUid);
          }
        });
      }
    } else if (_botRematchController == null) {
      final uiState = ref.read(activeMatchUiStateProvider);
      final isNormal =
          (uiState.lastSavedMatch?.endReason ?? MatchEndReason.normal) ==
              MatchEndReason.normal;
      _botRematchController = BotRematchController(isNormalEnd: isNormal);
      _botRematchController!.addListener(_onBotRematchChanged);
    }
  }

  void _launchCoinPillSlideIfNeeded() {
    if (_pillSlideLaunched || !mounted) return;
    final ctx = _pillKey.currentContext;
    Rect? startRect;
    if (ctx != null && ctx.mounted) {
      final ro = ctx.findRenderObject();
      if (ro is RenderBox && ro.attached && ro.hasSize && !ro.size.isEmpty) {
        final topLeft = ro.localToGlobal(Offset.zero);
        if (topLeft.dx.isFinite && topLeft.dy.isFinite) {
          startRect = topLeft & ro.size;
        }
      }
    }
    if (startRect == null) return;
    _pillSlideLaunched = true;
    CoinPillSlideOverlay.launch(
      context: context,
      targetRegistry: _targetRegistry,
      startRect: startRect,
      sourceToken: _rewardTargetToken,
    );
  }

  void _onBotRematchChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _disabledAnimRewardTimer?.cancel();
    _disabledAnimRewardTimer = null;
    _targetRegistry.unregister(_rewardTargetToken);
    _animController.dispose();
    _countdownTicker?.cancel();
    _countdownTicker = null;
    // Satır içi kayıt sızıntısını önlemek için kesinlikle sıfırla
    if (_registeredOpponentUid != null) {
      final notifier = _inlineHandledNotifier;
      Future.microtask(() => notifier?.clear());
      _registeredOpponentUid = null;
    }
    _botRematchController?.removeListener(_onBotRematchChanged);
    _botRematchController?.dispose();
    _botRematchController = null;
    super.dispose();
  }

  void _startCountdownTickerIfNeeded() {
    if (_countdownTicker != null) return;
    _countdownTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  void _stopCountdownTicker() {
    _countdownTicker?.cancel();
    _countdownTicker = null;
  }

  void _showEnergyDepletedSheet() {
    final profile = ref.read(profileProvider);
    final energy = profile.energy;
    if (energy == null) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EnergyDepletedBottomSheet(
        energy: energy,
        userCoins: profile.coins,
        serverNowMs: profile.serverNowMs,
      ),
    );
  }

  Future<void> _handleWinDoubleAd(String matchId, int fallbackAmount) async {
    if (!ensureNetworkConnected(context, ref)) return;
    if (!await ensureAdPreferenceSelected(context, ref)) return;
    if (!mounted) return;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    final pendingNotifier = _pendingNotifier;
    final targetRegistry = _targetRegistry;
    final capturedSource =
        RewardFlightOverlay.centerOfKey(_winDoubleSourceKey) ??
            _lastKnownWinDoubleSource ??
            _lastKnownRewardCoinSource;
    if (capturedSource != null) {
      _lastKnownWinDoubleSource = capturedSource;
    }

    final outcome = await ref
        .read(adRewardControllerProvider.notifier)
        .watchAndClaimPlacement(
          AdPlacement.winDouble,
          matchId: matchId,
          deferVisualReward: !disableAnimations,
        );
    if (outcome.status == RewardedClaimOutcomeStatus.granted) {
      final added =
          outcome.coinsAdded > 0 ? outcome.coinsAdded : fallbackAmount;
      if (added > 0) {
        RewardFlightOverlay.launch(
          overlay: overlay,
          pendingNotifier: pendingNotifier,
          targetRegistry: targetRegistry,
          coins: added,
          energy: 0,
          coinSourceResolver: () =>
              RewardFlightOverlay.centerOfKey(_winDoubleSourceKey),
          fallbackSourceOffset: capturedSource,
          duration: const Duration(milliseconds: 760),
          disableAnimations: disableAnimations,
          feedbackService: ref.read(feedbackServiceProvider),
        );
      }
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() => _winDoubleClaimedAmount = added);
    }
    if (!mounted) return;
    _showAdOutcomeSnackBar(outcome.message);
  }

  void _showAdOutcomeSnackBar(String message) {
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
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _handleAdNotReadyTap(AdService adService) async {
    if (!ref.read(legalConsentProvider).isAdPreferenceSelected) {
      final selected = await ensureAdPreferenceSelected(context, ref);
      if (!selected || !mounted) return;
    }
    final consent = ref.read(adConsentProvider);
    if (!consent.isSdkInitialized) {
      unawaited(ref.read(adConsentProvider.notifier).initialize());
    } else {
      unawaited(ref.read(adRewardControllerProvider.notifier).preloadIfReady());
      final status = adService.rewardedStatusListenable.value;
      if (AdConfig.isAdsEnabled &&
          AdConfig.rewardedAdUnitId.isNotEmpty &&
          status != AdRewardedLoadStatus.loading &&
          status != AdRewardedLoadStatus.ready) {
        unawaited(
          adService.preloadRewarded(adUnitId: AdConfig.rewardedAdUnitId),
        );
      }
    }
    _showAdOutcomeSnackBar(AppStrings.adRewardNotReady);
  }

  bool _ensureEnergyAvailable(bool isFriendly) {
    if (!_isOnline || isFriendly) return true;
    final profile = ref.read(profileProvider);
    final energy = profile.energy;
    if (energy != null && energy.enabled && energy.current < 1) {
      _showEnergyDepletedSheet();
      return false;
    }
    return true;
  }

  MatchEndRematchState _resolveRematchState({
    required bool isEligible,
    required String? opponentUid,
    required MatchRequestsState requestsState,
  }) {
    if (!_isOnline) {
      return _botRematchController?.state ??
          const MatchEndRematchUnavailable();
    }

    if (!isEligible || opponentUid == null || opponentUid.isEmpty) {
      _stopCountdownTicker();
      return const MatchEndRematchUnavailable();
    }

    if (_isStarting) {
      _stopCountdownTicker();
      return const MatchEndRematchStarting();
    }

    if (_terminalState != null) {
      _stopCountdownTicker();
      return _terminalState!;
    }

    // 1. Bu rakipten gelen bir rövanş isteği var mı?
    final incoming = requestsState.incoming;
    if (incoming != null &&
        incoming.origin == MatchRequestOrigin.rematch &&
        incoming.fromUid == opponentUid) {
      _startCountdownTickerIfNeeded();
      _lastActiveRequestId = incoming.id;
      return MatchEndRematchPendingReceived(
        secondsRemaining: incoming.calculateRemainingSeconds(),
        requestId: incoming.id,
      );
    }

    // 2. Bu rakibe gönderilmiş bekleyen bir rövanş isteği var mı?
    final outgoing = requestsState.outgoing;
    if (outgoing != null &&
        outgoing.origin == MatchRequestOrigin.rematch &&
        outgoing.toUid == opponentUid) {
      _startCountdownTickerIfNeeded();
      _lastActiveRequestId = outgoing.id;
      return MatchEndRematchPendingSent(
        secondsRemaining: outgoing.calculateRemainingSeconds(),
        requestId: outgoing.id,
      );
    }

    _stopCountdownTicker();

    // 3. Teklif önceden gönderildi/kabul edildiyse ve artık aktif istek yoksa
    // maç başına tek istek kuralı gereği rövanş butonu tekrar aktif olmaz.
    if (_hasSentOrAcceptedRematch) {
      return const MatchEndRematchUnavailable();
    }

    return const MatchEndRematchIdle();
  }

  @override
  Widget build(BuildContext context) {
    final uiState = ref.watch(activeMatchUiStateProvider);
    final matchState = uiState.matchState;

    final isWinner = matchState?.winnerId == 'me';
    final isForfeit = matchState?.endedBy == 'forfeit';

    final resolvedEndReason = uiState.lastSavedMatch?.endReason ??
        (isForfeit
            ? (isWinner ? MatchEndReason.rakipTerk : MatchEndReason.terk)
            : MatchEndReason.normal);

    final String? endNote;
    final Color endNoteColor;
    switch (resolvedEndReason) {
      case MatchEndReason.terk:
        endNote = AppStrings.youLeftMatch;
        endNoteColor = AppColors.dangerText;
      case MatchEndReason.baglantiKoptu:
        endNote = AppStrings.yourConnectionLost;
        endNoteColor = AppColors.dangerText;
      case MatchEndReason.rakipTerk:
        endNote = AppStrings.opponentLeftMatch;
        endNoteColor = AppColors.muted;
      case MatchEndReason.rakipBaglantiKoptu:
        endNote = AppStrings.opponentConnectionLost;
        endNoteColor = AppColors.muted;
      case MatchEndReason.normal:
        final lastRound = matchState?.roundHistory.isNotEmpty == true
            ? matchState!.roundHistory.last
            : (uiState.lastSavedMatch?.roundRecords.isNotEmpty == true
                ? uiState.lastSavedMatch!.roundRecords.last
                : null);
        final totalRounds = matchState?.totalRoundsPlayed ??
            uiState.lastSavedMatch?.roundRecords.length ??
            0;
        final maxTotal = matchState?.config.maxTotalRounds ?? 5;

        if (totalRounds >= maxTotal && lastRound?.winnerId == null) {
          endNote = AppStrings.reasonRoundLimitReached;
          endNoteColor = AppColors.muted;
        } else if (lastRound != null) {
          if (lastRound.winnerId == 'me') {
            endNote = AppStrings.reasonOpponentTimeout;
            endNoteColor = AppColors.muted;
          } else if (lastRound.winnerId != null) {
            endNote = AppStrings.reasonMyTimeout;
            endNoteColor = AppColors.dangerText;
          } else {
            endNote = null;
            endNoteColor = AppColors.muted;
          }
        } else {
          endNote = null;
          endNoteColor = AppColors.muted;
        }
    }

    final myScore = matchState?.scores['me'] ?? 0;
    final opponentScore = matchState?.scores['bot'] ?? 0;

    final lastMatch = uiState.lastSavedMatch;
    final rawOpponentName = (lastMatch?.opponentName.trim().isNotEmpty ?? false)
        ? lastMatch!.opponentName
        : uiState.opponentName;
    final opponentUid = lastMatch?.opponentUid;
    final opponentDisplayName =
        _sanitizeOpponentName(rawOpponentName, opponentUid: opponentUid);

    final MatchResultVariant resultVariant;
    final String title;
    final TextStyle titleStyle;

    if (isWinner) {
      resultVariant = MatchResultVariant.win;
      title = AppStrings.wonExclamation;
      titleStyle = AppTextStyles.largeResult;
    } else {
      resultVariant = MatchResultVariant.lose;
      title = AppStrings.lost;
      titleStyle = AppTextStyles.largeResultDanger;
    }

    final int? coinsAwarded = uiState.coinsAwarded;
    final RewardBreakdown? rewardBreakdown = uiState.rewardBreakdown;
    final EnergyBreakdown? energyBreakdown = uiState.energyBreakdown;
    final profileState = ref.watch(profileProvider);
    final pendingReward = ref.watch(pendingVisualRewardProvider);
    final List<String> unlockedAchievements = uiState.unlockedAchievements;
    if (unlockedAchievements.isNotEmpty) {
      _triggerAchievementsIfNeeded(unlockedAchievements);
    }
    final bool isFriendly = uiState.isFriendly ||
        (uiState.lastSavedMatch?.isFriendly ?? false);

    final bool disableAnimations = MediaQuery.disableAnimationsOf(context);
    final bool energyEnabled =
        profileState.energy != null && profileState.energy!.enabled;
    final int rawEnergyGained = (!isFriendly &&
            !uiState.isVoided &&
            !isForfeit &&
            energyBreakdown != null)
        ? (energyBreakdown.winRefund == 1 ? 1 : 0) +
            (energyBreakdown.breath == 1 ? 1 : 0)
        : 0;
    final int matchCoinsToFly = (!isFriendly &&
            !uiState.isVoided &&
            coinsAwarded != null &&
            coinsAwarded > 0)
        ? coinsAwarded
        : 0;
    final int matchEnergyToFly = energyEnabled ? rawEnergyGained : 0;
    final bool hasMatchRewardToFly =
        matchCoinsToFly > 0 || matchEnergyToFly > 0;
    final int resolvedCoinBaseline = uiState.preRewardCoins ??
        math.max(0, profileState.coins - matchCoinsToFly);
    final int? resolvedEnergyBaseline = energyEnabled
        ? (uiState.preRewardEnergy ??
            math.max(0, profileState.energy!.current - matchEnergyToFly))
        : null;

    if (hasMatchRewardToFly && !_matchRewardFlightScheduled) {
      _matchRewardFlightScheduled = true;
      if (disableAnimations) {
        _matchRewardHeld = true;
        _disabledAnimRewardTimer?.cancel();
        _disabledAnimRewardTimer = Timer(
          const Duration(milliseconds: 700),
          () {
            if (!mounted) return;
            final feedback = ref.read(feedbackServiceProvider);
            if (matchCoinsToFly > 0) {
              unawaited(feedback.play(GameSoundEvent.coin));
            }
            if (matchEnergyToFly > 0) {
              unawaited(feedback.play(GameSoundEvent.energy));
            }
          },
        );
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final animsDisabled = MediaQuery.disableAnimationsOf(context);
          if (animsDisabled) {
            _matchRewardHeld = true;
            return;
          }
          _lastKnownRewardCoinSource =
              RewardFlightOverlay.centerOfKey(_rewardCoinSourceKey);
          _lastKnownRewardEnergySource =
              RewardFlightOverlay.centerOfKey(_rewardEnergySourceKey) ??
                  _lastKnownRewardCoinSource;
          final pendingNotifier = _pendingNotifier;
          final targetRegistry = _targetRegistry;
          pendingNotifier.hold(
            coins: matchCoinsToFly,
            energy: matchEnergyToFly,
            coinBaseline: matchCoinsToFly > 0 ? resolvedCoinBaseline : null,
            energyBaseline:
                matchEnergyToFly > 0 ? resolvedEnergyBaseline : null,
          );
          _matchRewardHeld = true;
          RewardFlightOverlay.launch(
            context: context,
            pendingNotifier: pendingNotifier,
            targetRegistry: targetRegistry,
            coins: matchCoinsToFly,
            energy: matchEnergyToFly,
            coinSourceResolver: () =>
                RewardFlightOverlay.centerOfKey(_rewardCoinSourceKey),
            energySourceResolver: () =>
                RewardFlightOverlay.centerOfKey(_rewardEnergySourceKey),
            fallbackSourceOffset: _lastKnownRewardCoinSource,
            fallbackEnergySourceOffset: _lastKnownRewardEnergySource,
            initialDelay: const Duration(milliseconds: 480),
            duration: const Duration(milliseconds: 780),
            disableAnimations: animsDisabled,
          );
        });
      }
    }

    final int localPreHoldCoins =
        (!_matchRewardHeld && hasMatchRewardToFly && !disableAnimations)
            ? matchCoinsToFly
            : 0;
    final int localPreHoldEnergy =
        (!_matchRewardHeld && hasMatchRewardToFly && !disableAnimations)
            ? matchEnergyToFly
            : 0;
    final int displayedCoins = localPreHoldCoins > 0
        ? math.max(
            math.max(
              0,
              profileState.coins - pendingReward.coins - localPreHoldCoins,
            ),
            pendingReward.coinBaseline ?? resolvedCoinBaseline,
          )
        : pendingReward.displayedCoins(profileState.coins);
    final int? displayedEnergyCurrent = energyEnabled
        ? (localPreHoldEnergy > 0
            ? math.max(
                math.max(
                  0,
                  profileState.energy!.current -
                      pendingReward.energy -
                      localPreHoldEnergy,
                ),
                pendingReward.energyBaseline ?? resolvedEnergyBaseline ?? 0,
              )
            : pendingReward.displayedEnergy(profileState.energy!.current))
        : null;

    // Çevrim içi maç istekleri durum dinleyicisi
    final requestsState = ref.watch(matchRequestsProvider);

    ref.listen<MatchRequestsState>(matchRequestsProvider, (previous, current) {
      if (!_isOnline) return;

      final endStatus = current.lastEndStatus;
      if (endStatus != null && endStatus != previous?.lastEndStatus) {
        if (_lastActiveRequestId != null && endStatus.id == _lastActiveRequestId) {
          if (endStatus.status == MatchRequestEndStatus.declined) {
            setState(() {
              _terminalState = const MatchEndRematchDeclined();
            });
          } else if (endStatus.status == MatchRequestEndStatus.expired) {
            setState(() {
              _terminalState = const MatchEndRematchExpired();
            });
          } else if (endStatus.status == MatchRequestEndStatus.cancelled) {
            setState(() {
              _terminalState = const MatchEndRematchUnavailable();
            });
          }
        }
      }

      final error = current.lastError;
      if (error != null && error != previous?.lastError) {
        if (_awaitingResponseForSend) {
          _awaitingResponseForSend = false;
          if (error.code == MatchRequestErrorCode.noEnergy) {
            _showEnergyDepletedSheet();
            setState(() {
              _terminalState =
                  const MatchEndRematchError(MatchRequestErrorCode.noEnergy);
            });
          } else if (error.code == MatchRequestErrorCode.opponentNoEnergy) {
            setState(() {
              _terminalState =
                  const MatchEndRematchError(MatchRequestErrorCode.opponentNoEnergy);
            });
          } else if (error.code == MatchRequestErrorCode.unavailable ||
              error.code == MatchRequestErrorCode.offline ||
              error.code == MatchRequestErrorCode.requestsDisabled) {
            // Alıcı o an müsait değilse / offline / istekleri kapalıysa tek rövanş hakkı yanmaz, tekrar denenebilir
            _hasSentOrAcceptedRematch = false;
            setState(() {
              _terminalState = MatchEndRematchError(error.code);
            });
          } else if (error.code == MatchRequestErrorCode.cooldownActive) {
            _hasSentOrAcceptedRematch = false;
            setState(() {
              _terminalState = MatchEndRematchError(
                MatchRequestErrorCode.cooldownActive,
                retryAfterSec: error.retryAfterSec,
              );
            });
          } else if (error.code == MatchRequestErrorCode.rateLimited) {
            _hasSentOrAcceptedRematch = false;
            setState(() {
              _terminalState = const MatchEndRematchError(
                MatchRequestErrorCode.rateLimited,
              );
            });
          } else {
            setState(() {
              _terminalState = MatchEndRematchError(error.code);
            });
          }
        }
      }
    });

    final matchId = lastMatch?.matchId;
    final isEligible = uiState.rematchAvailable &&
        opponentUid != null &&
        opponentUid.trim().isNotEmpty;

    final rematchState = _resolveRematchState(
      isEligible: isEligible,
      opponentUid: opponentUid,
      requestsState: requestsState,
    );

    final Widget content = Container(
      color: AppColors.surface,
      width: double.infinity,
      height: double.infinity,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDimens.screenPaddingHorizontal,
                    vertical: AppDimens.space12,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // 1. Üst Çubuk (Sol üstte Kapat ikonu, sağ üst köşede CoinPill)
                      Row(
                        children: [
                          AppIconButton(
                            icon: AppIcons.close,
                            semanticLabel: AppStrings.close,
                            onTap: () {
                              Navigator.of(context)
                                  .popUntil((route) => route.isFirst);
                            },
                          ),
                          const Spacer(),
                          Flexible(
                            flex: 0,
                            child: ValueListenableBuilder<double?>(
                              valueListenable:
                                  _targetRegistry.pillSlideProgress,
                              builder: (context, slideProgress, child) {
                                final isSliding = slideProgress != null;
                                return ExcludeSemantics(
                                  excluding: isSliding,
                                  child: Opacity(
                                    opacity: isSliding ? 0.0 : 1.0,
                                    child: child,
                                  ),
                                );
                              },
                              child: KeyedSubtree(
                                key: _pillKey,
                                child: CoinPill(
                                  key: const Key('match_end_coin_pill'),
                                  amount: displayedCoins,
                                  energyCurrent: displayedEnergyCurrent,
                                  energyMax: profileState.energy?.max ??
                                      ref
                                          .watch(economyConfigProvider)
                                          .energy
                                          .max,
                                  coinTargetKey: _coinTargetKey,
                                  energyTargetKey: _energyTargetKey,
                                  coinPulseSeq: pendingReward.coinPulseSeq,
                                  energyPulseSeq: pendingReward.energyPulseSeq,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: AppDimens.space16),

                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [

                        // 2. Maç Sonu SVG İkonu (116 dp)
                        MatchResultIcon(
                          variant: resultVariant,
                        ),

                        const SizedBox(height: AppDimens.space12),

                        // 3. Başlık ("Kazandın!" / "Kaybettin")
                        Semantics(
                          header: true,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              title,
                              maxLines: 1,
                              style: titleStyle,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),

                        // 4. Terk / Bağlantı Notu (varsa)
                        if (endNote != null) ...[
                          const SizedBox(height: AppDimens.space6),
                          Text(
                            endNote,
                            style: AppTextStyles.secondaryText.copyWith(
                              color: endNoteColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],

                        const SizedBox(height: AppDimens.space16),

                        // 5. Skor ("Sen 2 – 1 Rakip" / "Sen 2 – 1 <RakipAdı>")
                        Semantics(
                          label:
                              'Skor: Sen $myScore, $opponentDisplayName $opponentScore',
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  AppStrings.you,
                                  style: AppTextStyles.questionText.copyWith(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: AppDimens.space8),
                                Text(
                                  '$myScore${AppStrings.scoreDash}$opponentScore',
                                  style: AppTextStyles.scoreSmall.copyWith(
                                    fontSize: 36,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: AppDimens.space8),
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth:
                                        MediaQuery.sizeOf(context).width * 0.35,
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      opponentDisplayName,
                                      maxLines: 1,
                                      style: AppTextStyles.questionText.copyWith(
                                        fontSize: 24,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // 6. Jeton Ödülü, Ödül Dökümü ve Sonraki Hedef
                        AnimatedSize(
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 300),
                          curve: Curves.easeOut,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!isFriendly && coinsAwarded != null) ...[
                                const SizedBox(height: AppDimens.space12),
                                _buildCoinRewardSection(
                                  coinsAwarded: coinsAwarded +
                                      (_winDoubleClaimedAmount ?? 0),
                                  rewardBreakdown: rewardBreakdown,
                                  energyBreakdown: energyBreakdown,
                                  isWinner: isWinner,
                                  isVoided: uiState.isVoided,
                                  isForfeit: isForfeit,
                                ),
                                _buildPostMatchAdOffer(
                                  profileState: profileState,
                                  rewardBreakdown: rewardBreakdown,
                                  matchId: matchId,
                                  isWinner: isWinner,
                                  isVoided: uiState.isVoided,
                                  isForfeit: isForfeit,
                                ),
                              ],
                            ],
                          ),
                        ),
                        ],
                      ),

                      const SizedBox(height: AppDimens.space16),

                      // 7. Eylem Alanı (Rövanş / Bekleme / Kabul-Red / Ana Sayfa)
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                        _buildRematchActionArea(
                          rematchState: rematchState,
                          opponentDisplayName: opponentDisplayName,
                          onOfferRematch: () {
                            if (_isOnline &&
                                !ensureNetworkConnected(context, ref)) {
                              return;
                            }
                            if (!_ensureEnergyAvailable(isFriendly)) return;

                            if (_isOnline) {
                              if (opponentUid == null || matchId == null) return;
                              setState(() {
                                _terminalState = null;
                              });
                              _hasSentOrAcceptedRematch = true;
                              _awaitingResponseForSend = true;
                              ref
                                  .read(matchRequestsProvider.notifier)
                                  .sendRematchRequest(
                                    toUid: opponentUid,
                                    matchId: matchId,
                                  );
                            } else {
                              _botRematchController?.offerRematch();
                            }
                          },
                          onCancelRematch: (requestId) {
                            if (_isOnline) {
                              if (requestId != null) {
                                ref
                                    .read(matchRequestsProvider.notifier)
                                    .cancel(requestId);
                              }
                              setState(() {
                                _terminalState =
                                    const MatchEndRematchUnavailable();
                              });
                            } else {
                              _botRematchController?.cancelRematch();
                            }
                          },
                          onAcceptRematch: (requestId) {
                            if (_isOnline &&
                                !ensureNetworkConnected(context, ref)) {
                              return;
                            }
                            if (!_ensureEnergyAvailable(isFriendly)) return;

                            if (_isOnline) {
                              setState(() {
                                _isStarting = true;
                                _hasSentOrAcceptedRematch = true;
                              });
                              ref
                                  .read(matchRequestsProvider.notifier)
                                  .accept(requestId);
                            }
                          },
                          onDeclineRematch: (requestId) {
                            if (_isOnline) {
                              setState(() {
                                _terminalState =
                                    const MatchEndRematchDeclined();
                              });
                              ref
                                  .read(matchRequestsProvider.notifier)
                                  .decline(requestId);
                            } else {
                              _botRematchController?.declineRematch();
                            }
                          },
                          onGoHome: () {
                            Navigator.of(context)
                                .popUntil((route) => route.isFirst);
                          },
                        ),

                        const SizedBox(height: AppDimens.space12),

                        SecondaryButton(
                          text: AppStrings.matchDetail,
                          onPressed: () async {
                            final last = ref
                                .read(activeMatchUiStateProvider)
                                .lastSavedMatch;
                            if (last != null) {
                              if (context.mounted) {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        MatchDetailScreen(match: last),
                                  ),
                                );
                              }
                              return;
                            }

                            // Fallback: geçmişten en son maçı al
                            final recent = await ref
                                .read(matchHistoryRepositoryProvider)
                                .loadRecent();
                            if (recent.isNotEmpty && context.mounted) {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      MatchDetailScreen(match: recent.first),
                                ),
                              );
                            }
                          },
                        ),

                        const SizedBox(height: AppDimens.space12),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );

    final body = disableAnimations
        ? content
        : FadeTransition(
            opacity: _fadeAnim,
            child: content,
          );

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _launchCoinPillSlideIfNeeded();
        }
      },
      child: body,
    );
  }

  Widget _buildRematchActionArea({
    required MatchEndRematchState rematchState,
    required String opponentDisplayName,
    required VoidCallback onOfferRematch,
    required void Function(String? requestId) onCancelRematch,
    required void Function(String requestId) onAcceptRematch,
    required void Function(String requestId) onDeclineRematch,
    required VoidCallback onGoHome,
  }) {
    if (rematchState is MatchEndRematchIdle) {
      return PrimaryButton(
        key: const Key('match_end_rematch_button'),
        text: AppStrings.rematchAction,
        onPressed: onOfferRematch,
      );
    }

    if (rematchState is MatchEndRematchPendingSent) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            container: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SvgPicture.asset(
                    'assets/icons/rematch.svg',
                    width: 20,
                    height: 20,
                    colorFilter: const ColorFilter.mode(
                      AppColors.primary,
                      BlendMode.srcIn,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    key: const Key('match_end_rematch_waiting_text'),
                    AppStrings.rematchWaiting(rematchState.secondsRemaining),
                    style: AppTextStyles.secondaryText.copyWith(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppDimens.space8),
          SecondaryButton.danger(
            key: const Key('match_end_rematch_cancel_button'),
            text: AppStrings.matchRequestCancel,
            onPressed: () => onCancelRematch(rematchState.requestId),
          ),
        ],
      );
    }

    if (rematchState is MatchEndRematchPendingReceived) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            container: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                AppStrings.rematchOfferedBy(opponentDisplayName),
                style: AppTextStyles.secondaryText.copyWith(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
          const SizedBox(height: AppDimens.space8),
          Row(
            children: [
              Expanded(
                child: SecondaryButton(
                  key: const Key('match_end_rematch_decline_button'),
                  text: AppStrings.rematchDecline,
                  onPressed: () => onDeclineRematch(rematchState.requestId),
                ),
              ),
              const SizedBox(width: AppDimens.space12),
              Expanded(
                child: PrimaryButton(
                  key: const Key('match_end_rematch_accept_button'),
                  text: AppStrings.rematchAccept(rematchState.secondsRemaining),
                  onPressed: () => onAcceptRematch(rematchState.requestId),
                ),
              ),
            ],
          ),
        ],
      );
    }

    if (rematchState is MatchEndRematchStarting) {
      return const PrimaryButton(
        key: Key('match_end_rematch_starting_button'),
        text: AppStrings.rematchStarting,
        onPressed: null,
      );
    }

    // Terminal veya unavailable durumları
    final String? infoText;
    final Color infoColor;

    if (rematchState is MatchEndRematchDeclined) {
      infoText = AppStrings.rematchDeclined;
      // "Rövanş reddedildi" metni KIRMIZI (AppColors.dangerText)
      infoColor = AppColors.dangerText;
    } else if (rematchState is MatchEndRematchExpired) {
      infoText = AppStrings.rematchExpired;
      infoColor = AppColors.muted;
    } else if (rematchState is MatchEndRematchUnavailableReason) {
      infoText = AppStrings.rematchUnavailable;
      infoColor = AppColors.muted;
    } else if (rematchState is MatchEndRematchError) {
      switch (rematchState.code) {
        case MatchRequestErrorCode.noEnergy:
          infoText = AppStrings.rematchNoEnergy;
          infoColor = AppColors.dangerText;
        case MatchRequestErrorCode.opponentNoEnergy:
          infoText = AppStrings.rematchOpponentNoEnergy;
          infoColor = AppColors.dangerText;
        case MatchRequestErrorCode.cooldownActive:
          final sec = rematchState.retryAfterSec ?? 45;
          infoText = AppStrings.matchRequestCooldownToast(sec);
          infoColor = AppColors.muted;
        case MatchRequestErrorCode.rateLimited:
          infoText = AppStrings.matchRequestRateLimitedToast;
          infoColor = AppColors.muted;
        case MatchRequestErrorCode.offline:
          infoText = AppStrings.rematchOffline;
          infoColor = AppColors.muted;
        case MatchRequestErrorCode.requestsDisabled:
          infoText = AppStrings.rematchRequestsDisabled;
          infoColor = AppColors.muted;
        case MatchRequestErrorCode.unavailable:
        case MatchRequestErrorCode.invalid:
          infoText = AppStrings.rematchUnavailable;
          infoColor = AppColors.muted;
      }
    } else {
      // MatchEndRematchUnavailable: üstte bilgi metni gösterilmez, sadece Ana Sayfa
      infoText = null;
      infoColor = AppColors.muted;
    }

    final bool canRetry = rematchState is MatchEndRematchUnavailableReason ||
        (rematchState is MatchEndRematchError &&
            (rematchState.code == MatchRequestErrorCode.offline ||
                rematchState.code == MatchRequestErrorCode.requestsDisabled ||
                rematchState.code == MatchRequestErrorCode.unavailable ||
                rematchState.code == MatchRequestErrorCode.cooldownActive ||
                rematchState.code == MatchRequestErrorCode.rateLimited));

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (infoText != null) ...[
          Semantics(
            container: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                infoText,
                style: AppTextStyles.secondaryText.copyWith(
                  color: infoColor,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
          const SizedBox(height: AppDimens.space8),
        ],
        if (canRetry)
          PrimaryButton(
            key: const Key('match_end_rematch_retry_button'),
            text: AppStrings.rematchAction,
            onPressed: onOfferRematch,
          )
        else
          PrimaryButton(
            key: const Key('match_end_home_button'),
            text: AppStrings.homeAction,
            onPressed: onGoHome,
          ),
      ],
    );
  }

  Widget _buildCoinRewardSection({
    required int coinsAwarded,
    required RewardBreakdown? rewardBreakdown,
    required EnergyBreakdown? energyBreakdown,
    required bool isWinner,
    required bool isVoided,
    required bool isForfeit,
  }) {
    final bool showBreakdown = !isVoided &&
        !isForfeit &&
        coinsAwarded > 0 &&
        rewardBreakdown != null &&
        rewardBreakdown.total > 0;

    final List<({String label, int amount})> breakdownRows = [];
    String? tempoNote;

    if (showBreakdown) {
      if (rewardBreakdown.base > 0) {
        breakdownRows.add((
          label: isWinner
              ? AppStrings.rewardBreakdownWin
              : AppStrings.rewardBreakdownLoss,
          amount: rewardBreakdown.base,
        ));
      }
      if (rewardBreakdown.firstWin > 0) {
        breakdownRows.add((
          label: AppStrings.rewardBreakdownFirstWin,
          amount: rewardBreakdown.firstWin,
        ));
      }
      if (rewardBreakdown.streak > 0) {
        breakdownRows.add((
          label: AppStrings.rewardBreakdownStreak,
          amount: rewardBreakdown.streak,
        ));
      }
      if (rewardBreakdown.comeback > 0) {
        breakdownRows.add((
          label: AppStrings.rewardBreakdownComeback,
          amount: rewardBreakdown.comeback,
        ));
      }

      if (rewardBreakdown.tempoPercent < 100) {
        tempoNote =
            AppStrings.rewardTempoReducedNote(rewardBreakdown.tempoPercent);
      }
    }

    final int energyGained = (!isVoided && !isForfeit && energyBreakdown != null)
        ? (energyBreakdown.winRefund == 1 ? 1 : 0) +
            (energyBreakdown.breath == 1 ? 1 : 0)
        : 0;

    final semanticParts = <String>[
      energyGained > 0
          ? '$coinsAwarded jeton ve $energyGained enerji kazandın'
          : 'Jeton ödülü: $coinsAwarded',
    ];
    for (final row in breakdownRows) {
      semanticParts.add('${row.label}: +${row.amount}');
    }
    if (tempoNote != null) semanticParts.add(tempoNote);

    final String totalCoinsText = coinsAwarded <= 0 ? '0' : '+$coinsAwarded';

    return Semantics(
      container: true,
      label: semanticParts.join(', '),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showBreakdown && breakdownRows.isNotEmpty) ...[
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Container(
                key: const Key('match_end_breakdown_card'),
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimens.space14,
                  vertical: AppDimens.space10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: AppDimens.borderRadiusListCard,
                  border: Border.all(
                    color: AppColors.mint,
                    width: AppDimens.borderThin,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (int i = 0; i < breakdownRows.length; i++) ...[
                      if (i > 0) const SizedBox(height: AppDimens.space4),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              breakdownRows[i].label,
                              style: AppTextStyles.secondaryText.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppDimens.space8),
                          Text(
                            AppStrings.rewardBreakdownAmount(
                              breakdownRows[i].amount,
                            ),
                            style: AppTextStyles.secondaryText.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(width: AppDimens.space4),
                          const CoinIcon(size: 20),
                        ],
                      ),
                    ],
                    if (tempoNote != null) ...[
                      const SizedBox(height: AppDimens.space6),
                      Text(
                        tempoNote,
                        style: AppTextStyles.secondaryText.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppDimens.space10),
          ],
          Container(
            key: const Key('match_end_total_reward_pill'),
            padding: const EdgeInsets.symmetric(
              horizontal: AppDimens.space20,
              vertical: AppDimens.space8,
            ),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: AppDimens.borderRadiusFull,
              border: Border.all(
                color: AppColors.mint,
                width: AppDimens.borderThin,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  KeyedSubtree(
                    key: _rewardCoinSourceKey,
                    child: const CoinIcon(size: 32),
                  ),
                  const SizedBox(width: AppDimens.space10),
                  Text(
                    totalCoinsText,
                    style: AppTextStyles.questionText.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  if (energyGained > 0) ...[
                    const SizedBox(width: AppDimens.space12),
                    Container(
                      width: 1,
                      height: 20,
                      color: AppColors.mint,
                    ),
                    const SizedBox(width: AppDimens.space10),
                    KeyedSubtree(
                      key: _rewardEnergySourceKey,
                      child: const EnergyIcon(
                        key: Key('match_end_reward_energy_icon'),
                        size: 32,
                      ),
                    ),
                    const SizedBox(width: AppDimens.space4),
                    Text(
                      '+$energyGained',
                      key: const Key('match_end_reward_energy_text'),
                      style: AppTextStyles.questionText.copyWith(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPostMatchAdOffer({
    required ProfileState profileState,
    required RewardBreakdown? rewardBreakdown,
    required String? matchId,
    required bool isWinner,
    required bool isVoided,
    required bool isForfeit,
  }) {
    if (isVoided || isForfeit || matchId == null || matchId.isEmpty) {
      return const SizedBox.shrink();
    }
    if (rewardBreakdown == null || rewardBreakdown.base <= 0) {
      return const SizedBox.shrink();
    }

    final adRewards = profileState.adRewards;
    if (!AdConfig.isAdsEnabled ||
        !adRewards.enabled ||
        !adRewards.isPlacementAware) {
      return const SizedBox.shrink();
    }

    final isOnline =
        ref.watch(networkStatusProvider).status != NetworkStatus.offline;
    final adService = ref.watch(adServiceProvider);
    final rewardState = ref.watch(adRewardControllerProvider);
    final isClaiming = rewardState.isClaiming;
    final cooldownEndLocalMs = rewardState.cooldownEndLocalMs;

    if (!isWinner) {
      return const SizedBox.shrink();
    }

    final canOfferWinDouble =
        adRewards.canClaimPlacement(AdPlacement.winDouble) ||
            _winDoubleClaimedAmount != null;
    if (!canOfferWinDouble) return const SizedBox.shrink();

    final doubleAmount = math.min(
      rewardBreakdown.base,
      adRewards.amounts.winDoubleMaxCoins,
    );
    if (doubleAmount <= 0) return const SizedBox.shrink();

    if (_winDoubleClaimedAmount != null) {
      return Padding(
        padding: const EdgeInsets.only(top: AppDimens.space12),
        child: Container(
          key: const Key('match_end_win_double_claimed'),
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimens.space16,
            vertical: AppDimens.space8,
          ),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: AppDimens.borderRadiusFull,
            border: Border.all(
              color: AppColors.mint,
              width: AppDimens.borderThin,
            ),
          ),
          child: Text(
            AppStrings.adWinDoubleClaimed(_winDoubleClaimedAmount!),
            style: AppTextStyles.secondaryText.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: AppDimens.space12),
      child: ValueListenableBuilder<AdRewardedLoadStatus>(
        valueListenable: adService.rewardedStatusListenable,
        builder: (context, loadStatus, _) {
          return KeyedSubtree(
            key: _winDoubleSourceKey,
            child: RewardedAdActionButton(
              buttonKey: const Key('match_end_win_double_button'),
              label: AppStrings.adWinDoubleButton(doubleAmount),
              trailingIcon: const CoinIcon(
                key: Key('match_end_win_double_coin_icon'),
                size: 18,
              ),
              remaining: adRewards.remainingFor(AdPlacement.winDouble),
              cap: adRewards.capFor(AdPlacement.winDouble),
              cooldownEndLocalMs: cooldownEndLocalMs,
              isOnline: isOnline,
              loadStatus: loadStatus,
              isClaiming: isClaiming,
              onPressed: () => _handleWinDoubleAd(matchId, doubleAmount),
              onOfflineTap: () => ensureNetworkConnected(context, ref),
              onNotReadyTap: () => _handleAdNotReadyTap(adService),
              onLimitReachedTap: () =>
                  _showAdOutcomeSnackBar(AppStrings.adRewardDailyLimitError),
            ),
          );
        },
      ),
    );
  }
}

