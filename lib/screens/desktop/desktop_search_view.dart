import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import '../../models/models.dart';
import '../../providers/app_provider.dart';
import '../../providers/desktop_navigation_provider.dart';
import '../../services/firebase_service.dart';
import '../../theme/app_theme.dart';
import 'widgets/song_actions.dart';

class DesktopSearchView extends StatefulWidget {
  final String query;
  const DesktopSearchView({super.key, required this.query});

  @override
  State<DesktopSearchView> createState() => _DesktopSearchViewState();
}

class _DesktopSearchViewState extends State<DesktopSearchView> {
  List<Song> _results = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _performSearch(widget.query);
  }

  @override
  void didUpdateWidget(DesktopSearchView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query) {
      _performSearch(widget.query);
    }
  }

  Future<void> _performSearch(String q) async {
    final trimmed = q.trim();
    if (trimmed.isEmpty) {
      if (mounted) setState(() => _results = []);
      return;
    }

    setState(() => _loading = true);
    final res = await FirebaseService.searchTracks(trimmed);
    if (mounted) {
      setState(() {
        _results = res;
        _loading = false;
      });
    }
  }

  static const _genres = [
    _GenreItem('Pop', Color(0xFF148A08), Color(0xFF0D5C05)),
    _GenreItem('Hip-Hop', Color(0xFFBC5900), Color(0xFF823D00)),
    _GenreItem('Rock', Color(0xFFE91429), Color(0xFFA10E1C)),
    _GenreItem('Dance / Electronic', Color(0xFFD84000), Color(0xFF9E2E00)),
    _GenreItem('Indie', Color(0xFF608108), Color(0xFF415705)),
    _GenreItem('Chill', Color(0xFF477D95), Color(0xFF2E5161)),
    _GenreItem('Workout', Color(0xFF777777), Color(0xFF4F4F4F)),
    _GenreItem('Focus', Color(0xFF503750), Color(0xFF342434)),
    _GenreItem('Party', Color(0xFF537AA1), Color(0xFF36506A)),
    _GenreItem('R&B', Color(0xFFDC148C), Color(0xFF960D5F)),
    _GenreItem('Jazz', Color(0xFF1E3264), Color(0xFF132040)),
    _GenreItem('Sleep', Color(0xFF1E3264), Color(0xFF0F1A32)),
  ];

  @override
  Widget build(BuildContext context) {
    if (widget.query.trim().isEmpty) {
      return _buildBrowseAll();
    }

    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: SpotifyColors.green, strokeWidth: 2),
      );
    }

    if (_results.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.search_off_rounded, size: 64, color: SpotifyColors.lightGrey),
            const SizedBox(height: 16),
            Text(
              'No results found for "${widget.query}"',
              style: SpotifyFonts.bold(color: Colors.white, fontSize: 20),
            ),
            const SizedBox(height: 8),
            Text(
              'Please check the spelling or try searching for another artist or title.',
              style: SpotifyFonts.regular(color: SpotifyColors.lightGrey, fontSize: 14),
            ),
          ],
        ),
      );
    }

    return _buildSearchResults();
  }

  Widget _buildBrowseAll() {
    final nav = context.read<DesktopNavigationProvider>();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Browse all',
            style: SpotifyFonts.title(fontSize: 26, color: Colors.white),
          ),
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = (constraints.maxWidth / 200).floor().clamp(2, 6);
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _genres.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisExtent: 110,
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                ),
                itemBuilder: (context, index) {
                  final g = _genres[index];
                  return InkWell(
                    onTap: () => nav.setSearchQuery(g.name),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [g.color1, g.color2],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      padding: const EdgeInsets.all(14),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: Text(
                          g.name,
                          style: SpotifyFonts.title(
                            fontSize: 18,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSearchResults() {
    final topResult = _results.first;
    final otherSongs = _results.take(5).toList();
    final player = context.watch<PlayerProvider>();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Result Card (Left)
              SizedBox(
                width: 380,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Top result', style: SpotifyFonts.title(fontSize: 22, color: Colors.white)),
                    const SizedBox(height: 14),
                    _DesktopTopResultCard(song: topResult, allResults: _results),
                  ],
                ),
              ),

              const SizedBox(width: 32),

              // Songs List (Right)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Songs', style: SpotifyFonts.title(fontSize: 22, color: Colors.white)),
                    const SizedBox(height: 14),
                    ...otherSongs.map((song) => _DesktopSearchTrackTile(
                          song: song,
                          allSongs: _results,
                          isCurrent: player.currentSong?.id == song.id,
                        )),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 40),

          // Additional Results
          if (_results.length > 5) ...[
            Text('More tracks', style: SpotifyFonts.title(fontSize: 22, color: Colors.white)),
            const SizedBox(height: 14),
            ..._results.skip(5).map((song) => _DesktopSearchTrackTile(
                  song: song,
                  allSongs: _results,
                  isCurrent: player.currentSong?.id == song.id,
                )),
          ],
        ],
      ),
    );
  }
}

