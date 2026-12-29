import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/models.dart';
import 'lyrics_service.dart';

/// Songs saved on the PC for listening without internet.
///
/// Each song is one file named "<song id>.<hash of its link>.m4a", so a song whose link changed is not
/// mixed up. Its name and cover are kept next to it, so the Downloads page also works offline.
class DownloadsService extends ChangeNotifier {
  DownloadsService._();
  static final instance = DownloadsService._();

  static const _atOnce = 3;
  static const _maxAttempts = 5;

  Directory? _folder;
  final Map<String, File> _files = {};
  final Map<String, Song> _songs = {};
  final List<Song> _waiting = [];
  final Set<String> _active = {};
  final Set<String> _cancelled = {};
  int _running = 0;

  Set<String> get downloadedIds => _files.keys.toSet();

  /// The downloaded songs as they were when saved, for when the library can't be loaded.
  List<Song> get songs => _files.keys.map((id) => _songs[id]).whereType<Song>().toList();

  bool isDownloaded(String songId) => _files.containsKey(songId);

  /// Waiting or being downloaded right now.
  bool isActive(String songId) => _active.contains(songId);

  Future<void> init() async {
    if (_folder != null) return;
    try {
      final folder = Directory('${(await getApplicationSupportDirectory()).path}/downloads');
      await folder.create(recursive: true);
      await for (final entry in folder.list()) {
        if (entry is! File) continue;
        final name = entry.uri.pathSegments.last;
        if (name.endsWith('.part')) {
          // Left by a download the app was closed during
          await entry.delete();
        } else if (name.endsWith('.m4a')) {
          _files[name.split('.').first] = entry;
        } else if (name.endsWith('.json')) {
          try {
            final song = _songFromJson(jsonDecode(await entry.readAsString()) as Map<String, dynamic>);
            _songs[song.id] = song;
          } catch (_) {}
        }
      }
      _folder = folder;
      notifyListeners();
    } catch (e) {
      debugPrint('[Downloads] Could not open the folder: $e');
    }
  }

  static String _fileName(Song song) =>
      '${song.id}.${sha256.convert(utf8.encode(song.streamUrl)).toString().substring(0, 24)}.m4a';

  /// The saved file of this song, or null if it isn't downloaded or its audio was replaced since.
  File? fileFor(Song song) {
    final file = _files[song.id];
    if (file == null || !file.existsSync()) return null;
    return file.uri.pathSegments.last == _fileName(song) ? file : null;
  }

  File? coverFor(String songId) {
    final folder = _folder;
    if (folder == null || !_files.containsKey(songId)) return null;
    final file = File('${folder.path}/$songId.jpg');
    return file.existsSync() ? file : null;
  }

  void download(List<Song> songs) {
    if (_folder == null) return;
    for (final song in songs) {
      if (!song.streamUrl.startsWith('https://') || _active.contains(song.id) || fileFor(song) != null) continue;
      _cancelled.remove(song.id);
      _active.add(song.id);
      _waiting.add(song);
    }
    notifyListeners();
    _next();
  }

  /// Stops downloads that haven't finished. Finished songs are kept.
  void cancel(Iterable<String> songIds) {
    for (final id in songIds) {
      if (!_active.contains(id)) continue;
      final before = _waiting.length;
      _waiting.removeWhere((s) => s.id == id);
      if (_waiting.length < before) {
        _active.remove(id);
      } else {
        _cancelled.add(id);
      }
    }
    notifyListeners();
  }

  Future<void> remove(Iterable<String> songIds) async {
    final folder = _folder;
    if (folder == null) return;
    cancel(songIds);
    for (final id in songIds) {
      final song = _files.remove(id);
      _songs.remove(id);
      for (final file in [if (song != null) song, File('${folder.path}/$id.json'), File('${folder.path}/$id.jpg')]) {
        try {
          if (await file.exists()) await file.delete();
        } catch (e) {
          // Windows doesn't delete a file that is playing; it is found again at the next start
          debugPrint('[Downloads] Could not delete: $e');
        }
      }
    }
    notifyListeners();
  }

