class Photo {
  final String id;
  final String filePath;
  final DateTime createdAt;
  final String userId;

  const Photo({
    required this.id,
    required this.filePath,
    required this.createdAt,
    required this.userId,
  });
}
