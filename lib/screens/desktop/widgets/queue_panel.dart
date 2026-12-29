import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/models.dart';
import '../../../providers/app_provider.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/song_cover.dart';
import 'song_actions.dart';

/// The song playing now, the songs the user queued, and the rest of the playlist.
class QueuePanel extends StatelessWidget {
  const QueuePanel({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final queue = player.queue;
    if (queue.isEmpty) {
      return Center(
        child: Text(
          'Queue is empty',
          style: SpotifyFonts.regular(color: SpotifyColors.lightGrey, fontSize: 14),
        ),
      );
    }
    final now = player.queueIndex;
    final firstNext = now + 1 + player.queuedCount;
    final from = player.currentPlaylistName;

    SliverToBoxAdapter title(String text) => SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
            child: Text(text, style: SpotifyFonts.bold(color: Colors.white, fontSize: 14)),
          ),
        );

    SliverFixedExtentList rows(int start, int end) => SliverFixedExtentList.builder(
          itemExtent: 52,
          itemCount: end - start,
          itemBuilder: (_, i) => _QueueRow(
            song: queue[start + i],
            isCurrent: start + i == now,
            onTap: () => start + i == now ? player.togglePlayPause() : player.skipToQueueIndex(start + i),
            onRemove: start + i == now ? null : () => player.removeFromQueue(start + i),
          ),
        );

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          sliver: SliverMainAxisGroup(
            slivers: [
              title('Now playing'),
              rows(now, now + 1),
              if (player.queuedCount > 0) ...[title('Next in queue'), rows(now + 1, firstNext)],
              if (firstNext < queue.length) ...[
                title(from == null ? 'Next up' : 'Next from: $from'),
                rows(firstNext, queue.length),
              ],
            ],
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 20)),
      ],
    );
  }
}

class _QueueRow extends StatefulWidget {
  final Song song;
  final bool isCurrent;
  final VoidCallback onTap;
  final VoidCallback? onRemove;
  const _QueueRow({required this.song, required this.isCurrent, required this.onTap, required this.onRemove});

  @override
  State<_QueueRow> createState() => _QueueRowState();
}

class _QueueRowState extends State<_QueueRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final song = widget.song;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: SongMenuRegion(
        song: song,
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                SongCover(song: song, size: 38),
                const SizedBox(width: 10),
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
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        song.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SpotifyFonts.regular(
                          color: SpotifyColors.lightGrey,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_hovered && widget.onRemove != null)
                  IconButton(
                    tooltip: 'Remove from queue',
                    onPressed: widget.onRemove,
                    icon: const Icon(Icons.close, color: SpotifyColors.lightGrey, size: 16),
                  )
                else
                  Text(
                    song.durationFormatted,
                    style: SpotifyFonts.regular(
                      color: SpotifyColors.lightGrey,
                      fontSize: 11,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
