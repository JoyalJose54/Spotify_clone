import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rxdart/rxdart.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';
import '../services/caching_audio_source.dart';
import '../services/desktop_audio_engine.dart';
import '../services/downloads_service.dart';
import '../services/equalizer_settings.dart';
import '../services/firebase_service.dart';
import '../services/media_controls.dart';
import '../utils/play_queue.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  PlayerProvider
//
//  Key design: uses ConcatenatingAudioSource so ExoPlayer's native layer
//  handles track-to-track transitions. This works even when the Flutter Dart
//  isolate is suspended (screen locked, app minimised) because the native
//  media engine drives playback autonomously.
// ─────────────────────────────────────────────────────────────────────────────
class PlayerProvider extends ChangeNotifier {
  AudioPlayer? _player;
  ConcatenatingAudioSource? _playlist;

  // Windows plays through media_kit, which has an equalizer. Null on phones, or if it can't start.
  DesktopAudioEngine? _engine;
  final _engineState = BehaviorSubject<PlayerState>.seeded(PlayerState(false, ProcessingState.idle));
  bool _hasEnded = false;

  final _playQueue = PlayQueue();
  Song?       _currentSong;
  int         _playSessionId    = 0;
  String?     _errorMsg;
  bool        _isLoading        = false;
  String?     _currentPlaylistName;

  List<Song>  get _queue             => _playQueue.songs;
  int         get _queueIndex        => _playQueue.index;

  bool        get isPlaying          => _engine?.isPlaying ?? _player?.playing ?? false;
  Song?       get currentSong        => _currentSong;
  /// The songs in the order they play.
  List<Song>  get queue              => _queue;
  int         get queueIndex         => _queueIndex;
  /// How many songs after the current one the user queued.
  int         get queuedCount        => _playQueue.queuedCount;
  String?     get errorMsg           => _errorMsg;
  bool        get isLoading          => _isLoading;
  bool        get hasCurrentSong     => _currentSong != null;
  String?     get currentPlaylistName => _currentPlaylistName;

  // ── Streams ────────────────────────────────────────────────────────────────

  Stream<PositionData>? get positionDataStream {
    final position = positionStream;
    final duration = durationStream;
    final buffered = _engine != null
        ? _engine!.buffered.startWith(Duration.zero)
        : _player?.bufferedPositionStream;
    if (position == null || duration == null || buffered == null) return null;
    return Rx.combineLatest3(position, buffered, duration,
        (pos, buf, dur) => PositionData(pos, buf, dur ?? Duration.zero));
  }

  Stream<PlayerState>? get playerStateStream =>
      _engine != null ? _engineState.stream : _player?.playerStateStream;
  Stream<bool>?        get playingStream =>
      _engine != null ? _engine!.playing.startWith(isPlaying) : _player?.playingStream;
  Stream<Duration?>?   get durationStream =>
      _engine != null ? _engine!.duration.startWith(_engine!.currentDuration) : _player?.durationStream;
  Stream<Duration>?    get positionStream =>
      _engine != null ? _engine!.position.startWith(_engine!.currentPosition) : _player?.positionStream;

  Duration get position => _engine?.currentPosition ?? _player?.position ?? Duration.zero;
  Duration get duration => _engine?.currentDuration ?? _player?.duration ?? Duration.zero;

  // ── Init ───────────────────────────────────────────────────────────────────

  PlayerProvider() {
    _initTempDir();
    if (!kIsWeb && Platform.isWindows) _initEngine();
    if (_engine == null) _initPlayer();
    _followLikedSongs();
    _historyTimer = Timer.periodic(const Duration(seconds: 1), (_) => _recordListening());
    MediaControls.listen(
      onPlay: () { if (!isPlaying) togglePlayPause(); },
      onPause: pause,
      onNext: skipNext,
      onPrevious: skipPrevious,
    );
  }

