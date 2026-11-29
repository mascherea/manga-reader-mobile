import 'dart:io';

import 'package:flutter/material.dart';
import '../models/manga.dart';
import '../services/library_service.dart';
import '../theme.dart';
import 'download_screen.dart';
import 'reader_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  Directory? _libraryDir;
  List<MangaEntry> _mangas = [];
  bool _loading = true;
  bool _needsPublicStoragePrompt = false;

  @override
  void initState() {
    super.initState();
    _initLibrary();
  }

  Future<void> _initLibrary() async {
    setState(() => _loading = true);
    if (Platform.isAndroid) {
      final hasAccess = await LibraryService.hasPublicStorageAccess();
      if (!hasAccess) {
        await LibraryService.requestPublicStorageAccess();
      }
      _needsPublicStoragePrompt = !(await LibraryService.hasPublicStorageAccess());
    }
    await _refreshLibrary();
  }

  Future<void> _refreshLibrary() async {
    setState(() => _loading = true);
    final dir = await LibraryService.getLibraryDir();
    final entries = await LibraryService.scanLibrary(dir);
    if (!mounted) return;
    setState(() {
      _libraryDir = dir;
      _mangas = entries;
      _loading = false;
    });
  }

  Future<void> _grantPublicStorage() async {
    final granted = await LibraryService.requestPublicStorageAccess();
    if (!mounted) return;
    setState(() => _needsPublicStoragePrompt = !granted);
    await _refreshLibrary();
    if (!granted && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Allow "All files access" in settings so folders appear in Internal Storage/MangaReader/library'),
        ),
      );
    }
  }

  Future<void> _openDownload() async {
    final dir = _libraryDir ?? await LibraryService.getLibraryDir();
    if (!mounted) return;
    final downloadedManga = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => DownloadScreen(libraryDir: dir),
      ),
    );
    await _refreshLibrary();
    if (downloadedManga != null && mounted) {
      final idx = _mangas.indexWhere(
        (m) => m.name.toLowerCase() == downloadedManga.toLowerCase(),
      );
      if (idx >= 0) {
        _openReader(_mangas[idx], restorePos: false);
      }
    }
  }

  Future<void> _openReader(MangaEntry entry, {bool restorePos = true}) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ReaderScreen(manga: entry, restorePos: restorePos),
      ),
    );
    await _refreshLibrary();
  }

  Future<void> _confirmDeleteManga(MangaEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Manga'),
        content: Text(
          'Remove "${entry.name}" and all downloaded chapters from:\n\n${entry.path.path}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await LibraryService.deleteManga(entry);
      await _refreshLibrary();
    }
  }

  Future<void> _showChapterManager(MangaEntry entry) async {
    final chapters = await LibraryService.scanChapters(entry.path);
    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.bgBar,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (_, controller) => StatefulBuilder(
          builder: (ctx, setSheetState) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.name,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.fg,
                            ),
                          ),
                          Text(
                            entry.path.path,
                            style: const TextStyle(fontSize: 11, color: AppTheme.fgMuted),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_forever, color: AppTheme.danger),
                      tooltip: 'Delete entire manga',
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        await _confirmDeleteManga(entry);
                      },
                    ),
                  ],
                ),
              ),
              const Divider(color: AppTheme.border, height: 1),
              Expanded(
                child: chapters.isEmpty
                    ? const Center(
                        child: Text('No chapters left.', style: TextStyle(color: AppTheme.fgMuted)),
                      )
                    : ListView.builder(
                        controller: controller,
                        itemCount: chapters.length,
                        itemBuilder: (_, i) {
                          final ch = chapters[i];
                          return ListTile(
                            title: Text(ch.name, style: const TextStyle(color: AppTheme.fg)),
                            subtitle: Text(
                              '${ch.pages.length} pages',
                              style: const TextStyle(color: AppTheme.fgMuted, fontSize: 12),
                            ),
                            onTap: () {
                              Navigator.of(ctx).pop();
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => ReaderScreen(
                                    manga: entry,
                                    initialChapterIndex: i,
                                    restorePos: false,
                                  ),
                                ),
                              );
                            },
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline, color: AppTheme.danger),
                              onPressed: () async {
                                await LibraryService.deleteChapter(entry.path, ch.name);
                                chapters.removeAt(i);
                                setSheetState(() {});
                                _refreshLibrary();
                              },
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showFolderDialog() async {
    final controller = TextEditingController(text: _libraryDir?.path ?? '');
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Library Folder'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Manga is stored in:\n<Library Folder>/<Manga Name>/chapter <N>/001.jpg',
              style: TextStyle(color: AppTheme.fgMuted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              decoration: const InputDecoration(
                labelText: 'Folder Path',
                hintText: LibraryService.androidPublicRoot,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await LibraryService.setCustomLibraryPath(null);
              if (ctx.mounted) Navigator.of(ctx).pop();
              await _refreshLibrary();
            },
            child: const Text('Reset Default'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accent),
            onPressed: () async {
              await LibraryService.setCustomLibraryPath(controller.text);
              if (ctx.mounted) Navigator.of(ctx).pop();
              await _refreshLibrary();
            },
            child: const Text('Save', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Manga Library'),
        actions: [
          IconButton(
            icon: const Icon(Icons.folder_open),
            tooltip: 'Library Folder',
            onPressed: _showFolderDialog,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: _refreshLibrary,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openDownload,
        icon: const Icon(Icons.download),
        label: const Text('Download'),
      ),
      body: Column(
        children: [
          if (_needsPublicStoragePrompt)
            Container(
              width: double.infinity,
              color: AppTheme.bgCard,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  const Icon(Icons.folder_shared, color: AppTheme.accent, size: 20),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Grant file access so manga folders save to Internal Storage/MangaReader/library',
                      style: TextStyle(fontSize: 12, color: AppTheme.fg),
                    ),
                  ),
                  TextButton(
                    onPressed: _grantPublicStorage,
                    child: const Text('Allow'),
                  ),
                ],
              ),
            ),
          if (_libraryDir != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: const BoxDecoration(
                color: AppTheme.bgBar,
                border: Border(bottom: BorderSide(color: AppTheme.border)),
              ),
              child: Text(
                'Folder: ${_libraryDir!.path}',
                style: const TextStyle(fontSize: 11, color: AppTheme.fgMuted),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _mangas.isEmpty
                    ? _buildEmptyState()
                    : _buildGrid(),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.menu_book_rounded, size: 64, color: AppTheme.fgMuted),
            const SizedBox(height: 16),
            const Text(
              'Your Library is Empty',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.fg),
            ),
            const SizedBox(height: 8),
            const Text(
              'Download any manga series using the button below to save chapters into organized folders.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.fgMuted),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.accent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
              onPressed: _openDownload,
              icon: const Icon(Icons.download),
              label: const Text('Download Manga'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGrid() {
    return RefreshIndicator(
      onRefresh: _refreshLibrary,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cols = (constraints.maxWidth / 170).floor().clamp(2, 5);
          return GridView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 84),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 0.62,
            ),
            itemCount: _mangas.length,
            itemBuilder: (_, idx) {
              final entry = _mangas[idx];
              return _MangaCard(
                entry: entry,
                onRead: () => _openReader(entry, restorePos: true),
                onManageChapters: () => _showChapterManager(entry),
                onDelete: () => _confirmDeleteManga(entry),
              );
            },
          );
        },
      ),
    );
  }
}

