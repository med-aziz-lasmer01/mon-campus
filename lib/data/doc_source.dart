import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

/// A document picked by the student: local path, extension, mime.
typedef PickedDoc = ({String path, String ext, String mime});

/// At most this many files per import.
const maxDocs = 4;

/// Where the documents come from: files (photos or PDF) or the camera.
/// Swappable in tests.
abstract class DocSource {
  Future<List<PickedDoc>> pickFiles();
  Future<PickedDoc?> camera();

  /// One photo from the gallery (Campy's "+").
  Future<PickedDoc?> gallery();

  /// One PDF file (Campy's "+").
  Future<PickedDoc?> pdf();
}

PickedDoc docOf(String path) {
  var ext = path.split('.').last.toLowerCase();
  if (ext == 'jpeg') ext = 'jpg';
  if (!const ['jpg', 'png', 'webp', 'pdf'].contains(ext)) ext = 'jpg';
  return (
    path: path,
    ext: ext,
    mime: switch (ext) {
      'pdf' => 'application/pdf',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    },
  );
}

class DeviceDocSource implements DocSource {
  final _images = ImagePicker();

  @override
  Future<List<PickedDoc>> pickFiles() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
    );
    final out = <PickedDoc>[];
    for (final f in files) {
      var path = f.path;
      if (path == null) {
        // not on the local disk (cloud provider): copy it first
        final dir = await getTemporaryDirectory();
        path = '${dir.path}/import-${out.length}-${f.name}';
        await File(path).writeAsBytes(await f.readAsBytes());
      }
      out.add(docOf(path));
    }
    return out;
  }

  @override
  Future<PickedDoc?> pdf() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    final f = files.firstOrNull;
    if (f == null) return null;
    var path = f.path;
    if (path == null) {
      final dir = await getTemporaryDirectory();
      path = '${dir.path}/cours-${f.name}';
      await File(path).writeAsBytes(await f.readAsBytes());
    }
    return docOf(path);
  }

  @override
  Future<PickedDoc?> gallery() async {
    final x = await _images.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
      maxWidth: 2400,
    );
    return x == null ? null : docOf(x.path);
  }

  @override
  Future<PickedDoc?> camera() async {
    final x = await _images.pickImage(
      source: ImageSource.camera,
      imageQuality: 90,
      maxWidth: 2400,
    );
    return x == null ? null : docOf(x.path);
  }
}
