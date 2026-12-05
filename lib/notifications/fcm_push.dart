import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'push.dart';

class FcmPush implements Push {
  FcmPush(
    this.client, {
    required this.signIn,
    required this.show,
    required this.open,
  });

  /// A tap on a notification carrying a link: it opens the source.
  final void Function(String url) open;
  final SupabaseClient client;

  /// Opens the student's session when there is none.
  final Future<bool> Function() signIn;

  /// A message received while the app is open (Android shows nothing then).
  final Future<void> Function(String title, String body, String? url) show;

  void _tapped(RemoteMessage? m) {
    final url = m?.data['url'];
    if (url is String) open(url);
  }

  bool _ready = false;
  String? _groupe;
  bool _annonces = true;

  Future<void> _start() async {
    if (_ready) return;
    // reads android/app/google-services.json, absent in a build without it
    await Firebase.initializeApp();
    FirebaseMessaging.onMessage.listen((m) {
      final n = m.notification;
      if (n != null) {
        final url = m.data['url'];
        unawaited(show(n.title ?? '', n.body ?? '', url is String ? url : null));
      }
    });
    // tapped while the app was in the background, or closed
    FirebaseMessaging.onMessageOpenedApp.listen(_tapped);
    _tapped(await FirebaseMessaging.instance.getInitialMessage());
    // the token stays the send target of the HTTP v1 API the server uses
    // ignore: deprecated_member_use
    FirebaseMessaging.instance.onTokenRefresh.listen(
      (t) => unawaited(_save(t).catchError((Object e) => debugPrint('push: $e'))),
    );
    _ready = true;
  }

  Future<void> _save(String token) async {
    final uid = client.auth.currentUser?.id;
    if (uid == null) return;
    await client.from('push_tokens').upsert({
      'user_id': uid,
      'token': token,
      'groupe_id': _groupe,
      'annonces': _annonces,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  @override
  Future<bool> register(String? groupe, {required bool annonces}) async {
    _groupe = groupe;
    _annonces = annonces;
    final prefs = await SharedPreferences.getInstance();
    try {
      await _start();
      final allowed = await FirebaseMessaging.instance.requestPermission();
      if (allowed.authorizationStatus == AuthorizationStatus.denied ||
          (client.auth.currentUser == null && !await signIn())) {
        return false;
      }
      // ignore: deprecated_member_use
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null) return false;
      await _save(token);
      await prefs.setBool(pushOnKey, true);
      return true;
    } catch (e) {
      debugPrint('push indisponible: $e');
      return false;
    }
  }

  @override
  Future<void> unregister() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(pushOnKey, false);
    try {
      final uid = client.auth.currentUser?.id;
      if (uid != null) {
        await client.from('push_tokens').delete().eq('user_id', uid);
      }
    } catch (e) {
      debugPrint('push: $e');
    }
  }
}
