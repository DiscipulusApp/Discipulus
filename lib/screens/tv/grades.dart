import 'dart:math' as math;

import 'package:discipulus/api/models/grades.dart';
import 'package:discipulus/api/models/schoolyears.dart';
import 'package:discipulus/screens/grades/grade_extensions.dart';
import 'package:discipulus/screens/tv/widgets/scaffold.dart';
import 'package:discipulus/screens/tv/widgets/section.dart';
import 'package:discipulus/screens/tv/widgets/tiles.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class TvGrades extends StatelessWidget {
  const TvGrades(
      {super.key,
      required this.years,
      required this.year,
      required this.grades,
      required this.onYear,
      required this.onRefresh,
      required this.loadGrade,
      this.loading = false,
      this.error});

  final List<Schoolyear> years;
  final Schoolyear? year;
  final List<Grade> grades;
  final ValueChanged<Schoolyear> onYear;
  final VoidCallback onRefresh;
  final Future<void> Function(Grade) loadGrade;
  final bool loading;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subjects = <String, List<Grade>>{};
    for (final grade in grades) {
      (subjects[grade.subject.value?.naam ?? 'Overige'] ??= []).add(grade);
    }
    final labels = subjects.keys.toList()..sort();
    return TvSection(
      title: 'Cijfers',
      subtitle: year == null
          ? 'Resultaten per vak'
          : 'Schooljaar ${_yearLabel(year!)}',
      onRefresh: onRefresh,
      loading: loading,
      error: error,
      children: [
        if (years.length > 1) ...[
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final option in years)
              TvChoice(
                  label: _yearLabel(option),
                  selected: option.uuid == year?.uuid,
                  onPressed: () {
                    if (!loading) onYear(option);
                  }),
          ]),
          const SizedBox(height: 14),
        ],
        if (grades.isEmpty && !loading && error == null)
          const TvNotice('Geen cijfers gevonden.'),
        if (grades.isNotEmpty)
          LayoutBuilder(builder: (context, constraints) {
            final recent = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Recente cijfers', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 9),
                  for (final grade in grades.take(8))
                    _GradeTile(grade: grade, loadGrade: loadGrade),
                ]);
            final bySubject = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Per vak', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 9),
                  for (final label in labels)
                    TvListTile(
                        title: label,
                        subtitle: _subjectSummary(subjects[label]!),
                        onPressed: () =>
                            Navigator.of(context).push(MaterialPageRoute<void>(
                                builder: (context) => TvDetails(
                                    title: label,
                                    subtitle: 'Cijfers per vak',
                                    child: Column(children: [
                                      for (final grade in subjects[label]!)
                                        _GradeTile(
                                            grade: grade, loadGrade: loadGrade)
                                    ]))))),
                ]);
            return constraints.maxWidth < 475
                ? Column(
                    children: [recent, const SizedBox(height: 16), bySubject])
                : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(flex: 6, child: recent),
                    const SizedBox(width: 16),
                    Expanded(flex: 5, child: bySubject),
                  ]);
          }),
      ],
    );
  }
}

String _yearLabel(Schoolyear year) {
  final start = year.begin.toLocal().year;
  return '$start–${math.max(start + 1, year.einde.toLocal().year)}';
}

String _subjectSummary(List<Grade> grades) {
  final average = grades.where((grade) => grade.teltMee).average;
  final count = '${grades.length} ${grades.length == 1 ? 'cijfer' : 'cijfers'}';
  return average.isFinite
      ? 'Gem. ${NumberFormat('0.0', 'nl_NL').format(average)} · $count'
      : count;
}

class _GradeTile extends StatelessWidget {
  const _GradeTile({required this.grade, required this.loadGrade});

  final Grade grade;
  final Future<void> Function(Grade) loadGrade;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subject = grade.subject.value?.naam ?? 'Cijfer';
    final date = grade.datumIngevoerd;
    final dateLabel = date == null
        ? null
        : DateFormat('d MMMM', 'nl_NL').format(date.toLocal());
    final value = grade.cijferStr ?? '';
    return TvListTile(
      title: subject,
      subtitle: dateLabel,
      trailing: Text(value,
          style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700, color: theme.colorScheme.primary)),
      onPressed: () {
        final details =
            grade.description == null ? loadGrade(grade) : Future<void>.value();
        Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (context) => TvDetails(
            title: subject,
            subtitle: dateLabel,
            child: FutureBuilder<void>(
              future: details,
              builder: (context, snapshot) => TvPanel(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(value,
                        style: theme.textTheme.displayMedium?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w700)),
                    if (grade.weight != null)
                      Text(
                          'Weging ${NumberFormat.decimalPattern('nl_NL').format(grade.weight)}',
                          style: theme.textTheme.titleLarge),
                    if (grade.description?.trim().isNotEmpty ?? false) ...[
                      const SizedBox(height: 12),
                      Text(grade.description!,
                          style: theme.textTheme.titleMedium),
                    ],
                    if (grade.testDate case final testDate?)
                      Text(
                          'Toetsdatum ${DateFormat('d MMMM', 'nl_NL').format(testDate.toLocal())}',
                          style: theme.textTheme.bodyLarge),
                    if (snapshot.connectionState != ConnectionState.done)
                      const TvProgress(label: 'Cijferdetails ophalen')
                    else if (snapshot.hasError)
                      const Text('Meer cijferdetails ophalen is niet gelukt.'),
                  ])),
            ),
          ),
        ));
      },
    );
  }
}
