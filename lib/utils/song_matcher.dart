import 'dart:math';

import 'package:unorm_dart/unorm_dart.dart' as unorm;

import '../models/models.dart';

/// Why two songs look like the same recording. [isSure] is false for "probably the same".
class MatchResult {
  final bool isSure;
  final String reason;
  const MatchResult(this.isSure, this.reason);
}

class LibraryMatch {
  final Song song;
  final MatchResult result;
  const LibraryMatch(this.song, this.result);
}

/// Songs that are copies of one recording. [keep] is the copy suggested to keep.
class DuplicateGroup {
  final List<Song> songs;
  final Song keep;
  final bool isSure;
  final String reason;
  const DuplicateGroup({required this.songs, required this.keep, required this.isSure, required this.reason});
}

/// Everything the matcher needs about one song, worked out once.
class _Features {
  final Song song;
  final Set<String> names;
  final Set<String> versions;
  final Set<String> artists;
  final Set<String> films;
  final double seconds;
  const _Features(this.song, this.names, this.versions, this.artists, this.films, this.seconds);
}

/// Finds copies of the same recording. A copy of the Android app's SongDuplicateMatcher.kt and the
/// server's dedup.py: keep the three in step.
///
/// Titles are reduced to the song's name (no "Official Video", "(From …)", channel names), and two songs
/// only match when their names are the same or nearly so AND the artist, length or film agrees.
/// A remix, cover, slowed or live version is a different recording and never matches the original.
class SongMatcher {
  static const _versionWords = {
    'remix', 'slowed', 'reverb', 'sped', 'speed', 'nightcore', 'live', 'acoustic', 'instrumental',
    'karaoke', 'cover', 'unplugged', 'reprise', 'lofi', 'mashup', 'male', 'female', '8d',
    'extended', 'bgm', 'dj', 'duet', 'sad', 'reprised', 'orchestral', 'piano', 'flute', 'violin', 'guitar',
  };

  // Dart's \b only knows English letters, so word edges are spelled out
  static const _start = r'(?<![\p{L}\p{N}_])';
  static const _end = r'(?![\p{L}\p{N}_])';

  static final _noise = RegExp(
    '$_start(official|lyrics?|lyrical|music|video|audio|full|song|songs|hd|hq|4k|8k|visuali[sz]er|'
    'title track|from|feat|ft|featuring|prod|with|new|latest|malayalam|tamil|telugu|hindi|'
    'kannada|english|film|movie|movies|ost|soundtrack|original|motion picture|track|single|'
    'theme|promo|teaser|out now|exclusive|premiere|scene)$_end',
    unicode: true,
  );
  static final _word = RegExp(r'[\p{L}\p{N}]+', unicode: true);
  static final _marks = RegExp(r'\p{Mn}+', unicode: true);
  static final _titleEnd = RegExp(r'\s[|｜⧸]\s?|\s?[|｜⧸]\s');
  static final _segment = RegExp(r'\s?[|｜⧸]\s?');
  static final _brackets = RegExp(r'[(\[{][^)\]}]*[)\]}]');
  static final _fromFilm = RegExp(r'[(\[]\s*from\s+([^)\]]*)[)\]]');
  static final _featTail = RegExp(r'\s(?:feat|ft)\.?\s.*$');
  static final _quotes = RegExp('["“”\'‘’]');
  static final _dash = RegExp(r'\s[-–—:]\s');
  static final _artistSplit = RegExp(
    '\\s*(?:,|${_start}and$_end|;|/| x | feat\\.? | ft\\.? |&)\\s*',
    unicode: true,
  );
  static final _untidyTitle = RegExp(r'lyric|video|official|\|');

  static String _fold(String text) =>
      unorm.nfkd(text).replaceAll(_marks, '').toLowerCase().replaceAll('&', ' and ');

  static List<String> _words(String text) => _word.allMatches(text).map((m) => m[0]!).toList();

  static Set<String> _artistNames(String artist) {
    const topic = ' - Topic';
    final name = artist.endsWith(topic) ? artist.substring(0, artist.length - topic.length) : artist;
    return _fold(name).split(_artistSplit).map((a) => _words(a).join()).where((a) => a.length > 2).toSet();
  }

  static Set<String> _versionTags(String title) => _words(_fold(title)).where(_versionWords.contains).toSet();

