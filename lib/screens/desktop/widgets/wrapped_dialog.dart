import 'dart:io';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../../models/models.dart';
import '../../../providers/app_provider.dart';
import '../../../services/firebase_service.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/song_cover.dart';
import 'song_actions.dart';

Future<void> showWrapped(BuildContext context) {
  final name = context.read<AuthProvider>().userName;
  return showDialog(
    context: context,
    barrierColor: Colors.black87,
    builder: (_) => _WrappedDialog(userName: name),
  );
}

String _number(int value) =>
    value.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

/// Story-style summary of the user's plays. Click the sides or use the arrow keys to move, hold to pause.
class _WrappedDialog extends StatefulWidget {
  final String userName;
  const _WrappedDialog({required this.userName});

  @override
  State<_WrappedDialog> createState() => _WrappedDialogState();
}

class _WrappedDialogState extends State<_WrappedDialog> with SingleTickerProviderStateMixin {
  static const _colors = [
    [Color(0xFFE91E63), Color(0xFF7C4DFF)],
    [Color(0xFF1DB954), Color(0xFF00695C)],
    [Color(0xFFFF7043), Color(0xFFAD1457)],
    [Color(0xFF5E35B1), Color(0xFF0277BD)],
    [Color(0xFF212121), Color(0xFF121212)],
  ];

