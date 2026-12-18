import 'package:discipulus/api/models/calendar.dart';
import 'package:discipulus/screens/calendar/ext_calendar.dart';
import 'package:discipulus/screens/tv/calendar.dart';
import 'package:discipulus/screens/tv/widgets/section.dart';
import 'package:discipulus/screens/tv/widgets/tiles.dart';
import 'package:discipulus/widgets/global/card.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class TvToday extends StatelessWidget {
  const TvToday({
    super.key,
    required this.now,
    required this.events,
    required this.canSeeCalendar,
    required this.onCalendar,
    required this.onSchoolwork,
    required this.onGrades,
    required this.onMessages,
    this.error,
    this.loading = false,
  });

  final DateTime now;
  final List<CalendarEvent> events;
  final bool canSeeCalendar;
  final VoidCallback? onCalendar;
  final VoidCallback? onSchoolwork;
  final VoidCallback? onGrades;
  final VoidCallback? onMessages;
  final String? error;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final tomorrow = DateUtils.addDaysToDate(DateUtils.dateOnly(now), 1);
    final today = events
        .where((event) =>
            event.start.isBefore(tomorrow) &&
            event.einde.isAfter(DateUtils.dateOnly(now)))
        .toList();
    final current = today
        .where((event) =>
            _isLesson(event) &&
            !event.start.isAfter(now) &&
            event.einde.isAfter(now))
        .firstOrNull;
    final next = current ??
        events
            .where((event) => _isLesson(event) && event.start.isAfter(now))
            .firstOrNull;
    final tasks = events
        .where((event) =>
            !event.isCanceled &&
            (event.infoType == InfoType.homework ||
                InfoType.tests.contains(event.infoType)))
        .length;
    return TvSection(
      title: 'Vandaag',
      subtitle: DateFormat('EEEE d MMMM', 'nl_NL').format(now),
      error: error,
      loading: loading,
      children: [
        if (canSeeCalendar)
          LayoutBuilder(builder: (context, constraints) {
            final hero = _NextLesson(
              event: next,
              title: current != null ? 'Les bezig' : 'Volgende les',
              loading: loading,
              onCalendar: onCalendar!,
            );
            final agenda = _Agenda(
                events: today, onCalendar: onCalendar!, loading: loading);
            if (constraints.maxWidth < 480) {
              return Column(
                  children: [hero, const SizedBox(height: 12), agenda]);
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: hero),
                const SizedBox(width: 14),
                Expanded(flex: 4, child: agenda),
              ],
            );
          }),
        if (onSchoolwork != null || onGrades != null || onMessages != null) ...[
          const SizedBox(height: 16),
          Wrap(spacing: 10, runSpacing: 10, children: [
            if (onSchoolwork != null)
              _Shortcut(
                  title: 'Schoolwerk',
                  subtitle: !canSeeCalendar || tasks == 0
                      ? 'Huiswerk en opdrachten'
                      : '$tasks items deze week',
                  icon: Icons.assignment_outlined,
                  onPressed: onSchoolwork!),
            if (onGrades != null)
              _Shortcut(
                  title: 'Cijfers',
                  subtitle: 'Resultaten per vak',
                  icon: Icons.bar_chart_rounded,
                  onPressed: onGrades!),
            if (onMessages != null)
              _Shortcut(
                  title: 'Berichten',
                  subtitle: 'Postvak IN',
                  icon: Icons.inbox_outlined,
                  onPressed: onMessages!),
          ]),
        ],
      ],
    );
  }
}

bool _isLesson(CalendarEvent event) =>
    !event.isCanceled &&
    !event.duurtHeleDag &&
    (event.type == CalendarType.classs || event.lesuurVan != null);

class _NextLesson extends StatelessWidget {
  const _NextLesson(
      {required this.event,
      required this.title,
      required this.loading,
      required this.onCalendar});

  final CalendarEvent? event;
  final String title;
  final bool loading;
  final VoidCallback onCalendar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lesson = event;
    final colors = theme.colorScheme;
    return TvTile(
      color: colors.secondaryContainer,
      foregroundColor: colors.onSecondaryContainer,
      padding: const EdgeInsets.all(20),
      onPressed:
          lesson == null ? onCalendar : () => showTvEvent(context, lesson),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 160),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(children: [
              const Icon(Icons.schedule_rounded),
              const SizedBox(width: 8),
              Flexible(
                  child: Text(title,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(color: colors.onSecondaryContainer))),
            ]),
            const SizedBox(height: 12),
            Text(
                lesson?.tvTitle ??
                    (loading ? 'Rooster ophalen…' : 'Geen lessen gepland'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineMedium
                    ?.copyWith(color: colors.onSecondaryContainer)),
            if (lesson != null) ...[
              const SizedBox(height: 4),
              Text(
                  '${DateFormat('EEE d MMM', 'nl_NL').format(lesson.start.toLocal())} · ${lesson.tvSummary}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge
                      ?.copyWith(color: colors.onSecondaryContainer)),
            ],
            const SizedBox(height: 18),
            Row(children: [
              Text(lesson == null ? 'Open rooster' : 'Lesdetails',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(color: colors.onSecondaryContainer)),
              const SizedBox(width: 4),
              const Icon(Icons.arrow_forward_rounded, size: 18),
            ]),
          ],
        ),
      ),
    );
  }
}

class _Agenda extends StatelessWidget {
  const _Agenda(
      {required this.events, required this.loading, required this.onCalendar});

  final List<CalendarEvent> events;
  final bool loading;
  final VoidCallback onCalendar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TvPanel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Agenda vandaag', style: theme.textTheme.titleLarge),
      const SizedBox(height: 10),
      if (events.isEmpty)
        Text(loading ? 'Agenda ophalen…' : 'Geen afspraken vandaag.',
            style: theme.textTheme.bodyLarge),
      for (final event in events.take(3))
        Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: Row(children: [
            Text(
                event.duurtHeleDag
                    ? 'Hele dag'
                    : DateFormat('HH:mm').format(event.start.toLocal()),
                style: theme.textTheme.titleMedium
                    ?.copyWith(color: theme.colorScheme.primary)),
            const SizedBox(width: 9),
            Expanded(
                child: Text(event.tvTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium)),
          ]),
        ),
      TextButton.icon(
          onPressed: onCalendar,
          icon: const Icon(Icons.arrow_forward_rounded, size: 18),
          label: const Text('Volledig rooster')),
    ]));
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut(
      {required this.title,
      required this.subtitle,
      required this.icon,
      required this.onPressed});

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CustomCard(
      margin: EdgeInsets.zero,
      child: TvTile(
        onPressed: onPressed,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
            Text(subtitle,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ]),
        ]),
      ),
    );
  }
}
