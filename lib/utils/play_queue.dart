import 'dart:math';

import '../models/models.dart';

/// The songs in the order they will play. Songs the user queued play right after the current one,
/// before the playlist goes on, also while shuffling.
class PlayQueue {
  final Random _random;
  PlayQueue([Random? random]) : _random = random ?? Random();

  List<Song> _songs = [];
  int _index = 0;

  /// How many songs after the current one were queued by the user.
  int _queued = 0;

  /// The playlist's own order, to go back to when shuffle is turned off.
  List<Song> _unshuffled = [];
  bool _isShuffled = false;

  List<Song> get songs => List.unmodifiable(_songs);
  int get index => _index;
  int get queuedCount => _queued;
  bool get isShuffled => _isShuffled;
  bool get isEmpty => _songs.isEmpty;
  Song? get current => _songs.isEmpty ? null : _songs[_index];
  bool get hasNext => _index + 1 < _songs.length;
  bool get hasPrevious => _index > 0;

  /// Starts a playlist at [song]. Songs still waiting in the queue move to it.
  void start(Song song, List<Song> playlist) {
    final waiting = _songs.isEmpty ? <Song>[] : _songs.sublist(_index + 1, _index + 1 + _queued);
    final songs = playlist.isEmpty ? [song] : List.of(playlist);
    final found = songs.indexWhere((s) => s.id == song.id);
    if (found < 0) songs.insert(0, song);
    _songs = songs;
    _index = max(found, 0);
    if (_isShuffled) _shuffle();
    _songs.insertAll(_index + 1, waiting);
    _queued = waiting.length;
  }

  /// Moves to the song at [index], e.g. one tapped in the queue.
  void moveTo(int index) {
    if (index < 0 || index >= _songs.length) return;
    if (index > _index) {
      _queued = max(0, _queued - (index - _index));
    } else if (index < _index && _queued > 0) {
      // The queued songs still play before the playlist goes on
      final waiting = _songs.sublist(_index + 1, _index + 1 + _queued);
      _songs.removeRange(_index + 1, _index + 1 + _queued);
      _songs.insertAll(index + 1, waiting);
    }
    _index = index;
  }

  void playNext(Song song) {
    _songs.insert(min(_index + 1, _songs.length), song);
    _queued++;
  }

  void addToQueue(Song song) {
    _songs.insert(min(_index + 1 + _queued, _songs.length), song);
    _queued++;
  }

  /// The current song can't be removed.
  void removeAt(int index) {
    if (index < 0 || index >= _songs.length || index == _index) return;
    final song = _songs.removeAt(index);
    if (index > _index && index <= _index + _queued) {
      _queued--;
    } else {
      final original = _unshuffled.indexWhere((s) => s.id == song.id);
      if (original >= 0) _unshuffled.removeAt(original);
    }
    if (index < _index) _index--;
  }

  void setShuffled(bool shuffled) {
    if (_isShuffled == shuffled) return;
    _isShuffled = shuffled;
    if (_songs.isEmpty) return;
    final current = _songs[_index];
    final waiting = _songs.sublist(_index + 1, _index + 1 + _queued);
    _songs.removeRange(_index + 1, _index + 1 + _queued);
    if (shuffled) {
      _shuffle();
    } else {
      _songs = List.of(_unshuffled);
      final place = _songs.indexWhere((s) => s.id == current.id);
      // A queued song isn't in the playlist itself
      if (place < 0) _songs.insert(0, current);
      _index = max(place, 0);
    }
    _songs.insertAll(_index + 1, waiting);
  }

  /// The current song first, then the others in a random order.
  void _shuffle() {
    _unshuffled = List.of(_songs);
    final current = _songs.removeAt(_index);
    _songs = [current, ..._songs..shuffle(_random)];
    _index = 0;
  }
}
