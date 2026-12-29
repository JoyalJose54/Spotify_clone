import 'dart:async';
import 'package:flutter/material.dart';
import '../services/ingestion_service.dart';
import '../services/firebase_service.dart';
import '../models/models.dart';
import '../utils/song_matcher.dart';

class IngestionProvider extends ChangeNotifier {
  // ── CSV Ingestion State ────────────────────────────────────────────────────
  List<CsvEntryState> csvEntries = [];
  bool csvProcessing = false;
  int csvDoneCount = 0;
  int csvSuccessCount = 0;
  int csvDupCount = 0;
  int csvFailCount = 0;
  String csvActiveTrack = '';
  List<CsvEntryState> pendingDuplicates = [];
  Map<String, String> playlistCache = {};
  List<({String id, String name})> localPlaylists = [];

  // ── YouTube Search Ingestion State ──────────────────────────────────────────
  final Set<String> ingestingVideoIds = {};
  final Map<String, double> ingestionProgress = {};
  final Map<String, bool> doneVideoIds = {};
  final Set<String> fallbackVideoIds = {};
  /// The library's copy of each search result, for results that have one.
  final Map<String, LibraryMatch> libraryMatches = {};

  // Search tab persistent states
  String searchQuery = '';
  List<YouTubeSearchResult> searchResults = [];
  bool isSearching = false;
  String? searchError;

  void setSearchResults(String query, List<YouTubeSearchResult> results, String? error) {
    searchQuery = query;
    searchResults = results;
    searchError = error;
    isSearching = false;
    notifyListeners();
  }

  void setSearchSearching(bool searching) {
    isSearching = searching;
    searchError = null;
    notifyListeners();
  }

  // ── Set CSV Entries ────────────────────────────────────────────────────────
  void setCsvEntries(List<CsvEntryState> entries) {
    csvEntries = entries;
    csvDoneCount = 0;
    csvSuccessCount = 0;
    csvDupCount = 0;
    csvFailCount = 0;
    csvActiveTrack = '';
    pendingDuplicates.clear();
    notifyListeners();
  }

  void clearCsvState() {
    csvEntries = [];
    csvDoneCount = 0;
    csvSuccessCount = 0;
    csvDupCount = 0;
    csvFailCount = 0;
    csvActiveTrack = '';
    pendingDuplicates.clear();
    notifyListeners();
  }

