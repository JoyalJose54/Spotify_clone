import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import '../../models/models.dart';
import '../../providers/app_provider.dart';
import '../../providers/desktop_navigation_provider.dart';
import '../../services/firebase_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/playlist_collage.dart';
import 'widgets/song_actions.dart';
import 'widgets/wrapped_dialog.dart';

class DesktopHomeView extends StatelessWidget {
  const DesktopHomeView({super.key});

  String _greeting(BuildContext context) {
    final h = DateTime.now().hour;
    final userName = context.watch<AuthProvider>().userName;
    final nameStr = userName.isNotEmpty ? ' $userName' : '';
    if (h < 12) return 'Good morning$nameStr';
    if (h < 18) return 'Good afternoon$nameStr';
    return 'Good evening$nameStr';
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Greeting Header ───────────────────────────────────────────────
          Text(
            _greeting(context),
            style: SpotifyFonts.title(
              fontSize: 30,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 20),

          // ── Top Shortcuts Grid (6 items) ───────────────────────────────────
          StreamBuilder<List<Playlist>>(
            stream: FirebaseService.streamPlaylists(),
            builder: (context, snapshot) {
              final playlists = snapshot.data ?? [];
              final displayPlaylists = playlists.take(6).toList();

              if (displayPlaylists.isEmpty) {
                return const SizedBox.shrink();
              }

              return LayoutBuilder(
                builder: (context, constraints) {
                  final crossAxisCount = constraints.maxWidth > 1000 ? 3 : 2;
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: displayPlaylists.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      mainAxisExtent: 64,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                    ),
                    itemBuilder: (context, index) {
                      return _DesktopShortcutTile(playlist: displayPlaylists[index]);
                    },
                  );
                },
              );
            },
          ),
          const SizedBox(height: 36),

          const _WrappedCard(),
          const SizedBox(height: 36),

          // ── Recently Played Section ────────────────────────────────────────
          _DesktopSectionHeader(
            title: 'Recently played',
            onShowAll: () => context.read<DesktopNavigationProvider>().goLibrary(),
          ),
          const SizedBox(height: 16),
          StreamBuilder<List<Song>>(
            stream: FirebaseService.streamRecentlyPlayed(),
            builder: (context, snapshot) {
              final songs = snapshot.data ?? [];
              if (songs.isEmpty) {
                return StreamBuilder<List<Song>>(
                  stream: FirebaseService.streamAllTracks(),
                  builder: (context, altSnap) {
                    final altSongs = altSnap.data ?? [];
                    return _buildSongCardsRow(context, altSongs.take(8).toList());
                  },
                );
              }
              return _buildSongCardsRow(context, songs.take(8).toList());
            },
          ),
          const SizedBox(height: 36),

          // ── Featured Playlists Section ─────────────────────────────────────
          _DesktopSectionHeader(
            title: 'Featured Playlists',
            onShowAll: () => context.read<DesktopNavigationProvider>().goLibrary(),
          ),
          const SizedBox(height: 16),
          StreamBuilder<List<Playlist>>(
            stream: FirebaseService.streamPlaylists(),
            builder: (context, snapshot) {
              final playlists = snapshot.data ?? [];
              return _buildPlaylistCardsRow(context, playlists.take(8).toList());
            },
          ),
          const SizedBox(height: 36),

          // ── Popular Tracks Section ─────────────────────────────────────────
          _DesktopSectionHeader(title: 'Recommended for today'),
          const SizedBox(height: 16),
          StreamBuilder<List<Song>>(
            stream: FirebaseService.streamAllTracks(),
            builder: (context, snapshot) {
              final tracks = snapshot.data ?? [];
              return _buildSongCardsRow(context, tracks.reversed.take(8).toList());
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSongCardsRow(BuildContext context, List<Song> songs) {
    if (songs.isEmpty) {
      return const SizedBox(
        height: 180,
        child: Center(
          child: Text('No tracks available yet.', style: TextStyle(color: SpotifyColors.lightGrey)),
        ),
      );
    }
    return SizedBox(
      height: 230,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: songs.length,
        separatorBuilder: (_, __) => const SizedBox(width: 16),
        itemBuilder: (context, index) {
          return _DesktopSongCard(song: songs[index], allSongs: songs);
        },
      ),
    );
  }

  Widget _buildPlaylistCardsRow(BuildContext context, List<Playlist> playlists) {
    if (playlists.isEmpty) {
      return const SizedBox(
        height: 180,
        child: Center(
          child: Text('No playlists created yet.', style: TextStyle(color: SpotifyColors.lightGrey)),
        ),
      );
    }
    return SizedBox(
      height: 230,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: playlists.length,
        separatorBuilder: (_, __) => const SizedBox(width: 16),
        itemBuilder: (context, index) {
          return _DesktopPlaylistCard(playlist: playlists[index]);
        },
      ),
    );
  }
}

/// Opens Your Wrapped.
class _WrappedCard extends StatelessWidget {
  const _WrappedCard();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [Color(0xFF7C4DFF), Color(0xFFE91E63), Color(0xFFFF7043)]),
        ),
        child: InkWell(
          onTap: () => showWrapped(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 30),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Your Wrapped', style: SpotifyFonts.title(color: Colors.white, fontSize: 20)),
                      const SizedBox(height: 2),
                      Text('Your top songs and artists, and how much you listened',
                          style: SpotifyFonts.regular(color: Colors.white, fontSize: 13)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 28),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DesktopSectionHeader extends StatelessWidget {
  final String title;
  final VoidCallback? onShowAll;

  const _DesktopSectionHeader({required this.title, this.onShowAll});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title,
          style: SpotifyFonts.title(
            fontSize: 22,
            color: Colors.white,
          ),
        ),
        const Spacer(),
        if (onShowAll != null)
          InkWell(
            onTap: onShowAll,
            child: Text(
              'Show all',
              style: SpotifyFonts.bold(
                color: SpotifyColors.lightGrey,
                fontSize: 13,
              ),
            ),
          ),
      ],
    );
  }
}

