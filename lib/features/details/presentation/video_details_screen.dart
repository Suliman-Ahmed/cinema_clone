import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../catalog/domain/models/video.dart';
import '../../catalog/domain/repositories/catalog_repository.dart';
import '../../history/domain/repositories/watch_history_repository.dart';
import '../../playback/domain/repositories/playback_repository.dart';
import '../../playback/presentation/sample_video_player_screen.dart';
import '../domain/season_group.dart';

final class VideoDetailsScreen extends StatefulWidget {
  const VideoDetailsScreen({
    required this.initialVideo,
    required this.catalogRepository,
    required this.playbackRepository,
    required this.watchHistoryRepository,
    super.key,
  });

  final Video initialVideo;
  final CatalogRepository catalogRepository;
  final PlaybackRepository playbackRepository;
  final WatchHistoryRepository watchHistoryRepository;

  @override
  State<VideoDetailsScreen> createState() => _VideoDetailsScreenState();
}

final class _VideoDetailsScreenState extends State<VideoDetailsScreen> {
  final _scrollController = ScrollController();
  final _episodesKey = GlobalKey<_EpisodesSectionState>();
  final _trailerKey = GlobalKey<_TrailerSectionState>();
  late Video _video = widget.initialVideo;
  List<Video> _episodes = const [];
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    unawaited(_load());
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 420) {
      _episodesKey.currentState?.loadMore();
    }
    _updateTrailerVisibility();
  }

  void _updateTrailerVisibility() {
    final trailerContext = _trailerKey.currentContext;
    if (trailerContext == null || !mounted) return;
    final box = trailerContext.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final height = box.size.height;
    final viewportHeight = MediaQuery.sizeOf(context).height;
    final visibleHeight =
        (top + height).clamp(0.0, viewportHeight) -
        top.clamp(0.0, viewportHeight);
    _trailerKey.currentState?.setVisible(visibleHeight >= height * .45);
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
    });
    try {
      final details = await widget.catalogRepository.getVideo(
        widget.initialVideo.id,
        refresh: true,
      );
      var episodes = const <Video>[];
      if (details.kind == 2) {
        final rootId =
            details.rootSeriesId != null && details.rootSeriesId != '0'
            ? details.rootSeriesId!
            : details.id;
        episodes = await widget.catalogRepository.getSeason(rootId);
      }
      if (!mounted) return;
      setState(() {
        _video = details;
        _episodes = episodes;
        _loading = false;
      });
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _updateTrailerVisibility(),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _play(Video video) async {
    _trailerKey.currentState?.setVisible(false);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SampleVideoPlayerScreen(
          video: video,
          catalogRepository: widget.catalogRepository,
          playbackRepository: widget.playbackRepository,
          watchHistoryRepository: widget.watchHistoryRepository,
        ),
      ),
    );
    if (mounted) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _updateTrailerVisibility(),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      body: CustomScrollView(
        controller: _scrollController,
        slivers: [
          _DetailsHero(video: _video),
          SliverToBoxAdapter(
            child: _DetailsBody(
              video: _video,
              episodes: _episodes,
              loading: _loading,
              error: _error,
              retry: _load,
              play: _play,
              episodesKey: _episodesKey,
              trailerKey: _trailerKey,
            ),
          ),
        ],
      ),
    ),
  );
}

final class _DetailsHero extends StatelessWidget {
  const _DetailsHero({required this.video});
  final Video video;

