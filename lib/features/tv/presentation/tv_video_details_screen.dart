import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../catalog/domain/models/video.dart';
import '../../catalog/domain/repositories/catalog_repository.dart';
import '../../details/domain/season_group.dart';
import '../../history/domain/repositories/watch_history_repository.dart';
import '../../playback/domain/repositories/playback_repository.dart';
import '../../playback/presentation/sample_video_player_screen.dart';

final class TvVideoDetailsScreen extends StatefulWidget {
  const TvVideoDetailsScreen({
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
  State<TvVideoDetailsScreen> createState() => _TvVideoDetailsScreenState();
}

final class _TvVideoDetailsScreenState extends State<TvVideoDetailsScreen> {
  late Video _video = widget.initialVideo;
  List<SeasonGroup> _seasons = const [];
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final video = await widget.catalogRepository.getVideo(
        widget.initialVideo.id,
        refresh: true,
      );
      var seasons = const <SeasonGroup>[];
      if (video.kind == 2) {
        final rootId = video.rootSeriesId != null && video.rootSeriesId != '0'
            ? video.rootSeriesId!
            : video.id;
        seasons = groupEpisodesBySeason(
          await widget.catalogRepository.getSeason(rootId),
        );
      }
      if (!mounted) return;
      setState(() {
        _video = video;
        _seasons = seasons;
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

  void _play([Video? selectedVideo]) {
    final video =
        selectedVideo ??
        (_seasons.isNotEmpty && _seasons.first.episodes.isNotEmpty
            ? _seasons.first.episodes.first
            : _video);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SampleVideoPlayerScreen(
          video: video,
          catalogRepository: widget.catalogRepository,
          playbackRepository: widget.playbackRepository,
          watchHistoryRepository: widget.watchHistoryRepository,
          isTv: true,
        ),
      ),
    );
  }

  void _openEpisodes() {
    if (_seasons.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            _TvEpisodesScreen(series: _video, seasons: _seasons, play: _play),
      ),
    );
  }

  Future<void> _openTrailer() async {
    final url = _video.trailerUrl;
    if (url == null) return;
    await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          _TvDetailsImage(url: _video.imageUrl ?? _video.thumbnailUrl),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [Color(0x33101014), Color(0xff101014)],
                stops: [.12, .72],
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black26, Colors.transparent, Color(0xff101014)],
                stops: [0, .65, 1],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 58, vertical: 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _TvBackButton(onPressed: () => Navigator.maybePop(context)),
                  const Spacer(),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _video.titleFor('ar'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 44,
                            height: 1.1,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        if (_video.englishTitle.isNotEmpty &&
                            _video.englishTitle != _video.titleFor('ar')) ...[
                          const SizedBox(height: 8),
                          Text(
                            _video.englishTitle,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 20,
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        Wrap(
                          spacing: 12,
                          runSpacing: 10,
                          children: [
                            if ((_video.rating ?? 0) > 0)
                              _TvMeta(
                                '★ ${_video.rating!.toStringAsFixed(1)}',
                                highlighted: true,
                              ),
                            if (_video.year != null) _TvMeta('${_video.year}'),
                            if (_video.duration != null)
                              _TvMeta(_duration(_video.duration!)),
                            ..._video.categories
                                .where((item) => item.arabicTitle.isNotEmpty)
                                .take(3)
                                .map((item) => _TvMeta(item.arabicTitle)),
                          ],
                        ),
                        if (_description.isNotEmpty) ...[
                          const SizedBox(height: 20),
                          Text(
                            _description,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 18,
                              height: 1.55,
                            ),
                          ),
                        ],
                        const SizedBox(height: 26),
                        if (_loading)
                          const SizedBox(
                            width: 32,
                            height: 32,
                            child: CircularProgressIndicator(),
                          )
                        else if (_error != null)
                          FilledButton.tonalIcon(
                            autofocus: true,
                            onPressed: _load,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('إعادة تحميل المعلومات'),
                          )
                        else
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _TvActionButton(
                                autofocus: true,
                                onPressed: () => _play(),
                                icon: Icons.play_arrow_rounded,
                                label: _video.kind == 2
                                    ? 'بدء المشاهدة'
                                    : 'تشغيل الفيلم',
                              ),
                              if (_video.kind == 2 && _seasons.isNotEmpty) ...[
                                const SizedBox(width: 10),
                                _TvActionButton(
                                  onPressed: _openEpisodes,
                                  icon: Icons.video_library_rounded,
                                  label: 'الحلقات',
                                ),
                              ],
                              if (_video.trailerUrl != null) ...[
                                const SizedBox(width: 10),
                                _TvActionButton(
                                  onPressed: _openTrailer,
                                  icon: Icons.ondemand_video_rounded,
                                  label: 'الإعلان الرسمي',
                                ),
                              ],
                            ],
                          ),
                      ],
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

  String get _description => _video.arabicDescription?.trim().isNotEmpty == true
      ? _video.arabicDescription!.trim()
      : _video.englishDescription?.trim() ?? '';

