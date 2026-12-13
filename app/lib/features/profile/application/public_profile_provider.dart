import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_notifier.dart';
import '../../auth/data/auth_repository.dart';
import '../../game/domain/bot/bot_profile_generator.dart';
import '../data/local_bot_block_repository.dart';
import '../data/public_profile_api_client.dart';
import '../domain/public_profile_model.dart';
import 'blocked_users_notifier.dart';

final publicProfileApiClientProvider =
    Provider<PublicProfileApiClient>((ref) {
  final onDeleted = ref.watch(accountDeletedHandlerProvider);
  return HttpPublicProfileApiClient(onAccountDeleted: onDeleted);
});

final publicProfileProvider =
    FutureProvider.family<PublicProfile, String>((ref, uid) async {
  if (BotProfileGenerator.isBotProfileUid(uid)) {
    final botName = BotProfileGenerator.botNameFromUid(uid) ?? 'M-1000';
    // Gerçek profil yükleme hissiyatıyla uyumlu çok kısa doğal gecikme
    await Future<void>.delayed(const Duration(milliseconds: 60));
    final isBlocked = await LocalBotBlockRepository.isBlocked(botName);
    return BotProfileGenerator.generate(botName, isBlocked: isBlocked);
  }

  final timer = Timer(const Duration(seconds: 60), () {
    ref.invalidateSelf();
  });
  ref.onDispose(() => timer.cancel());

  final client = ref.watch(publicProfileApiClientProvider);
  return client.getPublicProfile(uid);
});

class PublicProfileService {
  final Ref _ref;
  const PublicProfileService(this._ref);

  Future<String> blockUser(String uid) async {
    if (BotProfileGenerator.isBotProfileUid(uid)) {
      final botName = BotProfileGenerator.botNameFromUid(uid);
      if (botName != null) {
        await LocalBotBlockRepository.block(botName);
      }
      _ref.invalidate(publicProfileProvider(uid));
      _ref.invalidate(blockedUsersProvider);
      return 'local_${botName ?? ''}';
    }

    final client = _ref.read(publicProfileApiClientProvider);
    final blockId = await client.blockUser(uid);
    _ref.invalidate(publicProfileProvider(uid));
    _ref.invalidate(blockedUsersProvider);
    return blockId;
  }

  Future<void> unblockUser(String uid) async {
    if (BotProfileGenerator.isBotProfileUid(uid)) {
      final botName = BotProfileGenerator.botNameFromUid(uid);
      if (botName != null) {
        await LocalBotBlockRepository.unblock(botName);
      }
      _ref.invalidate(publicProfileProvider(uid));
      _ref.invalidate(blockedUsersProvider);
      return;
    }

    final client = _ref.read(publicProfileApiClientProvider);
    await client.unblockUser(uid);
    _ref.invalidate(publicProfileProvider(uid));
    _ref.invalidate(blockedUsersProvider);
  }

  Future<String> reportUser(
    String uid,
    String reason, {
    String? details,
  }) async {
    final client = _ref.read(publicProfileApiClientProvider);
    return client.reportUser(uid, reason, details: details);
  }
}

final publicProfileServiceProvider = Provider<PublicProfileService>((ref) {
  return PublicProfileService(ref);
});

final currentUserIdProvider = Provider<String?>((ref) {
  try {
    final repo = ref.watch(authRepositoryProvider);
    return repo.currentUser?.uid;
  } catch (_) {
    return null;
  }
});

final isCurrentUserProvider = Provider.family<bool, String?>((ref, uid) {
  if (uid == null || uid.isEmpty) return false;
  final currentUid = ref.watch(currentUserIdProvider);
  return currentUid != null && currentUid == uid;
});
