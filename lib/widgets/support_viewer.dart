import 'dart:io';

import 'package:flutter/widgets.dart';

import '../data/supports.dart';
import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import 'basics.dart';

/// A subject's materials, full screen: swipe to the next or previous one,
/// pinch to zoom a photo (shown at its full resolution), X to close. A PDF
/// shows the text read in it.
class SupportViewer extends StatefulWidget {
  const SupportViewer({
    super.key,
    required this.items,
    required this.start,
    required this.onClose,
  });
  final List<Support> items;
  final int start;
  final VoidCallback onClose;
  @override
  State<SupportViewer> createState() => _SupportViewerState();
}

class _SupportViewerState extends State<SupportViewer> {
  late final PageController _pages = PageController(initialPage: widget.start);
  late int _at = widget.start;
  bool _zoomed = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: K.ink,
      child: Stack(
        children: [
          PageView.builder(
            controller: _pages,
            // a zoomed photo is moved with the finger, not swiped away
            physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
            itemCount: widget.items.length,
            onPageChanged: (i) => setState(() => _at = i),
            itemBuilder: (_, i) {
              final x = widget.items[i];
              return x.isPdf
                  ? _PdfPage(x)
                  : _Photo(
                      key: ValueKey(x.id),
                      support: x,
                      onZoom: (z) {
                        if (z != _zoomed) setState(() => _zoomed = z);
                      },
                    );
            },
          ),
          Positioned(
            top: pad.top + 8,
            left: 8,
            right: 8,
            child: Row(
              children: [
                Press(
                  onTap: widget.onClose,
                  label: S.fermer,
                  excludeSemantics: true,
                  color: K.paper,
                  shadow: 0,
                  minWidth: 48,
                  child: Text('✕', style: T.title(20, h: 1)),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: K.paper,
                    borderRadius: BorderRadius.circular(K.r6),
                  ),
                  child: Text(
                    '${_at + 1} / ${widget.items.length}',
                    style: T.mono(14, w: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Photo extends StatefulWidget {
  const _Photo({super.key, required this.support, required this.onZoom});
  final Support support;
  final ValueChanged<bool> onZoom;
  @override
  State<_Photo> createState() => _PhotoState();
}

class _PhotoState extends State<_Photo> {
  final _ctl = TransformationController();

  @override
  void initState() {
    super.initState();
    _ctl.addListener(
      () => widget.onZoom(_ctl.value.getMaxScaleOnAxis() > 1.02),
    );
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => InteractiveViewer(
    transformationController: _ctl,
    minScale: 1,
    maxScale: 6,
    child: SizedBox.expand(
      child: Image.file(
        File(widget.support.path),
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => Center(
          child: Text(
            Tpl.supportLabel(0, false),
            style: T.mono(14, c: K.paper),
          ),
        ),
      ),
    ),
  );
}

class _PdfPage extends StatelessWidget {
  const _PdfPage(this.support);
  final Support support;
  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 72, 16, 16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: K.paper,
          borderRadius: BorderRadius.circular(K.r10),
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Text('PDF', style: T.mono(14, w: FontWeight.w700)),
              Text(
                support.text.isEmpty ? S.supportPasLu : support.text,
                style: T.body(16, h: 1.5),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
