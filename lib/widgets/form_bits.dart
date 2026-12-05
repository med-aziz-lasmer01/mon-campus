import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart'
    show TextField, InputDecoration, InputBorder;

import '../theme/text.dart';
import '../theme/tokens.dart';
import 'basics.dart';
import 'chrome.dart';

/// Field label: mono 12 uppercase.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) =>
      ExcludeSemantics(child: Label(text, ls: 12 * .08));
}

/// Text input of the form: 2px ink, radius 10, min-height 56, placeholder
/// only (never a prefilled value), inline error in ink under the field.
class NoteField extends StatefulWidget {
  const NoteField({
    super.key,
    required this.label,
    required this.hint,
    required this.value,
    required this.onChanged,
    this.error,
    this.maxLength,
    this.capitalization = TextCapitalization.sentences,
    this.action = TextInputAction.done,
    this.obscure = false,
    this.keyboard,
    this.suffix,
  });

  /// Shown at the end of the field (the password's eye).
  final Widget? suffix;
  final bool obscure;
  final TextInputType? keyboard;
  final String label, hint, value;
  final ValueChanged<String> onChanged;
  final String? error;
  final int? maxLength;
  final TextCapitalization capitalization;
  final TextInputAction action;

  @override
  State<NoteField> createState() => _NoteFieldState();
}

class _NoteFieldState extends State<NoteField> {
  late final TextEditingController _ctl = TextEditingController(
    text: widget.value,
  );
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void didUpdateWidget(NoteField old) {
    super.didUpdateWidget(old);
    if (widget.value != _ctl.text) _ctl.text = widget.value;
  }

  @override
  void dispose() {
    _ctl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      FieldLabel(widget.label),
      Semantics(
        label: widget.label,
        textField: true,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: K.paper,
            border: Border.all(color: K.ink, width: 2),
            borderRadius: BorderRadius.circular(K.r10),
            boxShadow: _focus.hasFocus ? K.shadow : null,
          ),
          child: Row(
            children: [
              Expanded(child: TextField(
            controller: _ctl,
            focusNode: _focus,
            onChanged: widget.onChanged,
            textCapitalization: widget.capitalization,
            textInputAction: widget.action,
            obscureText: widget.obscure,
            autocorrect: !widget.obscure && widget.keyboard == null,
            enableSuggestions: !widget.obscure && widget.keyboard == null,
            keyboardType: widget.keyboard,
            inputFormatters: [
              if (widget.maxLength != null)
                LengthLimitingTextInputFormatter(widget.maxLength),
            ],
            cursorColor: K.ink,
            style: T.body(16, h: 1.4),
            scrollPadding: const EdgeInsets.all(96),
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 16,
              ),
              hintText: widget.hint,
              hintStyle: T.body(16, h: 1.4, c: K.muted),
            ),
          )),
              ?widget.suffix,
            ],
          ),
        ),
      ),
      if (widget.error != null)
        Semantics(
          liveRegion: true,
          child: Text(widget.error!, style: T.body(14, w: FontWeight.w600)),
        ),
    ],
  );
}

/// `.seg` — segmented tabs, 2px ink, the active one ink-filled.
class Seg extends StatelessWidget {
  const Seg({
    super.key,
    required this.items,
    required this.active,
    required this.onTap,
    this.labels,
  });
  final List<String> items;
  final int active;
  final ValueChanged<int> onTap;
  final List<String>? labels;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      border: Border.all(color: K.ink, width: 2),
      borderRadius: BorderRadius.circular(K.r10),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(K.r10 - 2),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  border: i == 0
                      ? null
                      : const Border(
                          left: BorderSide(color: K.ink, width: 1.5),
                        ),
                ),
                child: Press(
                  onTap: () => onTap(i),
                  label: labels?[i] ?? items[i],
                  selected: i == active,
                  excludeSemantics: true,
                  noBorder: true,
                  radius: 0,
                  shadow: 0,
                  minWidth: 0,
                  color: i == active ? K.ink : null,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      items[i],
                      maxLines: 1,
                      style: T.mono(
                        14,
                        w: FontWeight.w700,
                        c: i == active ? K.paper : K.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Selectable flat chip (1.5px, radius 6, mono 14), ink-filled when on.
class PickChip extends StatelessWidget {
  const PickChip(
    this.text, {
    super.key,
    required this.on,
    required this.onTap,
    this.label,
  });
  final String text;
  final bool on;
  final VoidCallback onTap;
  final String? label;
  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: label ?? text,
    toggled: on,
    excludeSemantics: true,
    color: on ? K.ink : K.paper,
    bw: 1.5,
    radius: K.r6,
    shadow: 0,
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        maxLines: 1,
        style: T.mono(14, w: FontWeight.w600, c: on ? K.paper : K.ink),
      ),
    ),
  );
}

/// A form sheet: `.sheet`, at most 85 % of the room left by the keyboard,
/// its content scrolls.
class FormSheet extends StatelessWidget {
  const FormSheet({
    super.key,
    required this.label,
    required this.children,
    this.footer = const [],
    this.onDismiss,
  });
  final String label;
  final List<Widget> children, footer;

  /// Pulling the sheet down (by its handle or anywhere that does not scroll)
  /// past 64 px, or flinging it down, calls this.
  final VoidCallback? onDismiss;
  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final room = mq.size.height - mq.viewInsets.bottom - mq.padding.top;
    final sheet = ConstrainedBox(
      constraints: BoxConstraints(maxHeight: room * .85),
      child: SheetBox(
        label: label,
        flexible: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: children,
                ),
              ),
            ),
            ...footer,
          ],
        ),
      ),
    );
    return onDismiss == null
        ? sheet
        : DragDismiss(onDismiss: onDismiss!, child: sheet);
  }
}

/// Follows the finger downwards; dismisses past [distance] or on a fling.
class DragDismiss extends StatefulWidget {
  const DragDismiss({
    super.key,
    required this.onDismiss,
    required this.child,
    this.distance = 64,
  });
  final VoidCallback onDismiss;
  final Widget child;
  final double distance;
  @override
  State<DragDismiss> createState() => _DragDismissState();
}

class _DragDismissState extends State<DragDismiss> {
  double _dy = 0;
  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onVerticalDragUpdate: (d) =>
        setState(() => _dy = (_dy + d.delta.dy).clamp(0, double.infinity)),
    onVerticalDragEnd: (d) {
      if (_dy > widget.distance || (d.primaryVelocity ?? 0) > 700) {
        widget.onDismiss();
      } else {
        setState(() => _dy = 0);
      }
    },
    onVerticalDragCancel: () => setState(() => _dy = 0),
    child: Transform.translate(offset: Offset(0, _dy), child: widget.child),
  );
}

/// Dashed slate line (À CONFIRMER field to complete, conflicts, drops).
class DashLine extends StatelessWidget {
  const DashLine(this.text, {super.key, this.onTap, this.label});
  final String text;
  final VoidCallback? onTap;
  final String? label;
  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Tx(text, style: T.mono(14, w: FontWeight.w500, h: 1.4)),
    );
    if (onTap == null) {
      return CustomPaint(
        foregroundPainter: DashedPainter(
          color: K.slate,
          width: 1.5,
          radius: K.r6,
        ),
        child: SizedBox(width: double.infinity, child: box),
      );
    }
    return Press(
      onTap: onTap,
      label: label ?? Tx.plain(text),
      excludeSemantics: true,
      dashed: true,
      border: K.slate,
      bw: 1.5,
      radius: K.r6,
      shadow: 0,
      color: null,
      align: Alignment.centerLeft,
      child: SizedBox(width: double.infinity, child: box),
    );
  }
}
