import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme/app_colors.dart';

/// Arkadaşlık onayı ("Arkadaşsınız") etiketinde kullanılan 12 dişli tırtıklı
/// mühür ikonu ([CustomPainter] ile 64×64 tasarım uzayında çizilir).
///
/// Dekoratiftir (`ExcludeSemantics`); erişilebilirlik anlamını yanındaki metin taşır.
class FriendSealIcon extends StatelessWidget {
  final double size;

  const FriendSealIcon({
    super.key,
    this.size = 26.0,
  });

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: FriendSealPainter(iconSize: size),
        ),
      ),
    );
  }
}

/// 64×64 tasarım uzayında (viewBox: x 0..64, y -1..67) 12 dişli mühür,
/// alt gölge (`size >= 40 dp`), çift katmanlı tik ve sol üst diş parlaması çizer.
class FriendSealPainter extends CustomPainter {
  static const double _designWidth = 64.0;
  static const double _viewBoxHeight = 68.0;
  static const double _viewBoxTopOffset = 1.0;
  static const double _center = 32.0;
  static const double _outerRadius = 28.5;
  static const double _innerRadius = 24.5;
  static const double _smallSizeThreshold = 40.0;
  static const double _shadowDy = 2.2;

  static const Color _bodyGradientTop = Color(0xFF7FDC8F);
  static const Color _bodyGradientBottom = Color(0xFF2F8A4A);
  static const Color _checkGradientTop = Color(0xFFFFFFFF);
  static const Color _checkGradientBottom = Color(0xFFFFEEC2);
  static const Color _highlightColor = Color(0xD9FFFFFF); // beyaz %85 opaklık

  final double iconSize;
  final bool hasShadow;

  const FriendSealPainter({
    required this.iconSize,
    bool? hasShadow,
  }) : hasShadow = hasShadow ?? (iconSize >= _smallSizeThreshold);

  bool get _isSmall => iconSize < _smallSizeThreshold;

  static Path _buildSealPath() {
    final path = Path();
    for (int i = 0; i < 24; i++) {
      final angleRad = (-90.0 + i * 15.0) * math.pi / 180.0;
      final r = i.isEven ? _outerRadius : _innerRadius;
      final x = _center + r * math.cos(angleRad);
      final y = _center + r * math.sin(angleRad);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    return path;
  }

  static Path _buildCheckPath() {
    return Path()
      ..moveTo(19.5, 33.0)
      ..lineTo(28.5, 42.0)
      ..lineTo(46.0, 22.5);
  }

  static Path _buildHighlightPath() {
    const scale = 0.80;
    const outerR = _outerRadius * scale; // 22.8
    const innerR = _innerRadius * scale + (outerR - _innerRadius * scale) * 0.35;
    final path = Path();
    for (int i = 17; i <= 23; i++) {
      final angleRad = (-90.0 + i * 15.0) * math.pi / 180.0;
      final r = i.isEven ? outerR : innerR;
      final x = _center + r * math.cos(angleRad);
      final y = _center + r * math.sin(angleRad);
      if (i == 17) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final scale = math.min(
      size.width / _designWidth,
      size.height / _viewBoxHeight,
    );
    final dx = (size.width - _designWidth * scale) / 2.0;
    final dy = (size.height - _viewBoxHeight * scale) / 2.0;

    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(scale, scale);
    canvas.translate(0.0, _viewBoxTopOffset);

    final sealPath = _buildSealPath();
    final contourWidth = _isSmall ? 4.5 : 3.2;

    // 1. Alt düz gölge (yalnızca size >= 40 dp)
    if (hasShadow) {
      canvas.save();
      canvas.translate(0.0, _shadowDy);
      final shadowFill = Paint()
        ..color = AppColors.friendInk
        ..style = PaintingStyle.fill;
      final shadowStroke = Paint()
        ..color = AppColors.friendInk
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(sealPath, shadowFill);
      canvas.drawPath(sealPath, shadowStroke);
      canvas.restore();
    }

    // 2. Gövde dolgusu (dikey doğrusal gradyan #7FDC8F -> #2F8A4A)
    final bodyFill = Paint()
      ..style = PaintingStyle.fill
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[_bodyGradientTop, _bodyGradientBottom],
      ).createShader(
        const Rect.fromLTRB(
          _center - _outerRadius,
          _center - _outerRadius,
          _center + _outerRadius,
          _center + _outerRadius,
        ),
      );
    canvas.drawPath(sealPath, bodyFill);

    // 3. Gövde konturu
    final bodyStroke = Paint()
      ..color = AppColors.friendInk
      ..style = PaintingStyle.stroke
      ..strokeWidth = contourWidth
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(sealPath, bodyStroke);

    // 4. Tik: önce kalın ink kontur, üstüne krem gradyan dolgu
    final checkPath = _buildCheckPath();
    final checkOutline = Paint()
      ..color = AppColors.friendInk
      ..style = PaintingStyle.stroke
      ..strokeWidth = _isSmall ? 11.5 : 11.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(checkPath, checkOutline);

    final checkFill = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _isSmall ? 6.0 : 5.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[_checkGradientTop, _checkGradientBottom],
      ).createShader(const Rect.fromLTRB(19.5, 22.5, 46.0, 42.0));
    canvas.drawPath(checkPath, checkFill);

    // 5. Parlama (sol üst diş yayı, açık polyline — gövde ve tikin üstünde)
    final highlightPaint = Paint()
      ..color = _highlightColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = _isSmall ? 3.4 : 2.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(_buildHighlightPath(), highlightPaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant FriendSealPainter oldDelegate) =>
      oldDelegate.iconSize != iconSize || oldDelegate.hasShadow != hasShadow;
}
