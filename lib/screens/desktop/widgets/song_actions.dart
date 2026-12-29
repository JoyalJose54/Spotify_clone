import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../models/models.dart';
import '../../../providers/app_provider.dart';
import '../../../services/downloads_service.dart';
import '../../../services/firebase_service.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/playlist_order.dart';

PopupMenuItem<VoidCallback> menuItem(IconData icon, String label, VoidCallback action, {Color color = Colors.white}) =>
    PopupMenuItem(
      value: action,
      height: 40,
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 12),
          Text(label, style: SpotifyFonts.regular(color: color, fontSize: 13)),
        ],
      ),
    );

/// Opens a menu at the mouse and runs the chosen action.
Future<void> showActionMenu(BuildContext context, Offset position, List<PopupMenuEntry<VoidCallback>> items) async {
  final screen = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final action = await showMenu<VoidCallback>(
    context: context,
    color: const Color(0xFF282828),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    position: RelativeRect.fromRect(position & Size.zero, Offset.zero & screen.size),
    items: items,
  );
  action?.call();
}

void showError(BuildContext context, String message) =>
    SpotifyToast.show(context, message, icon: Icons.error_outline, iconColor: Colors.redAccent);

/// Runs a change in the database and shows a message if it fails.
Future<bool> tryChange(BuildContext context, Future<void> Function() change, String failure) async {
  try {
    await change();
    return true;
  } catch (e) {
    debugPrint('[Desktop] $failure: $e');
    if (context.mounted) showError(context, failure);
    return false;
  }
}

Future<bool> confirmDelete(BuildContext context, {required String title, required String message}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF282828),
        title: Text(title, style: SpotifyFonts.bold(color: Colors.white, fontSize: 18)),
        content: SizedBox(
          width: 380,
          child: Text(message, style: SpotifyFonts.regular(color: SpotifyColors.lightGrey, fontSize: 14)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel', style: SpotifyFonts.bold(color: SpotifyColors.lightGrey, fontSize: 14)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, shape: const StadiumBorder()),
            onPressed: () => Navigator.pop(context, true),
            child: Text('Delete', style: SpotifyFonts.bold(color: Colors.white, fontSize: 14)),
          ),
        ],
      ),
    ) ??
    false;

// ── Sharing ──────────────────────────────────────────────────────────────────

/// The song's name with a YouTube link, as friends can't open songs from this app.
String songShareText(Song song) {
  final link = song.videoId.isNotEmpty
      ? 'https://youtu.be/${song.videoId}'
      : 'https://www.youtube.com/results?search_query=${Uri.encodeComponent('${song.title} ${song.artist}')}';
  return '${song.title} – ${song.artist}\n$link';
}

String playlistShareText(String name, List<Song> songs) {
  const max = 100;
  return [
    '$name (${songCount(songs.length)})\n',
    for (final (i, song) in songs.take(max).indexed) '${i + 1}. ${song.title} – ${song.artist}',
    if (songs.length > max) '…and ${songs.length - max} more',
  ].join('\n');
}

Future<void> copyToShare(BuildContext context, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) SpotifyToast.show(context, 'Copied. Paste it in any chat.', icon: Icons.copy_rounded);
}

// ── Song menu ────────────────────────────────────────────────────────────────

