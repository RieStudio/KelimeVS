import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/icons/app_icons.dart';
import '../../../../core/strings/app_strings.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/bot_avatar_resolver.dart';
import '../../../../core/utils/bot_frame_resolver.dart';
import '../../../../core/utils/display_name_resolver.dart';
import '../../profile/application/profile_notifier.dart';
import '../../profile/application/public_profile_provider.dart';
import '../../profile/presentation/public_profile_screen.dart';
import '../../../../core/widgets/answer_bubble.dart';
import '../../../../core/widgets/app_icon_button.dart';
import '../../../../core/widgets/player_avatar.dart';
import '../../../../core/widgets/result_badge.dart';
import '../../game/application/match_providers.dart';
import '../../game/application/objection_provider.dart';
import '../../game/data/objection_api_client.dart';
import '../../game/domain/attempt_text_sanitizer.dart';
import '../../game/domain/bot/bot_profile_generator.dart';
import '../../game/domain/history/match_history_entry.dart';
import '../../game/domain/match/match_events.dart';
import '../../game/domain/match/match_state.dart';
import '../../game/domain/objection/objection.dart';
import '../../game/domain/objection/suggestion_validator.dart';
import '../../game/domain/text_filter.dart';

enum RoundResultStatus {
  won,
  lost,
  draw,
  incomplete,
}

/// DESIGN.md Bölüm 7: 6) Maç Detayı Ekranı
///
/// docs/design/detail.png referansına birebir uygun:
/// - Üst bar: Geri ikonu + "Maç Detayı"
/// - Özet kartı: "Sen" avatarı, skor (Fredoka 42), ResultBadge, rakip avatar & adı
/// - Tur kartları: "TUR N", soru metni, ResultBadge, 200 ms rotasyonlu ok
/// - Açılış durumu: Tüm turlar kapalı gelir
/// - Kart içi: kronolojik cevap balonları (ben sağda, rakip solda)
/// - İtiraz kutusu: o turdaki son reddedilen denemem varsayılan seçili; wrong/nearMiss itiraz edilebilir
class MatchDetailScreen extends ConsumerStatefulWidget {
  final MatchHistoryEntry match;

  const MatchDetailScreen({
    super.key,
    required this.match,
  });

  @override
  ConsumerState<MatchDetailScreen> createState() => _MatchDetailScreenState();
}

class _MatchDetailScreenState extends ConsumerState<MatchDetailScreen> {
  final Set<int> _expandedRounds = {};
  final Map<int, int> _selectedAttempts = {};
  final Set<ObjectionKey> _localObjections = {};
  final Set<ObjectionKey> _submittingKeys = {};

  static RoundResultStatus _getRoundStatus(RoundRecord round) {
    if (round.reason == RoundEndReason.forfeit) {
      return RoundResultStatus.incomplete;
    }
    if (round.winnerId == 'me') {
      return RoundResultStatus.won;
    }
    if (round.winnerId != null) {
      return RoundResultStatus.lost;
    }
    return RoundResultStatus.draw;
  }

  static String _attemptWordForObjection(TurnAttempt attempt) {
    final source = attempt.resultType == AttemptResultType.correct
        ? (attempt.displayText ?? attempt.rawInput)
        : attempt.rawInput;
    return AttemptTextSanitizer.sanitize(source);
  }

  int? _getSelectedAttempt(int roundIndex, RoundRecord round) {
    if (_selectedAttempts.containsKey(roundIndex)) {
      final selected = _selectedAttempts[roundIndex];
      if (selected != null &&
          selected >= 0 &&
          selected < round.attempts.length &&
          _attemptWordForObjection(round.attempts[selected]).isNotEmpty) {
        return selected;
      }
    }
    // Varsayılan: o turdaki bana ait son reddedilen ve sanitize edildikten sonra boş olmayan deneme
    for (int j = round.attempts.length - 1; j >= 0; j--) {
      final a = round.attempts[j];
      if (a.playerId == 'me' &&
          a.resultType != AttemptResultType.correct &&
          AttemptTextSanitizer.sanitize(a.rawInput).isNotEmpty) {
        return j;
      }
    }
    return null;
  }

  void _toggleRound(int index) {
    setState(() {
      if (_expandedRounds.contains(index)) {
        _expandedRounds.remove(index);
      } else {
        _expandedRounds.add(index);
      }
    });
  }

