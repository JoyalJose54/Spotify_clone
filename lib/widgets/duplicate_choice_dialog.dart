import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/song_matcher.dart';
import 'song_cover.dart';

enum DuplicateChoice { useExisting, goOn }

/// Asks what to do with a song that is, or may be, in the library. Null when closed.
Future<DuplicateChoice?> showDuplicateChoice(
  BuildContext context, {
  required List<LibraryMatch> matches,
  required String goOnLabel,
  String? useExistingLabel,
}) {
  final isSure = matches.first.result.isSure;
  return showDialog<DuplicateChoice>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: const Color(0xFF1E1E1E),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(isSure ? 'Already in your library' : 'This might be in your library',
          style: SpotifyFonts.bold(color: Colors.white, fontSize: 18)),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final match in matches.take(5))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: SongCover(song: match.song, size: 46),
                  title: Text(match.song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SpotifyFonts.bold(color: Colors.white, fontSize: 14)),
                  subtitle: Text('${match.song.artist}\n${match.result.reason}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: SpotifyFonts.regular(color: SpotifyColors.lightGrey, fontSize: 12)),
                ),
            ],
          ),
        ),
      ),
      actionsOverflowDirection: VerticalDirection.up,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancel', style: SpotifyFonts.bold(color: SpotifyColors.lightGrey, fontSize: 13)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, DuplicateChoice.goOn),
          child: Text(goOnLabel, style: SpotifyFonts.bold(color: Colors.white, fontSize: 13)),
        ),
        if (useExistingLabel != null)
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: SpotifyColors.green, foregroundColor: Colors.black, shape: const StadiumBorder()),
            onPressed: () => Navigator.pop(context, DuplicateChoice.useExisting),
            child: Text(useExistingLabel, style: SpotifyFonts.bold(color: Colors.black, fontSize: 13)),
          ),
      ],
    ),
  );
}
