import 'package:flutter/material.dart';
import '../models/manga.dart';
import '../services/library_service.dart';
import '../theme.dart';

enum ReadingMode { page, scroll }

class ReaderScreen extends StatefulWidget {
  final MangaEntry manga;
  final int? initialChapterIndex;
  final bool restorePos;

  const ReaderScreen({
    super.key,
    required this.manga,
    this.initialChapterIndex,
    this.restorePos = true,
  });

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  List<Chapter> _chapters = [];
  int _chapterIdx = 0;
  int _pageIdx = 0;
  ReadingMode _mode = ReadingMode.page;
  bool _showOverlay = true;
  bool _loading = true;

  PageController? _pageController;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _loadChapters();
  }

  @override
  void dispose() {
    _pageController?.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadChapters() async {
    final chapters = await LibraryService.scanChapters(widget.manga.path);
    if (!mounted) return;

    var startCh = widget.initialChapterIndex ?? 0;
    var startPg = 0;

    if (widget.initialChapterIndex == null && widget.restorePos && chapters.isNotEmpty) {
      final pos = await LibraryService.loadReadingPosition(widget.manga.name);
      final savedCh = pos['chapter'] as String;
      final savedPg = pos['page'] as int;
      final foundIdx = chapters.indexWhere((c) => c.name == savedCh);
      if (foundIdx >= 0) {
        startCh = foundIdx;
        startPg = savedPg.clamp(0, chapters[foundIdx].pages.length - 1);
      }
    }

    if (chapters.isNotEmpty) {
      startCh = startCh.clamp(0, chapters.length - 1);
    }

    _pageController?.dispose();
    _pageController = PageController(initialPage: startPg);

    if (!mounted) return;
    setState(() {
      _chapters = chapters;
      _chapterIdx = startCh;
      _pageIdx = startPg;
      _loading = false;
    });
  }

  void _savePos() {
    if (_chapters.isEmpty) return;
    LibraryService.saveReadingPosition(
      mangaName: widget.manga.name,
      chapterName: _chapters[_chapterIdx].name,
      page: _pageIdx,
    );
  }

  void _openChapter(int idx, {int page = 0}) {
    if (idx < 0 || idx >= _chapters.length) return;
    final ch = _chapters[idx];
    final clampedPage = page.clamp(0, ch.pages.length - 1);

    _pageController?.dispose();
    _pageController = PageController(initialPage: clampedPage);
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }

    setState(() {
      _chapterIdx = idx;
      _pageIdx = clampedPage;
    });
    _savePos();
  }

  void _nextPage() {
    if (_chapters.isEmpty) return;
    final total = _chapters[_chapterIdx].pages.length;
    if (_pageIdx < total - 1) {
      final next = _pageIdx + 1;
      if (_mode == ReadingMode.page && _pageController?.hasClients == true) {
        _pageController!.jumpToPage(next);
      } else {
        setState(() => _pageIdx = next);
        _savePos();
      }
    } else if (_chapterIdx < _chapters.length - 1) {
      _openChapter(_chapterIdx + 1, page: 0);
    }
  }

  void _prevPage() {
    if (_chapters.isEmpty) return;
    if (_pageIdx > 0) {
      final prev = _pageIdx - 1;
      if (_mode == ReadingMode.page && _pageController?.hasClients == true) {
        _pageController!.jumpToPage(prev);
      } else {
        setState(() => _pageIdx = prev);
        _savePos();
      }
    } else if (_chapterIdx > 0) {
      final prevLen = _chapters[_chapterIdx - 1].pages.length;
      _openChapter(_chapterIdx - 1, page: prevLen - 1);
    }
  }

  void _toggleMode() {
    setState(() {
      _mode = _mode == ReadingMode.page ? ReadingMode.scroll : ReadingMode.page;
      if (_mode == ReadingMode.page) {
        _pageController?.dispose();
        _pageController = PageController(initialPage: _pageIdx);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_chapters.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.manga.name)),
        body: const Center(
          child: Text('No readable chapters found.', style: TextStyle(color: AppTheme.fgMuted)),
        ),
      );
    }

    final currentChapter = _chapters[_chapterIdx];
    final totalPages = currentChapter.pages.length;

    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: Stack(
        children: [
          Positioned.fill(
            child: _mode == ReadingMode.page
                ? _buildPageView(currentChapter)
                : _buildScrollView(currentChapter),
          ),
          if (_showOverlay) ...[
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                color: AppTheme.bgBar.withValues(alpha: 0.92),
                child: SafeArea(
                  bottom: false,
                  child: SizedBox(
                    height: 54,
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.arrow_back, color: AppTheme.fg),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.manga.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: AppTheme.fg,
                                ),
                              ),
                              Text(
                                '${currentChapter.name} • ${_pageIdx + 1}/$totalPages',
                                style: const TextStyle(fontSize: 11, color: AppTheme.fgMuted),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: Icon(
                            _mode == ReadingMode.page
                                ? Icons.view_day_outlined
                                : Icons.menu_book_outlined,
                            color: AppTheme.fg,
                          ),
                          tooltip: _mode == ReadingMode.page
                              ? 'Switch to Scroll Mode'
                              : 'Switch to Page Mode',
                          onPressed: _toggleMode,
                        ),
                        IconButton(
                          icon: const Icon(Icons.list, color: AppTheme.fg),
                          tooltip: 'Chapters',
                          onPressed: _openChapterPicker,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                color: AppTheme.bgBar.withValues(alpha: 0.92),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.skip_previous, color: AppTheme.fg),
                          tooltip: 'Previous Chapter',
                          onPressed: _chapterIdx > 0
                              ? () => _openChapter(_chapterIdx - 1)
                              : null,
                        ),
                        IconButton(
                          icon: const Icon(Icons.chevron_left, color: AppTheme.fg),
                          tooltip: 'Previous Page',
                          onPressed: _prevPage,
                        ),
                        Expanded(
                          child: Text(
                            'Page ${_pageIdx + 1} of $totalPages',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12, color: AppTheme.fgMuted),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.chevron_right, color: AppTheme.fg),
                          tooltip: 'Next Page',
                          onPressed: _nextPage,
                        ),
                        IconButton(
                          icon: const Icon(Icons.skip_next, color: AppTheme.fg),
                          tooltip: 'Next Chapter',
                          onPressed: _chapterIdx < _chapters.length - 1
                              ? () => _openChapter(_chapterIdx + 1)
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPageView(Chapter chapter) {
    return GestureDetector(
      onTapUp: (details) {
        final w = MediaQuery.of(context).size.width;
        final x = details.localPosition.dx;
        if (x < w * 0.25) {
          _prevPage();
        } else if (x > w * 0.75) {
          _nextPage();
        } else {
          setState(() => _showOverlay = !_showOverlay);
        }
      },
      child: PageView.builder(
        controller: _pageController,
        itemCount: chapter.pages.length,
        onPageChanged: (idx) {
          setState(() => _pageIdx = idx);
          _savePos();
        },
        itemBuilder: (_, idx) {
          return InteractiveViewer(
            minScale: 1.0,
            maxScale: 4.0,
            child: Center(
              child: Image.file(
                chapter.pages[idx],
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Text(
                  'Failed to load page',
                  style: TextStyle(color: AppTheme.fgMuted),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildScrollView(Chapter chapter) {
    return GestureDetector(
      onTap: () => setState(() => _showOverlay = !_showOverlay),
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.symmetric(vertical: 60),
        itemCount: chapter.pages.length + 1,
        itemBuilder: (_, idx) {
          if (idx == chapter.pages.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
              child: _chapterIdx < _chapters.length - 1
                  ? ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () => _openChapter(_chapterIdx + 1),
                      child: Text('Next: ${_chapters[_chapterIdx + 1].name}'),
                    )
                  : const Center(
                      child: Text(
                        'End of downloaded chapters',
                        style: TextStyle(color: AppTheme.fgMuted),
                      ),
                    ),
            );
          }
          return Image.file(
            chapter.pages[idx],
            fit: BoxFit.fitWidth,
            errorBuilder: (_, _, _) => const SizedBox(
              height: 120,
              child: Center(
                child: Text('Failed to load page', style: TextStyle(color: AppTheme.fgMuted)),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openChapterPicker() async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.bgBar,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        maxChildSize: 0.9,
        builder: (_, controller) => Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'Chapters',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.fg),
              ),
            ),
            const Divider(color: AppTheme.border, height: 1),
            Expanded(
              child: ListView.builder(
                controller: controller,
                itemCount: _chapters.length,
                itemBuilder: (_, i) {
                  final ch = _chapters[i];
                  final selected = i == _chapterIdx;
                  return ListTile(
                    selected: selected,
                    selectedTileColor: AppTheme.accent.withValues(alpha: 0.15),
                    title: Text(
                      ch.name,
                      style: TextStyle(
                        color: selected ? AppTheme.accent : AppTheme.fg,
                        fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                    trailing: Text(
                      '${ch.pages.length}p',
                      style: const TextStyle(color: AppTheme.fgMuted, fontSize: 12),
                    ),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      _openChapter(i);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
