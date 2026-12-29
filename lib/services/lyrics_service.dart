import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/models.dart';

/// [timeMs] is when the line is sung, or -1 in lyrics without times.
class LyricLine {
  final int timeMs;
  final String text;
  const LyricLine(this.timeMs, this.text);
}

class Lyrics {
  final List<LyricLine> lines;
  final bool isSynced;
  const Lyrics(this.lines, {required this.isSynced});
}

enum LyricsStatus { found, notFound, failed }

class LyricsResult {
  final LyricsStatus status;
  final Lyrics? lyrics;
  const LyricsResult(this.status, [this.lyrics]);
}

class _Match {
  final String synced;
  final String plain;
  final int score;
  final double lengthGap;
  const _Match(this.synced, this.plain, this.score, this.lengthGap);
}

/// Lyrics from lrclib.net, a free lyrics library. Found lyrics are kept on the PC.
/// Works like the Android app's LyricsRepository.kt.
class LyricsService {
  static Future<LyricsResult> load(Song song, int durationMs) async {
    try {
      final file = await _fileFor(song.id);
      final saved = await _readSaved(file, durationMs);
      if (saved != null) return LyricsResult(LyricsStatus.found, saved);

      final match = await _search(song, durationMs);
      if (match == null) return const LyricsResult(LyricsStatus.notFound);
      final lyrics = parse(match.synced, match.plain);
      if (lyrics == null) return const LyricsResult(LyricsStatus.notFound);
      await file.writeAsString(
          jsonEncode({'duration': durationMs, 'synced': match.synced, 'plain': match.plain}));
      return LyricsResult(LyricsStatus.found, lyrics);
    } catch (e) {
      debugPrint('[Lyrics] Search failed: $e');
      return const LyricsResult(LyricsStatus.failed);
    }
  }

  static Future<File> _fileFor(String songId) async {
    final folder = Directory('${(await getApplicationSupportDirectory()).path}/lyrics');
    await folder.create(recursive: true);
    return File('${folder.path}/$songId.json');
  }

  static Future<Lyrics?> _readSaved(File file, int durationMs) async {
    if (!await file.exists()) return null;
    try {
      final saved = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      // The length decides whether the times fit, so lyrics found without it are looked up again
      if (durationMs > 0 && ((saved['duration'] as num) - durationMs).abs() > 3000) return null;
      return parse(saved['synced'] as String, saved['plain'] as String);
    } catch (_) {
      return null;
    }
  }

  // ── Finding the right song ────────────────────────────────────────────────

  static Future<_Match?> _search(Song song, int durationMs) async {
    final title = cleanTitle(song.title);
    if (title.isEmpty) return null;
    // YouTube titles are often "Artist - Song"
    final titles = {title, ...title.split(' - ')}.map(_normalize).where((t) => t.isNotEmpty).toSet();
    final firstArtist = _withoutTopic(song.artist).split(_artistSeparator).first.trim();

    _Match? best;
    for (final query in [
      {'track_name': title, 'artist_name': firstArtist},
      {'track_name': title},
      if (titles.length > 1) {'q': title},
    ]) {
      for (final result in await _fetch(query)) {
        final match = _check(result as Map<String, dynamic>, song, titles, durationMs);
        if (match == null) continue;
        if (best == null ||
            match.score > best.score ||
            (match.score == best.score && match.lengthGap < best.lengthGap)) {
          best = match;
        }
      }
      if (best != null && best.synced.isNotEmpty) return best;
    }
    return best;
  }

  /// Returns null unless it's clearly the same song, as wrong lyrics are worse than none.
  static _Match? _check(Map<String, dynamic> result, Song song, Set<String> titles, int durationMs) {
    String text(String name) => result[name] as String? ?? '';
    if (!titles.contains(_normalize(cleanTitle(text('trackName'))))) return null;

    final ourArtists = _normalize(song.artist);
    final ourTitle = _normalize(song.title);
    final sameArtist = text('artistName')
        .split(_artistSeparator)
        .map(_normalize)
        .any((a) => a.length > 2 && (ourArtists.contains(a) || ourTitle.contains(a)));
    final length = (result['duration'] as num? ?? 0).toDouble();
    final gap = durationMs > 0 ? (length - durationMs / 1000).abs() : 999.0;
    if (!(sameArtist ? durationMs <= 0 || gap <= 15 : gap <= 2)) return null;

    // The times only fit if both recordings have the same length
    final synced = gap <= 3 ? text('syncedLyrics') : '';
    var plain = text('plainLyrics');
    if (plain.isEmpty) plain = text('syncedLyrics').replaceAll(_timeTag, '').trim();
    if (synced.isEmpty && plain.isEmpty) return null;
    return _Match(synced, plain, (synced.isNotEmpty ? 2 : 0) + (sameArtist ? 1 : 0), gap);
  }

  static Future<List<dynamic>> _fetch(Map<String, String> query) async {
    final response = await http.get(Uri.https('lrclib.net', '/api/search', query),
        headers: {'User-Agent': 'SpotifyClone/1.0'}).timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) throw HttpException('HTTP ${response.statusCode}');
    return jsonDecode(utf8.decode(response.bodyBytes)) as List<dynamic>;
  }

  static final _artistSeparator = RegExp(r'\s*(?:,|&|;|/| x | feat\.? | ft\.? )\s*', caseSensitive: false);
  static final _titleEnd = RegExp(r'\s*[|｜⧸]\s*');
  static final _brackets = RegExp(r'[(\[][^)\]]*[)\]]');
  static final _videoWords =
      RegExp(r'\b(official|lyrical|lyrics?|music|full|audio|video|song|4k|hd)\b', caseSensitive: false);
  static final _edges = RegExp(r'^[\s\-–:]+|[\s\-–:]+$');
  // Dart's \w only knows English letters
  static final _notWord = RegExp(r'[^\p{L}\p{M}\p{N}_]', unicode: true);

  static String _withoutTopic(String artist) =>
      artist.endsWith(' - Topic') ? artist.substring(0, artist.length - 8) : artist;

  @visibleForTesting
  static String cleanTitle(String title) => title
      .split(_titleEnd)
      .first
      .replaceAll(_brackets, ' ')
      .replaceAll(_videoWords, ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(_edges, '');

  static String _normalize(String text) => text.toLowerCase().replaceAll(_notWord, '');

  // ── Reading the lyrics ────────────────────────────────────────────────────

  static final _timeTag = RegExp(r'\[(\d{1,3}):(\d{2}(?:\.\d{1,3})?)\]');

  static Lyrics? parse(String synced, String plain) {
    final timed = <LyricLine>[];
    for (final line in const LineSplitter().convert(synced)) {
      final text = line.replaceAll(_timeTag, '').trim();
      // One line can carry several times, for a repeated chorus
      for (final tag in _timeTag.allMatches(line)) {
        timed.add(LyricLine(int.parse(tag[1]!) * 60000 + (double.parse(tag[2]!) * 1000).round(), text));
      }
    }
    timed.sort((a, b) => a.timeMs.compareTo(b.timeMs));
    if (timed.any((l) => l.text.isNotEmpty)) return Lyrics(timed, isSynced: true);

    if (plain.trim().isEmpty) return null;
    return Lyrics(
      const LineSplitter().convert(plain.trim()).map((l) => LyricLine(-1, l.trim())).toList(),
      isSynced: false,
    );
  }
}
