import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../providers/app_provider.dart';
import '../../../services/equalizer_settings.dart';
import '../../../theme/app_theme.dart';
import 'song_actions.dart';

// ── Equalizer ────────────────────────────────────────────────────────────────

Future<void> showEqualizerDialog(BuildContext context) =>
    showDialog(context: context, builder: (_) => const _EqualizerDialog());

class _EqualizerDialog extends StatelessWidget {
  const _EqualizerDialog();

  static String _label(int hz) =>
      hz < 1000 ? '$hz Hz' : '${(hz / 1000).toStringAsFixed(hz % 1000 == 0 ? 0 : 1)} kHz';

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final eq = player.equalizer;
    final color = eq.enabled ? SpotifyColors.green : SpotifyColors.lightGrey;

    void setGain(int band, double gain) {
      final gains = [...eq.gains]..[band] = gain;
      player.setEqualizer(eq.copyWith(gains: gains));
    }

    return Dialog(
      backgroundColor: const Color(0xFF1E1E1E),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: SizedBox(
        width: 520,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('Equalizer', style: SpotifyFonts.bold(color: Colors.white, fontSize: 20)),
                  const Spacer(),
                  Switch(
                    value: eq.enabled,
                    activeThumbColor: SpotifyColors.green,
                    onChanged: (on) => player.setEqualizer(eq.copyWith(enabled: on)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final preset in EqSettings.presets.entries)
                    ChoiceChip(
                      label: Text(preset.key),
                      labelStyle: SpotifyFonts.bold(
                          color: eq.preset == preset.key ? Colors.black : Colors.white, fontSize: 12),
                      selected: eq.preset == preset.key,
                      showCheckmark: false,
                      selectedColor: SpotifyColors.green,
                      backgroundColor: const Color(0xFF2A2A2A),
                      onSelected: (_) => player.setEqualizer(eq.copyWith(enabled: true, gains: preset.value)),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  for (final (band, hz) in EqSettings.frequencies.indexed)
                    Expanded(
                      child: Column(
                        children: [
                          Text('${eq.gains[band] > 0 ? '+' : ''}${eq.gains[band].round()} dB',
                              style: SpotifyFonts.regular(color: color, fontSize: 12)),
                          SizedBox(
                            height: 180,
                            child: RotatedBox(
                              quarterTurns: 3,
                              child: Slider(
                                min: -EqSettings.maxGainDb,
                                max: EqSettings.maxGainDb,
                                divisions: 24,
                                value: eq.gains[band],
                                activeColor: color,
                                inactiveColor: const Color(0xFF4D4D4D),
                                onChanged: eq.enabled ? (gain) => setGain(band, gain) : null,
                              ),
                            ),
                          ),
                          Text(_label(hz), style: SpotifyFonts.regular(color: SpotifyColors.lightGrey, fontSize: 12)),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Text('Bass boost', style: SpotifyFonts.bold(color: Colors.white, fontSize: 13)),
                  Expanded(
                    child: Slider(
                      max: 100,
                      divisions: 20,
                      value: eq.bassBoost.toDouble(),
                      activeColor: color,
                      inactiveColor: const Color(0xFF4D4D4D),
                      onChanged:
                          eq.enabled ? (v) => player.setEqualizer(eq.copyWith(bassBoost: v.round())) : null,
                    ),
                  ),
                  SizedBox(
                      width: 40,
                      child: Text('${eq.bassBoost}%', style: SpotifyFonts.regular(color: color, fontSize: 12))),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Sleep timer ──────────────────────────────────────────────────────────────

void showSleepMenu(BuildContext context, Offset position) {
  final player = context.read<PlayerProvider>();
  showActionMenu(context, position, [
    for (final minutes in [5, 10, 15, 30, 45, 60])
      menuItem(Icons.timer_outlined, minutes == 60 ? '1 hour' : '$minutes minutes', () {
        player.setSleepTimer(Duration(minutes: minutes));
        SpotifyToast.show(context, 'The music stops in ${minutes == 60 ? '1 hour' : '$minutes minutes'}',
            icon: Icons.bedtime_outlined);
      }),
    menuItem(Icons.music_note_outlined, 'End of this song', () {
      player.sleepAtEndOfSong();
      SpotifyToast.show(context, 'The music stops after this song', icon: Icons.bedtime_outlined);
    }),
    if (player.hasSleepTimer) menuItem(Icons.timer_off_outlined, 'Turn off timer', player.clearSleepTimer),
  ]);
}
