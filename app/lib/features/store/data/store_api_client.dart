import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/server_config.dart';
import '../../../core/network/auth_http_executor.dart';
import '../../../core/strings/app_strings.dart';
import '../../auth/application/auth_notifier.dart';
import '../../online/data/auth_token_provider.dart';
import '../../profile/application/profile_notifier.dart';
import '../../profile/domain/energy_state.dart';
import '../domain/models/store_item.dart';

sealed class StorePurchaseResult {
  const StorePurchaseResult();
}

class StorePurchaseSuccess extends StorePurchaseResult {
  final int coins;
  final String itemId;
  const StorePurchaseSuccess({required this.coins, required this.itemId});
}

class StorePurchaseNotEnoughCoins extends StorePurchaseResult {
  final String message;
  const StorePurchaseNotEnoughCoins([
    this.message = AppStrings.insufficientCoins,
  ]);
}

class StorePurchaseAlreadyOwned extends StorePurchaseResult {
  final String message;
  const StorePurchaseAlreadyOwned([
    this.message = AppStrings.alreadyOwnedError,
  ]);
}

class StorePurchaseInvalidItem extends StorePurchaseResult {
  final String message;
  const StorePurchaseInvalidItem([this.message = AppStrings.storeGenericError]);
}

class StorePurchaseUnsupportedVersion extends StorePurchaseResult {
  final String message;
  const StorePurchaseUnsupportedVersion([
    this.message = AppStrings.storeUnsupportedClientVersion,
  ]);
}

class StorePurchaseNetworkError extends StorePurchaseResult {
  final String message;
  final Object? error;
  const StorePurchaseNetworkError([
    this.message = AppStrings.storeNetworkError,
    this.error,
  ]);
}

class StorePurchaseAccountDeleted extends StorePurchaseResult {
  const StorePurchaseAccountDeleted();
}

sealed class StoreEquipResult {
  const StoreEquipResult();
}

class StoreEquipSuccess extends StoreEquipResult {
  final String frameId;
  const StoreEquipSuccess(this.frameId);
}

class StoreEquipNotOwned extends StoreEquipResult {
  final String message;
  const StoreEquipNotOwned([this.message = AppStrings.itemNotOwnedError]);
}

class StoreEquipInvalidFrame extends StoreEquipResult {
  final String message;
  const StoreEquipInvalidFrame([
    this.message = AppStrings.storeInvalidFrameError,
  ]);
}

class StoreEquipNetworkError extends StoreEquipResult {
  final String message;
  final Object? error;
  const StoreEquipNetworkError([
    this.message = AppStrings.storeNetworkError,
    this.error,
  ]);
}

class StoreEquipAccountDeleted extends StoreEquipResult {
  const StoreEquipAccountDeleted();
}

sealed class StorePurchaseEnergyResult {
  const StorePurchaseEnergyResult();
}

class StorePurchaseEnergySuccess extends StorePurchaseEnergyResult {
  final int coins;
  final int energy;
  final int max;
  final int? nextEnergyAtMs;
  final int serverNowMs;
  final String pack;
  final int? coinPurchaseRemaining;
  final int? coinPurchaseCap;

  const StorePurchaseEnergySuccess({
    required this.coins,
    required this.energy,
    required this.max,
    required this.nextEnergyAtMs,
    required this.serverNowMs,
    required this.pack,
    this.coinPurchaseRemaining,
    this.coinPurchaseCap,
  });
}

class StorePurchaseEnergyNotEnoughCoins extends StorePurchaseEnergyResult {
  final String message;
  final int? coins;
  const StorePurchaseEnergyNotEnoughCoins([
    this.message = AppStrings.insufficientCoins,
    this.coins,
  ]);
}

class StorePurchaseEnergyFull extends StorePurchaseEnergyResult {
  final String message;
  const StorePurchaseEnergyFull([this.message = AppStrings.energyAlreadyFull]);
}

class StorePurchaseEnergyDisabled extends StorePurchaseEnergyResult {
  final String message;
  const StorePurchaseEnergyDisabled([this.message = AppStrings.energyDisabled]);
}

class StorePurchaseEnergyDailyLimitReached extends StorePurchaseEnergyResult {
  final String message;
  final int? coinPurchaseRemaining;
  final int? coinPurchaseCap;
  const StorePurchaseEnergyDailyLimitReached([
    this.message = AppStrings.energyDailyPurchaseLimitReached,
    this.coinPurchaseRemaining,
    this.coinPurchaseCap,
  ]);
}

