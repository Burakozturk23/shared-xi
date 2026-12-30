import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../app/app_feedback.dart';
import '../models/free_rewards_models.dart';
import '../services/free_rewards_gateway.dart';
import '../services/game_error.dart';
import '../theme/ortak_saha_theme.dart';
import 'matchday_promo_dialog.dart';
import 'stadium_backdrop.dart';

/// Computes the clockwise target angle (in radians) so slice [sliceIndex] out of
/// [sliceCount] finishes centered under the 12 o'clock pointer after [turns] full
/// revolutions.
@visibleForTesting
double wheelTargetRotation(int sliceIndex, int sliceCount, {int turns = 5}) {
  if (sliceCount <= 0) return 0;
  final sweep = (2 * math.pi) / sliceCount;
  final normalized = ((sliceIndex % sliceCount) + sliceCount) % sliceCount;
  final offset = ((sliceCount - normalized) % sliceCount) * sweep;
  return turns * 2 * math.pi + offset;
}

Future<WheelSpinResult?> showDailyWheelDialog(
  BuildContext context, {
  required DailyWheelState initialState,
  FreeRewardsGateway gateway = const FirebaseFreeRewardsGateway(),
}) => showDialog<WheelSpinResult>(
  context: context,
  barrierDismissible: false,
  builder: (_) => DailyWheelDialog(
    initialState: initialState,
    gateway: gateway,
  ),
);

/// Interactive 8-slice Matchday wheel driven by server-selected outcomes.
class DailyWheelDialog extends StatefulWidget {
  const DailyWheelDialog({
    super.key,
    required this.initialState,
    this.gateway = const FirebaseFreeRewardsGateway(),
  });

  final DailyWheelState initialState;
  final FreeRewardsGateway gateway;

  @override
  State<DailyWheelDialog> createState() => _DailyWheelDialogState();
}

