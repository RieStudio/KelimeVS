// Saf Dart - Flutter, Riverpod veya SharedPreferences bağımlılığı yoktur.

import 'objection.dart';

abstract interface class ObjectionRepository {
  Future<Set<ObjectionKey>> loadAllKeys();
  Future<void> add(Objection objection);
  Future<void> cleanupOrphaned(Set<String> validMatchIds);
  Future<void> clear();
}