  // ── Start CSV Processing ───────────────────────────────────────────────────
  Future<void> startCsvProcessing({
    required String? selectedPlaylistId,
    required List<Song> cachedTracks,
    required List<({String id, String name})> playlists,
    required void Function(String msg, {bool isError}) showSnack,
  }) async {
    if (csvEntries.isEmpty || csvProcessing) return;

    csvProcessing = true;
    csvDoneCount = 0;
    csvSuccessCount = 0;
    csvDupCount = 0;
    csvFailCount = 0;
    pendingDuplicates.clear();
    notifyListeners();

    // Populate local playlist cache
    playlistCache.clear();
    for (final pl in playlists) {
      playlistCache[pl.name.toLowerCase().trim()] = pl.id;
    }

    for (int i = 0; i < csvEntries.length; i++) {
      if (!csvProcessing) break; // Allow stopping if needed

      final row = csvEntries[i];
      row.status = EntryStatus.processing;
      csvActiveTrack = '${row.entry.title} - ${row.entry.artist}';
      notifyListeners();

      // 1. Resolve Target Playlist Name & ID dynamically
      String? targetPlaylistId;
      final rowPlaylistName = row.entry.playlistName.trim();
      if (rowPlaylistName.isNotEmpty) {
        final cacheKey = rowPlaylistName.toLowerCase();
        if (playlistCache.containsKey(cacheKey)) {
          targetPlaylistId = playlistCache[cacheKey];
        } else {
          row.message = 'Creating playlist...';
          notifyListeners();
          try {
            final newId = await FirebaseService.createPlaylist(name: rowPlaylistName);
            if (newId != null) {
              targetPlaylistId = newId;
              playlistCache[cacheKey] = newId;
              playlists.add((id: newId, name: rowPlaylistName));
            }
          } catch (e) {
            row.status = EntryStatus.failed;
            row.message = 'Failed to create playlist: $e';
            csvFailCount++;
            csvDoneCount = i + 1;
            notifyListeners();
            continue;
          }
        }
      } else {
        targetPlaylistId = selectedPlaylistId;
      }

      if (targetPlaylistId == null || targetPlaylistId.isEmpty) {
        row.status = EntryStatus.failed;
        row.message = 'No target playlist';
        csvFailCount++;
        csvDoneCount = i + 1;
        notifyListeners();
        continue;
      }

      // 2. Is the same recording in the library? The server checks again after finding the video.
      final potentialDup = _findSureMatch(row.entry, cachedTracks);
      if (potentialDup != null) {
        row.status = EntryStatus.duplicate;
        row.message = 'Already in library (Linked)';
        row.trackId = potentialDup.id;
        csvDoneCount = i + 1;
        csvDupCount++;
        notifyListeners();
        try {
          await FirebaseService.addTrackToPlaylist(targetPlaylistId, potentialDup.id);
        } catch (_) {}
        continue;
      }

      // 3. Ingest New Song via Backend
      try {
        final result = await IngestionService.ingestSong(
          title: row.entry.title,
          artist: row.entry.artist,
          playlistId: targetPlaylistId,
        );

        if (result.success) {
          row.status = result.isDuplicate ? EntryStatus.duplicate : EntryStatus.done;
          row.message = result.isDuplicate ? 'Already in library' : 'Added via YouTube ⚡';
          row.trackId = result.trackId;
          if (result.isDuplicate) {
            csvDupCount++;
          } else {
            csvSuccessCount++;
          }
        } else {
          row.status = EntryStatus.failed;
          row.message = result.errorMessage ?? 'Unknown error';
          csvFailCount++;
        }
      } catch (e) {
        row.status = EntryStatus.failed;
        row.message = e.toString();
        csvFailCount++;
      }

      csvDoneCount = i + 1;
      notifyListeners();
    }

    csvProcessing = false;
    csvActiveTrack = '';
    
    // Check if duplicates were found to prompt user dialog when screen is open
    if (csvDupCount > 0) {
      pendingDuplicates = csvEntries.where((e) => e.status == EntryStatus.duplicate).toList();
    } else {
      showSnack(
        'Processed all tracks! Successes: $csvSuccessCount, Failed: $csvFailCount',
        isError: csvFailCount > 0,
      );
    }
    notifyListeners();
  }

  // ── Process Forced Downloads ───────────────────────────────────────────────
  Future<void> startCsvForcedDownloads({
    required List<CsvEntryState> selectedDups,
    required String? selectedPlaylistId,
    required void Function(String msg, {bool isError}) showSnack,
  }) async {
    csvProcessing = true;
    pendingDuplicates.clear();
    notifyListeners();

    for (int i = 0; i < selectedDups.length; i++) {
      final row = selectedDups[i];
      row.status = EntryStatus.processing;
      row.message = 'Force downloading…';
      csvActiveTrack = '${row.entry.title} - ${row.entry.artist}';
      notifyListeners();

      // Resolve playlist ID
      String? targetPlaylistId;
      final rowPlaylistName = row.entry.playlistName.trim();
      if (rowPlaylistName.isNotEmpty) {
        targetPlaylistId = playlistCache[rowPlaylistName.toLowerCase()];
      } else {
        targetPlaylistId = selectedPlaylistId;
      }

      if (targetPlaylistId == null || targetPlaylistId.isEmpty) {
        row.status = EntryStatus.failed;
        row.message = 'No target playlist';
        csvFailCount++;
        csvDupCount--;
        notifyListeners();
        continue;
      }

      // Ingest New Song bypassing duplicate checks
      try {
        final result = await IngestionService.ingestSong(
          title: row.entry.title,
          artist: row.entry.artist,
          playlistId: targetPlaylistId,
          bypassDedup: true,
        );

        if (result.success) {
          row.status = EntryStatus.done;
          row.message = 'Added via YouTube ⚡';
          row.trackId = result.trackId;
          csvSuccessCount++;
          csvDupCount--;
        } else {
          row.status = EntryStatus.failed;
          row.message = result.errorMessage ?? 'Unknown error';
          csvFailCount++;
          csvDupCount--;
        }
      } catch (e) {
        row.status = EntryStatus.failed;
        row.message = e.toString();
        csvFailCount++;
        csvDupCount--;
      }
      notifyListeners();
    }

    csvProcessing = false;
    csvActiveTrack = '';
    notifyListeners();

    showSnack(
      'Forced download complete! Successes: $csvSuccessCount, Failed: $csvFailCount',
      isError: csvFailCount > 0,
    );
  }

