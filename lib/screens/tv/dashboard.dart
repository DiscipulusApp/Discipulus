import 'dart:async';

import 'package:dio/dio.dart';
import 'package:discipulus/api/models/assignments.dart';
import 'package:discipulus/api/models/calendar.dart';
import 'package:discipulus/api/models/grades.dart';
import 'package:discipulus/api/models/messages.dart';
import 'package:discipulus/api/models/permissions.dart';
import 'package:discipulus/api/models/schoolyears.dart';
import 'package:discipulus/api/models/studiewijzers.dart';
import 'package:discipulus/core/tv_session.dart';
import 'package:discipulus/models/account.dart';
import 'package:discipulus/screens/tv/calendar.dart';
import 'package:discipulus/screens/tv/grades.dart';
import 'package:discipulus/screens/tv/messages.dart';
import 'package:discipulus/screens/tv/schoolwork.dart';
import 'package:discipulus/screens/tv/studiewijzers.dart';
import 'package:discipulus/screens/tv/today.dart';
import 'package:discipulus/screens/tv/widgets/scaffold.dart';
import 'package:discipulus/screens/tv/widgets/section.dart';
import 'package:discipulus/screens/tv/widgets/tiles.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:isar/isar.dart';

enum _TvPage {
  today('Vandaag', Icons.dashboard_outlined, Icons.dashboard),
  calendar('Rooster', Icons.calendar_today_outlined, Icons.calendar_today),
  schoolwork('Schoolwerk', Icons.history_edu_outlined, Icons.history_edu),
  grades('Cijfers', Icons.numbers_outlined, Icons.numbers),
  messages('Berichten', Icons.message_outlined, Icons.message),
  guides('Studiewijzers', Icons.collections_bookmark_outlined,
      Icons.collections_bookmark),
  profile('Profiel', Icons.person_outline, Icons.person);

