import 'package:flutter/services.dart';
import 'package:sreerajp_qr_studio/core/logging/app_logger.dart';

/// Keeps the screen awake (Android `FLAG_KEEP_SCREEN_ON`) while at least one
/// caller holds it, for example while an AirQR stream is shown or read. A
/// sleeping screen would stop the stream half way.
///
/// A counter is used so two screens can hold it at once: the flag goes off
/// only when the last one releases. It is a window flag, so it needs no
/// permission and ends by itself when the app closes. Calls never throw.
class KeepScreenOnService {
  KeepScreenOnService({MethodChannel? channel})
    : _channel = channel ?? _defaultChannel;

  static const MethodChannel _defaultChannel = MethodChannel(
    'in.sreerajp.qr_studio/window',
  );

  /// The app-wide instance.
  static KeepScreenOnService instance = KeepScreenOnService();

  final MethodChannel _channel;
  int _holders = 0;
  bool _flagOn = false;

  /// Number of callers holding the screen on now.
  int get holders => _holders;

  /// Keeps the screen on until a matching [release].
  Future<void> acquire() async {
    _holders++;
    await _sync();
  }

  /// Ends one [acquire].
  Future<void> release() async {
    if (_holders == 0) return;
    _holders--;
    await _sync();
  }

  Future<void> _sync() async {
    final wanted = _holders > 0;
    if (wanted == _flagOn) return;
    _flagOn = wanted;
    try {
      await _channel.invokeMethod<bool>('setKeepScreenOn', {'on': wanted});
    } catch (e) {
      AppLogger.warning('Setting keep-screen-on failed', error: e);
    }
  }
}