  void _next() {
    while (_running < _atOnce && _waiting.isNotEmpty) {
      final song = _waiting.removeAt(0);
      _running++;
      _downloadWithRetries(song).whenComplete(() {
        _running--;
        _active.remove(song.id);
        _cancelled.remove(song.id);
        notifyListeners();
        _next();
      });
    }
  }

  Future<void> _downloadWithRetries(Song song) async {
    for (var attempt = 1; attempt <= _maxAttempts; attempt++) {
      try {
        if (await _downloadOnce(song)) await _saveExtras(song);
        return;
      } catch (e) {
        debugPrint('[Downloads] ${song.title}, attempt $attempt: $e');
        if (_cancelled.contains(song.id) || attempt == _maxAttempts) return;
        await Future.delayed(Duration(seconds: 5 * attempt));
        if (_cancelled.contains(song.id)) return;
      }
    }
  }

  /// Returns false when trying again won't help. Throws when it might.
  Future<bool> _downloadOnce(Song song) async {
    final target = File('${_folder!.path}/${_fileName(song)}');
    final partial = File('${target.path}.part');
    final client = http.Client();
    try {
      final response =
          await client.send(http.Request('GET', Uri.parse(song.streamUrl))).timeout(const Duration(seconds: 30));
      // The file is gone from the server
      if (response.statusCode >= 400 && response.statusCode < 500) return false;
      if (response.statusCode != 200) throw HttpException('HTTP ${response.statusCode}');

      final sink = partial.openWrite();
      try {
        await for (final chunk in response.stream.timeout(const Duration(seconds: 30))) {
          if (_cancelled.contains(song.id)) return false;
          sink.add(chunk);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      final expected = response.contentLength;
      if (expected != null && await partial.length() != expected) throw const HttpException('Incomplete download');

      final old = _files[song.id];
      final saved = await partial.rename(target.path);
      _files[song.id] = saved;
      if (old != null && old.path != saved.path) old.delete().ignore();
      _songs[song.id] = song;
      await File('${_folder!.path}/${song.id}.json').writeAsString(jsonEncode(_songToJson(song)));
      notifyListeners();
      return true;
    } finally {
      client.close();
      if (await partial.exists()) partial.delete().ignore();
    }
  }

  /// The cover and lyrics, so they also show without internet. The song still works without them.
  Future<void> _saveExtras(Song song) async {
    try {
      if (song.imageUrl.isNotEmpty) {
        final response = await http.get(Uri.parse(song.imageUrl)).timeout(const Duration(seconds: 30));
        if (response.statusCode == 200) {
          await File('${_folder!.path}/${song.id}.jpg').writeAsBytes(response.bodyBytes);
        }
      }
    } catch (e) {
      debugPrint('[Downloads] No cover: $e');
    }
    if (song.durationMs > 0) await LyricsService.load(song, song.durationMs);
  }

  static Map<String, dynamic> _songToJson(Song s) => {
        'id': s.id, 'title': s.title, 'artist': s.artist, 'album': s.album, 'albumId': s.albumId,
        'imageUrl': s.imageUrl, 'streamUrl': s.streamUrl, 'durationMs': s.durationMs, 'videoId': s.videoId,
      };

  static Song _songFromJson(Map<String, dynamic> j) => Song(
        id: j['id'] as String,
        title: j['title'] as String,
        artist: j['artist'] as String,
        album: j['album'] as String? ?? '',
        albumId: j['albumId'] as String? ?? '',
        imageUrl: j['imageUrl'] as String? ?? '',
        streamUrl: j['streamUrl'] as String? ?? '',
        durationMs: j['durationMs'] as int? ?? 0,
        videoId: j['videoId'] as String? ?? '',
      );
}
