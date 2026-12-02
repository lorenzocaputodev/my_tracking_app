import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/l10n.dart';
import '../theme/app_fonts.dart';
import '../theme/app_text_styles.dart';
import '../theme/theme_context.dart';
import '../utils/app_clock.dart';
import '../utils/calendar_days.dart';
import 'pill_selector.dart';
import 'settings_rows.dart';

// --- Descrizione dell'orario ---

String entryWhenLabel(BuildContext context, DateTime timestamp) {
  final l10n = context.l10n;
  final local = timestamp.toLocal();
  final time = MaterialLocalizations.of(context).formatTimeOfDay(
    TimeOfDay.fromDateTime(local),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  final day = dateOnly(local);
  final today = dateOnly(appNow());
  if (day == today) return l10n.entryWhenToday(time);
  if (day == addDays(today, -1)) return l10n.entryWhenYesterday(time);
  return l10n.entryWhenDate(
    DateFormat.MMMd(context.localeName).format(local),
    time,
  );
}

// --- Pannello ---

Future<DateTime?> showEntryTimeSheet(
  BuildContext context, {
  required DateTime initial,
  required bool editing,
}) {
  return showModalBottomSheet<DateTime>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => EntryTimeSheet(initial: initial, editing: editing),
  );
}

enum _DayChoice { today, yesterday, other }

class EntryTimeSheet extends StatefulWidget {
  final DateTime initial;
  final bool editing;

  const EntryTimeSheet({
    super.key,
    required this.initial,
    required this.editing,
  });

  @override
  State<EntryTimeSheet> createState() => _EntryTimeSheetState();
}

class _EntryTimeSheetState extends State<EntryTimeSheet> {
  late DateTime _day = dateOnly(widget.initial);
  late TimeOfDay _time = TimeOfDay.fromDateTime(widget.initial.toLocal());

  DateTime get _today => dateOnly(appNow());

  _DayChoice get _choice {
    if (_day == _today) return _DayChoice.today;
    if (_day == addDays(_today, -1)) return _DayChoice.yesterday;
    return _DayChoice.other;
  }

  DateTime get _selected =>
      DateTime(_day.year, _day.month, _day.day, _time.hour, _time.minute);

  bool get _isFuture => _selected.isAfter(appNow());

  bool get _unchanged {
    final initial = widget.initial.toLocal();
    return _day == dateOnly(initial) &&
        _time.hour == initial.hour &&
        _time.minute == initial.minute;
  }

  Future<void> _selectDay(_DayChoice choice) async {
    switch (choice) {
      case _DayChoice.today:
        setState(() => _day = _today);
      case _DayChoice.yesterday:
        setState(() => _day = addDays(_today, -1));
      case _DayChoice.other:
        final today = _today;
        final earliest = DateTime(today.year - 5, today.month, today.day);
        final initial = _day.isAfter(today) ? today : _day;
        final picked = await showDatePicker(
          context: context,
          initialDate: initial,
          firstDate: initial.isBefore(earliest) ? initial : earliest,
          lastDate: today,
          helpText: context.l10n.dayLabel,
          confirmText: context.l10n.confirm,
          cancelText: context.l10n.cancel,
        );
        if (picked == null || !mounted) return;
        setState(() => _day = dateOnly(picked));
    }
  }

  Future<void> _selectTime() async {
    final picked = await showTimePicker(
      context: context,
      initialEntryMode: TimePickerEntryMode.input,
      initialTime: _time,
      helpText: context.l10n.timeLabel,
      confirmText: context.l10n.confirm,
      cancelText: context.l10n.cancel,
    );
    if (picked == null || !mounted) return;
    setState(() => _time = picked);
  }

  void _submit() {
    if (_isFuture) return;
    if (widget.editing && _unchanged) {
      Navigator.of(context).pop();
      return;
    }
    Navigator.of(context).pop(_selected);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final accent = context.accent;
    final isFuture = _isFuture;
    final otherLabel = _choice == _DayChoice.other
        ? DateFormat.MMMd(context.localeName).format(_day)
        : l10n.otherDate;
    final timeText = MaterialLocalizations.of(context).formatTimeOfDay(
      _time,
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 0, 16),
              child: Text(
                (widget.editing ? l10n.editTimeTitle : l10n.logAtTimeTitle)
                    .toUpperCase(),
                style: AppTextStyles.sectionLabel(accent),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 0, 8),
              child: Text(
                l10n.dayLabel,
                style: TextStyle(
                  fontFamily: AppFonts.sans,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: colors.textMuted,
                ),
              ),
            ),
            PillSelector<_DayChoice>(
              expand: true,
              value: _choice,
              onChanged: _selectDay,
              options: {
                _DayChoice.today: l10n.today,
                _DayChoice.yesterday: l10n.yesterday,
                _DayChoice.other: otherLabel,
              },
            ),
            const SizedBox(height: 16),
            SettingsGroup(
              children: [
                SettingsRow(
                  icon: Icons.schedule_rounded,
                  title: l10n.timeLabel,
                  onTap: _selectTime,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        timeText,
                        style: TextStyle(
                          fontFamily: AppFonts.sans,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: accent,
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: colors.textFaint,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (isFuture)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 10, 0, 0),
                child: Text(
                  l10n.futureTimeError,
                  style: TextStyle(
                    fontFamily: AppFonts.sans,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: context.stats.danger,
                  ),
                ),
              ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: isFuture ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: colors.action,
                  foregroundColor: colors.onAction,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: Text(
                  widget.editing ? l10n.save : l10n.logAction,
                  style: const TextStyle(
                    fontFamily: AppFonts.sans,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
