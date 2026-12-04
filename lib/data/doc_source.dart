import 'package:image_picker/image_picker.dart';

/// A document picked by the student: local path, extension, mime.
typedef PickedDoc = ({String path, String ext, String mime});

/// Where the document comes from: the photo library (gallery) only — a
/// photo or a screenshot of the timetable / exam list. Swappable in tests.
abstract class DocSource {
  Future<PickedDoc?> pick();
}

class DeviceDocSource implements DocSource {
  final _images = ImagePicker();

  static String _mime(String ext) => switch (ext) {
    'png' => 'image/png',
    'webp' => 'image/webp',
    _ => 'image/jpeg',
  };

  @override
  Future<PickedDoc?> pick() async {
    final x = await _images.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
      maxWidth: 2400,
    );
    final path = x?.path;
    if (path == null) return null;
    var ext = path.split('.').last.toLowerCase();
    if (ext == 'jpeg') ext = 'jpg';
    if (!const ['jpg', 'png', 'webp'].contains(ext)) ext = 'jpg';
    return (path: path, ext: ext, mime: _mime(ext));
  }
}
