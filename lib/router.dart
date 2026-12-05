import 'package:flutter/services.dart' show SystemNavigator;
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import 'admin/admin_screen.dart';
import 'screens/accueil.dart';
import 'screens/auth.dart';
import 'screens/campy.dart';
import 'screens/capture.dart';
import 'screens/cours.dart';
import 'screens/guide.dart';
import 'screens/home.dart';
import 'screens/infos.dart';
import 'screens/matieres.dart';
import 'screens/onboarding/onboarding.dart';
import 'screens/salles.dart';
import 'state/app_state.dart';
import 'theme/text.dart';
import 'theme/tokens.dart';
import 'widgets/motion.dart';

/// Port of show(n): one screen at a time; a render with animation re-mounts
/// the screen (replays its entrance), a render without does not.
class ScreenRouter extends StatelessWidget {
  const ScreenRouter({super.key});

  static Widget screenFor(AppState app) => switch (app.screen) {
    1 => AccueilScreen(app),
    2 => HomeScreen(app, HomeVariant.maintenant),
    3 => HomeScreen(app, HomeVariant.planB),
    4 => CoursScreen(app),
    5 => SallesScreen(app),
    6 => InfosScreen(app),
    7 => CampyScreen(app),
    8 => CaptureScreen(app),
    10 => OnboardingScreen(app),
    11 => GuideScreen(app),
    12 => MatieresScreen(app),
    13 => AdminScreen(app),
    14 => AuthScreen(app),
    _ => HomeScreen(app, HomeVariant.horsLigne),
  };

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    app.reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (app.initError != null) {
      return ColoredBox(
        color: K.paper,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              app.initError!,
              textAlign: TextAlign.center,
              style: T.body(16, w: FontWeight.w600, h: 1.4),
            ),
          ),
        ),
      );
    }
    // never a blank page: the splash while the data loads
    if (!app.ready) {
      return Motion(
        play: false,
        reduce: false,
        child: SplashPage(onStart: app.requestStart),
      );
    }
    return PopScope(
      canPop: app.screen == 1 || const {2, 3, 9}.contains(app.screen),
      // (the staff dashboard leaves the app from its first page)
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        switch (app.screen) {
          case 8:
            app.back();
          case 10:
            app.obBack();
          case 11:
            app.finishGuide();
          case 13:
            if (!app.admin.back()) {
              app.staff ? SystemNavigator.pop() : app.leaveAdmin();
            }
          case 14:
            app.show(1);
          case 12:
            app.viewAt != null
                ? app.closeViewer()
                : app.matiere != null
                ? app.openMatieres()
                : app.show(4);
          case 7 when app.campySheet != null:
            app.closeCampySheet();
          default:
            app.goTo('now');
        }
      },
      child: Motion(
        play: app.animate,
        reduce: app.reduceMotion,
        child: KeyedSubtree(
          key: ValueKey('s${app.screen}-${app.renderKey}'),
          // keyed by screen: Enter / Kf keyframes replay on every change
          child: KeyedSubtree(key: ValueKey(app.screen), child: screenFor(app)),
        ),
      ),
    );
  }
}