  @override
  Widget build(BuildContext context) {
    final expandedHeight = (MediaQuery.sizeOf(context).height * .7).clamp(
      500.0,
      650.0,
    );
    return SliverAppBar(
      expandedHeight: expandedHeight,
      pinned: true,
      stretch: true,
      title: Text(
        video.titleFor('ar'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      backgroundColor: const Color(0xff101014),
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.parallax,
        background: Stack(
          fit: StackFit.expand,
          children: [
            _Artwork(url: video.imageUrl ?? video.thumbnailUrl),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black26,
                    Colors.transparent,
                    Color(0x99101014),
                    Color(0xff101014),
                  ],
                  stops: [0, .38, .7, 1],
                ),
              ),
            ),
            PositionedDirectional(
              start: 20,
              end: 20,
              bottom: 24,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _PosterCard(url: video.thumbnailUrl ?? video.imageUrl),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Directionality(
                        textDirection: TextDirection.rtl,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              video.titleFor('ar'),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 27,
                                height: 1.15,
                                fontWeight: FontWeight.w900,
                                shadows: [
                                  Shadow(blurRadius: 10, color: Colors.black),
                                ],
                              ),
                            ),
                            if (video.englishTitle.isNotEmpty &&
                                video.englishTitle != video.titleFor('ar')) ...[
                              const SizedBox(height: 5),
                              Text(
                                video.englishTitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(color: Colors.white70),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if ((video.rating ?? 0) > 0)
                                  _RatingBadge(video.rating!),
                                if (video.year != null)
                                  _HeroMeta('${video.year}'),
                                if (video.kind != null)
                                  _HeroMeta(video.kind == 2 ? 'مسلسل' : 'فيلم'),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class _PosterCard extends StatelessWidget {
  const _PosterCard({required this.url});
  final Uri? url;

  @override
  Widget build(BuildContext context) => Container(
    width: 112,
    height: 164,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Colors.white10,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: Colors.white24),
      boxShadow: const [
        BoxShadow(color: Colors.black54, blurRadius: 14, offset: Offset(0, 7)),
      ],
    ),
    child: _Artwork(url: url),
  );
}

final class _RatingBadge extends StatelessWidget {
  const _RatingBadge(this.rating);
  final double rating;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
    decoration: BoxDecoration(
      color: const Color(0xffedb83f),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Text(
      '★ ${rating.toStringAsFixed(1)}',
      textDirection: TextDirection.ltr,
      style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900),
    ),
  );
}

final class _HeroMeta extends StatelessWidget {
  const _HeroMeta(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: Colors.black54,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: Colors.white24),
    ),
    child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
  );
}

final class _DetailsBody extends StatelessWidget {
  const _DetailsBody({
    required this.video,
    required this.episodes,
    required this.loading,
    required this.error,
    required this.retry,
    required this.play,
    required this.episodesKey,
    required this.trailerKey,
  });

  final Video video;
  final List<Video> episodes;
  final bool loading;
  final Object? error;
  final Future<void> Function() retry;
  final ValueChanged<Video> play;
  final GlobalKey<_EpisodesSectionState> episodesKey;
  final GlobalKey<_TrailerSectionState> trailerKey;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 0, 18, 40),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (video.year != null) _MetaChip('${video.year}'),
            if (video.duration != null)
              _MetaChip(_formatDuration(video.duration!)),
            ...video.categories
                .where((item) => item.arabicTitle.isNotEmpty)
                .take(3)
                .map((item) => _MetaChip(item.arabicTitle)),
          ],
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () => play(video),
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(video.kind == 2 ? 'تشغيل الحلقة' : 'تشغيل الفيلم'),
          ),
        ),
        const SizedBox(height: 20),
        if (_description(video).isNotEmpty)
          Text(
            _description(video),
            style: const TextStyle(
              fontSize: 16,
              height: 1.65,
              color: Colors.white70,
            ),
          ),
        if (_youtubeVideoId(video.trailerUrl) case final videoId?) ...[
          const SizedBox(height: 30),
          const _SectionTitle('الإعلان الرسمي'),
          const SizedBox(height: 12),
          _TrailerSection(key: trailerKey, videoId: videoId),
        ],
        if (loading) ...[
          const SizedBox(height: 28),
          const Center(child: CircularProgressIndicator()),
        ] else if (error != null) ...[
          const SizedBox(height: 24),
          _InlineError(error: error!, retry: retry),
        ] else ...[
          if (video.credits.isNotEmpty) ...[
            const SizedBox(height: 28),
            const _SectionTitle('طاقم العمل'),
            const SizedBox(height: 12),
            SizedBox(
              height: 76,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: video.credits.length,
                separatorBuilder: (_, _) => const SizedBox(width: 9),
                itemBuilder: (_, index) => _CreditCard(video.credits[index]),
              ),
            ),
          ],
          if (episodes.isNotEmpty) ...[
            const SizedBox(height: 30),
            _EpisodesSection(
              key: episodesKey,
              episodes: episodes,
              initialSeason: video.season,
              play: play,
            ),
          ],
        ],
      ],
    ),
  );

  static String _description(Video video) =>
      video.arabicDescription?.trim().isNotEmpty == true
      ? video.arabicDescription!.trim()
      : video.englishDescription?.trim() ?? '';

  static String _formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    return hours > 0 ? '$hours س $minutes د' : '$minutes دقيقة';
  }
}