  void _initEngine() {
    final engine = _engine = DesktopAudioEngine.tryCreate();
    if (engine == null) return;
    Rx.combineLatest2(engine.playing.startWith(false), engine.buffering.startWith(false),
        (playing, buffering) => PlayerState(playing, buffering ? ProcessingState.buffering : ProcessingState.ready))
        .listen((state) {
      _engineState.add(state);
      notifyListeners();
      _updateMediaControls();
    });
    engine.completed.listen((completed) {
      if (completed) _onSongEnded();
    });
    engine.duration.listen((duration) {
      // While a song loads, this can still be the length of the one before it
      if (duration > Duration.zero && !_isLoading) _writeBackDuration();
    });
    engine.errors.listen((error) {
      debugPrint('[Player] Playback error: $error');
      _errorMsg = 'Playback error.';
      _isLoading = false;
      notifyListeners();
    });
    EqSettings.load().then((settings) {
      _equalizer = settings;
      _applyEqualizer();
      notifyListeners();
    });
  }

  void _onSongEnded() {
    if (_sleepAtEndOfSong) {
      clearSleepTimer();
      _hasEnded = true;
      pause();
      return;
    }
    if (_isRepeat) {
      _startNewPlay();
      seekTo(Duration.zero);
      _engine != null ? _engine!.play() : _player?.play();
    } else {
      _hasEnded = !_playQueue.hasNext;
      skipNext();
    }
  }

  void _updateMediaControls() {
    final song = _currentSong;
    if (song != null) MediaControls.update(song, playing: isPlaying);
  }

  // ── Equalizer ──────────────────────────────────────────────────────────────

  EqSettings _equalizer = const EqSettings();
  EqSettings get equalizer => _equalizer;
  bool get hasEqualizer => _engine != null;

  Future<void> setEqualizer(EqSettings settings) async {
    _equalizer = settings;
    notifyListeners();
    await _applyEqualizer();
    await settings.save();
  }

  Future<void> _applyEqualizer() async {
    try {
      await _engine?.setEqualizer(_equalizer);
    } catch (e) {
      debugPrint('[Player] Equalizer error: $e');
    }
  }

  // ── Sleep timer ────────────────────────────────────────────────────────────

  Timer? _sleepTimer;
  DateTime? _sleepAt;
  bool _sleepAtEndOfSong = false;

  /// When the music will stop, or null.
  DateTime? get sleepAt => _sleepAt;
  bool get sleepsAtEndOfSong => _sleepAtEndOfSong;
  bool get hasSleepTimer => _sleepAt != null || _sleepAtEndOfSong;

  void setSleepTimer(Duration after) {
    clearSleepTimer();
    _sleepAt = DateTime.now().add(after);
    _sleepTimer = Timer(after, () {
      clearSleepTimer();
      pause();
    });
    notifyListeners();
  }

  void sleepAtEndOfSong() {
    clearSleepTimer();
    _sleepAtEndOfSong = true;
    notifyListeners();
  }

