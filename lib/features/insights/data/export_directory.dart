import 'dart:io';

import 'package:path_provider/path_provider.dart';

Future<Directory> defaultExportDirectory() async {
  if (Platform.isAndroid) {
    final Directory? external = await getExternalStorageDirectory();
    if (external != null) return external;
  }
  return getApplicationDocumentsDirectory();
}