import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart';

bool fileExists(String path) => File(path).existsSync();

Future<void> deleteFile(String path) async {
  final f = File(path);
  if (await f.exists()) await f.delete();
}

Uint8List readFileSync(String path) => File(path).readAsBytesSync();

ImageProvider fileImage(String path) => FileImage(File(path));
