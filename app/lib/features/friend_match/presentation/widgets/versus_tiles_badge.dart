import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../../core/strings/app_strings.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';

/// Oda bekleme eşleşme kartının arkasında kartın tam yüksekliğince çizilen
/// dikey kırık çatlak çizgisi (dekoratif).
class VersusCrackLine extends StatelessWidget {
  const VersusCrackLine({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ExcludeSemantics(
        child: SizedBox(
          width: AppDimens.vsCrackWidth,
          height: double.infinity,
          child: const CustomPaint(
            painter: VersusCrackPainter(),
          ),
        ),
      ),
    );
  }
}

/// 24×130 referans koordinatlarından kart yüksekliğine ölçeklenerek kırık
/// dikey çatlak çizgisi çizen [CustomPainter].
class VersusCrackPainter extends CustomPainter {
  const VersusCrackPainter();

  static const List<Offset> _refPoints = <Offset>[
    Offset(12, 0),
    Offset(5, 28),
    Offset(19, 52),
    Offset(5, 78),
    Offset(19, 102),
    Offset(12, 130),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final scaleX = size.width / AppDimens.vsCrackWidth;
    final scaleY = size.height / AppDimens.vsCrackRefHeight;

    final path = Path()
      ..moveTo(_refPoints.first.dx * scaleX, _refPoints.first.dy * scaleY);
    for (int i = 1; i < _refPoints.length; i++) {
      path.lineTo(_refPoints[i].dx * scaleX, _refPoints[i].dy * scaleY);
    }

    final paint = Paint()
      ..color = AppColors.friendInk
      ..strokeWidth = AppDimens.borderThick
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant VersusCrackPainter oldDelegate) => false;
}

/// Oda bekleme kartındaki "V" (amber, -8°) ve "S" (yeşil, +7°) harf taşları çifti.
class VersusTilesBadge extends StatelessWidget {
  const VersusTilesBadge({super.key});

  @override
  Widget build(BuildContext context) {
    const totalWidth = AppDimens.vsTileWidth * 2 - AppDimens.vsTileOverlap;
    const totalHeight = AppDimens.vsTileHeight + AppDimens.vsTileShadowOffset;

    return Semantics(
      label: AppStrings.versusSemantic,
      child: ExcludeSemantics(
        child: SizedBox(
          width: totalWidth,
          height: totalHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                top: 0,
                child: Transform.rotate(
                  angle: AppDimens.vsLeftTileAngleDeg * math.pi / 180.0,
                  child: const _VersusLetterTile(
                    key: Key('versus_tile_v'),
                    letter: 'V',
                    backgroundColor: AppColors.friendAmberBadge,
                    letterColor: AppColors.friendInk,
                  ),
                ),
              ),
              Positioned(
                left: AppDimens.vsTileWidth - AppDimens.vsTileOverlap,
                top: 0,
                child: Transform.rotate(
                  angle: AppDimens.vsRightTileAngleDeg * math.pi / 180.0,
                  child: const _VersusLetterTile(
                    key: Key('versus_tile_s'),
                    letter: 'S',
                    backgroundColor: AppColors.friendPrimary,
                    letterColor: AppColors.card,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VersusLetterTile extends StatelessWidget {
  final String letter;
  final Color backgroundColor;
  final Color letterColor;

  const _VersusLetterTile({
    super.key,
    required this.letter,
    required this.backgroundColor,
    required this.letterColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppDimens.vsTileWidth,
      height: AppDimens.vsTileHeight,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(AppDimens.vsTileRadius),
        border: Border.all(
          color: AppColors.friendInk,
          width: AppDimens.borderThick,
        ),
        boxShadow: const [
          BoxShadow(
            color: AppColors.friendInk,
            offset: Offset(0, AppDimens.vsTileShadowOffset),
            blurRadius: 0,
          ),
        ],
      ),
      padding: const EdgeInsets.only(
        left: AppDimens.space4,
        right: AppDimens.space4,
        bottom: AppDimens.vsTileOpticalBottomPadding,
      ),
      alignment: Alignment.center,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          letter,
          maxLines: 1,
          style: TextStyle(
            fontFamily: AppTextStyles.fontFredoka,
            fontSize: AppDimens.vsTileFontSize,
            fontWeight: FontWeight.w800,
            color: letterColor,
            height: 1.0,
          ),
        ),
      ),
    );
  }
}
