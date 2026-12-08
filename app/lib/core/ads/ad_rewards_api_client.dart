import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../features/online/data/auth_token_provider.dart';
import '../../features/profile/domain/energy_state.dart';
import '../config/server_config.dart';
import '../network/auth_http_executor.dart';
import '../strings/app_strings.dart';
import 'ad_rewards_state.dart';

sealed class AdStartSessionResult {
  const AdStartSessionResult();
}

class AdStartSessionSuccess extends AdStartSessionResult {
  final String token;
  final int expiresAtMs;
  final AdPlacement placement;

  const AdStartSessionSuccess({
    required this.token,
    required this.expiresAtMs,
    required this.placement,
  });
}

class AdStartSessionTooSoon extends AdStartSessionResult {
  final int retryAfterSeconds;
  final int? nextClaimAtMs;
  final AdRewardsInfo? adRewards;

  const AdStartSessionTooSoon({
    required this.retryAfterSeconds,
    this.nextClaimAtMs,
    this.adRewards,
  });
}

class AdStartSessionDailyLimitReached extends AdStartSessionResult {
  final AdRewardsInfo? adRewards;
  const AdStartSessionDailyLimitReached({this.adRewards});
}

class AdStartSessionEnergyFull extends AdStartSessionResult {
  final AdRewardsInfo? adRewards;
  const AdStartSessionEnergyFull({this.adRewards});
}

class AdStartSessionAdsDisabled extends AdStartSessionResult {
  final AdRewardsInfo? adRewards;
  const AdStartSessionAdsDisabled({this.adRewards});
}

class AdStartSessionAccountDeleted extends AdStartSessionResult {
  const AdStartSessionAccountDeleted();
}

class AdStartSessionIneligible extends AdStartSessionResult {
  final String code;
  final String message;
  final AdRewardsInfo? adRewards;

  const AdStartSessionIneligible({
    required this.code,
    required this.message,
    this.adRewards,
  });
}

class AdStartSessionRetryableError extends AdStartSessionResult {
  final String message;
  const AdStartSessionRetryableError([this.message = AppStrings.networkError]);
}

sealed class AdRewardClaimResult {
  const AdRewardClaimResult();
}

class AdRewardClaimSuccess extends AdRewardClaimResult {
  final String type;
  final AdPlacement? placement;
  final bool granted;
  final bool alreadyProcessed;
  final int coins;
  final int coinsAdded;
  final int energyAdded;
  final EnergyState energy;
  final int remainingEnergy;
  final int remainingCoins;
  final int? nextClaimAtMs;
  final AdRewardsInfo? adRewards;

  const AdRewardClaimSuccess({
    required this.type,
    this.placement,
    required this.granted,
    required this.alreadyProcessed,
    required this.coins,
    this.coinsAdded = 0,
    this.energyAdded = 0,
    required this.energy,
    required this.remainingEnergy,
    required this.remainingCoins,
    this.nextClaimAtMs,
    this.adRewards,
  });
}

class AdRewardClaimTooEarly extends AdRewardClaimResult {
  final int retryAfterSeconds;
  const AdRewardClaimTooEarly({required this.retryAfterSeconds});
}

class AdRewardClaimSsvPending extends AdRewardClaimResult {
  final int retryAfterSeconds;
  const AdRewardClaimSsvPending({this.retryAfterSeconds = 2});
}

class AdRewardClaimTooSoon extends AdRewardClaimResult {
  final int retryAfterSeconds;
  final int? nextClaimAtMs;
  final AdRewardsInfo? adRewards;

  const AdRewardClaimTooSoon({
    required this.retryAfterSeconds,
    this.nextClaimAtMs,
    this.adRewards,
  });
}

class AdRewardClaimDailyLimitReached extends AdRewardClaimResult {
  final int remainingEnergy;
  final int remainingCoins;
  final AdRewardsInfo? adRewards;

  const AdRewardClaimDailyLimitReached({
    required this.remainingEnergy,
    required this.remainingCoins,
    this.adRewards,
  });
}

class AdRewardClaimEnergyFull extends AdRewardClaimResult {
  final AdRewardsInfo? adRewards;
  const AdRewardClaimEnergyFull({this.adRewards});
}

class AdRewardClaimAdsDisabled extends AdRewardClaimResult {
  final AdRewardsInfo? adRewards;
  const AdRewardClaimAdsDisabled({this.adRewards});
}

class AdRewardClaimAccountDeleted extends AdRewardClaimResult {
  const AdRewardClaimAccountDeleted();
}

class AdRewardClaimPermanentError extends AdRewardClaimResult {
  final String code;
  final String message;
  final AdRewardsInfo? adRewards;

  const AdRewardClaimPermanentError(
    this.code,
    this.message, {
    this.adRewards,
  });
}

class AdRewardClaimRetryableError extends AdRewardClaimResult {
  final String message;
  const AdRewardClaimRetryableError([this.message = AppStrings.networkError]);
}

abstract interface class AdRewardsApiClient {
  Future<AdStartSessionResult> startSession({
    required AdPlacement placement,
    String? matchId,
    AdRewardKind? rewardKind,
  });

