import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'models.dart';

class PhotoCard extends StatelessWidget {
  final Photo photo;
  final VoidCallback? onDelete;

  const PhotoCard({super.key, required this.photo, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Image.file(
              File(photo.filePath),
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) {
                return const Center(child: Icon(Icons.broken_image));
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    DateFormat('MMM dd, yyyy HH:mm').format(photo.createdAt),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                IconButton(
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete, color: Colors.red),
                  tooltip: 'Delete Photo',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