String? _youtubeVideoId(Uri? url) {
  if (url == null) return null;
  final host = url.host.toLowerCase().replaceFirst('www.', '');
  if (host == 'youtu.be') {
    return url.pathSegments.firstOrNull?.trim().takeIfNotEmpty();
  }
  if (host == 'youtube.com' || host.endsWith('.youtube.com')) {
    final queryId = url.queryParameters['v']?.trim().takeIfNotEmpty();
    if (queryId != null) return queryId;
    final segments = url.pathSegments.where((part) => part.isNotEmpty).toList();
    if (segments.length >= 2 &&
        const {'embed', 'shorts', 'live'}.contains(segments.first)) {
      return segments[1].trim().takeIfNotEmpty();
    }
  }
  return null;
}

extension on String {
  String? takeIfNotEmpty() => isEmpty ? null : this;
}

extension<T> on List<T> {
  T? get firstOrNull => isEmpty ? null : first;
}

final class _TrailerSection extends StatefulWidget {
  const _TrailerSection({required this.videoId, super.key});

  final String videoId;

  @override
  State<_TrailerSection> createState() => _TrailerSectionState();
}

final class _TrailerSectionState extends State<_TrailerSection>
    with WidgetsBindingObserver {
  late final YoutubePlayerController _controller;
  late final StreamSubscription<YoutubePlayerValue> _playerSubscription;
  bool _visible = false;
  bool _unavailable = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = YoutubePlayerController.fromVideoId(
      videoId: widget.videoId,
      params: const YoutubePlayerParams(
        mute: true,
        showControls: true,
        showFullscreenButton: true,
        interfaceLanguage: 'ar',
        strictRelatedVideos: true,
      ),
    );
    _playerSubscription = _controller.stream.listen((value) {
      if (value.hasError && mounted && !_unavailable) {
        setState(() => _unavailable = true);
      }
    });
  }

  void setVisible(bool visible) {
    if (_visible == visible) return;
    _visible = visible;
    if (visible) {
      unawaited(_controller.playVideo());
    } else {
      unawaited(_controller.pauseVideo());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      setVisible(false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_playerSubscription.cancel());
    // WKWebView may still deliver a final script message while the platform
    // view is being detached. Give that message queue time to drain before
    // releasing the controller (especially on the iOS 26 simulator).
    final controller = _controller;
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 800), controller.close),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: ColoredBox(
      color: Colors.black,
      child: _unavailable
          ? _UnavailableTrailer(videoId: widget.videoId)
          : YoutubePlayer(
              controller: _controller,
              aspectRatio: 16 / 9,
              backgroundColor: Colors.black,
            ),
    ),
  );
}

final class _UnavailableTrailer extends StatelessWidget {
  const _UnavailableTrailer({required this.videoId});
  final String videoId;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 16 / 9,
    child: Stack(
      fit: StackFit.expand,
      children: [
        Image.network(
          'https://i.ytimg.com/vi/$videoId/hqdefault.jpg',
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const ColoredBox(color: Color(0xff17171c)),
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
        Center(
          child: FilledButton.icon(
            onPressed: () => launchUrl(
              Uri.parse('https://www.youtube.com/watch?v=$videoId'),
              mode: LaunchMode.externalApplication,
            ),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xffff0033),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
            ),
            icon: const Icon(Icons.open_in_new_rounded),
            label: const Text(
              'مشاهدة التريلر على YouTube',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ),
      ],
    ),
  );
}

final class _EpisodesSection extends StatefulWidget {
  const _EpisodesSection({
    super.key,
    required this.episodes,
    required this.initialSeason,
    required this.play,
  });
  final List<Video> episodes;
  final int? initialSeason;
  final ValueChanged<Video> play;

