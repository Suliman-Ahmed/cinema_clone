import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../catalog/domain/models/home_group.dart';
import '../../catalog/domain/models/category.dart';
import '../../catalog/domain/models/video.dart';
import '../../catalog/domain/repositories/catalog_repository.dart';
import '../../details/domain/season_group.dart';
import '../../history/domain/models/watch_progress.dart';
import '../../history/domain/repositories/watch_history_repository.dart';
import '../../playback/domain/repositories/playback_repository.dart';
import '../../playback/presentation/sample_video_player_screen.dart';
import 'tv_video_details_screen.dart';

final class TvHomeScreen extends StatefulWidget {
  const TvHomeScreen({
    required this.catalogRepository,
    required this.playbackRepository,
    required this.watchHistoryRepository,
    super.key,
  });

  final CatalogRepository catalogRepository;
  final PlaybackRepository playbackRepository;
  final WatchHistoryRepository watchHistoryRepository;

  @override
  State<TvHomeScreen> createState() => _TvHomeScreenState();
}

final class _TvHomeScreenState extends State<TvHomeScreen> {
  final ScrollController _homeScrollController = ScrollController();
  final _TvRowFocusCoordinator _rowFocusCoordinator = _TvRowFocusCoordinator();
  final FocusNode _navigationHomeFocusNode = FocusNode(
    debugLabel: 'tv-navigation-home',
  );
  final FocusNode _sectionEntryFocusNode = FocusNode(
    debugLabel: 'tv-section-entry',
  );
  List<Video> _banners = const [];
  List<Video> _latestSeries = const [];
  List<Video> _newVideos = const [];
  List<HomeGroup> _groups = const [];
  final Map<String, int> _groupPages = {};
  final Set<String> _loadingGroups = {};
  final Set<String> _exhaustedGroups = {};
  List<_TvWatchItem> _continueWatching = const [];
  List<_TvWatchItem> _watchHistory = const [];
  _TvSection _section = _TvSection.home;
  Object? _error;
  bool _loading = true;
  bool _exitDialogVisible = false;
  bool _initialHeroFocusRequested = false;
  bool _heroScrollInProgress = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _homeScrollController.dispose();
    _navigationHomeFocusNode.dispose();
    _sectionEntryFocusNode.dispose();
    super.dispose();
  }

  Future<void> _handleBack() async {
    if (_section != _TvSection.home) {
      _selectSection(_TvSection.home);
      return;
    }
    if (_exitDialogVisible) return;
    _exitDialogVisible = true;
    final shouldExit = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.power_settings_new_rounded, size: 38),
        title: const Text('الخروج من Cinemana؟'),
        content: const Text('هل تريد بالفعل إغلاق التطبيق؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('خروج'),
          ),
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
        ],
      ),
    );
    _exitDialogVisible = false;
    if (shouldExit == true) await SystemNavigator.pop();
  }

  void _selectSection(_TvSection section) {
    if (_section != section) setState(() => _section = section);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (section == _TvSection.home) {
        _showHero();
        _rowFocusCoordinator.requestHeroFocus();
      } else {
        _sectionEntryFocusNode.requestFocus();
      }
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await Future.wait<Object>([
        widget.catalogRepository.getBanners(),
        widget.catalogRepository.getVideos(
          const VideoQuery(videoKind: '2', itemsPerPage: 18),
        ),
        widget.catalogRepository.getNewVideos(),
        widget.catalogRepository.getHomeGroups(),
        _loadWatchItems(),
      ]);
      if (!mounted) return;
      setState(() {
        _banners = result[0] as List<Video>;
        _latestSeries = result[1] as List<Video>;
        _newVideos = result[2] as List<Video>;
        _groups = result[3] as List<HomeGroup>;
        _groupPages.clear();
        _loadingGroups.clear();
        _exhaustedGroups.clear();
        final watchItems = result[4] as List<_TvWatchItem>;
        _watchHistory = watchItems;
        _continueWatching = watchItems
            .where((item) => item.progress.fraction < .90)
            .toList(growable: false);
        _loading = false;
      });
      if (!_initialHeroFocusRequested) {
        _initialHeroFocusRequested = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _showHero();
          _rowFocusCoordinator.requestHeroFocus();
        });
      }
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

  Future<List<_TvWatchItem>> _loadWatchItems() async {
    final progress = await widget.watchHistoryRepository.getHistory();
    final resolved = await Future.wait(
      progress.take(30).map((item) async {
        try {
          return _TvWatchItem(
            await widget.catalogRepository.getVideo(item.videoId),
            item,
          );
        } catch (_) {
          return null;
        }
      }),
    );
    return resolved.whereType<_TvWatchItem>().toList(growable: false);
  }

  Future<void> _refreshWatchItems() async {
    final items = await _loadWatchItems();
    if (!mounted) return;
    setState(() {
      _watchHistory = items;
      _continueWatching = items
          .where((item) => item.progress.fraction < .90)
          .toList(growable: false);
    });
  }

  Future<void> _open(Video video) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TvVideoDetailsScreen(
          initialVideo: video,
          catalogRepository: widget.catalogRepository,
          playbackRepository: widget.playbackRepository,
          watchHistoryRepository: widget.watchHistoryRepository,
        ),
      ),
    );
    await _refreshWatchItems();
  }

  Future<void> _play(Video initialVideo) async {
    try {
      final video = await widget.catalogRepository.getVideo(initialVideo.id);
      var playable = video;
      if (video.kind == 2) {
        final rootId = video.rootSeriesId != null && video.rootSeriesId != '0'
            ? video.rootSeriesId!
            : video.id;
        final seasons = groupEpisodesBySeason(
          await widget.catalogRepository.getSeason(rootId),
        );
        if (seasons.isNotEmpty && seasons.first.episodes.isNotEmpty) {
          playable = seasons.first.episodes.first;
        }
      }
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SampleVideoPlayerScreen(
            video: playable,
            catalogRepository: widget.catalogRepository,
            playbackRepository: widget.playbackRepository,
            watchHistoryRepository: widget.watchHistoryRepository,
            isTv: true,
          ),
        ),
      );
      await _refreshWatchItems();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تعذر تشغيل الفيديو')));
    }
  }

  Future<void> _resume(Video savedVideo) async {
    try {
      final exactEpisode = await widget.catalogRepository.getVideo(
        savedVideo.id,
        refresh: true,
      );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SampleVideoPlayerScreen(
            video: exactEpisode,
            catalogRepository: widget.catalogRepository,
            playbackRepository: widget.playbackRepository,
            watchHistoryRepository: widget.watchHistoryRepository,
            isTv: true,
          ),
        ),
      );
      await _refreshWatchItems();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تعذر استئناف هذه الحلقة')));
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: PopScope(
      canPop: false,
      onPopInvokedWithResult: (_, _) => unawaited(_handleBack()),
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(child: _selectedPage()),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: _TvSideNavigation(
                homeFocusNode: _navigationHomeFocusNode,
                selected: _section,
                onSelected: _selectSection,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _selectedPage() {
    switch (_section) {
      case _TvSection.home:
        return _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? _TvError(retry: _load)
            : _content();
      case _TvSection.search:
        return _TvSearchPage(
          catalogRepository: widget.catalogRepository,
          entryFocusNode: _sectionEntryFocusNode,
          navigationFocusNode: _navigationHomeFocusNode,
          open: _open,
        );
      case _TvSection.categories:
        return _TvCategoriesPage(
          catalogRepository: widget.catalogRepository,
          entryFocusNode: _sectionEntryFocusNode,
          navigationFocusNode: _navigationHomeFocusNode,
          openVideo: _open,
        );
      case _TvSection.history:
        return _TvHistoryPage(
          items: _watchHistory,
          entryFocusNode: _sectionEntryFocusNode,
          navigationFocusNode: _navigationHomeFocusNode,
          open: _open,
        );
      case _TvSection.profile:
        return _TvProfilePage(entryFocusNode: _sectionEntryFocusNode);
    }
  }

  Widget _content() {
    final rows = <_TvHomeRowData>[
      if (_latestSeries.isNotEmpty)
        _TvHomeRowData('أحدث المسلسلات', _latestSeries),
      if (_continueWatching.isNotEmpty)
        _TvHomeRowData(
          'متابعة المشاهدة',
          _continueWatching.map((item) => item.video).toList(),
          open: _resume,
          progress: {
            for (final item in _continueWatching)
              item.video.id: item.progress.fraction,
          },
        ),
      if (_newVideos.isNotEmpty) _TvHomeRowData('أضيف حديثاً', _newVideos),
      ..._groups
          .where((group) => group.videos.isNotEmpty)
          .map(
            (group) => _TvHomeRowData(
              group.title,
              group.videos,
              hasMore:
                  group.hasPagination && !_exhaustedGroups.contains(group.id),
              loadingMore: _loadingGroups.contains(group.id),
              onLoadMore: () => unawaited(_loadMoreGroup(group.id)),
            ),
          ),
    ];
    return CustomScrollView(
      controller: _homeScrollController,
      slivers: [
        if (_banners.isNotEmpty)
          SliverToBoxAdapter(
            child: _TvHeroCarousel(
              videos: _banners,
              play: _play,
              open: _open,
              onRefresh: _load,
              openNavigation: _navigationHomeFocusNode.requestFocus,
              focusCoordinator: _rowFocusCoordinator,
              showHero: _showHero,
            ),
          ),
        ...rows.indexed.map(
          (entry) => SliverToBoxAdapter(
            key: ValueKey('tv-home-row-${entry.$1}-${entry.$2.title}'),
            child: _TvRow(
              title: entry.$2.title,
              videos: entry.$2.videos,
              progress: entry.$2.progress,
              rowIndex: entry.$1,
              focusCoordinator: _rowFocusCoordinator,
              navigationFocusNode: _navigationHomeFocusNode,
              open: entry.$2.open ?? _open,
              hasMore: entry.$2.hasMore,
              loadingMore: entry.$2.loadingMore,
              onLoadMore: entry.$2.onLoadMore,
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 48)),
      ],
    );
  }

  void _showHero() {
    if (_heroScrollInProgress ||
        !_homeScrollController.hasClients ||
        _homeScrollController.offset == 0) {
      return;
    }
    _heroScrollInProgress = true;
    unawaited(
      _homeScrollController
          .animateTo(
            0,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          )
          .whenComplete(() => _heroScrollInProgress = false),
    );
  }
}

enum _TvSection { home, search, categories, history, profile }

final class _TvWatchItem {
  const _TvWatchItem(this.video, this.progress);
  final Video video;
  final WatchProgress progress;
}

final class _TvHomeRowData {
  const _TvHomeRowData(
    this.title,
    this.videos, {
    this.progress = const {},
    this.open,
    this.hasMore = false,
    this.loadingMore = false,
    this.onLoadMore,
  });

  final String title;
  final List<Video> videos;
  final Map<String, double> progress;
  final ValueChanged<Video>? open;
  final bool hasMore;
  final bool loadingMore;
  final VoidCallback? onLoadMore;
}

final class _TvRowFocusCoordinator {
  final Map<int, List<FocusNode>> _rows = {};
  FocusNode? _heroFocusNode;

  void registerHero(FocusNode node) {
    _heroFocusNode = node;
  }

  void unregisterHero(FocusNode node) {
    if (identical(_heroFocusNode, node)) _heroFocusNode = null;
  }

  bool requestHeroFocus() {
    final heroFocusNode = _heroFocusNode;
    if (heroFocusNode == null) return false;
    heroFocusNode.requestFocus();
    return true;
  }

  void register(int rowIndex, List<FocusNode> nodes) {
    _rows[rowIndex] = nodes;
  }

  void unregister(int rowIndex, List<FocusNode> nodes) {
    if (identical(_rows[rowIndex], nodes)) _rows.remove(rowIndex);
  }

  bool move({
    required int fromRow,
    required int cardIndex,
    required int direction,
  }) {
    if (fromRow == 0 && direction < 0) {
      return requestHeroFocus();
    }
    final nodes = _rows[fromRow + direction];
    if (nodes == null || nodes.isEmpty) return false;
    final preferredIndex = cardIndex.clamp(0, nodes.length - 1);
    final attachedNodes = nodes.indexed
        .where((entry) => entry.$2.context != null && entry.$2.canRequestFocus)
        .toList(growable: false);
    if (attachedNodes.isEmpty) return false;
    attachedNodes.sort(
      (a, b) => (a.$1 - preferredIndex).abs().compareTo(
        (b.$1 - preferredIndex).abs(),
      ),
    );
    final targetNode = attachedNodes.first.$2;
    final targetContext = targetNode.context!;
    targetNode.requestFocus();
    unawaited(
      Scrollable.ensureVisible(
        targetContext,
        alignment: .5,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      ).then((_) {
        if (targetNode.context != null && targetNode.canRequestFocus) {
          targetNode.requestFocus();
        }
      }),
    );
    return true;
  }
}

final class _TvSideNavigation extends StatefulWidget {
  const _TvSideNavigation({
    required this.homeFocusNode,
    required this.selected,
    required this.onSelected,
  });
  final FocusNode homeFocusNode;
  final _TvSection selected;
  final ValueChanged<_TvSection> onSelected;

  @override
  State<_TvSideNavigation> createState() => _TvSideNavigationState();
}

final class _TvSideNavigationState extends State<_TvSideNavigation> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Focus(
      canRequestFocus: false,
      onFocusChange: (focused) => setState(() => _expanded = focused),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: _expanded ? 238 : 76,
        margin: const EdgeInsets.symmetric(vertical: 18),
        decoration: BoxDecoration(
          color: _expanded ? const Color(0xf5111116) : const Color(0xb8111116),
          borderRadius: const BorderRadiusDirectional.horizontal(
            end: Radius.circular(16),
          ),
          boxShadow: _expanded
              ? const [BoxShadow(color: Colors.black54, blurRadius: 24)]
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _TvNavigationItem(
              focusNode: widget.homeFocusNode,
              icon: Icons.home_rounded,
              label: 'الرئيسية',
              selected: widget.selected == _TvSection.home,
              expanded: _expanded,
              onPressed: () => widget.onSelected(_TvSection.home),
            ),
            _TvNavigationItem(
              icon: Icons.search_rounded,
              label: 'البحث',
              selected: widget.selected == _TvSection.search,
              expanded: _expanded,
              onPressed: () => widget.onSelected(_TvSection.search),
            ),
            _TvNavigationItem(
              icon: Icons.grid_view_rounded,
              label: 'التصنيفات',
              selected: widget.selected == _TvSection.categories,
              expanded: _expanded,
              onPressed: () => widget.onSelected(_TvSection.categories),
            ),
            _TvNavigationItem(
              icon: Icons.history_rounded,
              label: 'سجل المشاهدة',
              selected: widget.selected == _TvSection.history,
              expanded: _expanded,
              onPressed: () => widget.onSelected(_TvSection.history),
            ),
            _TvNavigationItem(
              icon: Icons.person_rounded,
              label: 'الملف الشخصي',
              selected: widget.selected == _TvSection.profile,
              expanded: _expanded,
              onPressed: () => widget.onSelected(_TvSection.profile),
            ),
          ],
        ),
      ),
    ),
  );
}

