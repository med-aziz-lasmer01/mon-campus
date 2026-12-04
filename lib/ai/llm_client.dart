// Campy 2.0: the conversation runs server-side (Edge Function campy-chat);
// the app never holds a key and re-checks every reply (llm_guard).

/// One campus fact sent to the model, with a stable id ("ex:algo",
/// "salle:Salle 7", "dec:now", "moi:cours:wd4s0", …). A null field is written
/// "[À CONFIRMER]".
class Fact {
  const Fact(this.id, this.tool, this.text, {this.status});
  final String id, tool, text;

  /// For room facts: the room's status (ok, me, soon, occ, rep, nv).
  final String? status;
  Map<String, dynamic> toJson() => {
    'id': id,
    'tool': tool,
    'text': text.length > 400 ? text.substring(0, 400) : text,
    'status': ?status,
  };
}

/// One turn of the ASK history.
typedef ChatTurn = ({String role, String text}); // 'student' | 'campy'

/// At most this many turns of the thread are sent, each ≤ [maxTurnLen] chars.
const maxTurns = 12, maxTurnLen = 500, maxFacts = 60;

/// The model's reply, as returned by campy-chat.
class LlmReply {
  const LlmReply({
    required this.kind,
    required this.text,
    this.lang = 'aeb-Latn',
    this.factIds = const [],
    this.suggest = const [],
    this.actionType = 'none',
    this.actionValue = '',
    this.error,
  });

  /// campus | general | refuse.
  final String kind;
  final String lang, text;
  final List<String> factIds, suggest;

  /// none | go_room | open_screen.
  final String actionType, actionValue;

  /// 'quota' | 'busy' | 'llm' | 'auth' | 'network' | 'timeout' — no usable
  /// answer (the student is told, never a silent "I don't know").
  final String? error;

  static LlmReply fail(String why) =>
      LlmReply(kind: 'refuse', text: '', error: why);

  static LlmReply fromJson(Map<String, dynamic> j) {
    final action = j['action'] is Map ? j['action'] as Map : const {};
    String str(Object? v, [String d = '']) => v is String ? v : d;
    List<String> strs(Object? v) => [
      if (v is List)
        for (final x in v)
          if (x is String) x,
    ];
    return LlmReply(
      kind: str(j['kind'], 'refuse'),
      lang: str(j['lang']),
      text: str(j['text']),
      factIds: strs(j['fact_ids']),
      suggest: [
        for (final s in strs(j['suggest']))
          if (s.trim().isNotEmpty && s.length <= 40) s.trim(),
      ].take(3).toList(),
      actionType: str(action['type'], 'none'),
      actionValue: str(action['value']),
      error: j['error'] is String ? j['error'] as String : null,
    );
  }
}

abstract class LlmClient {
  /// Built with the cloud config (a model exists at all).
  bool get configured;

  /// Cloud config present, device online and anonymous session open.
  bool get active;

  /// Sends only {messages, group, now, facts}: never the name, photos, note
  /// text or profile fields. [retry]: the previous reply held an unproven
  /// fact.
  Future<LlmReply> chat(
    List<ChatTurn> messages,
    String group,
    String now,
    List<Fact> facts, {
    bool retry = false,
  });
}

/// Default (no cloud config, tests): Campy is the router only.
class NoLlm implements LlmClient {
  const NoLlm();
  @override
  bool get configured => false;
  @override
  bool get active => false;
  @override
  Future<LlmReply> chat(
    List<ChatTurn> messages,
    String group,
    String now,
    List<Fact> facts, {
    bool retry = false,
  }) async => LlmReply.fail('off');
}
