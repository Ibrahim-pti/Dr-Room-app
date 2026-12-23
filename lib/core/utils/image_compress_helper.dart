import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

/// Client-side image picker & compression helper so visit-report photos
/// upload quickly without putting unnecessary load on the server.
class ImageCompressHelper {
  const ImageCompressHelper._();

  static Future<String?> pickAndCompress({
    ImageSource source = ImageSource.gallery,
    int maxDimension = 1280,
    int quality = 65,
  }) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      maxWidth: maxDimension.toDouble(),
      maxHeight: maxDimension.toDouble(),
      imageQuality: quality,
    );
    if (picked == null) return null;

    return compressFile(
      picked.path,
      maxDimension: maxDimension,
      quality: quality,
    );
  }

  static Future<String> compressFile(
    String path, {
    int maxDimension = 1280,
    int quality = 65,
  }) async {
    try {
      final bytes = await File(path).readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return path;

      var working = decoded;
      if (decoded.width > maxDimension || decoded.height > maxDimension) {
        working = decoded.width >= decoded.height
            ? img.copyResize(decoded, width: maxDimension)
            : img.copyResize(decoded, height: maxDimension);
      }

      final jpgBytes = img.encodeJpg(working, quality: quality);
      if (jpgBytes.length >= bytes.length && bytes.length <= 450 * 1024) {
        return path;
      }

      final outFile = File(
        '${Directory.systemTemp.path}/dr_visit_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await outFile.writeAsBytes(jpgBytes, flush: true);
      return outFile.path;
    } catch (e) {
      debugPrint('ImageCompressHelper fallback: $e');
      return path;
    }
  }
}
