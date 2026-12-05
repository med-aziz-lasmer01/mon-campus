import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart'
    show
        ButtonStyle,
        DatePickerEntryMode,
        DatePickerThemeData,
        Theme,
        ThemeData,
        showDatePicker;

import '../data/models.dart';
import '../l10n/strings_fr.dart';
import '../l10n/templates.dart';
import '../logic/profile_validator.dart';
import '../state/app_state.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import 'basics.dart';
import 'form_bits.dart';
import 'room_picker.dart';

/// Exam sheet: an exam of the student's, or one null field of a campus exam.
class ExamSheet extends StatelessWidget {
  const ExamSheet(this.app, {super.key});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final x = app.ob!.exam!;
    final today = app.today;
    final canDate = today.compareTo(examMaxDate) <= 0;
    return FormSheet(
      key: ValueKey('exam-${x.orig?.id}-${x.fills}-${x.only}'),
      label: S.examSheet,
      onDismiss: app.obCloseSheet,
      footer: [
        Row(
          spacing: 16,
          children: [
            Expanded(
              child: Btn(
                S.enregistrer,
                minHeight: 56,
                enabled: app.examReady,
                onTap: app.obExamSave,
              ),
            ),
            if (x.orig != null)
              TextBtn(S.supprimer, onTap: app.obExamDelete),
          ],
        ),
      ],
      children: [
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  x.fills != null ? x.mat : S.examSheet,
                  style: T.title(20, h: 1.2),
                ),
              ),
            ),
            TextBtn(S.annuler, onTap: app.obCloseSheet),
          ],
        ),
        if (x.only == null)
          NoteField(
            label: S.matiere,
            hint: S.matHint,
            value: x.mat,
            onChanged: app.obExamMat,
            error: x.mat.trim().isEmpty ? null : PV.mat(x.mat),
          ),
        if (x.shows('date'))
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              const FieldLabel(S.sheetDate),
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: Btn(
                      x.date == null
                          ? S.choisirDate
                          : F.dayCaps(Day.parse(x.date!)),
                      kind: BtnKind.sec,
                      enabled: canDate,
                      onTap: () => pickExamDate(context, app),
                    ),
                  ),
                  PickChip(
                    S.jeNeSaisPas,
                    on: x.dateUnknown,
                    onTap: () => app.obExamDate(null),
                  ),
                ],
              ),
            ],
          ),
        if (x.shows('time'))
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Row(
                children: [
                  const Expanded(child: FieldLabel(S.sheetHeure)),
                  Text(
                    x.time == null ? '—' : F.hm(x.time!),
                    style: T.mono(14, w: FontWeight.w700),
                  ),
                ],
              ),
              TimeWheels(
                key: ValueKey('wheels-${x.orig?.id}-${x.fills}'),
                value: x.time,
                onChanged: app.obExamTime,
              ),
              PickChip(
                S.jeNeSaisPas,
                on: x.timeUnknown,
                onTap: () => app.obExamTime(null),
              ),
            ],
          ),
        if (x.shows('room'))
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              const FieldLabel(S.sheetSalle),
              RoomPicker(
                groups: app.campus.roomGroups,
                selected: x.room,
                unknown: x.roomUnknown,
                onPick: app.obExamRoom,
              ),
            ],
          ),
        if (x.error != null)
          Text(x.error!, style: T.body(14, w: FontWeight.w600)),
      ],
    );
  }
}

/// Flutter's date picker in the Field Notebook look, limited to
/// today → 31 July 2027. Nothing is selected until the student picks.
Future<void> pickExamDate(BuildContext context, AppState app) async {
  final x = app.ob!.exam!;
  final d = await notebookDate(context, app.today, x.date);
  if (d != null && app.ob?.exam == x) app.obExamDate(d);
}

/// The notebook date picker; the ISO date picked, or null.
Future<String?> notebookDate(
  BuildContext context,
  Day t,
  String? current,
) async {
  final first = DateTime(t.y, t.m, t.d);
  final last = DateTime(examMaxDate.y, examMaxDate.m, examMaxDate.d);
  DateTime? init;
  if (current != null) {
    final d = Day.parse(current);
    init = DateTime(d.y, d.m, d.d);
    if (init.isBefore(first)) init = null;
  }
  final d = await showDatePicker(
    context: context,
    firstDate: first,
    lastDate: last,
    initialDate: init,
    currentDate: first,
    helpText: S.dateExamen,
    cancelText: S.annuler,
    confirmText: S.ok,
    initialEntryMode: DatePickerEntryMode.calendarOnly,
    barrierColor: K.inkA(.4),
    builder: (ctx, child) =>
        Theme(data: notebookPickerTheme(Theme.of(ctx)), child: child!),
  );
  return d == null ? null : Day(d.year, d.month, d.day).iso;
}

