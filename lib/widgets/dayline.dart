import 'package:flutter/widgets.dart';

import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../logic/dayline.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import 'basics.dart';
import 'motion.dart';

/// Ligne du jour (hero variant): current class → green break → next class.
/// Timeline: track 400 ms @600 · times @700+i·60 · fill 300 ms @950 ·
/// room @1200 · now @1250 (+pop, 3 pulses) · foot @1400.
class DayLine extends StatefulWidget {
  const DayLine(this.m, {super.key});
  final DayLineModel m;
  @override
  State<DayLine> createState() => _DayLineState();
}

class _DayLineState extends State<DayLine> with TickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.playOf(context)) {
      _c.forward();
      Future.delayed(const Duration(milliseconds: 1550), () async {
        for (var i = 0; i < 3 && mounted; i++) {
          await _pulse.forward(from: 0);
        }
      });
    } else {
      _c.value = 1;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _pulse.dispose();
    super.dispose();
  }

  double _iv(double start, double dur, [Curve curve = Curves.easeOut]) {
    final ms = _c.value * 1600;
    return curve.transform(((ms - start) / dur).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    return Semantics(
      label: m.aria,
      image: true,
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: Listenable.merge([_c, _pulse]),
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // one line per session: its hours, then its full name
              for (var i = 0; i < m.segs.length; i++)
                Opacity(
                  opacity: _iv(600 + i * 60, 200),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: _row(context, m.segs[i]),
                  ),
                ),
              const SizedBox(height: 8),
              Opacity(
                opacity: _iv(1400, 200),
                child: Tx(
                  m.foot,
                  style: T.mono(12, w: FontWeight.w500),
                  bold: T.mono(12, w: FontWeight.w700, c: K.green),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, DlSeg s) {
    final ink = s.gap ? K.white : K.ink;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return Container(
      constraints: const BoxConstraints(minHeight: 36),
      decoration: BoxDecoration(
        color: s.gap ? K.green : K.inkA(s.cur ? .14 : .07),
        borderRadius: BorderRadius.circular(K.r6),
        border: s.now ? Border.all(color: K.ink, width: 1.5) : null,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        spacing: 8,
        children: [
          // the "now" dot
          SizedBox(
            width: 10,
            child: s.now
                ? Transform.scale(
                    scale: _iv(900, 260, K.spring),
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: K.orange,
                        border: Border.all(color: K.ink, width: 1.5),
                      ),
                    ),
                  )
                : null,
          ),
          SizedBox(
            width: 84 * scale,
            child: Text(
              '${F.hm(s.from)}–${F.hm(s.to)}',
              style: T.mono(12, w: FontWeight.w600, c: ink),
            ),
          ),
          Expanded(
            child: Text(
              s.gap ? (s.label ?? S.libre) : (s.name ?? s.label ?? ''),
              style: T.body(
                14,
                w: s.gap || s.cur ? FontWeight.w700 : FontWeight.w600,
                c: ink,
                h: 1.25,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