class StorePurchaseEnergyNetworkError extends StorePurchaseEnergyResult {
  final String message;
  final Object? error;
  const StorePurchaseEnergyNetworkError([
    this.message = AppStrings.storeNetworkError,
    this.error,
  ]);
}

abstract interface class StoreApiClient {
  Future<StoreState?> getStore();
  Future<StorePurchaseResult> purchaseItem(String itemId);
  Future<StoreEquipResult> equipFrame(String frameId);
  Future<StorePurchaseEnergyResult> purchaseEnergy(String pack);
}

class HttpStoreApiClient implements StoreApiClient {
  final AuthTokenProvider authTokenProvider;
  final HttpClient Function()? clientFactory;
  final void Function()? onAccountDeleted;
  final int? fallbackMaxEnergy;

  const HttpStoreApiClient({
    required this.authTokenProvider,
    this.clientFactory,
    this.onAccountDeleted,
    this.fallbackMaxEnergy,
  });

  @override
  Future<StoreState?> getStore() async {
    final uri = Uri.parse(ServerConfig.storeUrl);

    try {
      final response = await AuthHttpExecutor.execute(
        authTokenProvider: authTokenProvider,
        uri: uri,
        method: 'GET',
        clientFactory: clientFactory,
      );

      if (response == null) return null;

      if (response.statusCode == 200) {
        final decoded = response.decodeJsonMap();
        final coins = (decoded['coins'] as num?)?.toInt() ?? 0;
        final equippedFrame = decoded['equippedFrame'] as String? ?? 'classic';
        final itemsList = (decoded['items'] as List<dynamic>? ?? [])
            .map((e) => StoreItem.fromJson(e as Map<String, dynamic>))
            .toList();
        final energyJson = decoded['energy'] as Map<String, dynamic>?;
        final energyState = energyJson != null
            ? EnergyState.fromJson(energyJson)
            : null;
        final serverNowMs = (decoded['serverNowMs'] as num?)?.toInt();
        return StoreState(
          coins: coins,
          equippedFrame: equippedFrame,
          items: itemsList,
          energy: energyState,
          serverNowMs: serverNowMs,
        );
      } else if (response.statusCode == 410) {
        onAccountDeleted?.call();
        return null;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<StorePurchaseResult> purchaseItem(String itemId) async {
    final uri = Uri.parse(ServerConfig.purchaseUrl);

    try {
      final response = await AuthHttpExecutor.execute(
        authTokenProvider: authTokenProvider,
        uri: uri,
        method: 'POST',
        clientFactory: clientFactory,
        jsonBody: {'itemId': itemId},
      );

      if (response == null) {
        return const StorePurchaseNetworkError();
      }

      if (response.statusCode == 200) {
        final decoded = response.decodeJsonMap();
        final coins = (decoded['coins'] as num?)?.toInt() ?? 0;
        return StorePurchaseSuccess(coins: coins, itemId: itemId);
      } else if (response.statusCode == 402) {
        return const StorePurchaseNotEnoughCoins();
      } else if (response.statusCode == 400) {
        try {
          final decoded = response.decodeJsonMap();
          final errCode = decoded['error'];
          if (errCode == 'already_owned') {
            return const StorePurchaseAlreadyOwned();
          }
          if (errCode == 'unsupported_client_version') {
            final msg = decoded['message'] as String?;
            return StorePurchaseUnsupportedVersion(
              msg ?? AppStrings.storeUnsupportedClientVersion,
            );
          }
        } catch (_) {}
        return const StorePurchaseInvalidItem();
      } else if (response.statusCode == 410) {
        onAccountDeleted?.call();
        return const StorePurchaseAccountDeleted();
      }
      return const StorePurchaseNetworkError();
    } catch (e) {
      return StorePurchaseNetworkError(AppStrings.storeNetworkError, e);
    }
  }

  @override
  Future<StoreEquipResult> equipFrame(String frameId) async {
    final uri = Uri.parse(ServerConfig.frameUrl);

    try {
      final response = await AuthHttpExecutor.execute(
        authTokenProvider: authTokenProvider,
        uri: uri,
        method: 'PUT',
        clientFactory: clientFactory,
        jsonBody: {'frameId': frameId, 'frame': frameId},
      );

      if (response == null) {
        return const StoreEquipNetworkError();
      }

      if (response.statusCode == 200) {
        return StoreEquipSuccess(frameId);
      } else if (response.statusCode == 400) {
        try {
          final decoded = response.decodeJsonMap();
          final errCode = decoded['error'];
          if (errCode == 'item_not_owned') {
            return const StoreEquipNotOwned();
          }
          if (errCode == 'invalid_frame') {
            return const StoreEquipInvalidFrame(
              AppStrings.storeInvalidFrameError,
            );
          }
          if (decoded['message'] is String &&
              (decoded['message'] as String).trim().isNotEmpty) {
            return StoreEquipInvalidFrame(decoded['message'] as String);
          }
        } catch (_) {}
        return const StoreEquipInvalidFrame();
      } else if (response.statusCode == 410) {
        onAccountDeleted?.call();
        return const StoreEquipAccountDeleted();
      } else if (response.statusCode >= 500) {
        return const StoreEquipNetworkError(AppStrings.storeServerError);
      }
      return const StoreEquipNetworkError();
    } catch (e) {
      return StoreEquipNetworkError(AppStrings.storeNetworkError, e);
    }
  }

  @override
  Future<StorePurchaseEnergyResult> purchaseEnergy(String pack) async {
    final uri = Uri.parse(ServerConfig.energyUrl);

    try {
      final response = await AuthHttpExecutor.execute(
        authTokenProvider: authTokenProvider,
        uri: uri,
        method: 'POST',
        clientFactory: clientFactory,
        jsonBody: {'pack': pack},
      );

      if (response == null) {
        return const StorePurchaseEnergyNetworkError();
      }

      if (response.statusCode == 200) {
        final decoded = response.decodeJsonMap();
        final rawCoinPurchase = decoded['coinPurchase'] is Map
            ? Map<String, dynamic>.from(decoded['coinPurchase'] as Map)
            : null;
        return StorePurchaseEnergySuccess(
          coins: (decoded['coins'] as num?)?.toInt() ?? 0,
          energy: (decoded['energy'] as num?)?.toInt() ?? 0,
          max:
              (decoded['max'] as num?)?.toInt() ??
              fallbackMaxEnergy ??
              EnergyState.defaultMax,
          nextEnergyAtMs: (decoded['nextEnergyAtMs'] as num?)?.toInt(),
          serverNowMs:
              (decoded['serverNowMs'] as num?)?.toInt() ??
              DateTime.now().millisecondsSinceEpoch,
          pack: decoded['pack'] as String? ?? pack,
          coinPurchaseRemaining:
              (rawCoinPurchase?['remainingToday'] as num?)?.toInt(),
          coinPurchaseCap: (rawCoinPurchase?['cap'] as num?)?.toInt(),
        );
      } else if (response.statusCode == 402) {
        final decoded = response.decodeJsonMap();
        final msg =
            decoded['message'] as String? ?? AppStrings.insufficientCoins;
        final coins = (decoded['coins'] as num?)?.toInt();
        return StorePurchaseEnergyNotEnoughCoins(msg, coins);
      } else if (response.statusCode == 429) {
        final decoded = response.decodeJsonMap();
        final msg = decoded['message'] as String? ??
            AppStrings.energyDailyPurchaseLimitReached;
        final rawCoinPurchase = decoded['coinPurchase'] is Map
            ? Map<String, dynamic>.from(decoded['coinPurchase'] as Map)
            : null;
        return StorePurchaseEnergyDailyLimitReached(
          msg,
          (rawCoinPurchase?['remainingToday'] as num?)?.toInt() ?? 0,
          (rawCoinPurchase?['cap'] as num?)?.toInt(),
        );
      } else if (response.statusCode == 400) {
        final decoded = response.decodeJsonMap();
        final error = decoded['error'] as String?;
        final msg = decoded['message'] as String?;
        if (error == 'energy_full') {
          return StorePurchaseEnergyFull(msg ?? AppStrings.energyAlreadyFull);
        }
        if (error == 'energy_disabled') {
          return StorePurchaseEnergyDisabled(msg ?? AppStrings.energyDisabled);
        }
        return StorePurchaseEnergyNetworkError(
          msg ?? AppStrings.storeGenericError,
        );
      } else if (response.statusCode == 410) {
        onAccountDeleted?.call();
        return const StorePurchaseEnergyNetworkError(AppStrings.accountDeleted);
      }
      return const StorePurchaseEnergyNetworkError();
    } catch (e) {
      return StorePurchaseEnergyNetworkError(AppStrings.storeNetworkError, e);
    }
  }
}

final storeApiClientProvider = Provider<StoreApiClient>((ref) {
  final onDeleted = ref.watch(accountDeletedHandlerProvider);
  final fallbackMaxEnergy = ref.watch(
    economyConfigProvider.select((e) => e.energy.max),
  );
  return HttpStoreApiClient(
    authTokenProvider: const FirebaseAuthTokenProvider(),
    onAccountDeleted: onDeleted,
    fallbackMaxEnergy: fallbackMaxEnergy,
  );
});
