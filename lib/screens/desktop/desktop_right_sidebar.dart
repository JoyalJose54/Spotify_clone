import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/models.dart';
import '../../providers/app_provider.dart';
import '../../providers/desktop_navigation_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/song_cover.dart';
import 'widgets/lyrics_panel.dart';
import 'widgets/queue_panel.dart';

class DesktopRightSidebar extends StatelessWidget {
  const DesktopRightSidebar({super.key});

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<DesktopNavigationProvider>();
    final player = context.watch<PlayerProvider>();
    final currentSong = player.currentSong;

    if (nav.rightPanelMode == DesktopRightPanelMode.none) {
      return const SizedBox.shrink();
    }

    return Container(
      width: 320,
      decoration: BoxDecoration(
        color: const Color(0xFF121212),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          // ── Header ─────────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _getTitle(nav.rightPanelMode, currentSong),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SpotifyFonts.bold(color: Colors.white, fontSize: 16),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: SpotifyColors.lightGrey, size: 20),
                  onPressed: () => nav.closeRightPanel(),
                ),
              ],
            ),
          ),
          const Divider(color: Color(0xFF282828), height: 1),

          // ── Panel Body ─────────────────────────────────────────────────────
          Expanded(
            child: _buildBody(context, nav.rightPanelMode, player, currentSong),
          ),
        ],
      ),
    );
  }

  String _getTitle(DesktopRightPanelMode mode, Song? song) {
    switch (mode) {
      case DesktopRightPanelMode.nowPlaying:
        return song?.title.isNotEmpty == true ? song!.title : 'Now playing';
      case DesktopRightPanelMode.lyrics:
        return 'Lyrics';
      case DesktopRightPanelMode.queue:
        return 'Queue';
      case DesktopRightPanelMode.none:
        return '';
    }
  }

  Widget _buildBody(BuildContext context, DesktopRightPanelMode mode,
      PlayerProvider player, Song? currentSong) {
    switch (mode) {
      case DesktopRightPanelMode.nowPlaying:
        return _buildNowPlayingView(context, player, currentSong);
      case DesktopRightPanelMode.lyrics:
        return _buildLyricsView(context, player, currentSong);
      case DesktopRightPanelMode.queue:
        return const QueuePanel();
      case DesktopRightPanelMode.none:
        return const SizedBox.shrink();
    }
  }

  // ── 1. Now Playing View ────────────────────────────────────────────────────
  Widget _buildNowPlayingView(
      BuildContext context, PlayerProvider player, Song? song) {
    if (song == null) {
      return Center(
        child: Text(
          'No track is currently playing',
          style: SpotifyFonts.regular(color: SpotifyColors.lightGrey, fontSize: 14),
        ),
      );
    }

    Song? nextSong;
    if (player.queue.isNotEmpty && player.queueIndex + 1 < player.queue.length) {
      nextSong = player.queue[player.queueIndex + 1];
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Large Album Art
          SongCover(song: song, size: 288, radius: 8),
          const SizedBox(height: 16),

          // Title & Like
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      song.title,
                      style: SpotifyFonts.title(fontSize: 20, color: Colors.white),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      song.artist,
                      style: SpotifyFonts.regular(color: SpotifyColors.lightGrey, fontSize: 14),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(
                  player.isLiked(song.id) ? Icons.favorite : Icons.favorite_border,
                  color: player.isLiked(song.id) ? SpotifyColors.green : SpotifyColors.lightGrey,
                  size: 22,
                ),
                onPressed: () => player.toggleLike(song.id),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // About the Artist Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF242424),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'About the artist',
                  style: SpotifyFonts.bold(color: Colors.white, fontSize: 14),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: const Color(0xFF3E3E3E),
                      child: Text(
                        song.artist.isNotEmpty ? song.artist[0].toUpperCase() : 'A',
                        style: SpotifyFonts.bold(color: Colors.white, fontSize: 18),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            song.artist,
                            style: SpotifyFonts.bold(color: Colors.white, fontSize: 15),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Featured on Spotify',
                            style: SpotifyFonts.regular(
                                color: SpotifyColors.lightGrey, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Next In Queue Card
          if (nextSong != null)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF242424),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Next in queue',
                        style: SpotifyFonts.bold(color: Colors.white, fontSize: 14),
                      ),
                      const Spacer(),
                      InkWell(
                        onTap: () => context
                            .read<DesktopNavigationProvider>()
                            .toggleRightPanel(DesktopRightPanelMode.queue),
                        child: Text(
                          'Open queue',
                          style: SpotifyFonts.bold(
                            color: SpotifyColors.lightGrey,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      SongCover(song: nextSong, size: 44),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              nextSong.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: SpotifyFonts.bold(color: Colors.white, fontSize: 13),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              nextSong.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: SpotifyFonts.regular(
                                  color: SpotifyColors.lightGrey, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ── 2. Lyrics View ─────────────────────────────────────────────────────────
  Widget _buildLyricsView(
      BuildContext context, PlayerProvider player, Song? song) {
    if (song == null) {
      return Center(
        child: Text(
          'Play a track to view lyrics',
          style: SpotifyFonts.regular(color: SpotifyColors.lightGrey, fontSize: 14),
        ),
      );
    }

    return LyricsPanel(key: ValueKey(song.id), song: song);
  }
}
