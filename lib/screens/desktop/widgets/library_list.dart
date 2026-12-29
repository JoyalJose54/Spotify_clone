import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/models.dart';
import '../../../providers/app_provider.dart';
import '../../../providers/desktop_navigation_provider.dart';
import '../../../services/downloads_service.dart';
import '../../../services/firebase_service.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/playlist_order.dart';
import 'library_lock_dialog.dart';
import 'playlist_cover.dart';
import 'song_actions.dart';

/// All Songs, Liked Songs, Downloads and the playlists. Drag a row's handle, or hold the row, to move it.
/// The order is shared with the Android app; All Songs always stays on top.
class LibraryList extends StatefulWidget {
  final String filter;
  const LibraryList({super.key, required this.filter});

  @override
  State<LibraryList> createState() => _LibraryListState();
}

class _LibraryListState extends State<LibraryList> {
  final _playlists = FirebaseService.streamPlaylists();
  final _order = FirebaseService.streamPlaylistOrder();
  final _allSongs = FirebaseService.streamAllTracks();

  /// The order while it's being saved, so the list doesn't jump back.
  List<String>? _newOrder;

  Future<void> _move(List<Playlist> shown, int from, int to) async {
    final ids = shown.map((p) => p.id).toList();
    ids.insert(to, ids.removeAt(from));
    setState(() => _newOrder = ids);
    await tryChange(context, () => FirebaseService.savePlaylistOrder(ids), "Couldn't save the order");
    if (mounted) setState(() => _newOrder = null);
  }

  Future<void> _open(Playlist playlist) async {
    final nav = context.read<DesktopNavigationProvider>();
    if (playlist.id == allSongsId && nav.current.playlist?.id != allSongsId) {
      if (!await unlockLibrary(context)) return;
    }
    nav.goPlaylist(playlist);
  }

  @override
  Widget build(BuildContext context) {
    final currentId = context.select<DesktopNavigationProvider, String?>((nav) => nav.current.playlist?.id);
    final likedIds = context.watch<PlayerProvider>().likedSongIds;
    final downloads = context.watch<DownloadsService>();

    return StreamBuilder<List<Song>>(
      stream: _allSongs,
      builder: (_, songs) => StreamBuilder<List<String>>(
        stream: _order,
        builder: (_, order) => StreamBuilder<List<Playlist>>(
          stream: _playlists,
          builder: (context, playlists) {
            final library = songs.data ?? const <Song>[];
            final all = Playlist(id: allSongsId, name: 'All Songs', owner: 'You', tracks: library);
            final builtIn = [
              Playlist(
                  id: likedSongsId,
                  name: 'Liked Songs',
                  owner: 'You',
                  tracks: library.where((s) => likedIds.contains(s.id)).toList()),
              Playlist(id: downloadsId, name: 'Downloads', owner: 'You', tracks: downloads.songs),
            ];
            final sorted = sortPlaylists(builtIn, playlists.data ?? const [], _newOrder ?? order.data ?? const []);
            final matches = [all, ...sorted].where((p) => p.name.toLowerCase().contains(widget.filter)).toList();

            Widget row(Playlist p, {Widget? handle}) => _LibraryRow(
                  playlist: p,
                  isActive: p.id == currentId,
                  handle: handle,
                  onTap: () => _open(p),
                );

            if (widget.filter.isNotEmpty) {
              return ListView(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                children: [for (final p in matches) row(p)],
              );
            }
            return ReorderableListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              buildDefaultDragHandles: false,
              header: row(all),
              itemCount: sorted.length,
              proxyDecorator: (child, _, __) =>
                  Material(color: const Color(0xFF282828), borderRadius: BorderRadius.circular(6), child: child),
              onReorder: (from, to) => _move(sorted, from, to > from ? to - 1 : to),
              itemBuilder: (_, i) => ReorderableDelayedDragStartListener(
                key: ValueKey(sorted[i].id),
                index: i,
                child: row(
                  sorted[i],
                  handle: ReorderableDragStartListener(
                    index: i,
                    child: const MouseRegion(
                      cursor: SystemMouseCursors.grab,
                      child: Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(Icons.drag_indicator, color: SpotifyColors.lightGrey, size: 18),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _LibraryRow extends StatefulWidget {
  final Playlist playlist;
  final bool isActive;
  final Widget? handle;
  final VoidCallback onTap;
  const _LibraryRow({required this.playlist, required this.isActive, required this.handle, required this.onTap});

  @override
  State<_LibraryRow> createState() => _LibraryRowState();
}

class _LibraryRowState extends State<_LibraryRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final playlist = widget.playlist;
    final isAllSongs = playlist.id == allSongsId;
    final count = playlist.tracks.length;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        // All Songs' menu would show its songs without the password
        onSecondaryTapUp: isAllSongs
            ? null
            : (d) => showPlaylistMenu(context, d.globalPosition, playlist, playlist.tracks, onDeleted: () {
                  if (context.mounted) context.read<DesktopNavigationProvider>().forgetPlaylist(playlist.id);
                }),
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: widget.isActive
                  ? const Color(0xFF282828)
                  : (_hovered ? const Color(0xFF1E1E1E) : Colors.transparent),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                PlaylistCover(playlist: playlist, songs: playlist.tracks, size: 48),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        playlist.name,
                        style: SpotifyFonts.bold(
                          color: widget.isActive ? SpotifyColors.green : Colors.white,
                          fontSize: 14,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${isAllSongs ? 'Pinned' : 'Playlist'} • ${songCount(count)}',
                        style: SpotifyFonts.regular(
                          color: SpotifyColors.lightGrey,
                          fontSize: 12,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (isAllSongs)
                  const Icon(Icons.lock_outline, color: SpotifyColors.lightGrey, size: 16)
                else if (widget.handle case final handle?)
                  Opacity(opacity: _hovered ? 1 : 0, child: handle),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
