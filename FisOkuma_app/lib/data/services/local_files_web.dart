import 'dart:typed_data';

import 'package:flutter/painting.dart';

bool fileExists(String path) => false;

Future<void> deleteFile(String path) async {}

Uint8List readFileSync(String path) => throw UnsupportedError('Web sürümünde yerel dosya yok');

ImageProvider fileImage(String path) => throw UnsupportedError('Web sürümünde yerel dosya yok');
