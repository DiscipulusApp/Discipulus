part of '../main.dart';

late final Isar isar;

final List<CollectionSchema<dynamic>> schemas = [
  SettingsSchema,
  ProfileSchema,
  DiscipulusAccountSchema,
  CalendarEventSchema,
  AssignmentSchema,
  AssignmentVersionSchema,
  BronSchema,
  StudiewijzerSchema,
  StudiewijzerOnderdeelSchema,
  BerichtSchema,
  MessagesFolderSchema,
  SchoolyearSchema,
  GradeSchema,
  GradePeriodSchema,
  SubjectSchema,
  ActivitySchema,
  ActivityElementSchema,
  ExternalBronSourceSchema,
];

Future<void> initIsar([disableInspector = false]) async {
  // We do not want to initiate isar multiple times, so we will only initiate it
  // when the storage DIR is set to null.
  if (storageDir == null) {
    if (AppPlatform.isAndroidTv) {
      final path = await AppPlatform.androidTvChannel.invokeMethod<String>('dataDirectory');
      if (path == null) throw StateError('Geen lokale Android TV-opslag beschikbaar.');
      storageDir = Directory(path);
    } else {
      try {
        storageDir = await getApplicationSupportDirectory();
      } on Exception catch (_) {
        // Linux!
        storageDir = Directory.current;
      }
    }

    if (kDebugMode) {
      print("Isar was initiated on path \"${storageDir?.path}\"");
    }

    if (Platform.isLinux && Abi.current() == Abi.linuxArm64) {
      final isarFile = File('${storageDir!.path}/libisar.so');
      try {
        final byteData =
            await rootBundle.load('assets/isar/libisar_linux_arm64.so');
        final bytes = byteData.buffer.asUint8List(
          byteData.offsetInBytes,
          byteData.lengthInBytes,
        );
        if (!await isarFile.exists() ||
            (await isarFile.length()) != bytes.length) {
          await isarFile.writeAsBytes(bytes, flush: true);
        }
      } catch (e) {
        if (kDebugMode) {
          print("Failed to extract libisar.so from assets: $e");
        }
      }

      await Isar.initializeIsarCore(
        libraries: {
          Abi.linuxArm64: isarFile.path,
        },
      );
    } else if (Platform.isWindows && Abi.current() == Abi.windowsArm64) {
      final isarFile = File('${storageDir!.path}/isar_windows_arm64.dll');
      try {
        final byteData =
            await rootBundle.load('assets/isar/isar_windows_arm64.dll');
        final bytes = byteData.buffer.asUint8List(
          byteData.offsetInBytes,
          byteData.lengthInBytes,
        );
        if (!await isarFile.exists() ||
            (await isarFile.length()) != bytes.length) {
          await isarFile.writeAsBytes(bytes, flush: true);
        }
      } catch (e) {
        if (kDebugMode) {
          print("Failed to extract isar_windows_arm64.dll from assets: $e");
        }
      }

      await Isar.initializeIsarCore(
        libraries: {
          Abi.windowsArm64: isarFile.path,
        },
      );
    }

    isar = await Isar.open(
      schemas,
      directory: storageDir!.path,
      inspector: !disableInspector && kDebugMode,
    );
  }
}