// ── Top Shortcut Tile (Spotify 6-grid) ────────────────────────────────────────
class _DesktopShortcutTile extends StatefulWidget {
  final Playlist playlist;
  const _DesktopShortcutTile({required this.playlist});

  @override
  State<_DesktopShortcutTile> createState() => _DesktopShortcutTileState();
}

class _DesktopShortcutTileState extends State<_DesktopShortcutTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final nav = context.read<DesktopNavigationProvider>();
    final player = context.read<PlayerProvider>();

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        onTap: () => nav.goPlaylist(widget.playlist),
        borderRadius: BorderRadius.circular(4),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          decoration: BoxDecoration(
            color: _hovered ? const Color(0xFF2A2A2A) : const Color(0xFF1E1E1E),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(4)),
                child: SizedBox(
                  width: 64,
                  height: 64,
                  child: PlaylistCollage(
                    playlist: widget.playlist,
                    currentTracks: widget.playlist.tracks,
                    size: 64,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.playlist.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: SpotifyFonts.bold(
                    color: Colors.white,
                    fontSize: 14,
                  ),
                ),
              ),
              if (_hovered)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: GestureDetector(
                    onTap: () {
                      if (widget.playlist.tracks.isNotEmpty) {
                        player.playSong(
                          widget.playlist.tracks.first,
                          playlist: widget.playlist.tracks,
                          playlistName: widget.playlist.name,
                        );
                      }
                    },
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        color: SpotifyColors.green,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black45,
                            blurRadius: 8,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Center(
                        child: Icon(Icons.play_arrow_rounded, color: Colors.black, size: 26),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Desktop Song Card ────────────────────────────────────────────────────────
class _DesktopSongCard extends StatefulWidget {
  final Song song;
  final List<Song> allSongs;
  const _DesktopSongCard({required this.song, required this.allSongs});

  @override
  State<_DesktopSongCard> createState() => _DesktopSongCardState();
}

class _DesktopSongCardState extends State<_DesktopSongCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerProvider>();
    final isCurrent = player.currentSong?.id == widget.song.id;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: SongMenuRegion(
        song: widget.song,
        child: InkWell(
        onTap: () => player.playSong(widget.song, playlist: widget.allSongs),
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 160,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _hovered ? const Color(0xFF242424) : const Color(0xFF161616),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Artwork with Floating Play Button
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: widget.song.imageUrl.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: widget.song.imageUrl,
                            width: 136,
                            height: 136,
                            fit: BoxFit.cover,
                            errorWidget: (_, __, ___) => _ph(),
                          )
                        : _ph(),
                  ),
                  if (_hovered || (isCurrent && player.isPlaying))
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: GestureDetector(
                        onTap: () {
                          if (isCurrent) {
                            player.togglePlayPause();
                          } else {
                            player.playSong(widget.song, playlist: widget.allSongs);
                          }
                        },
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: const BoxDecoration(
                            color: SpotifyColors.green,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black54,
                                blurRadius: 10,
                                offset: Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Center(
                            child: Icon(
                              isCurrent && player.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: Colors.black,
                              size: 28,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                widget.song.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SpotifyFonts.bold(
                  color: isCurrent ? SpotifyColors.green : Colors.white,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.song.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SpotifyFonts.regular(
                  color: SpotifyColors.lightGrey,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }

  Widget _ph() => Container(
        width: 136,
        height: 136,
        decoration: BoxDecoration(
          color: SpotifyColors.surface,
          borderRadius: BorderRadius.circular(6),
        ),
        child: const Icon(Icons.music_note, color: SpotifyColors.lightGrey, size: 36),
      );
}

// ── Desktop Playlist Card ────────────────────────────────────────────────────
class _DesktopPlaylistCard extends StatefulWidget {
  final Playlist playlist;
  const _DesktopPlaylistCard({required this.playlist});

  @override
  State<_DesktopPlaylistCard> createState() => _DesktopPlaylistCardState();
}

class _DesktopPlaylistCardState extends State<_DesktopPlaylistCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final nav = context.read<DesktopNavigationProvider>();
    final player = context.read<PlayerProvider>();

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        onTap: () => nav.goPlaylist(widget.playlist),
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 160,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _hovered ? const Color(0xFF242424) : const Color(0xFF161616),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      width: 136,
                      height: 136,
                      child: PlaylistCollage(
                        playlist: widget.playlist,
                        currentTracks: widget.playlist.tracks,
                        size: 136,
                      ),
                    ),
                  ),
                  if (_hovered)
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: GestureDetector(
                        onTap: () {
                          if (widget.playlist.tracks.isNotEmpty) {
                            player.playSong(
                              widget.playlist.tracks.first,
                              playlist: widget.playlist.tracks,
                              playlistName: widget.playlist.name,
                            );
                          }
                        },
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: const BoxDecoration(
                            color: SpotifyColors.green,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black54,
                                blurRadius: 10,
                                offset: Offset(0, 4),
                              ),
                            ],
                          ),
                          child: const Center(
                            child: Icon(Icons.play_arrow_rounded, color: Colors.black, size: 28),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                widget.playlist.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SpotifyFonts.bold(
                  color: Colors.white,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.playlist.description.isNotEmpty
                    ? widget.playlist.description
                    : 'By ${widget.playlist.owner.isNotEmpty ? widget.playlist.owner : "Spotify"}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: SpotifyFonts.regular(
                  color: SpotifyColors.lightGrey,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

