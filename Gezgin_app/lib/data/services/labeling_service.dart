import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';

import '../../domain/label_tr.dart';

/// ML Kit görsel etiketleme: model uygulamanın içinde, internet gerekmez.
class LabelingService {
  final _labeler = ImageLabeler(
    options: ImageLabelerOptions(confidenceThreshold: 0.55),
  );

  /// Fotoğraftaki nesne/sahne etiketleri (Türkçe, en güvenilir önce).
  Future<List<String>> labelsOf(String path) async {
    try {
      final found = await _labeler.processImage(InputImage.fromFilePath(path));
      found.sort((a, b) => b.confidence.compareTo(a.confidence));
      return translateLabels(found.map((l) => l.label));
    } catch (_) {
      return const [];
    }
  }

  Future<void> close() => _labeler.close();
}