class _GenreItem {
  final String name;
  final Color color1;
  final Color color2;
  const _GenreItem(this.name, this.color1, this.color2);
}

class _DesktopTopResultCard extends StatefulWidget {
  final Song song;
  final List<Song> allResults;
  const _DesktopTopResultCard({required this.song, required this.allResults});

  @override
  State<_DesktopTopResultCard> createState() => _DesktopTopResultCardState();
}

class _DesktopTopResultCardState extends State<_DesktopTopResultCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerProvider>();

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: SongMenuRegion(
        song: widget.song,
        child: InkWell(
        onTap: () => player.playSong(widget.song, playlist: widget.allResults),
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: _hovered ? const Color(0xFF242424) : const Color(0xFF181818),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: widget.song.imageUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: widget.song.imageUrl,
                        width: 92,
                        height: 92,
                        fit: BoxFit.cover,
                      )
                    : Container(width: 92, height: 92, color: SpotifyColors.surface),
              ),
              const SizedBox(height: 16),
              Text(
                widget.song.title,
                style: SpotifyFonts.title(fontSize: 26, color: Colors.white),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF121212),
                      borderRadius: BorderRadius.circular(500),
                    ),
                    child: Text(
                      'Song',
                      style: SpotifyFonts.bold(color: Colors.white, fontSize: 11),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.song.artist,
                      style: SpotifyFonts.bold(color: SpotifyColors.lightGrey, fontSize: 13),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (_hovered)
                    Container(
                      width: 48,
                      height: 48,
                      decoration: const BoxDecoration(
                        color: SpotifyColors.green,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(color: Colors.black45, blurRadius: 8, offset: Offset(0, 4)),
                        ],
                      ),
                      child: const Center(
                        child: Icon(Icons.play_arrow_rounded, color: Colors.black, size: 30),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

class _DesktopSearchTrackTile extends StatefulWidget {
  final Song song;
  final List<Song> allSongs;
  final bool isCurrent;

  const _DesktopSearchTrackTile({
    required this.song,
    required this.allSongs,
    required this.isCurrent,
  });

  @override
  State<_DesktopSearchTrackTile> createState() => _DesktopSearchTrackTileState();
}

class _DesktopSearchTrackTileState extends State<_DesktopSearchTrackTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerProvider>();

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: SongMenuRegion(
        song: widget.song,
        child: InkWell(
        onTap: () => player.playSong(widget.song, playlist: widget.allSongs),
        borderRadius: BorderRadius.circular(4),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: _hovered ? const Color(0xFF282828) : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: widget.song.imageUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: widget.song.imageUrl,
                        width: 42,
                        height: 42,
                        fit: BoxFit.cover,
                      )
                    : Container(width: 42, height: 42, color: SpotifyColors.surface),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.song.title,
                      style: SpotifyFonts.bold(
                        color: widget.isCurrent ? SpotifyColors.green : Colors.white,
                        fontSize: 14,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.song.artist,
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
              IconButton(
                icon: Icon(
                  player.isLiked(widget.song.id) ? Icons.favorite : Icons.favorite_border,
                  color: player.isLiked(widget.song.id) ? SpotifyColors.green : SpotifyColors.lightGrey,
                  size: 18,
                ),
                onPressed: () => player.toggleLike(widget.song.id),
              ),
              const SizedBox(width: 12),
              Text(
                widget.song.durationFormatted,
                style: SpotifyFonts.regular(
                  color: SpotifyColors.lightGrey,
                  fontSize: 12,
                ),
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