  void _showFeedbackSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: AppTextStyles.bodyText.copyWith(
            color: AppColors.card,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: isError ? AppColors.dangerText : AppColors.ink,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<ObjectionSubmitResult> _submitObjection({
    required String questionId,
    required String word,
    required ObjectionType type,
    bool showSnackBarOnError = true,
  }) async {
    final cleanedQuestionId = questionId.trim();
    final cleanedWord = word.trim();
    if (cleanedQuestionId.isEmpty || cleanedWord.isEmpty) {
      return const ObjectionSubmitError(AppStrings.objectionNetworkError);
    }

    final key = ObjectionKey.fromRaw(
      questionId: cleanedQuestionId,
      word: cleanedWord,
      type: type,
    );

    if (_submittingKeys.contains(key)) {
      return const ObjectionSubmitError(AppStrings.objectionNetworkError);
    }

    setState(() {
      _submittingKeys.add(key);
    });

    try {
      final apiClient = ref.read(objectionApiClientProvider);
      final result = await apiClient.submitObjection(
        questionId: cleanedQuestionId,
        word: cleanedWord,
        type: type,
      );

      if (result is ObjectionSubmitSuccess) {
        final objection = Objection(
          questionId: cleanedQuestionId,
          word: cleanedWord,
          type: type,
          createdAtMs: DateTime.now().millisecondsSinceEpoch,
        );
        final repo = ref.read(objectionRepositoryProvider);
        await repo.add(objection);

        if (mounted) {
          setState(() {
            _localObjections.add(objection.key);
          });
        }
        ref.invalidate(submittedObjectionsProvider);
        _showFeedbackSnackBar(AppStrings.objectionThanks);
      } else if (result is ObjectionSubmitError && showSnackBarOnError) {
        _showFeedbackSnackBar(result.message, isError: true);
      }

      return result;
    } finally {
      if (mounted) {
        setState(() {
          _submittingKeys.remove(key);
        });
      }
    }
  }

  Future<void> _openSuggestionSheet({
    required String questionId,
    required String questionText,
    required Set<ObjectionKey> allObjections,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return _SuggestionSheetContent(
          questionId: questionId,
          questionText: questionText,
          isAlreadySubmitted: (key) =>
              allObjections.contains(key) || _localObjections.contains(key),
          onSubmit: (word) => _submitObjection(
            questionId: questionId,
            word: word,
            type: ObjectionType.suggestion,
            showSnackBarOnError: false,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final textFilter = ref.watch(textFilterProvider);
    final objectionsAsync = ref.watch(submittedObjectionsProvider);
    final savedObjections = objectionsAsync.asData?.value ?? const <ObjectionKey>{};
    final allObjections = {...savedObjections, ..._localObjections};

    final isWinner = widget.match.result == MatchResult.win;
    final isForfeit = widget.match.endType == MatchEndType.forfeit;

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: Column(
          children: [
            // 1. Üst Bar: Geri İkonu + "Maç Detayı"
            Padding(
              padding: const EdgeInsets.only(
                left: AppDimens.screenPaddingHorizontal,
                right: AppDimens.screenPaddingHorizontal,
                top: AppDimens.space16,
                bottom: AppDimens.space16,
              ),
              child: Row(
                children: [
                  AppIconButton(
                    icon: AppIcons.back,
                    semanticLabel: AppStrings.back,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Text(
                      AppStrings.matchDetail,
                      style: AppTextStyles.screenTitle,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(width: AppDimens.iconButtonSize),
                ],
              ),
            ),

            // 2. Özet Kartı
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppDimens.screenPaddingHorizontal,
              ),
              child: _buildSummaryCard(isWinner: isWinner, isForfeit: isForfeit),
            ),

            const SizedBox(height: AppDimens.space14),

            // 3. Tur Kartları Listesi (Kaydırma çubukları gizli)
            Expanded(
              child: ScrollConfiguration(
                behavior: const ScrollBehavior().copyWith(scrollbars: false),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppDimens.screenPaddingHorizontal,
                    0,
                    AppDimens.screenPaddingHorizontal,
                    AppDimens.space24,
                  ),
                  itemCount: widget.match.roundRecords.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: AppDimens.listSpacing),
                  itemBuilder: (context, index) {
                    final round = widget.match.roundRecords[index];
                    final questionText = widget.match.questionTextForRound(index);
                    final isExpanded = _expandedRounds.contains(index);
                    final selectedAttemptIndex = _getSelectedAttempt(index, round);

                    return _buildRoundCard(
                      roundIndex: index,
                      round: round,
                      questionText: questionText,
                      isExpanded: isExpanded,
                      selectedAttemptIndex: selectedAttemptIndex,
                      textFilter: textFilter,
                      allObjections: allObjections,
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCard({
    required bool isWinner,
    required bool isForfeit,
  }) {
    final myFrame = ref.watch(profileProvider).equippedFrame;
    final myAvatarId = ref.watch(profileProvider).avatarId;
    final myPhotoUrl = ref.watch(profileProvider).photoUrl;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimens.space20,
        vertical: AppDimens.space16,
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
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Sol: Benim avatarım ve "Sen"
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PlayerAvatar.selfMatch(
                name: AppStrings.you,
                frame: myFrame,
                avatarId: myAvatarId,
                photoUrl: myPhotoUrl,
                size: 54,
                includeFramePadding: true,
              ),
              const SizedBox(height: AppDimens.matchDetailNameGap),
              Text(
                AppStrings.you,
                style: AppTextStyles.playerName.copyWith(fontSize: 14),
              ),
            ],
          ),

          // Orta: Skor, ResultBadge ve Terk / Kopma Notu
          Expanded(
            child: () {
              final String? endNote;
              switch (widget.match.endReason) {
                case MatchEndReason.terk:
                  endNote = AppStrings.youLeftMatch;
                case MatchEndReason.baglantiKoptu:
                  endNote = AppStrings.yourConnectionLost;
                case MatchEndReason.rakipTerk:
                  endNote = AppStrings.opponentLeftMatch;
                case MatchEndReason.rakipBaglantiKoptu:
                  endNote = AppStrings.opponentConnectionLost;
                case MatchEndReason.normal:
                  endNote = null;
              }

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${widget.match.myScore} – ${widget.match.opponentScore}',
                    style: AppTextStyles.scoreMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppDimens.space6),
                  ResultBadge(
                    variant: isWinner
                        ? ResultBadgeVariant.won
                        : ResultBadgeVariant.lost,
                  ),
                  if (widget.match.isFriendly) ...[
                    const SizedBox(height: AppDimens.space4),
                    Text(
                      AppStrings.friendMatchNote,
                      style: AppTextStyles.secondaryText.copyWith(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  if (endNote != null) ...[
                    const SizedBox(height: AppDimens.space4),
                    Text(
                      endNote,
                      style: AppTextStyles.secondaryText.copyWith(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  if (widget.match.endReason == MatchEndReason.baglantiKoptu &&
                      !widget.match.isFinal) ...[
                    const SizedBox(height: AppDimens.space4),
                    Text(
                      AppStrings.scoreBeforeDisconnectNote,
                      style: AppTextStyles.secondaryText.copyWith(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              );
            }(),
          ),

          // Sağ: Rakip avatarı ve adı
          Builder(
            builder: (context) {
              final resolved = DisplayNameResolver.resolve(
                nickname: widget.match.opponentName,
                uid: widget.match.opponentUid,
              );
              final oppDisplayName = resolved == AppStrings.defaultPlayerName &&
                      widget.match.opponentName.trim().isEmpty &&
                      (widget.match.opponentUid == null ||
                          widget.match.opponentUid!.trim().isEmpty)
                  ? AppStrings.opponent
                  : resolved;
              final oppUid = widget.match.opponentUid;
              final isBot = widget.match.botlaOynandi;
              final isSelf = oppUid != null &&
                  oppUid.isNotEmpty &&
                  ref.read(isCurrentUserProvider(oppUid));
              final effectiveProfileUid = isBot
                  ? BotProfileGenerator.syntheticUid(oppDisplayName)
                  : oppUid;
              final canOpenProfile = effectiveProfileUid != null &&
                  effectiveProfileUid.trim().isNotEmpty &&
                  (isBot || !isSelf);

              final opponentColumn = Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PlayerAvatar.opponent(
                    name: oppDisplayName,
                    frame: isBot
                        ? BotFrameResolver.resolve(oppDisplayName)
                        : widget.match.opponentFrame,
                    avatarId: isBot
                        ? BotAvatarResolver.resolve(oppDisplayName)
                        : widget.match.opponentAvatarId,
                    photoUrl: isBot ? null : widget.match.opponentPhotoUrl,
                    size: 54,
                    includeFramePadding: true,
                  ),
                  const SizedBox(height: AppDimens.matchDetailNameGap),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 88),
                    child: canOpenProfile
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Flexible(
                                child: Text(
                                  oppDisplayName,
                                  style: AppTextStyles.playerName.copyWith(
                                    fontSize: 14,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                              const SizedBox(width: 2),
                              AppIcon(
                                AppIcons.arrowList,
                                size: 11,
                                color: AppColors.muted.withValues(alpha: 0.6),
                              ),
                            ],
                          )
                        : Text(
                            oppDisplayName,
                            style: AppTextStyles.playerName.copyWith(
                              fontSize: 14,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                          ),
                  ),
                ],
              );

              if (!canOpenProfile) {
                return opponentColumn;
              }

              return Semantics(
                button: true,
                label: AppStrings.openProfileSemantic(oppDisplayName),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => openPublicProfile(context, effectiveProfileUid),
                  child: opponentColumn,
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildRoundCard({
    required int roundIndex,
    required RoundRecord round,
    required String questionText,
    required bool isExpanded,
    required int? selectedAttemptIndex,
    required TextFilter textFilter,
    required Set<ObjectionKey> allObjections,
  }) {
    final status = _getRoundStatus(round);
    final String statusText;
    final Color statusColor;
    final String semanticStatus;

    switch (status) {
      case RoundResultStatus.won:
        statusText = AppStrings.roundLabelWon;
        statusColor = AppColors.primary;
        semanticStatus = AppStrings.won.toLowerCase();
        break;
      case RoundResultStatus.lost:
        statusText = AppStrings.roundLabelLost;
        statusColor = AppColors.dangerText;
        semanticStatus = AppStrings.lost.toLowerCase();
        break;
      case RoundResultStatus.draw:
        statusText = AppStrings.roundLabelDraw;
        statusColor = AppColors.muted;
        semanticStatus = AppStrings.draw.toLowerCase();
        break;
      case RoundResultStatus.incomplete:
        statusText = AppStrings.roundLabelIncomplete;
        statusColor = AppColors.muted;
        semanticStatus = AppStrings.incomplete.toLowerCase();
        break;
    }

    final questionId = round.questionId.trim();
    final hasQuestionId = questionId.isNotEmpty;

    final attempts = round.attempts;
    final validAttemptIndices = <int>[];
    for (int j = 0; j < attempts.length; j++) {
      if (_attemptWordForObjection(attempts[j]).isNotEmpty) {
        validAttemptIndices.add(j);
      }
    }

    final TurnAttempt? selectedAttempt = (selectedAttemptIndex != null &&
            selectedAttemptIndex >= 0 &&
            selectedAttemptIndex < attempts.length &&
            _attemptWordForObjection(attempts[selectedAttemptIndex]).isNotEmpty)
        ? attempts[selectedAttemptIndex]
        : null;

    final ObjectionKey? selectedObjectionKey;
    if (selectedAttempt != null && hasQuestionId) {
      final word = _attemptWordForObjection(selectedAttempt);
      if (selectedAttempt.resultType == AttemptResultType.correct) {
        selectedObjectionKey = ObjectionKey.fromRaw(
          questionId: questionId,
          word: word,
          type: ObjectionType.typoInAnswer,
        );
      } else if (selectedAttempt.resultType == AttemptResultType.wrong ||
          selectedAttempt.resultType == AttemptResultType.nearMiss) {
        selectedObjectionKey = ObjectionKey.fromRaw(
          questionId: questionId,
          word: word,
          type: ObjectionType.shouldAccept,
        );
      } else {
        selectedObjectionKey = null;
      }
    } else {
      selectedObjectionKey = null;
    }

    final isObjected =
        selectedObjectionKey != null && allObjections.contains(selectedObjectionKey);
    final isSubmitting =
        selectedObjectionKey != null && _submittingKeys.contains(selectedObjectionKey);

    return Semantics(
      label: '${AppStrings.roundUpperPrefix}${roundIndex + 1}, $semanticStatus, $questionText',
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: AppDimens.borderRadiusListCard,
          border: Border.all(
            color: AppColors.mint,
            width: AppDimens.borderThin,
          ),
        ),
        child: Column(
          children: [
            // Kart Başlığı (Dokunmayla açılır/kapanır)
            Semantics(
              button: true,
              expanded: isExpanded,
              label: '${AppStrings.roundUpperPrefix}${roundIndex + 1}, $semanticStatus, $questionText',
              child: InkWell(
                onTap: () => _toggleRound(roundIndex),
                borderRadius: AppDimens.borderRadiusListCard,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDimens.space16,
                    vertical: AppDimens.space14,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text:
                                        '${AppStrings.roundUpperPrefix}${roundIndex + 1}${AppStrings.dotSeparator}',
                                    style: AppTextStyles.sectionLabel,
                                  ),
                                  TextSpan(
                                    text: statusText,
                                    style: AppTextStyles.sectionLabel.copyWith(
                                      color: statusColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: AppDimens.space4),
                            Text(
                              questionText,
                              style: AppTextStyles.questionText,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppDimens.space12),
                      AnimatedRotation(
                        turns: isExpanded ? 0.25 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        child: const AppIcon(
                          AppIcons.arrowList,
                          size: 16,
                          color: AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Açık Kart İçeriği
            if (isExpanded) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppDimens.space16,
                  0,
                  AppDimens.space16,
                  AppDimens.space16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Divider(color: AppColors.mint, height: 1),
                    const SizedBox(height: AppDimens.space12),

                    if (validAttemptIndices.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppDimens.space12,
                        ),
                        child: Text(
                          AppStrings.noAttemptsInRound,
                          style: AppTextStyles.secondaryText.copyWith(fontSize: 12),
                          textAlign: TextAlign.center,
                        ),
                      )
                    else ...[
                      // Denemeler Listesi (Kronolojik, sadece temizlenmiş hali boş olmayanlar)
                      for (int i = 0; i < validAttemptIndices.length; i++) ...[
                        if (i > 0)
                          const SizedBox(height: AppDimens.bubbleSpacing),
                        _buildAttemptBubbleItem(
                          roundIndex: roundIndex,
                          attemptIndex: validAttemptIndices[i],
                          attempt: attempts[validAttemptIndices[i]],
                          isSelected: validAttemptIndices[i] == selectedAttemptIndex,
                          hasQuestionId: hasQuestionId,
                          textFilter: textFilter,
                          showTail: i == 0 ||
                              attempts[validAttemptIndices[i - 1]].playerId !=
                                  attempts[validAttemptIndices[i]].playerId,
                        ),
                      ],

                      // İtiraz / Yazım Hatası Kutusu (Seçili cevap için)
                      if (selectedAttempt != null) ...[
                        const SizedBox(height: AppDimens.space12),
                        _buildObjectionBox(
                          questionId: questionId,
                          hasQuestionId: hasQuestionId,
                          attempt: selectedAttempt,
                          isObjected: isObjected,
                          isSubmitting: isSubmitting,
                          textFilter: textFilter,
                        ),
                      ],
                    ],

                    // C) Soru Kartı: "Bir önerim var" eylemi (questionId varsa)
                    if (hasQuestionId) ...[
                      const SizedBox(height: AppDimens.space12),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Semantics(
                          button: true,
                          label: AppStrings.suggestionAction,
                          child: InkWell(
                            onTap: () => _openSuggestionSheet(
                              questionId: questionId,
                              questionText: questionText,
                              allObjections: allObjections,
                            ),
                            borderRadius: AppDimens.borderRadiusBadge,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppDimens.space10,
                                vertical: AppDimens.space6,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const AppIcon(
                                    AppIcons.lightbulb,
                                    size: 15,
                                    color: AppColors.primary,
                                  ),
                                  const SizedBox(width: AppDimens.space6),
                                  Text(
                                    AppStrings.suggestionAction,
                                    style: AppTextStyles.secondaryText.copyWith(
                                      color: AppColors.primary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAttemptBubbleItem({
    required int roundIndex,
    required int attemptIndex,
    required TurnAttempt attempt,
    required bool isSelected,
    required bool hasQuestionId,
    required TextFilter textFilter,
    bool showTail = true,
  }) {
    final isMe = attempt.playerId == 'me';
    final isCorrect = attempt.resultType == AttemptResultType.correct;
    final isRejected = !isCorrect;
    final sanitizedInput = _attemptWordForObjection(attempt);
    final displayText = textFilter.apply(sanitizedInput);

    // A) Tüm doğru cevaplar (rakip dahil) questionId varsa seçilebilir
    // B) Kendi reddedilen cevaplarım seçilebilir
    final canSelect = sanitizedInput.isNotEmpty &&
        ((isCorrect && hasQuestionId) || (isMe && isRejected));

    return AnswerBubble(
      text: displayText,
      isMe: isMe,
      isRejected: isRejected,
      isSelected: isSelected && canSelect,
      showTail: showTail,
      onTap: canSelect
          ? () {
              setState(() {
                _selectedAttempts[roundIndex] = attemptIndex;
              });
            }
          : null,
    );
  }

  Widget _buildObjectionBox({
    required String questionId,
    required bool hasQuestionId,
    required TurnAttempt attempt,
    required bool isObjected,
    required bool isSubmitting,
    required TextFilter textFilter,
  }) {
    // 1. Zaten söylenmiş cevap (itiraz linki yok)
    if (attempt.resultType == AttemptResultType.repeated) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: AppDimens.space16,
          vertical: AppDimens.space12,
        ),
        decoration: BoxDecoration(
          color: AppColors.dangerSurface,
          borderRadius: AppDimens.borderRadiusAlertBox,
          border: Border.all(
            color: AppColors.dangerSoft,
            width: AppDimens.borderThin,
          ),
        ),
        child: Text(
          AppStrings.alreadySaidNotice,
          style: AppTextStyles.bodyText.copyWith(
            color: AppColors.dangerDark,
            fontSize: 13,
          ),
        ),
      );
    }

    // questionId yoksa A ve B eylemleri gizlenir
    if (!hasQuestionId) {
      return const SizedBox.shrink();
    }

    final targetWord = _attemptWordForObjection(attempt);

    // 2. A) Doğru cevap balonu: yazım hatası bildirimi (typo_in_answer)
    if (attempt.resultType == AttemptResultType.correct) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: AppDimens.space16,
          vertical: AppDimens.space6,
        ),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppDimens.borderRadiusAlertBox,
          border: Border.all(
            color: AppColors.mint,
            width: AppDimens.borderThin,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                AppStrings.typoInAnswerPrompt,
                style: AppTextStyles.bodyText.copyWith(
                  color: AppColors.ink,
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(width: AppDimens.space10),
            if (isObjected)
              Text(
                AppStrings.objectionSent,
                style: AppTextStyles.bodyText.copyWith(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              )
            else
              Semantics(
                button: true,
                label: AppStrings.reportTypoAction,
                child: InkWell(
                  onTap: isSubmitting
                      ? null
                      : () => _submitObjection(
                            questionId: questionId,
                            word: targetWord,
                            type: ObjectionType.typoInAnswer,
                          ),
                  borderRadius: AppDimens.borderRadiusBadge,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: AppDimens.minTouchTarget,
                      minWidth: 48,
                    ),
                    child: Container(
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        AppStrings.reportTypoAction,
                        style: AppTextStyles.bodyText.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    // 3. B) wrong veya nearMiss: "Bu doğru sayılmalıydı" (should_accept)
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimens.space16,
        vertical: AppDimens.space6,
      ),
      decoration: BoxDecoration(
        color: AppColors.dangerSurface,
        borderRadius: AppDimens.borderRadiusAlertBox,
        border: Border.all(
          color: AppColors.dangerSoft,
          width: AppDimens.borderThin,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              AppStrings.objectionPrompt(textFilter.apply(attempt.rawInput)),
              style: AppTextStyles.bodyText.copyWith(
                color: AppColors.dangerDark,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(width: AppDimens.space10),
          if (isObjected)
            Text(
              AppStrings.objectionSent,
              style: AppTextStyles.bodyText.copyWith(
                color: AppColors.muted,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            )
          else
            Semantics(
              button: true,
              label: AppStrings.shouldAcceptAction,
              child: InkWell(
                onTap: isSubmitting
                    ? null
                    : () => _submitObjection(
                          questionId: questionId,
                          word: targetWord,
                          type: ObjectionType.shouldAccept,
                        ),
                borderRadius: AppDimens.borderRadiusBadge,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: AppDimens.minTouchTarget,
                    minWidth: 48,
                  ),
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      AppStrings.shouldAcceptAction,
                      style: AppTextStyles.bodyText.copyWith(
                        color: AppColors.dangerText,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SuggestionSheetContent extends StatefulWidget {
  final String questionId;
  final String questionText;
  final bool Function(ObjectionKey key) isAlreadySubmitted;
  final Future<ObjectionSubmitResult> Function(String word) onSubmit;

  const _SuggestionSheetContent({
    required this.questionId,
    required this.questionText,
    required this.isAlreadySubmitted,
    required this.onSubmit,
  });

  @override
  State<_SuggestionSheetContent> createState() => _SuggestionSheetContentState();
}

class _SuggestionSheetContentState extends State<_SuggestionSheetContent> {
  final TextEditingController _controller = TextEditingController();
  String? _errorText;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (_isSubmitting) return;
    final validation = SuggestionValidator.validate(_controller.text);
    if (!validation.isValid) {
      setState(() {
        _errorText = validation.errorMessage;
      });
      return;
    }

    final cleanedWord = validation.cleanedWord!;
    final key = ObjectionKey.fromRaw(
      questionId: widget.questionId,
      word: cleanedWord,
      type: ObjectionType.suggestion,
    );

    if (widget.isAlreadySubmitted(key)) {
      setState(() {
        _errorText = AppStrings.objectionAlreadySentError;
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorText = null;
    });

    final result = await widget.onSubmit(cleanedWord);
    if (!mounted) return;

    if (result is ObjectionSubmitSuccess) {
      Navigator.of(context).pop();
    } else if (result is ObjectionSubmitError) {
      setState(() {
        _isSubmitting = false;
        _errorText = result.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppDimens.space20,
        AppDimens.space16,
        AppDimens.space20,
        AppDimens.space20 + bottomInset,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const AppIcon(
                AppIcons.lightbulb,
                size: 20,
                color: AppColors.primary,
              ),
              const SizedBox(width: AppDimens.space8),
              Expanded(
                child: Text(
                  AppStrings.suggestionAction,
                  style: AppTextStyles.screenTitle.copyWith(fontSize: 18),
                ),
              ),
              IconButton(
                onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
                icon: const AppIcon(
                  AppIcons.close,
                  size: 18,
                  color: AppColors.muted,
                ),
                tooltip: AppStrings.close,
              ),
            ],
          ),
          const SizedBox(height: AppDimens.space4),
          Text(
            widget.questionText,
            style: AppTextStyles.secondaryText.copyWith(
              fontSize: 13,
              color: AppColors.muted,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: AppDimens.space12),
          TextField(
            controller: _controller,
            autofocus: true,
            enabled: !_isSubmitting,
            maxLines: 1,
            maxLength: SuggestionValidator.maxLength,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _handleSubmit(),
            onChanged: (_) {
              if (_errorText != null) {
                setState(() {
                  _errorText = null;
                });
              }
            },
            decoration: InputDecoration(
              hintText: AppStrings.suggestionHint,
              hintStyle: AppTextStyles.secondaryText.copyWith(
                color: AppColors.muted,
                fontSize: 14,
              ),
              filled: true,
              fillColor: AppColors.surface,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppDimens.space14,
                vertical: AppDimens.space12,
              ),
              border: OutlineInputBorder(
                borderRadius: AppDimens.borderRadiusAlertBox,
                borderSide: const BorderSide(
                  color: AppColors.mint,
                  width: AppDimens.borderThin,
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: AppDimens.borderRadiusAlertBox,
                borderSide: const BorderSide(
                  color: AppColors.mint,
                  width: AppDimens.borderThin,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: AppDimens.borderRadiusAlertBox,
                borderSide: const BorderSide(
                  color: AppColors.primary,
                  width: AppDimens.borderThick,
                ),
              ),
              errorText: _errorText,
            ),
          ),
          const SizedBox(height: AppDimens.space12),
          ElevatedButton(
            onPressed: _isSubmitting ? null : _handleSubmit,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.card,
              padding: const EdgeInsets.symmetric(
                vertical: AppDimens.space12,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: AppDimens.borderRadiusAlertBox,
              ),
              elevation: 0,
            ),
            child: Text(
              AppStrings.suggestionSubmit,
              style: AppTextStyles.bodyText.copyWith(
                color: AppColors.card,
                fontWeight: FontWeight.w800,
                fontSize: 15,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