class _DailyWheelDialogState extends State<DailyWheelDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3400),
  );
  Animation<double>? _rotation;
  late DailyWheelState _state = widget.initialState;
  WheelSpinResult? _result;
  bool _spinning = false;
  String? _error;

  List<WheelSlice> get _slices =>
      _state.slices.isEmpty ? defaultWheelSlices : _state.slices;

  double get _restingAngle {
    final idx = _result?.sliceIndex ?? _state.sliceIndex;
    if (idx == null || _slices.isEmpty) return 0;
    return wheelTargetRotation(idx, _slices.length, turns: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _spin() async {
    if (_spinning || !_state.canSpinNow) return;
    unawaited(AppFeedback.selection());
    setState(() {
      _spinning = true;
      _error = null;
    });

    try {
      final result = await widget.gateway.spinWheel();
      if (!mounted) return;
      final slices = result.status.dailyWheel.slices.isEmpty
          ? _slices
          : result.status.dailyWheel.slices;
      final target = wheelTargetRotation(
        result.sliceIndex,
        slices.length,
        turns: 5,
      );
      final disableAnimations = MediaQuery.disableAnimationsOf(context);
      _controller.duration = disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 3400);
      _rotation = Tween<double>(
        begin: 0,
        end: target,
      ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutQuart));

      setState(() {});
      await _controller.forward(from: 0);
      if (!mounted) return;

      setState(() {
        _spinning = false;
        _result = result;
        _state = result.status.dailyWheel;
      });

      final totalCoins = result.reward.coins + result.reward.overflowCoins;
      if (totalCoins > 0) {
        unawaited(AppFeedback.earned(coins: totalCoins));
      } else if (result.reward.supportItemId != null ||
          result.reward.metaBoostId != null) {
        AppFeedback.hint();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _spinning = false;
        _error =
            error is FirebaseFunctionsException || error is StateError
            ? gameErrorMessage(error)
            : 'Çark çevrilemedi. Bağlantını kontrol edip tekrar dene.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final slices = _slices;
    final settledReward = _result?.reward ?? _state.reward;
    final completed = _result != null || _state.spun;
    final canSpinAgain = _state.canSpinNow;
    final wheelSize = math.min(
      244.0,
      math.max(176.0, MediaQuery.sizeOf(context).width - 96),
    );

    return PopScope<WheelSpinResult?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _spinning) return;
        Navigator.of(context).pop(_result);
      },
      child: MatchdayPromoDialog(
        title: 'Günlük Çark',
        subtitle: _state.doubleActive
            ? 'Çifte Çark aktif · tüm çark ödülleri 2x'
            : canSpinAgain && _state.spun
            ? '${_state.extraSpins} ekstra çevirme hakkın hazır'
            : completed
            ? 'Bugünkü çark ödülün'
            : 'Günde 1 ücretsiz çevirme ile Link Coin, ipucu veya takviye kazan',
        heroIcon: Icons.casino_rounded,
        accentColor: p.accent,
        showCloseButton: !_spinning,
        onClose: () => Navigator.of(context).pop(_result),
        footer: completed && _result != null && !canSpinAgain
            ? MatchdayActionButton(
                key: const ValueKey('wheel-done-btn'),
                label: 'Tamam',
                leadingIcon: Icons.check_rounded,
                onPressed: () => Navigator.of(context).pop(_result),
              )
            : MatchdayActionButton(
                key: const ValueKey('wheel-spin-btn'),
                label: !canSpinAgain
                    ? 'Bugün Çevrildi'
                    : _state.spun
                    ? 'Ekstra Çevir (${_state.extraSpins})'
                    : 'Çevir',
                leadingIcon: !canSpinAgain
                    ? Icons.check_circle_outline_rounded
                    : Icons.casino_rounded,
                busy: _spinning,
                onPressed: !canSpinAgain || _spinning ? null : _spin,
              ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.topCenter,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) {
                      final angle = _rotation?.value ?? _restingAngle;
                      return Transform.rotate(
                        angle: angle,
                        child: SizedBox(
                          width: wheelSize,
                          height: wheelSize,
                          child: CustomPaint(
                            painter: _MatchdayWheelPainter(
                              slices: slices,
                              dark: dark,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const Positioned(
                  top: 0,
                  child: _WheelTopPointer(),
                ),
              ],
            ),
            if (settledReward != null && (completed || _state.spun)) ...[
              const SizedBox(height: 14),
              Container(
                key: const ValueKey('wheel-reward-card'),
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: p.gold.withValues(alpha: dark ? 0.18 : 0.12),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: p.gold.withValues(alpha: dark ? 0.48 : 0.36),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      settledReward.title,
                      textAlign: TextAlign.center,
                      style: text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: dark ? PitchColors.goldBright : p.gold,
                      ),
                    ),
                    if (settledReward.overflowCoins > 0) ...[
                      const SizedBox(height: 4),
                      Text(
                        settledReward.metaBoostId != null
                            ? 'Takviye stoğun dolu: yerine +${settledReward.overflowCoins} Link Coin eklendi.'
                            : 'Destek çantan dolu (99): yerine +${settledReward.overflowCoins} Link Coin eklendi.',
                        textAlign: TextAlign.center,
                        style: text.bodySmall?.copyWith(color: p.muted),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: text.bodySmall?.copyWith(
                  color: p.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WheelTopPointer extends StatelessWidget {
  const _WheelTopPointer();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(26, 22),
      painter: _PointerPainter(),
    );
  }
}

class _PointerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width / 2, size.height)
      ..lineTo(0, 4)
      ..quadraticBezierTo(size.width / 2, 0, size.width, 4)
      ..close();
    canvas.drawShadow(path, Colors.black.withValues(alpha: 0.45), 4, false);
    canvas.drawPath(
      path,
      Paint()..color = PitchColors.goldBright,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = PitchColors.onAction
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MatchdayWheelPainter extends CustomPainter {
  const _MatchdayWheelPainter({
    required this.slices,
    required this.dark,
  });

  final List<WheelSlice> slices;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (slices.isEmpty || size.isEmpty) return;
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = math.min(size.width, size.height) / 2;
    final rimWidth = outerRadius * 0.085;
    final wheelRadius = outerRadius - rimWidth;
    final sweep = (2 * math.pi) / slices.length;

    // Outer championship gold bezel.
    canvas.drawCircle(
      center,
      outerRadius,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            PitchColors.goldBright,
            Color(0xFFC89323),
            Color(0xFF7B570A),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: outerRadius)),
    );

    final rect = Rect.fromCircle(center: center, radius: wheelRadius);
    final separatorPaint = Paint()
      ..color = dark ? const Color(0xFF0A1411) : const Color(0xFFF3F6F1)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    for (var i = 0; i < slices.length; i++) {
      final slice = slices[i];
      final startAngle = -math.pi / 2 + i * sweep - sweep / 2;
      final isJackpot = slice.kind == 'jackpot';
      final isSupport = slice.kind == 'support';
      final isMetaBoost = slice.kind == 'meta_boost';
      final fillColor = isJackpot
          ? PitchColors.goldBright
          : isMetaBoost
          ? const Color(0xFF5B35A8)
          : isSupport
          ? const Color(0xFF136875)
          : i.isEven
          ? const Color(0xFF143C29)
          : const Color(0xFF1E4C37);

      canvas.drawArc(
        rect,
        startAngle,
        sweep,
        true,
        Paint()..color = fillColor,
      );
      canvas.drawArc(rect, startAngle, sweep, true, separatorPaint);

      final midAngle = startAngle + sweep / 2;
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(midAngle + math.pi / 2);

      final textColor = isJackpot
          ? PitchColors.onAction
          : isMetaBoost
          ? const Color(0xFFE7D6FF)
          : isSupport
          ? const Color(0xFF9DF2FF)
          : const Color(0xFFF4F8F2);
      final tp = TextPainter(
        text: TextSpan(
          text: slice.label,
          style: TextStyle(
            fontFamily: 'Satoshi',
            fontWeight: FontWeight.w800,
            fontSize: wheelRadius * 0.135,
            color: textColor,
          ),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout(maxWidth: wheelRadius * 0.56);

      tp.paint(
        canvas,
        Offset(-tp.width / 2, -wheelRadius * 0.72 - tp.height / 2),
      );
      canvas.restore();
    }

    // Outer bulb dots around the bezel.
    final bulbRadius = outerRadius - rimWidth * 0.5;
    for (var i = 0; i < slices.length; i++) {
      final angle = -math.pi / 2 + i * sweep;
      final bulbCenter = Offset(
        center.dx + bulbRadius * math.cos(angle),
        center.dy + bulbRadius * math.sin(angle),
      );
      canvas.drawCircle(
        bulbCenter,
        rimWidth * 0.24,
        Paint()..color = const Color(0xFFFFF6D1),
      );
    }

    // Center hub medallion.
    final hubRadius = wheelRadius * 0.21;
    canvas.drawCircle(
      center,
      hubRadius,
      Paint()..color = const Color(0xFF0E1D17),
    );
    canvas.drawCircle(
      center,
      hubRadius,
      Paint()
        ..color = PitchColors.goldBright
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    canvas.drawCircle(
      center,
      hubRadius * 0.44,
      Paint()..color = PitchColors.lime,
    );
  }

  @override
  bool shouldRepaint(covariant _MatchdayWheelPainter oldDelegate) =>
      oldDelegate.slices != slices || oldDelegate.dark != dark;
}
