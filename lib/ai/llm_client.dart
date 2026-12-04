// Campy IA: only for questions the router does not recognise. The model
// runs server-side (Edge Function campy-ask); the app never holds a key.

/// One campus fact sent to the model, with a stable id ("ex:algo",
/// "salle:Salle 7", "dec:now", …). A null field is written "[À CONFIRMER]".
class Fact {
  const Fact(this.id, this.tool, this.text, {this.status});
  final String id, tool, text;

  /// For room facts: the room's status (ok, me, soon, occ, rep, nv). Used by
  /// the guard only; never sent.
  final String? status;
  Map<String, dynamic> toJson() => {'id': id, 'tool': tool, 'text': text};
}

/// The model's reply, as returned by campy-ask.
class LlmReply {
  const LlmReply({
    required this.intent,
    required this.dj,
    required this.factIds,
    this.error,
  });
  final String intent, dj;
  final List<String> factIds;

  /// 'llm' | 'quota' | 'auth' | 'network' — no usable answer.
  final String? error;

  static LlmReply fail(String why) =>
      LlmReply(intent: 'none', dj: '', factIds: const [], error: why);

  static LlmReply fromJson(Map<String, dynamic> j) => LlmReply(
    intent: j['intent'] is String ? j['intent'] as String : 'none',
    dj: j['dj'] is String ? j['dj'] as String : '',
    factIds: [
      for (final x in j['fact_ids'] as List? ?? const [])
        if (x is String) x,
    ],
    error: j['error'] as String?,
  );
}

abstract class LlmClient {
  /// Cloud config present, device online and anonymous session open.
  bool get active;

  /// Sends only {q, group, facts}: never the name, photos, notes, profile
  /// or the Campy history.
  Future<LlmReply> ask(String q, String group, List<Fact> facts);
}

/// Default (no cloud config, tests): Campy is the router only.
class NoLlm implements LlmClient {
  const NoLlm();
  @override
  bool get active => false;
  @override
  Future<LlmReply> ask(String q, String group, List<Fact> facts) async =>
      LlmReply.fail('off');
}
