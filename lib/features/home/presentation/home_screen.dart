import 'dart:async';

import 'package:flutter/material.dart';

import '../../catalog/domain/models/home_group.dart';
import '../../catalog/domain/models/video.dart';
import '../../catalog/domain/repositories/catalog_repository.dart';
import '../../categories/presentation/categories_screen.dart';
import '../../details/presentation/video_details_screen.dart';
import '../../history/domain/content_history_key.dart';
import '../../history/domain/models/watch_progress.dart';
import '../../history/domain/repositories/watch_history_repository.dart';
import '../../history/presentation/watch_history_screen.dart';
import '../../playback/domain/repositories/playback_repository.dart';
import '../../search/presentation/search_screen.dart';

final class HomeScreen extends StatefulWidget {
  const HomeScreen({
    required this.catalogRepository,
    required this.playbackRepository,
    required this.watchHistoryRepository,
    super.key,
  });

  final CatalogRepository catalogRepository;
  final PlaybackRepository playbackRepository;
  final WatchHistoryRepository watchHistoryRepository;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

final class _HomeScreenState extends State<HomeScreen> {
  List<Video> _banners = const [];
  List<Video> _newVideos = const [];
  List<HomeGroup> _groups = const [];
  final Map<String, int> _groupPages = {};
  final Set<String> _loadingGroups = {};
  final Set<String> _exhaustedGroups = {};
  List<_ContinueItem> _continueWatching = const [];
  Object? _error;
  bool _loading = true;
  int _selectedTab = 0;
  int _historyRevision = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final results = await Future.wait<Object>([
        widget.catalogRepository.getBanners(),
        widget.catalogRepository.getNewVideos(),
        widget.catalogRepository.getHomeGroups(),
        _loadContinueWatching(),
      ]);
      if (!mounted) return;
      setState(() {
        _banners = results[0] as List<Video>;
        _newVideos = results[1] as List<Video>;
        _groups = results[2] as List<HomeGroup>;
        _groupPages.clear();
        _loadingGroups.clear();
        _exhaustedGroups.clear();
        _continueWatching = results[3] as List<_ContinueItem>;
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

  Future<void> _loadMoreGroup(String groupId) async {
    final group = _groups.where((item) => item.id == groupId).firstOrNull;
    if (group == null ||
        !group.hasPagination ||
        _loadingGroups.contains(groupId) ||
        _exhaustedGroups.contains(groupId)) {
      return;
    }
    setState(() => _loadingGroups.add(groupId));
    const pageSize = 12;
    final page = _groupPages[groupId] ?? 1;
    try {
      final results = await widget.catalogRepository.getGroupPage(
        groupId: groupId,
        page: page,
        itemsPerPage: pageSize,
      );
      if (!mounted) return;
      final existingIds = group.videos.map((video) => video.id).toSet();
      final additions = results
          .where((video) => existingIds.add(video.id))
          .toList(growable: false);
      setState(() {
        _loadingGroups.remove(groupId);
        _groupPages[groupId] = page + 1;
        if (results.length < pageSize || additions.isEmpty) {
          _exhaustedGroups.add(groupId);
        }
        _groups = [
          for (final item in _groups)
            if (item.id == groupId)
              HomeGroup(
                id: item.id,
                title: item.title,
                hasPagination: item.hasPagination,
                videos: [...item.videos, ...additions],
              )
            else
              item,
        ];
      });
    } catch (_) {
      if (mounted) setState(() => _loadingGroups.remove(groupId));
    }
  }

  Future<List<_ContinueItem>> _loadContinueWatching() async {
    final progress = await widget.watchHistoryRepository.getContinueWatching();
    final items = await Future.wait(
      progress.take(30).map((item) async {
        try {
          final video = await widget.catalogRepository.getVideo(item.videoId);
          return _ContinueItem(video, item);
        } catch (_) {
          return null;
        }
      }),
    );
    final unique = <String, _ContinueItem>{};
    for (final item in items.whereType<_ContinueItem>()) {
      unique.putIfAbsent(contentHistoryKey(item.video), () => item);
    }
    return unique.values.take(10).toList(growable: false);
  }

  void _openDetails(Video video) {
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => VideoDetailsScreen(
              initialVideo: video,
              catalogRepository: widget.catalogRepository,
              playbackRepository: widget.playbackRepository,
              watchHistoryRepository: widget.watchHistoryRepository,
            ),
          ),
        )
        .then((_) => _refreshContinueWatching());
  }

