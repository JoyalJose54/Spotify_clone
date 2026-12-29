import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';

/// Windows' own media panel and the keyboard's media keys. See windows/runner/media_controls.cpp.
class MediaControls {
  static const _channel = MethodChannel('spotify/media_controls');

  static void listen({
    required VoidCallback onPlay,
    required VoidCallback onPause,
    required VoidCallback onNext,
    required VoidCallback onPrevious,
  }) {
    if (kIsWeb || !Platform.isWindows) return;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'play':
          onPlay();
        case 'pause':
          onPause();
        case 'next':
          onNext();
        case 'previous':
          onPrevious();
      }
    });
  }

  static Future<void> update(Song song, {required bool playing}) async {
    if (kIsWeb || !Platform.isWindows) return;
    try {
      await _channel.invokeMethod('update',
          {'title': song.title, 'artist': song.artist, 'image': song.imageUrl, 'playing': playing});
    } catch (e) {
      debugPrint('[MediaControls] $e');
    }
  }
}