  /// The possible song names in a title, e.g. both sides of "Artist - Song", minus the artist side.
  static Set<String> _songNames(String title, Set<String> artists) {
    final t = _fold(title)
        .split(_titleEnd)
        .first
        .replaceAll(_brackets, ' ')
        .replaceAll(_featTail, ' ')
        .replaceAll(_quotes, '');
    final parts = t.split(_dash).where((p) => p.trim().isNotEmpty).toList();
    final result = <String>{};
    for (final candidate in [t, if (parts.length > 1) ...parts]) {
      final kept = _words(candidate.replaceAll(_noise, ' ')).where((w) => !_versionWords.contains(w)).toList();
      if (kept.isEmpty) continue;
      final joined = kept.join();
      final isArtistSide = parts.length > 1 &&
          parts.contains(candidate) &&
          artists.any((a) => joined == a || (a.length > 3 && a.contains(joined)));
      if (!isArtistSide) result.add(kept.join(' '));
    }
    return result;
  }

  /// Film or album names: "(From "Film")" and the "| Film |" parts of YouTube titles.
  static Set<String> _filmNames(String title) {
    final t = _fold(title);
    return [...t.split(_segment).skip(1), ..._fromFilm.allMatches(t).map((m) => m[1]!)]
        .map((s) => _words(s.replaceAll(_noise, ' ')).join())
        .where((s) => s.length >= 4)
        .toSet();
  }

  // Worked out once per song, as every search result is compared with the whole library
  static final _known = Expando<_Features>();

  static _Features _features(Song song) => _known[song] ??= _workOut(song);

  static _Features _workOut(Song song) {
    final artists = _artistNames(song.artist);
    return _Features(song, _songNames(song.title, artists), _versionTags(song.title), artists,
        _filmNames(song.title), song.durationMs / 1000);
  }

  static double _similarity(String a, String b) {
    if (a == b) return 1;
    final longer = max(a.length, b.length);
    if (min(a.length, b.length) < 6 || (a.length - b.length).abs() > longer * 0.2) return 0;
    return 1 - _editDistance(a, b) / longer;
  }

