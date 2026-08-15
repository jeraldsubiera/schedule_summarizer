import 'dart:typed_data';
import 'package:image/image.dart' as img;

/// Safely resizes and compresses image bytes to reduce upload payload and memory.
Uint8List compressReceiptImage(Uint8List rawBytes, {int maxDimension = 1000, int quality = 80}) {
  try {
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) return rawBytes;

    img.Image resized = decoded;
    if (decoded.width > maxDimension || decoded.height > maxDimension) {
      if (decoded.width > decoded.height) {
        resized = img.copyResize(decoded, width: maxDimension);
      } else {
        resized = img.copyResize(decoded, height: maxDimension);
      }
    }

    final compressed = img.encodeJpg(resized, quality: quality);
    return Uint8List.fromList(compressed);
  } catch (_) {
    // If decoding or compression fails, fallback safely to original bytes
    return rawBytes;
  }
}