/// [playlist] is the page the song is shown on, if any.
void showSongMenu(BuildContext context, Offset position, Song song, {Playlist? playlist}) {
  final player = context.read<PlayerProvider>();
  final downloads = DownloadsService.instance;
  final isLiked = player.isLiked(song.id);
  showActionMenu(context, position, [
    menuItem(Icons.playlist_play_rounded, 'Play next', () {
      player.playNext(song);
      SpotifyToast.show(context, 'Plays next', icon: Icons.playlist_play_rounded);
    }),
    menuItem(Icons.queue_music_rounded, 'Add to queue', () {
      player.addToQueue(song);
      SpotifyToast.show(context, 'Added to queue', icon: Icons.queue_music_rounded);
    }),
    const PopupMenuDivider(height: 8),
    menuItem(Icons.playlist_add_rounded, 'Add to playlist…', () => showAddToPlaylist(context, song)),
    menuItem(isLiked ? Icons.favorite : Icons.favorite_border, isLiked ? 'Remove from Liked Songs' : 'Add to Liked Songs',
        () => player.toggleLike(song.id)),
    if (downloads.isActive(song.id))
      menuItem(Icons.cancel_outlined, 'Cancel download', () => downloads.cancel([song.id]))
    else if (downloads.isDownloaded(song.id))
      menuItem(Icons.delete_sweep_outlined, 'Remove download', () => downloads.remove([song.id]))
    else if (song.streamUrl.isNotEmpty)
      menuItem(Icons.download_rounded, 'Download', () => downloads.download([song])),
    menuItem(Icons.share_rounded, 'Copy link to share', () => copyToShare(context, songShareText(song))),
    if (playlist != null && !isBuiltInPlaylist(playlist.id))
      menuItem(
          Icons.remove_circle_outline,
          'Remove from this playlist',
          () => tryChange(context, () => FirebaseService.removeTrackFromPlaylist(playlist.id, song.id),
              "Couldn't remove the song")),
    if (playlist?.id == allSongsId) ...[
      const PopupMenuDivider(height: 8),
      menuItem(Icons.delete_outline, 'Delete from library', () => _deleteSong(context, song), color: Colors.redAccent),
    ],
  ]);
}

Future<void> _deleteSong(BuildContext context, Song song) async {
  final confirmed = await confirmDelete(context,
      title: 'Delete this song?',
      message: '"${song.title}" is deleted for good from your database, all playlists and the online storage. '
          "This can't be undone.");
  if (!confirmed || !context.mounted) return;
  if (await tryChange(context, () => FirebaseService.deleteTrack(song.id), "Couldn't delete the song") &&
      context.mounted) {
    SpotifyToast.show(context, 'Deleted "${song.title}"', icon: Icons.delete_outline);
  }
}

/// Opens the song menu on a right-click.
class SongMenuRegion extends StatelessWidget {
  final Song song;
  final Playlist? playlist;
  final Widget child;
  const SongMenuRegion({super.key, required this.song, this.playlist, required this.child});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onSecondaryTapUp: (d) => showSongMenu(context, d.globalPosition, song, playlist: playlist),
        child: child,
      );
}

/// The three dots at the end of a song's row.
class SongMenuButton extends StatelessWidget {
  final Song song;
  final Playlist? playlist;
  const SongMenuButton({super.key, required this.song, this.playlist});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'More',
        icon: const Icon(Icons.more_horiz, color: SpotifyColors.lightGrey, size: 18),
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
        onPressed: () {
          final box = context.findRenderObject()! as RenderBox;
          showSongMenu(context, box.localToGlobal(box.size.bottomLeft(Offset.zero)), song, playlist: playlist);
        },
      );
}

// ── Adding to playlists ──────────────────────────────────────────────────────

