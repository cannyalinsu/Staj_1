import 'package:speech_to_text/speech_to_text.dart';

/// Android'in konuşma tanıma servisi (ücretsiz). Türkçe varsa Türkçe dinler.
class SpeechService {
  final _stt = SpeechToText();
  bool? _available;
  String? _localeId;

  bool get isListening => _stt.isListening;

  /// İlk çağrıda mikrofon izni ister. Cihazda tanıma yoksa false.
  Future<bool> init({void Function()? onDone}) async {
    if (_available != null) return _available!;
    try {
      _available = await _stt.initialize(
        onStatus: (s) {
          if (s == SpeechToText.doneStatus ||
              s == SpeechToText.notListeningStatus) {
            onDone?.call();
          }
        },
        onError: (_) => onDone?.call(),
      );
      if (_available!) {
        final locales = await _stt.locales();
        _localeId = locales
            .map((l) => l.localeId)
            .where((id) => id.toLowerCase().startsWith('tr'))
            .firstOrNull;
      }
    } catch (_) {
      _available = false;
    }
    return _available!;
  }

  /// Dinlemeye başlar; [onText] ara ve son sonuçlarla çağrılır.
  Future<void> listen(void Function(String text) onText) => _stt.listen(
    onResult: (r) => onText(r.recognizedWords),
    listenOptions: SpeechListenOptions(
      localeId: _localeId,
      partialResults: true,
      listenMode: ListenMode.dictation,
      cancelOnError: true,
      pauseFor: const Duration(seconds: 4),
      listenFor: const Duration(minutes: 1),
    ),
  );

  Future<void> stop() => _stt.stop();
}
