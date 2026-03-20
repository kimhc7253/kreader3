// ignore_for_file: invalid_use_of_protected_member, unused_element
part of 'reader_screen.dart';

extension _ReaderBrightnessExtension on _ReaderScreenState {
  Future<void> _initAutoBrightness() async {
    try {
      _hasSensor = await LightSensor.hasSensor();
    } catch (_) {
      _hasSensor = false;
    }
    if (!mounted) return;
    setState(() {});
    if (_hasSensor && _autoBrightnessEnabled) {
      _subscribeLuxStream();
    } else {
      ScreenBrightness().setScreenBrightness(_brightness);
    }
  }

  double _effectiveBrightness() {
    if (_autoBrightnessEnabled) {
      return (_autoComputedBrightness + _brightnessOffset).clamp(0.0, 1.0);
    }
    return _brightness;
  }

  double _luxToBrightness(int lux) {
    final logVal = log(lux.clamp(0, 10000) + 1) / log(10001);
    return logVal.clamp(0.05, 1.0);
  }

  void _subscribeLuxStream() {
    _luxSub?.cancel();
    _luxSub = LightSensor.luxStream().listen(
      (lux) {
        final newAuto = _luxToBrightness(lux);
        if ((newAuto - _autoComputedBrightness).abs() < 0.02) return;
        _luxDebounceTimer?.cancel();
        _luxDebounceTimer = Timer(const Duration(milliseconds: 300), () {
          if (!mounted) return;
          setState(() => _autoComputedBrightness = newAuto);
          ScreenBrightness().setScreenBrightness(_effectiveBrightness());
        });
      },
      onError: (_) {},
    );
  }

  Future<void> _toggleAutoMode() async {
    final newAuto = !_autoBrightnessEnabled;
    setState(() => _autoBrightnessEnabled = newAuto);
    await ref.read(settingsProvider.notifier).setAutoBrightness(newAuto);

    if (newAuto && _hasSensor) {
      _subscribeLuxStream();
    } else {
      _luxSub?.cancel();
      _luxSub = null;
      _luxDebounceTimer?.cancel();
      ScreenBrightness().setScreenBrightness(_brightness);
    }
  }

  void _adjustBrightness(double delta) {
    if (_autoBrightnessEnabled) {
      final newOffset = (_brightnessOffset + delta).clamp(-1.0, 1.0);
      if (newOffset == _brightnessOffset) return;
      setState(() {
        _brightnessOffset = newOffset;
        _showBrightnessIndicator = true;
      });
      ScreenBrightness().setScreenBrightness(_effectiveBrightness());
    } else {
      final newVal = (_brightness + delta).clamp(0.0, 1.0);
      if (newVal == _brightness) return;
      setState(() {
        _brightness = newVal;
        _showBrightnessIndicator = true;
      });
      ScreenBrightness().setScreenBrightness(_brightness);
    }

    _brightnessIndicatorTimer?.cancel();
    _brightnessIndicatorTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _showBrightnessIndicator = false);
    });
  }

  void _saveBrightness() {
    if (_autoBrightnessEnabled) {
      ref.read(settingsProvider.notifier).setBrightnessOffset(_brightnessOffset);
    } else {
      ref.read(settingsProvider.notifier).setBrightness(_brightness);
    }
  }
}