Future<void> showAddToPlaylist(BuildContext context, Song song) => showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: const Color(0xFF282828),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: SizedBox(
          width: 380,
          height: 480,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                child: Text('Add "${song.title}" to…',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SpotifyFonts.bold(color: Colors.white, fontSize: 16)),
              ),
              Expanded(
                child: StreamBuilder<List<Playlist>>(
                  stream: FirebaseService.streamPlaylists(),
                  builder: (context, snapshot) {
                    final playlists = [...?snapshot.data]
                      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
                    return Material(
                      color: Colors.transparent,
                      child: ListView(
                        children: [
                          for (final playlist in playlists)
                            CheckboxListTile(
                              value: playlist.trackIds.contains(song.id),
                              activeColor: SpotifyColors.green,
                              checkColor: Colors.black,
                              title:
                                  Text(playlist.name, style: SpotifyFonts.regular(color: Colors.white, fontSize: 14)),
                              onChanged: (add) => tryChange(
                                  context,
                                  () => add == true
                                      ? FirebaseService.addTrackToPlaylist(playlist.id, song.id)
                                      : FirebaseService.removeTrackFromPlaylist(playlist.id, song.id),
                                  "Couldn't change the playlist"),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text('Done', style: SpotifyFonts.bold(color: SpotifyColors.green, fontSize: 14)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

// ── Playlist menu ────────────────────────────────────────────────────────────

/// [onDeleted] runs after the user deleted the playlist.
void showPlaylistMenu(BuildContext context, Offset position, Playlist playlist, List<Song> songs,
    {VoidCallback? onDeleted}) {
  final downloads = DownloadsService.instance;
  final ids = songs.map((s) => s.id).toList();
  final canDownload = songs.any((s) => !downloads.isDownloaded(s.id) && !downloads.isActive(s.id));
  showActionMenu(context, position, [
    if (songs.isNotEmpty && canDownload)
      menuItem(Icons.download_rounded, 'Download all', () => downloads.download(songs)),
    if (ids.any(downloads.isActive))
      menuItem(Icons.cancel_outlined, 'Cancel downloads', () => downloads.cancel(ids)),
    if (ids.any(downloads.isDownloaded))
      menuItem(Icons.delete_sweep_outlined, 'Remove downloads', () => downloads.remove(ids)),
    if (songs.isNotEmpty)
      menuItem(Icons.share_rounded, 'Copy song list to share',
          () => copyToShare(context, playlistShareText(playlist.name, songs))),
    if (!isBuiltInPlaylist(playlist.id)) ...[
      menuItem(Icons.edit_outlined, 'Rename', () => _renamePlaylist(context, playlist)),
      menuItem(Icons.delete_outline, 'Delete playlist', () async {
        final confirmed = await confirmDelete(context,
            title: 'Delete this playlist?',
            message: '"${playlist.name}" is deleted for good. Its songs stay in your library.');
        if (!confirmed || !context.mounted) return;
        if (await tryChange(
            context, () => FirebaseService.deletePlaylist(playlist.id), "Couldn't delete the playlist")) {
          onDeleted?.call();
        }
      }, color: Colors.redAccent),
    ],
  ]);
}

Future<void> _renamePlaylist(BuildContext context, Playlist playlist) async {
  final controller = TextEditingController(text: playlist.name);
  final name = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: const Color(0xFF282828),
      title: Text('Rename playlist', style: SpotifyFonts.bold(color: Colors.white, fontSize: 18)),
      content: TextField(
        controller: controller,
        autofocus: true,
        style: SpotifyFonts.regular(color: Colors.white, fontSize: 14),
        cursorColor: SpotifyColors.green,
        onSubmitted: (value) => Navigator.pop(context, value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancel', style: SpotifyFonts.bold(color: SpotifyColors.lightGrey, fontSize: 14)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, controller.text),
          child: Text('Save', style: SpotifyFonts.bold(color: SpotifyColors.green, fontSize: 14)),
        ),
      ],
    ),
  );
  final clean = name?.trim() ?? '';
  if (clean.isEmpty || clean == playlist.name || !context.mounted) return;
  await tryChange(context, () => FirebaseService.renamePlaylist(playlist.id, clean), "Couldn't rename the playlist");
}

/// A small mark on downloaded songs, or a spinner while downloading.
class DownloadMark extends StatelessWidget {
  final String songId;
  const DownloadMark({super.key, required this.songId});

  @override
  Widget build(BuildContext context) {
    final downloads = context.watch<DownloadsService>();
    if (downloads.isActive(songId)) {
      return const Padding(
        padding: EdgeInsets.only(right: 6),
        child: SizedBox(
            width: 11, height: 11, child: CircularProgressIndicator(strokeWidth: 1.6, color: SpotifyColors.green)),
      );
    }
    if (!downloads.isDownloaded(songId)) return const SizedBox.shrink();
    return const Padding(
      padding: EdgeInsets.only(right: 5),
      child: Icon(Icons.download_done_rounded, color: SpotifyColors.green, size: 14),
    );
  }
}