  static int _editDistance(String a, String b) {
    var previous = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final current = List<int>.filled(b.length + 1, 0);
      current[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final swap = previous[j - 1] + (a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1);
        current[j] = min(min(previous[j] + 1, current[j - 1] + 1), swap);
      }
      previous = current;
    }
    return previous[b.length];
  }

  /// "kanmani anbodu" and "kanmani anbodu kadhalan": one name is the start of the other.
  static bool _startsTheOther(String a, String b) {
    final (short, long) = a.length <= b.length ? (a, b) : (b, a);
    return short.contains(' ') && long.startsWith('$short ');
  }

  static bool _sameArtist(Set<String> a, Set<String> b) => a.any((x) => b.any(
      (y) => x == y || (min(x.length, y.length) > 4 && (x.contains(y) || y.contains(x)))));

  static bool _sameFilm(Set<String> a, Set<String> b) => a.any((x) => b.any(
      (y) => x == y || (min(x.length, y.length) >= 6 && (x.startsWith(y) || y.startsWith(x)))));

  static bool _sameWords(Set<String> a, Set<String> b) => a.length == b.length && a.containsAll(b);

  static MatchResult? _compare(_Features a, _Features b) {
    if (a.song.videoId.isNotEmpty && a.song.videoId == b.song.videoId) {
      return const MatchResult(true, 'Same YouTube video');
    }
    if (a.song.streamUrl.isNotEmpty && a.song.streamUrl == b.song.streamUrl) {
      return const MatchResult(true, 'Same audio file');
    }
    if (!_sameWords(a.versions, b.versions) || a.names.isEmpty || b.names.isEmpty) return null;

    var score = 0.0;
    var name = '';
    var partial = false;
    for (final x in a.names) {
      for (final y in b.names) {
        final s = _similarity(x, y);
        if (s > score) {
          score = s;
          name = x;
        }
        if (_startsTheOther(x, y)) partial = true;
      }
    }
    if (score < 0.88 && !partial) return null;

    final gap = a.seconds > 0 && b.seconds > 0 ? (a.seconds - b.seconds).abs() : null;
    final artist = _sameArtist(a.artists, b.artists);
    final film = _sameFilm(a.films, b.films);
    final exact = score == 1;
    final length = gap == null ? '' : ', ${gap.toInt()}s apart';

    if (exact && film) {
      return gap == null || gap <= 20
          ? MatchResult(true, 'Same name "$name" from the same film')
          : MatchResult(false, 'Same name "$name" from the same film, but different lengths$length');
    }
    if (gap != null && gap > 20) return null;
    if (exact && artist && (gap == null || gap <= 8)) {
      return MatchResult(true, 'Same name "$name" by the same artist');
    }
    if (exact && gap != null && gap <= 2) return MatchResult(true, 'Same name "$name" and same length');
    if (score >= 0.88 && artist && (gap == null || gap <= 15)) {
      return MatchResult(false, 'Similar name by the same artist$length');
    }
    if (score >= 0.88 && film) return MatchResult(false, 'Similar name from the same film$length');
    if (partial && (artist || film) && (gap == null || gap <= 8)) {
      return MatchResult(false, 'One name is part of the other, same ${artist ? 'artist' : 'film'}');
    }
    if (exact && gap != null && gap <= 6) return MatchResult(false, 'Same name "$name", similar length$length');
    return null;
  }

  /// Compares two songs on their own. Null when they are different recordings.
  static MatchResult? compare(Song a, Song b) => _compare(_features(a), _features(b));

  /// Groups the library's copies of the same recording, surest groups first.
  /// Slow for big libraries: run it with `compute`.
  static List<DuplicateGroup> findDuplicates(List<Song> songs) {
    if (songs.length < 2) return [];
    final all = songs.map(_features).toList();
    final parent = List<int>.generate(all.length, (i) => i);
    int root(int i) {
      while (parent[i] != i) {
        parent[i] = parent[parent[i]];
        i = parent[i];
      }
      return i;
    }

    final links = <int, List<MatchResult>>{};
    for (var i = 0; i < all.length; i++) {
      for (var j = i + 1; j < all.length; j++) {
        final match = _compare(all[i], all[j]);
        if (match == null) continue;
        parent[root(i)] = root(j);
        (links[i] ??= []).add(match);
      }
    }
    final groups = <int, List<int>>{};
    for (var i = 0; i < all.length; i++) {
      (groups[root(i)] ??= []).add(i);
    }
    final result = <DuplicateGroup>[];
    for (final members in groups.values.where((m) => m.length > 1)) {
      final matches = members.expand((i) => links[i] ?? const <MatchResult>[]).toList();
      final copies = members.map((i) => all[i].song).toList()
        ..sort((a, b) => _keepScore(b).compareTo(_keepScore(a)));
      result.add(DuplicateGroup(
        songs: copies,
        keep: copies.first,
        isSure: matches.every((m) => m.isSure),
        reason: matches.firstWhere((m) => !m.isSure, orElse: () => matches.first).reason,
      ));
    }
    result.sort((a, b) {
      if (a.isSure != b.isSure) return a.isSure ? -1 : 1;
      return a.keep.title.toLowerCase().compareTo(b.keep.title.toLowerCase());
    });
    return result;
  }

  /// Prefers the copy with a clean title, a known length and a cover, then the oldest.
  static double _keepScore(Song song) {
    var score = 0.0;
    if (song.durationMs > 0) score += 3;
    if (!_untidyTitle.hasMatch(_fold(song.title))) score += 2;
    if (song.imageUrl.isNotEmpty) score += 1;
    if (song.streamUrl.isNotEmpty) score += 4;
    // A song without a date counts as the newest
    final added = song.createdAt?.millisecondsSinceEpoch ?? 4000000000000;
    return score - added / 1e13;
  }

  /// Library songs that are the same recording as a YouTube result, surest first.
  static List<LibraryMatch> findMatches({
    required String title,
    required List<Song> library,
    String artist = '',
    int durationMs = 0,
    String videoId = '',
  }) {
    if (title.trim().isEmpty) return [];
    final target = _features(Song(
        id: '', title: title, artist: artist, streamUrl: '', durationMs: durationMs, videoId: videoId));
    final sure = <LibraryMatch>[];
    final maybe = <LibraryMatch>[];
    for (final song in library) {
      final result = _compare(target, _features(song));
      if (result != null) (result.isSure ? sure : maybe).add(LibraryMatch(song, result));
    }
    return [...sure, ...maybe];
  }

  /// Library songs a typed search is clearly about: every word of the song's name is in the search, and
  /// any other words are its artist's. "channa mereya arijit" finds Channa Mereya; "love" finds nothing.
  static List<LibraryMatch> findMatchesForQuery(String query, List<Song> library) {
    final queryWords = _words(_fold(query).replaceAll(_noise, ' ')).toSet();
    if (queryWords.isEmpty) return [];
    final result = <LibraryMatch>[];
    for (final song in library) {
      final artistWords = _words(_fold(song.artist)).toSet();
      final f = _features(song);
      Set<String>? name;
      for (final words in f.names.map((n) => n.split(' ').toSet())) {
        if (queryWords.containsAll(words) && words.length > (name?.length ?? 0)) name = words;
      }
      if (name == null || !queryWords.containsAll(f.versions)) continue;
      final rest = queryWords.difference(name);
      if (rest.every((w) => artistWords.contains(w) || f.versions.contains(w))) {
        result.add(LibraryMatch(
            song, MatchResult(rest.isNotEmpty || f.names.length == 1, '"${song.title}" by ${song.artist}')));
      }
    }
    return result;
  }
}
