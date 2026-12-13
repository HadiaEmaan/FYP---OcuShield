import 'dart:async';

import 'package:flutter_tts/flutter_tts.dart';

class TtsVoiceOption {
  const TtsVoiceOption({required this.name, required this.locale});

  final String name;
  final String locale;

  String get id => '$locale::$name';

  bool supports(String language) =>
      locale.toLowerCase().split(RegExp('[-_]')).first ==
      language.toLowerCase();

  static TtsVoiceOption? fromStoredValue(
    String value, {
    required String language,
    required List<TtsVoiceOption> available,
  }) {
    final delimiter = value.indexOf('::');
    if (delimiter > 0) {
      final locale = value.substring(0, delimiter);
      final name = value.substring(delimiter + 2);
      for (final voice in available) {
        if (voice.locale == locale && voice.name == name) return voice;
      }
      return null;
    }
    for (final voice in available) {
      if (voice.name == value && voice.supports(language)) return voice;
    }
    return null;
  }
}

class TtsConfiguration {
  const TtsConfiguration({
    required this.languageAvailable,
    required this.voiceAvailable,
  });

  final bool languageAvailable;
  final bool voiceAvailable;
}

class TtsService {
  TtsService._();

  static final TtsService instance = TtsService._();
  final FlutterTts _tts = FlutterTts();
  final Map<String, Future<TtsConfiguration>> _pendingConfigurations = {};
  Future<void> _configurationQueue = Future<void>.value();
  String? _activeConfigurationKey;
  TtsConfiguration? _activeConfiguration;
  bool _initialized = false;
  bool _speaking = false;

  Future<TtsConfiguration> initialize({
    required String language,
    required double speed,
    String? voiceName,
  }) {
    final selectedVoice = voiceName ?? '';
    final key = '${_languageCode(language)}|$speed|$selectedVoice';
    final activeConfiguration = _activeConfiguration;
    if (_activeConfigurationKey == key && activeConfiguration != null) {
      return Future.value(activeConfiguration);
    }
    final pending = _pendingConfigurations[key];
    if (pending != null) return pending;

    final completer = Completer<TtsConfiguration>();
    _pendingConfigurations[key] = completer.future;
    _configurationQueue = _configurationQueue.then((_) async {
      final activeConfiguration = _activeConfiguration;
      if (_activeConfigurationKey == key && activeConfiguration != null) {
        completer.complete(activeConfiguration);
        _pendingConfigurations.remove(key);
        return;
      }
      try {
        final configuration = await _initializePlatform(
          language: language,
          speed: speed,
          voiceName: selectedVoice,
        );
        _activeConfigurationKey = key;
        _activeConfiguration = configuration;
        completer.complete(configuration);
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      } finally {
        _pendingConfigurations.remove(key);
      }
    });
    return completer.future;
  }

  Future<TtsConfiguration> _initializePlatform({
    required String language,
    required double speed,
    required String voiceName,
  }) async {
    if (_speaking) {
      await _tts.stop();
      _speaking = false;
    }
    final languageTag = _languageCode(language);
    final languageResult = await _tts.setLanguage(languageTag);
    if (languageResult == 0 || languageResult == false) {
      _initialized = false;
      return const TtsConfiguration(
        languageAvailable: false,
        voiceAvailable: false,
      );
    }

    await _tts.setSpeechRate(speed.clamp(0.25, 1.5));
    await _tts.setVolume(1);
    await _tts.setPitch(1);
    await _tts.awaitSpeakCompletion(true);

    var voiceAvailable = true;
    if (voiceName.isNotEmpty) {
      final voices = await getVoices();
      final selected = TtsVoiceOption.fromStoredValue(
        voiceName,
        language: language,
        available: voices,
      );
      if (selected == null) {
        voiceAvailable = false;
      } else {
        final voiceResult = await _tts.setVoice({
          'name': selected.name,
          'locale': selected.locale,
        });
        if (voiceResult == 0 || voiceResult == false) {
          voiceAvailable = false;
        }
      }
    } else {
      await _tts.clearVoice();
    }

    if (!voiceAvailable) await _tts.clearVoice();
    _initialized = true;
    return TtsConfiguration(
      languageAvailable: true,
      voiceAvailable: voiceAvailable,
    );
  }

  Future<List<TtsVoiceOption>> getVoices() async {
    final rawVoices = await _tts.getVoices;
    if (rawVoices is! List) return const [];
    final unique = <String, TtsVoiceOption>{};
    for (final value in rawVoices) {
      if (value is! Map) continue;
      final name = value['name']?.toString();
      final locale = value['locale']?.toString();
      if (name == null || name.isEmpty || locale == null || locale.isEmpty) {
        continue;
      }
      final voice = TtsVoiceOption(name: name, locale: locale);
      unique.putIfAbsent(voice.id, () => voice);
    }
    return unique.values.toList()..sort((a, b) {
      final localeOrder = a.locale.compareTo(b.locale);
      return localeOrder != 0 ? localeOrder : a.name.compareTo(b.name);
    });
  }

  Future<void> speak(String text) async {
    if (!_initialized || text.trim().isEmpty) return;
    if (_speaking) await _tts.stop();
    _speaking = true;
    try {
      await _tts.speak(text);
    } finally {
      _speaking = false;
    }
  }

  Future<void> stop() async {
    await _tts.stop();
    _speaking = false;
  }

  String _languageCode(String language) {
    return switch (language) {
      'ur' => 'ur-PK',
      'pa' => 'pa-PK',
      'ps' => 'ps-PK',
      'sd' => 'sd-PK',
      'en' => 'en-US',
      _ => language,
    };
  }
}
