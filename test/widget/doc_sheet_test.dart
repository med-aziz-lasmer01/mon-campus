// "Importer mon document" sheet: pull it down by its handle to dismiss.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mon_campus/widgets/form_bits.dart';

void main() {
  Future<int Function()> pump(WidgetTester t) async {
    var closed = 0;
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(size: Size(390, 844)),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: FormSheet(
              label: 'Importer mon document',
              onDismiss: () => closed++,
              children: const [SizedBox(height: 120, child: Text('GALERIE'))],
            ),
          ),
        ),
      ),
    );
    return () => closed;
  }

  testWidgets('a short pull springs back; a long pull dismisses', (t) async {
    final closed = await pump(t);
    final handle = t.getCenter(find.byType(FormSheet)) - const Offset(0, 60);
    await t.dragFrom(handle, const Offset(0, 30));
    await t.pumpAndSettle();
    expect(closed(), 0);
    await t.dragFrom(handle, const Offset(0, 120));
    await t.pumpAndSettle();
    expect(closed(), 1);
  });
}
