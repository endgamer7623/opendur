import 'dart:async';

import 'package:flutter/material.dart';
import 'package:opendur/core/constants/app_colors.dart';

/// Live clock and date display, ticks every second.
///
/// [slim] mode shows only the time (no date line, slightly smaller font).
class TimeDateWidget extends StatefulWidget {
  final bool slim;
  final double? fontSize; // Custom font size override
  const TimeDateWidget({super.key, this.slim = false, this.fontSize});

  @override
  State<TimeDateWidget> createState() => _TimeDateWidgetState();
}

class _TimeDateWidgetState extends State<TimeDateWidget> {
  late DateTime _now;
  late Timer _timer;

  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  String get _time {
    final raw = _now.hour;
    final h = (raw % 12 == 0 ? 12 : raw % 12).toString().padLeft(2, '0');
    final m = _now.minute.toString().padLeft(2, '0');
    final s = _now.second.toString().padLeft(2, '0');
    final period = raw < 12 ? 'AM' : 'PM';
    return '$h:$m:$s $period';
  }

  String get _date {
    final dow = _days[_now.weekday - 1];
    final mon = _months[_now.month - 1];
    return '$dow, ${_now.day} $mon ${_now.year}';
  }

  @override
  Widget build(BuildContext context) {
    final fontSize = widget.fontSize ?? (widget.slim ? 15 : 28);

    final timeText = Text(
      _time,
      style: TextStyle(
        color: AppColors.durTextPrimary,
        fontSize: fontSize,
        fontWeight: FontWeight.w300,
        letterSpacing: 2,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );

    if (widget.slim) return timeText;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        timeText,
        const SizedBox(height: 2),
        Text(
          _date,
          style: const TextStyle(
            color: AppColors.durTextSecondary,
            fontSize: 11,
            letterSpacing: 0.4,
          ),
        ),
      ],
    );
  }
}
