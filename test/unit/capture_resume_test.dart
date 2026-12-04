import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

Map<String, Object> pending(String startedAt) => {
  AppState.pendingKey: jsonEncode({
    'matiere': 'Services des réseaux',
    'pageId': 'reseaux-ch1-p19',
    'startedAt': startedAt,
  }),
};

Future<void> idle() => Future<void>.delayed(const Duration(milliseconds: 50));

void main() {
  test('pending capture + lost file → Capture, the photo is read', () async {
    var ocrCalls = 0;
    final photos = FakePhotos(lost: 'lost-photo.jpg');
    final app = await makeApp(
      photos: photos,
      prefs: pending('2026-12-02T11:20:00'),
      ocr: (path) async {
        ocrCalls++;
        return ocrP19(path);
      },
    );
    await idle();
    expect(photos.lostCalls, 1);
    expect(app.screen, 8);
    expect(app.photoPath, 'lost-photo.jpg');
    expect(ocrCalls, 1, reason: 'the shoot() reading path ran');
    expect(app.cap, 'res');
    expect(app.reading!.recognised, isTrue);
    expect(app.capLost, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AppState.pendingKey), isNull);
    app.dispose();
  });

  test('pending capture + no file → Capture with "Photo perdue"', () async {
    final app = await makeApp(
      photos: FakePhotos(),
      prefs: pending('2026-12-02T11:20:00'),
    );
    await idle();
    expect(app.screen, 8);
    expect(app.cap, 'shoot');
    expect(app.capLost, isTrue);
    expect(app.reading, isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AppState.pendingKey), isNull);
    app.dispose();
  });

  test('a pending capture older than 30 min is ignored and cleared', () async {
    final photos = FakePhotos(lost: 'old.jpg');
    final app = await makeApp(
      photos: photos,
      prefs: pending('2026-12-02T10:30:00'),
    );
    expect(photos.lostCalls, 0);
    expect(app.screen, isNot(8));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AppState.pendingKey), isNull);
    app.dispose();
  });

  test('shoot(): pending saved during the camera, cleared after', () async {
    final app = await makeApp();
    app.cam();
    await app.shoot();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AppState.pendingKey), isNull);
    expect(app.cap, 'res');
    app.dispose();
  });
}