final class _TvNavigationItem extends StatefulWidget {
  const _TvNavigationItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.expanded,
    required this.onPressed,
    this.focusNode,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final bool expanded;
  final VoidCallback onPressed;
  final FocusNode? focusNode;

  @override
  State<_TvNavigationItem> createState() => _TvNavigationItemState();
}

final class _TvNavigationItemState extends State<_TvNavigationItem> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    child: Material(
      color: _focused
          ? Colors.white
          : widget.selected
          ? Colors.white12
          : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        focusNode: widget.focusNode,
        onFocusChange: (focused) => setState(() => _focused = focused),
        onTap: widget.onPressed,
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          height: 52,
          child: Row(
            children: [
              SizedBox(
                width: 58,
                child: Icon(
                  widget.icon,
                  size: 28,
                  color: _focused ? Colors.black : Colors.white,
                ),
              ),
              if (widget.expanded)
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    style: TextStyle(
                      color: _focused ? Colors.black : Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

final class _TvCategoriesPage extends StatefulWidget {
  const _TvCategoriesPage({
    required this.catalogRepository,
    required this.entryFocusNode,
    required this.navigationFocusNode,
    required this.openVideo,
  });

  final CatalogRepository catalogRepository;
  final FocusNode entryFocusNode;
  final FocusNode navigationFocusNode;
  final ValueChanged<Video> openVideo;

  @override
  State<_TvCategoriesPage> createState() => _TvCategoriesPageState();
}

final class _TvCategoriesPageState extends State<_TvCategoriesPage> {
  static List<Category>? _cachedAvailableCategories;

  List<Category> _categories = const [];
  List<FocusNode> _focusNodes = const [];
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    final cachedCategories = _cachedAvailableCategories;
    if (cachedCategories == null) {
      unawaited(_load());
    } else {
      _categories = cachedCategories;
      _focusNodes = _createFocusNodes(cachedCategories.length);
      _loading = false;
      _requestInitialFocus();
    }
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
      _disposeFocusNodes();
      final candidates = categories
          .where((category) => category.id.isNotEmpty)
          .toList(growable: false);
      final filtered = <Category>[];
      const batchSize = 8;
      for (var start = 0; start < candidates.length; start += batchSize) {
        final end = (start + batchSize).clamp(0, candidates.length);
        final batch = candidates.sublist(start, end);
        final availability = await Future.wait(batch.map(_hasCategoryContent));
        if (!mounted) return;
        for (var index = 0; index < batch.length; index++) {
          if (availability[index]) filtered.add(batch[index]);
        }
      }
      _cachedAvailableCategories = List.unmodifiable(filtered);
      setState(() {
        _categories = filtered;
        _focusNodes = _createFocusNodes(filtered.length);
        _loading = false;
      });
      _requestInitialFocus();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<bool> _hasCategoryContent(Category category) async {
    try {
      final results = await Future.wait([
        widget.catalogRepository.getVideos(
          VideoQuery(categoryId: category.id, videoKind: '1', itemsPerPage: 1),
        ),
        widget.catalogRepository.getVideos(
          VideoQuery(categoryId: category.id, videoKind: '2', itemsPerPage: 1),
        ),
      ]);
      return results.any((videos) => videos.isNotEmpty);
    } catch (_) {
      return true;
    }
  }

  List<FocusNode> _createFocusNodes(int length) => [
    for (var index = 0; index < length; index++)
      index == 0
          ? widget.entryFocusNode
          : FocusNode(debugLabel: 'tv-category-$index'),
  ];

  void _requestInitialFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _focusNodes.isNotEmpty) {
        _focusNodes.first.requestFocus();
      }
    });
  }

  void _disposeFocusNodes() {
    for (final node in _focusNodes) {
      if (!identical(node, widget.entryFocusNode)) node.dispose();
    }
  }

  void _openCategory(Category category) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _TvCategoryVideosPage(
          category: category,
          catalogRepository: widget.catalogRepository,
          openVideo: widget.openVideo,
        ),
      ),
    );
  }

  KeyEventResult _handleCategoryKey(int index, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowRight && index % 3 == 0) {
      widget.navigationFocusNode.requestFocus();
      return KeyEventResult.handled;
    }
    final targetIndex = switch (key) {
      LogicalKeyboardKey.arrowLeft when index % 3 < 2 => index + 1,
      LogicalKeyboardKey.arrowRight when index % 3 > 0 => index - 1,
      LogicalKeyboardKey.arrowUp => index - 3,
      LogicalKeyboardKey.arrowDown => index + 3,
      _ => -1,
    };
    if (targetIndex < 0 || targetIndex >= _focusNodes.length) {
      return KeyEventResult.handled;
    }
    final targetNode = _focusNodes[targetIndex];
    targetNode.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final targetContext = targetNode.context;
      if (targetContext == null) return;
      unawaited(
        Scrollable.ensureVisible(
          targetContext,
          alignment: .5,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        ).then((_) {
          if (targetNode.context != null && targetNode.canRequestFocus) {
            targetNode.requestFocus();
          }
        }),
      );
    });
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _disposeFocusNodes();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(110, 45, 55, 30),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1380),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'التصنيفات',
                style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 24),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                    ? Center(
                        child: FilledButton.icon(
                          focusNode: widget.entryFocusNode,
                          onPressed: _load,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('إعادة المحاولة'),
                        ),
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.only(bottom: 24),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              mainAxisExtent: 190,
                              mainAxisSpacing: 18,
                              crossAxisSpacing: 18,
                            ),
                        itemCount: _categories.length,
                        itemBuilder: (context, index) => _TvCategoryCard(
                          category: _categories[index],
                          focusNode: _focusNodes[index],
                          onTap: () => _openCategory(_categories[index]),
                          onKeyEvent: (event) =>
                              _handleCategoryKey(index, event),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

final class _TvCategoryCard extends StatefulWidget {
  const _TvCategoryCard({
    required this.category,
    required this.focusNode,
    required this.onKeyEvent,
    required this.onTap,
  });

  final Category category;
  final FocusNode focusNode;
  final KeyEventResult Function(KeyEvent event) onKeyEvent;
  final VoidCallback onTap;

  @override
  State<_TvCategoryCard> createState() => _TvCategoryCardState();
}

final class _TvCategoryCardState extends State<_TvCategoryCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Focus(
    onKeyEvent: (_, event) {
      if (event is KeyDownEvent && _isTvActivateKey(event.logicalKey)) {
        widget.onTap();
        return KeyEventResult.handled;
      }
      return widget.onKeyEvent(event);
    },
    child: AnimatedScale(
      scale: _focused ? 1.035 : 1,
      duration: const Duration(milliseconds: 140),
      child: Material(
        color: const Color(0xff1b1b21),
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          focusNode: widget.focusNode,
          onFocusChange: (focused) => setState(() => _focused = focused),
          onTap: widget.onTap,
          focusColor: Colors.transparent,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _TvImage(
                url: widget.category.imageUrl ?? widget.category.thumbnailUrl,
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black12, Colors.black87],
                  ),
                ),
              ),
              if (_focused)
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.white, width: 4),
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              PositionedDirectional(
                start: 18,
                end: 18,
                bottom: 16,
                child: Text(
                  widget.category.arabicTitle.isNotEmpty
                      ? widget.category.arabicTitle
                      : widget.category.englishTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

final class _TvCategoryVideosPage extends StatefulWidget {
  const _TvCategoryVideosPage({
    required this.category,
    required this.catalogRepository,
    required this.openVideo,
  });

  final Category category;
  final CatalogRepository catalogRepository;
  final ValueChanged<Video> openVideo;

  @override
  State<_TvCategoryVideosPage> createState() => _TvCategoryVideosPageState();
}

final class _TvCategoryVideosPageState extends State<_TvCategoryVideosPage> {
  static const _columns = 6;
  static const _pageSize = 18;

  final FocusNode _moviesFocusNode = FocusNode(
    debugLabel: 'tv-category-movies',
  );
  final FocusNode _seriesFocusNode = FocusNode(
    debugLabel: 'tv-category-series',
  );
  final Map<String, List<Video>> _cachedVideos = {};
  final Map<String, int> _pages = {};
  final Map<String, bool> _hasMoreByKind = {};
  List<FocusNode> _videoFocusNodes = const [];
  String _kind = '1';
  bool _loading = true;
  bool _loadingMore = false;
  Object? _error;

  List<Video> get _videos => _cachedVideos[_kind] ?? const [];
  bool get _hasMore => _hasMoreByKind[_kind] ?? true;
  FocusNode get _activeSwitchFocusNode =>
      _kind == '1' ? _moviesFocusNode : _seriesFocusNode;

  @override
  void initState() {
    super.initState();
    unawaited(_loadKind(_kind));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _moviesFocusNode.requestFocus();
    });
  }

  Future<void> _loadKind(String kind) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final videos = await _request(kind, 1);
      if (!mounted || kind != _kind) return;
      _disposeVideoFocusNodes();
      setState(() {
        _cachedVideos[kind] = _unique(videos);
        _pages[kind] = 1;
        _hasMoreByKind[kind] = videos.length >= _pageSize;
        _videoFocusNodes = _createVideoFocusNodes(_videos.length);
        _loading = false;
      });
    } catch (error) {
      if (!mounted || kind != _kind) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<List<Video>> _request(String kind, int page) =>
      widget.catalogRepository.getVideos(
        VideoQuery(
          categoryId: widget.category.id,
          videoKind: kind,
          itemsPerPage: _pageSize,
          page: page,
        ),
      );

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    final kind = _kind;
    final nextPage = (_pages[kind] ?? 1) + 1;
    setState(() => _loadingMore = true);
    try {
      final results = await _request(kind, nextPage);
      if (!mounted || kind != _kind) return;
      final oldLength = _videos.length;
      final merged = _unique([..._videos, ...results]);
      setState(() {
        _cachedVideos[kind] = merged;
        _pages[kind] = nextPage;
        _hasMoreByKind[kind] =
            results.length >= _pageSize && merged.length > oldLength;
        _resizeVideoFocusNodes(merged.length);
      });
    } catch (_) {
      if (mounted && kind == _kind) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('تعذر تحميل المزيد')));
      }
    } finally {
      if (mounted) {
        setState(() => _loadingMore = false);
      }
    }
  }

  List<Video> _unique(List<Video> videos) => <String, Video>{
    for (final video in videos) video.id: video,
  }.values.toList(growable: false);

  void _selectKind(String kind) {
    if (_kind == kind) return;
    _disposeVideoFocusNodes();
    setState(() {
      _kind = kind;
      _error = null;
      _loadingMore = false;
      _videoFocusNodes = _createVideoFocusNodes(
        _cachedVideos[kind]?.length ?? 0,
      );
      _loading = !_cachedVideos.containsKey(kind);
    });
    if (!_cachedVideos.containsKey(kind)) {
      unawaited(_loadKind(kind));
    }
  }

  List<FocusNode> _createVideoFocusNodes(int length) => List.generate(
    length,
    (index) => FocusNode(debugLabel: 'tv-category-video-$index'),
  );

  void _resizeVideoFocusNodes(int length) {
    while (_videoFocusNodes.length < length) {
      _videoFocusNodes.add(
        FocusNode(debugLabel: 'tv-category-video-${_videoFocusNodes.length}'),
      );
    }
  }

  void _disposeVideoFocusNodes() {
    for (final node in _videoFocusNodes) {
      node.dispose();
    }
    _videoFocusNodes = [];
  }

  KeyEventResult _handleSwitchKey(String kind, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
        event.logicalKey == LogicalKeyboardKey.arrowRight) {
      final target = kind == '1' ? '2' : '1';
      _selectKind(target);
      (target == '1' ? _moviesFocusNode : _seriesFocusNode).requestFocus();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowDown &&
        _videoFocusNodes.isNotEmpty) {
      _videoFocusNodes.first.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _handleVideoKey(int index, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowUp && index < _columns) {
      _activeSwitchFocusNode.requestFocus();
      return KeyEventResult.handled;
    }
    final targetIndex = switch (key) {
      LogicalKeyboardKey.arrowLeft when index % _columns < _columns - 1 =>
        index + 1,
      LogicalKeyboardKey.arrowRight when index % _columns > 0 => index - 1,
      LogicalKeyboardKey.arrowUp => index - _columns,
      LogicalKeyboardKey.arrowDown => index + _columns,
      _ => -1,
    };
    if (targetIndex < 0 || targetIndex >= _videoFocusNodes.length) {
      return KeyEventResult.handled;
    }
    final targetNode = _videoFocusNodes[targetIndex];
    targetNode.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final targetContext = targetNode.context;
      if (targetContext == null) return;
      unawaited(
        Scrollable.ensureVisible(
          targetContext,
          alignment: .5,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        ),
      );
    });
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _disposeVideoFocusNodes();
    _moviesFocusNode.dispose();
    _seriesFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      backgroundColor: const Color(0xff0f0f13),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(55, 38, 55, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1380),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.arrow_forward_rounded, size: 32),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          widget.category.arabicTitle.isNotEmpty
                              ? widget.category.arabicTitle
                              : widget.category.englishTitle,
                          style: const TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      _TvKindButton(
                        label: 'الأفلام',
                        selected: _kind == '1',
                        focusNode: _moviesFocusNode,
                        onPressed: () => _selectKind('1'),
                        onKeyEvent: (event) => _handleSwitchKey('1', event),
                      ),
                      const SizedBox(width: 12),
                      _TvKindButton(
                        label: 'المسلسلات',
                        selected: _kind == '2',
                        focusNode: _seriesFocusNode,
                        onPressed: () => _selectKind('2'),
                        onKeyEvent: (event) => _handleSwitchKey('2', event),
                      ),
                    ],
                  ),
                  const SizedBox(height: 26),
                  Expanded(child: _buildContent()),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _buildContent() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: FilledButton.icon(
          onPressed: () => _loadKind(_kind),
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('إعادة المحاولة'),
        ),
      );
    }
    if (_videos.isEmpty) {
      return Center(
        child: Text(
          _kind == '1' ? 'لا توجد أفلام' : 'لا توجد مسلسلات',
          style: const TextStyle(fontSize: 24, color: Colors.white60),
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 28),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: _columns,
        childAspectRatio: .63,
        mainAxisSpacing: 18,
        crossAxisSpacing: 16,
      ),
      itemCount: _videos.length + (_loadingMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _videos.length) {
          return const Center(child: CircularProgressIndicator());
        }
        if (_hasMore && index >= _videos.length - _columns) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => unawaited(_loadMore()),
          );
        }
        return _TvGridVideoCard(
          video: _videos[index],
          focusNode: _videoFocusNodes[index],
          onTap: () => widget.openVideo(_videos[index]),
          onKeyEvent: (event) => _handleVideoKey(index, event),
        );
      },
    );
  }
}

