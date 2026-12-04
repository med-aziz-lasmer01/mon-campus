import 'package:image_picker/image_picker.dart';

/// Where page photos come from (the camera). Swappable in tests.
abstract class PhotoSource {
  /// Path of the photo taken, or null when cancelled.
  Future<String?> take();
}

class CameraPhotoSource implements PhotoSource {
  final _picker = ImagePicker();
  @override
  Future<String?> take() async {
    final x = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 90,
      maxWidth: 2400,
    );
    return x?.path;
  }
}
