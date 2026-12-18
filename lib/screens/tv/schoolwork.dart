import 'package:discipulus/api/models/assignments.dart';
import 'package:discipulus/api/models/calendar.dart';
import 'package:discipulus/screens/calendar/ext_calendar.dart';
import 'package:discipulus/screens/tv/calendar.dart';
import 'package:discipulus/screens/tv/widgets/scaffold.dart';
import 'package:discipulus/screens/tv/widgets/section.dart';
import 'package:discipulus/screens/tv/widgets/tiles.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

enum TvSchoolworkFilter {
  homework('Huiswerk'),
  tests('Toetsen'),
  assignments('Opdrachten');

  const TvSchoolworkFilter(this.label);
  final String label;
}

class TvSchoolwork extends StatelessWidget {
  const TvSchoolwork({
    super.key,
    required this.filters,
    required this.filter,
    required this.onFilter,
    required this.events,
    required this.assignments,
    required this.onRefresh,
    this.error,
    this.loading = false,
  });

  final List<TvSchoolworkFilter> filters;
  final TvSchoolworkFilter filter;
  final ValueChanged<TvSchoolworkFilter> onFilter;
  final List<CalendarEvent> events;
  final List<Assignment> assignments;
  final VoidCallback onRefresh;
  final String? error;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final showsAssignments = filter == TvSchoolworkFilter.assignments;
    final upcoming = events.where((event) =>
        !event.isCanceled &&
        (filter == TvSchoolworkFilter.tests
            ? InfoType.tests.contains(event.infoType)
            : event.infoType == InfoType.homework));
    final empty = showsAssignments ? assignments.isEmpty : upcoming.isEmpty;
    return TvSection(
      title: 'Schoolwerk',
      subtitle: showsAssignments
          ? 'Inleverdata en beoordelingen'
          : 'Komende zeven dagen',
      onRefresh: onRefresh,
      error: error,
      loading: loading,
      children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final option in filters)
            TvChoice(
              label: option.label,
              selected: option == filter,
              onPressed: () => onFilter(option),
            ),
        ]),
        const SizedBox(height: 12),
        if (empty && !loading && error == null)
          TvNotice('Geen ${filter.label.toLowerCase()} gevonden.'),
        if (showsAssignments)
          for (final assignment in assignments)
            TvListTile(
              title: assignment.titel,
              subtitle: [
                assignment.vak,
                assignment.status.name,
                _deadline(assignment)
              ].where((part) => part.isNotEmpty).join(' · '),
              leading: const Icon(Icons.assignment_outlined),
              onPressed: () => _showAssignment(context, assignment),
            )
        else
          for (final event in upcoming)
            TvCalendarTile(event: event, showDate: true),
      ],
    );
  }
}

String _deadline(Assignment assignment) => assignment.inleverenVoor.year <= 2000
    ? ''
    : DateFormat('d MMM yyyy · HH:mm', 'nl_NL')
        .format(assignment.inleverenVoor.toLocal());

void _showAssignment(BuildContext context, Assignment assignment) {
  final text = Theme.of(context).textTheme;
  final description = tvPlainText(assignment.omschrijving);
  final deadline = _deadline(assignment);
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (context) => TvDetails(
      title: assignment.titel,
      subtitle: assignment.vak,
      child: TvPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(assignment.status.name, style: text.titleLarge),
            if (deadline.isNotEmpty)
              Text('Inleveren vóór $deadline', style: text.bodyLarge),
            if (assignment.beoordeling.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Beoordeling ${assignment.beoordeling}',
                  style: text.titleMedium),
            ],
            const SizedBox(height: 16),
            Text(
                description.isEmpty
                    ? 'Geen omschrijving beschikbaar.'
                    : description,
                style: text.titleMedium?.copyWith(height: 1.5)),
            if (assignment.magInleveren) ...[
              const SizedBox(height: 16),
              Text('Lever de opdracht in op je telefoon.',
                  style: text.bodyLarge),
            ],
          ],
        ),
      ),
    ),
  ));
}