  const _TvPage(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

class TvDashboard extends StatefulWidget {
  const TvDashboard({
    super.key,
    required this.profile,
    required this.profiles,
    required this.onProfileSelected,
    required this.onSignOut,
  });

  final Profile profile;
  final List<Profile> profiles;
  final ValueChanged<Profile> onProfileSelected;
  final Future<void> Function() onSignOut;

  @override
  State<TvDashboard> createState() => _TvDashboardState();
}

class _TvDashboardState extends State<TvDashboard> with WidgetsBindingObserver {
  late final Timer _clock;
  final _content = FocusScopeNode(
    debugLabel: 'TV content',
    traversalEdgeBehavior: TraversalEdgeBehavior.stop,
    directionalTraversalEdgeBehavior: TraversalEdgeBehavior.stop,
  );
  final _navigation = {
    for (final page in _TvPage.values) page: FocusNode(debugLabel: page.label),
  };
  final _requests = <Future<void>>{};
  final _calendar = _TvFeed<CalendarEvent>('Rooster');
  final _absences = _TvFeed<CalendarEvent>('Absenties');
  final _assignments = _TvFeed<Assignment>('Opdrachten');
  final _grades = _TvFeed<Grade>('Cijfers');
  final _messages = _TvFeed<Bericht>('Berichten');
  final _guides = _TvFeed<Studiewijzer>('Studiewijzers');
  var _page = _TvPage.today;
  var _now = DateTime.now();
  int? _day = 0;
  bool _working = false;
  bool _openingAbsences = false;
  List<Schoolyear> _schoolyears = [];
  Schoolyear? _year;
  late TvSchoolworkFilter _schoolwork;

  Profile get _profile => widget.profile;
  bool get _demo => _profile.account.value?.usesTvSession != true;
  DateTime get _today => DateUtils.dateOnly(_now);
  bool get _canSeeCalendar => _allowed(PermissionType.afspraken);
  bool get _canSeeAssignments => _allowed(PermissionType.eloOpdracht);

  bool _allowed(PermissionType permission) =>
      _profile.account.value?.permissions.hasPermissions(permission) ?? false;

  List<_TvPage> get _pages => [
        _TvPage.today,
        if (_canSeeCalendar) _TvPage.calendar,
        if (_canSeeCalendar || _canSeeAssignments) _TvPage.schoolwork,
        if (_allowed(PermissionType.cijfers)) _TvPage.grades,
        if (_allowed(PermissionType.berichten)) _TvPage.messages,
        if (_allowed(PermissionType.studiewijzers)) _TvPage.guides,
        _TvPage.profile,
      ];

  @override
  void initState() {
    super.initState();
    _schoolwork = _canSeeCalendar
        ? TvSchoolworkFilter.homework
        : TvSchoolworkFilter.assignments;
    WidgetsBinding.instance.addObserver(this);
    _clock = Timer.periodic(const Duration(minutes: 1), (_) => _updateClock());
    if (_canSeeCalendar) unawaited(_refreshCalendar());
  }

  @override
  void dispose() {
    _clock.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _content.dispose();
    for (final node in _navigation.values) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_working) {
      _updateClock();
      if (_canSeeCalendar) unawaited(_refreshCalendar());
    }
  }

  void _updateClock() {
    final oldDay = _today;
    setState(() => _now = DateTime.now());
    if (oldDay != _today && !_working && _canSeeCalendar) {
      unawaited(_refreshCalendar());
    }
  }

  Future<void> _track(Future<void> Function() action) {
    final request = Future<void>.sync(action);
    _requests.add(request);
    return request.whenComplete(() => _requests.remove(request));
  }

  Future<void> _refresh<T>(
    _TvFeed<T> feed,
    Future<List<T>> Function() read,
    Future<void> Function() sync,
  ) =>
      feed.pending ??= _track(() async {
        try {
          feed.items = await read();
          feed.error = null;
          if (mounted) setState(() {});
          await sync();
          feed.items = await read();
          feed.loaded = true;
        } catch (error) {
          feed.error =
              _errorMessage(error, '${feed.title} ophalen is niet gelukt.');
        } finally {
          feed.pending = null;
          if (mounted) setState(() {});
        }
      });

  Future<void> _refreshCalendar() {
    final range =
        DateTimeRange(start: _today, end: DateUtils.addDaysToDate(_today, 7));
    return _refresh(
        _calendar,
        () => _profile.calendarEvents
            .filter()
            .startLessThan(range.end)
            .eindeGreaterThan(range.start)
            .sortByStart()
            .findAll(), () async {
      await _profile.getEvents(range);
    });
  }

  Future<void> _refreshAssignments() => _refresh(
        _assignments,
        () => _profile.assignments.filter().sortByInleverenVoorDesc().findAll(),
        () async {
          await _profile.getAssignments();
        },
      );

  Future<void> _refreshGrades() => _refresh<Grade>(_grades, () async {
        _schoolyears =
            await _profile.schoolyears.filter().sortByBeginDesc().findAll();
        _year = _schoolyears
                .where((year) => year.uuid == _year?.uuid)
                .firstOrNull ??
            _schoolyears
                .where((year) => year.isHoofdAanmelding == true)
                .firstOrNull ??
            _schoolyears.firstOrNull;
        return await _year?.grades
                .filter()
                .cijferStrIsNotNull()
                .isArchivedEqualTo(false)
                .cijferKolom((q) => q.kolomSoortEqualTo(1))
                .sortByDatumIngevoerdDesc()
                .findAll() ??
            [];
      }, () async {
        final selected = _year?.uuid;
        await _profile.getSchoolyears();
        final years =
            await _profile.schoolyears.filter().sortByBeginDesc().findAll();
        final year = years.where((year) => year.uuid == selected).firstOrNull ??
            years.where((year) => year.isHoofdAanmelding == true).firstOrNull ??
            years.firstOrNull;
        await year?.fillGrades();
      });

  Future<MessagesFolder?> _inbox() =>
      _profile.berichtMappen.filter().idEqualTo(1).findFirst();

  Future<void> _refreshMessages() => _refresh<Bericht>(
          _messages,
          () async =>
              await (await _inbox())
                  ?.berichten
                  .filter()
                  .sortByVerzondenOpDesc()
                  .limit(50)
                  .findAll() ??
              [], () async {
        await _profile.getBerichtMappen;
        await (await _inbox())
            ?.getMessages(amount: 50, includeAnnouncements: false);
      });

  Future<void> _refreshGuides() => _refresh(_guides, () async {
        final guides = await _profile.studiewijzers.filter().findAll();
        return guides
            .where((guide) =>
                guide.isZichtbaar != false && !guide.inLeerlingArchief)
            .toList()
          ..sort(
              (a, b) => a.titel.toLowerCase().compareTo(b.titel.toLowerCase()));
      }, _profile.fetchStudiewijzers);

  Future<void> _showAbsences() async {
    if (_openingAbsences) return;
    _openingAbsences = true;
    final range = DateTimeRange(
        start: DateUtils.addDaysToDate(_today, -180), end: _today);
    final loading = _refresh(
        _absences,
        () => _profile.calendarEvents
            .filter()
            .afwezigheidIsNotNull()
            .startBetween(range.start, range.end, includeUpper: false)
            .sortByStartDesc()
            .limit(60)
            .findAll(), () async {
      await _calendar.pending;
      await _profile.getEvents(range);
    });
    try {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (context) => TvDetails(
          title: 'Absenties',
          subtitle: 'Afgelopen zes maanden',
          child: FutureBuilder<void>(
              future: loading,
              builder: (context, snapshot) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_absences.pending != null)
                        const TvProgress(label: 'Absenties ophalen'),
                      if (_absences.error != null)
                        TvNotice(_absences.error!)
                      else if (_absences.items.isEmpty &&
                          _absences.pending == null)
                        const TvNotice('Geen absenties gevonden.'),
                      for (final event in _absences.items)
                        TvCalendarTile(event: event, showDate: true),
                    ],
                  )),
        ),
      ));
    } finally {
      _openingAbsences = false;
    }
  }

  String _errorMessage(Object error, String fallback) {
    while (error is DioException) {
      final response = error.response;
      final body = response?.data;
      if (response?.statusCode == 401 ||
          (body is Map && body['error'] == 'invalid_grant')) {
        return 'Je sessie is verlopen. Log uit via Profiel en koppel je tv opnieuw.';
      }
      final cause = error.error;
      if (cause == null || identical(cause, error)) break;
      error = cause;
    }
    return error is TvSessionMissing
        ? 'Je sessie ontbreekt. Log uit via Profiel en koppel je tv opnieuw.'
        : fallback;
  }

  void _selectSchoolwork(TvSchoolworkFilter filter) {
    setState(() => _schoolwork = filter);
    if (filter == TvSchoolworkFilter.assignments && !_assignments.loaded) {
      unawaited(_refreshAssignments());
    }
  }

  void _selectPage(_TvPage page) {
    if (_working) return;
    setState(() => _page = page);
    _navigation[page]!.requestFocus();
    switch (page) {
      case _TvPage.grades when !_grades.loaded:
        unawaited(_refreshGrades());
      case _TvPage.schoolwork
          when _schoolwork == TvSchoolworkFilter.assignments &&
              !_assignments.loaded:
        unawaited(_refreshAssignments());
      case _TvPage.messages when !_messages.loaded:
        unawaited(_refreshMessages());
      case _TvPage.guides when !_guides.loaded:
        unawaited(_refreshGuides());
      default:
        break;
    }
  }

  Future<void> _profileAction(FutureOr<void> Function() action) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      // Let writes from pages or detail views finish before a profile switch or clear.
      await Future.wait(_requests
          .toList()
          .map((request) => request.catchError((Object _) {})));
      if (mounted) await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Deze actie is niet gelukt. Probeer het opnieuw.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_demo ? 'Demo verlaten?' : 'Uitloggen op deze tv?'),
        content: const Text(
            'Discipulus wist de sessie en opgeslagen schoolgegevens van deze tv.'),
        actions: [
          OutlinedButton(
              autofocus: true,
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuleren')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(_demo ? 'Demo verlaten' : 'Uitloggen')),
        ],
      ),
    );
    if (mounted && confirmed == true) await _profileAction(widget.onSignOut);
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: _page == _TvPage.today && !_working,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _page != _TvPage.today) _selectPage(_TvPage.today);
        },
        child: TvScaffold(
          child: LayoutBuilder(builder: (context, constraints) {
            final compact =
                constraints.maxWidth < 720 || constraints.maxHeight < 360;
            return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(width: compact ? 50 : 166, child: _menu(compact)),
                  SizedBox(width: compact ? 12 : 23),
                  Expanded(
                      child: FocusScope.withExternalFocusNode(
                    focusScopeNode: _content,
                    child: Focus(
                      canRequestFocus: false,
                      onKeyEvent: (node, event) {
                        if (event is KeyUpEvent ||
                            event.logicalKey != LogicalKeyboardKey.arrowLeft) {
                          return KeyEventResult.ignored;
                        }
                        if (!(FocusManager.instance.primaryFocus
                                ?.focusInDirection(TraversalDirection.left) ??
                            false)) {
                          _navigation[_page]!.requestFocus();
                        }
                        return KeyEventResult.handled;
                      },
                      child: KeyedSubtree(key: ValueKey(_page), child: _view()),
                    ),
                  )),
                ]);
          }),
        ),
      );

  Widget _menu(bool compact) {
    final theme = Theme.of(context);
    Widget destination(_TvPage page) => Semantics(
          label: compact ? page.label : null,
          child: TvTile(
            focusNode: _navigation[page],
            autofocus: page == _TvPage.today,
            selected: page == _page,
            shape: const StadiumBorder(),
            padding: EdgeInsets.symmetric(
                horizontal: compact ? 11 : 10, vertical: 8),
            onPressed: () => _selectPage(page),
            child: Row(children: [
              Icon(page == _page ? page.selectedIcon : page.icon, size: 22),
              if (!compact) ...[
                const SizedBox(width: 8),
                Expanded(
                    child: Text(page.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge)),
              ],
            ]),
          ),
        );

    return Focus(
      canRequestFocus: false,
      onKeyEvent: (_, event) {
        if (event is KeyUpEvent ||
            event.logicalKey != LogicalKeyboardKey.arrowRight) {
          return KeyEventResult.ignored;
        }
        if (!_working && _content.traversalDescendants.isNotEmpty) {
          final controls = ReadingOrderTraversalPolicy()
              .sortDescendants(_content.traversalDescendants, _content);
          final first = controls.where((node) {
                final control = node.context;
                return control?.findAncestorWidgetOfExactType<TvTile>() !=
                        null ||
                    control?.findAncestorWidgetOfExactType<ChoiceChip>() !=
                        null ||
                    control?.findAncestorWidgetOfExactType<ListTile>() != null;
              }).firstOrNull ??
              controls.first;
          FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
              _content.focusedChild ?? first);
        }
        return KeyEventResult.handled;
      },
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: EdgeInsets.only(left: compact ? 9 : 8, bottom: 14),
          child: Row(children: [
            const TvLogo(size: 27),
            if (!compact) ...[
              const SizedBox(width: 9),
              Expanded(
                  child: Text('Discipulus',
                      maxLines: 1,
                      style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800, letterSpacing: -.3))),
            ],
          ]),
        ),
        Expanded(
            child: SingleChildScrollView(
                child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final page in _pages.where((page) => page != _TvPage.profile))
              Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: destination(page)),
          ],
        ))),
        const SizedBox(height: 8),
        destination(_TvPage.profile),
      ]),
    );
  }

  Widget _view() => switch (_page) {
        _TvPage.today => TvToday(
            now: _now,
            events: _calendar.items,
            canSeeCalendar: _canSeeCalendar,
            onCalendar:
                _canSeeCalendar ? () => _selectPage(_TvPage.calendar) : null,
            onSchoolwork: _pages.contains(_TvPage.schoolwork)
                ? () => _selectPage(_TvPage.schoolwork)
                : null,
            onGrades: _pages.contains(_TvPage.grades)
                ? () => _selectPage(_TvPage.grades)
                : null,
            onMessages: _pages.contains(_TvPage.messages)
                ? () => _selectPage(_TvPage.messages)
                : null,
            error: _calendar.error,
            loading: _calendar.pending != null),
        _TvPage.calendar => TvCalendar(
            today: _today,
            day: _day,
            events: _calendar.items,
            onDay: (day) => setState(() => _day = day),
            onRefresh: _refreshCalendar,
            onAbsences:
                _allowed(PermissionType.absenties) ? _showAbsences : null,
            error: _calendar.error,
            loading: _calendar.pending != null),
        _TvPage.schoolwork => TvSchoolwork(
            filter: _schoolwork,
            onFilter: _selectSchoolwork,
            filters: [
              if (_canSeeCalendar) ...[
                TvSchoolworkFilter.homework,
                TvSchoolworkFilter.tests
              ],
              if (_canSeeAssignments) TvSchoolworkFilter.assignments
            ],
            events: _calendar.items,
            assignments: _assignments.items,
            onRefresh: _schoolwork == TvSchoolworkFilter.assignments
                ? _refreshAssignments
                : _refreshCalendar,
            error: _schoolwork == TvSchoolworkFilter.assignments
                ? _assignments.error
                : _calendar.error,
            loading: (_schoolwork == TvSchoolworkFilter.assignments
                    ? _assignments.pending
                    : _calendar.pending) !=
                null),
        _TvPage.grades => TvGrades(
            years: _schoolyears,
            year: _year,
            grades: _grades.items,
            onYear: (year) {
              if (_year?.uuid == year.uuid || _grades.pending != null) return;
              setState(() {
                _year = year;
                _grades.items = [];
              });
              unawaited(_refreshGrades());
            },
            onRefresh: _refreshGrades,
            loadGrade: (grade) => _track(grade.fill),
            loading: _grades.pending != null,
            error: _grades.error),
        _TvPage.messages => TvMessages(
            messages: _messages.items,
            onRefresh: _refreshMessages,
            loadMessage: (message) => _track(message.fill),
            loading: _messages.pending != null,
            error: _messages.error),
        _TvPage.guides => TvStudiewijzers(
            guides: _guides.items,
            onRefresh: _refreshGuides,
            loadGuide: (guide) => _track(guide.fill),
            loadPart: (part) => _track(part.fill),
            loading: _guides.pending != null,
            error: _guides.error),
        _TvPage.profile => _profilePage(),
      };

  Widget _profilePage() {
    final theme = Theme.of(context);
    return TvSection(title: 'Profiel', children: [
      TvPanel(
          child: Row(children: [
        CircleAvatar(
            radius: 28,
            child: Icon(
                _demo ? Icons.school_outlined : Icons.person_outline_rounded,
                size: 30)),
        const SizedBox(width: 16),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_profile.name, style: theme.textTheme.headlineSmall),
          Text(_demo ? 'Demoprofiel' : 'Gekoppeld aan Magister',
              style: theme.textTheme.bodyLarge),
        ])),
      ])),
      if (widget.profiles.length > 1) ...[
        const SizedBox(height: 20),
        Text('Wissel van profiel', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        for (final other in widget.profiles
            .where((profile) => profile.uuid != _profile.uuid))
          TvListTile(
              title: other.name,
              leading: const Icon(Icons.person_outline_rounded),
              onPressed: () =>
                  _profileAction(() => widget.onProfileSelected(other))),
      ],
      const SizedBox(height: 18),
      Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: _working ? null : _confirmSignOut,
            icon: const Icon(Icons.logout_rounded),
            label: Text(_demo ? 'Demo verlaten' : 'Uitloggen'),
          )),
      if (_working) const TvProgress(label: 'Profiel bijwerken'),
    ]);
  }
}

class _TvFeed<T> {
  _TvFeed(this.title);

  final String title;
  List<T> items = [];
  String? error;
  bool loaded = false;
  Future<void>? pending;
}
