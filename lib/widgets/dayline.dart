import 'package:flutter/widgets.dart';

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
              SizedBox(
                height: 16 * MediaQuery.textScalerOf(context).scale(1),
                child: LayoutBuilder(
                  builder: (_, bc) => Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (var i = 0; i < m.times.length; i++)
                        Positioned(
                          left: m.times[i].align == 'r'
                              ? null
                              : (m.times[i].x / 100 * bc.maxWidth +
                                    (m.times[i].align == 'start' ? 8 : 0)),
                          right: m.times[i].align == 'r' ? 0 : null,
                          top: 0,
                          child: Opacity(
                            opacity: _iv(700 + i * 60, 200),
                            child: Text(
                              m.times[i].t,
                              style: T.mono(12, w: FontWeight.w600, h: 16 / 12),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ClipRect(
                clipper: _Reveal(_iv(600, 400)),
                child: SizedBox(
                  height: 42,
                  child: LayoutBuilder(
                    builder: (_, bc) => Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(
                              color: K.inkA(.07),
                              borderRadius: BorderRadius.circular(K.r6),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Row(
                              children: [
                                for (var i = 0; i < m.segs.length; i++)
                                  Expanded(
                                    flex: (m.segs[i].w * 100).round(),
                                    child: _seg(m, i),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          left: m.nowX / 100 * bc.maxWidth - 4,
                          top: -9,
                          bottom: -9,
                          child: Opacity(
                            opacity: _iv(1250, 120),
                            child: SizedBox(
                              width: 2,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Positioned.fill(
                                    child: Container(color: K.ink),
                                  ),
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
                                          color: K.paper,
                                          border: Border.all(
                                            color: K.orange,
                                            width: 2.5,
                                          ),
                                          boxShadow:
                                              _pulse.value > 0 &&
                                                  _pulse.value < .7
                                              ? [
                                                  BoxShadow(
                                                    color: K.orange.withValues(
                                                      alpha:
                                                          .6 *
                                                          (1 -
                                                              _pulse.value /
                                                                  .7),
                                                    ),
                                                    spreadRadius:
                                                        9 * _pulse.value / .7,
                                                  ),
                                                ]
                                              : null,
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

  Widget _seg(DayLineModel m, int i) {
    final s = m.segs[i];
    final sep = i > 0
        ? const Border(left: BorderSide(color: K.paper, width: 2))
        : null;
    if (s.gap) {
      final fill = _iv(950, 300);
      return Container(
        decoration: BoxDecoration(border: sep),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: fill,
                heightFactor: 1,
                // the free break: a green frame (full green is kept for
                // the decision)
                child: Container(
                  decoration: BoxDecoration(
                    color: K.paper,
                    border: Border.all(color: K.green, width: 2),
                  ),
                ),
              ),
            ),
            if (s.label != null)
              Center(
                child: Opacity(
                  opacity: _iv(1200, 180),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      s.label!,
                      maxLines: 1,
                      style: T.mono(14, w: FontWeight.w700),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }
    final lab = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Center(
        child: Text(
          s.label ?? '',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: T.mono(12, w: FontWeight.w600, c: s.tbc ? K.muted : K.ink),
        ),
      ),
    );
    return Container(
      decoration: BoxDecoration(border: sep),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (s.cur)
            Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: (m.past / 100) * _iv(950, 300),
                heightFactor: 1,
                child: CustomPaint(
                  painter: HatchPainter(color: K.inkA(.16), period: 6),
                ),
              ),
            ),
          if (s.tbc)
            CustomPaint(
              foregroundPainter: DashedPainter(
                color: K.slate,
                width: 1.5,
                radius: K.r6,
                inset: 4,
              ),
            ),
          lab,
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
