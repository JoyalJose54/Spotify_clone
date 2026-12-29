import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:audioplayers/audioplayers.dart' as ap;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/server_config.dart';
import 'firebase_service.dart';

/// A message about the server that can be shown to the user as it is.
class ServerException implements Exception {
  final String message;
  const ServerException(this.message);
  @override
  String toString() => message;
}

class IngestionResult {
  final bool   success;
  final bool   isDuplicate;
  final bool   fallbackUsed;
  final String engine;
  final String trackId;
  final String secureUrl;
  final String coverUrl;
  final String message;
  final String? errorMessage;

  const IngestionResult({
    required this.success,
    this.isDuplicate  = false,
    this.fallbackUsed = false,
    this.engine       = '',
    this.trackId      = '',
    this.secureUrl    = '',
    this.coverUrl     = '',
    this.message      = '',
    this.errorMessage,
  });

  factory IngestionResult.error(String msg) =>
      IngestionResult(success: false, errorMessage: msg, message: msg);
}

enum IngestionStep {
  checkingDuplicate,
  fetchingMetadata,
  searchingYouTube,
  downloadingAudio,
  fingerprinting,
  uploadingCover,
  uploadingAudio,
  savingToLibrary,
}

extension IngestionStepLabel on IngestionStep {
  String get label {
    switch (this) {
      case IngestionStep.checkingDuplicate:  return 'Checking library…';
      case IngestionStep.fetchingMetadata:   return 'Fetching metadata…';
      case IngestionStep.searchingYouTube:   return 'Finding on YouTube…';
      case IngestionStep.downloadingAudio:   return 'Downloading audio…';
      case IngestionStep.fingerprinting:     return 'Identifying track…';
      case IngestionStep.uploadingCover:     return 'Uploading artwork…';
      case IngestionStep.uploadingAudio:     return 'Uploading audio…';
      case IngestionStep.savingToLibrary:    return 'Saving to library…';
    }
  }
}

class CsvEntry {
  final String title;
  final String artist;
  final String playlistName;
  const CsvEntry({required this.title, required this.artist, this.playlistName = ''});
}

enum EntryStatus { pending, processing, done, failed, duplicate }

class CsvEntryState {
  final CsvEntry entry;
  EntryStatus    status;
  String         message;
  String?        trackId;

  CsvEntryState({required this.entry})
      : status  = EntryStatus.pending,
        message = '';
}

class IngestionService {
  static const String localUrl = 'http://127.0.0.1:8080';

  static bool get _isDesktop => !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  /// The address that answered last, until the app is closed.
  static String? _workingBase;

  /// The address the user typed in, or null.
  static Future<String?> _savedBase() async {
    final saved = (await SharedPreferences.getInstance()).getString('backend_url')?.trim() ?? '';
    // Old addresses that are gone. Someone else may get them one day, so the key must not go there.
    const gone = ['trycloudflare.com', 'removal-magnolia-overhand', '10.0.9.179', '10.0.2.23'];
    if (saved.isEmpty || gone.any(saved.contains)) return null;
    return saved.endsWith('/') ? saved.substring(0, saved.length - 1) : saved;
  }

  // The server runs on this PC, or on another one that is reached through the tunnel
  static Future<String> _getBase() async =>
      _workingBase ?? await _savedBase() ?? (_isDesktop ? localUrl : ServerConfig.tunnelUrl);

  static Future<String> getActiveBackendUrl() => _getBase();

