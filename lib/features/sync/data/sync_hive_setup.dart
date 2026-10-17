import 'package:hive/hive.dart';

Future<Box<String>> openSyncMetaBox() => Hive.openBox<String>('sync_meta');