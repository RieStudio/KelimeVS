import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';

/// Oyunumsu neo-brutalist tik kutusu bileşeni.
///
/// 28×28 dp kutu (varsayılan), 9 dp köşe yarıçapı, 3 dp koyu yeşil çerçeve ve
/// altta 3 dp blursuz sert gölge içerir. Dokunma alanı en az 44×44 dp'dir.
/// `onChanged == null` iken devre dışı görünümde çizilir ve dokunulamaz.
class GameCheckbox extends StatefulWidget {
  static const double defaultSize = 28.0;
  static const double minTouchSize = 44.0;
  static const double _shadowOffset = 3.0;
  static const double _pressedShadowOffset = 1.0;
  static const double _pressShift = 2.0;

  static const Duration checkAnimationDuration = Duration(milliseconds: 200);
  static const Duration bounceAnimationDuration = Duration(milliseconds: 220);
  static const Duration pressDuration = Duration(milliseconds: 90);

  final bool value;
  final ValueChanged<bool>? onChanged;
  final double size;
  final String? semanticLabel;

  const GameCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    this.size = defaultSize,
    this.semanticLabel,
  });

  @override
  State<GameCheckbox> createState() => _GameCheckboxState();
}

class _GameCheckboxState extends State<GameCheckbox>
    with TickerProviderStateMixin {
  late final AnimationController _checkController;
  late final AnimationController _bounceController;
  late final Animation<double> _checkAnimation;
  late final Animation<double> _bounceAnimation;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    _checkController = AnimationController(
      vsync: this,
      duration: GameCheckbox.checkAnimationDuration,
      value: widget.value ? 1.0 : 0.0,
    );
    _bounceController = AnimationController(
      vsync: this,
      duration: GameCheckbox.bounceAnimationDuration,
      value: 1.0,
    );

    _checkAnimation = CurvedAnimation(
      parent: _checkController,
      curve: Curves.easeOut,
    );
    _bounceAnimation = Tween<double>(begin: 0.82, end: 1.0).animate(
      CurvedAnimation(
        parent: _bounceController,
        curve: Curves.easeOutBack,
      ),
    );
  }

  @override
  void didUpdateWidget(covariant GameCheckbox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.onChanged != widget.onChanged && widget.onChanged == null) {
      _isPressed = false;
    }
    if (oldWidget.value != widget.value) {
      final disableAnimations =
          MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (widget.value) {
        if (disableAnimations) {
          _checkController.value = 1.0;
          _bounceController.value = 1.0;
        } else {
          _checkController.forward(from: 0.0);
          _bounceController.forward(from: 0.0);
        }
      } else {
        // Kapanırken tik anında silinir.
        _checkController.value = 0.0;
        _bounceController.value = 1.0;
      }
    }
  }

  @override
  void dispose() {
    _checkController.dispose();
    _bounceController.dispose();
    super.dispose();
  }

  void _setPressed(bool value) {
    if (!mounted || _isPressed == value) return;
    setState(() => _isPressed = value);
  }

  void _handleTap() {
    final callback = widget.onChanged;
    if (callback == null) return;
    callback(!widget.value);
  }

  @override
  Widget build(BuildContext context) {
    final isEnabled = widget.onChanged != null;
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    final double touchSize = math.max(GameCheckbox.minTouchSize, widget.size);
    final double boxRadius = 9.0 * (widget.size / GameCheckbox.defaultSize);

    final Color fillColor;
    final Color borderColor;
    final Color checkColor;
    if (!isEnabled) {
      fillColor = AppColors.checkboxDisabledFill;
      borderColor = AppColors.checkboxDisabledBorder;
      checkColor = AppColors.checkboxDisabledBorder;
    } else if (widget.value) {
      fillColor = AppColors.primary;
      borderColor = AppColors.ink;
      checkColor = AppColors.card;
    } else {
      fillColor = AppColors.card;
      borderColor = AppColors.ink;
      checkColor = AppColors.card;
    }

    Widget buildBox(bool isPressed) {
      final effectiveShift =
          isPressed && isEnabled ? GameCheckbox._pressShift : 0.0;
      final effectiveShadow = isPressed && isEnabled
          ? GameCheckbox._pressedShadowOffset
          : GameCheckbox._shadowOffset;
      final animDuration =
          disableAnimations ? Duration.zero : GameCheckbox.pressDuration;

      return SizedBox(
        width: touchSize,
        height: touchSize,
        child: Center(
          child: AnimatedBuilder(
            animation: Listenable.merge([_checkAnimation, _bounceAnimation]),
            builder: (context, _) {
              final scale = disableAnimations ? 1.0 : _bounceAnimation.value;
              final progress =
                  disableAnimations ? (widget.value ? 1.0 : 0.0) : _checkAnimation.value;

              return Transform.scale(
                scale: scale,
                child: SizedBox(
                  width: widget.size,
                  height: widget.size + GameCheckbox._shadowOffset,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AnimatedPositioned(
                        duration: animDuration,
                        curve: Curves.easeOut,
                        top: effectiveShift,
                        left: 0,
                        right: 0,
                        child: Container(
                          width: widget.size,
                          height: widget.size,
                          decoration: BoxDecoration(
                            color: fillColor,
                            borderRadius: BorderRadius.circular(boxRadius),
                            border: Border.all(
                              color: borderColor,
                              width: AppDimens.borderThick,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: borderColor,
                                offset: Offset(0, effectiveShadow),
                                blurRadius: 0,
                              ),
                            ],
                          ),
                          child: CustomPaint(
                            painter: _GameCheckboxPainter(
                              progress: progress,
                              checkColor: checkColor,
                              showHighlight: isEnabled && widget.value,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );
    }

    return Semantics(
      checked: widget.value,
      enabled: isEnabled,
      label: widget.semanticLabel,
      onTap: isEnabled ? _handleTap : null,
      child: ExcludeSemantics(
        child: isEnabled
            ? Listener(
                onPointerDown: (_) => _setPressed(true),
                onPointerUp: (_) => _setPressed(false),
                onPointerCancel: (_) => _setPressed(false),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _handleTap,
                  onTapCancel: () => _setPressed(false),
                  child: buildBox(_isPressed),
                ),
              )
            : buildBox(false),
      ),
    );
  }
}

class _GameCheckboxPainter extends CustomPainter {
  final double progress;
  final Color checkColor;
  final bool showHighlight;

  const _GameCheckboxPainter({
    required this.progress,
    required this.checkColor,
    required this.showHighlight,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Açık ve etkin durumda üstte ince beyaz parlama şeridi
    if (showHighlight) {
      final inset = size.width * 0.12;
      final strokeWidth = size.height * 0.14;
      final y = strokeWidth * 0.9;
      final highlightPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.28)
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;

      canvas.drawLine(
        Offset(inset, y),
        Offset(size.width - inset, y),
        highlightPaint,
      );
    }

    if (progress <= 0.0) return;

    // 24×24 viewBox: M5.5 12.6 L10.2 17.2 L18.6 7.4
    final scaleX = size.width / 24.0;
    final scaleY = size.height / 24.0;
    final fullPath = Path()
      ..moveTo(5.5 * scaleX, 12.6 * scaleY)
      ..lineTo(10.2 * scaleX, 17.2 * scaleY)
      ..lineTo(18.6 * scaleX, 7.4 * scaleY);

    final checkPaint = Paint()
      ..color = checkColor
      ..strokeWidth = 3.6 * (size.width / 24.0)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    if (progress >= 1.0) {
      canvas.drawPath(fullPath, checkPaint);
      return;
    }

    final metrics = fullPath.computeMetrics();
    for (final metric in metrics) {
      final partial = metric.extractPath(0.0, metric.length * progress);
      canvas.drawPath(partial, checkPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _GameCheckboxPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.checkColor != checkColor ||
      oldDelegate.showHighlight != showHighlight;
}