  @override
  State<_EpisodesSection> createState() => _EpisodesSectionState();
}

enum _EpisodeSort { oldestFirst, newestFirst }

final class _EpisodesSectionState extends State<_EpisodesSection> {
  static const _pageSize = 10;
  final _episodeSearchController = TextEditingController();
  final _episodeSearchFocusNode = FocusNode();
  late List<SeasonGroup> _seasons;
  late int _selectedSeason;
  int _visibleCount = _pageSize;
  String _episodeSearchQuery = '';
  bool _searchExpanded = false;
  _EpisodeSort _sort = _EpisodeSort.oldestFirst;

  @override
  void initState() {
    super.initState();
    _updateGroups();
  }

  @override
  void didUpdateWidget(covariant _EpisodesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.episodes != widget.episodes) _updateGroups();
  }

  @override
  void dispose() {
    _episodeSearchController.dispose();
    _episodeSearchFocusNode.dispose();
    super.dispose();
  }

  void _updateGroups() {
    _seasons = groupEpisodesBySeason(widget.episodes);
    _selectedSeason =
        _seasons.any((item) => item.seasonNumber == widget.initialSeason)
        ? widget.initialSeason!
        : _seasons.first.seasonNumber;
    _visibleCount = _pageSize;
    _episodeSearchQuery = '';
    _searchExpanded = false;
    _episodeSearchController.clear();
  }

  SeasonGroup get _currentSeason =>
      _seasons.firstWhere((item) => item.seasonNumber == _selectedSeason);

  List<Video> get _sortedEpisodes => _sort == _EpisodeSort.oldestFirst
      ? _currentSeason.episodes
      : _currentSeason.episodes.reversed.toList(growable: false);

  List<Video> get _visibleEpisodes {
    if (_episodeSearchQuery.isNotEmpty) {
      return _sortedEpisodes
          .where(
            (episode) =>
                episode.episodeNumber?.toString().contains(
                  _episodeSearchQuery,
                ) ==
                true,
          )
          .toList(growable: false);
    }
    return _sortedEpisodes.take(_visibleCount).toList(growable: false);
  }

  bool get _hasMore =>
      _episodeSearchQuery.isEmpty &&
      _visibleCount < _currentSeason.episodes.length;

  void loadMore() {
    if (!_hasMore) return;
    setState(() => _visibleCount += _pageSize);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          const Expanded(child: _SectionTitle('الحلقات')),
          if (_seasons.length > 1)
            DropdownButton<int>(
              value: _selectedSeason,
              underline: const SizedBox.shrink(),
              items: _seasons
                  .map(
                    (season) => DropdownMenuItem(
                      value: season.seasonNumber,
                      child: Text('الموسم ${season.seasonNumber}'),
                    ),
                  )
                  .toList(growable: false),
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  _selectedSeason = value;
                  _visibleCount = _pageSize;
                  _episodeSearchQuery = '';
                  _searchExpanded = false;
                  _episodeSearchController.clear();
                });
              },
            )
          else
            Text(
              'الموسم $_selectedSeason',
              style: const TextStyle(color: Colors.white70),
            ),
          PopupMenuButton<_EpisodeSort>(
            tooltip: 'ترتيب الحلقات',
            initialValue: _sort,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white38),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.sort_rounded, size: 20),
                  SizedBox(width: 6),
                  Text('ترتيب'),
                ],
              ),
            ),
            onSelected: (value) {
              setState(() {
                _sort = value;
                _visibleCount = _pageSize;
              });
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: _EpisodeSort.oldestFirst,
                child: Text('من الأقدم للأحدث'),
              ),
              PopupMenuItem(
                value: _EpisodeSort.newestFirst,
                child: Text('من الأحدث للأقدم'),
              ),
            ],
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          '${_currentSeason.episodes.length} حلقة',
          style: const TextStyle(color: Colors.white54),
        ),
      ),
      if (_currentSeason.episodes.length > 25) ...[
        const SizedBox(height: 12),
        if (!_searchExpanded)
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () {
                setState(() => _searchExpanded = true);
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => _episodeSearchFocusNode.requestFocus(),
                );
              },
              icon: const Icon(Icons.search_rounded),
              label: const Text('البحث عن حلقة'),
            ),
          )
        else
          TextField(
            controller: _episodeSearchController,
            focusNode: _episodeSearchFocusNode,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'البحث ضمن أرقام الحلقات',
              hintText: 'مثال: 2 يعرض 2 و12 و20...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: IconButton(
                tooltip: 'إغلاق البحث',
                onPressed: () {
                  _episodeSearchController.clear();
                  _episodeSearchFocusNode.unfocus();
                  setState(() {
                    _episodeSearchQuery = '';
                    _searchExpanded = false;
                  });
                },
                icon: const Icon(Icons.close_rounded),
              ),
              border: const OutlineInputBorder(),
            ),
            onChanged: (value) {
              setState(() => _episodeSearchQuery = value.trim());
            },
          ),
      ],
      const SizedBox(height: 12),
      if (_episodeSearchQuery.isNotEmpty && _visibleEpisodes.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(child: Text('لا توجد حلقة بهذا الرقم')),
        ),
      ..._visibleEpisodes.map(
        (episode) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => widget.play(episode),
            child: SizedBox(
              height: 92,
              child: Row(
                children: [
                  SizedBox(
                    width: 142,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _Artwork(
                            url: episode.thumbnailUrl ?? episode.imageUrl,
                          ),
                          const Center(
                            child: Icon(
                              Icons.play_circle_fill_rounded,
                              size: 34,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          episode.episodeNumber == null
                              ? episode.titleFor('ar')
                              : 'الحلقة ${episode.episodeNumber}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        if (episode.season != null) ...[
                          const SizedBox(height: 5),
                          Text(
                            'الموسم ${episode.season}',
                            style: const TextStyle(color: Colors.white54),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_left_rounded),
                ],
              ),
            ),
          ),
        ),
      ),
      if (_hasMore)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Center(
            child: Text(
              'مرّر للأسفل لتحميل المزيد',
              style: TextStyle(color: Colors.white54),
            ),
          ),
        ),
    ],
  );
}

