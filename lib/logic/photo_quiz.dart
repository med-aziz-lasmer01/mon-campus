// Revision of a photographed page (Campy's "+"): what the server proposes is
// kept only when it can be proven from the text read in the photo.
import '../ai/grading.dart';

class PhotoQuestion {
  const PhotoQuestion({
    required this.q,
    required this.attendu,
    required this.cles,
  });
  final String q, attendu;

  /// Every keyword must be in the student's answer (like the Derja check).
  final List<String> cles;

  Map<String, dynamic> toJson() => {'q': q, 'attendu': attendu, 'cles': cles};
  static PhotoQuestion fromJson(Map<String, dynamic> j) => PhotoQuestion(
    q: j['q'] as String,
    attendu: j['attendu'] as String,
    cles: (j['cles'] as List).cast<String>(),
  );
}

/// The questions of a doc-extract "notes" reply. Empty = unreadable (or no
/// usable question). A keyword that is not in the text read is not kept; a
/// question without a keyword is dropped.
List<PhotoQuestion> readNotes(Map<String, dynamic>? j) {
  if (j == null || j['unreadable'] == true) return const [];
  final text = j['text'];
  if (text is! String || text.trim().isEmpty) return const [];
  final out = <PhotoQuestion>[];
  for (final x in j['questions'] is List ? j['questions'] as List : const []) {
    if (x is! Map) continue;
    final q = x['q'], attendu = x['attendu'];
    if (q is! String || q.trim().isEmpty || q.length > 300) continue;
    if (attendu is! String || attendu.trim().isEmpty) continue;
    final cles = [
      for (final k in x['cles'] is List ? x['cles'] as List : const [])
        if (k is String && normW(k).trim().isNotEmpty && hasKey(text, k)) k,
    ];
    if (cles.isEmpty) continue;
    out.add(
      PhotoQuestion(q: q.trim(), attendu: attendu.trim(), cles: cles),
    );
    if (out.length == 3) break;
  }
  return out;
}
