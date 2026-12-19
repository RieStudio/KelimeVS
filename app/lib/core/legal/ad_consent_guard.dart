import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/legal/presentation/ad_consent_screen.dart';
import 'legal_consent_provider.dart';

/// Ödüllü reklam başlatılmadan önce reklam kişiselleştirme tercihinin
/// seçilmiş olmasını garanti eder.
///
/// Tercih zaten seçiliyse hemen `true` döner.
/// Henüz seçilmemişse [AdConsentScreen] açar; kullanıcı seçim yaparsa
/// tercih kaydedilir, reklam SDK başlatılır/ön yüklenir ve `true` döner.
/// Kullanıcı geri çıkarsa `false` döner.
Future<bool> ensureAdPreferenceSelected(
  BuildContext context,
  WidgetRef ref,
) async {
  if (ref.read(legalConsentProvider).isAdPreferenceSelected) {
    return true;
  }
  final result = await Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(
      builder: (routeContext) => AdConsentScreen(
        allowBack: true,
        onSelected: (_) {
          if (Navigator.of(routeContext).canPop()) {
            Navigator.of(routeContext).pop(true);
          }
        },
      ),
    ),
  );
  return result == true && ref.read(legalConsentProvider).isAdPreferenceSelected;
}
