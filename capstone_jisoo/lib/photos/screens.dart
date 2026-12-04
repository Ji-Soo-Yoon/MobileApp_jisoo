import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'models.dart';
import 'repository.dart';
import 'widgets.dart';

import '../core/theme.dart';
import '../core/widgets.dart';

// RAF4: Photo Management Screen.
class PhotoScreen extends ConsumerStatefulWidget {
  const PhotoScreen({super.key});

  @override
  ConsumerState<PhotoScreen> createState() => _PhotoScreenState();
}

class _PhotoScreenState extends ConsumerState<PhotoScreen> {
  final List<Photo> _photos = [];

  bool _isLoading = false;

  String? _sessionUserId;

  @override
  void initState() {
    super.initState();

    _sessionUserId = FirebaseAuth.instance.currentUser?.uid;

    _loadPhotos();
  }

  // Verify that the current session is still valid.
  bool get _isSessionValid {
    return mounted &&
        _sessionUserId != null &&
        FirebaseAuth.instance.currentUser?.uid == _sessionUserId;
  }

  // Clear temporary photo information.
  @override
  void dispose() {
    _photos.clear();

    _sessionUserId = null;

    super.dispose();
  }

  // Display a message.
  void _showMessage(String message) {
    if (!_isSessionValid) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  // Load locally saved photos.
  Future<void> _loadPhotos() async {
    if (!_isSessionValid || _isLoading) return;

    setState(() {
      _isLoading = true;
    });

    try {
      final photos = await ref.read(photoRepositoryProvider).getPhotos();

      if (!_isSessionValid) return;

      setState(() {
        _photos.clear();

        _photos.addAll(photos.where((photo) => photo.userId == _sessionUserId));
      });
    } catch (error) {
      _showMessage('Loading Error: $error');
    } finally {
      if (_isSessionValid) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // Take and save a new photo.
  Future<void> _takePhoto() async {
    if (!_isSessionValid || _isLoading) return;

    setState(() {
      _isLoading = true;
    });

    try {
      final photo = await ref.read(photoRepositoryProvider).takePhoto();

      if (!_isSessionValid) return;

      if (photo != null && photo.userId == _sessionUserId) {
        setState(() {
          _photos.insert(0, photo);
        });

        _showMessage('Photo saved successfully');
      }
    } catch (error) {
      _showMessage('Photo Error: $error');
    } finally {
      if (_isSessionValid) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // Delete a locally saved photo.
  Future<void> _deletePhoto(Photo photo) async {
    if (!_isSessionValid || _isLoading || photo.userId != _sessionUserId) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,

      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete Photo'),

          content: const Text('Are you sure you want to delete this photo?'),

          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },

              child: const Text('Cancel'),
            ),

            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },

              child: const Text('Delete', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );

    if (!_isSessionValid || confirmed != true || _isLoading) {
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      await ref.read(photoRepositoryProvider).deletePhoto(photo);

      if (!_isSessionValid) return;

      setState(() {
        _photos.removeWhere((item) => item.id == photo.id);
      });

      _showMessage('Photo deleted successfully');
    } catch (error) {
      _showMessage('Delete Error: $error');
    } finally {
      if (_isSessionValid) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // Responsive grid column count.
  int _getColumnCount(double width) {
    if (width >= 1000) {
      return 5;
    }

    if (width >= 750) {
      return 4;
    }

    if (width >= 500) {
      return 3;
    }

    return 2;
  }

  // Empty photo collection.
  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),

        child: Column(
          mainAxisSize: MainAxisSize.min,

          children: [
            const Icon(
              Icons.photo_library_outlined,

              size: 72,

              color: AppTheme.primaryColor,
            ),

            const SizedBox(height: 20),

            Text(
              'No photos yet',

              style: Theme.of(context).textTheme.titleLarge,
            ),

            const SizedBox(height: 8),

            const Text(
              'Tap Take Photo to add your first photo.',

              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  // Responsive photo gallery.
  Widget _buildPhotoGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columnCount = _getColumnCount(constraints.maxWidth);

        return RefreshIndicator(
          onRefresh: _loadPhotos,

          child: GridView.builder(
            physics: const AlwaysScrollableScrollPhysics(),

            padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),

            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columnCount,

              crossAxisSpacing: 12,

              mainAxisSpacing: 12,
            ),

            itemCount: _photos.length,

            itemBuilder: (context, index) {
              final photo = _photos[index];

              return PhotoCard(
                photo: photo,

                onDelete: _isLoading ? null : () => _deletePhoto(photo),
              );
            },
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_isSessionValid) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return AppScaffold(
      title: 'My Photos',

      actions: [
        IconButton(
          tooltip: 'Refresh Photos',

          onPressed: _isLoading ? null : _loadPhotos,

          icon: const Icon(Icons.refresh),
        ),
      ],

      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),

          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,

            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),

                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    Text(
                      'Photo Gallery',

                      style: Theme.of(context).textTheme.headlineSmall,
                    ),

                    const SizedBox(height: 8),

                    Text(
                      '${_photos.length} '
                      '${_photos.length == 1 ? 'photo' : 'photos'} saved locally',

                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),

              if (_isLoading && _photos.isNotEmpty)
                const LinearProgressIndicator(),

              Expanded(
                child: _isLoading && _photos.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : _photos.isEmpty
                    ? _buildEmptyState()
                    : _buildPhotoGrid(),
              ),
            ],
          ),
        ),
      ),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: _isLoading ? null : _takePhoto,

        icon: _isLoading
            ? const SizedBox(
                width: 20,
                height: 20,

                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.camera_alt),

        label: Text(_isLoading ? 'Please wait...' : 'Take Photo'),
      ),
    );
  }
}
