import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'llm_client.dart';

/// Calls the Edge Function `campy-chat` with the anonymous session's JWT.
/// The Gemini key lives only in the Supabase secrets.
class SupabaseLlm implements LlmClient {
  SupabaseLlm(this.client) {
    Connectivity().checkConnectivity().then(_set);
    _sub = Connectivity().onConnectivityChanged.listen(_set);
  }
  final SupabaseClient client;
  bool _online = false;
  StreamSubscription<List<ConnectivityResult>>? _sub;

  void _set(List<ConnectivityResult> r) =>
      _online = r.any((x) => x != ConnectivityResult.none);

  @override
  bool get active => _online && client.auth.currentSession != null;

  @override
  Future<LlmReply> chat(
    List<ChatTurn> messages,
    String group,
    String now,
    List<Fact> facts, {
    bool retry = false,
  }) async {
    try {
      final res = await client.functions.invoke(
        'campy-chat',
        body: {
          'messages': [
            for (final m in messages) {'role': m.role, 'text': m.text},
          ],
          'group': group,
          'now': now,
          'facts': [for (final f in facts) f.toJson()],
          if (retry) 'retry': true,
        },
      );
      final data = res.data;
      if (data is! Map) return LlmReply.fail('llm');
      return LlmReply.fromJson(Map<String, dynamic>.from(data));
    } on FunctionException catch (e) {
      return LlmReply.fail(
        e.status == 429 ? 'quota' : (e.status == 401 ? 'auth' : 'llm'),
      );
    } catch (_) {
      return LlmReply.fail('network');
    }
  }

  void dispose() => _sub?.cancel();
}
