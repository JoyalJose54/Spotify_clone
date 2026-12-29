import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/models.dart';
import '../../../providers/app_provider.dart';
import '../../../services/lyrics_service.dart';
import '../../../theme/app_theme.dart';

/// The song's lyrics, moving with the music. Click a line to jump to it.
class LyricsPanel extends StatefulWidget {
  final Song song;
  const LyricsPanel({super.key, required this.song});

  @override
  State<LyricsPanel> createState() => _LyricsPanelState();
}

class _LyricsPanelState extends State<LyricsPanel> {
  final _scroll = ScrollController();
  final Map<int, GlobalKey> _lineKeys = {};
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<Duration>? _positionSub;
  Timer? _followAgain;
  LyricsResult? _result;
  int _current = -1;
  int _loadedLength = -1;
  int _search = 0;
  bool _isFollowing = true;

  @override
  void initState() {
    super.initState();
    final player = context.read<PlayerProvider>();
    if (widget.song.durationMs > 0) {
      _load(widget.song.durationMs);
    } else {
      // The length is needed to find the right lyrics, and is known once the song has loaded
      _durationSub = player.durationStream?.listen((d) {
        if (d != null && d > Duration.zero) _load(d.inMilliseconds);
      });
    }
    _positionSub = player.positionStream?.listen(_onPosition);
  }

  @override
  void didUpdateWidget(LyricsPanel old) {
    super.didUpdateWidget(old);
    assert(old.song.id == widget.song.id, 'Give the panel a key with the song ID');
  }

  @override
  void dispose() {
    _durationSub?.cancel();
    _positionSub?.cancel();
    _followAgain?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load(int lengthMs) async {
    if (_loadedLength >= 0 && (lengthMs - _loadedLength).abs() < 1000) return;
    _loadedLength = lengthMs;
    final search = ++_search;
    setState(() => _result = null);
    final result = await LyricsService.load(widget.song, lengthMs);
    if (!mounted || search != _search) return;
    setState(() {
      _result = result;
      _lineKeys.clear();
      _current = -1;
    });
  }

  void _onPosition(Duration position) {
    final lyrics = _result?.lyrics;
    if (lyrics == null || !lyrics.isSynced) return;
    // Slightly early, so a line lights up as it starts rather than after
    final now = position.inMilliseconds + 250;
    final index = lyrics.lines.lastIndexWhere((l) => l.timeMs <= now);
    if (index == _current) return;
    setState(() => _current = index);
    _showCurrent();
  }

  void _showCurrent() {
    if (!_isFollowing || _current < 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final line = _lineKeys[_current]?.currentContext;
      if (line == null) return;
      Scrollable.ensureVisible(line,
          alignment: 0.35, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
    });
  }

  /// Stops following the song for a moment when the user scrolls.
  void _pauseFollowing() {
    _isFollowing = false;
    _followAgain?.cancel();
    _followAgain = Timer(const Duration(seconds: 3), () {
      _isFollowing = true;
      _showCurrent();
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF284858), Color(0xFF121212)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: switch (result?.status) {
        null => const Center(child: CircularProgressIndicator(color: Colors.white)),
        LyricsStatus.found => _lines(result!.lyrics!),
        LyricsStatus.notFound => _message('No lyrics found for this song'),
        LyricsStatus.failed => _message("Couldn't load the lyrics. Check your internet connection.", canRetry: true),
      },
    );
  }

  Widget _lines(Lyrics lyrics) {
    return Listener(
      onPointerSignal: (event) {
        if (event is PointerScrollEvent) _pauseFollowing();
      },
      onPointerDown: (_) => _pauseFollowing(),
      child: SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 160),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, line) in lyrics.lines.indexed)
              InkWell(
                key: _lineKeys[i] ??= GlobalKey(),
                onTap: lyrics.isSynced
                    ? () {
                        context.read<PlayerProvider>().seekTo(Duration(milliseconds: line.timeMs));
                        _followAgain?.cancel();
                        _isFollowing = true;
                      }
                    : null,
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: lyrics.isSynced ? 8 : 2),
                  child: SizedBox(
                    width: double.infinity,
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 250),
                      style: SpotifyFonts.bold(
                        color: !lyrics.isSynced || i == _current ? Colors.white : Colors.white.withValues(alpha: 0.45),
                        fontSize: lyrics.isSynced ? 20 : 15,
                      ),
                      child: Text(line.text.isEmpty && lyrics.isSynced ? '♪' : line.text),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 28),
            Text(
              '${lyrics.isSynced ? '' : "These lyrics have no times, so they can't move with the song.\n"}'
              'Lyrics from LRCLIB',
              style: SpotifyFonts.regular(color: Colors.white60, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _message(String text, {bool canRetry = false}) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(text,
                  textAlign: TextAlign.center, style: SpotifyFonts.regular(color: Colors.white, fontSize: 15)),
              if (canRetry)
                TextButton(
                  onPressed: () {
                    final length = _loadedLength;
                    _loadedLength = -1;
                    _load(length);
                  },
                  child: Text('Try again', style: SpotifyFonts.bold(color: Colors.white, fontSize: 14)),
                ),
            ],
          ),
        ),
      );
}
