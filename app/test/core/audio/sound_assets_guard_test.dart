import 'dart:io';

import 'package:app/core/audio/feedback_service.dart';
import 'package:flutter_test/flutter_test.dart';

Directory _resolveAppRoot() {
  var dir = Directory.current.absolute;
  for (var i = 0; i < 6; i++) {
    final pubspec = File('${dir.path}${Platform.pathSeparator}pubspec.yaml');
    final soundsDir = Directory(
      '${dir.path}${Platform.pathSeparator}assets${Platform.pathSeparator}sounds',
    );
    if (pubspec.existsSync() && soundsDir.existsSync()) {
      return dir;
    }

    final nestedApp = Directory('${dir.path}${Platform.pathSeparator}app');
    final nestedPubspec = File(
      '${nestedApp.path}${Platform.pathSeparator}pubspec.yaml',
    );
    final nestedSounds = Directory(
      '${nestedApp.path}${Platform.pathSeparator}assets${Platform.pathSeparator}sounds',
    );
    if (nestedPubspec.existsSync() && nestedSounds.existsSync()) {
      return nestedApp;
    }

    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  fail(
    'app/ kök dizini bulunamadı (başlangıç: ${Directory.current.path}).',
  );
}

void main() {
  group('Ses Asset Koruma Testleri', () {
    test('kFeedbackEventConfigs her GameSoundEvent için kayıt içerir', () {
      for (final event in GameSoundEvent.values) {
        expect(
          kFeedbackEventConfigs.containsKey(event),
          isTrue,
          reason: '$event için kFeedbackEventConfigs kaydı eksik.',
        );
      }
    });

    test(
        'her GameSoundEvent asset dosyası diskte mevcut, boş değil ve <200 KB',
        () {
      const maxBytes = 200 * 1024;
      final appRoot = _resolveAppRoot();

      for (final event in GameSoundEvent.values) {
        final config = kFeedbackEventConfigs[event]!;
        final relativePath = 'assets/${config.soundAssetPath}';
        final file = File(
          '${appRoot.path}${Platform.pathSeparator}'
          '${relativePath.replaceAll('/', Platform.pathSeparator)}',
        );

        expect(
          file.existsSync(),
          isTrue,
          reason:
              'Eksik ses dosyası! Olay: $event, beklenen dosya: $relativePath '
              '(aranan yol: ${file.path})',
        );

        final sizeBytes = file.lengthSync();
        expect(
          sizeBytes,
          greaterThan(0),
          reason:
              'Boş ses dosyası! Olay: $event, dosya: $relativePath (0 bayt)',
        );
        expect(
          sizeBytes,
          lessThan(maxBytes),
          reason:
              'Ses dosyası çok büyük (>200 KB)! Olay: $event, '
              'dosya: $relativePath ($sizeBytes bayt)',
        );
      }
    });
  });
}
