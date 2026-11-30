import 'dart:convert';

/// Represents a custom user playlist of songs stored locally in Hive
class Playlist {
  final String id;
  final String name;
  final String description;
  final String? coverPath;
  final List<String> songIds;
  final DateTime createdAt;
  final DateTime updatedAt;

  Playlist({
    required this.id,
    required this.name,
    this.description = '',
    this.coverPath,
    List<String>? songIds,
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : songIds = songIds != null ? List.unmodifiable(songIds) : const [],
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  int get songCount => songIds.length;

  bool containsSong(String songId) => songIds.contains(songId);

  Playlist copyWith({
    String? id,
    String? name,
    String? description,
    String? coverPath,
    bool clearCoverPath = false,
    List<String>? songIds,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Playlist(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      coverPath: clearCoverPath ? null : (coverPath ?? this.coverPath),
      songIds: songIds ?? this.songIds,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'coverPath': coverPath,
      'songIds': songIds,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory Playlist.fromMap(Map<dynamic, dynamic> map) {
    return Playlist(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? 'Untitled Playlist',
      description: map['description']?.toString() ?? '',
      coverPath: map['coverPath']?.toString(),
      songIds: (map['songIds'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      createdAt: map['createdAt'] != null ? DateTime.tryParse(map['createdAt'].toString()) ?? DateTime.now() : DateTime.now(),
      updatedAt: map['updatedAt'] != null ? DateTime.tryParse(map['updatedAt'].toString()) ?? DateTime.now() : DateTime.now(),
    );
  }

  String toJson() => json.encode(toMap());

  factory Playlist.fromJson(String source) => Playlist.fromMap(json.decode(source));

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Playlist && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'Playlist(id: $id, name: $name, songCount: $songCount)';
  }
}
