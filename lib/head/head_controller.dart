import 'dart:math' as math;

import 'package:flutter/foundation.dart';

enum HeadMood { idle, thinking, speaking }

/// Animation state of the molecular head. Ticked once per frame by
/// [MoleculeHead]; the renderer reads the eased values below.
class HeadController extends ChangeNotifier {
  HeadMood _mood = HeadMood.idle;
  HeadMood get mood => _mood;
  set mood(HeadMood m) {
    if (_mood == m) return;
    _mood = m;
    moodListenable.value = m;
    notifyListeners();
  }

  /// Changes only when the mood changes; UI chrome should listen to this
  /// rather than to the controller itself, which ticks every frame.
  final ValueNotifier<HeadMood> moodListenable = ValueNotifier(HeadMood.idle);

  double time = 0;

  // ---- eased outputs (read by the renderer) --------------------------------
  double mouth = 0;
  double thinkAmt = 0;
  double speakAmt = 0;
  double blink = 0;
  double yaw = 0, pitch = 0, roll = 0;
  double gazeX = 0, gazeY = 0;
  double browRaise = 0, browFurrow = 0;

  /// Spoken words so far; each new word fires a burst of neural spikes.
  int words = 0;

  // ---- input -----------------------------------------------------------------
  double yawDrag = 0, pitchDrag = 0;
  bool dragging = false;
  double _lookX = 0, _lookY = 0; // pointer, -1..1
  bool _hasLook = false;

  final _rnd = math.Random();
  double _nextBlink = 2.5, _blinkT = -1;
  double _nextSaccade = 1.0, _saccX = 0, _saccY = 0;
  double _wordEnergy = 0.7, _wordPulse = 0;
  double _nod = 0, _nodVel = 0;

  /// Called on TTS word boundaries to shape lips, nods and brows.
  void onWord(String word) {
    final letters = word.replaceAll(RegExp(r'[^\p{L}]', unicode: true), '');
    if (letters.isEmpty) return;
    final vowels = RegExp(r'[aeiouyаеиоу]', caseSensitive: false).allMatches(letters).length;
    _wordEnergy = (0.45 + vowels / letters.length).clamp(0.45, 1.0);
    _wordPulse = 1;
    words++;
    // longer words get a small nod
    if (letters.length > 6 && _rnd.nextDouble() < 0.5) _nodVel += 0.9;
  }

  /// Pointer position over the head (-1..1), or null when it leaves.
  void lookAt(double? x, double? y) {
    _hasLook = x != null;
    _lookX = x ?? 0;
    _lookY = y ?? 0;
  }

  void tick(double dt) {
    time += dt;
    final t = time;
    double ease(double cur, double target, double rate) =>
        cur + (target - cur) * (1 - math.exp(-rate * dt));

    thinkAmt = ease(thinkAmt, _mood == HeadMood.thinking ? 1 : 0, 3);
    speakAmt = ease(speakAmt, _mood == HeadMood.speaking ? 1 : 0, 6);

    // --- lip sync ------------------------------------------------------------
    _wordPulse = math.max(0, _wordPulse - dt * 4);
    var target = 0.0;
    if (_mood == HeadMood.speaking) {
      final syll = (0.5 + 0.5 * math.sin(t * 13.0)) * (0.55 + 0.45 * math.sin(t * 3.7 + 0.5).abs());
      target = (0.1 + 0.85 * syll * _wordEnergy + 0.2 * _wordPulse).clamp(0.0, 1.0);
    }
    mouth = ease(mouth, target, 18);

    // --- nod: damped spring -------------------------------------------------
    _nodVel += (-40 * _nod - 7 * _nodVel) * dt;
    _nod += _nodVel * dt;

    // --- head pose: layered incommensurate motion ---------------------------
    final idleYaw = 0.22 * math.sin(t * 0.21) + 0.08 * math.sin(t * 0.53 + 1.3) + 0.03 * math.sin(t * 1.7);
    final idlePitch = 0.035 * math.sin(t * 0.17 + 0.7) + 0.015 * math.sin(t * 0.9);
    final lookYaw = _hasLook ? _lookX * 0.35 : 0.0;
    final lookPitch = _hasLook ? -_lookY * 0.15 : 0.0;
    yaw = ease(yaw, idleYaw * (_hasLook ? 0.35 : 1) + lookYaw + yawDrag, 4);
    pitch = ease(pitch, -0.04 + idlePitch + lookPitch + pitchDrag + 0.05 * thinkAmt, 4) + _nod * 0.06;
    roll = ease(roll, 0.03 * math.sin(t * 0.13 + 2.1) + 0.02 * thinkAmt, 3);

    // --- eyes: saccades, thinking glance, pointer -----------------------------
    _nextSaccade -= dt;
    if (_nextSaccade <= 0) {
      final range = _mood == HeadMood.speaking ? 0.35 : 0.8;
      _saccX = (_rnd.nextDouble() * 2 - 1) * range;
      _saccY = (_rnd.nextDouble() * 2 - 1) * range * 0.6;
      _nextSaccade = 0.6 + _rnd.nextDouble() * 2.2;
    }
    var gx = _saccX, gy = _saccY;
    if (_mood == HeadMood.thinking) {
      gx = 0.55 + _saccX * 0.2;
      gy = 0.75 + _saccY * 0.15;
    }
    if (_hasLook) {
      gx = _lookX;
      gy = -_lookY;
    }
    gazeX = ease(gazeX, gx.clamp(-1.0, 1.0), 22);
    gazeY = ease(gazeY, gy.clamp(-1.0, 1.0), 22);

    // --- brows -----------------------------------------------------------------
    browRaise = ease(browRaise, 0.15 + 0.6 * _wordPulse * speakAmt + 0.2 * (gazeY > 0.5 ? 1 : 0), 10);
    browFurrow = ease(browFurrow, thinkAmt * 0.9, 4);

    // --- blinking -----------------------------------------------------------------
    _nextBlink -= dt;
    if (_nextBlink <= 0 && _blinkT < 0) {
      _blinkT = 0;
      _nextBlink = 2.2 + _rnd.nextDouble() * 4;
      if (_rnd.nextDouble() < 0.15) _nextBlink = 0.25; // occasional double blink
    }
    if (_blinkT >= 0) {
      _blinkT += dt;
      const d = 0.17;
      blink = _blinkT < d ? math.sin(_blinkT / d * math.pi) : 0;
      if (_blinkT >= d) _blinkT = -1;
    }

    if (!dragging) {
      yawDrag = ease(yawDrag, 0, 1.2);
      pitchDrag = ease(pitchDrag, 0, 1.2);
    }

    notifyListeners();
  }
}