  Future<AdRewardClaimResult> claimWithToken({
    required String token,
    AdRewardKind? rewardKind,
  });

  Future<AdRewardClaimResult> claimReward({
    required String type,
    required String claimId,
  });
}

class HttpAdRewardsApiClient implements AdRewardsApiClient {
  final AuthTokenProvider _authTokenProvider;
  final String _baseUrl;
  final HttpClient Function()? _clientFactory;
  final VoidCallback? _onAccountDeleted;

  HttpAdRewardsApiClient({
    required AuthTokenProvider authTokenProvider,
    String? baseUrl,
    HttpClient Function()? clientFactory,
    VoidCallback? onAccountDeleted,
  })  : _authTokenProvider = authTokenProvider,
        _baseUrl = baseUrl ?? ServerConfig.serverUrl,
        _clientFactory = clientFactory,
        _onAccountDeleted = onAccountDeleted;

  AdRewardsInfo? _parseAdRewards(Map<String, dynamic> map) {
    final raw = map['adRewards'];
    if (raw is! Map) return null;
    return AdRewardsInfo.fromJson(Map<String, dynamic>.from(raw));
  }

  @override
  Future<AdStartSessionResult> startSession({
    required AdPlacement placement,
    String? matchId,
    AdRewardKind? rewardKind,
  }) async {
    try {
      final uri = Uri.parse(
        ServerConfig.joinUrl(_baseUrl, ServerConfig.adsStartPath),
      );
      final body = <String, dynamic>{
        'placement': placement.wireName,
        if (matchId != null && matchId.isNotEmpty) 'matchId': matchId,
        if (rewardKind != null) 'rewardKind': rewardKind.wireName,
      };
      final response = await AuthHttpExecutor.execute(
        authTokenProvider: _authTokenProvider,
        uri: uri,
        method: 'POST',
        clientFactory: _clientFactory,
        jsonBody: body,
        timeout: const Duration(seconds: 8),
      );

      if (response == null) {
        return const AdStartSessionRetryableError(AppStrings.networkError);
      }

      if (response.statusCode == 200) {
        final data = response.decodeJsonMap();
        final token = data['token'] as String? ?? '';
        final expiresAtMs = (data['expiresAtMs'] as num?)?.toInt() ?? 0;
        final parsedPlacement =
            AdPlacement.fromWire(data['placement'] as String?) ?? placement;
        if (token.isEmpty || expiresAtMs <= 0) {
          return const AdStartSessionIneligible(
            code: 'invalid_response',
            message: AppStrings.adRewardGenericError,
          );
        }
        return AdStartSessionSuccess(
          token: token,
          expiresAtMs: expiresAtMs,
          placement: parsedPlacement,
        );
      }

      if (response.statusCode == 401 || response.statusCode >= 500) {
        if (response.statusCode == 503) {
          return const AdStartSessionAdsDisabled();
        }
        return const AdStartSessionRetryableError(AppStrings.networkError);
      }

      Map<String, dynamic> errMap = const {};
      try {
        errMap = response.decodeJsonMap();
      } catch (_) {}

      final errorCode = errMap['error'] as String? ?? '';
      final parsedAdRewards = _parseAdRewards(errMap);
      if (response.statusCode == 410 || errorCode == 'account_deleted') {
        _onAccountDeleted?.call();
        return const AdStartSessionAccountDeleted();
      }
      if (errorCode == 'ads_disabled') {
        return AdStartSessionAdsDisabled(adRewards: parsedAdRewards);
      }
      if (errorCode == 'energy_full') {
        return AdStartSessionEnergyFull(adRewards: parsedAdRewards);
      }
      if (errorCode == 'too_soon') {
        return AdStartSessionTooSoon(
          retryAfterSeconds: (errMap['retryAfterSeconds'] as num?)?.toInt() ?? 45,
          nextClaimAtMs: (errMap['nextClaimAtMs'] as num?)?.toInt(),
          adRewards: parsedAdRewards,
        );
      }
      if (errorCode == 'daily_limit_reached') {
        return AdStartSessionDailyLimitReached(adRewards: parsedAdRewards);
      }

      return AdStartSessionIneligible(
        code: errorCode,
        message: errMap['message'] as String? ?? AppStrings.adRewardGenericError,
        adRewards: parsedAdRewards,
      );
    } on TimeoutException {
      return const AdStartSessionRetryableError(AppStrings.networkError);
    } on SocketException {
      return const AdStartSessionRetryableError(AppStrings.networkError);
    } catch (_) {
      return const AdStartSessionRetryableError(AppStrings.networkError);
    }
  }

  @override
  Future<AdRewardClaimResult> claimWithToken({
    required String token,
    AdRewardKind? rewardKind,
  }) {
    return _postClaim({
      'token': token,
      if (rewardKind != null) 'rewardKind': rewardKind.wireName,
    }, fallbackType: '');
  }

