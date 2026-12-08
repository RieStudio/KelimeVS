import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/objection/objection.dart';
import '../domain/objection/objection_repository.dart';

class LocalObjectionRepository implements ObjectionRepository {
  static const String _storageKey = 'kelimego_objections_v2';
  static const String _legacyStorageKey = 'kelimego_objections';
  static const int _maxStoredEntries = 500;

  final SharedPreferences? prefs;

  const LocalObjectionRepository({this.prefs});

  Future<SharedPreferences> _getPrefs() async {
    return prefs ?? await SharedPreferences.getInstance();
  }

  @override
  Future<Set<ObjectionKey>> loadAllKeys() async {
    final all = await _loadAll();
    return all.map((o) => o.key).toSet();
  }

  @override
  Future<void> add(Objection objection) async {
    final all = await _loadAll();

    // Aynı (questionId, normalizedWord, type) üçlüsüne ikinci kez eklenmesini önle
    final exists = all.any((o) => o.key == objection.key);
    if (exists) return;

    all.add(objection);
    if (all.length > _maxStoredEntries) {
      all.removeRange(0, all.length - _maxStoredEntries);
    }
    await _saveAll(all);
  }

  @override
  Future<void> cleanupOrphaned(Set<String> validMatchIds) async {
    // Yeni kimliksiz modelde itirazlar matchId'ye bağlı değildir;
    // eski v1 anahtarı kaldıysa temizlenir.
    final p = await _getPrefs();
    if (p.containsKey(_legacyStorageKey)) {
      await p.remove(_legacyStorageKey);
    }
  }

  @override
  Future<void> clear() async {
    final p = await _getPrefs();
    await p.remove(_storageKey);
    await p.remove(_legacyStorageKey);
  }

  Future<List<Objection>> _loadAll() async {
    final p = await _getPrefs();
    final jsonStr = p.getString(_storageKey);
    if (jsonStr == null || jsonStr.isEmpty) return [];

    try {
      final List<dynamic> decodedList = jsonDecode(jsonStr);
      final parsed = <Objection>[];
      for (final item in decodedList) {
        if (item is Map<String, dynamic>) {
          final obj = _objectionFromJson(item);
          if (obj != null) parsed.add(obj);
        }
      }
      return parsed;
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveAll(List<Objection> objections) async {
    final p = await _getPrefs();
    final encoded = jsonEncode(
      objections.map(_objectionToJson).toList(),
    );
    await p.setString(_storageKey, encoded);
  }

  static Map<String, dynamic> _objectionToJson(Objection o) {
    return {
      'questionId': o.questionId,
      'word': o.word,
      'normalizedWord': o.normalizedWord,
      'type': o.type.apiValue,
      'createdAtMs': o.createdAtMs,
    };
  }

  static Objection? _objectionFromJson(Map<String, dynamic> json) {
    final questionId = json['questionId'];
    final word = json['word'];
    final normalizedWord = json['normalizedWord'];
    final type = ObjectionType.fromApiValue(json['type'] as String?);
    final createdAtMs = json['createdAtMs'];
    if (questionId is! String ||
        word is! String ||
        type == null ||
        createdAtMs is! int) {
      return null;
    }
    return Objection(
      questionId: questionId,
      word: word,
      normalizedWord: normalizedWord is String ? normalizedWord : null,
      type: type,
      createdAtMs: createdAtMs,
    );
  }
}