  late final _timer = AnimationController(vsync: this, duration: const Duration(seconds: 6))
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) _move(1);
    });
  final _summaryKey = GlobalKey();
  WrappedStats? _stats;
  bool _hasFailed = false;
  int _slide = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _hasFailed = false);
    try {
      final stats = await FirebaseService.fetchWrappedStats();
      if (!mounted) return;
      setState(() => _stats = stats);
      if (stats.totalPlays > 0) _timer.forward();
    } catch (e) {
      debugPrint('[Wrapped] $e');
      if (mounted) setState(() => _hasFailed = true);
    }
  }

  void _move(int by) {
    final next = _slide + by;
    if (next >= _colors.length) return;
    setState(() => _slide = next < 0 ? 0 : next);
    _timer.forward(from: 0);
  }

  Future<void> _savePicture() async {
    try {
      final boundary = _summaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final folder = await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
      final file = File('${folder.path}${Platform.pathSeparator}My Wrapped.png');
      await file.writeAsBytes(bytes!.buffer.asUint8List());
      if (mounted) SpotifyToast.show(context, 'Saved as "My Wrapped.png" in Downloads', icon: Icons.image_outlined);
    } catch (e) {
      debugPrint('[Wrapped] $e');
      if (mounted) showError(context, "Couldn't save the picture");
    }
  }

  @override
  Widget build(BuildContext context) {
    final stats = _stats;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _move(1),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _move(-1),
      },
      child: Focus(
        autofocus: true,
        child: Dialog(
          backgroundColor: Colors.transparent,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: SizedBox(
            width: 420,
            height: 700,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 400),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                    colors: _colors[_slide], begin: Alignment.topLeft, end: Alignment.bottomRight),
              ),
              child: Stack(
                children: [
                  if (_hasFailed)
                    _message("Couldn't load your Wrapped", 'Check your internet connection and try again.',
                        'Try again', _load)
                  else if (stats == null)
                    const Center(child: CircularProgressIndicator(color: Colors.white))
                  else if (stats.totalPlays == 0)
                    _message('Your story starts here', 'Play some songs, then come back to see your Wrapped.',
                        'Got it', () => Navigator.pop(context))
                  else
                    ..._story(stats),
                  Positioned(
                    top: 22,
                    right: 8,
                    child: IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _story(WrappedStats stats) => [
        Positioned.fill(
          child: LayoutBuilder(
            builder: (_, size) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (_) => _timer.stop(),
              onTapCancel: () => _timer.forward(),
              onTapUp: (d) => _move(d.localPosition.dx < size.maxWidth / 3 ? -1 : 1),
              onLongPressStart: (_) => _timer.stop(),
              onLongPressEnd: (_) => _timer.forward(),
            ),
          ),
        ),
        // Clicks go through the text to the areas behind it, except on the last slide's button
        Positioned.fill(
          child: IgnorePointer(
            ignoring: _slide != _colors.length - 1,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 64, 32, 32),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                child: KeyedSubtree(key: ValueKey(_slide), child: _slideContent(stats)),
              ),
            ),
          ),
        ),
        Positioned(
          top: 12,
          left: 12,
          right: 12,
          child: AnimatedBuilder(
            animation: _timer,
            builder: (_, __) => Row(
              children: [
                for (var i = 0; i < _colors.length; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: LinearProgressIndicator(
                        minHeight: 3,
                        value: i < _slide ? 1 : (i == _slide ? _timer.value : 0),
                        color: Colors.white,
                        backgroundColor: Colors.white30,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ];

  Widget _slideContent(WrappedStats stats) {
    final name = widget.userName.trim();
    switch (_slide) {
      case 0:
        return _column([
          _headline(name.isNotEmpty ? 'Hey $name,' : 'Hey there,'),
          _headline('your Wrapped is here.'),
          const SizedBox(height: 16),
          _body("Let's look back at everything you've played so far."),
        ]);
      case 1:
        return _column([
          _body('You pressed play'),
          _headline(_number(stats.totalPlays), 72),
          _headline(stats.totalPlays == 1 ? 'time' : 'times'),
          const SizedBox(height: 16),
          _body('Across ${stats.songCount == 1 ? '1 song' : '${_number(stats.songCount)} different songs'}. '
              "That's up to ${_number(stats.minutes)} minutes of music."),
        ]);
      case 2:
        return SizedBox(
          width: double.infinity,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _body('Your top artist'),
              const SizedBox(height: 24),
              ClipOval(
                child: Container(
                  width: 200,
                  height: 200,
                  color: Colors.white24,
                  child: stats.topArtistImageUrl.isEmpty
                      ? const Icon(Icons.person, color: Colors.white, size: 90)
                      : CachedNetworkImage(imageUrl: stats.topArtistImageUrl, fit: BoxFit.cover),
                ),
              ),
              const SizedBox(height: 24),
              Text(stats.topArtists.isEmpty ? 'Still a mystery' : stats.topArtists.first.artist,
                  textAlign: TextAlign.center, style: SpotifyFonts.title(color: Colors.white, fontSize: 34)),
              const SizedBox(height: 8),
              if (stats.topArtists.isNotEmpty) _body(_plays(stats.topArtists.first.count)),
            ],
          ),
        );
      case 3:
        return _column([
          _headline('Your top songs'),
          const SizedBox(height: 20),
          for (final (i, play) in stats.topSongs.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  SizedBox(width: 28, child: Text('${i + 1}', style: SpotifyFonts.bold(color: Colors.white, fontSize: 20))),
                  SongCover(song: play.song, size: 56),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(play.song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SpotifyFonts.bold(color: Colors.white, fontSize: 16)),
                        Text('${_plays(play.count)} • ${play.song.artist}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SpotifyFonts.regular(color: Colors.white70, fontSize: 13)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ]);
      default:
        return _column([
          RepaintBoundary(
            key: _summaryKey,
            child: Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: const LinearGradient(
                    colors: [Color(0xFF1DB954), Color(0xFF7C4DFF)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _headline(name.isNotEmpty ? "$name's Wrapped" : 'My Wrapped', 24),
                  const SizedBox(height: 14),
                  _headline(_number(stats.totalPlays), 46),
                  _body(stats.totalPlays == 1 ? 'play' : 'plays'),
                  const SizedBox(height: 18),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _list('Top artists', [for (final a in stats.topArtists) a.artist]),
                      const SizedBox(width: 14),
                      _list('Top songs', [for (final s in stats.topSongs) s.song.title]),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Center(
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14)),
              onPressed: _savePicture,
              icon: const Icon(Icons.image_outlined, size: 18),
              label: Text('Save picture', style: SpotifyFonts.bold(color: Colors.black, fontSize: 14)),
            ),
          ),
        ]);
    }
  }

  static String _plays(int count) => count == 1 ? '1 play' : '${_number(count)} plays';

  Widget _column(List<Widget> children) => SizedBox(
        width: double.infinity,
        child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children),
      );

  Widget _headline(String text, [double size = 34]) =>
      Text(text, style: SpotifyFonts.title(color: Colors.white, fontSize: size));

  Widget _body(String text) => Text(text, style: SpotifyFonts.regular(color: Colors.white, fontSize: 17));

  Widget _list(String title, List<String> items) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: SpotifyFonts.regular(color: Colors.white70, fontSize: 13)),
            const SizedBox(height: 4),
            for (final (i, item) in items.indexed)
              Text('${i + 1}  $item',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SpotifyFonts.bold(color: Colors.white, fontSize: 14)),
          ],
        ),
      );

  Widget _message(String title, String body, String button, VoidCallback onPressed) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, textAlign: TextAlign.center, style: SpotifyFonts.title(color: Colors.white, fontSize: 28)),
              const SizedBox(height: 12),
              Text(body,
                  textAlign: TextAlign.center, style: SpotifyFonts.regular(color: Colors.white, fontSize: 16)),
              const SizedBox(height: 24),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white, foregroundColor: Colors.black, shape: const StadiumBorder()),
                onPressed: onPressed,
                child: Text(button, style: SpotifyFonts.bold(color: Colors.black, fontSize: 14)),
              ),
            ],
          ),
        ),
      );
}
