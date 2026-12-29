import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The equalizer's settings, with the same bands and presets as the Android app.
class EqSettings {
  static const frequencies = [60, 230, 910, 3600, 14000];
  static const maxGainDb = 12.0;
  static const presets = <String, List<double>>{
    'Flat': [0, 0, 0, 0, 0],
    'Bass': [6, 4, 0, 0, 0],
    'Pop': [-1, 2, 4, 2, -1],
    'Rock': [5, 3, -1, 3, 5],
    'Electronic': [5, 3, 0, 2, 5],
    'Classical': [4, 2, -1, 2, 4],
    'Vocal': [-2, -1, 3, 4, 1],
    'Treble': [0, 0, 0, 4, 6],
  };

  final bool enabled;

  /// Gain in dB for each of [frequencies].
  final List<double> gains;

  /// 0 to 100.
  final int bassBoost;

  const EqSettings({this.enabled = false, this.gains = const [0, 0, 0, 0, 0], this.bassBoost = 0});

  EqSettings copyWith({bool? enabled, List<double>? gains, int? bassBoost}) => EqSettings(
        enabled: enabled ?? this.enabled,
        gains: gains ?? this.gains,
        bassBoost: bassBoost ?? this.bassBoost,
      );

  /// The preset these gains match, or null for a custom setting.
  String? get preset {
    for (final entry in presets.entries) {
      if (listEquals(entry.value, gains)) return entry.key;
    }
    return null;
  }

  double get _bassDb => bassBoost * 0.09;

  /// The audio filter for the player (mpv), or an empty text when nothing is changed.
  String get filter {
    if (!enabled) return '';
    final bands = [
      for (var i = 0; i < frequencies.length; i++)
        if (gains[i] != 0) 'equalizer=f=${frequencies[i]}:t=o:w=2:g=${gains[i].toStringAsFixed(1)}',
      if (_bassDb > 0) 'equalizer=f=70:t=o:w=1.5:g=${_bassDb.toStringAsFixed(1)}',
    ];
    // The equalizer filter needs floatp, and the packaged mpv can't convert to it by itself
    return bands.isEmpty ? '' : 'format=floatp,lavfi=[${bands.join(',')}]';
  }

  /// How many dB the music is turned down, so the raised bands don't make loud songs crackle.
  double get headroomDb {
    if (filter.isEmpty) return 0;
    final loudest = max(gains.reduce(max), max(gains.first, 0) + _bassDb);
    // Neighbouring bands overlap a little
    return loudest > 0 ? loudest + 1 : 0;
  }

  static Future<EqSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final gains = (prefs.getStringList('eq_gains') ?? []).map(double.tryParse).whereType<double>().toList();
    return EqSettings(
      enabled: prefs.getBool('eq_enabled') ?? false,
      gains: gains.length == frequencies.length ? gains : presets['Flat']!,
      bassBoost: (prefs.getInt('eq_bass') ?? 0).clamp(0, 100),
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('eq_enabled', enabled);
    await prefs.setStringList('eq_gains', gains.map((g) => g.toString()).toList());
    await prefs.setInt('eq_bass', bassBoost);
  }
}
