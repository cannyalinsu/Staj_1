import 'package:flutter/foundation.dart';

import '../../../../data/services/speech_service.dart';

/// Saha notu yazma: metin + isteğe bağlı sesle yazdırma.
class NoteEditorViewModel extends ChangeNotifier {
  NoteEditorViewModel(this._speech);

  final SpeechService _speech;

  /// null: henüz denenmedi; false: cihazda konuşma tanıma yok / izin yok.
  bool? speechAvailable;
  bool listening = false;
  String text = '';

  /// Dinleme başlarken var olan metin; tanınan sözler bunun arkasına eklenir.
  String _prefix = '';

  void setText(String value) => text = value;

  Future<void> toggleListening(void Function(String) onText) async {
    if (listening) {
      await _speech.stop();
      _setListening(false);
      return;
    }
    speechAvailable = await _speech.init(onDone: () => _setListening(false));
    if (speechAvailable != true) {
      notifyListeners();
      return;
    }
    _prefix = text.trim().isEmpty ? '' : '${text.trim()} ';
    _setListening(true);
    await _speech.listen((heard) {
      text = '$_prefix$heard';
      onText(text);
    });
  }

  void _setListening(bool value) {
    if (listening == value) return;
    listening = value;
    notifyListeners();
  }

  @override
  void dispose() {
    if (listening) _speech.stop();
    super.dispose();
  }
}
