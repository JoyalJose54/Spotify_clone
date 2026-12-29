import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';
import '../../providers/desktop_navigation_provider.dart';
import '../../theme/app_theme.dart';

class DesktopTopBar extends StatefulWidget {
  const DesktopTopBar({super.key});

  @override
  State<DesktopTopBar> createState() => _DesktopTopBarState();
}

class _DesktopTopBarState extends State<DesktopTopBar> {
  late final TextEditingController _searchCtrl;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    final nav = context.read<DesktopNavigationProvider>();
    _searchCtrl = TextEditingController(text: nav.searchQuery);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<DesktopNavigationProvider>();
    final auth = context.watch<AuthProvider>();

    // Keep text controller in sync if navigation changed query externally
    if (_searchCtrl.text != nav.searchQuery && !_focusNode.hasFocus) {
      _searchCtrl.text = nav.searchQuery;
    }

    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      color: Colors.transparent,
      child: Row(
        children: [
          // ── Back / Forward History ─────────────────────────────────────────
          _HistoryButton(
            icon: Icons.chevron_left_rounded,
            tooltip: 'Go back',
            enabled: nav.canGoBack,
            onTap: () => nav.goBack(),
          ),
          const SizedBox(width: 8),
          _HistoryButton(
            icon: Icons.chevron_right_rounded,
            tooltip: 'Go forward',
            enabled: nav.canGoForward,
            onTap: () => nav.goForward(),
          ),
          const SizedBox(width: 24),

          // ── Search Bar Pill ────────────────────────────────────────────────
          Container(
            width: 360,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFF242424),
              borderRadius: BorderRadius.circular(500),
              border: Border.all(
                color: _focusNode.hasFocus ? Colors.white : Colors.transparent,
                width: 1.5,
              ),
            ),
            child: Row(
              children: [
                const SizedBox(width: 14),
                Icon(
                  CupertinoIcons.search,
                  color: _focusNode.hasFocus ? Colors.white : SpotifyColors.lightGrey,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    focusNode: _focusNode,
                    style: SpotifyFonts.regular(color: Colors.white, fontSize: 14),
                    cursorColor: SpotifyColors.green,
                    decoration: InputDecoration(
                      hintText: 'What do you want to play?',
                      hintStyle: SpotifyFonts.regular(
                        color: SpotifyColors.lightGrey,
                        fontSize: 14,
                      ),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                    onChanged: (val) {
                      nav.setSearchQuery(val);
                      setState(() {});
                    },
                    onSubmitted: (val) {
                      nav.setSearchQuery(val);
                    },
                  ),
                ),
                if (_searchCtrl.text.isNotEmpty)
                  GestureDetector(
                    onTap: () {
                      _searchCtrl.clear();
                      nav.setSearchQuery('');
                      setState(() {});
                    },
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Icon(Icons.close, color: SpotifyColors.lightGrey, size: 18),
                    ),
                  )
                else
                  const SizedBox(width: 12),
              ],
            ),
          ),

          const Spacer(),

          // ── Ingest / Add Music Action ──────────────────────────────────────
          InkWell(
            onTap: () => nav.goIngestion(),
            borderRadius: BorderRadius.circular(500),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: nav.currentType == DesktopPageType.ingestion
                    ? SpotifyColors.green
                    : const Color(0xFF242424),
                borderRadius: BorderRadius.circular(500),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.add_circle_outline_rounded,
                    color: nav.currentType == DesktopPageType.ingestion
                        ? Colors.black
                        : Colors.white,
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Add Music',
                    style: SpotifyFonts.bold(
                      color: nav.currentType == DesktopPageType.ingestion
                          ? Colors.black
                          : Colors.white,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(width: 14),

          // ── User Profile Pill with Dropdown ────────────────────────────────
          PopupMenuButton<String>(
            color: const Color(0xFF282828),
            elevation: 8,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            offset: const Offset(0, 48),
            tooltip: 'Account',
            onSelected: (val) {
              if (val == 'ingest') {
                nav.goIngestion();
              } else if (val == 'library') {
                nav.goLibrary();
              } else if (val == 'logout') {
                auth.logout();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                enabled: false,
                child: Text(
                  auth.userName.isNotEmpty ? auth.userName : 'Spotify User',
                  style: SpotifyFonts.bold(color: Colors.white, fontSize: 14),
                ),
              ),
              const PopupMenuDivider(height: 1),
              PopupMenuItem(
                value: 'library',
                child: Row(
                  children: [
                    const Icon(Icons.library_music_outlined, color: Colors.white, size: 18),
                    const SizedBox(width: 10),
                    Text('Your Library', style: SpotifyFonts.regular(color: Colors.white, fontSize: 13)),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'ingest',
                child: Row(
                  children: [
                    const Icon(Icons.cloud_upload_outlined, color: Colors.white, size: 18),
                    const SizedBox(width: 10),
                    Text('Ingest Songs (YouTube)', style: SpotifyFonts.regular(color: Colors.white, fontSize: 13)),
                  ],
                ),
              ),
              const PopupMenuDivider(height: 1),
              PopupMenuItem(
                value: 'logout',
                child: Row(
                  children: [
                    const Icon(Icons.logout, color: Color(0xFFE22134), size: 18),
                    const SizedBox(width: 10),
                    Text('Log out', style: SpotifyFonts.regular(color: const Color(0xFFE22134), fontSize: 13)),
                  ],
                ),
              ),
            ],
            child: Container(
              height: 38,
              padding: const EdgeInsets.only(left: 4, right: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF0F0F0F),
                borderRadius: BorderRadius.circular(500),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: const Color(0xFF535353),
                    child: Text(
                      auth.userName.isNotEmpty
                          ? auth.userName[0].toUpperCase()
                          : 'U',
                      style: SpotifyFonts.bold(color: Colors.white, fontSize: 13),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 120),
                    child: Text(
                      auth.userName.isNotEmpty ? auth.userName : 'User',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SpotifyFonts.bold(color: Colors.white, fontSize: 13),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.arrow_drop_down, color: Colors.white, size: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;

  const _HistoryButton({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  @override
  State<_HistoryButton> createState() => _HistoryButtonState();
}

class _HistoryButtonState extends State<_HistoryButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.enabled ? widget.onTap : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.enabled
                  ? (_hovered ? const Color(0xFF282828) : const Color(0xFF0A0A0A))
                  : const Color(0xFF0A0A0A).withValues(alpha: 0.5),
            ),
            child: Icon(
              widget.icon,
              size: 22,
              color: widget.enabled
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.25),
            ),
          ),
        ),
      ),
    );
  }
}

