import '../models/models.dart';

const allSongsId = 'all_songs';
const likedSongsId = 'liked_songs';
const downloadsId = 'downloads';

/// Pages made by the app itself, which can't be renamed or deleted.
bool isBuiltInPlaylist(String id) => id == allSongsId || id == likedSongsId || id == downloadsId;

String songCount(int count) => count == 1 ? '1 song' : '$count songs';

/// Puts the playlists in the user's own order, which the Android app also uses. Older orders hold
/// names instead of IDs. Playlists missing from the order go last, by name.
List<Playlist> sortPlaylists(List<Playlist> builtIn, List<Playlist> playlists, List<String> order) {
  // An order saved before Liked Songs and Downloads could be moved doesn't mention them
  final knowsBuiltIn = builtIn.any((p) => order.contains(p.id));
  final wanted = order.map((o) => o.trim().toLowerCase()).toList();
  int place(Playlist p) {
    final index =
        wanted.indexWhere((o) => o == p.id.trim().toLowerCase() || o == p.name.trim().toLowerCase());
    return index < 0 ? 9999 : index;
  }

  final sorted = [if (knowsBuiltIn) ...builtIn, ...playlists]..sort((a, b) {
      final byPlace = place(a).compareTo(place(b));
      return byPlace != 0 ? byPlace : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  return [if (!knowsBuiltIn) ...builtIn, ...sorted];
}
