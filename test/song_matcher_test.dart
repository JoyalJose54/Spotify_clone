import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:spotify_clone/models/models.dart';
import 'package:spotify_clone/utils/song_matcher.dart';

Song song(String title, String artist, {int ms = 0, String video = '', String id = ''}) =>
    Song(id: id, title: title, artist: artist, streamUrl: '', durationMs: ms, videoId: video);

void main() {
  test('gives the same answers as the server for every pair', () {
    final data = jsonDecode(File('test/data/matcher_cases.json').readAsStringSync()) as Map<String, dynamic>;
    final songs = [
      for (final s in data['songs'] as List) song(s['title'], s['artist'], ms: s['ms'], video: s['video']),
    ];
    final expected = {for (final m in data['matches'] as List) '${m[0]}-${m[1]}': m[2] == 1};
    final wrong = <String>[];
    for (var i = 0; i < songs.length; i++) {
      for (var j = i + 1; j < songs.length; j++) {
        final result = SongMatcher.compare(songs[i], songs[j])?.isSure;
        if (result != expected['$i-$j']) {
          wrong.add('"${songs[i].title}" / "${songs[j].title}": app $result, server ${expected['$i-$j']}');
        }
      }
    }
    expect(wrong, isEmpty);
  });

  test('different songs that share a word are not duplicates', () {
    expect(SongMatcher.compare(song('Beautiful', 'Bazzi'), song('Beautiful People', 'Ed Sheeran')), isNull);
    expect(SongMatcher.compare(song('Believer', 'Imagine Dragons'), song('Believer (Remix)', 'Imagine Dragons')), isNull);
  });

  test('groups copies and keeps the clean one', () {
    final groups = SongMatcher.findDuplicates([
      song('Kesariya | Brahmastra | Lyrical Video', 'Arijit Singh', ms: 268000, id: 'a'),
      song('Kesariya', 'Arijit Singh', ms: 268000, id: 'b'),
      song('Perfect', 'Ed Sheeran', ms: 263000, id: 'c'),
    ]);
    expect(groups.length, 1);
    expect(groups.single.keep.id, 'b');
    expect(groups.single.isSure, isTrue);
  });

  test('finds what a typed search is about', () {
    final library = [song('Channa Mereya', 'Arijit Singh'), song('Love Story', 'Taylor Swift')];
    expect(SongMatcher.findMatchesForQuery('channa mereya arijit', library).single.song.title, 'Channa Mereya');
    expect(SongMatcher.findMatchesForQuery('love', library), isEmpty);
  });

  test('is quick enough for a big library', () {
    final songs = [for (var i = 0; i < 1500; i++) song('Song number $i name', 'Artist $i', ms: 100000 + i * 100, id: '$i')];
    final watch = Stopwatch()..start();
    SongMatcher.findDuplicates(songs);
    expect(watch.elapsed, lessThan(const Duration(seconds: 20)));
  });
}
