import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;
import 'package:image_picker/image_picker.dart';

Future<Uint8List?> pickImageBytes({required bool fromCamera}) async {
  // First attempt: standard ImagePicker without custom dimension constraints
  try {
    final picker = ImagePicker();
    final XFile? file = await picker.pickImage(
      source: fromCamera ? ImageSource.camera : ImageSource.gallery,
    );
    if (file != null) {
      final bytes = await file.readAsBytes();
      if (bytes.isNotEmpty) return bytes;
    }
    return null;
  } catch (_) {
    // If ImagePicker throws on web (e.g. mobile Safari canvas or interaction restrictions), fallback to direct HTML input
  }

  // Fallback: Direct HTML file input element appended to document body
  try {
    final completer = Completer<Uint8List?>();
    final input = web.HTMLInputElement()
      ..type = 'file'
      ..accept = 'image/*'
      ..style.position = 'fixed'
      ..style.top = '-9999px'
      ..style.left = '-9999px';

    if (fromCamera) {
      input.capture = 'environment';
    }

    web.document.body?.append(input);

    input.onchange = ((web.Event event) {
      final files = input.files;
      if (files != null && files.length > 0) {
        final file = files.item(0);
        if (file != null) {
          final reader = web.FileReader();
          reader.onloadend = ((web.ProgressEvent e) {
            final result = reader.result;
            if (result != null) {
              final arrayBuffer = result as JSArrayBuffer;
              completer.complete(arrayBuffer.toDart.asUint8List());
            } else {
              completer.complete(null);
            }
            input.remove();
          }).toJS;
          reader.onerror = ((web.ProgressEvent e) {
            completer.complete(null);
            input.remove();
          }).toJS;
          reader.readAsArrayBuffer(file);
          return;
        }
      }
      completer.complete(null);
      input.remove();
    }).toJS;

    input.click();
    return await completer.future;
  } catch (e) {
    return null;
  }
}
