import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

/// A document picked by the student: local path, extension, mime.
typedef PickedDoc = ({String path, String ext, String mime});

/// At most this many files per import.
const maxDocs = 4;

/// Where the documents come from: files (photos or PDF) or the camera.
/// Swappable in tests.
abstract class DocSource {
  Future<List<PickedDoc>> pickFiles();
  Future<PickedDoc?> camera();

  /// One photo of the gallery.
  Future<PickedDoc?> gallery() async => (await pickFiles()).firstOrNull;

  /// One PDF file.
  Future<PickedDoc?> pdf() async => (await pickFiles()).firstOrNull;

  /// What was picked when Android killed the app while a picker was open.
  Future<List<PickedDoc>> lost();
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

  /// The activity's own picker: its result survives the app being killed.
  static const _channel = MethodChannel('mc/picker');

  static const _photos = ['image/jpeg', 'image/png', 'image/webp'];

  Future<List<PickedDoc>> _pick(
    List<String> mimes, {
    bool multiple = false,
  }) async {
    final paths = await _channel.invokeListMethod<String>('pick', {
      'mimes': mimes,
      'multiple': multiple,
    });
    return [for (final p in paths ?? const <String>[]) docOf(p)];
  }

  @override
  Future<List<PickedDoc>> pickFiles() =>
      _pick(const ['application/pdf', ..._photos], multiple: true);

  @override
  Future<PickedDoc?> pdf() async =>
      (await _pick(const ['application/pdf'])).firstOrNull;

  @override
  Future<PickedDoc?> gallery() async => (await _pick(_photos)).firstOrNull;

  @override
  Future<PickedDoc?> camera() async {
    final x = await _images.pickImage(
      source: ImageSource.camera,
      imageQuality: 90,
      maxWidth: 2400,
    );
    return x == null ? null : docOf(x.path);
  }

  @override
  Future<List<PickedDoc>> lost() async {
    final paths = await _channel.invokeListMethod<String>('lost');
    if (paths != null && paths.isNotEmpty) {
      return [for (final p in paths) docOf(p)];
    }
    // a camera shot
    final r = await _images.retrieveLostData();
    final x = r.file;
    return x == null ? const [] : [docOf(x.path)];
  }
}
