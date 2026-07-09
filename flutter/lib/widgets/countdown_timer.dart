import 'package:flutter/material.dart';
import '../utils/theme.dart';

class CountdownTimer extends StatefulWidget {
  final int seconds;
  final VoidCallback? onExpire;
  final String label;
  final bool showProgress;
  final Color? color;

  const CountdownTimer({
    super.key,
    required this.seconds,
    this.onExpire,
    this.label = 'Time remaining',
    this.showProgress = true,
    this.color,
  });

  @override
  State<CountdownTimer> createState() => _CountdownTimerState();
}

class _CountdownTimerState extends State<CountdownTimer> {
  late int _timeLeft;
  bool _expired = false;

  @override
  void initState() {
    super.initState();
    _timeLeft = widget.seconds;
    _startTimer();
  }

  @override
  void didUpdateWidget(CountdownTimer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.seconds != widget.seconds) {
      _timeLeft = widget.seconds;
      _expired = false;
    }
  }

  void _startTimer() {
    Future.doWhile(() async {
      await Future.delayed(const Duration(seconds: 1));
      if (!mounted) return false;
      
      if (_timeLeft > 0) {
        setState(() => _timeLeft--);
        return true;
      } else {
        if (!_expired) {
          _expired = true;
          widget.onExpire?.call();
        }
        return false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final minutes = _timeLeft ~/ 60;
    final seconds = _timeLeft % 60;
    final progress = _timeLeft / widget.seconds;
    final isWarning = _timeLeft <= 30;
    final isCritical = _timeLeft <= 10;
    
    final color = widget.color ??
        (isCritical
            ? AppColors.error
            : (isWarning ? AppColors.warning : AppColors.primary));

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.timer_outlined,
              size: 20,
              color: color,
            ),
            const SizedBox(width: 8),
            Text(
              '${widget.label}: ',
              style: TextStyle(
                color: Theme.of(context).textTheme.bodyMedium?.color?.withAlpha(179),
              ),
            ),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 200),
              style: AppTypography.mono(
                fontSize: isCritical ? 24 : 20,
                fontWeight: FontWeight.w700,
                color: color,
              ),
              child: Text(
                '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}',
              ),
            ),
          ],
        ),
        if (widget.showProgress) ...[
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              backgroundColor: color.withAlpha(51),
              valueColor: AlwaysStoppedAnimation<Color>(color),
              minHeight: 6,
            ),
          ),
        ],
      ],
    );
  }
}
