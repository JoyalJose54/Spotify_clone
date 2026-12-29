import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../services/firebase_service.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/song_matcher.dart';
import '../../../widgets/song_cover.dart';
import 'song_actions.dart';

Future<void> showDuplicatesDialog(BuildContext context) =>
    showDialog(context: context, barrierDismissible: false, builder: (_) => const _DuplicatesDialog());

String _copies(int count) => count == 1 ? '1 copy' : '$count copies';

/// Lists copies of the same song, and deletes the extra copies from the database and storage.
class _DuplicatesDialog extends StatefulWidget {
  const _DuplicatesDialog();

  @override
  State<_DuplicatesDialog> createState() => _DuplicatesDialogState();
}

class _DuplicatesDialogState extends State<_DuplicatesDialog> {
  StreamSubscription<List<Song>>? _library;
  List<DuplicateGroup>? _groups;
  int _search = 0;

  /// The copy to keep in each group, by the group's suggested song; the user can pick another.
  final Map<String, String> _keepChoice = {};
  String? _progress;
  String? _message;

  @override
  void initState() {
    super.initState();
    _library = FirebaseService.streamAllTracks().listen((songs) async {
      final search = ++_search;
      final groups = await compute(SongMatcher.findDuplicates, songs);
      // The library may have changed again meanwhile
      if (mounted && search == _search) setState(() => _groups = groups);
    });
  }

  @override
  void dispose() {
    _library?.cancel();
    super.dispose();
  }

  Song _kept(DuplicateGroup group) =>
      group.songs.firstWhere((s) => s.id == _keepChoice[group.keep.id], orElse: () => group.keep);

  List<(Song, Song)> _toRemove(DuplicateGroup group) {
    final keep = _kept(group);
    return [for (final song in group.songs) if (song.id != keep.id) (song, keep)];
  }

  Future<void> _remove(String title, List<(Song, Song)> copies) async {
    final names = copies.take(6).map((c) => '• ${c.$1.title} – ${c.$1.artist}').join('\n');
    final confirmed = await confirmDelete(context,
        title: 'Delete ${_copies(copies.length)}?',
        message: 'Of $title. These are deleted for good from your database and storage:\n\n$names'
            '${copies.length > 6 ? '\n…and ${copies.length - 6} more' : ''}\n\n'
            "Playlists and likes move to the copy you keep. This can't be undone.");
    if (!confirmed || !mounted) return;
    var done = 0, failed = 0;
    for (final (copy, keep) in copies) {
      setState(() => _progress = 'Deleting ${done + failed + 1} of ${copies.length}…');
      try {
        await FirebaseService.removeDuplicate(copy.id, keep.id);
        done++;
      } catch (e) {
        debugPrint('[Duplicates] $e');
        failed++;
      }
      if (!mounted) return;
    }
    setState(() {
      _progress = null;
      _message = 'Deleted ${_copies(done)}.'
          '${failed > 0 ? " $failed couldn't be deleted: check your connection and try again." : ''}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final groups = _groups;
    final sure = groups?.where((g) => g.isSure).toList() ?? [];
    final extra = groups?.fold(0, (sum, g) => sum + g.songs.length - 1) ?? 0;
    return Dialog(
      backgroundColor: const Color(0xFF141414),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: SizedBox(
        width: 640,
        height: 680,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 12, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('Duplicate songs', style: SpotifyFonts.bold(color: Colors.white, fontSize: 22)),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: _progress == null ? () => Navigator.pop(context) : null,
                    icon: const Icon(Icons.close, color: SpotifyColors.lightGrey),
                  ),
                ],
              ),
              if (_message case final message?) _text(message, SpotifyColors.green),
              if (groups == null)
                const Expanded(child: Center(child: CircularProgressIndicator(color: SpotifyColors.green)))
              else if (groups.isEmpty)
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.check_circle_outline, color: SpotifyColors.green, size: 64),
                        const SizedBox(height: 16),
                        Text('No duplicates', style: SpotifyFonts.bold(color: Colors.white, fontSize: 20)),
                        const SizedBox(height: 8),
                        _text('Every song in your library is a different recording.'),
                      ],
                    ),
                  ),
                )
              else ...[
                _text('${groups.length} ${groups.length == 1 ? 'song has' : 'songs have'} copies • '
                    '$extra extra ${extra == 1 ? 'copy' : 'copies'}'),
                _text('Click a song to keep that copy. Deleting a copy moves its playlists and like to the one you keep.'),
                const SizedBox(height: 10),
                if (_progress case final progress?)
                  _text(progress, Colors.white)
                else if (sure.length > 1)
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                        backgroundColor: SpotifyColors.green,
                        foregroundColor: Colors.black,
                        shape: const StadiumBorder()),
                    onPressed: () => _remove('all sure duplicates', sure.expand(_toRemove).toList()),
                    child: Text(
                        'Remove all sure copies (${sure.fold(0, (sum, g) => sum + g.songs.length - 1)})',
                        style: SpotifyFonts.bold(color: Colors.black, fontSize: 13)),
                  ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.only(right: 12),
                    itemCount: groups.length,
                    itemBuilder: (_, i) => _group(groups[i]),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _text(String text, [Color color = SpotifyColors.lightGrey]) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Text(text, style: SpotifyFonts.regular(color: color, fontSize: 13)),
      );

  Widget _group(DuplicateGroup group) {
    final accent = group.isSure ? SpotifyColors.green : Colors.amber;
    final keep = _kept(group);
    final extra = group.songs.length - 1;
    final isBusy = _progress != null;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(4)),
                child: Text(group.isSure ? 'SAME SONG' : 'PROBABLY THE SAME',
                    style: SpotifyFonts.bold(color: Colors.black, fontSize: 10)),
              ),
              const SizedBox(width: 8),
              Expanded(child: _text(group.reason)),
            ],
          ),
          const SizedBox(height: 6),
          for (final song in group.songs)
            InkWell(
              onTap: isBusy ? null : () => setState(() => _keepChoice[group.keep.id] = song.id),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Icon(song.id == keep.id ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                        color: song.id == keep.id ? SpotifyColors.green : SpotifyColors.lightGrey, size: 22),
                    const SizedBox(width: 10),
                    SongCover(song: song, size: 46),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(song.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: SpotifyFonts.bold(color: Colors.white, fontSize: 14)),
                          Text([song.artist, if (song.durationMs > 0) song.durationFormatted].join(' • '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: SpotifyFonts.regular(color: SpotifyColors.lightGrey, fontSize: 12)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(song.id == keep.id ? 'KEEP' : 'DELETE',
                        style: SpotifyFonts.bold(
                            color: song.id == keep.id ? SpotifyColors.green : Colors.redAccent, fontSize: 10)),
                  ],
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton(
              onPressed: isBusy ? null : () => _remove('"${group.keep.title}"', _toRemove(group)),
              child: Text('Delete ${extra == 1 ? 'the other copy' : '$extra other copies'}',
                  style: SpotifyFonts.bold(color: Colors.redAccent, fontSize: 13)),
            ),
          ),
        ],
      ),
    );
  }
}
