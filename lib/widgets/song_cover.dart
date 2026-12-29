import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/downloads_service.dart';
import '../theme/app_theme.dart';

/// A song's cover. Downloaded songs show the copy on the PC, so it also works without internet.
class SongCover extends StatelessWidget {
  final Song song;
  final double size;
  final double radius;
  const SongCover({super.key, required this.song, required this.size, this.radius = 4});

  /// Small lists load a small version of the cover from Cloudinary.
  static String _smaller(String url, double size) {
    const upload = '/image/upload/';
    if (size > 80 || !url.contains('res.cloudinary.com') || !url.contains(upload)) return url;
    return url.replaceFirst(upload, '${upload}c_fill,w_160,h_160,q_auto/');
  }

  @override
  Widget build(BuildContext context) {
    final empty = Container(
      width: size,
      height: size,
      color: SpotifyColors.surface,
      child: Icon(Icons.music_note, color: SpotifyColors.lightGrey, size: size * 0.45),
    );
    final file = DownloadsService.instance.coverFor(song.id);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: file != null
          ? Image.file(file,
              width: size,
              height: size,
              fit: BoxFit.cover,
              cacheWidth: size <= 80 ? 160 : null,
              errorBuilder: (_, __, ___) => empty)
          : song.imageUrl.isEmpty
              ? empty
              : CachedNetworkImage(
                  imageUrl: _smaller(song.imageUrl, size),
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => empty,
                  errorWidget: (_, __, ___) => empty),
    );
  }
}