  @override
  Future<AdRewardClaimResult> claimReward({
    required String type,
    required String claimId,
  }) {
    return _postClaim(
      {'type': type, 'claimId': claimId},
      fallbackType: type,
    );
  }

  Future<AdRewardClaimResult> _postClaim(
    Map<String, dynamic> body, {
    required String fallbackType,
  }) async {
    try {
      final uri = Uri.parse(
        ServerConfig.joinUrl(_baseUrl, ServerConfig.adsRewardPath),
      );
      final response = await AuthHttpExecutor.execute(
        authTokenProvider: _authTokenProvider,
        uri: uri,
        method: 'POST',
        clientFactory: _clientFactory,
        jsonBody: body,
        timeout: const Duration(seconds: 8),
      );

      if (response == null) {
        return const AdRewardClaimRetryableError(AppStrings.networkError);
      }

      if (response.statusCode == 200) {
        final data = response.decodeJsonMap();
        final energyMap = data['energy'] is Map
            ? Map<String, dynamic>.from(data['energy'] as Map)
            : const <String, dynamic>{};
        final remaining = data['remainingToday'] is Map
            ? Map<String, dynamic>.from(data['remainingToday'] as Map)
            : const <String, dynamic>{};
        final rewardMap = data['reward'] is Map
            ? Map<String, dynamic>.from(data['reward'] as Map)
            : const <String, dynamic>{};
        final placement = AdPlacement.fromWire(data['placement'] as String?);
        final parsedAdRewards = _parseAdRewards(data);

        return AdRewardClaimSuccess(
          type: data['type'] as String? ?? fallbackType,
          placement: placement,
          granted: data['granted'] == true,
          alreadyProcessed: data['alreadyProcessed'] == true,
          coins: (data['coins'] as num?)?.toInt() ?? 0,
          coinsAdded: (rewardMap['coins'] as num?)?.toInt() ?? 0,
          energyAdded: (rewardMap['energy'] as num?)?.toInt() ?? 0,
          energy: EnergyState.fromJson(energyMap),
          remainingEnergy: (remaining['energy'] as num?)?.toInt() ?? 0,
          remainingCoins: (remaining['coins'] as num?)?.toInt() ?? 0,
          nextClaimAtMs: (data['nextClaimAtMs'] as num?)?.toInt(),
          adRewards: parsedAdRewards,
        );
      }

      if (response.statusCode == 401 || response.statusCode >= 500) {
        if (response.statusCode == 503) {
          return const AdRewardClaimAdsDisabled();
        }
        return const AdRewardClaimRetryableError(AppStrings.networkError);
      }

      Map<String, dynamic> errMap = const {};
      try {
        errMap = response.decodeJsonMap();
      } catch (_) {}

      final errorCode = errMap['error'] as String? ?? '';
      final parsedAdRewards = _parseAdRewards(errMap);
      if (response.statusCode == 410 || errorCode == 'account_deleted') {
        _onAccountDeleted?.call();
        return const AdRewardClaimAccountDeleted();
      }
      if (errorCode == 'ssv_pending') {
        return AdRewardClaimSsvPending(
          retryAfterSeconds: (errMap['retryAfterSeconds'] as num?)?.toInt() ?? 2,
        );
      }
      if (errorCode == 'energy_full' ||
          (response.statusCode == 409 && errorCode != 'already_claimed')) {
        return AdRewardClaimEnergyFull(adRewards: parsedAdRewards);
      }
      if (errorCode == 'ads_disabled') {
        return AdRewardClaimAdsDisabled(adRewards: parsedAdRewards);
      }
      if (errorCode == 'too_early') {
        return AdRewardClaimTooEarly(
          retryAfterSeconds: (errMap['retryAfterSeconds'] as num?)?.toInt() ?? 2,
        );
      }
      if (errorCode == 'too_soon') {
        return AdRewardClaimTooSoon(
          retryAfterSeconds: (errMap['retryAfterSeconds'] as num?)?.toInt() ?? 45,
          nextClaimAtMs: (errMap['nextClaimAtMs'] as num?)?.toInt(),
          adRewards: parsedAdRewards,
        );
      }
      if (errorCode == 'daily_limit_reached') {
        final remaining = errMap['remainingToday'] is Map
            ? Map<String, dynamic>.from(errMap['remainingToday'] as Map)
            : const <String, dynamic>{};
        return AdRewardClaimDailyLimitReached(
          remainingEnergy: (remaining['energy'] as num?)?.toInt() ?? 0,
          remainingCoins: (remaining['coins'] as num?)?.toInt() ?? 0,
          adRewards: parsedAdRewards,
        );
      }

      return AdRewardClaimPermanentError(
        errorCode,
        errMap['message'] as String? ?? AppStrings.adRewardGenericError,
        adRewards: parsedAdRewards,
      );
    } on TimeoutException {
      return const AdRewardClaimRetryableError(AppStrings.networkError);
    } on SocketException {
      return const AdRewardClaimRetryableError(AppStrings.networkError);
    } catch (_) {
      return const AdRewardClaimRetryableError(AppStrings.networkError);
    }
  }
}
