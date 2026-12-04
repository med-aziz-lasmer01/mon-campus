import '../data/models.dart';

/// Slot containing [min] (start ≤ min ≤ end, end inclusive), or the NEXT slot
/// when [min] falls in a break. Null outside the teaching day (before the
/// first start or after the last end).
int? slotAt(List<Slot> slots, int min) {
  if (slots.isEmpty || min < slots.first.start || min > slots.last.end) {
    return null;
  }
  for (var i = 0; i < slots.length; i++) {
    if (min <= slots[i].end) return i;
  }
  return null;
}

/// True when [min] is inside slot [i] (not in the break before it).
bool inSlot(List<Slot> slots, int i, int min) =>
    min >= slots[i].start && min <= slots[i].end;
