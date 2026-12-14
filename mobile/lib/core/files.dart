// Saved files (receipts, statements, exports). They go to the app's own Downloads folder, which a test can
// read back: on Android /sdcard/Android/data/<app id>/files/Downloads (adb pull, or Appium pullFile),
// on iOS the app's Documents/Downloads folder.
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

Future<Directory> downloadsDir() async {
  Directory? base;
  if (Platform.isAndroid) {
    try {
      base = await getExternalStorageDirectory();
    } catch (_) {/* fall back below */}
  }
  base ??= await getApplicationDocumentsDirectory();
  final d = Directory('${base.path}/Downloads');
  if (!await d.exists()) await d.create(recursive: true);
  return d;
}

/// Writes [bytes] as [name] in the Downloads folder and returns the file.
Future<File> saveDownload(String name, List<int> bytes) async {
  final dir = await downloadsDir();
  final f = File('${dir.path}/$name');
  await f.writeAsBytes(bytes, flush: true);
  return f;
}

Future<List<File>> listDownloads() async {
  final dir = await downloadsDir();
  final files = dir.listSync().whereType<File>().toList()..sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
  return files;
}

Future<void> shareFile(File f) => SharePlus.instance.share(ShareParams(files: [XFile(f.path)], subject: f.uri.pathSegments.last));
