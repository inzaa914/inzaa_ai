import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../models/scene_plan.dart';
import '../models/video_format.dart';

class ProjectCheckpoint {
  const ProjectCheckpoint({
    required this.projectId,
    required this.format,
    required this.scenes,
  });

  final String projectId;
  final VideoFormat format;
  final List<ScenePlan> scenes;

  Map<String, dynamic> toJson() => {
        'projectId': projectId,
        'format': format.name,
        'scenes': scenes.map((s) => s.toJson()).toList(),
      };

  factory ProjectCheckpoint.fromJson(Map<String, dynamic> json) {
    return ProjectCheckpoint(
      projectId: json['projectId'] as String,
      format: VideoFormat.values.firstWhere(
        (f) => f.name == json['format'],
        orElse: () => VideoFormat.shortVertical,
      ),
      scenes: (json['scenes'] as List)
          .map((e) => ScenePlan.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }
}

class ProjectCheckpointStore {
  String computeProjectId(String script, VideoFormat format) {
    final digest = sha256.convert(utf8.encode('${format.name}::${script.trim()}'));
    return digest.toString().substring(0, 16);
  }

  File _fileFor(String rootDir, String projectId) =>
      File(p.join(rootDir, projectId, 'checkpoint.json'));

  Future<ProjectCheckpoint?> load(String rootDir, String projectId) async {
    final file = _fileFor(rootDir, projectId);
    if (!await file.exists()) return null;
    try {
      final map = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return ProjectCheckpoint.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  Future<void> save(String rootDir, ProjectCheckpoint checkpoint) async {
    final file = _fileFor(rootDir, checkpoint.projectId);
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(checkpoint.toJson()), flush: true);
  }
}
