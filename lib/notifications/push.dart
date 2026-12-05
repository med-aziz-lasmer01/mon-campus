// Server push (FCM): the phone gives its token and its class to the database;
// the `notify` Edge Function sends. Without Firebase in the build nothing is
// registered and the app keeps its own local notifications.

/// SharedPreferences: this phone is registered for server push, so the app
/// does not notify the announcements a second time itself.
const pushOnKey = 'push.on';

abstract class Push {
  /// Registers this phone for [groupe] (null = no published class: only the
  /// announcements for everyone). False when push is not available.
  Future<bool> register(String? groupe, {required bool annonces});

  /// The profile was erased: nothing more is sent here.
  Future<void> unregister();
}

/// Opens a notification's link outside the app (web links only).
typedef LinkOpener = void Function(String url);

class NoPush implements Push {
  const NoPush();
  @override
  Future<bool> register(String? groupe, {required bool annonces}) async => false;
  @override
  Future<void> unregister() async {}
}
