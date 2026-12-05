import 'package:mon_campus/data/cloud_repository.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/admin/admin_repo.dart';
import 'package:mon_campus/ai/llm_client.dart';
import 'package:mon_campus/app.dart';
import 'package:mon_campus/data/file_campus_repository.dart';
import 'package:mon_campus/data/profile_repository.dart';
import 'package:mon_campus/data/sync.dart';
import 'package:mon_campus/notifications/reminders.dart';
import 'package:mon_campus/state/app_state.dart';

import '../fixed_clock.dart';
import '../helpers.dart';

/// Pumps the real App around a prepared AppState at [size] logical px.
Future<AppState> pumpApp(
  WidgetTester t, {
  Size size = const Size(390, 844),
  double textScale = 1,
  FixedClock? clock,
  ProfileRepository? profiles,
  Reminders reminders = const NoReminders(),
  LlmClient llm = const NoLlm(),
  CloudRepository cloud = const NoCloud(),
  CampusSync Function(FileCampusRepository repo)? sync,
  AdminRepo adminRepo = const NoAdmin(),
  Future<String> Function()? campusJson,
}) async {
  late AppState app;
  await t.runAsync(
    () async => app = await makeApp(
      clock: clock,
      profiles: profiles,
      reminders: reminders,
      llm: llm,
      cloud: cloud,
      sync: sync,
      adminRepo: adminRepo,
      campusJson: campusJson,
    ),
  );
  t.view.physicalSize = size * 3;
  t.view.devicePixelRatio = 3;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(() {
    t.view.reset();
    t.platformDispatcher.clearTextScaleFactorTestValue();
  });
  await t.pumpWidget(
    App(
      state: app,
      campus: app.campusRepo,
      user: app.user,
      profiles: app.profiles,
      ai: app.ai,
      clock: app.clock,
    ),
  );
  await t.pump();
  return app;
}

/// Lets every running animation and timer finish.
Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 500));
  }
}

Future<void> finish(WidgetTester t, AppState app) async {
  await settle(t);
  await t.pump(const Duration(seconds: 7));
  app.dispose();
  await t.pumpWidget(const SizedBox());
}