final class _TvKindButton extends StatefulWidget {
  const _TvKindButton({
    required this.label,
    required this.selected,
    required this.focusNode,
    required this.onPressed,
    required this.onKeyEvent,
  });

  final String label;
  final bool selected;
  final FocusNode focusNode;
  final VoidCallback onPressed;
  final KeyEventResult Function(KeyEvent event) onKeyEvent;

  @override
  State<_TvKindButton> createState() => _TvKindButtonState();
}

final class _TvKindButtonState extends State<_TvKindButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Focus(
    onKeyEvent: (_, event) {
      if (event is KeyDownEvent && _isTvActivateKey(event.logicalKey)) {
        widget.onPressed();
        return KeyEventResult.handled;
      }
      return widget.onKeyEvent(event);
    },
    child: AnimatedScale(
      scale: _focused ? 1.04 : 1,
      duration: const Duration(milliseconds: 130),
      child: FilledButton(
        focusNode: widget.focusNode,
        onFocusChange: (focused) => setState(() => _focused = focused),
        onPressed: widget.onPressed,
        style: FilledButton.styleFrom(
          minimumSize: const Size(165, 54),
          backgroundColor: _focused
              ? const Color(0xffe3e3e6)
              : widget.selected
              ? Colors.white24
              : Colors.black54,
          foregroundColor: _focused ? Colors.black : Colors.white,
          side: BorderSide(
            color: _focused ? const Color(0xfff4f4f5) : Colors.white38,
            width: _focused ? 2.5 : 1.5,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 18),
        ),
        child: Text(
          widget.label,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ),
    ),
  );
}

