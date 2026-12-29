import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

import 'equalizer_settings.dart';

/// Plays the music on Windows. It uses media_kit (mpv), as just_audio's Windows player has no equalizer.
class DesktopAudioEngine {
  final Player _player;
  DesktopAudioEngine._(this._player);

  /// Null when media_kit can't start; just_audio is then used, without the equalizer.
  static DesktopAudioEngine? tryCreate() {
    try {
      MediaKit.ensureInitialized();
      return DesktopAudioEngine._(Player(configuration: const PlayerConfiguration(title: 'Spotify')));
    } catch (e) {
      debugPrint('[Audio] media_kit is unavailable: $e');
      return null;
    }
  }

  Stream<bool> get playing => _player.stream.playing;
  Stream<bool> get buffering => _player.stream.buffering;
  Stream<bool> get completed => _player.stream.completed;
  Stream<Duration> get position => _player.stream.position;
  Stream<Duration> get buffered => _player.stream.buffer;
  Stream<Duration> get duration => _player.stream.duration;
  Stream<String> get errors => _player.stream.error;

  bool get isPlaying => _player.state.playing;
  Duration get currentPosition => _player.state.position;
  Duration get currentDuration => _player.state.duration;

  /// [source] is a link or a file on the PC.
  Future<void> open(String source, {bool play = true}) => _player.open(Media(source), play: play);
  Future<void> play() => _player.play();
  Future<void> pause() => _player.pause();
  Future<void> seek(Duration position) => _player.seek(position);

  /// 0 to 1.
  Future<void> setVolume(double volume) {
    _volume = volume;
    // mpv's volume is cubic, so 60 and not 20
    return _player.setVolume(volume * 100 * pow(10, -_headroomDb / 60));
  }

  double _volume = 1;
  double _headroomDb = 0;

  Future<void> setEqualizer(EqSettings settings) async {
    final platform = _player.platform;
    if (platform is! NativePlayer) return;
    _headroomDb = settings.headroomDb;
    await setVolume(_volume);
    await platform.setProperty('af', settings.filter);
  }

  Future<void> dispose() => _player.dispose();
}
