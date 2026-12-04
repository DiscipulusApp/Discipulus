import 'package:discipulus/api/authentication.dart';
import 'package:discipulus/api/dummy_magister_api_dart.dart';
import 'package:discipulus/api/magister_api_dart.dart';
import 'package:discipulus/core/tv_session.dart';
import 'package:discipulus/main.dart';
import 'package:discipulus/models/account.dart';
import 'package:isar/isar.dart';

/// A TV has one linked account, which may contain several learner profiles.
class TvAccount {
  static Future<List<Profile>> signIn({TokenSet? session}) async {
    final Uri endpoint;
    final Magister api;
    if (session == null) {
      endpoint = Uri.parse('discipulus://demo');
      api = DummyMagister();
    } else {
      endpoint = await Authentication.apiEndpoint(session);
      if (endpoint.scheme != 'https' ||
          endpoint.userInfo.isNotEmpty ||
          (endpoint.host != 'magister.net' &&
              !endpoint.host.endsWith('.magister.net'))) {
        throw const FormatException('Ongeldig adres voor Magister.');
      }
      api = Magister(
        apiEndpoint: endpoint,
        tokenSet: () async => session,
      )..showSnackbars = false;
    }

    final identity = await api.account;
    final account = DiscipulusAccount(
      tokenSet: null,
      endPoint: endpoint.toString(),
      id: identity.persoon.id,
      permissions: identity.groep.expand((group) => group.privileges).toList(),
    );
    final existing = await isar.discipulusAccounts.get(account.uuid);
    if (session != null) await TvSession.store(account.uuid, session);
    try {
      if (existing == null) {
        await account.fill(sync: false);
      } else {
        existing.permissions = account.permissions;
        existing.save();
      }
      return await isar.profiles.where().findAll();
    } catch (_) {
      if (session != null && existing == null) {
        await TvSession.remove(account.uuid);
      }
      rethrow;
    }
  }

  static Future<void> signOut() async {
    final accounts = await isar.discipulusAccounts.where().findAll();
    for (final account in accounts) {
      dioInstances.remove(account.uuid)?.close(force: true);
      if (account.usesTvSession) await TvSession.remove(account.uuid);
    }
    // The TV instance uses its own database in Android's no-backup directory.
    await isar.writeTxn(isar.clear);
  }
}
