import 'dart:typed_data';

export 'image_upload_helper_io.dart'
    if (dart.library.html) 'image_upload_helper_web.dart';

Future<Uint8List?> pickImageBytes({required bool fromCamera}) =>
    throw UnsupportedError('Cannot pick image on unsupported platform.');
