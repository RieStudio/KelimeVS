import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/app_colors.dart';

/// DESIGN.md Bölüm 5'teki SVG yol verilerini taşıyan model
class AppIconData {
  final String path;
  final bool isTrophy;
  final bool isBolt;
  final bool isMore;

  const AppIconData(this.path)
    : isTrophy = false,
      isBolt = false,
      isMore = false;
  const AppIconData._trophy(this.path)
    : isTrophy = true,
      isBolt = false,
      isMore = false;
  const AppIconData._bolt()
    : path = '',
      isTrophy = false,
      isBolt = true,
      isMore = false;
  const AppIconData._more()
    : path = '',
      isTrophy = false,
      isBolt = false,
      isMore = true;

  String toSvgString({required Color strokeColor}) {
    final strokeHex = _toHex(strokeColor);
    final coinHex = _toHex(AppColors.coin);

    if (isTrophy) {
      return '''
<svg viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg">
  <path d="M8 4h8v5a4 4 0 01-8 0z" fill="$coinHex" stroke="$strokeHex" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M8 6H5v2a3 3 0 003 3M16 6h3v2a3 3 0 01-3 3M12 13v4M9 20h6M10 17h4" stroke="$strokeHex" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"/>
</svg>''';
    }

    if (isBolt) {
      return '''
<svg viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg">
  <path d="M13 2L3 14h8l-1 8 11-12h-8l1-8z" fill="$strokeHex" stroke="$strokeHex" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>
</svg>''';
    }

    if (isMore) {
      return '''
<svg viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg">
  <circle cx="12" cy="5" r="1.8" fill="$strokeHex"/>
  <circle cx="12" cy="12" r="1.8" fill="$strokeHex"/>
  <circle cx="12" cy="19" r="1.8" fill="$strokeHex"/>
</svg>''';
    }

    return '''
<svg viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg">
  <path d="$path" stroke="$strokeHex" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"/>
</svg>''';
  }

  static String _toHex(Color color) {
    final rgb = (color.toARGB32() & 0x00FFFFFF)
        .toRadixString(16)
        .padLeft(6, '0');
    return '#$rgb';
  }
}

/// DESIGN.md Bölüm 5'teki 11 ikon tanımı
abstract final class AppIcons {
  // 1. Ana sayfa
  static const AppIconData home = AppIconData('M3 11l9-8 9 8M5 10v10h14V10');

  // 2. Sıralama
  static const AppIconData leaderboard = AppIconData(
    'M5 20V12M12 20V4M19 20V9',
  );

  // 3. Mağaza
  static const AppIconData shop = AppIconData(
    'M5 8h14l-1 12H6zM9 8a3 3 0 016 0',
  );

  // 4. Profil
  static const AppIconData profile = AppIconData(
    'M12 12a4 4 0 100-8 4 4 0 000 8M4 21a8 8 0 0116 0',
  );

  // 5. Ayarlar
  static const AppIconData settings = AppIconData(
    'M4 7h16M4 17h16M9 4v6M15 14v6',
  );

  // 6. Kapat
  static const AppIconData close = AppIconData('M6 6l12 12M18 6L6 18');

  // 7. Geri
  static const AppIconData back = AppIconData('M15 6l-6 6 6 6');

  // 8. Sağ ok (gönder)
  static const AppIconData arrowSend = AppIconData('M5 12h14M13 6l6 6-6 6');

  // 9. Sağ ok (liste)
  static const AppIconData arrowList = AppIconData('M9 6l6 6-6 6');

  // 10. Onay
  static const AppIconData check = AppIconData('M5 12l5 5 9-10');

  // 11. Kupa
  static const AppIconData trophy = AppIconData._trophy('');

  // 12. Tekrar (yenile)
  static const AppIconData refresh = AppIconData(
    'M20 12a8 8 0 11-2.3-5.7M20 4v5h-5',
  );

  // 13. Eşit (beraberlik)
  static const AppIconData equal = AppIconData('M5 9h14M5 15h14');

  // 14. Yıldırım (enerji) - Eski ikon; artık EnergyIcon widget'ı kullanılmaktadır.
  @Deprecated('Use EnergyIcon instead')
  static const AppIconData bolt = AppIconData._bolt();

  // 15. Daha fazla (üç nokta)
  static const AppIconData more = AppIconData._more();

  // 16. Ampul (öneri)
  static const AppIconData lightbulb = AppIconData(
    'M9 18h6M10 21h4M12 3a6 6 0 00-4 10.5c.6.6 1 1.4 1 2.2V16h6v-.3c0-.8.4-1.6 1-2.2A6 6 0 0012 3z',
  );

  // 17. Düzenle (kalem)
  static const AppIconData edit = AppIconData(
    'M15.2 4.8l4 4L8 20H4v-4z',
  );

  // 18. Arkadaş ekle (kişi + artı)
  static const AppIconData personAdd = AppIconData(
    'M15 19v-1a4 4 0 00-4-4H6a4 4 0 00-4 4v1M8.5 10a3.5 3.5 0 100-7 3.5 3.5 0 000 7M19 8v6M16 11h6',
  );
}

/// DESIGN.md Bölüm 5 standartlarına uygun İkon Widget'ı
class AppIcon extends StatelessWidget {
  final AppIconData icon;
  final Color color;
  final double size;

  const AppIcon(
    this.icon, {
    super.key,
    this.color = AppColors.ink,
    this.size = 24.0,
  });

  @override
  Widget build(BuildContext context) {
    return SvgPicture.string(
      icon.toSvgString(strokeColor: color),
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
  }
}
