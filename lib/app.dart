import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'admin/admin_repo.dart';
import 'ai/ai_client.dart';
import 'ai/doc_extractor.dart';
import 'ai/llm_client.dart';
import 'data/doc_source.dart';
import 'data/campus_repository.dart';
import 'data/cloud_repository.dart';
import 'data/photo_source.dart';
import 'data/profile_repository.dart';
import 'data/sync.dart';
import 'data/user_repository.dart';
import 'logic/clock.dart';
import 'notifications/push.dart';
import 'notifications/reminders.dart';
import 'router.dart';
import 'screens/accueil.dart';
import 'widgets/motion.dart';
import 'state/app_state.dart';
import 'theme/text.dart';
import 'theme/tokens.dart';

/// MON CAMPUS. Every implementation is injected, so data, AI, clock and
/// notifications can be swapped without touching UI code.
class App extends StatefulWidget {
  const App({
    super.key,
    required this.campus,
    required this.user,
    required this.profiles,
    required this.ai,
    required this.clock,
    this.reminders = const NoReminders(),
    this.sync,
    this.photos,
    this.state,
    this.cloud = const NoCloud(),
    this.llm = const NoLlm(),
    this.docs = const NoDocExtractor(),
    this.docSource,
    this.adminRepo = const NoAdmin(),
    this.push = const NoPush(),
    this.startAsked,
  });

  /// "C'est parti" was tapped before the app was built.
  final bool Function()? startAsked;
  final AdminRepo adminRepo;
  final Push push;
  final CloudRepository cloud;
  final LlmClient llm;
  final DocExtractor docs;
  final DocSource? docSource;
  final CampusRepository campus;
  final UserRepository user;
  final ProfileRepository profiles;
  final AiClient ai;
  final Clock clock;
  final Reminders reminders;
  final CampusSync? sync;
  final PhotoSource? photos;

  /// Pre-built state (tests); otherwise built from the parameters.
  final AppState? state;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      app.lifecycle(state);

  late final AppState app =
      widget.state ??
      (AppState(
          campusRepo: widget.campus,
          user: widget.user,
          profiles: widget.profiles,
          ai: widget.ai,
          clock: widget.clock,
          reminders: widget.reminders,
          sync: widget.sync,
          photos: widget.photos,
          cloud: widget.cloud,
          llm: widget.llm,
          docs: widget.docs,
          docSource: widget.docSource,
          adminRepo: widget.adminRepo,
          push: widget.push,
        )
        ..startWanted = (widget.startAsked?.call() ?? false)
        ..init());

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.state == null) app.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: const SystemUiOverlayStyle(
      statusBarColor: K.paper,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: K.paper,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
    child: ChangeNotifierProvider.value(
      value: app,
      child: _material(const ScreenRouter()),
    ),
  );
}

/// The splash drawn at once, while the services still start.
class StartupSplash extends StatelessWidget {
  const StartupSplash({super.key, required this.onStart});
  final VoidCallback onStart;
  @override
  Widget build(BuildContext context) => _material(
    Motion(play: false, reduce: false, child: SplashPage(onStart: onStart)),
  );
}

Widget _material(Widget screen) => MaterialApp(
  title: 'MON CAMPUS',
  debugShowCheckedModeBanner: false,
  color: K.paper,
  // French dates in the exam date picker; no other Material UI is shown
  locale: const Locale('fr'),
  supportedLocales: const [Locale('fr')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  theme: ThemeData(
    useMaterial3: true,
    fontFamily: 'Inter',
    scaffoldBackgroundColor: K.paper,
    canvasColor: K.paper,
    colorScheme: const ColorScheme.light(
      primary: K.ink,
      onPrimary: K.paper,
      secondary: K.green,
      onSecondary: K.white,
      surface: K.paper,
      onSurface: K.ink,
      error: K.red,
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: K.ink,
      selectionColor: K.amberHl,
      selectionHandleColor: K.ink,
    ),
    splashFactory: NoSplash.splashFactory,
    highlightColor: const Color(0x00000000),
  ),
  home: Material(
    type: MaterialType.transparency,
    child: DefaultTextStyle(
      style: T.body(16),
      child: ColoredBox(color: K.paper, child: screen),
    ),
  ),
);
