import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models.dart';
import 'services.dart';

final photoRepositoryProvider = Provider<PhotoRepository>((ref) {
  return PhotoRepository();
});

class PhotoRepository {
  final PhotoService _photoService = PhotoService();

  Future<Photo?> takePhoto() async {
    return await _photoService.takePhoto();
  }

  Future<List<Photo>> getPhotos() async {
    return await _photoService.getPhotos();
  }

  Future<void> deletePhoto(Photo photo) async {
    await _photoService.deletePhoto(photo);
  }
}
