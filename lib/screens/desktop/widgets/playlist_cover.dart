import 'package:flutter/material.dart';

import '../../../models/models.dart';
import '../../../utils/playlist_order.dart';
import '../../../widgets/playlist_collage.dart';

/// A playlist's cover: its songs' covers, or a fixed picture for Liked Songs and Downloads.
class PlaylistCover extends StatelessWidget {
  final Playlist playlist;
  final List<Song> songs;
  final double size;
  const PlaylistCover({super.key, required this.playlist, required this.songs, required this.size});

  @override
  Widget build(BuildContext context) {
    final (icon, colors) = switch (playlist.id) {
      likedSongsId => (Icons.favorite, const [Color(0xFF450AF5), Color(0xFF8E8EE5)]),
      downloadsId => (Icons.download_rounded, const [Color(0xFF00695C), Color(0xFF1DB954)]),
      _ => (null, const <Color>[]),
    };
    return ClipRRect(
      borderRadius: BorderRadius.circular(size > 100 ? 6 : 4),
      child: SizedBox(
        width: size,
        height: size,
        child: icon == null
            ? PlaylistCollage(playlist: playlist, currentTracks: songs, size: size)
            : DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
                ),
                child: Icon(icon, color: Colors.white, size: size * (size > 100 ? 0.36 : 0.46)),
              ),
      ),
    );
  }
}
