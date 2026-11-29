import 'dart:io';

import 'package:flutter/material.dart';
import '../services/download_service.dart';
import '../theme.dart';

class DownloadScreen extends StatefulWidget {
  final Directory libraryDir;

  const DownloadScreen({super.key, required this.libraryDir});

  @override
  State<DownloadScreen> createState() => _DownloadScreenState();
}

class _DownloadScreenState extends State<DownloadScreen> {
  final _nameCtrl = TextEditingController();
  final _urlCtrl = TextEditingController();
  final _startCtrl = TextEditingController();
  final _endCtrl = TextEditingController();
  final _logCtrl = ScrollController();

  final List<String> _logs = [];
  bool _running = false;
  bool _cancelled = false;
  int _current = 0;
  int _total = 0;
  DownloadService? _service;

  @override
  void dispose() {
    _cancelled = true;
    _service?.dispose();
    _nameCtrl.dispose();
    _urlCtrl.dispose();
    _startCtrl.dispose();
    _endCtrl.dispose();
    _logCtrl.dispose();
    super.dispose();
  }

  void _appendLog(String msg) {
    if (!mounted) return;
    setState(() {
      _logs.add(msg);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_logCtrl.hasClients) {
        _logCtrl.jumpTo(_logCtrl.position.maxScrollExtent);
      }
    });
  }

  Future<void> _startDownload() async {
    final name = sanitizeFolderName(_nameCtrl.text);
    final url = _urlCtrl.text.trim();

    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid http:// or https:// series URL.')),
      );
      return;
    }

    double? start;
    double? end;
    if (_startCtrl.text.trim().isNotEmpty) {
      start = double.tryParse(_startCtrl.text.trim());
      if (start == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Start chapter must be a number.')),
        );
        return;
      }
    }
    if (_endCtrl.text.trim().isNotEmpty) {
      end = double.tryParse(_endCtrl.text.trim());
      if (end == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('End chapter must be a number.')),
        );
        return;
      }
    }

    final targetDir = Directory('${widget.libraryDir.path}${Platform.pathSeparator}$name');

    setState(() {
      _running = true;
      _cancelled = false;
      _current = 0;
      _total = 0;
      _logs.clear();
    });

    final service = DownloadService(referer: url);
    _service = service;

    try {
      final count = await service.downloadSeries(
        seriesUrl: url,
        outputDir: targetDir,
        start: start,
        end: end,
        isCancelled: () => _cancelled,
        onProgress: (cur, tot, msg) {
          if (!mounted) return;
          setState(() {
            _current = cur;
            _total = tot;
          });
          _appendLog(msg);
        },
      );

      if (!mounted) return;
      _appendLog('Finished! Processed $count chapters into ${targetDir.path}');
      setState(() => _running = false);

      if (count > 0 && !_cancelled && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Downloaded $count chapters for $name')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      _appendLog('ERROR: $e');
      setState(() => _running = false);
    } finally {
      service.dispose();
      _service = null;
    }
  }

  void _cancelDownload() {
    setState(() => _cancelled = true);
    _appendLog('Cancelling after current batch...');
  }

  @override
  Widget build(BuildContext context) {
    final progressValue = _total > 0 ? (_current / _total).clamp(0.0, 1.0) : null;

    return Scaffold(
      appBar: AppBar(title: const Text('Download Manga')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _nameCtrl,
              enabled: !_running,
              decoration: const InputDecoration(
                labelText: 'Manga Name',
                hintText: 'e.g. D.Gray-man',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _urlCtrl,
              enabled: !_running,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Series URL',
                hintText: 'https://...',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _startCtrl,
                    enabled: !_running,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Start Chapter (optional)',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _endCtrl,
                    enabled: !_running,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'End Chapter (optional)',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Saves to: ${widget.libraryDir.path}/<Manga Name>/chapter <N>/',
              style: const TextStyle(fontSize: 11, color: AppTheme.fgMuted),
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 14),
            if (_running || _total > 0) ...[
              LinearProgressIndicator(value: _running && _total == 0 ? null : progressValue),
              const SizedBox(height: 6),
              if (_total > 0)
                Text(
                  '$_current / $_total chapters',
                  style: const TextStyle(fontSize: 12, color: AppTheme.fgMuted),
                ),
              const SizedBox(height: 8),
            ],
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.bgCard,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppTheme.border),
                ),
                child: _logs.isEmpty
                    ? const Text(
                        'Download progress will appear here.',
                        style: TextStyle(color: AppTheme.fgMuted, fontSize: 12),
                      )
                    : ListView.builder(
                        controller: _logCtrl,
                        itemCount: _logs.length,
                        itemBuilder: (_, i) => Text(
                          _logs[i],
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            color: AppTheme.fg,
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (_running)
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.danger,
                        side: const BorderSide(color: AppTheme.danger),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: _cancelDownload,
                      child: const Text('Cancel'),
                    ),
                  )
                else ...[
                  if (_current > 0)
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.fg,
                          side: const BorderSide(color: AppTheme.border),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: () => Navigator.of(context).pop(sanitizeFolderName(_nameCtrl.text)),
                        child: const Text('Open in Reader'),
                      ),
                    ),
                  if (_current > 0) const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: _startDownload,
                      icon: const Icon(Icons.download),
                      label: const Text('Start Download'),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
