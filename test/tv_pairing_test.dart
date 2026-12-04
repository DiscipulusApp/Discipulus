import 'dart:io';

import 'package:discipulus/api/authentication.dart';
import 'package:discipulus/core/tv_pairing.dart';
import 'package:discipulus/core/tv_session.dart';
import 'package:discipulus/models/account.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TokenSet session() => TokenSet(
        accessToken: 'test-access-token',
        refreshToken: 'test-refresh-token',
        expiredDate: DateTime.now().toUtc().add(const Duration(minutes: 10)),
      );

  test('TV-session preserves expiry and requires a refresh token', () {
    final token = session();
    final restored = TvSession.decode(TvSession.encode(token));
    expect(restored.accessToken, token.accessToken);
    expect(restored.refreshToken, token.refreshToken);
    expect(restored.expiredDate, token.expiredDate);
    expect(() => TvSession.encode(token..refreshToken = null),
        throwsFormatException);
  });

  test('Magister rejects a callback unrelated to the active login', () async {
    final auth = Authentication();
    auth.generateLoginURL();
    await expectLater(
        auth.returnURLToTokenSet(Uri.parse(
          'm6loapp://oauth2redirect/#code=example&state=unexpected',
        )),
        throwsFormatException);
  });

  group('local TV pairing', () {
    InternetAddress? local;

    setUpAll(() async {
      final interfaces =
          await NetworkInterface.list(type: InternetAddressType.IPv4);
      local = interfaces
          .expand((network) => network.addresses)
          .where(TvPairingLink.isLocalAddress)
          .firstOrNull;
    });

    Future<TvPairingServer?> start({Duration? lifetime}) async {
      final address = local;
      if (address == null) {
        markTestSkipped('No local IPv4 interface.');
        return null;
      }
      final server = lifetime == null
          ? await TvPairingServer.start(address)
          : await TvPairingServer.start(address, lifetime: lifetime);
      addTearDown(server.close);
      return server;
    }

    test('validates QR addresses and pins TLS before sending a code', () async {
      final server = await start();
      if (server == null) return;
      final uri = server.link.uri;
      expect(
          () => TvPairingLink.fromUri(uri.replace(queryParameters: {
                ...uri.queryParameters,
                'ip': '8.8.8.8',
              })),
          throwsFormatException);
      final wrongPin = TvPairingLink.fromUri(uri.replace(queryParameters: {
        ...uri.queryParameters,
        'pin': List.filled(43, 'A').join(),
      }));
      await expectLater(
          TvPairingClient(wrongPin).verify(server.code),
          throwsA(
            isA<TvPairingException>()
                .having((e) => e.reason, 'reason', TvPairingFailure.connection),
          ));
    });

    test('receives the session once after the matching screen code', () async {
      final server = await start();
      if (server == null) return;
      final link = TvPairingLink.fromUri(server.link.uri);
      final client = TvPairingClient(link);
      final wrong = server.code == '000000' ? '000001' : '000000';
      await expectLater(
          client.verify(wrong),
          throwsA(
            isA<TvPairingException>().having(
                (e) => e.reason, 'reason', TvPairingFailure.invalidCode),
          ));
      final ticket = await client.verify(server.code);
      await expectLater(
          client.verify(server.code), throwsA(isA<TvPairingException>()));
      await expectLater(client.sendSession(link.requestId, session()),
          throwsA(isA<TvPairingException>()));
      final token = session();
      await client.sendSession(ticket, token);
      expect((await server.session)?.refreshToken, token.refreshToken);
      await expectLater(client.sendSession(ticket, token),
          throwsA(isA<TvPairingException>()));
    });

    test('a pairing request without confirmation expires', () async {
      final server = await start(lifetime: const Duration(milliseconds: 100));
      if (server == null) return;
      expect(await server.session, isNull);
      await expectLater(TvPairingClient(server.link).verify(server.code),
          throwsA(isA<TvPairingException>()));
    });
  });
}