  static String _duration(Duration value) {
    final hours = value.inHours;
    final minutes = value.inMinutes.remainder(60);
    return hours > 0 ? '$hours س $minutes د' : '$minutes دقيقة';
  }
}

final class _TvEpisodesScreen extends StatefulWidget {
  const _TvEpisodesScreen({
    required this.series,
    required this.seasons,
    required this.play,
  });
  final Video series;
  final List<SeasonGroup> seasons;
  final ValueChanged<Video> play;

  @override
  State<_TvEpisodesScreen> createState() => _TvEpisodesScreenState();
}

final class _TvEpisodesScreenState extends State<_TvEpisodesScreen> {
  late int _selectedSeason = widget.seasons.first.seasonNumber;
  bool _newestFirst = false;

  SeasonGroup get _season => widget.seasons.firstWhere(
    (season) => season.seasonNumber == _selectedSeason,
  );

  List<Video> get _episodes {
    final episodes = [..._season.episodes];
    episodes.sort((a, b) {
      final comparison = (a.episodeNumber ?? 0).compareTo(b.episodeNumber ?? 0);
      return _newestFirst ? -comparison : comparison;
    });
    return episodes;
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      backgroundColor: const Color(0xff101014),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(44, 22, 44, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _TvBackButton(onPressed: () => Navigator.pop(context)),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.series.titleFor('ar'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 27,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          '${_season.episodes.length} حلقة',
                          style: const TextStyle(color: Colors.white60),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'الحلقات',
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              _TvEpisodeSortButton(
                                label: 'من أول حلقة',
                                selected: !_newestFirst,
                                onPressed: () =>
                                    setState(() => _newestFirst = false),
                              ),
                              const SizedBox(width: 8),
                              _TvEpisodeSortButton(
                                label: 'الأحدث أولاً',
                                selected: _newestFirst,
                                onPressed: () =>
                                    setState(() => _newestFirst = true),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Expanded(
                            child: ListView.separated(
                              key: ValueKey('$_selectedSeason-$_newestFirst'),
                              itemCount: _episodes.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (_, index) {
                                final episode = _episodes[index];
                                return _TvEpisodeCard(
                                  episode: episode,
                                  onPressed: () => widget.play(episode),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 28),
                    Container(width: 1, color: Colors.white12),
                    const SizedBox(width: 28),
                    SizedBox(
                      width: 270,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'المواسم',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Expanded(
                            child: ListView.separated(
                              itemCount: widget.seasons.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (_, index) {
                                final season = widget.seasons[index];
                                return _TvSeasonButton(
                                  label: 'الموسم ${season.seasonNumber}',
                                  episodeCount: season.episodes.length,
                                  selected:
                                      season.seasonNumber == _selectedSeason,
                                  autofocus: index == 0,
                                  onPressed: () => setState(
                                    () => _selectedSeason = season.seasonNumber,
                                  ),
                                );
                              },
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
    ),
  );
}

final class _TvEpisodeSortButton extends StatefulWidget {
  const _TvEpisodeSortButton({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  State<_TvEpisodeSortButton> createState() => _TvEpisodeSortButtonState();
}

final class _TvEpisodeSortButtonState extends State<_TvEpisodeSortButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: _focused ? 1.04 : 1,
    duration: const Duration(milliseconds: 130),
    child: FilledButton(
      onFocusChange: (focused) => setState(() => _focused = focused),
      onPressed: widget.onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size(150, 46),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        backgroundColor: _focused
            ? const Color(0xffe3e3e6)
            : widget.selected
            ? Colors.white24
            : const Color(0xff18181d),
        foregroundColor: _focused ? Colors.black : Colors.white,
        side: BorderSide(
          color: _focused ? const Color(0xfff4f4f5) : Colors.white24,
          width: _focused ? 2.5 : 1,
        ),
      ),
      child: Text(
        widget.label,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
      ),
    ),
  );
}

final class _TvSeasonButton extends StatefulWidget {
  const _TvSeasonButton({
    required this.label,
    required this.episodeCount,
    required this.selected,
    required this.onPressed,
    this.autofocus = false,
  });
  final String label;
  final int episodeCount;
  final bool selected;
  final VoidCallback onPressed;
  final bool autofocus;

  @override
  State<_TvSeasonButton> createState() => _TvSeasonButtonState();
}

final class _TvSeasonButtonState extends State<_TvSeasonButton> {
  late final FocusNode _focusNode = FocusNode()..addListener(_changed);
  bool _focused = false;

  void _changed() {
    if (mounted) setState(() => _focused = _focusNode.hasFocus);
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: 50,
    child: FilledButton(
      focusNode: _focusNode,
      autofocus: widget.autofocus,
      onPressed: widget.onPressed,
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 15),
        alignment: Alignment.centerRight,
        backgroundColor: _focused
            ? const Color(0xffe3e3e6)
            : widget.selected
            ? Colors.white24
            : const Color(0xff18181d),
        foregroundColor: _focused ? Colors.black : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        side: BorderSide(
          color: _focused ? Colors.white : Colors.white12,
          width: _focused ? 2 : 1,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              widget.label,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Text(
            '${widget.episodeCount}',
            style: TextStyle(
              fontSize: 13,
              color: _focused ? Colors.black54 : Colors.white54,
            ),
          ),
        ],
      ),
    ),
  );
}

final class _TvEpisodeCard extends StatefulWidget {
  const _TvEpisodeCard({required this.episode, required this.onPressed});
  final Video episode;
  final VoidCallback onPressed;

  @override
  State<_TvEpisodeCard> createState() => _TvEpisodeCardState();
}

final class _TvEpisodeCardState extends State<_TvEpisodeCard> {
  late final FocusNode _focusNode = FocusNode()..addListener(_changed);
  bool _focused = false;

  void _changed() {
    if (mounted) setState(() => _focused = _focusNode.hasFocus);
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final episode = widget.episode;
    final description = episode.arabicDescription?.trim().isNotEmpty == true
        ? episode.arabicDescription!.trim()
        : episode.englishDescription?.trim() ?? '';
    return AnimatedScale(
      scale: _focused ? 1.008 : 1,
      duration: const Duration(milliseconds: 120),
      child: Material(
        color: _focused ? const Color(0xff28282e) : const Color(0xff19191e),
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          focusNode: _focusNode,
          onTap: widget.onPressed,
          child: Container(
            height: 116,
            decoration: BoxDecoration(
              border: Border.all(
                color: _focused ? Colors.white : Colors.white12,
                width: _focused ? 3 : 1,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 205,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _TvDetailsImage(
                        url: episode.imageUrl ?? episode.thumbnailUrl,
                      ),
                      const Center(
                        child: CircleAvatar(
                          backgroundColor: Color(0xaa000000),
                          child: Icon(Icons.play_arrow_rounded),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'الحلقة ${episode.episodeNumber ?? ''}',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            if (episode.duration != null)
                              Text(
                                _TvVideoDetailsScreenState._duration(
                                  episode.duration!,
                                ),
                                style: const TextStyle(color: Colors.white60),
                              ),
                          ],
                        ),
                        if (episode.titleFor('ar').isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            episode.titleFor('ar'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                            ),
                          ),
                        ],
                        if (description.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 14),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final class _TvBackButton extends StatefulWidget {
  const _TvBackButton({required this.onPressed});
  final VoidCallback onPressed;

  @override
  State<_TvBackButton> createState() => _TvBackButtonState();
}

final class _TvBackButtonState extends State<_TvBackButton> {
  late final FocusNode _focusNode;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode(debugLabel: 'tv-details-back')
      ..addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (mounted) setState(() => _focused = _focusNode.hasFocus);
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: _focused ? 1.08 : 1,
    duration: const Duration(milliseconds: 120),
    child: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: _focused ? const Color(0xffd8d8dc) : Colors.transparent,
          width: 2,
        ),
      ),
      child: IconButton.filledTonal(
        focusNode: _focusNode,
        tooltip: 'رجوع',
        onPressed: widget.onPressed,
        style: IconButton.styleFrom(
          backgroundColor: _focused ? const Color(0xffe3e3e6) : Colors.black54,
          foregroundColor: _focused ? Colors.black : Colors.white,
        ),
        icon: const Icon(Icons.arrow_forward_rounded, size: 30),
      ),
    ),
  );
}

final class _TvActionButton extends StatefulWidget {
  const _TvActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.autofocus = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool autofocus;

  @override
  State<_TvActionButton> createState() => _TvActionButtonState();
}

final class _TvActionButtonState extends State<_TvActionButton> {
  late final FocusNode _focusNode;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode(debugLabel: 'tv-details-${widget.label}')
      ..addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (mounted) setState(() => _focused = _focusNode.hasFocus);
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: _focused ? 1.04 : 1,
    duration: const Duration(milliseconds: 130),
    child: FilledButton.icon(
      focusNode: _focusNode,
      autofocus: widget.autofocus,
      onPressed: widget.onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size(185, 50),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        backgroundColor: _focused ? const Color(0xffe3e3e6) : Colors.black54,
        foregroundColor: _focused ? Colors.black : Colors.white,
        side: BorderSide(
          color: _focused ? const Color(0xfff4f4f5) : Colors.white38,
          width: _focused ? 2.5 : 1.5,
        ),
      ),
      icon: Icon(widget.icon, size: 23),
      label: Text(
        widget.label,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.fade,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
      ),
    ),
  );
}

final class _TvMeta extends StatelessWidget {
  const _TvMeta(this.label, {this.highlighted = false});
  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
    decoration: BoxDecoration(
      color: highlighted ? const Color(0xffe5ad32) : Colors.black54,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: Colors.white24),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: highlighted ? Colors.black : Colors.white,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

final class _TvDetailsImage extends StatelessWidget {
  const _TvDetailsImage({required this.url});
  final Uri? url;

  @override
  Widget build(BuildContext context) => url == null
      ? const ColoredBox(color: Color(0xff101014))
      : Image.network(
          url.toString(),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const ColoredBox(color: Color(0xff101014)),
        );
}
