import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'speech_text.dart';
export 'speech_text.dart' show speechParts;

class GuideAudio extends ChangeNotifier {
  GuideAudio({http.Client? client}) : _client = client ?? http.Client() {
    _player.onPlayerComplete.listen((_) {
      if (_completion?.isCompleted == false) _completion!.complete();
    });
    _loadSettings();
    refresh();
  }
  final http.Client _client;
  final _player = AudioPlayer();
  Completer<void>? _completion;
  bool ready = false,
      serverOnline = false,
      busy = false,
      playing = false,
      _disposed = false;
  double speed = 1.0;
  String statusMessage = 'Проверяем бесплатный голос…';
  String? error;
  int _revision = 0;
  Uri endpoint(String path) {
    const server = String.fromEnvironment('VOICE_SERVER_URL');
    return Uri.parse(
      server.isNotEmpty
          ? server
          : kIsWeb
          ? Uri.base.origin
          : 'http://127.0.0.1:8877',
    ).resolve(path);
  }

  void update() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      speed = (prefs.getDouble('speech_speed') ?? 1.0).clamp(.85, 1.2);
    } catch (_) {}
    update();
  }

  Future<void> setSpeed(double value) async {
    await stop();
    speed = value.clamp(.85, 1.2);
    update();
    try {
      (await SharedPreferences.getInstance()).setDouble('speech_speed', speed);
    } catch (_) {}
  }

  Future<void> refresh() async {
    try {
      final r = await _client
          .get(endpoint('/api/voice/status'))
          .timeout(const Duration(seconds: 5));
      final data = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      serverOnline = r.statusCode == 200;
      ready =
          serverOnline &&
          data['ready'] == true &&
          data['provider'] == 'piper-local';
      statusMessage = ready
          ? 'Denis · русский нейроголос готов. Без ключа и оплаты.'
          : 'Локальный голос пока недоступен. Переоткройте просмотр приложения.';
    } catch (_) {
      serverOnline = false;
      ready = false;
      statusMessage =
          'Голосовой сервер недоступен. Переоткройте просмотр приложения.';
    }
    update();
  }

  Future<void> _stopPlayback() async {
    busy = false;
    playing = false;
    if (_completion?.isCompleted == false) _completion!.complete();
    _completion = null;
    try {
      await _player.stop();
    } catch (_) {}
    update();
  }

  Future<void> stop() async {
    _revision++;
    await _stopPlayback();
  }

  Future<void> speak(String text) async {
    final revision = ++_revision;
    await _stopPlayback();
    if (_disposed || revision != _revision) return;
    error = null;
    busy = true;
    update();
    final parts = speechParts(text);
    if (parts.isEmpty) {
      busy = false;
      error = 'В реплике нет текста для озвучки.';
      update();
      return;
    }
    try {
      for (final part in parts) {
        if (_disposed || revision != _revision) return;
        busy = true;
        playing = false;
        update();
        final response = await _client
            .post(
              endpoint('/api/voice'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'text': part, 'speed': speed}),
            )
            .timeout(const Duration(seconds: 45));
        if (_disposed || revision != _revision) return;
        if (response.statusCode != 200) {
          var message =
              'Не удалось подготовить бесплатную озвучку. Попробуйте ещё раз.';
          try {
            message =
                jsonDecode(utf8.decode(response.bodyBytes))['message']
                    as String? ??
                message;
          } catch (_) {}
          throw VoiceFailure(message);
        }
        if (!(response.headers['content-type'] ?? '').startsWith('audio/wav')) {
          throw const VoiceFailure('Не удалось получить звук гида.');
        }
        final done = Completer<void>();
        _completion = done;
        busy = false;
        playing = true;
        ready = true;
        update();
        await _player.play(
          BytesSource(response.bodyBytes, mimeType: 'audio/wav'),
        );
        await done.future.timeout(const Duration(minutes: 3));
      }
    } catch (e) {
      if (!_disposed && revision == _revision) {
        error = e is VoiceFailure ? e.message : 'Не удалось включить звук. Нажмите «Слушать» ещё раз и проверьте громкость устройства.';
      }
    } finally {
      if (!_disposed && revision == _revision) {
        busy = false;
        playing = false;
        update();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _revision++;
    if (_completion?.isCompleted == false) _completion!.complete();
    _client.close();
    _player.dispose();
    super.dispose();
  }
}

class VoiceFailure implements Exception {
  const VoiceFailure(this.message);
  final String message;
}
