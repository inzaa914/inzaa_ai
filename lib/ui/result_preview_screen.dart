import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:video_player/video_player.dart';

import '../services/platform_bridge.dart';
import '../services/video_pipeline.dart';

class ResultPreviewScreen extends StatefulWidget {
  const ResultPreviewScreen({super.key, required this.result});

  final PipelineResult result;

  @override
  State<ResultPreviewScreen> createState() => _ResultPreviewScreenState();
}

class _ResultPreviewScreenState extends State<ResultPreviewScreen> {
  final _platform = PlatformBridge();
  late final VideoPlayerController _controller;

  bool _ready = false;
  bool _saving = false;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.file(File(widget.result.localMp4Path))
      ..initialize().then((_) {
        if (!mounted) return;
        setState(() => _ready = true);
        _controller.play();
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _saveToGallery() async {
    if (_saving || _saved) return;
    setState(() => _saving = true);
    try {
      final displayName =
          'INZAA_${DateTime.now().millisecondsSinceEpoch}_${p.basename(widget.result.localMp4Path)}';
      await _platform.saveVideoToGallery(
        localPath: widget.result.localMp4Path,
        displayName: displayName,
      );
      await _platform.showCompletionNotification(
        title: 'INZAA AI video saved',
        body: 'Saved $displayName to Movies/INZAA_AI',
      );
      if (!mounted) return;
      for (final d in const ['clips', 'media']) { final dir = Directory(p.join(p.dirname(widget.result.localMp4Path), d)); if (await dir.exists()) { try { await dir.delete(recursive: true); } catch (_) {} } } setState(() => _saved = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved to Gallery (Movies/INZAA_AI)')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Save failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Preview Video')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Center(
                child: _ready
                    ? AspectRatio(
                        aspectRatio: _controller.value.aspectRatio,
                        child: VideoPlayer(_controller),
                      )
                    : const CircularProgressIndicator(),
              ),
            ),
            const SizedBox(height: 12),
            if (_ready)
              OutlinedButton(
                onPressed: () {
                  setState(() {
                    _controller.value.isPlaying
                        ? _controller.pause()
                        : _controller.play();
                  });
                },
                child: Text(_controller.value.isPlaying ? 'Pause' : 'Play'),
              ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: (_saving || _saved) ? null : _saveToGallery,
              icon: Icon(_saved ? Icons.check_circle : Icons.save_alt),
              label: Text(
                _saved
                    ? 'Saved to Gallery'
                    : (_saving ? 'Saving...' : 'Save to Gallery'),
              ),
            ),
            if (widget.result.attributions.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Media Credits',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              ...widget.result.attributions.take(5).map(
                    (line) => Text(
                      line,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}