ThemeData notebookPickerTheme(ThemeData base) {
  WidgetStateProperty<Color?> by(Color sel, Color dis, Color def) =>
      WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? sel
            : s.contains(WidgetState.disabled)
            ? dis
            : def,
      );
  final button = ButtonStyle(
    foregroundColor: const WidgetStatePropertyAll(K.ink),
    overlayColor: const WidgetStatePropertyAll(Color(0x00000000)),
    textStyle: WidgetStatePropertyAll(T.body(14, w: FontWeight.w700)),
    minimumSize: const WidgetStatePropertyAll(Size(64, 48)),
  );
  return base.copyWith(
    colorScheme: base.colorScheme.copyWith(
      primary: K.green,
      onPrimary: K.white,
      surface: K.paper,
      onSurface: K.ink,
      surfaceTint: const Color(0x00000000),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: K.paper,
      surfaceTintColor: const Color(0x00000000),
      elevation: 0,
      shadowColor: const Color(0x00000000),
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: K.ink, width: 2),
        borderRadius: BorderRadius.circular(K.r10),
      ),
      headerBackgroundColor: K.paper,
      headerForegroundColor: K.ink,
      headerHeadlineStyle: T.title(28),
      headerHelpStyle: T.label(),
      weekdayStyle: T.mono(12, w: FontWeight.w600, c: K.muted),
      dayStyle: T.mono(14, w: FontWeight.w600),
      dayForegroundColor: by(K.white, K.muted, K.ink),
      dayBackgroundColor: by(
        K.green,
        const Color(0x00000000),
        const Color(0x00000000),
      ),
      dayOverlayColor: const WidgetStatePropertyAll(Color(0x00000000)),
      todayForegroundColor: by(K.white, K.muted, K.ink),
      todayBackgroundColor: by(
        K.green,
        const Color(0x00000000),
        const Color(0x00000000),
      ),
      todayBorder: const BorderSide(color: K.ink, width: 1.5),
      yearStyle: T.mono(14, w: FontWeight.w600),
      yearForegroundColor: by(K.white, K.muted, K.ink),
      yearBackgroundColor: by(
        K.green,
        const Color(0x00000000),
        const Color(0x00000000),
      ),
      yearOverlayColor: const WidgetStatePropertyAll(Color(0x00000000)),
      dividerColor: K.ink,
      cancelButtonStyle: button,
      confirmButtonStyle: button,
    ),
  );
}

/// Hour (07–19) and minute (5-minute steps) wheels. The value stays empty
/// ("—") until the student turns or taps a wheel.
class TimeWheels extends StatefulWidget {
  const TimeWheels({super.key, required this.value, required this.onChanged});
  final int? value;
  final ValueChanged<int> onChanged;
  @override
  State<TimeWheels> createState() => _TimeWheelsState();
}

class _TimeWheelsState extends State<TimeWheels> {
  static const hours = [7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19];
  static const mins = [0, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55];
  late final FixedExtentScrollController _h, _m;
  late int _hi, _mi;

  @override
  void initState() {
    super.initState();
    final v = widget.value;
    _hi = v == null ? 0 : hours.indexOf(v ~/ 60).clamp(0, hours.length - 1);
    _mi = v == null ? 0 : mins.indexOf(v % 60).clamp(0, mins.length - 1);
    _h = FixedExtentScrollController(initialItem: _hi);
    _m = FixedExtentScrollController(initialItem: _mi);
  }

  @override
  void dispose() {
    _h.dispose();
    _m.dispose();
    super.dispose();
  }

  void _emit() {
    if (hours[_hi] == 19 && _mi != 0) {
      _mi = 0;
      _m.jumpToItem(0);
    }
    widget.onChanged(hours[_hi] * 60 + mins[_mi]);
  }

  Widget _wheel(
    String label,
    FixedExtentScrollController c,
    List<int> items,
    ValueChanged<int> on,
  ) => Expanded(
    child: Semantics(
      label: label,
      child: SizedBox(
        height: 144,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 48,
              height: 48,
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(color: K.ink, width: 2),
                  borderRadius: BorderRadius.circular(K.r6),
                ),
              ),
            ),
            ListWheelScrollView.useDelegate(
              controller: c,
              itemExtent: 48,
              diameterRatio: 2.4,
              physics: const FixedExtentScrollPhysics(),
              onSelectedItemChanged: on,
              childDelegate: ListWheelChildBuilderDelegate(
                childCount: items.length,
                builder: (_, i) => GestureDetector(
                  excludeFromSemantics: true,
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    c.animateToItem(
                      i,
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOut,
                    );
                    on(i);
                  },
                  child: Center(
                    child: Text(
                      items[i].toString().padLeft(2, '0'),
                      style: T.mono(20, w: FontWeight.w600),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    decoration: BoxDecoration(
      color: K.paper,
      border: Border.all(color: K.ink, width: 2),
      borderRadius: BorderRadius.circular(K.r10),
    ),
    child: Row(
      spacing: 8,
      children: [
        _wheel(S.heures, _h, hours, (i) {
          _hi = i;
          _emit();
        }),
        Text(':', style: T.mono(20, w: FontWeight.w700)),
        _wheel(S.minutes, _m, mins, (i) {
          _mi = i;
          _emit();
        }),
      ],
    ),
  );
}
