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
import '../../../core/config/ad_config.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/network/network_guard.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/opponent_name_sanitizer.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/coin_icon.dart';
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
import '../../profile/domain/economy_config.dart';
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
  String? _lossBreathClaimedText;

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

  void _onBotRematchChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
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
    final outcome = await ref
        .read(adRewardControllerProvider.notifier)
        .watchAndClaimPlacement(AdPlacement.winDouble, matchId: matchId);
    if (!mounted) return;
    if (outcome.status == RewardedClaimOutcomeStatus.granted) {
      HapticFeedback.lightImpact();
      final added =
          outcome.coinsAdded > 0 ? outcome.coinsAdded : fallbackAmount;
      setState(() => _winDoubleClaimedAmount = added);
    }
    _showAdOutcomeSnackBar(outcome.message);
  }

  Future<void> _handleLossBreathAd(
    String matchId,
    AdRewardKind kind,
  ) async {
    if (!ensureNetworkConnected(context, ref)) return;
    final outcome = await ref
        .read(adRewardControllerProvider.notifier)
        .watchAndClaimPlacement(
          AdPlacement.lossBreath,
          matchId: matchId,
          rewardKind: kind,
        );
    if (!mounted) return;
    if (outcome.status == RewardedClaimOutcomeStatus.granted) {
      HapticFeedback.lightImpact();
      final added = kind == AdRewardKind.energy
          ? outcome.energyAdded
          : outcome.coinsAdded;
      setState(() {
        _lossBreathClaimedText = added > 0
            ? AppStrings.adWinDoubleClaimed(added)
            : outcome.message;
      });
    }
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

  void _handleAdNotReadyTap(AdService adService) {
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
    final EconomyCoinsConfig coinsConfig = profileState.economyConfig.coins;
    final EconomyEnergyConfig energyConfig = profileState.economyConfig.energy;
    final List<String> unlockedAchievements = uiState.unlockedAchievements;
    if (unlockedAchievements.isNotEmpty) {
      _triggerAchievementsIfNeeded(unlockedAchievements);
    }
    final bool isFriendly = uiState.isFriendly ||
        (uiState.lastSavedMatch?.isFriendly ?? false);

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
                      // 1. Üst Çubuk (Sol üstte Kapat ikonu)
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
                                const SizedBox(height: AppDimens.space20),
                                _buildCoinRewardSection(
                                  coinsAwarded: coinsAwarded +
                                      (_winDoubleClaimedAmount ?? 0),
                                  rewardBreakdown: rewardBreakdown,
                                  energyBreakdown: energyBreakdown,
                                  coinsConfig: coinsConfig,
                                  energyConfig: energyConfig,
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

    final disableAnimations = MediaQuery.of(context).disableAnimations;
    final body = disableAnimations
        ? content
        : FadeTransition(
            opacity: _fadeAnim,
            child: content,
          );

    return PopScope(
      canPop: true,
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

  int _resolveNextMatchTempoPercent(
    RewardBreakdown breakdown,
    EconomyTempoConfig tempo,
  ) {
    final nextIndex = breakdown.matchIndexToday + 1;
    if (nextIndex <= tempo.fullMatches) return 100;
    if (nextIndex <= tempo.reducedMatches) return tempo.reducedPercent;
    return tempo.floorPercent;
  }

  Widget _buildCoinRewardSection({
    required int coinsAwarded,
    required RewardBreakdown? rewardBreakdown,
    required EnergyBreakdown? energyBreakdown,
    required EconomyCoinsConfig coinsConfig,
    required EconomyEnergyConfig energyConfig,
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
    String? dailyProgressText;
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
      } else if (rewardBreakdown.matchIndexToday > 0 &&
          rewardBreakdown.matchIndexToday <= coinsConfig.tempo.fullMatches) {
        dailyProgressText = AppStrings.rewardDailyFullProgress(
          rewardBreakdown.matchIndexToday,
          coinsConfig.tempo.fullMatches,
        );
      }
    }

    final List<String> energyChipTexts = [];
    if (!isVoided && !isForfeit && energyBreakdown != null) {
      if (energyBreakdown.winRefund == 1) {
        energyChipTexts.add(AppStrings.energyBreakdownWinRefund);
      }
      if (energyBreakdown.breath == 1) {
        energyChipTexts.add(AppStrings.energyBreakdownBreath);
      }
    }

    final List<String> goalLines = [];
    if (!isVoided && !isForfeit && rewardBreakdown != null) {
      final nextTempoPercent = _resolveNextMatchTempoPercent(
        rewardBreakdown,
        coinsConfig.tempo,
      );
      int scaledBonus(int rawBonus) =>
          (rawBonus * nextTempoPercent / 100).round();

      if (isWinner) {
        final streak = rewardBreakdown.streakAfter;
        if (streak != null) {
          if (streak < 3 && coinsConfig.streak3Bonus > 0) {
            final bonus = scaledBonus(coinsConfig.streak3Bonus);
            if (bonus > 0) {
              goalLines.add(AppStrings.rewardNextGoalStreak3(3 - streak, bonus));
            }
          } else if (streak >= 3 && streak < 5 && coinsConfig.streak5Bonus > 0) {
            final bonus = scaledBonus(coinsConfig.streak5Bonus);
            if (bonus > 0) {
              goalLines.add(AppStrings.rewardNextGoalStreak5(5 - streak, bonus));
            }
          }
        }
      } else {
        final lossStreak = rewardBreakdown.lossStreakAfter;
        if (lossStreak != null &&
            lossStreak >= coinsConfig.comebackMinLosses &&
            coinsConfig.comebackBonus > 0) {
          final bonus = scaledBonus(coinsConfig.comebackBonus);
          if (bonus > 0) {
            goalLines.add(AppStrings.rewardComebackNextWin(bonus));
          }
        }
      }
    }

    if (!isVoided &&
        !isForfeit &&
        isWinner &&
        energyBreakdown != null &&
        energyConfig.winRefundMatches.isNotEmpty) {
      final sortedTargets = [...energyConfig.winRefundMatches]..sort();
      for (final target in sortedTargets) {
        if (target > energyBreakdown.winsToday) {
          goalLines.add(
            AppStrings.rewardNextGoalEnergyRefund(
              target,
              target - energyBreakdown.winsToday,
            ),
          );
          break;
        }
      }
    }

    final visibleGoals = goalLines.take(2).toList();

    final semanticParts = <String>['Jeton ödülü: $coinsAwarded'];
    for (final row in breakdownRows) {
      semanticParts.add('${row.label}: +${row.amount}');
    }
    if (dailyProgressText != null) semanticParts.add(dailyProgressText);
    if (tempoNote != null) semanticParts.add(tempoNote);
    semanticParts.addAll(energyChipTexts);
    semanticParts.addAll(visibleGoals);

    return Semantics(
      container: true,
      label: semanticParts.join(', '),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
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
                  const CoinIcon(size: 32),
                  const SizedBox(width: AppDimens.space10),
                  Text(
                    AppStrings.coinReward(coinsAwarded),
                    style: AppTextStyles.questionText.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (showBreakdown && breakdownRows.isNotEmpty) ...[
            const SizedBox(height: AppDimens.space10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Container(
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
                    if (dailyProgressText != null) ...[
                      Text(
                        dailyProgressText,
                        style: AppTextStyles.secondaryText.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: AppDimens.space6),
                    ],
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
          ],
          if (energyChipTexts.isNotEmpty) ...[
            const SizedBox(height: AppDimens.space8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: AppDimens.space8,
              runSpacing: AppDimens.space6,
              children: energyChipTexts.map((chipText) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDimens.space12,
                    vertical: AppDimens.space6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: AppDimens.borderRadiusFull,
                    border: Border.all(
                      color: AppColors.mint,
                      width: AppDimens.borderThin,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const EnergyIcon(size: 16),
                      const SizedBox(width: AppDimens.space6),
                      Text(
                        chipText,
                        style: AppTextStyles.secondaryText.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
          if (visibleGoals.isNotEmpty) ...[
            const SizedBox(height: AppDimens.space8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (int i = 0; i < visibleGoals.length; i++) ...[
                    if (i > 0) const SizedBox(height: AppDimens.space4),
                    Text(
                      visibleGoals[i],
                      style: AppTextStyles.secondaryText.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
          ],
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

    if (isWinner) {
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
            return RewardedAdActionButton(
              buttonKey: const Key('match_end_win_double_button'),
              label: AppStrings.adWinDoubleButton(doubleAmount),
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
            );
          },
        ),
      );
    }

    // Normal yenilgi -> "Bir nefes" kartı
    final canOfferLossBreath =
        adRewards.canClaimPlacement(AdPlacement.lossBreath) ||
            _lossBreathClaimedText != null;
    if (!canOfferLossBreath) return const SizedBox.shrink();

    final isEnergyFull = profileState.energy?.isFull ?? false;

    return Padding(
      padding: const EdgeInsets.only(top: AppDimens.space12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: Container(
          key: const Key('match_end_loss_breath_card'),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimens.space14,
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                AppStrings.adLossBreathTitle,
                textAlign: TextAlign.center,
                style: AppTextStyles.secondaryText.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: AppDimens.space10),
              if (_lossBreathClaimedText != null)
                Text(
                  _lossBreathClaimedText!,
                  key: const Key('match_end_loss_breath_claimed'),
                  textAlign: TextAlign.center,
                  style: AppTextStyles.secondaryText.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                )
              else
                ValueListenableBuilder<AdRewardedLoadStatus>(
                  valueListenable: adService.rewardedStatusListenable,
                  builder: (context, loadStatus, _) {
                    return Wrap(
                      alignment: WrapAlignment.center,
                      spacing: AppDimens.space8,
                      runSpacing: AppDimens.space8,
                      children: [
                        RewardedAdActionButton(
                          buttonKey:
                              const Key('match_end_loss_breath_coins_button'),
                          label: AppStrings.adLossBreathCoinsButton(
                            adRewards.amounts.lossBreathCoins,
                          ),
                          remaining:
                              adRewards.remainingFor(AdPlacement.lossBreath),
                          cap: adRewards.capFor(AdPlacement.lossBreath),
                          cooldownEndLocalMs: cooldownEndLocalMs,
                          isOnline: isOnline,
                          loadStatus: loadStatus,
                          isClaiming: isClaiming,
                          onPressed: () => _handleLossBreathAd(
                            matchId,
                            AdRewardKind.coins,
                          ),
                          onOfflineTap: () =>
                              ensureNetworkConnected(context, ref),
                          onNotReadyTap: () => _handleAdNotReadyTap(adService),
                          onLimitReachedTap: () => _showAdOutcomeSnackBar(
                            AppStrings.adRewardDailyLimitError,
                          ),
                        ),
                        if (!isEnergyFull)
                          RewardedAdActionButton(
                            buttonKey: const Key(
                              'match_end_loss_breath_energy_button',
                            ),
                            label: AppStrings.adLossBreathEnergyButton(
                              adRewards.amounts.lossBreathEnergy,
                            ),
                            remaining:
                                adRewards.remainingFor(AdPlacement.lossBreath),
                            cap: adRewards.capFor(AdPlacement.lossBreath),
                            cooldownEndLocalMs: cooldownEndLocalMs,
                            isOnline: isOnline,
                            loadStatus: loadStatus,
                            isClaiming: isClaiming,
                            onPressed: () => _handleLossBreathAd(
                              matchId,
                              AdRewardKind.energy,
                            ),
                            onOfflineTap: () =>
                                ensureNetworkConnected(context, ref),
                            onNotReadyTap: () =>
                                _handleAdNotReadyTap(adService),
                            onLimitReachedTap: () => _showAdOutcomeSnackBar(
                              AppStrings.adRewardDailyLimitError,
                            ),
                          ),
                      ],
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

