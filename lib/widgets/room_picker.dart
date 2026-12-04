import 'package:flutter/widgets.dart';

import '../l10n/strings_fr.dart';
import '../theme/text.dart';
import '../theme/tokens.dart';
import 'basics.dart';

/// A room tile (Salles grid and room picker): mono 14 name, "Labo" on its
/// own line, [badges] positioned over the tile.
class RoomTile extends StatelessWidget {
  const RoomTile({
    super.key,
    required this.id,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.color = K.paper,
    this.fg = K.ink,
    this.border = K.ink,
    this.dashed = false,
    this.shadow = 0,
    this.bw = 1.5,
    this.decorationImage,
    this.badges = const [],
    this.toggled,
  });
  final String id, label;
  final VoidCallback onTap;
  final bool selected, dashed;
  final bool? toggled;
  final Color color, fg, border;
  final double shadow, bw;
  final CustomPainter? decorationImage;
  final List<Widget> badges;

  @override
  Widget build(BuildContext context) => Press(
    onTap: onTap,
    label: label,
    selected: selected,
    toggled: toggled,
    excludeSemantics: true,
    color: color,
    border: border,
    dashed: dashed,
    shadow: shadow,
    bw: bw,
    padding: EdgeInsets.zero,
    minHeight: 0,
    minWidth: 0,
    decorationImage: decorationImage,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Center(
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                id.replaceFirst('Labo ', 'Labo\n'),
                textAlign: TextAlign.center,
                style: T.mono(14, w: FontWeight.w600, c: fg, h: 1.15),
              ),
            ),
          ),
        ),
        ...badges,
      ],
    ),
  );
}

/// Room groups (SALLES · INFO · LABOS · AMPHI) as in the Salles screen:
/// a header line, then 4 tiles per row.
class RoomGroups extends StatelessWidget {
  const RoomGroups({
    super.key,
    required this.groups,
    required this.tile,
    this.gap = 24,
  });
  final List<MapEntry<String, List<String>>> groups;
  final Widget Function(String id) tile;
  final double gap;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: gap,
    children: [for (final g in groups) roomGroup(g, tile)],
  );
}

Widget roomGroup(
  MapEntry<String, List<String>> g,
  Widget Function(String id) tile,
) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    Row(
      spacing: 8,
      children: [
        Text(
          g.key,
          style: T.mono(12, w: FontWeight.w600, c: K.muted, ls: .96),
        ),
        Expanded(child: Container(height: 1.5, color: K.inkA(.2))),
      ],
    ),
    const SizedBox(height: 16),
    for (var r = 0; r < g.value.length; r += 4)
      Padding(
        padding: EdgeInsets.only(bottom: r + 4 < g.value.length ? 8 : 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            for (var k = r; k < r + 4; k++)
              Expanded(
                child: k < g.value.length
                    ? tile(g.value[k])
                    : const SizedBox.shrink(),
              ),
          ],
        ),
      ),
  ],
);

/// Room picker of the registration form: the same grid, neutral paper tiles
/// (no occupancy colours), plus a full-width "Je ne sais pas" tile.
class RoomPicker extends StatelessWidget {
  const RoomPicker({
    super.key,
    required this.groups,
    required this.selected,
    required this.unknown,
    required this.onPick,
  });
  final List<MapEntry<String, List<String>>> groups;
  final String? selected;
  final bool unknown;

  /// A room id, or null for "Je ne sais pas".
  final ValueChanged<String?> onPick;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 16,
    children: [
      RoomGroups(
        groups: groups,
        gap: 16,
        tile: (id) {
          final on = id == selected;
          return SizedBox(
            height: 52,
            child: RoomTile(
              id: id,
              label: id,
              toggled: on,
              selected: on,
              color: on ? K.ink : K.paper,
              fg: on ? K.paper : K.ink,
              onTap: () => onPick(id),
            ),
          );
        },
      ),
      SizedBox(
        height: 52,
        child: Press(
          onTap: () => onPick(null),
          label: S.jeNeSaisPas,
          toggled: unknown,
          excludeSemantics: true,
          color: unknown ? K.ink : K.paper,
          shadow: 0,
          child: Text(
            S.jeNeSaisPas,
            style: T.mono(14, w: FontWeight.w600, c: unknown ? K.paper : K.ink),
          ),
        ),
      ),
    ],
  );
}