class _MangaCard extends StatelessWidget {
  final MangaEntry entry;
  final VoidCallback onRead;
  final VoidCallback onManageChapters;
  final VoidCallback onDelete;

  const _MangaCard({
    required this.entry,
    required this.onRead,
    required this.onManageChapters,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onRead,
        onLongPress: onManageChapters,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Container(
                color: AppTheme.bgCtrl,
                child: entry.coverPath != null
                    ? Image.file(
                        entry.coverPath!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Center(
                          child: Icon(Icons.broken_image, color: AppTheme.fgMuted),
                        ),
                      )
                    : const Center(
                        child: Icon(Icons.book, color: AppTheme.fgMuted, size: 40),
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
              child: Text(
                entry.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: AppTheme.fg,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                '${entry.chapterCount} chapters',
                style: const TextStyle(fontSize: 11, color: AppTheme.fgMuted),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 30,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.accent,
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        onPressed: onRead,
                        child: const Text('Read', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 30,
                    height: 30,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      iconSize: 18,
                      tooltip: 'Chapters & Folders',
                      icon: const Icon(Icons.list, color: AppTheme.fgMuted),
                      onPressed: onManageChapters,
                    ),
                  ),
                  SizedBox(
                    width: 30,
                    height: 30,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      iconSize: 18,
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline, color: AppTheme.danger),
                      onPressed: onDelete,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
