import 'dart:io';

import 'package:discipulus/core/tv_account.dart';
import 'package:discipulus/main.dart';
import 'package:discipulus/models/account.dart';
import 'package:discipulus/screens/calendar/calendar_statistics/widgets/appie_receipt_export.dart';
import 'package:discipulus/screens/tv/tv.dart';
import 'package:discipulus/screens/tv/widgets/scaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:isar/isar.dart';

void main() {
  late Directory directory;

  setUpAll(() async {
    await Isar.initializeIsarCore(download: true);
    await initializeDateFormatting('nl-NL');
    directory = await Directory.systemTemp.createTemp('discipulus_tv_test_');
    isar =
        await Isar.open(schemas, directory: directory.path, inspector: false);
  });

  tearDownAll(() async {
    await isar.close();
    await directory.delete(recursive: true);
  });

  test('demo registration stores a linked profile', () async {
    final profiles = await TvAccount.signIn();
    expect(profiles, hasLength(1));
    expect(profiles.single.account.value, isNotNull);
    await TvAccount.signOut();
    expect(isar.profiles.countSync(), 0);
  });

  testWidgets('TV uses the app theme and brand colors in light and dark modes',
      (tester) async {
    for (final brightness in Brightness.values) {
      final theme = ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.green, brightness: brightness),
      );
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        builder: (context, child) {
          final appTheme = Theme.of(context);
          return TvScaffold.withRemoteFocus(context, Builder(
            builder: (context) {
              final tvTheme = Theme.of(context);
              expect(tvTheme.colorScheme, appTheme.colorScheme);
              expect(tvTheme.textTheme, appTheme.textTheme);
              expect(tvTheme.scaffoldBackgroundColor,
                  appTheme.scaffoldBackgroundColor);
              expect(tvTheme.useMaterial3, isTrue);
              return child!;
            },
          ));
        },
        home: const Scaffold(body: TvLogo(size: 32)),
      ));
      final logo = tester.widget<CustomPaint>(find.descendant(
        of: find.byType(TvLogo),
        matching: find.byType(CustomPaint),
      ));
      final painter = logo.painter as DiscipulusLogoPainter;
      final brand = DiscipulusLogoPainter();
      expect(painter.primaryColor, brand.primaryColor);
      expect(painter.secondaryColor, brand.secondaryColor);
    }
  });

  testWidgets('the remote unlocks the hidden demo and navigates the dashboard',
      (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => TvScaffold.withRemoteFocus(context, child!),
      home: const TvScreen(),
    ));
    await tester.pump();
    expect(find.text('Koppel je telefoon'), findsOneWidget);
    expect(find.text('Probeer de demo'), findsNothing);

    const sequence = [
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowRight,
    ];
    for (final key in sequence.take(sequence.length - 1)) {
      await tester.sendKeyEvent(key);
    }
    await tester.pump();
    expect(find.text('Koppel je telefoon'), findsOneWidget);
    expect(isar.profiles.countSync(), 0);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(find.text('Koppel je telefoon'), findsOneWidget);
    expect(isar.profiles.countSync(), 0);

    for (final key in sequence) {
      await tester.sendKeyEvent(key);
    }
    for (var attempt = 0;
        attempt < 100 && find.text('Vandaag').evaluate().isEmpty;
        attempt++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(isar.profiles.countSync(), 1,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((text) => text.data)
            .join(' | '));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Agenda vandaag'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(find.text('Ververs'), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'Rooster');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, isNot('Rooster'));
    for (var attempt = 0;
        attempt < 100 &&
            find.byType(LinearProgressIndicator).evaluate().isNotEmpty;
        attempt++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('Rooster ophalen is niet gelukt.'), findsNothing);

    for (final (destination, content) in [
      ('Cijfers', 'Recente cijfers'),
      ('Berichten', 'Practicum Natuurkunde'),
    ]) {
      await tester.tap(find.text(destination));
      final result = find.textContaining(content);
      for (var attempt = 0;
          attempt < 100 && result.evaluate().isEmpty;
          attempt++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(result, findsWidgets);
    }

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