  static Future<void> updateBackendUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    var clean = url.trim();
    if (clean.isNotEmpty && !clean.startsWith('http://') && !clean.startsWith('https://')) {
      clean = 'http://$clean';
    }
    while (clean.endsWith('/')) {
      clean = clean.substring(0, clean.length - 1);
    }
    await prefs.setString('backend_url', clean);
    _workingBase = null;
  }

  // ── Server key (must match INGEST_API_KEY in the server's .env) ──────────

  /// The key typed in the app under Backend Connection, or empty when the built-in one is used.
  static Future<String> getServerKey() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('backend_key')?.trim() ?? '';
  }

  static Future<void> updateServerKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('backend_key', key.trim());
  }

  /// Only for our own server, as they carry its key.
  static Future<Map<String, String>> _headers() async {
    final typedKey = await getServerKey();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return {
      'Content-Type': 'application/json',
      'ngrok-skip-browser-warning': 'true',
      'User-Agent': 'SpotifyClone/1.0',
      // The server refuses requests without this key
      'X-Api-Key': typedKey.isNotEmpty ? typedKey : ServerConfig.key,
      // Tells the server whose waiting list to read
      if (uid != null) 'X-User-Id': uid,
    };
  }

  /// Looks for the server on this PC first, then through the tunnel.
  static Future<bool> isBackendOnline() async {
    final candidates = {
      if (_workingBase != null) _workingBase!,
      if (await _savedBase() case final saved?) saved,
      if (_isDesktop) localUrl,
      ServerConfig.tunnelUrl,
    };
    for (final base in candidates) {
      try {
        final resp = await http.get(Uri.parse('$base/ping'), headers: await _headers()).timeout(const Duration(seconds: 4));
        if (resp.statusCode == 200) {
          _workingBase = base;
          return true;
        }
      } catch (_) {}
    }
    _workingBase = null;
    return false;
  }

  /// Finds the server, tells it whose waiting list to read, and sends deletions made while it was off.
  static Future<void> greetServer() async {
    if (await isBackendOnline()) await retryPendingDeletions();
  }

  static const _refused = 'The server refused the key. Enter INGEST_API_KEY from the server\'s .env file '
      'under Backend Connection.';

  // ── Main ingestion pipeline ──────────────────────────────────────────────
  static Future<IngestionResult> ingestSong({
    required String title,
    required String artist,
    String? playlistId,
    String? videoId,
    String? thumbnailUrl,
    int durationSec = 0,
    bool bypassDedup = false,
    void Function(IngestionStep step)? onProgress,
  }) async {
    try {
      onProgress?.call(IngestionStep.checkingDuplicate);
      final base = await _getBase();

      final body = <String, dynamic>{
        'title':  title,
        'artist': artist,
        if (playlistId != null && playlistId.isNotEmpty) 'playlist_id': playlistId,
        if (videoId    != null && videoId.isNotEmpty)    'video_id':    videoId,
        if (thumbnailUrl != null && thumbnailUrl.isNotEmpty) 'thumbnail_url': thumbnailUrl,
        if (durationSec > 0) 'duration_sec': durationSec,
        'bypass_dedup': bypassDedup,
      };

      final resp = await http
          .post(
            Uri.parse('$base/ingest'),
            headers: await _headers(),
            body: jsonEncode(body),
          )
          .timeout(const Duration(minutes: 5));

      if (resp.statusCode != 200) {
        if (resp.statusCode == 401) return IngestionResult.error(_refused);
        try {
          final errData = jsonDecode(resp.body) as Map<String, dynamic>;
          return IngestionResult.error(errData['error'] as String? ?? 'Backend error ${resp.statusCode}');
        } catch (_) {
          return IngestionResult.error('Backend error (HTTP ${resp.statusCode})');
        }
      }

      final data = jsonDecode(resp.body) as Map<String, dynamic>;

      final isDup = data['duplicate'] == true || data['status'] == 'duplicate';
      final engine = data['engine'] as String? ?? (data['source'] as String? ?? '');
      final fallbackUsed = data['fallback_used'] == true || engine == 'youtube_fallback';
      return IngestionResult(
        success:      true,
        isDuplicate:  isDup,
        fallbackUsed: fallbackUsed,
        engine:       engine,
        trackId:      data['track_id']   as String? ?? '',
        secureUrl:    data['secure_url'] as String? ?? '',
        coverUrl:     data['cover_url']  as String? ?? '',
        message:      data['message']    as String? ?? (isDup ? 'Already in library' : 'Added successfully!'),
      );
    } on SocketException {
      return IngestionResult.error(
        'The song server is off. Start it, or save the song for later.',
      );
    } catch (e) {
      return IngestionResult.error('Ingestion failed: $e');
    }
  }

  // ── Preview – calls /preview endpoint which uses yt-dlp ─────────────────
  static Future<ap.Source?> getPreviewSource(String videoId, {String? title, String? artist}) async {
    // 1. Try iTunes 30-sec preview first (fast, no backend needed)
    if (title != null) {
      try {
        final cleanTitle = title
            .split('|').first
            .replaceAll(RegExp(r'\(.*?\)'), '')
            .replaceAll(RegExp(r'\[.*?\]'), '')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();

        for (final q in [cleanTitle, if (artist != null) '$cleanTitle $artist']) {
          final resp = await http
              .get(Uri.parse('https://itunes.apple.com/search?term=${Uri.encodeComponent(q)}&limit=3&media=music'))
              .timeout(const Duration(seconds: 6));
          if (resp.statusCode == 200) {
            final data = jsonDecode(resp.body);
            for (final track in (data['results'] as List? ?? [])) {
              final url = track['previewUrl'] as String?;
              if (url != null && url.isNotEmpty) return ap.UrlSource(url);
            }
          }
        }
      } catch (_) {}
    }

    // 2. Fallback – ask backend for a yt-dlp stream URL
    try {
      final base = await _getBase();
      final resp = await http
          .get(Uri.parse('$base/preview?video_id=$videoId'), headers: await _headers())
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode == 200) {
        final url = (jsonDecode(resp.body) as Map)['url'] as String?;
        if (url != null && url.isNotEmpty) return ap.UrlSource(url);
      }
    } catch (_) {}

    return null;
  }

  // ── YouTube search (still via backend /search endpoint) ─────────────────
  /// Throws a [ServerException] when the server is off or refuses, so that isn't shown as "no results".
  static Future<List<YouTubeSearchResult>> searchYouTube(String query) async {
    if (query.trim().isEmpty) return [];
    final base = await _getBase();
    final http.Response resp;
    try {
      resp = await http
          .get(Uri.parse('$base/search?q=${Uri.encodeQueryComponent(query)}'), headers: await _headers())
          .timeout(const Duration(seconds: 40));
    } catch (e) {
      debugPrint('[Ingestion] Search error: $e');
      throw const ServerException('The song server is off. You can save the song for later.');
    }
    if (resp.statusCode == 401) throw const ServerException(_refused);
    if (resp.statusCode != 200) throw ServerException('The search failed (error ${resp.statusCode}).');
    final data = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
    return (data['results'] as List? ?? [])
        .map((e) => YouTubeSearchResult.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // ── Deleting a song's files ──────────────────────────────────────────────

  /// Asks the server to delete a song's audio and cover. Remembered until the server confirms, as it
  /// may be switched off right now.
  static Future<void> deleteTrackFiles(String trackId,
      {required String audioPublicId, required String coverPublicId}) async {
    if (audioPublicId.isEmpty && coverPublicId.isEmpty) return;
    final deletion = jsonEncode(
        {'track_id': trackId, 'audio_public_id': audioPublicId, 'cover_public_id': coverPublicId});
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('pending_deletions', [..._pendingDeletions(prefs), deletion]);
    await retryPendingDeletions();
  }

  static List<String> _pendingDeletions(SharedPreferences prefs) =>
      prefs.getStringList('pending_deletions') ?? [];

  static Future<void> retryPendingDeletions() async {
    final prefs = await SharedPreferences.getInstance();
    for (final deletion in _pendingDeletions(prefs)) {
      try {
        final resp = await http
            .post(Uri.parse('${await _getBase()}/delete'), headers: await _headers(), body: deletion)
            .timeout(const Duration(seconds: 30));
        if (resp.statusCode != 200) return;
      } catch (e) {
        debugPrint('[Ingestion] The files are deleted later: $e');
        return;
      }
      // Read again, as another song may have been deleted meanwhile
      await prefs.setStringList(
          'pending_deletions', _pendingDeletions(prefs).where((d) => d != deletion).toList());
    }
  }

  // ── CSV parsing ──────────────────────────────────────────────────────────
  static List<CsvEntry> parseCsv(String csvContent) {
    final lines = const LineSplitter().convert(csvContent.trim());
    if (lines.isEmpty) return [];
    final header = lines.first.toLowerCase();
    final cols = header.split(',').map((c) => c.trim().replaceAll('"', '')).toList();
    int titleIdx  = cols.indexWhere((c) => c.contains('title') || c.contains('song'));
    int artistIdx = cols.indexWhere((c) => c.contains('artist'));
    if (titleIdx  == -1) titleIdx  = 0;
    if (artistIdx == -1) artistIdx = 1;

    final entries = <CsvEntry>[];
    for (final line in lines.skip(1)) {
      if (line.trim().isEmpty) continue;
      final parts  = _splitCsvLine(line);
      if (parts.length <= titleIdx) continue;
      final title  = parts[titleIdx].trim().replaceAll('"', '');
      final artist = artistIdx < parts.length ? parts[artistIdx].trim().replaceAll('"', '') : '';
      if (title.isNotEmpty) entries.add(CsvEntry(title: title, artist: artist));
    }
    return entries;
  }

  static List<String> _splitCsvLine(String line) {
    final result  = <String>[];
    final current = StringBuffer();
    bool inQuotes = false;
    for (int i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') { inQuotes = !inQuotes; }
      else if (ch == ',' && !inQuotes) { result.add(current.toString()); current.clear(); }
      else { current.write(ch); }
    }
    result.add(current.toString());
    return result;
  }

  static Future<List<({String id, String name})>> fetchUserPlaylists() =>
      FirebaseService.fetchUserPlaylists();
}

// ─────────────────────────────────────────────────────────────────────────────
//  YouTubeSearchResult
// ─────────────────────────────────────────────────────────────────────────────
class YouTubeSearchResult {
  final String videoId;
  final String title;
  final String artist;
  final String thumbnailUrl;
  final int    durationSec;

  const YouTubeSearchResult({
    required this.videoId, required this.title, required this.artist,
    required this.thumbnailUrl, required this.durationSec,
  });

  factory YouTubeSearchResult.fromJson(Map<String, dynamic> j) => YouTubeSearchResult(
        videoId:      j['video_id']      ?? '',
        title:        j['title']         ?? '',
        artist:       j['artist']        ?? '',
        thumbnailUrl: j['thumbnail_url'] ?? '',
        durationSec:  (j['duration_sec'] as num?)?.toInt() ?? 0,
      );

  String get formattedDuration {
    final m = durationSec ~/ 60;
    final s = durationSec % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}