  Future<void> _refreshContinueWatching() async {
    final items = await _loadContinueWatching();
    if (mounted) setState(() => _continueWatching = items);
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: PopScope(
      canPop: _selectedTab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selectedTab != 0) {
          setState(() => _selectedTab = 0);
          unawaited(_refreshContinueWatching());
        }
      },
      child: Scaffold(
        body: IndexedStack(
          index: _selectedTab,
          children: [
            _homeTab(),
            CategoriesScreen(
              catalogRepository: widget.catalogRepository,
              playbackRepository: widget.playbackRepository,
              watchHistoryRepository: widget.watchHistoryRepository,
            ),
            SearchScreen(
              catalogRepository: widget.catalogRepository,
              playbackRepository: widget.playbackRepository,
              watchHistoryRepository: widget.watchHistoryRepository,
            ),
            WatchHistoryScreen(
              key: ValueKey(_historyRevision),
              catalogRepository: widget.catalogRepository,
              playbackRepository: widget.playbackRepository,
              watchHistoryRepository: widget.watchHistoryRepository,
            ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          height: 68,
          selectedIndex: _selectedTab,
          onDestinationSelected: (index) {
            if (index == _selectedTab) return;
            setState(() {
              _selectedTab = index;
              if (index == 3) _historyRevision++;
            });
            if (index == 0) unawaited(_refreshContinueWatching());
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'الرئيسية',
            ),
            NavigationDestination(
              icon: Icon(Icons.category_outlined),
              selectedIcon: Icon(Icons.category_rounded),
              label: 'التصنيفات',
            ),
            NavigationDestination(
              icon: Icon(Icons.search_rounded),
              label: 'البحث',
            ),
            NavigationDestination(
              icon: Icon(Icons.history_rounded),
              label: 'السجل',
            ),
          ],
        ),
      ),
    ),
  );

  Widget _homeTab() => SafeArea(
    bottom: false,
    child: _loading
        ? const _HomeLoading()
        : _error != null
        ? _HomeError(error: _error!, retry: _load)
        : RefreshIndicator(
            onRefresh: _load,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(child: _HomeHeader()),
                if (_banners.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _HeroBanner(videos: _banners, onPlay: _openDetails),
                  ),
                if (_continueWatching.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _ContinueSection(
                      items: _continueWatching,
                      onPlay: _openDetails,
                    ),
                  ),
                if (_newVideos.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _VideoSection(
                      title: 'أضيف حديثاً',
                      videos: _newVideos,
                      onPlay: _openDetails,
                    ),
                  ),
                ..._groups
                    .where((group) => group.videos.isNotEmpty)
                    .map(
                      (group) => SliverToBoxAdapter(
                        child: _VideoSection(
                          title: group.title,
                          videos: group.videos,
                          onPlay: _openDetails,
                          hasMore:
                              group.hasPagination &&
                              !_exhaustedGroups.contains(group.id),
                          loadingMore: _loadingGroups.contains(group.id),
                          onLoadMore: () => unawaited(_loadMoreGroup(group.id)),
                        ),
                      ),
                    ),
                const SliverToBoxAdapter(child: SizedBox(height: 32)),
              ],
            ),
          ),
  );
}

final class _HomeHeader extends StatelessWidget {
  const _HomeHeader();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
    child: Row(
      children: [
        const Text(
          'CINEMANA',
          textDirection: TextDirection.ltr,
          style: TextStyle(
            color: Color(0xffe50914),
            fontSize: 23,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.2,
          ),
        ),
      ],
    ),
  );
}

final class _HeroBanner extends StatefulWidget {
  const _HeroBanner({required this.videos, required this.onPlay});
  final List<Video> videos;
  final ValueChanged<Video> onPlay;

  @override
  State<_HeroBanner> createState() => _HeroBannerState();
}

final class _HeroBannerState extends State<_HeroBanner> {
  int _page = 0;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(
        height: 224,
        child: PageView.builder(
          itemCount: widget.videos.length,
          onPageChanged: (value) => setState(() => _page = value),
          itemBuilder: (context, index) {
            final video = widget.videos[index];
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: GestureDetector(
                onTap: () => widget.onPlay(video),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _NetworkArtwork(url: video.imageUrl),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Color(0xe6101014)],
                            stops: [0.25, 1],
                          ),
                        ),
                      ),
                      Positioned(
                        right: 18,
                        left: 18,
                        bottom: 16,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    video.titleFor('ar'),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    [
                                      if (video.year != null) '${video.year}',
                                    ].join('  •  '),
                                    textDirection: TextDirection.ltr,
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: .78),
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(color: Colors.white24),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.star_rounded,
                                    color: Color(0xffffc107),
                                    size: 22,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    (video.rating ?? 0).toStringAsFixed(1),
                                    textDirection: TextDirection.ltr,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 9),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(
          widget.videos.length.clamp(0, 8),
          (index) => AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: index == _page ? 20 : 6,
            height: 6,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: index == _page ? const Color(0xffe50914) : Colors.white24,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
        ),
      ),
    ],
  );
}

