import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:firebase_auth/firebase_auth.dart';

import 'models.dart';
import '../core/config.dart';

class PhotoService {
  final ImagePicker _picker = ImagePicker();
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Get the currently authenticated user.
  User _requireUser() {
    final user = _auth.currentUser;

    if (user == null) {
      throw Exception('No user logged in');
    }

    return user;
  }

  // Verify the current user session.
  void _verifySession(String userId) {
    if (_auth.currentUser?.uid != userId) {
      throw Exception('User session has changed');
    }
  }

  // Get the user's local photo directory.
  Future<Directory> _getPhotoDirectory(String userId) async {
    final appDirectory = await getApplicationDocumentsDirectory();

    return Directory(
      path.join(appDirectory.path, AppConfig.photoDirectoryName, userId),
    );
  }

  // Take and save a photo locally.
  Future<Photo?> takePhoto() async {
    final user = _requireUser();

    final XFile? image = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: AppConfig.photoImageQuality,
    );

    if (image == null) {
      return null;
    }

    _verifySession(user.uid);

    final photoDirectory = await _getPhotoDirectory(user.uid);

    if (!await photoDirectory.exists()) {
      await photoDirectory.create(recursive: true);
    }

    _verifySession(user.uid);

    final createdAt = DateTime.now();

    final id = createdAt.microsecondsSinceEpoch.toString();

    final extension = path.extension(image.path);

    final fileName = '$id$extension';

    final savedPath = path.join(photoDirectory.path, fileName);

    final savedImage = await File(image.path).copy(savedPath);

    // Remove the newly saved photo if the session changed.
    if (_auth.currentUser?.uid != user.uid) {
      if (await savedImage.exists()) {
        await savedImage.delete();
      }

      throw Exception('User session has changed');
    }

    return Photo(
      id: id,
      filePath: savedImage.path,
      createdAt: createdAt,
      userId: user.uid,
    );
  }

  // Load the current user's locally saved photos.
  Future<List<Photo>> getPhotos() async {
    final user = _requireUser();

    final photoDirectory = await _getPhotoDirectory(user.uid);

    _verifySession(user.uid);

    if (!await photoDirectory.exists()) {
      _verifySession(user.uid);
      return [];
    }

    final List<Photo> photos = [];

    await for (final entity in photoDirectory.list(followLinks: false)) {
      _verifySession(user.uid);

      if (entity is! File) {
        continue;
      }

      final id = path.basenameWithoutExtension(entity.path);

      final timestamp = int.tryParse(id);

      if (timestamp == null) {
        continue;
      }

      photos.add(
        Photo(
          id: id,
          filePath: entity.path,
          createdAt: DateTime.fromMicrosecondsSinceEpoch(timestamp),
          userId: user.uid,
        ),
      );
    }

    _verifySession(user.uid);

    // Sort photos from newest to oldest.
    photos.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return photos;
  }

  // Delete a photo belonging to the current user.
  Future<void> deletePhoto(Photo photo) async {
    final user = _requireUser();

    // Verify photo ownership.
    if (user.uid != photo.userId) {
      throw Exception('Permission denied');
    }

    final photoDirectory = await _getPhotoDirectory(user.uid);

    _verifySession(user.uid);

    final directoryPath = path.normalize(path.absolute(photoDirectory.path));

    final filePath = path.normalize(path.absolute(photo.filePath));

    // Prevent access outside the user's photo directory.
    if (!path.isWithin(directoryPath, filePath)) {
      throw Exception('Invalid photo path');
    }

    // Only allow files directly inside the user's directory.
    if (!path.equals(path.dirname(filePath), directoryPath)) {
      throw Exception('Invalid photo directory');
    }

    final fileType = await FileSystemEntity.type(filePath, followLinks: false);

    if (fileType == FileSystemEntityType.notFound) {
      return;
    }

    if (fileType != FileSystemEntityType.file) {
      throw Exception('Invalid photo file');
    }

    final resolvedDirectory = await photoDirectory.resolveSymbolicLinks();

    final file = File(filePath);

    final resolvedFile = await file.resolveSymbolicLinks();

    if (!path.isWithin(resolvedDirectory, resolvedFile)) {
      throw Exception('Invalid resolved photo path');
    }

    _verifySession(user.uid);

    await file.delete();
  }
}
