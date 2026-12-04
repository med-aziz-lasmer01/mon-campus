import 'package:flutter/widgets.dart';

import '../theme/text.dart';
import '../theme/tokens.dart';
import 'form_bits.dart';

/// The 12 groups of campus.json, 3 chips per row, one block per programme
/// line (SI1 · SI2 · SI3 · TIC1 · TIC2 · TIC3) in data order. No default.
class GroupGrid extends StatelessWidget {
  const GroupGrid({
    super.key,
    required this.groups,
    required this.selected,
    required this.onPick,
  });
  final List<String> groups;
  final String? selected;
  final ValueChanged<String> onPick;

  static String line(String g) => g.split('-').first;

  @override
  Widget build(BuildContext context) {
    final lines = <String, List<String>>{};
    for (final g in groups) {
      lines.putIfAbsent(line(g), () => []).add(g);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        for (final l in lines.entries)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              SizedBox(
                width: 44,
                height: 48,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ExcludeSemantics(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        l.key,
                        style: T.mono(12, w: FontWeight.w600, c: K.muted),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  spacing: 8,
                  children: [
                    for (var r = 0; r < l.value.length; r += 3)
                      Row(
                        spacing: 8,
                        children: [
                          for (var k = r; k < r + 3; k++)
                            Expanded(
                              child: k < l.value.length
                                  ? PickChip(
                                      l.value[k],
                                      on: l.value[k] == selected,
                                      onTap: () => onPick(l.value[k]),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
      ],
    );
  }
}
