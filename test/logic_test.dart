import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spotify_clone/models/models.dart';
import 'package:spotify_clone/providers/desktop_navigation_provider.dart';
import 'package:spotify_clone/services/equalizer_settings.dart';
import 'package:spotify_clone/services/library_lock.dart';
import 'package:spotify_clone/services/lyrics_service.dart';
import 'package:spotify_clone/services/waiting_list_service.dart';
import 'package:spotify_clone/utils/play_queue.dart';
import 'package:spotify_clone/utils/playlist_order.dart';

Song s(String id) => Song(id: id, title: id, artist: '', streamUrl: '');
String ids(PlayQueue q) => q.songs.map((s) => s.id).join();

void main() {
  group('queue', () {
    final list = 'abcde'.split('').map(s).toList();

    test('queued songs play in order before the playlist goes on', () {
      final q = PlayQueue()..start(list[1], list);
      q.addToQueue(s('x'));
      q.addToQueue(s('y'));
      q.playNext(s('z'));
      expect(ids(q), 'abzxycde');
      expect(q.queuedCount, 3);
      q.moveTo(q.index + 1);
      expect((q.current!.id, q.queuedCount), ('z', 2));
      q.start(list[0], [list[0], list[4]]);
      expect(ids(q), 'axye');
    });

    test('shuffle keeps every song once and turns off again', () {
      final q = PlayQueue()..start(list[2], list);
      q.addToQueue(s('x'));
      q.setShuffled(true);
      expect(ids(q).substring(0, 2), 'cx');
      expect(q.songs.map((s) => s.id).toSet().length, 6);
      q.setShuffled(false);
      expect((ids(q), q.index), ('abcxde', 2));
    });

    test('removing songs keeps the current one', () {
      final q = PlayQueue()..start(list[2], list);
      q.addToQueue(s('x'));
      q.removeAt(2);
      expect(ids(q), 'abcxde');
      q.removeAt(3);
      expect((ids(q), q.queuedCount), ('abcde', 0));
      q.removeAt(0);
      expect((ids(q), q.current!.id), ('bcde', 'c'));
      q.moveTo(0);
      expect(q.current!.id, 'b');
    });

    test('going back keeps the queued songs next', () {
      final q = PlayQueue()..start(list[2], list);
      q.addToQueue(s('x'));
      q.moveTo(1);
      expect((ids(q), q.queuedCount), ('abxcde', 1));
    });

    test('turning shuffle off while a queued song plays', () {
      final q = PlayQueue()..start(list[0], list);
      q.setShuffled(true);
      q.addToQueue(s('x'));
      q.moveTo(1);
      q.setShuffled(false);
      expect((q.current!.id, ids(q)), ('x', 'xabcde'));
    });
  });

  test('the library order can hold Liked Songs and Downloads', () {
    Playlist p(String id) => Playlist(id: id, name: id);
    final builtIn = [p(likedSongsId), p(downloadsId)];
    String order(List<String> saved) => sortPlaylists(builtIn, [p('b'), p('a')], saved).map((p) => p.id).join(' ');
    expect(order([]), 'liked_songs downloads a b');
    expect(order(['b', 'a']), 'liked_songs downloads b a');
    expect(order(['b', 'liked_songs', 'a', 'downloads']), 'b liked_songs a downloads');
  });

  test('back and forward never lead to All Songs', () {
    Playlist p(String id) => Playlist(id: id, name: id);
    final nav = DesktopNavigationProvider()
      ..goPlaylist(p('a'))
      ..goPlaylist(p(allSongsId))
      ..goPlaylist(p('b'))
      ..goBack();
    expect(nav.current.playlist!.id, 'a');
    nav.goForward();
    expect(nav.current.playlist!.id, 'b');
    nav.goPlaylist(p(allSongsId));
    nav.goBack();
    expect(nav.current.playlist!.id, 'b');
    expect(nav.canGoForward, isFalse);
    nav.forgetPlaylist('b');
    expect(nav.current.playlist!.id, 'a');
  });

  test('the password hash is standard PBKDF2, and only the right password opens', () async {
    final hash = LibraryLock.hashPassword(('pässword', Uint8List.fromList(List.generate(16, (i) => i))));
    expect(hash.map((b) => b.toRadixString(16).padLeft(2, '0')).join(), 'da614264fca6b52ea184d029d0dbdf46f6cdf63b4b0bd221bd8fed0917314787');
    SharedPreferences.setMockInitialValues({});
    TestWidgetsFlutterBinding.ensureInitialized();
    await LibraryLock.setPassword('open sesame');
    expect(await LibraryLock.isCorrect('open sesame'), isTrue);
    expect(await LibraryLock.isCorrect('Open sesame'), isFalse);
  });

  test('reads lyrics with times', () {
    final lyrics = LyricsService.parse('[00:10.50]Second\n[00:01.00][00:20.00]Chorus\n[ar:Someone]', '');
    expect(lyrics!.isSynced, isTrue);
    expect(lyrics.lines.map((l) => l.timeMs), [1000, 10500, 20000]);
    expect(LyricsService.parse('', 'a\nb')!.isSynced, isFalse);
    expect(LyricsService.parse('', ' '), isNull);
    expect(LyricsService.cleanTitle('Kesariya (Official Video) | Brahmastra'), 'Kesariya');
  });

  test('YouTube links', () {
    expect(WaitingListService.videoIdIn('https://youtu.be/dQw4w9WgXcQ?si=x'), 'dQw4w9WgXcQ');
    expect(WaitingListService.videoIdIn('https://www.youtube.com/watch?list=a&v=dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
    expect(WaitingListService.videoIdIn('https://www.youtube.com/@channel'), isNull);
    expect(WaitingListService.isYouTubeLink('Believer'), isFalse);
  });

  test('the equalizer filter', () {
    expect(const EqSettings(gains: [6, 0, 0, 0, 0]).filter, '');
    expect(const EqSettings(enabled: true).filter, '');
    const bass = EqSettings(enabled: true, gains: [6, 0, 0, 0, 0]);
    expect(bass.filter, 'format=floatp,lavfi=[equalizer=f=60:t=o:w=2:g=6.0]');
    expect(bass.headroomDb, 7);
    expect(bass.copyWith(bassBoost: 100).headroomDb, 16);
    expect(bass.copyWith(enabled: false).headroomDb, 0);
    expect(const EqSettings(enabled: true, gains: [-3, 0, 0, 0, 0]).headroomDb, 0);
  });

  test('Wrapped totals', () {
    Song song(String id, String artist) =>
        Song(id: id, title: id, artist: artist, streamUrl: '', imageUrl: 'i$id', durationMs: 180000);
    final stats = WrappedStats.from([(song: song('1', 'A'), count: 2), (song: song('2', 'B'), count: 5), (song: song('3', 'A'), count: 4)]);
    expect((stats.totalPlays, stats.minutes, stats.songCount), (11, 33, 3));
    expect(stats.topArtists.first, (artist: 'A', count: 6));
    expect((stats.topSongs.first.song.id, stats.topArtistImageUrl), ('2', 'i3'));
  });
}
