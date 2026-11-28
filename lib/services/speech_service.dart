import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../head/head_controller.dart';
import '../l10n/strings.dart';

/// Text-to-speech that drives the head's lip sync.
class SpeechService {
  SpeechService(this.head);

  final HeadController head;
  final FlutterTts _tts = FlutterTts();
  bool _ready = false;
  int _session = 0;
  List<String> _languages = const [];

  bool get isSpeaking => head.mood == HeadMood.speaking;

  Future<void> _init() async {
    if (_ready) return;
    _ready = true;
    try {
      await _tts.awaitSpeakCompletion(true);
      await _tts.setSpeechRate(defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS
          ? 0.48
          : 0.95);
      await _tts.setPitch(0.95);
      _tts.setProgressHandler((text, start, end, word) => head.onWord(word));
      final langs = await _tts.getLanguages;
      if (langs is List) _languages = langs.map((e) => '$e').toList();
    } catch (e) {
      debugPrint('TTS init: $e');
    }
  }

  /// Picks the best available voice language for [lang].
  String _voiceFor(AppLang lang) {
    final wanted = lang == AppLang.en
        ? const ['en-US', 'en-GB', 'en']
        : const ['sr-RS', 'sr-Latn-RS', 'sr', 'hr-HR', 'bs-BA', 'hr'];
    for (final w in wanted) {
      for (final l in _languages) {
        if (l.toLowerCase().replaceAll('_', '-').startsWith(w.toLowerCase())) {
          return l;
        }
      }
    }
    return wanted.first;
  }

  Future<void> speak(String text, AppLang lang) async {
    await stop();
    await _init();
    final session = ++_session;
    final clean = prepareForSpeech(text, lang);
    if (clean.isEmpty) return;

    try {
      await _tts.setLanguage(_voiceFor(lang));
    } catch (_) {}

    head.mood = HeadMood.speaking;
    try {
      for (final chunk in _chunks(clean)) {
        if (session != _session) return;
        await _tts.speak(chunk);
      }
    } catch (e) {
      debugPrint('TTS speak: $e');
    } finally {
      if (session == _session) head.mood = HeadMood.idle;
    }
  }

  Future<void> stop() async {
    _session++;
    try {
      await _tts.stop();
    } catch (_) {}
    if (head.mood == HeadMood.speaking) head.mood = HeadMood.idle;
  }

  /// Removes citation labels and markdown, and uses Latin script for
  /// Serbian so that both Serbian and Croatian voices can read it.
  static String prepareForSpeech(String text, AppLang lang) {
    var s = text
        .replaceAll(RegExp(r'\[(?:[SW]\d+[,;\s]*)+\]'), '')
        .replaceAll(RegExp(r'https?://\S+'), '')
        .replaceAll('**', '')
        .replaceAll(RegExp(r'^\s*[-•*]\s+', multiLine: true), '')
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .replaceAllMapped(RegExp(r' +([.,;:!?])'), (m) => m.group(1)!)
        .trim();
    if (lang.isSerbian) s = cyrillicToLatin(s);
    return s;
  }

  /// Splits long text on sentence boundaries (some engines cap input length).
  static List<String> _chunks(String text, {int max = 380}) {
    final sentences = text.split(RegExp(r'(?<=[.!?])\s+|\n+'));
    final out = <String>[];
    final buf = StringBuffer();
    for (final s in sentences) {
      if (s.trim().isEmpty) continue;
      if (buf.length + s.length > max && buf.isNotEmpty) {
        out.add(buf.toString());
        buf.clear();
      }
      if (buf.isNotEmpty) buf.write(' ');
      buf.write(s.trim());
    }
    if (buf.isNotEmpty) out.add(buf.toString());
    return out;
  }
}
