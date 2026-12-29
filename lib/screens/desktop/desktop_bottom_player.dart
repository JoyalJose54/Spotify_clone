import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';
import '../../providers/desktop_navigation_provider.dart';
import 'package:just_audio/just_audio.dart';
import '../../theme/app_theme.dart';
import '../../widgets/song_cover.dart';
import 'widgets/player_dialogs.dart';
import 'widgets/song_actions.dart';

class DesktopBottomPlayer extends StatefulWidget {
  const DesktopBottomPlayer({super.key});

  @override
  State<DesktopBottomPlayer> createState() => _DesktopBottomPlayerState();
}

class _DesktopBottomPlayerState extends State<DesktopBottomPlayer> {
  static const _compact = BoxConstraints(minWidth: 36, minHeight: 36);

  bool _isScrubberHovered = false;
  bool _isVolumeHovered = false;
  bool _isPlayHovered = false;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final nav = context.watch<DesktopNavigationProvider>();
    final currentSong = player.currentSong;

    return Container(
      height: 90,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: Colors.black,
        border: Border(
          top: BorderSide(color: Color(0xFF282828), width: 1),
        ),
      ),
      child: Row(
        children: [
          // ── LEFT: CURRENT TRACK INFO ───────────────────────────────────────
          SizedBox(
            width: 340,
            child: currentSong != null
                ? Row(
                    children: [
                      SongMenuRegion(
                          song: currentSong, child: SongCover(song: currentSong, size: 56)),
                      const SizedBox(width: 14),
                      // Title & Artist
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              currentSong.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: SpotifyFonts.bold(
                                color: Colors.white,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              currentSong.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: SpotifyFonts.regular(
                                color: SpotifyColors.lightGrey,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Like button
                      IconButton(
                        icon: Icon(
                          player.isLiked(currentSong.id) ? Icons.favorite : Icons.favorite_border,
                          color: player.isLiked(currentSong.id)
                              ? SpotifyColors.green
                              : SpotifyColors.lightGrey,
                          size: 20,
                        ),
                        tooltip: player.isLiked(currentSong.id)
                            ? 'Remove from Liked Songs'
                            : 'Add to Liked Songs',
                        onPressed: () => player.toggleLike(currentSong.id),
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),

          // ── CENTER: PLAYBACK CONTROLS & SCRUBBER ───────────────────────────
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Controls Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Shuffle
                    IconButton(
                      icon: Icon(
                        Icons.shuffle_rounded,
                        color: player.isShuffled ? SpotifyColors.green : SpotifyColors.lightGrey,
                        size: 20,
                      ),
                      tooltip: player.isShuffled ? 'Disable shuffle' : 'Enable shuffle',
                      onPressed: () => player.toggleShuffle(),
                    ),
                    const SizedBox(width: 8),

                    // Previous
                    IconButton(
                      icon: Icon(
                        Icons.skip_previous_rounded,
                        color: player.queue.length <= 1 ? Colors.white24 : Colors.white,
                        size: 28,
                      ),
                      tooltip: 'Previous',
                      onPressed: player.queue.length <= 1 ? null : () => player.skipPrevious(),
                    ),
                    const SizedBox(width: 8),

                    // Play / Pause Circle
                    MouseRegion(
                      onEnter: (_) => setState(() => _isPlayHovered = true),
                      onExit: (_) => setState(() => _isPlayHovered = false),
                      child: GestureDetector(
                        onTap: () => player.togglePlayPause(),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          width: _isPlayHovered ? 36 : 34,
                          height: _isPlayHovered ? 36 : 34,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                          ),
                          child: Center(
                            child: StreamBuilder<PlayerState>(
                              stream: player.playerStateStream,
                              builder: (context, snapshot) {
                                final state = snapshot.data;
                                final isPlaying = state?.playing ?? player.isPlaying;
                                final isBuffering =
                                    state?.processingState == ProcessingState.buffering ||
                                        state?.processingState == ProcessingState.loading ||
                                        player.isLoading;
                                if (isBuffering) {
                                  return const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.black,
                                    ),
                                  );
                                }
                                return Icon(
                                  isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                  color: Colors.black,
                                  size: 22,
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Next
                    IconButton(
                      icon: Icon(
                        Icons.skip_next_rounded,
                        color: player.queue.length <= 1 ? Colors.white24 : Colors.white,
                        size: 28,
                      ),
                      tooltip: 'Next',
                      onPressed: player.queue.length <= 1 ? null : () => player.skipNext(),
                    ),
                    const SizedBox(width: 8),

                    // Repeat
                    IconButton(
                      icon: Icon(
                        player.isRepeat ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                        color: player.isRepeat ? SpotifyColors.green : SpotifyColors.lightGrey,
                        size: 20,
                      ),
                      tooltip: player.isRepeat ? 'Disable repeat' : 'Enable repeat',
                      onPressed: () => player.toggleRepeat(),
                    ),
                  ],
                ),

                // Scrubber Progress Bar Row
                StreamBuilder<PositionData>(
                  stream: player.positionDataStream,
                  builder: (context, snapshot) {
                    final data = snapshot.data ??
                        const PositionData(Duration.zero, Duration.zero, Duration.zero);
                    final progress = data.progress.clamp(0.0, 1.0);

                    return Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          data.positionFormatted,
                          style: SpotifyFonts.regular(
                            color: SpotifyColors.lightGrey,
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: MouseRegion(
                            onEnter: (_) => setState(() => _isScrubberHovered = true),
                            onExit: (_) => setState(() => _isScrubberHovered = false),
                            child: SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 4,
                                thumbShape: RoundSliderThumbShape(
                                  enabledThumbRadius: _isScrubberHovered ? 6 : 0,
                                ),
                                overlayShape: const RoundSliderOverlayShape(
                                  overlayRadius: 10,
                                ),
                                activeTrackColor:
                                    _isScrubberHovered ? SpotifyColors.green : Colors.white,
                                inactiveTrackColor: const Color(0xFF4D4D4D),
                                thumbColor: Colors.white,
                                overlayColor: Colors.transparent,
                              ),
                              child: Slider(
                                value: progress,
                                onChanged: (v) {
                                  final ms = (data.duration.inMilliseconds * v).round();
                                  player.seekTo(Duration(milliseconds: ms));
                                },
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          data.durationFormatted,
                          style: SpotifyFonts.regular(
                            color: SpotifyColors.lightGrey,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),

          // ── RIGHT: EXTRA CONTROLS (PANELS, VOLUME) ─────────────────────────
          SizedBox(
            width: 340,
            child: IconButtonTheme(
              // Without this every button takes 48 pixels, too much for this row
              data: IconButtonThemeData(
                  style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  // Sleep timer
                  Builder(
                    builder: (context) => IconButton(
                      constraints: _compact,
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        Icons.bedtime_outlined,
                        color: player.hasSleepTimer ? SpotifyColors.green : SpotifyColors.lightGrey,
                        size: 20,
                      ),
                      tooltip: player.sleepsAtEndOfSong
                          ? 'Stops after this song'
                          : player.sleepAt != null
                              ? 'Stops at ${TimeOfDay.fromDateTime(player.sleepAt!).format(context)}'
                              : 'Sleep timer',
                      onPressed: () {
                        final box = context.findRenderObject()! as RenderBox;
                        showSleepMenu(this.context, box.localToGlobal(Offset(0, -40.0 * 7)));
                      },
                    ),
                  ),

                  // Equalizer
                  if (player.hasEqualizer)
                    IconButton(
                      constraints: _compact,
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        Icons.equalizer_rounded,
                        color: player.equalizer.enabled
                            ? SpotifyColors.green
                            : SpotifyColors.lightGrey,
                        size: 20,
                      ),
                      tooltip: 'Equalizer',
                      onPressed: () => showEqualizerDialog(context),
                    ),

                  // Now Playing Panel Toggle
                  IconButton(
                    constraints: _compact,
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.slideshow_outlined,
                      color: nav.rightPanelMode == DesktopRightPanelMode.nowPlaying
                          ? SpotifyColors.green
                          : SpotifyColors.lightGrey,
                      size: 20,
                    ),
                    tooltip: 'Now playing view',
                    onPressed: () => nav.toggleRightPanel(DesktopRightPanelMode.nowPlaying),
                  ),

                  // Lyrics Toggle
                  IconButton(
                    constraints: _compact,
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.mic_external_on_outlined,
                      color: nav.rightPanelMode == DesktopRightPanelMode.lyrics
                          ? SpotifyColors.green
                          : SpotifyColors.lightGrey,
                      size: 20,
                    ),
                    tooltip: 'Lyrics',
                    onPressed: () => nav.toggleRightPanel(DesktopRightPanelMode.lyrics),
                  ),

                  // Queue Toggle
                  IconButton(
                    constraints: _compact,
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.format_list_bulleted_rounded,
                      color: nav.rightPanelMode == DesktopRightPanelMode.queue
                          ? SpotifyColors.green
                          : SpotifyColors.lightGrey,
                      size: 20,
                    ),
                    tooltip: 'Queue',
                    onPressed: () => nav.toggleRightPanel(DesktopRightPanelMode.queue),
                  ),

                  const SizedBox(width: 4),

                  // Volume Mute / Unmute
                  IconButton(
                    constraints: _compact,
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      player.isMuted || player.volume == 0
                          ? Icons.volume_off_rounded
                          : (player.volume < 0.5
                              ? Icons.volume_down_rounded
                              : Icons.volume_up_rounded),
                      color: SpotifyColors.lightGrey,
                      size: 20,
                    ),
                    tooltip: player.isMuted ? 'Unmute' : 'Mute',
                    onPressed: () => player.toggleMute(),
                  ),

                  // Volume Slider
                  SizedBox(
                    width: 96,
                    child: MouseRegion(
                      onEnter: (_) => setState(() => _isVolumeHovered = true),
                      onExit: (_) => setState(() => _isVolumeHovered = false),
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 4,
                          thumbShape: RoundSliderThumbShape(
                            enabledThumbRadius: _isVolumeHovered ? 5 : 0,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 8,
                          ),
                          activeTrackColor: _isVolumeHovered ? SpotifyColors.green : Colors.white,
                          inactiveTrackColor: const Color(0xFF4D4D4D),
                          thumbColor: Colors.white,
                          overlayColor: Colors.transparent,
                        ),
                        child: Slider(
                          value: player.volume,
                          onChanged: (v) => player.setVolume(v),
                        ),
                      ),
                    ),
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
