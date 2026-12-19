import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:web/web.dart' as web;

@JS('AudioContext')
extension type _AudioContext._(JSObject _) implements JSObject {
  external factory _AudioContext();
  external double get currentTime;
  external double get sampleRate;
  external _AudioNode get destination;
  external String get state;
  external JSPromise<JSAny?> resume();
  external _OscillatorNode createOscillator();
  external _GainNode createGain();
  external _BiquadFilterNode createBiquadFilter();
  external _AudioBuffer createBuffer(
    int numberOfChannels,
    int length,
    double sampleRate,
  );
  external _AudioBufferSourceNode createBufferSource();
}

@JS()
extension type _AudioNode._(JSObject _) implements JSObject {
  external void connect(_AudioNode destination);
  external void disconnect();
}

@JS()
extension type _AudioParam._(JSObject _) implements JSObject {
  external set value(double v);
  external void setValueAtTime(double value, double startTime);
  external void exponentialRampToValueAtTime(double value, double endTime);
}

@JS()
extension type _GainNode._(JSObject _) implements _AudioNode {
  external _AudioParam get gain;
}

@JS()
extension type _OscillatorNode._(JSObject _) implements _AudioNode {
  external set type(String value);
  external _AudioParam get frequency;
  external void start([double when]);
  external void stop([double when]);
}

@JS()
extension type _BiquadFilterNode._(JSObject _) implements _AudioNode {
  external set type(String value);
  external _AudioParam get frequency;
}

@JS()
extension type _AudioBuffer._(JSObject _) implements JSObject {
  external JSFloat32Array getChannelData(int channel);
}

@JS()
extension type _AudioBufferSourceNode._(JSObject _) implements _AudioNode {
  external set buffer(_AudioBuffer? value);
  external set loop(bool value);
  external void start([double when]);
  external void stop([double when]);
}

_AudioContext? _ctx;
_AudioBufferSourceNode? _bufferSource;
_OscillatorNode? _droneOscA;
_OscillatorNode? _droneOscB;
_GainNode? _ambientGain;
Timer? _lofiTimer;
web.HTMLAudioElement? _customAudio;

String _activeMode = 'off';
double _currentVolume = 0.7;

Future<_AudioContext?> _ensureContext() async {
  if (_ctx == null) {
    if (!globalContext.has('AudioContext')) return null;
    _ctx = _AudioContext();
  }
  final ctx = _ctx!;
  if (ctx.state == 'suspended') {
    try {
      await ctx.resume().toDart;
    } catch (_) {
      // Ignore autoplay blocks cleanly.
    }
  }
  return ctx;
}

double _gainForMode(String mode, double volume) {
  final v = volume.clamp(0.0, 1.0);
  return switch (mode) {
    'rain' => 0.14 * v,
    'fireplace' => 0.22 * v,
    'forest' => 0.16 * v,
    'lofi' => 0.14 * v,
    _ => 0.06 * v,
  };
}

Future<void> playCompletionChime() async {
  try {
    final ctx = await _ensureContext();
    if (ctx == null) return;
    final notes = [523.25, 659.25, 783.99];
    final baseTime = ctx.currentTime;
    for (var i = 0; i < notes.length; i++) {
      final startAt = baseTime + i * 0.16;
      final osc = ctx.createOscillator();
      final gain = ctx.createGain();
      osc.type = 'sine';
      osc.frequency.setValueAtTime(notes[i], startAt);
      gain.gain.setValueAtTime(0.001, startAt);
      gain.gain.exponentialRampToValueAtTime(0.16, startAt + 0.03);
      gain.gain.exponentialRampToValueAtTime(0.001, startAt + 0.55);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(startAt);
      osc.stop(startAt + 0.58);
    }
  } catch (_) {
    // Browser autoplay policies may defer audio cleanly.
  }
}

Future<void> setAmbientVolume(double volume) async {
  _currentVolume = volume.clamp(0.0, 1.0);
  try {
    if (_customAudio != null) {
      _customAudio!.volume = _currentVolume;
    }
    final gain = _ambientGain;
    final ctx = _ctx;
    if (gain != null && ctx != null) {
      gain.gain.setValueAtTime(
        _gainForMode(_activeMode, _currentVolume),
        ctx.currentTime,
      );
    }
  } catch (_) {
    // Ignore safely.
  }
}

