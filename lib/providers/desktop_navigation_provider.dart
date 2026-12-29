import 'package:flutter/material.dart';
import '../models/models.dart';
import '../utils/playlist_order.dart';

enum DesktopPageType {
  home,
  search,
  library,
  playlist,
  album,
  ingestion,
}

enum DesktopRightPanelMode {
  none,
  nowPlaying,
  lyrics,
  queue,
}

class DesktopNavItem {
  final DesktopPageType type;
  final Playlist? playlist;
  final String? albumId;
  final String? albumTitle;
  final String? albumArtist;
  final String? albumImage;
  final int? albumYear;
  final String? searchQuery;

  const DesktopNavItem({
    required this.type,
    this.playlist,
    this.albumId,
    this.albumTitle,
    this.albumArtist,
    this.albumImage,
    this.albumYear,
    this.searchQuery,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DesktopNavItem &&
        other.type == type &&
        other.playlist?.id == playlist?.id &&
        other.albumId == albumId &&
        other.searchQuery == searchQuery;
  }

  @override
  int get hashCode => Object.hash(type, playlist?.id, albumId, searchQuery);
}

class DesktopNavigationProvider extends ChangeNotifier {
  final List<DesktopNavItem> _history = [
    const DesktopNavItem(type: DesktopPageType.home)
  ];
  int _historyIndex = 0;

  DesktopRightPanelMode _rightPanelMode = DesktopRightPanelMode.none;
  String _searchQuery = '';

  // ── Getters ────────────────────────────────────────────────────────────────
  DesktopNavItem get current => _history[_historyIndex];
  DesktopPageType get currentType => current.type;
  bool get canGoBack => _historyIndex > 0;
  bool get canGoForward => _historyIndex < _history.length - 1;
  DesktopRightPanelMode get rightPanelMode => _rightPanelMode;
  String get searchQuery => _searchQuery;

  // ── Navigation ─────────────────────────────────────────────────────────────
  void navigateTo(DesktopNavItem item) {
    if (current == item) return;
    _lockAllSongs();
    if (_historyIndex < _history.length - 1) {
      _history.removeRange(_historyIndex + 1, _history.length);
    }
    _history.add(item);
    _historyIndex = _history.length - 1;
    notifyListeners();
  }

  /// All Songs needs its password each time, so the back and forward buttons must not lead to it.
  bool _lockAllSongs() {
    if (current.playlist?.id != allSongsId) return false;
    _history.removeAt(_historyIndex);
    _historyIndex--;
    return true;
  }

  /// Leaves a deleted playlist, and takes it out of the back and forward buttons.
  void forgetPlaylist(String id) {
    for (var i = _history.length - 1; i >= 0; i--) {
      if (_history[i].playlist?.id != id) continue;
      _history.removeAt(i);
      if (i <= _historyIndex) _historyIndex--;
    }
    notifyListeners();
  }

  void goBack() {
    if (canGoBack) {
      if (!_lockAllSongs()) _historyIndex--;
      notifyListeners();
    }
  }

  void goForward() {
    if (canGoForward) {
      _lockAllSongs();
      _historyIndex++;
      notifyListeners();
    }
  }

  void goHome() {
    navigateTo(const DesktopNavItem(type: DesktopPageType.home));
  }

  void goSearch({String? query}) {
    if (query != null) _searchQuery = query;
    navigateTo(DesktopNavItem(
      type: DesktopPageType.search,
      searchQuery: _searchQuery,
    ));
  }

  void goLibrary() {
    navigateTo(const DesktopNavItem(type: DesktopPageType.library));
  }

  void goPlaylist(Playlist playlist) {
    navigateTo(DesktopNavItem(
      type: DesktopPageType.playlist,
      playlist: playlist,
    ));
  }

  void goAlbum({
    required String id,
    required String title,
    String artist = '',
    String image = '',
    int year = 0,
  }) {
    navigateTo(DesktopNavItem(
      type: DesktopPageType.album,
      albumId: id,
      albumTitle: title,
      albumArtist: artist,
      albumImage: image,
      albumYear: year,
    ));
  }

  void goIngestion() {
    navigateTo(const DesktopNavItem(type: DesktopPageType.ingestion));
  }

  // ── Search Query ───────────────────────────────────────────────────────────
  void setSearchQuery(String q) {
    _searchQuery = q;
    if (current.type != DesktopPageType.search) {
      navigateTo(DesktopNavItem(
        type: DesktopPageType.search,
        searchQuery: q,
      ));
    } else {
      notifyListeners();
    }
  }

  // ── Right Panel ────────────────────────────────────────────────────────────
  void toggleRightPanel(DesktopRightPanelMode mode) {
    if (_rightPanelMode == mode) {
      _rightPanelMode = DesktopRightPanelMode.none;
    } else {
      _rightPanelMode = mode;
    }
    notifyListeners();
  }

  void closeRightPanel() {
    if (_rightPanelMode != DesktopRightPanelMode.none) {
      _rightPanelMode = DesktopRightPanelMode.none;
      notifyListeners();
    }
  }
}