final class _TvGridVideoCard extends StatefulWidget {
  const _TvGridVideoCard({
    required this.video,
    required this.focusNode,
    required this.onTap,
    required this.onKeyEvent,
  });

  final Video video;
  final FocusNode focusNode;
  final VoidCallback onTap;
  final KeyEventResult Function(KeyEvent event) onKeyEvent;

  @override
  State<_TvGridVideoCard> createState() => _TvGridVideoCardState();
}

final class _TvGridVideoCardState extends State<_TvGridVideoCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Focus(
    onKeyEvent: (_, event) {
      if (event is KeyDownEvent && _isTvActivateKey(event.logicalKey)) {
        widget.onTap();
        return KeyEventResult.handled;
      }
      return widget.onKeyEvent(event);
    },
    child: AnimatedScale(
      scale: _focused ? 1.04 : 1,
      duration: const Duration(milliseconds: 140),
      child: Material(
        color: const Color(0xff18181d),
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          focusNode: widget.focusNode,
          onFocusChange: (focused) => setState(() => _focused = focused),
          onTap: widget.onTap,
          focusColor: Colors.transparent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _TvImage(
                      url: widget.video.thumbnailUrl ?? widget.video.imageUrl,
                    ),
                    if (_focused)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.white, width: 4),
                        ),
                      ),
                  ],
                ),
              ),
              Container(
                height: 58,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: _focused
                      ? const Color(0xff25252b)
                      : const Color(0xff18181d),
                  border: _focused
                      ? const Border(
                          left: BorderSide(color: Colors.white, width: 4),
                          right: BorderSide(color: Colors.white, width: 4),
                          bottom: BorderSide(color: Colors.white, width: 4),
                        )
                      : null,
                ),
                child: Text(
                  widget.video.titleFor('ar'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.35,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

bool _isTvActivateKey(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.select ||
    key == LogicalKeyboardKey.enter ||
    key == LogicalKeyboardKey.numpadEnter ||
    key == LogicalKeyboardKey.space;

final class _TvSearchPage extends StatefulWidget {
  const _TvSearchPage({
    required this.catalogRepository,
    required this.entryFocusNode,
    required this.navigationFocusNode,
    required this.open,
  });
  final CatalogRepository catalogRepository;
  final FocusNode entryFocusNode;
  final FocusNode navigationFocusNode;
  final ValueChanged<Video> open;

  @override
  State<_TvSearchPage> createState() => _TvSearchPageState();
}

final class _TvSearchPageState extends State<_TvSearchPage> {
  static const _searchPageSize = 12;

  final TextEditingController _controller = TextEditingController();
  final _TvRowFocusCoordinator _focusCoordinator = _TvRowFocusCoordinator();
  List<Video> _movies = const [];
  List<Video> _series = const [];
  String _activeQuery = '';
  int _moviesPage = 0;
  int _seriesPage = 0;
  int _searchRevision = 0;
  bool _loading = false;
  bool _loadingMoreMovies = false;
  bool _loadingMoreSeries = false;
  bool _hasMoreMovies = false;
  bool _hasMoreSeries = false;

  Future<void> _search(String value) async {
    final query = value.trim();
    if (query.isEmpty) return;
    final revision = ++_searchRevision;
    setState(() {
      _activeQuery = query;
      _loading = true;
      _movies = const [];
      _series = const [];
      _moviesPage = 0;
      _seriesPage = 0;
      _loadingMoreMovies = false;
      _loadingMoreSeries = false;
      _hasMoreMovies = false;
      _hasMoreSeries = false;
    });
    try {
      final results = await Future.wait([
        widget.catalogRepository.search(
          SearchQuery(videoTitle: query, type: ContentType.movies, page: 0),
        ),
        widget.catalogRepository.search(
          SearchQuery(videoTitle: query, type: ContentType.series, page: 0),
        ),
      ]);
      if (!mounted || revision != _searchRevision) return;
      setState(() {
        _movies = _unique(results[0]);
        _series = _unique(results[1]);
        _hasMoreMovies = results[0].length >= _searchPageSize;
        _hasMoreSeries = results[1].length >= _searchPageSize;
      });
    } catch (_) {
      if (!mounted || revision != _searchRevision) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تعذر إكمال البحث')));
    } finally {
      if (mounted && revision == _searchRevision) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _loadMore(ContentType type) async {
    final isMovies = type == ContentType.movies;
    if (_activeQuery.isEmpty ||
        (isMovies
            ? _loadingMoreMovies || !_hasMoreMovies
            : _loadingMoreSeries || !_hasMoreSeries)) {
      return;
    }
    final revision = _searchRevision;
    final nextPage = (isMovies ? _moviesPage : _seriesPage) + 1;
    setState(() {
      if (isMovies) {
        _loadingMoreMovies = true;
      } else {
        _loadingMoreSeries = true;
      }
    });
    try {
      final results = await widget.catalogRepository.search(
        SearchQuery(videoTitle: _activeQuery, type: type, page: nextPage),
      );
      if (!mounted || revision != _searchRevision) return;
      setState(() {
        if (isMovies) {
          final merged = _mergeUnique(_movies, results);
          _hasMoreMovies =
              results.length >= _searchPageSize &&
              merged.length > _movies.length;
          _movies = merged;
          _moviesPage = nextPage;
        } else {
          final merged = _mergeUnique(_series, results);
          _hasMoreSeries =
              results.length >= _searchPageSize &&
              merged.length > _series.length;
          _series = merged;
          _seriesPage = nextPage;
        }
      });
    } catch (_) {
      if (!mounted || revision != _searchRevision) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر تحميل المزيد من النتائج')),
      );
    } finally {
      if (mounted && revision == _searchRevision) {
        setState(() {
          if (isMovies) {
            _loadingMoreMovies = false;
          } else {
            _loadingMoreSeries = false;
          }
        });
      }
    }
  }

  List<Video> _unique(List<Video> videos) => <String, Video>{
    for (final video in videos) video.id: video,
  }.values.toList(growable: false);

  List<Video> _mergeUnique(List<Video> current, List<Video> next) =>
      _unique([...current, ...next]);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(110, 45, 55, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'البحث',
                  style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: 720,
                  child: Focus(
                    onKeyEvent: (_, event) {
                      if (event is KeyDownEvent &&
                          event.logicalKey == LogicalKeyboardKey.arrowRight) {
                        widget.navigationFocusNode.requestFocus();
                        return KeyEventResult.handled;
                      }
                      return KeyEventResult.ignored;
                    },
                    child: TextField(
                      focusNode: widget.entryFocusNode,
                      controller: _controller,
                      onSubmitted: _search,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'ابحث عن فيلم أو مسلسل',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: IconButton(
                          onPressed: () => _search(_controller.text),
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                        filled: true,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_loading)
          const SliverToBoxAdapter(
            child: Center(child: CircularProgressIndicator()),
          )
        else ...[
          if (_movies.isNotEmpty)
            SliverToBoxAdapter(
              child: _TvRow(
                key: const ValueKey('tv-search-movies-row'),
                title: 'الأفلام',
                videos: _movies,
                rowIndex: 0,
                focusCoordinator: _focusCoordinator,
                hasMore: _hasMoreMovies,
                loadingMore: _loadingMoreMovies,
                onLoadMore: () => unawaited(_loadMore(ContentType.movies)),
                navigationFocusNode: widget.navigationFocusNode,
                open: widget.open,
              ),
            ),
          if (_series.isNotEmpty)
            SliverToBoxAdapter(
              child: _TvRow(
                key: const ValueKey('tv-search-series-row'),
                title: 'المسلسلات',
                videos: _series,
                rowIndex: _movies.isEmpty ? 0 : 1,
                focusCoordinator: _focusCoordinator,
                hasMore: _hasMoreSeries,
                loadingMore: _loadingMoreSeries,
                onLoadMore: () => unawaited(_loadMore(ContentType.series)),
                navigationFocusNode: widget.navigationFocusNode,
                open: widget.open,
              ),
            ),
          if (_activeQuery.isNotEmpty && _movies.isEmpty && _series.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Text(
                  'لا توجد نتائج مطابقة',
                  style: TextStyle(fontSize: 22, color: Colors.white60),
                ),
              ),
            ),
        ],
      ],
    ),
  );
}

final class _TvHistoryPage extends StatelessWidget {
  const _TvHistoryPage({
    required this.items,
    required this.entryFocusNode,
    required this.navigationFocusNode,
    required this.open,
  });
  final List<_TvWatchItem> items;
  final FocusNode entryFocusNode;
  final FocusNode navigationFocusNode;
  final ValueChanged<Video> open;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: items.isEmpty
        ? Focus(
            focusNode: entryFocusNode,
            child: const Center(
              child: Text(
                'سجل المشاهدة فارغ',
                style: TextStyle(fontSize: 24, color: Colors.white60),
              ),
            ),
          )
        : CustomScrollView(
            slivers: [
              const SliverToBoxAdapter(child: SizedBox(height: 55)),
              SliverToBoxAdapter(
                child: _TvRow(
                  title: 'سجل المشاهدة',
                  videos: items.map((item) => item.video).toList(),
                  progress: {
                    for (final item in items)
                      item.video.id: item.progress.fraction,
                  },
                  entryFocusNode: entryFocusNode,
                  navigationFocusNode: navigationFocusNode,
                  open: open,
                ),
              ),
            ],
          ),
  );
}

final class _TvProfilePage extends StatelessWidget {
  const _TvProfilePage({required this.entryFocusNode});

  final FocusNode entryFocusNode;

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: entryFocusNode,
    child: const SafeArea(
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(110, 55, 55, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'الملف الشخصي',
              style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900),
            ),
            SizedBox(height: 42),
            CircleAvatar(
              radius: 58,
              child: Icon(Icons.person_rounded, size: 72),
            ),
            SizedBox(height: 20),
            Text('مستخدم Cinemana', style: TextStyle(fontSize: 24)),
            SizedBox(height: 8),
            Text(
              'صفحة تجريبية — سيتم إكمالها في الخطوة القادمة',
              style: TextStyle(color: Colors.white54, fontSize: 17),
            ),
          ],
        ),
      ),
    ),
  );
}

