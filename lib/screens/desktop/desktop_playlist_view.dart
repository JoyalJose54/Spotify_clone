import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:palette_generator/palette_generator.dart';
import 'package:provider/provider.dart';
import '../../models/models.dart';
import '../../providers/app_provider.dart';
import '../../providers/desktop_navigation_provider.dart';
import '../../services/downloads_service.dart';
import '../../services/firebase_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/playlist_order.dart';
import '../../widgets/song_cover.dart';
import 'widgets/duplicates_dialog.dart';
import 'widgets/playlist_cover.dart';
import 'widgets/song_actions.dart';

class DesktopPlaylistView extends StatefulWidget {
  final Playlist playlist;
  const DesktopPlaylistView({super.key, required this.playlist});

  @override
  State<DesktopPlaylistView> createState() => _DesktopPlaylistViewState();
}

class _DesktopPlaylistViewState extends State<DesktopPlaylistView> {
  Color _ambientColor = const Color(0xFF333333);
  String? _colorUrl;
  late Playlist _playlist = widget.playlist;
  List<Song> _tracks = [];
  bool _loading = true;
  String _searchQuery = '';
  final TextEditingController _searchCtrl = TextEditingController();
  StreamSubscription<List<Song>>? _songsSub;
  StreamSubscription<List<Playlist>>? _playlistSub;

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(DesktopPlaylistView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playlist.id != widget.playlist.id) {
      _playlist = widget.playlist;
      _tracks = [];
      _loading = true;
      _follow();
    }
  }

  @override
  void dispose() {
    _songsSub?.cancel();
    _playlistSub?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  /// Follows the playlist, so changes made here or on the phone show right away.
  void _follow() {
    _songsSub?.cancel();
    _playlistSub?.cancel();
    final id = widget.playlist.id;
    _songsSub = FirebaseService.streamPlaylistSongs(id).listen((songs) {
      if (!mounted) return;
      setState(() {
        _tracks = songs;
        _loading = false;
      });
      _extractColor();
    }, onError: (e) {
      debugPrint('[Playlist] $e');
      if (mounted) setState(() => _loading = false);
    });
    if (!isBuiltInPlaylist(id)) {
      _playlistSub = FirebaseService.streamPlaylists().listen((playlists) {
        final current = playlists.where((p) => p.id == id).firstOrNull;
        if (current != null && mounted) setState(() => _playlist = current);
      }, onError: (e) => debugPrint('[Playlist] $e'));
    }
  }

  Future<void> _extractColor() async {
    final url = _tracks.where((s) => s.imageUrl.isNotEmpty).firstOrNull?.imageUrl ?? '';
    if (url == _colorUrl) return;
    _colorUrl = url;
    if (url.isEmpty) {
      setState(() => _ambientColor = const Color(0xFF284858));
      return;
    }
    if (PaletteCache.contains(url)) {
      setState(() => _ambientColor = PaletteCache.get(url)!.dominant);
      return;
    }
    try {
      final palette = await PaletteGenerator.fromImageProvider(
        ResizeImage(NetworkImage(url), width: 64),
      );
      final color = palette.dominantColor?.color;
      if (color == null) return;
      PaletteCache.set(
          url,
          PaletteColors(
            dominant: color,
            vibrant: palette.vibrantColor?.color ?? color,
            muted: palette.mutedColor?.color ?? color,
            bgColor: color,
            bgColorDark: color,
            bgColorBottom: const Color(0xFF121212),
          ));
      if (mounted && _colorUrl == url) setState(() => _ambientColor = color);
    } catch (_) {}
  }

  String _calcTotalDuration(List<Song> songs) {
    final totalMs = songs.fold<int>(0, (sum, s) => sum + s.durationMs);
    final minutes = totalMs ~/ 60000;
    if (minutes > 60) {
      final hours = minutes ~/ 60;
      final rem = minutes % 60;
      return '$hours hr $rem min';
    }
    return '$minutes min';
  }

  String get _emptyText => switch (_playlist.id) {
        likedSongsId => 'Songs you like appear here. Click the heart on a song.',
        downloadsId => 'Nothing downloaded yet. Right-click a song and choose Download.',
        _ => 'This playlist is empty. Right-click a song and choose "Add to playlist".',
      };

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final isCurrentPlaylist = player.currentPlaylistName == _playlist.name;
    final isPlayingThisPlaylist = isCurrentPlaylist && player.isPlaying;

    final filteredTracks = _searchQuery.isEmpty
        ? _tracks
        : _tracks
            .where((t) =>
                t.title.toLowerCase().contains(_searchQuery) ||
                t.artist.toLowerCase().contains(_searchQuery) ||
                t.album.toLowerCase().contains(_searchQuery))
            .toList();

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: _header()),
        SliverToBoxAdapter(child: _actions(player, isCurrentPlaylist, isPlayingThisPlaylist)),
        SliverToBoxAdapter(child: _tableHeader()),
        if (_loading)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(40),
              child: Center(
                child: CircularProgressIndicator(color: SpotifyColors.green, strokeWidth: 2),
              ),
            ),
          )
        else if (filteredTracks.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 28),
              child: Center(
                child: Text(
                  _searchQuery.isNotEmpty ? 'No songs matching "$_searchQuery"' : _emptyText,
                  style: SpotifyFonts.regular(color: SpotifyColors.lightGrey, fontSize: 14),
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            // Only the rows on screen are built, so long playlists scroll smoothly
            sliver: SliverFixedExtentList.builder(
              itemExtent: 58,
              itemCount: filteredTracks.length,
              itemBuilder: (context, index) {
                final song = filteredTracks[index];
                final isCurrent = player.currentSong?.id == song.id;
                return _DesktopTrackRow(
                  key: ValueKey(song.id),
                  index: index + 1,
                  song: song,
                  allTracks: _tracks,
                  playlist: _playlist,
                  isCurrent: isCurrent,
                  isPlaying: isCurrent && player.isPlaying,
                );
              },
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 40)),
      ],
    );
  }

  Widget _header() {
    return Container(
      padding: const EdgeInsets.fromLTRB(28, 40, 28, 24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            _ambientColor.withValues(alpha: 0.85),
            const Color(0xFF121212),
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black45,
                  blurRadius: 20,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: PlaylistCover(playlist: _playlist, songs: _tracks, size: 200),
          ),
          const SizedBox(width: 28),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  isBuiltInPlaylist(_playlist.id) ? 'YOUR LIBRARY' : 'PLAYLIST',
                  style: SpotifyFonts.bold(
                    color: Colors.white,
                    fontSize: 12,
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _playlist.name,
                  style: SpotifyFonts.title(
                    fontSize: 48,
                    color: Colors.white,
                    letterSpacing: -1.0,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 12),
                if (_playlist.description.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      _playlist.description,
                      style: SpotifyFonts.regular(
                        color: SpotifyColors.lightGrey,
                        fontSize: 14,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                Row(
                  children: [
                    const CircleAvatar(
                      radius: 12,
                      backgroundColor: SpotifyColors.green,
                      child: Icon(Icons.person, color: Colors.black, size: 14),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _playlist.owner.isNotEmpty ? _playlist.owner : 'You',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SpotifyFonts.bold(color: Colors.white, fontSize: 14),
                      ),
                    ),
                    Text(
                      ' • ${songCount(_tracks.length)}',
                      style: SpotifyFonts.regular(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 14,
                      ),
                    ),
                    if (_tracks.isNotEmpty)
                      Text(
                        ', ${_calcTotalDuration(_tracks)}',
                        style: SpotifyFonts.regular(
                          color: SpotifyColors.lightGrey,
                          fontSize: 14,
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

  Widget _actions(PlayerProvider player, bool isCurrentPlaylist, bool isPlayingThisPlaylist) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
      child: Row(
        children: [
          GestureDetector(
            onTap: () {
              if (_tracks.isEmpty) return;
              if (isCurrentPlaylist) {
                player.togglePlayPause();
              } else {
                player.playSong(_tracks.first, playlist: _tracks, playlistName: _playlist.name);
              }
            },
            child: Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(
                color: SpotifyColors.green,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black45,
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Center(
                child: Icon(
                  isPlayingThisPlaylist ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: Colors.black,
                  size: 32,
                ),
              ),
            ),
          ),
          const SizedBox(width: 24),
          IconButton(
            icon: Icon(
              Icons.shuffle_rounded,
              color: isCurrentPlaylist && player.isShuffled ? SpotifyColors.green : SpotifyColors.lightGrey,
              size: 26,
            ),
            tooltip: isCurrentPlaylist && player.isShuffled ? 'Turn off shuffle' : 'Shuffle play',
            onPressed: _tracks.isEmpty
                ? null
                : () => isCurrentPlaylist && player.isShuffled
                    ? player.toggleShuffle()
                    : player.playShuffled(_tracks, _playlist.name),
          ),
          const SizedBox(width: 8),
          _DownloadButton(songs: _tracks),
          const SizedBox(width: 8),
          Builder(
            builder: (context) => IconButton(
              icon: const Icon(Icons.more_horiz, color: SpotifyColors.lightGrey, size: 26),
              tooltip: 'More',
              onPressed: () {
                final box = context.findRenderObject()! as RenderBox;
                showPlaylistMenu(
                  this.context,
                  box.localToGlobal(box.size.bottomLeft(Offset.zero)),
                  _playlist,
                  _tracks,
                  onDeleted: () {
                    if (mounted) this.context.read<DesktopNavigationProvider>().forgetPlaylist(_playlist.id);
                  },
                );
              },
            ),
          ),
          if (_playlist.id == allSongsId) ...[
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: _loading ? null : () => showDuplicatesDialog(context),
              icon: const Icon(Icons.copy_all_rounded, size: 16, color: SpotifyColors.green),
              label: Text('Find duplicates', style: SpotifyFonts.bold(color: Colors.white, fontSize: 12.5)),
            ),
          ],
          const SizedBox(width: 12),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: Container(
            constraints: const BoxConstraints(maxWidth: 200),
            height: 36,
            child: TextField(
              controller: _searchCtrl,
              style: SpotifyFonts.regular(color: Colors.white, fontSize: 13),
              cursorColor: SpotifyColors.green,
              decoration: InputDecoration(
                hintText: 'Search in playlist',
                hintStyle: SpotifyFonts.regular(color: SpotifyColors.lightGrey, fontSize: 12),
                prefixIcon: const Icon(CupertinoIcons.search, size: 16, color: SpotifyColors.lightGrey),
                filled: true,
                fillColor: const Color(0xFF242424),
                contentPadding: EdgeInsets.zero,
              ),
              onChanged: (val) => setState(() => _searchQuery = val.trim().toLowerCase()),
            ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tableHeader() {
    final style = SpotifyFonts.bold(color: SpotifyColors.lightGrey, fontSize: 13);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(width: 40, child: Text('#', style: style)),
              Expanded(flex: 4, child: Text('Title', style: style)),
              const SizedBox(width: 16),
              Expanded(flex: 3, child: Text('Album', style: style)),
              const SizedBox(
                width: 88,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Icon(Icons.access_time_rounded, color: SpotifyColors.lightGrey, size: 16),
                ),
              ),
              const SizedBox(width: 32),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(color: Color(0xFF282828), height: 1),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

/// Downloads the whole page, shows the progress, and removes the downloads when all are there.
class _DownloadButton extends StatelessWidget {
  final List<Song> songs;
  const _DownloadButton({required this.songs});

  @override
  Widget build(BuildContext context) {
    final downloads = context.watch<DownloadsService>();
    final ids = songs.map((s) => s.id).toList();
    final done = ids.where(downloads.isDownloaded).length;
    if (ids.any(downloads.isActive)) {
      return IconButton(
        tooltip: 'Downloading: $done of ${ids.length}. Click to cancel',
        onPressed: () => downloads.cancel(ids),
        icon: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(
            value: ids.isEmpty ? null : done / ids.length,
            strokeWidth: 2.5,
            color: SpotifyColors.green,
            backgroundColor: const Color(0xFF3E3E3E),
          ),
        ),
      );
    }
    final isAll = songs.isNotEmpty && done == songs.length;
    return IconButton(
      icon: Icon(isAll ? Icons.download_done_rounded : Icons.download_rounded,
          color: isAll ? SpotifyColors.green : SpotifyColors.lightGrey, size: 26),
      tooltip: isAll ? 'Downloaded. Click to remove the downloads' : 'Download',
      onPressed: songs.isEmpty
          ? null
          : () async {
              if (!isAll) {
                downloads.download(songs);
                return;
              }
              final confirmed = await confirmDelete(context,
                  title: 'Remove downloads?',
                  message: '${songCount(songs.length)} will be deleted from this PC only. You can still play them online.');
              if (confirmed) downloads.remove(ids);
            },
    );
  }
}

class _DesktopTrackRow extends StatefulWidget {
  final int index;
  final Song song;
  final List<Song> allTracks;
  final Playlist playlist;
  final bool isCurrent;
  final bool isPlaying;

  const _DesktopTrackRow({
    super.key,
    required this.index,
    required this.song,
    required this.allTracks,
    required this.playlist,
    required this.isCurrent,
    required this.isPlaying,
  });

  @override
  State<_DesktopTrackRow> createState() => _DesktopTrackRowState();
}

class _DesktopTrackRowState extends State<_DesktopTrackRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerProvider>();
    final song = widget.song;
    final isLiked = player.isLiked(song.id);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: SongMenuRegion(
        song: song,
        playlist: widget.playlist,
        child: InkWell(
          onTap: () {
            if (widget.isCurrent) {
              player.togglePlayPause();
            } else {
              player.playSong(song, playlist: widget.allTracks, playlistName: widget.playlist.name);
            }
          },
          borderRadius: BorderRadius.circular(4),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: _hovered ? const Color(0xFF282828) : Colors.transparent,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Row(
              children: [
                // # Index or Play Icon
                SizedBox(
                  width: 40,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _hovered
                        ? Icon(
                            widget.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 20,
                          )
                        : (widget.isPlaying
                            ? const Icon(Icons.volume_up_rounded, color: SpotifyColors.green, size: 18)
                            : Text(
                                '${widget.index}',
                                style: SpotifyFonts.regular(
                                  color: widget.isCurrent ? SpotifyColors.green : SpotifyColors.lightGrey,
                                  fontSize: 14,
                                ),
                              )),
                  ),
                ),

                // Title, Art & Artist
                Expanded(
                  flex: 4,
                  child: Row(
                    children: [
                      SongCover(song: song, size: 40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              song.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: SpotifyFonts.bold(
                                color: widget.isCurrent ? SpotifyColors.green : Colors.white,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                DownloadMark(songId: song.id),
                                Expanded(
                                  child: Text(
                                    song.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: SpotifyFonts.regular(
                                      color: SpotifyColors.lightGrey,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 16),

                // Album
                Expanded(
                  flex: 3,
                  child: Text(
                    song.album.isNotEmpty ? song.album : '—',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SpotifyFonts.regular(
                      color: SpotifyColors.lightGrey,
                      fontSize: 13,
                    ),
                  ),
                ),

                // Duration & Like
                SizedBox(
                  width: 88,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (_hovered || isLiked)
                        IconButton(
                          tooltip: isLiked ? 'Remove from Liked Songs' : 'Add to Liked Songs',
                          icon: Icon(
                            isLiked ? Icons.favorite : Icons.favorite_border,
                            color: isLiked ? SpotifyColors.green : SpotifyColors.lightGrey,
                            size: 16,
                          ),
                          onPressed: () => player.toggleLike(song.id),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                          style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                        ),
                      Text(
                        song.durationFormatted,
                        style: SpotifyFonts.regular(
                          color: SpotifyColors.lightGrey,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 32,
                  child: _hovered ? SongMenuButton(song: song, playlist: widget.playlist) : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
