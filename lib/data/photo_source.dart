import 'package:image_picker/image_picker.dart';

/// Where page photos come from (the camera). Swappable in tests.
abstract class PhotoSource {
  /// Path of the photo taken, or null when cancelled.
  Future<String?> take();

  /// The photo of a capture interrupted by the system (Android may kill the
  /// app while the camera is open). Null when there is none.
  Future<String?> retrieveLost();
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

  @override
  Future<String?> retrieveLost() async {
    final r = await _picker.retrieveLostData();
    if (r.isEmpty) return null;
    final files = r.files;
    if (files != null && files.isNotEmpty) return files.first.path;
    return r.file?.path;
  }
}
