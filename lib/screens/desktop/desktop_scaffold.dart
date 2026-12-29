import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/desktop_navigation_provider.dart';
import '../album/album_screen.dart';
import '../ingestion/ingestion_page.dart';
import 'desktop_bottom_player.dart';
import 'desktop_home_view.dart';
import 'desktop_left_sidebar.dart';
import 'desktop_playlist_view.dart';
import 'desktop_right_sidebar.dart';
import 'desktop_search_view.dart';
import 'desktop_top_bar.dart';

class SpotifyDesktopScaffold extends StatelessWidget {
  const SpotifyDesktopScaffold({super.key});

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<DesktopNavigationProvider>();

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // ── Top Navigation Bar ───────────────────────────────────────────
            const DesktopTopBar(),

            // ── Main Content Area (Sidebar + Center Content + Right Panel) ───
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Left Sidebar (Navigation & Library)
                    const DesktopLeftSidebar(),
                    const SizedBox(width: 8),

                    // Center Dynamic Content View
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF121212),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: _buildCenterContent(nav),
                      ),
                    ),

                    // Collapsible Right Panel (Now Playing / Lyrics / Queue)
                    if (nav.rightPanelMode != DesktopRightPanelMode.none) ...[
                      const SizedBox(width: 8),
                      const DesktopRightSidebar(),
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 8),

            // ── Persistent Desktop Playback Bar ──────────────────────────────
            const DesktopBottomPlayer(),
          ],
        ),
      ),
    );
  }

  Widget _buildCenterContent(DesktopNavigationProvider nav) {
    switch (nav.currentType) {
      case DesktopPageType.home:
      case DesktopPageType.library:
        return const DesktopHomeView();

      case DesktopPageType.search:
        return DesktopSearchView(query: nav.searchQuery);

      case DesktopPageType.playlist:
        if (nav.current.playlist != null) {
          return DesktopPlaylistView(
            key: ValueKey(nav.current.playlist!.id),
            playlist: nav.current.playlist!,
          );
        }
        return const DesktopHomeView();

      case DesktopPageType.album:
        if (nav.current.albumId != null) {
          return AlbumScreen(
            albumId: nav.current.albumId!,
            albumTitle: nav.current.albumTitle ?? '',
            albumArtist: nav.current.albumArtist ?? '',
            albumImage: nav.current.albumImage ?? '',
            albumYear: nav.current.albumYear ?? 0,
          );
        }
        return const DesktopHomeView();

      case DesktopPageType.ingestion:
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              nav.goHome();
            }
          },
          child: const IngestionPage(),
        );
    }
  }
}

