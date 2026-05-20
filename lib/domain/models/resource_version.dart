class ResourceVersion {
  final String resourceVersion;
  final DateTime? lastDecompressTime;
  final bool decompressCompleted;

  ResourceVersion({
    this.resourceVersion = '0.0.0',
    this.lastDecompressTime,
    this.decompressCompleted = false,
  });

  bool get isValidVersion {
    final parts = resourceVersion.split('.');
    if (parts.length != 3) return false;
    return parts.every((p) => int.tryParse(p) != null);
  }

  ResourceVersion copyWith({
    String? resourceVersion,
    DateTime? lastDecompressTime,
    bool? decompressCompleted,
  }) {
    return ResourceVersion(
      resourceVersion: resourceVersion ?? this.resourceVersion,
      lastDecompressTime: lastDecompressTime ?? this.lastDecompressTime,
      decompressCompleted: decompressCompleted ?? this.decompressCompleted,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'resourceVersion': resourceVersion,
      'lastDecompressTime': lastDecompressTime?.toIso8601String(),
      'decompressCompleted': decompressCompleted,
    };
  }

  factory ResourceVersion.fromMap(Map<String, dynamic> map) {
    return ResourceVersion(
      resourceVersion: map['resourceVersion'] as String? ?? '0.0.0',
      lastDecompressTime: map['lastDecompressTime'] != null
          ? DateTime.tryParse(map['lastDecompressTime'] as String)
          : null,
      decompressCompleted: map['decompressCompleted'] as bool? ?? false,
    );
  }
}
