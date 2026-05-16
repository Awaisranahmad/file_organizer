// lib/models/rule.dart
import 'package:flutter/foundation.dart';

class Rule {
  final String id;
  final String name;
  final List<String> extensions;
  final double maxSizeMB;
  final String destinationPath;
  final String? largeDestinationPath;
  final String action;
  final bool enabled; // ← NEW: rule on/off

  Rule({
    required this.id,
    required this.name,
    required this.extensions,
    required this.maxSizeMB,
    required this.destinationPath,
    this.largeDestinationPath,
    this.action = 'move',
    this.enabled = true, // default enabled
  });

  Rule copyWith({
    String? id,
    String? name,
    List<String>? extensions,
    double? maxSizeMB,
    String? destinationPath,
    String? largeDestinationPath,
    String? action,
    bool? enabled,
    bool clearLargeDestination = false,
  }) {
    return Rule(
      id: id ?? this.id,
      name: name ?? this.name,
      extensions: extensions ?? this.extensions,
      maxSizeMB: maxSizeMB ?? this.maxSizeMB,
      destinationPath: destinationPath ?? this.destinationPath,
      largeDestinationPath: clearLargeDestination
          ? null
          : (largeDestinationPath ?? this.largeDestinationPath),
      action: action ?? this.action,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'extensions': extensions,
      'maxSizeMB': maxSizeMB,
      'destinationPath': destinationPath,
      'largeDestinationPath': largeDestinationPath,
      'action': action,
      'enabled': enabled,
    };
  }

  factory Rule.fromJson(Map<String, dynamic> json) {
    return Rule(
      id: json['id'] as String? ?? UniqueKey().toString(),
      name: json['name'] as String? ?? 'Unnamed Rule',
      extensions: (json['extensions'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      maxSizeMB: (json['maxSizeMB'] as num?)?.toDouble() ?? 0.0,
      destinationPath: json['destinationPath'] as String? ?? '',
      largeDestinationPath: json['largeDestinationPath'] as String?,
      action: json['action'] as String? ?? 'move',
      enabled: json['enabled'] as bool? ?? true,
    );
  }

  @override
  String toString() {
    return 'Rule(id: $id, name: $name, enabled: $enabled, extensions: $extensions, ...)';
  }
}
