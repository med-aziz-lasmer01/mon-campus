import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

/// A document picked by the student: local path, extension, mime.
typedef PickedDoc = ({String path, String ext, String mime});

/// Where the document comes from: 'pdf' | 'photo' (camera) | 'screenshot'
/// (gallery). Swappable in tests.
abstract class DocSource {
  Future<PickedDoc?> pick(String how);
}

class DeviceDocSource implements DocSource {
  final _images = ImagePicker();

  static String _mime(String ext) => switch (ext) {
    'pdf' => 'application/pdf',
    'png' => 'image/png',
    'webp' => 'image/webp',
    _ => 'image/jpeg',
  };

  @override
  Future<PickedDoc?> pick(String how) async {
    String? path;
    if (how == 'pdf') {
      final r = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
      path = r.isEmpty ? null : r.first.path;
    } else {
      final x = await _images.pickImage(
        source: how == 'photo' ? ImageSource.camera : ImageSource.gallery,
        imageQuality: 90,
        maxWidth: 2400,
      );
      path = x?.path;
    }
    if (path == null) return null;
    var ext = path.split('.').last.toLowerCase();
    if (ext == 'jpeg') ext = 'jpg';
    if (!const ['pdf', 'jpg', 'png', 'webp'].contains(ext)) ext = 'jpg';
    return (path: path, ext: ext, mime: _mime(ext));
  }
}
