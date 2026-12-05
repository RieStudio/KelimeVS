import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../game/domain/bot/bot_profile_generator.dart';
import '../data/blocked_users_api_client.dart';
import '../data/local_bot_block_repository.dart';
import '../domain/blocked_user_model.dart';
import 'public_profile_provider.dart';

class BlockedUsersNotifier extends AsyncNotifier<List<BlockedUser>> {
  Future<List<BlockedUser>> _loadCombined() async {
    final client = ref.watch(blockedUsersApiClientProvider);
    final serverUsers = await client.getBlockedUsers();
    final localBots = await LocalBotBlockRepository.loadBlockedBots();
    final combined = [...serverUsers, ...localBots];
    combined.sort((a, b) => b.blockedAt.compareTo(a.blockedAt));
    return combined;
  }

  @override
  Future<List<BlockedUser>> build() async {
    return _loadCombined();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final client = ref.read(blockedUsersApiClientProvider);
      final serverUsers = await client.getBlockedUsers();
      final localBots = await LocalBotBlockRepository.loadBlockedBots();
      final combined = [...serverUsers, ...localBots];
      combined.sort((a, b) => b.blockedAt.compareTo(a.blockedAt));
      return combined;
    });
  }

  Future<bool> unblock(String id) async {
    if (BotProfileGenerator.isBotProfileUid(id)) {
      final botName = BotProfileGenerator.botNameFromUid(id);
      if (botName == null) return false;
      final success = await LocalBotBlockRepository.unblock(botName);
      if (success) {
        final current = state.value ?? [];
        state = AsyncData(current.where((u) => u.id != id).toList());
        ref.invalidate(publicProfileProvider(id));
        return true;
      }
      return false;
    }

    final client = ref.read(blockedUsersApiClientProvider);
    final success = await client.unblockUser(id);
    if (success) {
      final current = state.value ?? [];
      state = AsyncData(current.where((u) => u.id != id).toList());
      return true;
    }
    return false;
  }
}

final blockedUsersProvider =
    AsyncNotifierProvider.autoDispose<BlockedUsersNotifier, List<BlockedUser>>(() {
  return BlockedUsersNotifier();
});
