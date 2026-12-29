import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// A song saved to be added when the song server is next on.
class WaitingSong {
  // The same words are used by the server's waiting_list.py
  static const waiting = 'waiting';
  static const adding = 'adding';
  static const added = 'added';
  static const duplicate = 'duplicate';
  static const failed = 'failed';

  final String id;
  final String title;
  final String artist;

  /// Empty for a song saved by name: the server then uses the first YouTube result.
  final String videoId;
  final String thumbnailUrl;
  final String playlistId;
  final String playlistName;
  final String status;
  final String message;

  const WaitingSong({
    this.id = '',
    this.title = '',
    this.artist = '',
    this.videoId = '',
    this.thumbnailUrl = '',
    this.playlistId = '',
    this.playlistName = '',
    this.status = waiting,
    this.message = '',
  });

  bool get isFinished => status == added || status == duplicate;
}

class WaitingSongs {
  final List<WaitingSong> songs;

  /// True when the database rules don't let this account use the list.
  final bool isBlocked;
  const WaitingSongs({this.songs = const [], this.isBlocked = false});
}

/// The songs waiting for the server, kept in Firestore under the user's account.
/// The Android app shows the same list.
class WaitingListService {
  static CollectionReference<Map<String, dynamic>>? _requests() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    return FirebaseFirestore.instance.collection('users').doc(uid).collection('songRequests');
  }

  /// The user's list, newest first.
  static Stream<WaitingSongs> stream() {
    final requests = _requests();
    if (requests == null) return Stream.value(const WaitingSongs());
    return requests.snapshots().map((snapshot) {
      int created(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
        final value = doc.data()['createdAt'];
        return value is num ? value.toInt() : 0;
      }

      final docs = snapshot.docs.toList()..sort((a, b) => created(b).compareTo(created(a)));
      return WaitingSongs(
        songs: docs.map((doc) {
          String text(String field) {
            final value = doc.data()[field];
            return value is String ? value : '';
          }

          return WaitingSong(
            id: doc.id,
            title: text('title'),
            artist: text('artist'),
            videoId: text('videoId'),
            thumbnailUrl: text('thumbnailUrl'),
            playlistId: text('playlistId'),
            playlistName: text('playlistName'),
            status: text('status'),
            message: text('message'),
          );
        }).toList(),
      );
    }).transform(StreamTransformer.fromHandlers(
      handleError: (error, stack, sink) {
        debugPrint('[WaitingList] Could not read the list: $error');
        sink.add(WaitingSongs(isBlocked: error is FirebaseException && error.code == 'permission-denied'));
      },
    ));
  }

  /// Returns false when the PC is offline: the song is then sent later.
  /// Throws when the database refuses it.
  static Future<bool> save(WaitingSong song) async {
    final requests = _requests();
    if (requests == null) throw StateError('Log in first');
    // One video is only listed once per playlist
    final doc = song.videoId.isEmpty ? requests.doc() : requests.doc('${song.videoId}_${song.playlistId}');
    final saving = doc.set({
      'title': song.title,
      'artist': song.artist,
      'videoId': song.videoId,
      'thumbnailUrl': song.thumbnailUrl,
      'playlistId': song.playlistId,
      'playlistName': song.playlistName,
      'status': WaitingSong.waiting,
      'message': '',
      'attempts': 0,
      'createdAt': DateTime.now().millisecondsSinceEpoch,
    }).then((_) => true);
    // Offline, Firestore only answers once the internet is back
    return Future.any([saving, Future.delayed(const Duration(seconds: 4), () => false)]);
  }

  static Future<void> retry(WaitingSong song) async =>
      _requests()?.doc(song.id).update({'status': WaitingSong.waiting, 'message': '', 'attempts': 0});

  static Future<void> remove(List<WaitingSong> songs) async {
    final requests = _requests();
    if (requests == null) return;
    await Future.wait(songs.map((song) => requests.doc(song.id).delete()));
  }

  static final _youtubeLink =
      RegExp(r'(?:https?://)?(?:[\w-]+\.)?(?:youtube\.com|youtu\.be)/\S*', caseSensitive: false);
  static final _videoId =
      RegExp(r'(?:youtu\.be/|[?&]v=|/shorts/|/live/|/embed/)([A-Za-z0-9_-]{11})(?![A-Za-z0-9_-])');

  static bool isYouTubeLink(String text) => _youtubeLink.hasMatch(text);

  /// The video in a YouTube link, or null for other text and links to channels or playlists.
  static String? videoIdIn(String text) {
    final link = _youtubeLink.firstMatch(text)?[0];
    return link == null ? null : _videoId.firstMatch(link)?[1];
  }

  static String thumbnail(String videoId) => 'https://i.ytimg.com/vi/$videoId/mqdefault.jpg';

  /// Title and channel of a video, from YouTube itself. Null when offline or not shown to others.
  static Future<({String title, String artist})?> videoDetails(String videoId) async {
    try {
      // Goes to YouTube, so it must not carry the server key
      final response = await http.get(Uri.https('www.youtube.com', '/oembed',
          {'url': 'https://www.youtube.com/watch?v=$videoId', 'format': 'json'})).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return null;
      final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final channel = json['author_name'] as String? ?? '';
      return (
        title: json['title'] as String,
        artist: channel.endsWith(' - Topic') ? channel.substring(0, channel.length - 8) : channel,
      );
    } catch (e) {
      debugPrint('[WaitingList] No video details: $e');
      return null;
    }
  }
}