  void clearSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepAt = null;
    _sleepAtEndOfSong = false;
    notifyListeners();
  }

  // ── Play history ───────────────────────────────────────────────────────────
  // A play counts after 30 seconds of listening, or half of a shorter song, so skipped songs don't.
  // The Android app counts the same way.

  Timer? _historyTimer;
  int _listenedMs = 0;
  bool _isRecent = false;
  bool _isCounted = false;
  DateTime? _lastTick;

  void _startNewPlay() {
    _listenedMs = 0;
    _isRecent = false;
    _isCounted = false;
    _lastTick = null;
  }

  void _recordListening() {
    final song = _currentSong;
    if (song == null || song.id.isEmpty || !isPlaying || _isLoading) {
      _lastTick = null;
      return;
    }
    if (!_isRecent) {
      _isRecent = true;
      FirebaseService.addRecentlyPlayed(song.id).catchError((_) {});
    }
    final now = DateTime.now();
    if (_lastTick != null) _listenedMs += now.difference(_lastTick!).inMilliseconds;
    _lastTick = now;
    if (_isCounted) return;
    final length = duration.inMilliseconds;
    if (_listenedMs >= (length > 0 && length < 60000 ? length ~/ 2 : 30000)) {
      _isCounted = true;
      FirebaseService.incrementPlayCount(song.id).catchError((_) {});
    }
  }

  Directory? _tempDir;
  String? _prefetchTriggeredSongId;

  Future<void> _initTempDir() async {
    try {
      _tempDir = await getTemporaryDirectory();
    } catch (e) {
      debugPrint('[Player] Error getting temp directory: $e');
    }
  }

  Future<void> _initPlayer() async {
    try {
      _player = AudioPlayer(
        audioLoadConfiguration: AudioLoadConfiguration(
          androidLoadControl: AndroidLoadControl(
            minBufferDuration: const Duration(seconds: 60),
            maxBufferDuration: const Duration(seconds: 90),
            bufferForPlaybackDuration: const Duration(seconds: 2),
            bufferForPlaybackAfterRebufferDuration: const Duration(seconds: 5),
          ),
          darwinLoadControl: DarwinLoadControl(
            automaticallyWaitsToMinimizeStalling: true,
            preferredForwardBufferDuration: const Duration(seconds: 90),
          ),
        ),
      );

      // Auto-advance to next song on completion and broadcast play/pause/buffer changes
      _player!.playerStateStream.listen((state) {
        if (state.processingState == ProcessingState.completed) {
          _onSongEnded();
        }
        notifyListeners();
      });

      // Immediately sync play/pause state changes to all UI listeners
      _player!.playingStream.listen((_) => notifyListeners());

      // Track duration stream to write back duration
      _player!.durationStream.listen((dur) {
        if (dur != null) _writeBackDuration();
      });

      // Track the playlist sequence to restore state when app is reopened/resumed (Mobile only).
      _player!.sequenceStream.listen((sequence) {
        if (sequence == null || sequence.isEmpty) return;
        if (!kIsWeb && Platform.isWindows) return;

        if (_queue.isEmpty) {
          final reconstructedQueue = <Song>[];
          for (var source in sequence) {
            final tag = source.tag;
            if (tag is MediaItem) {
              String streamUrl = '';
              if (source is UriAudioSource) {
                streamUrl = source.uri.toString();
              }
              reconstructedQueue.add(Song(
                id: tag.id,
                title: tag.title,
                artist: tag.artist ?? '',
                album: tag.album ?? '',
                imageUrl: tag.artUri?.toString() ?? '',
                streamUrl: streamUrl,
                durationMs: tag.duration?.inMilliseconds ?? 0,
              ));
            }
          }
          if (reconstructedQueue.isNotEmpty) _playQueue.start(reconstructedQueue.first, reconstructedQueue);
        }

        final index = _player!.currentIndex;
        if (index != null && _queue.isNotEmpty) {
          final clamped = index.clamp(0, _queue.length - 1);
          if (_queueIndex != clamped || _currentSong != _queue[clamped]) {
            _playQueue.moveTo(clamped);
            _currentSong = _queue[clamped];
            _isLoading   = false;
          }
        }
        notifyListeners();
      });

      // Track when native player advances in a native playlist (Mobile only).
      _player!.currentIndexStream.listen((index) {
        if (index == null || _queue.isEmpty) return;
        if (!kIsWeb && Platform.isWindows) return;

        final clamped = index.clamp(0, _queue.length - 1);
        if (_queueIndex != clamped || _currentSong != _queue[clamped]) {
          _playQueue.moveTo(clamped);
          _currentSong = _queue[clamped];
          _isLoading   = false;
          _startNewPlay();
          _prefetchTriggeredSongId = null;
          notifyListeners();
          _writeBackDuration();
        }
      });

      // Surface playback errors to the UI
      _player!.playbackEventStream.listen((_) {}, onError: (e, st) {
        debugPrint('[Player] Playback event error: $e');
        _errorMsg  = 'Playback error.';
        _isLoading = false;
        notifyListeners();
      });

      // Monitor playback position to trigger prefetch
      _player!.positionStream.listen((position) {
        _checkAndTriggerPrefetch(position);
      });

    } catch (e) {
      debugPrint('[Player] Init error: $e');
    }
    notifyListeners();
  }

  // ── Core playback API ──────────────────────────────────────────────────────

  /// Play [song], optionally within a [playlist].
  /// Builds a ConcatenatingAudioSource from the whole playlist so ExoPlayer
  /// can advance tracks natively without Dart being awake.
  Future<void> playSong(Song song, {List<Song>? playlist, String? playlistName}) async {
    if (_engine == null && _player == null) return;
    _playQueue.start(song, playlist ?? const []);
    if (playlistName != null) {
      _currentPlaylistName = playlistName;
    } else if (playlist == null || playlist.isEmpty) {
      _currentPlaylistName = null;
    }
    await _startCurrentSong();
  }

  /// Starts the playlist in a random order, for the shuffle button on a playlist's page.
  Future<void> playShuffled(List<Song> songs, String playlistName) async {
    if (songs.isEmpty) return;
    _playQueue.setShuffled(true);
    await playSong(songs[Random().nextInt(songs.length)], playlist: songs, playlistName: playlistName);
  }

  /// Plays the song after the current one.
  void playNext(Song song) => _insertInQueue(song, _playQueue.playNext);

  /// Plays the song after the current one and those already queued, before the playlist goes on.
  void addToQueue(Song song) => _insertInQueue(song, _playQueue.addToQueue);

  void _insertInQueue(Song song, void Function(Song) insert) {
    if (_currentSong == null) {
      playSong(song);
      return;
    }
    insert(song);
    final index = _queue.indexWhere((s) => identical(s, song), _queueIndex + 1);
    if (index >= 0 && index <= (_playlist?.length ?? -1)) _playlist!.insert(index, _songToSource(song, index));
    notifyListeners();
  }

  void removeFromQueue(int index) {
    if (index == _queueIndex) return;
    _playQueue.removeAt(index);
    if (index < (_playlist?.length ?? 0)) _playlist!.removeAt(index);
    notifyListeners();
  }

  Future<void> skipToQueueIndex(int index) async {
    if (index < 0 || index >= _queue.length) return;
    if (_playlist != null) {
      await _player?.seek(Duration.zero, index: index);
      return;
    }
    _playQueue.moveTo(index);
    await _startCurrentSong();
  }

  Future<void> _startCurrentSong() async {
    final song = _playQueue.current;
    if (song == null) return;
    final sessionId = ++_playSessionId;
    _prefetchTriggeredSongId = null;
    _errorMsg = null;
    _isLoading = true;
    _hasEnded = false;
    _currentSong = song;
    _startNewPlay();
    notifyListeners();
    _updateMediaControls();

    try {
      final isDesktopOrWeb = kIsWeb || (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS));

      if (_engine != null) {
        // A downloaded song plays from the PC, without internet
        final file = DownloadsService.instance.fileFor(song);
        if (file == null && song.streamUrl.isEmpty) throw StateError('The song has no audio');
        await _engine!.open(file?.path ?? song.streamUrl);
        if (sessionId == _playSessionId) _writeBackDuration();
      } else if (isDesktopOrWeb) {
        // Desktop single-track pipeline: 0 UI thread lag, instant setAudioSource, reliable auto-play
        final url = song.streamUrl.isNotEmpty ? song.streamUrl : 'https://example.com/empty.mp3';
        final source = AudioSource.uri(
          Uri.parse(url),
          tag: MediaItem(
            id: song.id.isNotEmpty ? song.id : song.title.hashCode.toString(),
            album: song.album.isNotEmpty ? song.album : song.artist,
            title: song.title,
            artist: song.artist,
            artUri: song.imageUrl.isNotEmpty ? Uri.parse(song.imageUrl) : null,
            duration: song.durationMs > 0 ? Duration(milliseconds: song.durationMs) : null,
          ),
        );

        // Await setAudioSource so Windows Media player is prepared, then immediately auto-play!
        await _player!.setAudioSource(source);
        if (sessionId != _playSessionId) return;

        // Not awaited, as it only returns when the song stops
        unawaited(_player!.play());
      } else {
        // Mobile ExoPlayer background pipeline
        final sources = _queue.asMap().entries.map((e) => _songToSource(e.value, e.key)).toList();
        _playlist = ConcatenatingAudioSource(children: sources);
        await _player!.setAudioSource(
          _playlist!,
          initialIndex: _queueIndex,
          initialPosition: Duration.zero,
        );
        if (sessionId != _playSessionId) return;
        unawaited(_player!.play());
      }

      if (sessionId == _playSessionId) {
        _isLoading = false;
        notifyListeners();
      }
    } catch (e, st) {
      debugPrint('[Player] playSong error: $e\n$st');
      if (sessionId == _playSessionId) {
        _errorMsg = 'Could not load music.';
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Convert a Song to an AudioSource.
  AudioSource _songToSource(Song song, int index) {
    final url = song.streamUrl.isNotEmpty ? song.streamUrl : 'https://example.com/empty.mp3';

    if (kIsWeb || (!kIsWeb && Platform.isWindows)) {
      return AudioSource.uri(
        Uri.parse(url),
        tag: MediaItem(
          id: song.id.isNotEmpty ? song.id : song.title.hashCode.toString(),
          album: song.album.isNotEmpty ? song.album : song.artist,
          title: song.title,
          artist: song.artist,
          artUri: song.imageUrl.isNotEmpty ? Uri.parse(song.imageUrl) : null,
        ),
      );
    }

    final tempDir = _tempDir ?? Directory.systemTemp;
    final cacheFile = File('${tempDir.path}/song_cache_${song.id}.mp3');

    return CachingStreamAudioSource(
      song: song,
      url: url,
      cacheFile: cacheFile,
    );
  }

  /// Write back the resolved duration to Firestore when it was missing.
  void _writeBackDuration() {
    final song = _currentSong;
    final ms = duration.inMilliseconds;
    if (song == null || song.id.isEmpty || ms <= 0) return;
    if (song.durationMs == 0 || (song.durationMs - ms).abs() > 2000) {
      FirebaseFirestore.instance
          .collection('tracks')
          .doc(song.id)
          .update({'duration_ms': ms})
          .catchError((_) {});
    }
  }

  void pause() {
    _engine != null ? _engine!.pause() : _player?.pause();
    notifyListeners();
  }

  void togglePlayPause() {
    if (_currentSong == null) return;
    if (isPlaying) {
      pause();
      return;
    }
    if (_hasEnded) {
      // Playing the last song again after it ended is a new play
      _hasEnded = false;
      _startNewPlay();
      seekTo(Duration.zero);
    }
    _engine != null ? _engine!.play() : _player?.play();
    notifyListeners();
  }

  void seekTo(Duration position) {
    _engine != null ? _engine!.seek(position) : _player?.seek(position);
  }

  Future<void> skipNext() async {
    if (_queue.isEmpty) return;
    if (_playlist != null) {
      await _player?.seekToNext();
      return;
    }
    if (!_playQueue.hasNext) return; // End of queue
    _playQueue.moveTo(_queueIndex + 1);
    await _startCurrentSong();
  }

  Future<void> skipPrevious() async {
    if (_queue.isEmpty) return;
    if (_playlist != null) {
      await _player?.seekToPrevious();
      return;
    }
    if (position.inSeconds > 3 || !_playQueue.hasPrevious) {
      seekTo(Duration.zero);
      return;
    }
    _playQueue.moveTo(_queueIndex - 1);
    await _startCurrentSong();
  }

  // ── Shuffle & Repeat ───────────────────────────────────────────────────────

  bool _isRepeat   = false;
  bool get isShuffled => _playQueue.isShuffled;
  bool get isRepeat   => _isRepeat;

  void toggleShuffle() {
    // A phone's player holds the playlist itself, so its order can't be changed here
    if (_playlist != null) {
      _player?.setShuffleModeEnabled(!(_player?.shuffleModeEnabled ?? false));
    }
    _playQueue.setShuffled(!_playQueue.isShuffled);
    notifyListeners();
  }

  void toggleRepeat() {
    _isRepeat = !_isRepeat;
    _player?.setLoopMode(_isRepeat ? LoopMode.one : LoopMode.off);
    notifyListeners();
  }

  // ── Volume & Mute ──────────────────────────────────────────────────────────
  double _volume = 1.0;
  double _prevVolume = 1.0;
  bool _isMuted = false;

  Future<void> _applyVolume(double volume) async {
    await _engine?.setVolume(volume);
    await _player?.setVolume(volume);
  }

  double get volume => _isMuted ? 0.0 : _volume;
  bool get isMuted => _isMuted;

  Future<void> setVolume(double val) async {
    _volume = val.clamp(0.0, 1.0);
    if (_volume > 0) _isMuted = false;
    await _applyVolume(_isMuted ? 0.0 : _volume);
    notifyListeners();
  }

  Future<void> toggleMute() async {
    if (_isMuted) {
      _isMuted = false;
      _volume = _prevVolume > 0 ? _prevVolume : 1.0;
      await _applyVolume(_volume);
    } else {
      _isMuted = true;
      _prevVolume = _volume > 0 ? _volume : 0.5;
      await _applyVolume(0.0);
    }
    notifyListeners();
  }

  // ── Liked Songs ────────────────────────────────────────────────────────────
  final Set<String> _likedSongIds = {};
  Set<String> get likedSongIds => _likedSongIds;
  bool isLiked(String songId) => _likedSongIds.contains(songId);

  StreamSubscription<List<String>>? _likesSubscription;

  /// Follows the likes of whoever is logged in. The Android app uses the same list.
  void _followLikedSongs() {
    FirebaseService.authChanges.listen((user) {
      _likesSubscription?.cancel();
      _likedSongIds.clear();
      notifyListeners();
      if (user == null) return;
      FirebaseService.moveOldLikes().whenComplete(() {
        if (FirebaseService.currentUser?.uid != user.uid) return;
        _likesSubscription?.cancel();
        _likesSubscription = FirebaseService.streamLikedSongIds().listen((ids) {
          _likedSongIds
            ..clear()
            ..addAll(ids);
          notifyListeners();
        }, onError: (e) => debugPrint('[Player] Could not read the likes: $e'));
      });
    });
  }

  Future<void> toggleLike(String songId) async {
    if (songId.isEmpty) return;
    final isLiked = !_likedSongIds.contains(songId);
    void show(bool liked) {
      liked ? _likedSongIds.add(songId) : _likedSongIds.remove(songId);
      notifyListeners();
    }

    show(isLiked);
    try {
      await FirebaseService.setLiked(songId, isLiked);
    } catch (e) {
      debugPrint('[Player] Could not change the like: $e');
      show(!isLiked);
    }
  }

  void _checkAndTriggerPrefetch(Duration position) {
    if (_player == null || _queue.isEmpty) return;

    final duration = _player!.duration;
    if (duration == null || duration == Duration.zero) return;

    final nextIndex = _queueIndex + 1;
    if (nextIndex >= _queue.length) return;

    final nextSong = _queue[nextIndex];
    if (_prefetchTriggeredSongId == nextSong.id) return;

    final remaining = duration - position;
    if (remaining <= const Duration(seconds: 30)) {
      _prefetchTriggeredSongId = nextSong.id;
      _prefetchSong(nextSong);
    }
  }

  Future<void> _prefetchSong(Song song) async {
    final url = song.streamUrl;
    if (url.isEmpty) return;

    try {
      final tempDir = _tempDir ?? await getTemporaryDirectory();
      final cacheFile = File('${tempDir.path}/song_cache_${song.id}.mp3');

      if (await cacheFile.exists()) {
        final len = await cacheFile.length();
        if (len > 1024 * 1024) {
          debugPrint('[Prefetch] Song ${song.title} is already cached ($len bytes). Skipping prefetch.');
          return;
        }
      }

      debugPrint('[Prefetch] Triggering background prefetch of first 1.5MB for song: ${song.title}');
      final tmpFile = File('${tempDir.path}/song_cache_${song.id}.mp3.tmp');

      final request = http.Request('GET', Uri.parse(url));
      request.headers['Range'] = 'bytes=0-1572863';

      final response = await http.Client().send(request);
      if (response.statusCode == 200 || response.statusCode == 206) {
        final sink = tmpFile.openWrite();
        await response.stream.pipe(sink);
        await sink.close();

        if (await tmpFile.exists()) {
          await tmpFile.rename(cacheFile.path);
          debugPrint('[Prefetch] Prefetch completed successfully for: ${song.title}');
        }
      } else {
        debugPrint('[Prefetch] Failed prefetch request for ${song.title}: status ${response.statusCode}');
      }
    } catch (e, st) {
      debugPrint('[Prefetch] Error prefetching ${song.title}: $e\n$st');
    }
  }

  @override
  void dispose() {
    _historyTimer?.cancel();
    _sleepTimer?.cancel();
    _likesSubscription?.cancel();
    _engine?.dispose();
    _player?.dispose();
    super.dispose();
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class PositionData {
  final Duration position;
  final Duration bufferedPosition;
  final Duration duration;
  const PositionData(this.position, this.bufferedPosition, this.duration);

  double get progress => duration.inMilliseconds > 0
      ? position.inMilliseconds / duration.inMilliseconds
      : 0.0;

  String get positionFormatted  => _fmt(position);
  String get durationFormatted  => _fmt(duration);
  String get remainingFormatted => _fmt(duration - position);

  String _fmt(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  AuthProvider
// ─────────────────────────────────────────────────────────────────────────────
class AuthProvider extends ChangeNotifier {
  bool   _isLoggedIn = false;
  String _userName   = '';
  String _kickMessage = '';

  bool   get isLoggedIn => _isLoggedIn;
  String get userName   => _userName;
  String get kickMessage => _kickMessage;

  AuthProvider() {
    _loadUser();
  }

  void clearKickMessage() {
    _kickMessage = '';
  }

  Future<void> _loadUser() async {
    final prefs = await SharedPreferences.getInstance();
    final registered = prefs.getBool('is_registered') ?? false;
    _userName   = prefs.getString('user_name') ?? '';

    // Validate that Firebase Auth actually has an active user
    final firebaseUser = FirebaseService.currentUser;
    if (registered && firebaseUser == null) {
      debugPrint('[Auth] SharedPreferences has is_registered=true, but Firebase currentUser is null. Resetting session.');
      _isLoggedIn = false;
      _userName = '';
      _kickMessage = 'Your account was deleted or disabled. Please log in again.';
      await prefs.setBool('is_registered', false);
      await prefs.remove('user_name');
      notifyListeners();
      return;
    }

    _isLoggedIn = registered && firebaseUser != null;
    if (_isLoggedIn) {
      _startMonitoring();
    }
    notifyListeners();
  }

  void _startMonitoring() {
    FirebaseService.startUserSessionMonitoring(
      onKicked: () {
        handleKickedUser();
      },
    );
  }

  Future<void> handleKickedUser([String? message]) async {
    _kickMessage = message ?? 'Your account was deleted or disabled by the administrator. Please log in again.';
    _isLoggedIn = false;
    _userName   = '';
    FirebaseService.stopUserSessionMonitoring();
    try {
      await FirebaseService.signOut();
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_registered', false);
    await prefs.remove('user_name');
    notifyListeners();
  }

  void setUserName(String name) async {
    _userName = name;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_name', name);
    final user = FirebaseService.currentUser;
    if (user != null && !user.isAnonymous) FirebaseService.updateUserName(name);
    notifyListeners();
  }

  Future<void> login(String email, String name) async {
    _isLoggedIn = true;
    _userName   = name;
    _kickMessage = '';
    try {
      await FirebaseService.loginWithEmail(email: email, password: 'password123');
    } catch (e) {
      debugPrint('[Auth] Login error: $e');
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_registered', true);
    await prefs.setString('user_name', name);
    _startMonitoring();
    notifyListeners();
  }

  Future<void> loginAsGuest() async {
    _isLoggedIn = true;
    _kickMessage = '';
    try {
      await FirebaseService.signInAnonymously();
    } catch (e) {
      debugPrint('[Auth] Guest login error: $e');
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_registered', true);
    _startMonitoring();
    notifyListeners();
  }

  Future<void> logout() async {
    _isLoggedIn = false;
    _userName   = '';
    _kickMessage = '';
    FirebaseService.stopUserSessionMonitoring();
    try {
      await FirebaseService.signOut();
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_registered', false);
    await prefs.remove('user_name');
    notifyListeners();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  NavigationProvider
// ─────────────────────────────────────────────────────────────────────────────
class NavigationProvider extends ChangeNotifier {
  int  _currentIndex     = 0;
  bool _isPlayerExpanded = false;

  int  get currentIndex     => _currentIndex;
  bool get isPlayerExpanded => _isPlayerExpanded;

  void setIndex(int i)          { _currentIndex     = i;     notifyListeners(); }
  void togglePlayer(bool value) { _isPlayerExpanded = value; notifyListeners(); }
}
