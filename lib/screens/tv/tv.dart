import 'dart:async';

import 'package:discipulus/core/tv_account.dart';
import 'package:discipulus/main.dart';
import 'package:discipulus/models/account.dart';
import 'package:discipulus/models/settings.dart';
import 'package:discipulus/screens/tv/dashboard.dart';
import 'package:discipulus/screens/tv/gateway_pairing.dart';
import 'package:discipulus/screens/tv/widgets/scaffold.dart';
import 'package:discipulus/screens/tv/widgets/welcome.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:isar/isar.dart';

class TvScreen extends StatefulWidget {
  const TvScreen({super.key});

  @override
  State<TvScreen> createState() => _TvScreenState();
}

class _TvScreenState extends State<TvScreen> {
  static const _demoSequence = [
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
  ];

  late List<Profile> _profiles;
  Profile? _profile;
  final _demoKeys = <LogicalKeyboardKey>[];
  Duration? _lastDemoKeyAt;
  bool _connecting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _profiles = isar.profiles.where().findAllSync();
    final selected = appSettings.activeProfileUuid;
    _profile =
        _profiles.where((profile) => profile.uuid == selected).firstOrNull ??
            _profiles.firstOrNull;
  }

  void _select(Profile profile) {
    appSettings
      ..activeProfileUuid = profile.uuid
      ..save();
    setState(() => _profile = profile);
  }

  Future<void> _pair() async {
    _demoKeys.clear();
    final session = await Navigator.of(context).push<TokenSet>(
      MaterialPageRoute(builder: (_) => const TvGatewayPairingPage()),
    );
    if (mounted && session != null) await _signIn(session: session);
  }

  KeyEventResult _onWelcomeKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent || _connecting) return KeyEventResult.ignored;

    final previous = _lastDemoKeyAt;
    if (previous != null &&
        event.timeStamp - previous > const Duration(seconds: 3)) {
      _demoKeys.clear();
    }
    _lastDemoKeyAt = event.timeStamp;
    if (_demoKeys.length == _demoSequence.length) _demoKeys.removeAt(0);
    _demoKeys.add(event.logicalKey);
    if (!listEquals(_demoKeys, _demoSequence)) return KeyEventResult.ignored;

    _demoKeys.clear();
    unawaited(_signIn());
    return KeyEventResult.handled;
  }

  Future<void> _signIn({TokenSet? session}) async {
    if (_connecting) return;
    setState(() {
      _connecting = true;
      _error = null;
    });
    try {
      final profiles = await TvAccount.signIn(session: session);
      if (!mounted) return;
      _profiles = profiles;
      _select(profiles.first);
    } on Exception {
      _error =
          'Inloggen is niet gelukt. Controleer je verbinding en probeer opnieuw.';
    } on StateError {
      _error = 'Geen beschikbaar Magister-profiel gevonden.';
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  Future<void> _signOut() async {
    await TvAccount.signOut();
    if (!mounted) return;
    setState(() {
      _profile = null;
      _profiles = [];
    });
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    if (profile != null) {
      return TvDashboard(
        key: ValueKey(profile.uuid),
        profile: profile,
        profiles: _profiles,
        onProfileSelected: _select,
        onSignOut: _signOut,
      );
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final text = theme.textTheme;
    return Focus(
      canRequestFocus: false,
      onKeyEvent: _onWelcomeKey,
      child: TvWelcome(
        content:
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Discipulus', style: text.displaySmall),
          const SizedBox(height: 10),
          Text(
              'Bekijk je rooster, cijfers, schoolwerk en berichten op het grote scherm.',
              style: text.titleMedium
                  ?.copyWith(height: 1.5, color: colors.onSurfaceVariant)),
          const SizedBox(height: 24),
          if (_connecting)
            const CircularProgressIndicator(semanticsLabel: 'Profiel ophalen')
          else
            FilledButton.icon(
                autofocus: true,
                onPressed: _pair,
                icon: const Icon(Icons.qr_code_rounded),
                label: const Text('Koppel je telefoon')),
          if (_error != null)
            Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Semantics(
                  liveRegion: true,
                  child: Text(_error!, style: text.titleMedium),
                )),
        ]),
        trailing:
            const ExcludeSemantics(child: Center(child: TvLogo(size: 130))),
      ),
    );
  }
}