Future<void> startAmbient(
  String mode, {
  double volume = 0.7,
  String? customUri,
}) async {
  await stopAmbient();
  _activeMode = mode;
  _currentVolume = volume.clamp(0.0, 1.0);

  if (mode == 'custom') {
    if (customUri == null || customUri.isEmpty) return;
    try {
      final audio = web.HTMLAudioElement()
        ..src = customUri
        ..loop = true
        ..volume = _currentVolume;
      _customAudio = audio;
      await audio.play().toDart;
    } catch (_) {
      // Ignore playback interruption safely.
    }
    return;
  }

  try {
    final ctx = await _ensureContext();
    if (ctx == null) return;
    final master = ctx.createGain();
    _ambientGain = master;
    master.gain.setValueAtTime(
      _gainForMode(mode, _currentVolume),
      ctx.currentTime,
    );
    master.connect(ctx.destination);

    if (mode == 'lofi') {
      _startLofiLoop(ctx, master);
      return;
    }

    if (mode == 'rain' || mode == 'fireplace' || mode == 'forest') {
      final sr = ctx.sampleRate;
      final durationSec = mode == 'rain' ? 2 : 4;
      final length = (sr * durationSec).round();
      final buffer = ctx.createBuffer(1, length, sr);
      final random = math.Random(42);
      final samples = Float32List(length);
      var lastOut = 0.0;

      if (mode == 'rain') {
        for (var i = 0; i < length; i++) {
          final white = random.nextDouble() * 2 - 1;
          lastOut = (lastOut + 0.04 * white) / 1.04;
          samples[i] = (lastOut * 2.4).clamp(-0.9, 0.9);
        }
      } else if (mode == 'fireplace') {
        var crackleDecay = 0.0;
        for (var i = 0; i < length; i++) {
          final white = random.nextDouble() * 2 - 1;
          lastOut = (lastOut + 0.025 * white) / 1.025;
          if (random.nextInt(900) == 0) {
            crackleDecay = (random.nextDouble() * 0.7 + 0.25);
          }
          final pop = crackleDecay * (random.nextDouble() * 2 - 1);
          crackleDecay *= 0.985;
          samples[i] = (lastOut * 2.6 + pop * 0.65).clamp(-0.95, 0.95);
        }
      } else {
        // Gentle forest breeze with subtle harmonic birdsong chirps.
        for (var i = 0; i < length; i++) {
          final t = i / sr;
          final white = random.nextDouble() * 2 - 1;
          lastOut = (lastOut + 0.03 * white) / 1.03;
          final swell = 0.55 + 0.45 * math.sin(2 * math.pi * 0.25 * t);
          var bird = 0.0;
          final cycle = t % 4.0;
          if ((cycle > 0.7 && cycle < 0.92) || (cycle > 1.05 && cycle < 1.24)) {
            final local = cycle < 1.0 ? (cycle - 0.7) : (cycle - 1.05);
            final env = math.sin(math.pi * (local / 0.22)).clamp(0.0, 1.0);
            final freq = 1850 + 420 * math.sin(local * 18);
            bird = 0.14 * env * math.sin(2 * math.pi * freq * t);
          }
          samples[i] = (lastOut * 1.8 * swell + bird).clamp(-0.9, 0.9);
        }
      }

      final jsData = buffer.getChannelData(0);
      jsData.toDart.setAll(0, samples);

      final filter = ctx.createBiquadFilter();
      filter.type = 'lowpass';
      filter.frequency.setValueAtTime(
        mode == 'fireplace'
            ? 520
            : mode == 'forest'
                ? 2400
                : 750,
        ctx.currentTime,
      );

      final source = ctx.createBufferSource();
      source.buffer = buffer;
      source.loop = true;
      source.connect(filter);
      filter.connect(master);
      source.start();
      _bufferSource = source;
      return;
    }

    // Default calm drone.
    final oscA = ctx.createOscillator();
    oscA.type = 'sine';
    oscA.frequency.setValueAtTime(220, ctx.currentTime);
    oscA.connect(master);
    oscA.start();
    _droneOscA = oscA;

    final oscB = ctx.createOscillator();
    oscB.type = 'sine';
    oscB.frequency.setValueAtTime(329.63, ctx.currentTime);
    oscB.connect(master);
    oscB.start();
    _droneOscB = oscB;
  } catch (_) {
    // Ignore safely if browser blocks audio before gesture.
  }
}

void _startLofiLoop(_AudioContext ctx, _GainNode master) {
  const chords = <List<double>>[
    [174.61, 220.00, 261.63, 329.63], // Fmaj7
    [164.81, 196.00, 246.94, 293.66], // Em7
    [146.83, 174.61, 220.00, 261.63], // Dm7
    [130.81, 164.81, 196.00, 246.94], // Cmaj7
  ];
  var step = 0;

  void triggerChord() {
    final activeMaster = _ambientGain;
    if (activeMaster == null) return;
    final notes = chords[step % chords.length];
    step += 1;
    final now = ctx.currentTime;
    final filter = ctx.createBiquadFilter();
    filter.type = 'lowpass';
    filter.frequency.setValueAtTime(900, now);
    filter.connect(activeMaster);

    for (final freq in notes) {
      final osc = ctx.createOscillator();
      final env = ctx.createGain();
      osc.type = 'triangle';
      osc.frequency.setValueAtTime(freq, now);
      env.gain.setValueAtTime(0.001, now);
      env.gain.exponentialRampToValueAtTime(0.22, now + 0.18);
      env.gain.exponentialRampToValueAtTime(0.001, now + 2.3);
      osc.connect(env);
      env.connect(filter);
      osc.start(now);
      osc.stop(now + 2.35);
    }
  }

  triggerChord();
  _lofiTimer = Timer.periodic(const Duration(milliseconds: 2400), (_) {
    triggerChord();
  });
}

Future<void> stopAmbient() async {
  _activeMode = 'off';
  _lofiTimer?.cancel();
  _lofiTimer = null;

  try {
    _customAudio?.pause();
    _customAudio?.currentTime = 0;
    _customAudio = null;

    _bufferSource?.stop();
    _bufferSource?.disconnect();
    _bufferSource = null;

    _droneOscA?.stop();
    _droneOscA?.disconnect();
    _droneOscA = null;

    _droneOscB?.stop();
    _droneOscB?.disconnect();
    _droneOscB = null;

    _ambientGain?.disconnect();
    _ambientGain = null;
  } catch (_) {
    _customAudio = null;
    _bufferSource = null;
    _droneOscA = null;
    _droneOscB = null;
    _ambientGain = null;
  }
}