final class _MetaChip extends StatelessWidget {
  const _MetaChip(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Colors.white10,
      borderRadius: BorderRadius.circular(7),
      border: Border.all(color: Colors.white12),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      child: Text(label, style: const TextStyle(fontSize: 13)),
    ),
  );
}

final class _CreditCard extends StatelessWidget {
  const _CreditCard(this.credit);
  final StaffCredit credit;

  @override
  Widget build(BuildContext context) => Container(
    width: 132,
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .06),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          credit.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 3),
        Text(
          _role(credit.role),
          style: const TextStyle(color: Colors.white54, fontSize: 12),
        ),
      ],
    ),
  );

  String _role(int? role) => switch (role) {
    1 => 'مخرج',
    2 => 'ممثل',
    3 => 'كاتب',
    _ => 'طاقم العمل',
  };
}

final class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);
  final String title;
  @override
  Widget build(BuildContext context) => Text(
    title,
    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
  );
}

final class _Artwork extends StatelessWidget {
  const _Artwork({required this.url});
  final Uri? url;
  @override
  Widget build(BuildContext context) => url == null
      ? const ColoredBox(
          color: Color(0xff24242b),
          child: Center(
            child: Icon(Icons.movie_outlined, size: 44, color: Colors.white24),
          ),
        )
      : Image.network(
          url.toString(),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const ColoredBox(
            color: Color(0xff24242b),
            child: Center(child: Icon(Icons.movie_outlined, size: 44)),
          ),
        );
}

final class _InlineError extends StatelessWidget {
  const _InlineError({required this.error, required this.retry});
  final Object error;
  final Future<void> Function() retry;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.red.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      children: [
        const Text('تعذر جلب التفاصيل الكاملة'),
        const SizedBox(height: 5),
        Text('$error', maxLines: 2, textAlign: TextAlign.center),
        TextButton.icon(
          onPressed: retry,
          icon: const Icon(Icons.refresh),
          label: const Text('إعادة المحاولة'),
        ),
      ],
    ),
  );
}
