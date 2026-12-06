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
    _scroll.dispose();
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
              // the day as one horizontal bar, hours above it
              ClipRect(
                clipper: _Reveal(_iv(600, 400)),
                child: LayoutBuilder(
                  builder: (context, bc) => _bar(context, m, bc.maxWidth),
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

  final _scroll = ScrollController();
  int _shown = -1;

  String _name(DlSeg s) =>
      s.gap ? (s.label ?? S.libre) : (s.name ?? s.label ?? '');

  TextStyle _style(DlSeg s) => s.gap
      ? T.mono(12, w: FontWeight.w700, c: K.white)
      : T.mono(12, w: FontWeight.w600);

  /// Each session gets at least the width of its longest word, so a name is
  /// wrapped and never cut. A day too full for the card scrolls sideways.
  Widget _bar(BuildContext context, DayLineModel m, double room) {
    final scaler = MediaQuery.textScalerOf(context);
    final dir = Directionality.of(context);
    TextPainter measure(String t, TextStyle st, [double max = 4000]) =>
        TextPainter(
          text: TextSpan(text: t, style: st),
          textDirection: dir,
          textScaler: scaler,
          textAlign: TextAlign.center,
        )..layout(maxWidth: max);
    final hour = measure('00:00', T.mono(12, w: FontWeight.w600)).width;
    final segs = m.segs;
    final least = [
      for (final s in segs)
        [
          hour + 10,
          for (final word in _name(s).split(' '))
            measure(word, _style(s)).width + 14,
          if (!s.gap) 76.0,
        ].reduce((a, b) => a > b ? a : b),
    ];
    // free stretches count less, so the courses keep the room
    final weight = [
      for (final s in segs)
        (s.gap ? (s.to - s.from).clamp(1, 110) : s.to - s.from).clamp(1, 600),
    ];
    final used = least.fold<double>(0, (a, b) => a + b);
    final total = weight.fold<int>(0, (a, b) => a + b);
    final spare = used < room ? room - used : 0.0;
    final w = [
      for (var i = 0; i < segs.length; i++)
        least[i] + spare * weight[i] / (total == 0 ? 1 : total),
    ];
    final width = w.fold<double>(0, (a, b) => a + b);
    final at = <double>[];
    var sum = 0.0;
    for (final x in w) {
      at.add(sum);
      sum += x;
    }
    var height = 42.0;
    for (var i = 0; i < segs.length; i++) {
      final h = measure(_name(segs[i]), _style(segs[i]), w[i] - 10).height + 16;
      if (h > height) height = h;
    }

    // the now dot: inside the course or gap the clock is in
    final now = m.nowMin;
    double? dot;
    var current = 0;
    if (now != null && segs.isNotEmpty) {
      dot = now >= segs.last.to ? width : 0;
      for (var i = 0; i < segs.length; i++) {
        final s = segs[i];
        if (now >= s.from && now <= s.to) {
          current = i;
          dot = at[i] + w[i] * (now - s.from) / (s.to - s.from).clamp(1, 1440);
          break;
        }
        if (now > s.to) {
          current = i;
          dot = at[i] + w[i];
        }
      }
    }
    // a bar wider than the card opens on the current session
    if (current != _shown) {
      _shown = current;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        _scroll.jumpTo(
          (at[current] - 24).clamp(0, _scroll.position.maxScrollExtent),
        );
      });
    }

    final labels = 16 * scaler.scale(1);
    const gapY = 16.0;
    return SingleChildScrollView(
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: width,
        height: labels + gapY + height + 9,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (var i = 0; i < segs.length; i++)
              Positioned(
                left: at[i] + (i == 0 ? 0 : 2),
                top: 0,
                child: Text(
                  F.hm(segs[i].from),
                  style: T.mono(12, w: FontWeight.w600, h: 16 / 12),
                ),
              ),
            if (segs.isNotEmpty && w.last >= hour * 2 + 10)
              Positioned(
                right: 0,
                top: 0,
                child: Text(
                  F.hm(segs.last.to),
                  style: T.mono(12, w: FontWeight.w600, h: 16 / 12),
                ),
              ),
            Positioned(
              left: 0,
              top: labels + gapY,
              width: width,
              height: height,
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: K.inkA(.07),
                  borderRadius: BorderRadius.circular(K.r6),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < segs.length; i++)
                      SizedBox(
                        width: w[i],
                        child: _segment(segs[i], i, m.past),
                      ),
                  ],
                ),
              ),
            ),
            if (dot != null)
              Positioned(
                left: (dot - 1).clamp(0, width - 2),
                top: labels + gapY - 9,
                height: height + 18,
                child: Opacity(
                  opacity: _iv(1250, 120),
                  child: SizedBox(
                    width: 2,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(child: Container(color: K.ink)),
                        Positioned(
                          top: -7,
                          left: -5,
                          child: Transform.scale(
                            scale: _iv(1250, 260, K.spring),
                            child: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: K.orange,
                                border: Border.all(color: K.ink, width: 1.5),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _segment(DlSeg s, int i, double past) {
    final sep = i > 0
        ? const Border(left: BorderSide(color: K.paper, width: 2))
        : null;
    return Container(
      decoration: BoxDecoration(color: s.gap ? K.green : null, border: sep),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (s.now && !s.gap)
            Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: (past / 100) * _iv(950, 300),
                heightFactor: 1,
                child: CustomPaint(
                  painter: HatchPainter(color: K.inkA(.16), period: 6),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Center(
              child: Text(
                _name(s),
                textAlign: TextAlign.center,
                style: _style(s),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Reveal extends CustomClipper<Rect> {
  _Reveal(this.t);
  final double t;
  @override
  Rect getClip(Size size) => Rect.fromLTRB(
    -20,
    -20,
    size.width * t + (t >= 1 ? 20 : 0),
    size.height + 20,
  );
  @override
  bool shouldReclip(_Reveal o) => o.t != t;
}
