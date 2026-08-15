import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';

Future<Uint8List?> pickImageBytes({required bool fromCamera}) async {
  try {
    final picker = ImagePicker();
    final XFile? file = await picker.pickImage(
      source: fromCamera ? ImageSource.camera : ImageSource.gallery,
    );
    if (file == null) return null;
    return await file.readAsBytes();
  } catch (e) {
    return null;
  }
}
