import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// The only source of "now". Fields of the returned DateTime are Tunis wall time.
abstract class Clock {
  DateTime now();
}

/// The phone's clock, in Africa/Tunis.
class RealClock implements Clock {
  RealClock() {
    if (!_init) {
      tzdata.initializeTimeZones();
      _init = true;
    }
    _loc = tz.getLocation('Africa/Tunis');
  }
  static bool _init = false;
  late final tz.Location _loc;
  tz.Location get location => _loc;

  @override
  DateTime now() => tz.TZDateTime.now(_loc);
}