  // ── Link Duplicate References ──────────────────────────────────────────────
  Future<void> linkDuplicateReferences({
    required List<CsvEntryState> duplicates,
    required String? selectedPlaylistId,
  }) async {
    if (selectedPlaylistId == null || selectedPlaylistId.isEmpty) return;
    for (final row in duplicates) {
      final trackId = row.trackId;
      if (trackId == null || trackId.isEmpty) continue;

      try {
        await FirebaseService.addTrackToPlaylist(selectedPlaylistId, trackId);
        row.message = 'Already in library (Linked)';
        row.status = EntryStatus.duplicate;
      } catch (e) {
        debugPrint('Error linking duplicate track $trackId: $e');
      }
    }
    notifyListeners();
  }

  // ── Clear Pending Duplicates ───────────────────────────────────────────────
  void clearPendingDuplicates() {
    pendingDuplicates.clear();
    notifyListeners();
  }

  // ── YouTube Search Ingestion ───────────────────────────────────────────────
  Future<void> runSearchIngest({
    required YouTubeSearchResult r,
    required String? selectedPlaylistId,
    required void Function(String msg, {bool isError, IconData? icon}) showSnack,
    bool bypassDedup = false,
  }) async {
    ingestingVideoIds.add(r.videoId);
    _simulateProgress(r.videoId);
    notifyListeners();

    try {
      final result = await IngestionService.ingestSong(
        title: r.title,
        artist: r.artist,
        playlistId: selectedPlaylistId,
        videoId: r.videoId,
        thumbnailUrl: r.thumbnailUrl,
        durationSec: r.durationSec,
        bypassDedup: bypassDedup,
      );

      ingestingVideoIds.remove(r.videoId);
      ingestionProgress.remove(r.videoId);

      if (result.success) {
        doneVideoIds[r.videoId] = result.isDuplicate;
        if (result.fallbackUsed) {
          fallbackVideoIds.add(r.videoId);
        }
        notifyListeners();

        if (result.isDuplicate) {
          showSnack(
            'Song already in library',
            isError: true,
            icon: Icons.info_outline,
          );
        } else {
          showSnack(
            'Track successfully added via YouTube ⚡',
            isError: false,
            icon: Icons.check_circle_outline,
          );
        }
      } else {
        showSnack('Error: ${result.errorMessage}', isError: true);
      }
    } catch (e) {
      ingestingVideoIds.remove(r.videoId);
      ingestionProgress.remove(r.videoId);
      showSnack('Error: $e', isError: true);
    }
    notifyListeners();
  }

  // ── Songs that are already in the library ──────────────────────────────────

  /// Marks the results that are already in the library. Runs again when the library changes.
  void checkResultsAgainstLibrary(List<Song> library) {
    libraryMatches.clear();
    for (final r in searchResults) {
      final matches = matchesFor(r, library);
      if (matches.isNotEmpty) libraryMatches[r.videoId] = matches.first;
    }
    notifyListeners();
  }

  static List<LibraryMatch> matchesFor(YouTubeSearchResult r, List<Song> library) => SongMatcher.findMatches(
        title: r.title,
        artist: r.artist,
        durationMs: r.durationSec * 1000,
        videoId: r.videoId,
        library: library,
      );

  static Song? _findSureMatch(CsvEntry entry, List<Song> library) {
    final matches = SongMatcher.findMatches(title: entry.title, artist: entry.artist, library: library);
    return matches.isNotEmpty && matches.first.result.isSure ? matches.first.song : null;
  }

  /// Puts the library's own copy in the playlist instead of adding a second one.
  Future<bool> useLibrarySong(YouTubeSearchResult r, Song song, String playlistId) async {
    try {
      await FirebaseService.addTrackToPlaylist(playlistId, song.id);
      doneVideoIds[r.videoId] = true;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('[Ingestion] Could not add to the playlist: $e');
      return false;
    }
  }

  // ── Search tab progress simulation ──────────────────────────────────────────
  void _simulateProgress(String videoId) {
    ingestionProgress[videoId] = 0.05;
    notifyListeners();
    Timer.periodic(const Duration(milliseconds: 150), (timer) {
      if (!ingestingVideoIds.contains(videoId)) {
        timer.cancel();
        return;
      }
      final current = ingestionProgress[videoId] ?? 0.05;
      if (current < 0.92) {
        final step = (0.95 - current) * 0.08;
        ingestionProgress[videoId] = current + step;
        notifyListeners();
      } else {
        timer.cancel();
      }
    });
  }
}