final class _VideoSection extends StatelessWidget {
  const _VideoSection({
    required this.title,
    required this.videos,
    required this.onPlay,
    this.hasMore = false,
    this.loadingMore = false,
    this.onLoadMore,
  });
  final String title;
  final List<Video> videos;
  final ValueChanged<Video> onPlay;
  final bool hasMore;
  final bool loadingMore;
  final VoidCallback? onLoadMore;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            title,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 218,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            itemCount: videos.length + (loadingMore ? 1 : 0),
            separatorBuilder: (_, _) => const SizedBox(width: 11),
            itemBuilder: (_, index) {
              if (index == videos.length) {
                return const SizedBox(
                  width: 48,
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (hasMore && index >= videos.length - 3) {
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => onLoadMore?.call(),
                );
              }
              return _VideoCard(
                video: videos[index],
                onTap: () => onPlay(videos[index]),
              );
            },
          ),
        ),
      ],
    ),
  );
}

final class _VideoCard extends StatelessWidget {
  const _VideoCard({required this.video, required this.onTap});
  final Video video;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 128,
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _NetworkArtwork(url: video.thumbnailUrl ?? video.imageUrl),
                  if ((video.rating ?? 0) > 0)
                    Positioned(
                      top: 7,
                      left: 7,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black87,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          child: Text(
                            '★ ${video.rating}',
                            style: const TextStyle(fontSize: 11),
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
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    ),
  );
}

final class _ContinueSection extends StatelessWidget {
  const _ContinueSection({required this.items, required this.onPlay});
  final List<_ContinueItem> items;
  final ValueChanged<Video> onPlay;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'متابعة المشاهدة',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 126,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 11),
            itemBuilder: (_, index) {
              final item = items[index];
              return SizedBox(
                width: 202,
                child: InkWell(
                  onTap: () => onPlay(item.video),
                  borderRadius: BorderRadius.circular(12),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _NetworkArtwork(url: item.video.imageUrl),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Colors.black87],
                            ),
                          ),
                        ),
                        Positioned(
                          right: 10,
                          left: 10,
                          bottom: 11,
                          child: Text(
                            item.video.titleFor('ar'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: LinearProgressIndicator(
                            value: item.progress.fraction,
                            minHeight: 3,
                            backgroundColor: Colors.white24,
                          ),
                        ),
                        const Center(
                          child: Icon(Icons.play_circle_fill_rounded, size: 38),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}

final class _NetworkArtwork extends StatelessWidget {
  const _NetworkArtwork({required this.url});
  final Uri? url;

  @override
  Widget build(BuildContext context) => url == null
      ? const _ArtworkFallback()
      : Image.network(
          url.toString(),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const _ArtworkFallback(),
          loadingBuilder: (_, child, progress) =>
              progress == null ? child : const _ArtworkFallback(),
        );
}

final class _ArtworkFallback extends StatelessWidget {
  const _ArtworkFallback();
  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xff24242b),
    child: Center(
      child: Icon(Icons.movie_outlined, color: Colors.white24, size: 38),
    ),
  );
}

final class _HomeLoading extends StatelessWidget {
  const _HomeLoading();
  @override
  Widget build(BuildContext context) => const Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircularProgressIndicator(),
        SizedBox(height: 14),
        Text('جاري تحميل الصفحة الرئيسية...'),
      ],
    ),
  );
}

final class _HomeError extends StatelessWidget {
  const _HomeError({required this.error, required this.retry});
  final Object error;
  final Future<void> Function() retry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.wifi_off_rounded, size: 50),
          const SizedBox(height: 12),
          const Text('تعذر تحميل الصفحة الرئيسية'),
          const SizedBox(height: 7),
          Text('$error', textAlign: TextAlign.center, maxLines: 3),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: retry,
            icon: const Icon(Icons.refresh),
            label: const Text('إعادة المحاولة'),
          ),
        ],
      ),
    ),
  );
}

final class _ContinueItem {
  const _ContinueItem(this.video, this.progress);
  final Video video;
  final WatchProgress progress;
}