final class _TvHeroCarousel extends StatefulWidget {
  const _TvHeroCarousel({
    required this.videos,
    required this.play,
    required this.open,
    required this.onRefresh,
    required this.openNavigation,
    required this.focusCoordinator,
    required this.showHero,
  });
  final List<Video> videos;
  final ValueChanged<Video> play;
  final ValueChanged<Video> open;
  final VoidCallback onRefresh;
  final VoidCallback openNavigation;
  final _TvRowFocusCoordinator focusCoordinator;
  final VoidCallback showHero;

  @override
  State<_TvHeroCarousel> createState() => _TvHeroCarouselState();
}

final class _TvHeroCarouselState extends State<_TvHeroCarousel> {
  final PageController _controller = PageController();
  late List<FocusNode> _playFocusNodes;
  late List<FocusNode> _infoFocusNodes;
  Timer? _timer;
  int _index = 0;
  bool _heroFocused = false;

  @override
  void initState() {
    super.initState();
    _playFocusNodes = List.generate(
      widget.videos.length,
      (index) => FocusNode(debugLabel: 'tv-hero-play-$index'),
    );
    _infoFocusNodes = List.generate(
      widget.videos.length,
      (index) => FocusNode(debugLabel: 'tv-hero-info-$index'),
    );
    widget.focusCoordinator.registerHero(_playFocusNodes[_index]);
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant _TvHeroCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videos.length != widget.videos.length) {
      oldWidget.focusCoordinator.unregisterHero(_playFocusNodes[_index]);
      for (final node in _playFocusNodes) {
        node.dispose();
      }
      for (final node in _infoFocusNodes) {
        node.dispose();
      }
      _playFocusNodes = List.generate(
        widget.videos.length,
        (index) => FocusNode(debugLabel: 'tv-hero-play-$index'),
      );
      _infoFocusNodes = List.generate(
        widget.videos.length,
        (index) => FocusNode(debugLabel: 'tv-hero-info-$index'),
      );
      _index = _index.clamp(0, widget.videos.length - 1);
      widget.focusCoordinator.registerHero(_playFocusNodes[_index]);
      _startTimer();
    } else if (oldWidget.focusCoordinator != widget.focusCoordinator) {
      oldWidget.focusCoordinator.unregisterHero(_playFocusNodes[_index]);
      widget.focusCoordinator.registerHero(_playFocusNodes[_index]);
    }
  }

  void _startTimer() {
    _timer?.cancel();
    if (widget.videos.length < 2) return;
    _timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!mounted || !_controller.hasClients || _heroFocused) return;
      unawaited(_move(1, moveFocus: false));
    });
  }

  Future<void> _move(int offset, {bool moveFocus = true}) async {
    if (!_controller.hasClients || widget.videos.length < 2) return;
    final next = (_index + offset) % widget.videos.length;
    await _controller.animateToPage(
      next,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeInOutCubic,
    );
    if (moveFocus && mounted) _playFocusNodes[next].requestFocus();
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.focusCoordinator.unregisterHero(_playFocusNodes[_index]);
    _controller.dispose();
    for (final node in _playFocusNodes) {
      node.dispose();
    }
    for (final node in _infoFocusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final height = (MediaQuery.sizeOf(context).height * .68).clamp(
      480.0,
      650.0,
    );
    return SizedBox(
      height: height,
      child: Focus(
        canRequestFocus: false,
        onFocusChange: (focused) => _heroFocused = focused,
        child: Stack(
          children: [
            PageView.builder(
              controller: _controller,
              itemCount: widget.videos.length,
              onPageChanged: (value) {
                widget.focusCoordinator.unregisterHero(_playFocusNodes[_index]);
                setState(() => _index = value);
                widget.focusCoordinator.registerHero(_playFocusNodes[value]);
              },
              itemBuilder: (_, index) => _TvHeroSlide(
                video: widget.videos[index],
                play: widget.play,
                open: widget.open,
                playFocusNode: _playFocusNodes[index],
                infoFocusNode: _infoFocusNodes[index],
                autofocus: index == 0,
                showHero: widget.showHero,
                previous: () {
                  if (_index == 0) {
                    widget.openNavigation();
                  } else {
                    unawaited(_move(-1));
                  }
                },
                next: () => _move(1),
              ),
            ),
            PositionedDirectional(
              top: 18,
              start: 100,
              end: 50,
              child: SafeArea(
                bottom: false,
                child: Row(
                  children: [
                    const Text(
                      'CINEMANA',
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                        color: Color(0xffe50914),
                        fontSize: 27,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.5,
                      ),
                    ),
                    const Spacer(),
                    IconButton.filledTonal(
                      tooltip: 'تحديث',
                      onPressed: widget.onRefresh,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
              ),
            ),
            if (widget.videos.length > 1)
              PositionedDirectional(
                bottom: 24,
                start: 100,
                child: Row(
                  children: List.generate(
                    widget.videos.length,
                    (index) => AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      width: index == _index ? 25 : 7,
                      height: 5,
                      margin: const EdgeInsetsDirectional.only(end: 6),
                      decoration: BoxDecoration(
                        color: index == _index ? Colors.white : Colors.white38,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

final class _TvHeroSlide extends StatelessWidget {
  const _TvHeroSlide({
    required this.video,
    required this.play,
    required this.open,
    required this.playFocusNode,
    required this.infoFocusNode,
    required this.previous,
    required this.next,
    required this.autofocus,
    required this.showHero,
  });
  final Video video;
  final ValueChanged<Video> play;
  final ValueChanged<Video> open;
  final FocusNode playFocusNode;
  final FocusNode infoFocusNode;
  final VoidCallback previous;
  final VoidCallback next;
  final bool autofocus;
  final VoidCallback showHero;

  @override
  Widget build(BuildContext context) {
    final description = video.arabicDescription?.trim().isNotEmpty == true
        ? video.arabicDescription!.trim()
        : video.englishDescription?.trim() ?? '';
    final type = video.kind == 2 ? 'مسلسل' : 'فيلم';
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Stack(
      fit: StackFit.expand,
      children: [
        _TvImage(url: video.imageUrl ?? video.thumbnailUrl),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.centerStart,
              end: AlignmentDirectional.centerEnd,
              colors: [
                Color(0xf7101014),
                Color(0x99101014),
                Colors.transparent,
              ],
              stops: [0, .42, .78],
            ),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [Color(0xff101014), Colors.transparent],
              stops: [0, .38],
            ),
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(100, 86, 36, 34),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    type,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    video.titleFor('ar'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 40,
                      height: 1.05,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      description,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 17,
                        height: 1.45,
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _TvHeroButton(
                        focusNode: playFocusNode,
                        autofocus: autofocus,
                        icon: Icons.play_arrow_rounded,
                        label: 'تشغيل',
                        primary: true,
                        moveKey: rtl
                            ? LogicalKeyboardKey.arrowRight
                            : LogicalKeyboardKey.arrowLeft,
                        onMove: previous,
                        secondaryMoveKey: rtl
                            ? LogicalKeyboardKey.arrowLeft
                            : LogicalKeyboardKey.arrowRight,
                        onSecondaryMove: infoFocusNode.requestFocus,
                        onFocused: showHero,
                        onPressed: () => play(video),
                      ),
                      const SizedBox(width: 12),
                      _TvHeroButton(
                        focusNode: infoFocusNode,
                        icon: Icons.info_outline_rounded,
                        label: 'معلومات أكثر',
                        moveKey: rtl
                            ? LogicalKeyboardKey.arrowLeft
                            : LogicalKeyboardKey.arrowRight,
                        onMove: next,
                        secondaryMoveKey: rtl
                            ? LogicalKeyboardKey.arrowRight
                            : LogicalKeyboardKey.arrowLeft,
                        onSecondaryMove: playFocusNode.requestFocus,
                        onFocused: showHero,
                        onPressed: () => open(video),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

final class _TvHeroButton extends StatefulWidget {
  const _TvHeroButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.focusNode,
    this.moveKey,
    this.onMove,
    this.secondaryMoveKey,
    this.onSecondaryMove,
    this.onFocused,
    this.primary = false,
    this.autofocus = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final FocusNode? focusNode;
  final LogicalKeyboardKey? moveKey;
  final VoidCallback? onMove;
  final LogicalKeyboardKey? secondaryMoveKey;
  final VoidCallback? onSecondaryMove;
  final VoidCallback? onFocused;
  final bool primary;
  final bool autofocus;

  @override
  State<_TvHeroButton> createState() => _TvHeroButtonState();
}

final class _TvHeroButtonState extends State<_TvHeroButton> {
  late final FocusNode _focusNode;
  late final bool _ownsFocusNode;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _ownsFocusNode = widget.focusNode == null;
    _focusNode = widget.focusNode ?? FocusNode();
    _focusNode.addListener(_changed);
  }

  void _changed() {
    if (!mounted) return;
    final focused = _focusNode.hasFocus;
    setState(() => _focused = focused);
    if (focused) widget.onFocused?.call();
  }

  @override
  void dispose() {
    _focusNode.removeListener(_changed);
    if (_ownsFocusNode) _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final button = SizedBox(
      height: 50,
      child: FilledButton.icon(
        focusNode: _focusNode,
        autofocus: widget.autofocus,
        onPressed: widget.onPressed,
        icon: Icon(widget.icon),
        label: Text(widget.label),
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          backgroundColor: _focused
              ? Colors.white
              : widget.primary
              ? const Color(0xffeeeeef)
              : const Color(0xcc4b4b50),
          foregroundColor: _focused || widget.primary
              ? Colors.black
              : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
          side: BorderSide(
            color: _focused ? Colors.white : Colors.transparent,
            width: 3,
          ),
        ),
      ),
    );
    final moveKey = widget.moveKey;
    final onMove = widget.onMove;
    final secondaryMoveKey = widget.secondaryMoveKey;
    final onSecondaryMove = widget.onSecondaryMove;
    if ((moveKey == null || onMove == null) &&
        (secondaryMoveKey == null || onSecondaryMove == null)) {
      return button;
    }
    return Shortcuts(
      shortcuts: {
        if (moveKey != null && onMove != null)
          SingleActivator(moveKey): const _MoveBannerIntent(),
        if (secondaryMoveKey != null && onSecondaryMove != null)
          SingleActivator(secondaryMoveKey):
              const _MoveWithinBannerActionsIntent(),
      },
      child: Actions(
        actions: {
          _MoveBannerIntent: CallbackAction<_MoveBannerIntent>(
            onInvoke: (_) {
              onMove?.call();
              return null;
            },
          ),
          _MoveWithinBannerActionsIntent:
              CallbackAction<_MoveWithinBannerActionsIntent>(
                onInvoke: (_) {
                  onSecondaryMove?.call();
                  return null;
                },
              ),
        },
        child: button,
      ),
    );
  }
}

final class _MoveBannerIntent extends Intent {
  const _MoveBannerIntent();
}

final class _MoveWithinBannerActionsIntent extends Intent {
  const _MoveWithinBannerActionsIntent();
}

final class _TvRow extends StatefulWidget {
  const _TvRow({
    super.key,
    required this.title,
    required this.videos,
    required this.open,
    required this.navigationFocusNode,
    this.progress = const {},
    this.rowIndex,
    this.focusCoordinator,
    this.entryFocusNode,
    this.hasMore = false,
    this.loadingMore = false,
    this.onLoadMore,
  });
  final String title;
  final List<Video> videos;
  final ValueChanged<Video> open;
  final FocusNode navigationFocusNode;
  final Map<String, double> progress;
  final int? rowIndex;
  final _TvRowFocusCoordinator? focusCoordinator;
  final FocusNode? entryFocusNode;
  final bool hasMore;
  final bool loadingMore;
  final VoidCallback? onLoadMore;

  @override
  State<_TvRow> createState() => _TvRowState();
}

final class _TvRowState extends State<_TvRow> {
  final GlobalKey _headingKey = GlobalKey();
  final ScrollController _scrollController = ScrollController();
  late List<FocusNode> _cardFocusNodes;
  late List<bool> _ownedCardFocusNodes;

  @override
  void initState() {
    super.initState();
    _createFocusNodes();
  }

  void _createFocusNodes() {
    _cardFocusNodes = List.generate(
      widget.videos.length,
      (index) => index == 0 && widget.entryFocusNode != null
          ? widget.entryFocusNode!
          : FocusNode(debugLabel: 'tv-row-${widget.rowIndex}-$index'),
    );
    _ownedCardFocusNodes = List.generate(
      widget.videos.length,
      (index) => index != 0 || widget.entryFocusNode == null,
    );
    final rowIndex = widget.rowIndex;
    if (rowIndex != null) {
      widget.focusCoordinator?.register(rowIndex, _cardFocusNodes);
    }
  }

  void _unregisterFocusNodes({
    _TvRowFocusCoordinator? coordinator,
    int? rowIndex,
  }) {
    if (rowIndex != null) {
      coordinator?.unregister(rowIndex, _cardFocusNodes);
    }
  }

  @override
  void didUpdateWidget(covariant _TvRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final registrationChanged =
        oldWidget.rowIndex != widget.rowIndex ||
        oldWidget.focusCoordinator != widget.focusCoordinator;
    final lengthChanged = oldWidget.videos.length != widget.videos.length;
    final entryFocusChanged = oldWidget.entryFocusNode != widget.entryFocusNode;
    if (!registrationChanged && !lengthChanged && !entryFocusChanged) return;

    _unregisterFocusNodes(
      coordinator: oldWidget.focusCoordinator,
      rowIndex: oldWidget.rowIndex,
    );
    if (entryFocusChanged) {
      _disposeOwnedFocusNodes();
      _createFocusNodes();
    } else if (lengthChanged) {
      _resizeFocusNodes(widget.videos.length);
      if (widget.rowIndex != null) {
        widget.focusCoordinator?.register(widget.rowIndex!, _cardFocusNodes);
      }
    } else if (widget.rowIndex != null) {
      widget.focusCoordinator?.register(widget.rowIndex!, _cardFocusNodes);
    }
  }

  void _resizeFocusNodes(int length) {
    while (_cardFocusNodes.length > length) {
      final owned = _ownedCardFocusNodes.removeLast();
      final node = _cardFocusNodes.removeLast();
      if (owned) node.dispose();
    }
    while (_cardFocusNodes.length < length) {
      final index = _cardFocusNodes.length;
      _cardFocusNodes.add(
        FocusNode(debugLabel: 'tv-row-${widget.rowIndex}-$index'),
      );
      _ownedCardFocusNodes.add(true);
    }
  }

  @override
  void dispose() {
    _unregisterFocusNodes(
      coordinator: widget.focusCoordinator,
      rowIndex: widget.rowIndex,
    );
    _disposeOwnedFocusNodes();
    _scrollController.dispose();
    super.dispose();
  }

  void _disposeOwnedFocusNodes() {
    for (var index = 0; index < _cardFocusNodes.length; index++) {
      if (_ownedCardFocusNodes[index]) _cardFocusNodes[index].dispose();
    }
  }

  void _showHeading() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _headingKey.currentContext;
      if (context == null) return;
      Scrollable.ensureVisible(
        context,
        alignment: .08,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  void _handleFocused(int index) {
    _showHeading();
    if (widget.hasMore && index >= widget.videos.length - 3) {
      widget.onLoadMore?.call();
    }
    if (index != 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients || _scrollController.offset == 0) {
        return;
      }
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  void _moveVertically(int cardIndex, int direction) {
    final rowIndex = widget.rowIndex;
    if (rowIndex == null ||
        widget.focusCoordinator?.move(
              fromRow: rowIndex,
              cardIndex: cardIndex,
              direction: direction,
            ) !=
            true) {
      FocusScope.of(context).focusInDirection(
        direction < 0 ? TraversalDirection.up : TraversalDirection.down,
      );
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 34),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          key: _headingKey,
          padding: const EdgeInsetsDirectional.fromSTEB(100, 0, 54, 0),
          child: Row(
            children: [
              Text(
                widget.title,
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w900,
                  letterSpacing: .2,
                ),
              ),
              if (widget.loadingMore) ...[
                const SizedBox(width: 14),
                const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 300,
          child: ListView.separated(
            controller: _scrollController,
            padding: const EdgeInsetsDirectional.fromSTEB(100, 10, 54, 10),
            scrollDirection: Axis.horizontal,
            itemCount: widget.videos.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (_, index) {
              final video = widget.videos[index];
              return _TvVideoCard(
                video: video,
                focusNode: _cardFocusNodes[index],
                progress: widget.progress[video.id],
                navigationKey: index == 0
                    ? (Directionality.of(context) == TextDirection.rtl
                          ? LogicalKeyboardKey.arrowRight
                          : LogicalKeyboardKey.arrowLeft)
                    : null,
                onNavigate: widget.navigationFocusNode.requestFocus,
                boundaryKey: index == widget.videos.length - 1
                    ? (Directionality.of(context) == TextDirection.rtl
                          ? LogicalKeyboardKey.arrowLeft
                          : LogicalKeyboardKey.arrowRight)
                    : null,
                onBoundary: () => _moveVertically(index, 1),
                onMoveUp: () => _moveVertically(index, -1),
                onMoveDown: () => _moveVertically(index, 1),
                onFocused: () => _handleFocused(index),
                onTap: () => widget.open(video),
              );
            },
          ),
        ),
      ],
    ),
  );
}

final class _TvVideoCard extends StatefulWidget {
  const _TvVideoCard({
    required this.video,
    required this.focusNode,
    required this.onTap,
    required this.onFocused,
    required this.onBoundary,
    required this.onNavigate,
    required this.onMoveUp,
    required this.onMoveDown,
    this.boundaryKey,
    this.navigationKey,
    this.progress,
  });
  final Video video;
  final FocusNode focusNode;
  final VoidCallback onTap;
  final VoidCallback onFocused;
  final VoidCallback onBoundary;
  final VoidCallback onNavigate;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final LogicalKeyboardKey? boundaryKey;
  final LogicalKeyboardKey? navigationKey;
  final double? progress;

  @override
  State<_TvVideoCard> createState() => _TvVideoCardState();
}

final class _TvVideoCardState extends State<_TvVideoCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final card = AnimatedScale(
      scale: _focused ? 1.035 : 1,
      duration: const Duration(milliseconds: 140),
      child: SizedBox(
        width: 145,
        child: Material(
          color: const Color(0xff18181d),
          borderRadius: BorderRadius.circular(9),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            focusNode: widget.focusNode,
            onFocusChange: (value) {
              setState(() => _focused = value);
              if (value) widget.onFocused();
            },
            onTap: widget.onTap,
            focusColor: Colors.transparent,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _TvImage(
                        url: widget.video.thumbnailUrl ?? widget.video.imageUrl,
                      ),
                      IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: _focused
                                  ? Colors.white
                                  : Colors.transparent,
                              width: 4,
                            ),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(9),
                            ),
                          ),
                        ),
                      ),
                      if (_focused)
                        const Center(
                          child: CircleAvatar(
                            radius: 25,
                            backgroundColor: Color(0xbb000000),
                            child: Icon(Icons.play_arrow_rounded, size: 34),
                          ),
                        ),
                      if (widget.progress != null)
                        PositionedDirectional(
                          start: 0,
                          end: 0,
                          bottom: 0,
                          child: LinearProgressIndicator(
                            value: widget.progress!.clamp(0, 1),
                            minHeight: 5,
                            color: const Color(0xffe50914),
                            backgroundColor: Colors.white30,
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 54,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: _focused
                          ? const Color(0xff25252b)
                          : const Color(0xff18181d),
                      border: Border(
                        left: BorderSide(
                          color: _focused ? Colors.white : Colors.transparent,
                          width: 4,
                        ),
                        right: BorderSide(
                          color: _focused ? Colors.white : Colors.transparent,
                          width: 4,
                        ),
                        bottom: BorderSide(
                          color: _focused ? Colors.white : Colors.transparent,
                          width: 4,
                        ),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Align(
                        alignment: AlignmentDirectional.topStart,
                        child: Text(
                          widget.video.titleFor('ar'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            height: 1.35,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final boundaryKey = widget.boundaryKey;
    final navigationKey = widget.navigationKey;
    return Shortcuts(
      shortcuts: {
        const SingleActivator(LogicalKeyboardKey.arrowUp):
            const _MoveTvRowIntent(-1),
        const SingleActivator(LogicalKeyboardKey.arrowDown):
            const _MoveTvRowIntent(1),
        if (boundaryKey != null)
          SingleActivator(boundaryKey): const _ExitTvRowIntent(),
        if (navigationKey != null)
          SingleActivator(navigationKey): const _OpenTvNavigationIntent(),
      },
      child: Actions(
        actions: {
          _MoveTvRowIntent: CallbackAction<_MoveTvRowIntent>(
            onInvoke: (intent) {
              if (intent.direction < 0) {
                widget.onMoveUp();
              } else {
                widget.onMoveDown();
              }
              return null;
            },
          ),
          _ExitTvRowIntent: CallbackAction<_ExitTvRowIntent>(
            onInvoke: (_) {
              widget.onBoundary();
              return null;
            },
          ),
          _OpenTvNavigationIntent: CallbackAction<_OpenTvNavigationIntent>(
            onInvoke: (_) {
              widget.onNavigate();
              return null;
            },
          ),
        },
        child: card,
      ),
    );
  }
}

final class _ExitTvRowIntent extends Intent {
  const _ExitTvRowIntent();
}

final class _OpenTvNavigationIntent extends Intent {
  const _OpenTvNavigationIntent();
}

final class _MoveTvRowIntent extends Intent {
  const _MoveTvRowIntent(this.direction);

  final int direction;
}

final class _TvImage extends StatelessWidget {
  const _TvImage({required this.url});
  final Uri? url;

  @override
  Widget build(BuildContext context) => url == null
      ? const ColoredBox(
          color: Color(0xff292930),
          child: Center(child: Icon(Icons.movie_outlined, size: 44)),
        )
      : Image.network(
          url.toString(),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const ColoredBox(
            color: Color(0xff292930),
            child: Center(child: Icon(Icons.broken_image_outlined, size: 40)),
          ),
        );
}

final class _TvError extends StatelessWidget {
  const _TvError({required this.retry});
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.wifi_off_rounded, size: 60),
        const SizedBox(height: 16),
        const Text('تعذر تحميل الصفحة الرئيسية'),
        const SizedBox(height: 18),
        FilledButton.icon(
          autofocus: true,
          onPressed: retry,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('إعادة المحاولة'),
        ),
      ],
    ),
  );
}
