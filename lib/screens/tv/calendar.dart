import 'package:discipulus/api/models/calendar.dart';
import 'package:discipulus/screens/calendar/ext_calendar.dart';
import 'package:discipulus/screens/tv/widgets/scaffold.dart';
import 'package:discipulus/screens/tv/widgets/section.dart';
import 'package:discipulus/screens/tv/widgets/tiles.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

extension TvCalendarEvent on CalendarEvent {
  String get tvTitle {
    final subjects = (vakken ?? [])
        .map((subject) => subject.naam)
        .nonNulls
        .where((name) => name.isNotEmpty)
        .join(', ');
    return subjects.isNotEmpty ? subjects : omschrijving ?? 'Afspraak';
  }

  String get tvTime {
    final format = DateFormat('HH:mm');
    return duurtHeleDag
        ? 'Hele dag'
        : '${format.format(start.toLocal())}–${format.format(einde.toLocal())}';
  }

  String get tvSummary => [
        tvTime,
        if (lokatie?.isNotEmpty ?? false) lokatie!,
        if (isCanceled) 'Uitgevallen',
        if (infoType != InfoType.none) infoType.toName,
      ].join(' · ');
}

class TvCalendar extends StatelessWidget {
  const TvCalendar({
    super.key,
    required this.today,
    required this.day,
    required this.events,
    required this.onDay,
    required this.onRefresh,
    this.onAbsences,
    this.error,
    this.loading = false,
  });

  final DateTime today;
  final int? day;
  final List<CalendarEvent> events;
  final ValueChanged<int?> onDay;
  final VoidCallback onRefresh;
  final VoidCallback? onAbsences;
  final String? error;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final date = DateUtils.addDaysToDate(today, day ?? 0);
    final daily = _onDate(date);
    final format = DateFormat('EEEE d MMMM', 'nl_NL');
    return TvSection(
      title: 'Rooster',
      subtitle: day == null ? 'Komende zeven dagen' : format.format(date),
      onRefresh: onRefresh,
      loading: loading,
      error: error,
      children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          TvChoice(
            label: 'Week',
            selected: day == null,
            onPressed: () => onDay(null),
          ),
          for (var index = 0; index < 7; index++)
            TvChoice(
              label: index == 0
                  ? 'Vandaag'
                  : DateFormat('EE d', 'nl_NL')
                      .format(DateUtils.addDaysToDate(today, index)),
              selected: day == index,
              onPressed: () => onDay(index),
            ),
        ]),
        const SizedBox(height: 12),
        if (onAbsences != null) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: onAbsences,
              icon: const Icon(Icons.event_busy_rounded),
              label: const Text('Absenties'),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (day == null)
          for (var index = 0; index < 7; index++)
            _dayTile(context, index, format)
        else ...[
          if (daily.isEmpty && !loading && error == null)
            const TvNotice('Geen afspraken op deze dag.'),
          for (final event in daily) TvCalendarTile(event: event),
        ],
      ],
    );
  }

  Iterable<CalendarEvent> _onDate(DateTime date) {
    final end = DateUtils.addDaysToDate(date, 1);
    return events.where(
        (event) => event.start.isBefore(end) && event.einde.isAfter(date));
  }

  Widget _dayTile(BuildContext context, int index, DateFormat format) {
    final date = DateUtils.addDaysToDate(today, index);
    final daily = _onDate(date);
    return TvListTile(
      title: format.format(date),
      subtitle: daily.isEmpty
          ? 'Geen afspraken'
          : daily.take(3).map((event) => event.tvTitle).join(' · '),
      leading: const Icon(Icons.calendar_today_rounded),
      onPressed: () => onDay(index),
    );
  }
}

class TvCalendarTile extends StatelessWidget {
  const TvCalendarTile({super.key, required this.event, this.showDate = false});

  final CalendarEvent event;
  final bool showDate;

  @override
  Widget build(BuildContext context) => TvListTile(
        title: event.tvTitle,
        subtitle: showDate
            ? '${DateFormat('EEE d MMM', 'nl_NL').format(event.start.toLocal())} · ${event.tvSummary}'
            : event.tvSummary,
        leading: Icon(event.isCanceled
            ? Icons.event_busy_rounded
            : Icons.calendar_today_rounded),
        onPressed: () => showTvEvent(context, event),
      );
}

void showTvEvent(BuildContext context, CalendarEvent event) {
  final text = Theme.of(context).textTheme;
  final content = tvPlainText(event.inhoud);
  final teachers = (event.docenten ?? [])
      .map((teacher) => teacher.naam)
      .nonNulls
      .where((name) => name.isNotEmpty)
      .join(', ');
  final absence = event.afwezigheid;
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (context) => TvDetails(
      title: event.tvTitle,
      subtitle:
          DateFormat('EEEE d MMMM', 'nl_NL').format(event.start.toLocal()),
      child: TvPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(event.tvSummary, style: text.titleLarge),
            if (teachers.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(teachers, style: text.bodyLarge),
            ],
            if (absence != null) ...[
              const SizedBox(height: 16),
              Text(absence.omschrijving, style: text.titleMedium),
            ],
            if (content.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text(content, style: text.titleMedium?.copyWith(height: 1.55)),
            ],
            if (event.heeftBijlagen) ...[
              const SizedBox(height: 16),
              Text('Bekijk de bijlagen op je telefoon.', style: text.bodyLarge),
            ],
          ],
        ),
      ),
    ),
  ));
}
