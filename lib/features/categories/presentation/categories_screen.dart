import 'dart:async';

import 'package:flutter/material.dart';

import '../../catalog/domain/models/category.dart';
import '../../catalog/domain/models/video.dart';
import '../../catalog/domain/repositories/catalog_repository.dart';
import '../../details/presentation/video_details_screen.dart';
import '../../history/domain/repositories/watch_history_repository.dart';
import '../../playback/domain/repositories/playback_repository.dart';

final class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({
    required this.catalogRepository,
    required this.playbackRepository,
    required this.watchHistoryRepository,
    super.key,
  });

  final CatalogRepository catalogRepository;
  final PlaybackRepository playbackRepository;
  final WatchHistoryRepository watchHistoryRepository;

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

final class _CategoriesScreenState extends State<CategoriesScreen> {
  List<Category> _categories = const [];
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load({bool refresh = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final categories = await widget.catalogRepository.getCategories(
        refresh: refresh,
      );
      if (!mounted) return;
      setState(() {
        _categories = categories.where((item) => item.id.isNotEmpty).toList();
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  void _open(Category category) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CategoryVideosScreen(
          category: category,
          catalogRepository: widget.catalogRepository,
          playbackRepository: widget.playbackRepository,
          watchHistoryRepository: widget.watchHistoryRepository,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(title: const Text('التصنيفات')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _CategoryMessage(
              icon: Icons.wifi_off_rounded,
              title: 'تعذر تحميل التصنيفات',
              action: FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('إعادة المحاولة'),
              ),
            )
          : RefreshIndicator(
              onRefresh: () => _load(refresh: true),
              child: GridView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 230,
                  mainAxisExtent: 145,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                ),
                itemCount: _categories.length,
                itemBuilder: (_, index) {
                  final category = _categories[index];
                  return _CategoryCard(
                    category: category,
                    onTap: () => _open(category),
                  );
                },
              ),
            ),
    ),
  );
}

final class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.category, required this.onTap});
  final Category category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xff1b1b21),
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _NetworkImage(url: category.imageUrl ?? category.thumbnailUrl),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black12, Colors.black87],
              ),
            ),
          ),
          PositionedDirectional(
            start: 14,
            end: 14,
            bottom: 13,
            child: Text(
              category.arabicTitle.isNotEmpty
                  ? category.arabicTitle
                  : category.englishTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    ),
  );
}

final class CategoryVideosScreen extends StatefulWidget {
  const CategoryVideosScreen({
    required this.category,
    required this.catalogRepository,
    required this.playbackRepository,
    required this.watchHistoryRepository,
    super.key,
  });

  final Category category;
  final CatalogRepository catalogRepository;
  final PlaybackRepository playbackRepository;
  final WatchHistoryRepository watchHistoryRepository;

  @override
  State<CategoryVideosScreen> createState() => _CategoryVideosScreenState();
}

final class _CategoryVideosScreenState extends State<CategoryVideosScreen> {
  static const _pageSize = 20;
  final _scrollController = ScrollController();
  List<Video> _videos = const [];
  int _page = 1;
  String _videoKind = '1';
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    unawaited(_load());
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.extentAfter < 450) unawaited(_loadMore());
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _page = 1;
      _hasMore = true;
    });
    try {
      final videos = await _request(1);
      if (!mounted) return;
      setState(() {
        _videos = videos;
        _hasMore = videos.length >= _pageSize;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    final nextPage = _page + 1;
    try {
      final videos = await _request(nextPage);
      if (!mounted) return;
      final merged = <String, Video>{
        for (final video in _videos) video.id: video,
        for (final video in videos) video.id: video,
      };
      setState(() {
        _videos = merged.values.toList(growable: false);
        _page = nextPage;
        _hasMore = videos.length >= _pageSize;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تعذر تحميل المزيد')));
    }
  }

  Future<List<Video>> _request(int page) => widget.catalogRepository.getVideos(
    VideoQuery(
      categoryId: widget.category.id,
      videoKind: _videoKind,
      page: page,
      itemsPerPage: _pageSize,
    ),
  );

  void _changeKind(String kind) {
    if (_videoKind == kind) return;
    setState(() {
      _videoKind = kind;
      _videos = const [];
    });
    unawaited(_load());
  }

  void _open(Video video) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => VideoDetailsScreen(
          initialVideo: video,
          catalogRepository: widget.catalogRepository,
          playbackRepository: widget.playbackRepository,
          watchHistoryRepository: widget.watchHistoryRepository,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(title: Text(_title(widget.category))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: '1',
                  icon: Icon(Icons.movie_outlined),
                  label: Text('أفلام'),
                ),
                ButtonSegment(
                  value: '2',
                  icon: Icon(Icons.tv_outlined),
                  label: Text('مسلسلات'),
                ),
              ],
              selected: {_videoKind},
              onSelectionChanged: (value) => _changeKind(value.first),
              showSelectedIcon: false,
            ),
          ),
          Expanded(child: _body()),
        ],
      ),
    ),
  );

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return _CategoryMessage(
        icon: Icons.wifi_off_rounded,
        title: 'تعذر تحميل محتوى التصنيف',
        action: FilledButton.icon(
          onPressed: _load,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('إعادة المحاولة'),
        ),
      );
    }
    if (_videos.isEmpty) {
      return const _CategoryMessage(
        icon: Icons.video_library_outlined,
        title: 'لا يوجد محتوى ضمن هذا القسم',
      );
    }
    return GridView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 210,
        childAspectRatio: .61,
        mainAxisSpacing: 14,
        crossAxisSpacing: 12,
      ),
      itemCount: _videos.length + (_loadingMore ? 1 : 0),
      itemBuilder: (_, index) {
        if (index == _videos.length) {
          return const Center(child: CircularProgressIndicator());
        }
        final video = _videos[index];
        return _VideoCard(video: video, onTap: () => _open(video));
      },
    );
  }

  static String _title(Category category) => category.arabicTitle.isNotEmpty
      ? category.arabicTitle
      : category.englishTitle;
}

final class _VideoCard extends StatelessWidget {
  const _VideoCard({required this.video, required this.onTap});
  final Video video;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              fit: StackFit.expand,
              children: [
                _NetworkImage(url: video.thumbnailUrl ?? video.imageUrl),
                if ((video.rating ?? 0) > 0)
                  PositionedDirectional(
                    top: 8,
                    start: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '★ ${video.rating!.toStringAsFixed(1)}',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          color: Color(0xffffc857),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 7),
        Text(
          video.titleFor('ar'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        if (video.year != null)
          Text(
            '${video.year}',
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
      ],
    ),
  );
}

final class _NetworkImage extends StatelessWidget {
  const _NetworkImage({required this.url});
  final Uri? url;

  @override
  Widget build(BuildContext context) => url == null
      ? const ColoredBox(
          color: Color(0xff23232a),
          child: Center(child: Icon(Icons.movie_outlined, size: 38)),
        )
      : Image.network(
          url.toString(),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const ColoredBox(
            color: Color(0xff23232a),
            child: Center(child: Icon(Icons.broken_image_outlined, size: 34)),
          ),
        );
}

final class _CategoryMessage extends StatelessWidget {
  const _CategoryMessage({
    required this.icon,
    required this.title,
    this.action,
  });
  final IconData icon;
  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 54, color: Colors.white38),
          const SizedBox(height: 14),
          Text(title, textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: 18), action!],
        ],
      ),
    ),
  );
}
