import 'package:flutter/material.dart';

import '../models/smoke_entry.dart';
import '../theme/app_dimens.dart';
import '../theme/app_fonts.dart';
import '../theme/app_text_styles.dart';
import '../theme/theme_context.dart';
import '../utils/app_clock.dart';
import '../utils/app_formatters.dart';
import '../utils/calendar_days.dart';
import '../l10n/l10n.dart';

class WeekBars extends StatelessWidget {
  final List<SmokeEntry> entries;
  final int dailyLimit;
  final double barHeight;

  const WeekBars({
    super.key,
    required this.entries,
    this.dailyLimit = 0,
    this.barHeight = 40,
  });

  static const _headroom = 6.0;

  static const _labelsHeight = 34.0;

  static List<int> countsFor(List<SmokeEntry> entries, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final counts = List<int>.filled(7, 0);
    for (final e in entries) {
      final t = e.timestamp.toLocal();
      final days = daysBetween(t, today);
      if (days >= 0 && days < 7) counts[6 - days]++;
    }
    return counts;
  }

  static int trackedDays(List<SmokeEntry> entries, DateTime now) {
    var days = 1;
    for (final e in entries) {
      final age = daysBetween(e.timestamp.toLocal(), now) + 1;
      if (age >= 7) return 7;
      if (age > days) days = age;
    }
    return days;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = context.accent;
    final warning = context.stats.warning;
    final now = appNow();
    final counts = countsFor(entries, now);
    final scale = [...counts, dailyLimit, 1].reduce((a, b) => a > b ? a : b);
    final average = counts.reduce((a, b) => a + b) / trackedDays(entries, now);
    final small = AppTextStyles.microCaps(colors.textFaint);

    Color barColor(int i) {
      if (counts[i] == 0) return colors.textFaint.withValues(alpha: 0.3);
      if (dailyLimit > 0 && counts[i] > dailyLimit) return warning;
      return i == 6 ? accent : accent.withValues(alpha: 0.45);
    }

    final weekdays = context.l10n.weekdaysShort.split(',');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              context.l10n.last7Days,
              style: AppTextStyles.sectionLabel(accent),
            ),
            const Spacer(),
            Text(
              context.l10n.averagePerDay(formatDecimal(average, decimals: 1)),
              style: TextStyle(
                fontFamily: AppFonts.sans,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: colors.textMuted,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        SizedBox(
          height: _headroom + barHeight,
          child: Stack(
            children: [
              if (dailyLimit > 0)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 6 + (barHeight - 6) * dailyLimit / scale,
                  child: Row(
                    children: [
                      for (var i = 0; i < 40; i++)
                        Expanded(
                          child: Container(
                            height: 1,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            color: warning.withValues(alpha: 0.6),
                          ),
                        ),
                    ],
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < 7; i++)
                      Expanded(
                        child: Center(
                          heightFactor: 1,
                          child: Container(
                            width: 18,
                            height: counts[i] == 0
                                ? 4
                                : 6 + (barHeight - 6) * counts[i] / scale,
                            decoration: BoxDecoration(
                              color: barColor(i),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: _labelsHeight),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${counts[i]}',
                        style: TextStyle(
                          fontFamily: AppFonts.sans,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: i == 6 ? accent : colors.textBody,
                        ),
                      ),
                      Text(
                        i == 6
                            ? context.l10n.todayCaps
                            : weekdays[addDays(now, -(6 - i)).weekday - 1],
                        style: i == 6 ? small.copyWith(color: accent) : small,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
