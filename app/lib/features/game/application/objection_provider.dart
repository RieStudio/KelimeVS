import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_notifier.dart';
import '../data/local_objection_repository.dart';
import '../data/objection_api_client.dart';
import '../domain/objection/objection.dart';
import '../domain/objection/objection_repository.dart';

final objectionRepositoryProvider = Provider<ObjectionRepository>((ref) {
  return const LocalObjectionRepository();
});

final objectionApiClientProvider = Provider<ObjectionApiClient>((ref) {
  final onDeleted = ref.watch(accountDeletedHandlerProvider);
  return HttpObjectionApiClient(onAccountDeleted: onDeleted);
});

final submittedObjectionsProvider =
    FutureProvider<Set<ObjectionKey>>((ref) async {
  final repo = ref.watch(objectionRepositoryProvider);
  return repo.loadAllKeys();
});
