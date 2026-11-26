import 'package:image_picker/image_picker.dart';

/// Fotoğrafın nereden alınacağı.
enum PhotoSource { camera, gallery }

/// Kamerayı veya galeriyi açıp seçilen fotoğrafın geçici yolunu döndürür.
/// Kullanıcı vazgeçerse `null`.
class ImagePickerService {
  final _picker = ImagePicker();

  Future<String?> pick(PhotoSource source) async {
    final file = await _picker.pickImage(
      source: source == PhotoSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      // Çok büyük fotoğraflar hem yer kaplar hem de listeyi yavaşlatır.
      maxWidth: 2048,
      maxHeight: 2048,
      imageQuality: 85,
    );
    return file?.path;
  }
}
