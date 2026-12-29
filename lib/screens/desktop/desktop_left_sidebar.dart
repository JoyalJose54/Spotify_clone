import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/desktop_navigation_provider.dart';
import '../../services/firebase_service.dart';
import '../../theme/app_theme.dart';
import 'widgets/library_list.dart';

class DesktopLeftSidebar extends StatefulWidget {
  const DesktopLeftSidebar({super.key});

  @override
  State<DesktopLeftSidebar> createState() => _DesktopLeftSidebarState();
}

class _DesktopLeftSidebarState extends State<DesktopLeftSidebar> {
  String _activeFilter = 'Playlists';
  String _searchFilter = '';
  bool _isSearchExpanded = false;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _showCreatePlaylistDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF282828),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          'Create playlist',
          style: SpotifyFonts.bold(color: Colors.white, fontSize: 18),
        ),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          style: SpotifyFonts.regular(color: Colors.white, fontSize: 14),
          cursorColor: SpotifyColors.green,
          decoration: InputDecoration(
            hintText: 'Playlist name',
            hintStyle: SpotifyFonts.regular(color: SpotifyColors.lightGrey, fontSize: 14),
            filled: true,
            fillColor: const Color(0xFF3E3E3E),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide.none),
          ),
          onSubmitted: (val) async {
            if (val.trim().isNotEmpty) {
              Navigator.pop(ctx);
              final newId = await FirebaseService.createPlaylist(name: val.trim());
              if (newId != null && mounted) {
                final pl = await FirebaseService.fetchPlaylist(newId);
                if (pl != null && mounted) {
                  context.read<DesktopNavigationProvider>().goPlaylist(pl);
                }
              }
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: SpotifyFonts.bold(color: SpotifyColors.lightGrey, fontSize: 14)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: SpotifyColors.green,
              foregroundColor: Colors.black,
              shape: const StadiumBorder(),
            ),
            onPressed: () async {
              final val = nameCtrl.text.trim();
              if (val.isNotEmpty) {
                Navigator.pop(ctx);
                final newId = await FirebaseService.createPlaylist(name: val);
                if (newId != null && mounted) {
                  final pl = await FirebaseService.fetchPlaylist(newId);
                  if (pl != null && mounted) {
                    context.read<DesktopNavigationProvider>().goPlaylist(pl);
                  }
                }
              }
            },
            child: Text('Create', style: SpotifyFonts.bold(color: Colors.black, fontSize: 14)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<DesktopNavigationProvider>();

    return SizedBox(
      width: 280,
      child: Column(
        children: [
          // ── Top Navigation Card ────────────────────────────────────────────
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF121212),
              borderRadius: BorderRadius.circular(8),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Spotify Logo Brand
                Padding(
                  padding: const EdgeInsets.only(bottom: 16, top: 4),
                  child: Row(
                    children: [
                      Image.asset(
                        'assets/images/logo.webp',
                        width: 26,
                        height: 26,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Spotify',
                        style: SpotifyFonts.bold(
                          color: Colors.white,
                          fontSize: 18,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ],
                  ),
                ),

                // Home Link
                _NavRow(
                  icon: nav.currentType == DesktopPageType.home
                      ? Icons.home
                      : Icons.home_outlined,
                  label: 'Home',
                  isActive: nav.currentType == DesktopPageType.home,
                  onTap: () => nav.goHome(),
                ),
                const SizedBox(height: 12),

                // Search Link
                _NavRow(
                  icon: nav.currentType == DesktopPageType.search
                      ? CupertinoIcons.search
                      : CupertinoIcons.search,
                  label: 'Search',
                  isActive: nav.currentType == DesktopPageType.search,
                  onTap: () => nav.goSearch(),
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),

          // ── Bottom Library Card ────────────────────────────────────────────
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF121212),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: [
                  // Library Header
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.library_music_outlined,
                          color: SpotifyColors.lightGrey,
                          size: 24,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'Your Library',
                          style: SpotifyFonts.bold(
                            color: SpotifyColors.lightGrey,
                            fontSize: 15,
                          ),
                        ),
                        const Spacer(),
                        // Add Button
                        PopupMenuButton<String>(
                          icon: const Icon(Icons.add, color: SpotifyColors.lightGrey, size: 22),
                          color: const Color(0xFF282828),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          offset: const Offset(0, 36),
                          tooltip: 'Create playlist or ingest',
                          onSelected: (val) {
                            if (val == 'create') {
                              _showCreatePlaylistDialog(context);
                            } else if (val == 'ingest') {
                              nav.goIngestion();
                            }
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 'create',
                              child: Row(
                                children: [
                                  const Icon(Icons.playlist_add, color: Colors.white, size: 18),
                                  const SizedBox(width: 10),
                                  Text('Create a new playlist',
                                      style: SpotifyFonts.regular(color: Colors.white, fontSize: 13)),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'ingest',
                              child: Row(
                                children: [
                                  const Icon(Icons.cloud_upload_outlined, color: Colors.white, size: 18),
                                  const SizedBox(width: 10),
                                  Text('Ingest music (YouTube)',
                                      style: SpotifyFonts.regular(color: Colors.white, fontSize: 13)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Filter Chips
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    child: Row(
                      children: ['Playlists', 'Artists', 'Albums'].map((f) {
                        final active = _activeFilter == f;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: InkWell(
                            onTap: () => setState(() => _activeFilter = active ? 'All' : f),
                            borderRadius: BorderRadius.circular(500),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: active ? const Color(0xFF2A2A2A) : const Color(0xFF1E1E1E),
                                borderRadius: BorderRadius.circular(500),
                              ),
                              child: Text(
                                f,
                                style: SpotifyFonts.bold(
                                  color: active ? Colors.white : SpotifyColors.lightGrey,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),

                  // Library Search Row
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
                    child: Row(
                      children: [
                        if (!_isSearchExpanded)
                          IconButton(
                            icon: const Icon(CupertinoIcons.search, size: 18, color: SpotifyColors.lightGrey),
                            onPressed: () => setState(() => _isSearchExpanded = true),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                          )
                        else
                          Expanded(
                            child: SizedBox(
                              height: 32,
                              child: TextField(
                                controller: _searchCtrl,
                                autofocus: true,
                                style: SpotifyFonts.regular(color: Colors.white, fontSize: 12),
                                cursorColor: SpotifyColors.green,
                                decoration: InputDecoration(
                                  hintText: 'Search in Your Library',
                                  hintStyle: SpotifyFonts.regular(color: SpotifyColors.lightGrey, fontSize: 12),
                                  filled: true,
                                  fillColor: const Color(0xFF242424),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                                  suffixIcon: IconButton(
                                    icon: const Icon(Icons.close, size: 16, color: SpotifyColors.lightGrey),
                                    onPressed: () => setState(() {
                                      _searchCtrl.clear();
                                      _searchFilter = '';
                                      _isSearchExpanded = false;
                                    }),
                                  ),
                                ),
                                onChanged: (val) => setState(() => _searchFilter = val.trim().toLowerCase()),
                              ),
                            ),
                          ),
                        if (!_isSearchExpanded) const Spacer(),
                        if (!_isSearchExpanded)
                          Text(
                            'Your order',
                            style: SpotifyFonts.bold(
                              color: SpotifyColors.lightGrey,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),

                  // ── Playlists & Liked Songs Stream List ─────────────────────
                  Expanded(
                    child: LibraryList(filter: _searchFilter),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavRow extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _NavRow({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  State<_NavRow> createState() => _NavRowState();
}

class _NavRowState extends State<_NavRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            children: [
              Icon(
                widget.icon,
                color: widget.isActive
                    ? Colors.white
                    : (_hovered ? Colors.white : SpotifyColors.lightGrey),
                size: 24,
              ),
              const SizedBox(width: 16),
              Text(
                widget.label,
                style: SpotifyFonts.bold(
                  color: widget.isActive
                      ? Colors.white
                      : (_hovered ? Colors.white : SpotifyColors.lightGrey),
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
