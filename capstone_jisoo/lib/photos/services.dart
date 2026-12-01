import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:firebase_auth/firebase_auth.dart';

import 'models.dart';

class PhotoService {
  final ImagePicker _picker = ImagePicker();

  Future<Photo?> takePhoto() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('No user logged in');
    }

    final XFile? image = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 85,
    );

    if (image == null) {
      return null;
    }

    final appDirectory = await getApplicationDocumentsDirectory();

    final photoDirectory = Directory(
      path.join(appDirectory.path, 'photos', user.uid),
    );

    if (!await photoDirectory.exists()) {
      await photoDirectory.create(recursive: true);
    }

    final createdAt = DateTime.now();
    final id = createdAt.microsecondsSinceEpoch.toString();

    final extension = path.extension(image.path);

    final fileName = '$id$extension';

    final savedPath = path.join(photoDirectory.path, fileName);

    final savedImage = await File(image.path).copy(savedPath);

    return Photo(
      id: id,
      filePath: savedImage.path,
      createdAt: createdAt,
      userId: user.uid,
    );
  }

  Future<List<Photo>> getPhotos() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('No user logged in');
    }

    final appDirectory = await getApplicationDocumentsDirectory();

    final photoDirectory = Directory(
      path.join(appDirectory.path, 'photos', user.uid),
    );

    if (!await photoDirectory.exists()) {
      return [];
    }

    final List<Photo> photos = [];

    await for (final entity in photoDirectory.list()) {
      if (entity is File) {
        final id = path.basenameWithoutExtension(entity.path);

        final timestamp = int.tryParse(id);

        if (timestamp == null) continue;

        photos.add(
          Photo(
            id: id,
            filePath: entity.path,
            createdAt: DateTime.fromMicrosecondsSinceEpoch(timestamp),
            userId: user.uid,
          ),
        );
      }
    }

    photos.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return photos;
  }

  Future<void> deletePhoto(Photo photo) async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null || user.uid != photo.userId) {
      throw Exception('Permission denied');
    }

    final appDirectory = await getApplicationDocumentsDirectory();

    final photoDirectory = path.join(appDirectory.path, 'photos', user.uid);

    if (!path.isWithin(photoDirectory, path.normalize(photo.filePath))) {
      throw Exception('Invalid photo path');
    }

    final file = File(photo.filePath);

    if (await file.exists()) {
      await file.delete();
    }
  }
}
