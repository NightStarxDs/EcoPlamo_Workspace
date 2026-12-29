import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferensi "Kurangi Animasi" yang disimpan lokal.
///
/// Di root app nilai ini di-OR-kan ke `MediaQueryData.disableAnimations`,
/// sehingga semua widget yang membaca `MediaQuery.disableAnimations`
/// (skeleton shimmer, animasi entrance, dst.) ikut non-aktif tanpa
/// perlu mengubah tiap layar satu per satu.
class MotionService {
  static final MotionService _instance = MotionService._internal();
  factory MotionService() => _instance;
  MotionService._internal();

  static const _key = 'reduce_motion';

  final ValueNotifier<bool> reduceMotion = ValueNotifier<bool>(false);

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      reduceMotion.value = prefs.getBool(_key) ?? false;
    } catch (_) {}
  }

  Future<void> setReduceMotion(bool value) async {
    reduceMotion.value = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, value);
    } catch (_) {}
  }
}
