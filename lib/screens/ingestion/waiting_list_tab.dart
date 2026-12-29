import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../services/waiting_list_service.dart';
import '../../theme/app_theme.dart';

/// Shown under the search bar while the song server is off.
class SaveForLaterCard extends StatelessWidget {
  final String query;
  final VoidCallback onSave;
  const SaveForLaterCard({super.key, required this.query, required this.onSave});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF13161F),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF222838)),
      ),
      child: Row(
        children: [
          const Icon(Icons.schedule_rounded, color: SpotifyColors.green, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('The song server is off', style: SpotifyFonts.bold(color: Colors.white, fontSize: 13.5)),
                const SizedBox(height: 2),
                Text(
                  query.isEmpty
                      ? 'Type a song and its artist, or paste a YouTube link, to save it for later.'
                      : WaitingListService.isYouTubeLink(query)
                          ? 'Save it now, and this video is added when the server is on.'
                          : 'Save it now, and the first YouTube result is added when the server is on.',
                  style: SpotifyFonts.regular(color: SpotifyColors.lightGrey, fontSize: 12),
                ),
              ],
            ),
          ),
          if (query.isNotEmpty) ...[
            const SizedBox(width: 12),
            ElevatedButton(
              onPressed: onSave,
              style: ElevatedButton.styleFrom(
                backgroundColor: SpotifyColors.green,
                foregroundColor: Colors.black,
                shape: const StadiumBorder(),
              ),
              child: Text('Save for later', style: SpotifyFonts.bold(color: Colors.black, fontSize: 12.5)),
            ),
          ],
        ],
      ),
    );
  }
}

/// The songs waiting for the server. The Android app shows the same list.
class WaitingListTab extends StatelessWidget {
  final WaitingSongs list;
  final ValueChanged<WaitingSong> onRetry;
  final ValueChanged<List<WaitingSong>> onRemove;
  const WaitingListTab({super.key, required this.list, required this.onRetry, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    if (list.songs.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            list.isBlocked
                ? "Your Firebase rules don't allow the waiting list yet."
                : 'No songs waiting.\n\nWhen the song server is off, search in Online Search and choose '
                    '"Save for later". The song is added when the server is on.',
            textAlign: TextAlign.center,
            style: SpotifyFonts.regular(
                color: list.isBlocked ? Colors.redAccent : SpotifyColors.lightGrey, fontSize: 14),
          ),
        ),
      );
    }
    final finished = list.songs.where((s) => s.isFinished).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      children: [
        if (finished.isNotEmpty)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => onRemove(finished),
              child: Text('Clear finished', style: SpotifyFonts.regular(color: SpotifyColors.lightGrey, fontSize: 13)),
            ),
          ),
        for (final song in list.songs)
          _WaitingRow(
            key: ValueKey(song.id),
            song: song,
            onRetry: () => onRetry(song),
            onRemove: () => onRemove([song]),
          ),
      ],
    );
  }
}

class _WaitingRow extends StatelessWidget {
  final WaitingSong song;
  final VoidCallback onRetry;
  final VoidCallback onRemove;
  const _WaitingRow({super.key, required this.song, required this.onRetry, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (song.status) {
      WaitingSong.adding => ('Adding…', Colors.amber),
      WaitingSong.added => ('✓ Added', SpotifyColors.green),
      WaitingSong.duplicate => ('✓ Already in your library', SpotifyColors.green),
      WaitingSong.failed => ('Failed', Colors.redAccent),
      _ => ('Waiting for the song server', SpotifyColors.lightGrey),
    };
    const noCover = Icon(Icons.music_note, color: SpotifyColors.lightGrey);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Container(
              width: 52,
              height: 52,
              color: SpotifyColors.surface,
              child: song.thumbnailUrl.isEmpty
                  ? noCover
                  : CachedNetworkImage(
                      imageUrl: song.thumbnailUrl, fit: BoxFit.cover, errorWidget: (_, __, ___) => noCover),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(song.title.isEmpty ? 'YouTube video' : song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SpotifyFonts.bold(color: Colors.white, fontSize: 14)),
                Text([song.artist, song.playlistName].where((t) => t.isNotEmpty).join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SpotifyFonts.regular(color: SpotifyColors.lightGrey, fontSize: 12)),
                Text(song.message.isEmpty ? label : '$label: ${song.message}',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: SpotifyFonts.regular(color: color, fontSize: 12)),
              ],
            ),
          ),
          if (song.status == WaitingSong.failed)
            TextButton(
              onPressed: onRetry,
              child: Text('Try again', style: SpotifyFonts.bold(color: SpotifyColors.green, fontSize: 12)),
            ),
          // Removing it now would not stop the server
          if (song.status != WaitingSong.adding)
            IconButton(
              tooltip: 'Remove',
              onPressed: onRemove,
              icon: const Icon(Icons.close, color: SpotifyColors.lightGrey, size: 20),
            ),
        ],
      ),
    );
  }
}
