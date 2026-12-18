import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:discipulus/core/tv_gateway.dart';
import 'package:discipulus/screens/settings/pages/login_with_discipulus.dart';
import 'package:flutter_test/flutter_test.dart';

class _GatewayAdapter implements HttpClientAdapter {
  _GatewayAdapter(this.responses);

  final List<Map<String, Object?>> responses;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    return ResponseBody.fromString(jsonEncode(responses.removeAt(0)), 200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  const id = '583e8f84-83e4-4f4a-9b2b-da9f189ab778';
  Map<String, Object?> initiation() => {
        'requestId': id,
        'expiresAt': DateTime.now()
            .toUtc()
            .add(const Duration(minutes: 5))
            .toIso8601String(),
      };

  test('TV uses the existing gateway and phone QR format', () async {
    final adapter = _GatewayAdapter([
      initiation(),
      {'status': 'pending'},
      {
        'status': 'completed',
        'tokenSet': {
          'accessToken': 'test-access-token',
          'refreshToken': 'test-refresh-token',
          'expiresAt': '1970-01-01T01:00:00.000Z',
        },
      },
    ]);
    final gateway = TvGateway(adapter: adapter);
    addTearDown(gateway.close);
    final cancel = CancelToken();
    final request = await gateway.start(cancel);
    final qr = AuthQrResult.fromRawJson(request.qr.toString());

    expect(qr.requestId, id);
    expect(qr.backendUrl, 'https://auth.harrydekat.dev');
    expect(qr.requireRefreshToken, isTrue);
    expect(qr.scopes, contains('offline_access'));
    expect(await gateway.poll(request, cancel), isNull);

    final session = await gateway.poll(request, cancel);
    expect(session?.refreshToken, 'test-refresh-token');
    expect(session!.expiredDate, isNotNull);
    expect(session.expiredDate!.difference(DateTime.now()).inMinutes,
        inInclusiveRange(59, 60));
    expect(adapter.requests.map((options) => options.method),
        ['POST', 'GET', 'GET']);
    expect(
        adapter.requests.first.uri,
        Uri.parse(
            'https://auth.harrydekat.dev/api/auth/custom-login/initiate'));
    expect(
        adapter.requests.last.uri,
        Uri.parse(
            'https://auth.harrydekat.dev/api/auth/custom-login/status/$id'));
  });

  test('TV stops pairing when the phone uses another gateway', () async {
    final adapter = _GatewayAdapter([
      initiation(),
      {'status': 'switch_gateway', 'userGatewayUrl': 'https://example.com'},
    ]);
    final gateway = TvGateway(adapter: adapter);
    addTearDown(gateway.close);
    final cancel = CancelToken();
    final request = await gateway.start(cancel);
    await expectLater(
        gateway.poll(request, cancel),
        throwsA(isA<TvGatewayException>().having((error) => error.reason,
            'reason', TvGatewayFailure.differentGateway)));
    expect(adapter.requests, hasLength(2));
  });
}
