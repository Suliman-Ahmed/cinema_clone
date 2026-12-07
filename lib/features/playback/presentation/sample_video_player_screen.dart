import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../catalog/domain/models/video.dart';
import '../../catalog/domain/repositories/catalog_repository.dart';
import '../../history/domain/models/watch_progress.dart';
import '../../history/domain/repositories/watch_history_repository.dart';
import '../data/subtitle_loader.dart';
import '../domain/models/subtitle_cue.dart';
import '../domain/models/transcode.dart';
import '../domain/repositories/playback_repository.dart';

final class SampleVideoPlayerScreen extends StatefulWidget {
  const SampleVideoPlayerScreen({
    required this.video,
    required this.catalogRepository,
    required this.playbackRepository,
    required this.watchHistoryRepository,
    this.isTv = false,
    super.key,
  });

  final Video video;
  final CatalogRepository catalogRepository;
  final PlaybackRepository playbackRepository;
  final WatchHistoryRepository watchHistoryRepository;
  final bool isTv;

  @override
  State<SampleVideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

final class _VideoPlayerScreenState extends State<SampleVideoPlayerScreen>
    with WidgetsBindingObserver {
  final SubtitleLoader _subtitleLoader = SubtitleLoader();
  final FocusNode _tvPlayerFocusNode = FocusNode(debugLabel: 'tv-player');
  final FocusNode _tvSeekFocusNode = FocusNode(debugLabel: 'tv-seek');
  late final List<FocusNode> _tvControlFocusNodes = List.generate(
    5,
    (index) => FocusNode(debugLabel: 'tv-control-$index'),
  );
  late Video _video = widget.video;
  VideoPlayerController? _controller;
  List<Transcode> _transcodes = const [];
  Transcode? _selectedTranscode;
  SubtitleTrack? _selectedSubtitle;
  List<SubtitleCue> _subtitleCues = const [];
  Timer? _controlsTimer;
  Object? _error;
  bool _loading = true;
  bool _subtitleLoading = false;
  bool _controlsVisible = true;
  bool _fullscreen = true;
  DeviceOrientation _landscapeOrientation = DeviceOrientation.landscapeLeft;
  bool _refreshingLink = false;
  bool _attemptedLinkRecovery = false;
  Duration _lastPosition = Duration.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_enterLandscapeMode());
    unawaited(_load(refreshDetails: true));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(_controller?.pause());
      unawaited(_saveProgress());
    }
  }

  Future<void> _load({
    int? requestedResolution,
    Duration? resumeAt,
    bool refreshDetails = false,
  }) async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final futures = await Future.wait<Object>([
        widget.playbackRepository.getTranscodes(_video.id),
        if (refreshDetails)
          widget.catalogRepository.getVideo(_video.id, refresh: true)
        else
          Future.value(_video),
      ]);
      final transcodes = futures[0] as List<Transcode>;
      _video = futures[1] as Video;
      if (transcodes.isEmpty) throw StateError('No playable video files');
      final selected = requestedResolution == null
          ? _bestDefaultQuality(transcodes)
          : transcodes.firstWhere(
              (item) => item.verticalResolution == requestedResolution,
              orElse: () => _bestDefaultQuality(transcodes),
            );
      await _open(selected, transcodes, resumeAt: resumeAt);
      if (_selectedSubtitle == null && _video.translations.isNotEmpty) {
        unawaited(_selectSubtitle(_preferredSubtitle(_video.translations)));
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Transcode _bestDefaultQuality(List<Transcode> items) {
    final sorted = [...items]
      ..sort((a, b) => a.verticalResolution.compareTo(b.verticalResolution));
    final suitable = sorted
        .where((item) => item.verticalResolution <= (widget.isTv ? 1080 : 720))
        .toList();
    return suitable.isEmpty ? sorted.first : suitable.last;
  }

  Future<void> _open(
    Transcode transcode,
    List<Transcode> transcodes, {
    Duration? resumeAt,
  }) async {
    final oldController = _controller;
    final oldPosition = resumeAt ?? oldController?.value.position;
    oldController?.removeListener(_onPlayerChanged);
    await oldController?.dispose();

    final controller = VideoPlayerController.networkUrl(transcode.url);
    await controller.initialize();
    final resumePosition = oldPosition ?? await _savedPosition();
    if (_validSeek(resumePosition, controller.value.duration)) {
      await controller.seekTo(resumePosition);
    }
    controller.addListener(_onPlayerChanged);
    await controller.play();
    if (!mounted) {
      await controller.dispose();
      return;
    }
    setState(() {
      _controller = controller;
      _selectedTranscode = transcode;
      _transcodes = transcodes;
      _loading = false;
      _lastPosition = controller.value.position;
    });
    _scheduleControlsHide();
  }

  bool _validSeek(Duration position, Duration duration) =>
      position > Duration.zero &&
      duration > Duration.zero &&
      position < duration;

  Future<Duration> _savedPosition() async {
    final history = await widget.watchHistoryRepository.getHistory();
    for (final item in history) {
      if (item.videoId == _video.id && item.fraction < .90) {
        return item.position;
      }
    }
    return Duration.zero;
  }

  void _onPlayerChanged() {
    final controller = _controller;
    if (controller == null) return;
    final value = controller.value;
    if (value.isInitialized &&
        value.position >= Duration.zero &&
        value.position <= value.duration) {
      _lastPosition = value.position;
    }
    if (value.hasError && !_attemptedLinkRecovery && !_refreshingLink) {
      unawaited(_recoverExpiredLink());
    }
    if (mounted) setState(() {});
  }

  Future<void> _recoverExpiredLink() async {
    _attemptedLinkRecovery = true;
    _refreshingLink = true;
    final resolution = _selectedTranscode?.verticalResolution;
    await _load(
      requestedResolution: resolution,
      resumeAt: _lastPosition,
      refreshDetails: true,
    );
    _refreshingLink = false;
  }

  Future<void> _saveProgress() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final duration = controller.value.duration;
    final position = controller.value.position;
    if (duration <= Duration.zero ||
        position < Duration.zero ||
        position > duration) {
      return;
    }
    await widget.watchHistoryRepository.saveProgress(
      WatchProgress(
        videoId: _video.id,
        position: position,
        duration: duration,
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<void> _changeQuality(Transcode transcode) async {
    final position = _controller?.value.position ?? Duration.zero;
    await _saveProgress();
    await _load(
      requestedResolution: transcode.verticalResolution,
      resumeAt: position,
    );
  }

  SubtitleTrack _preferredSubtitle(List<SubtitleTrack> tracks) {
    int score(SubtitleTrack track) {
      final value = '${track.language} ${track.name}'.toLowerCase();
      var result = value.contains('ar') || value.contains('arab') ? 10 : 0;
      if (track.extension.toLowerCase() == 'vtt') result += 2;
      return result;
    }

    final sorted = [...tracks]..sort((a, b) => score(b).compareTo(score(a)));
    return sorted.first;
  }

  Future<void> _selectSubtitle(SubtitleTrack? track) async {
    if (track == null) {
      setState(() {
        _selectedSubtitle = null;
        _subtitleCues = const [];
      });
      return;
    }
    setState(() => _subtitleLoading = true);
    try {
      final cues = await _subtitleLoader.load(track);
      if (!mounted) return;
      setState(() {
        _selectedSubtitle = track;
        _subtitleCues = cues;
        _subtitleLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _selectedSubtitle = null;
        _subtitleCues = const [];
        _subtitleLoading = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تعذر تحميل ملف الترجمة')));
    }
  }

  SubtitleCue? get _activeCue {
    final position = _controller?.value.position;
    if (position == null) return null;
    for (final cue in _subtitleCues) {
      if (position >= cue.start && position <= cue.end) return cue;
      if (cue.start > position) break;
    }
    return null;
  }

  IntroSegment? get _activeIntro {
    final position = _controller?.value.position;
    if (position == null) return null;
    for (final segment in _video.introSegments) {
      if (position >= segment.start && position < segment.end) return segment;
    }
    return null;
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) {
      _scheduleControlsHide();
    } else if (widget.isTv) {
      _tvPlayerFocusNode.requestFocus();
    }
  }

  void _showTvControls() {
    if (_controlsVisible) return;
    setState(() => _controlsVisible = true);
    _scheduleControlsHide();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _tvControlFocusNodes[1].requestFocus();
    });
  }

  KeyEventResult _onTvKeyEvent(FocusNode node, KeyEvent event) {
    if (!widget.isTv || event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.mediaPlayPause) {
      final controller = _controller;
      if (controller != null) {
        controller.value.isPlaying ? controller.pause() : controller.play();
        setState(() {});
      }
      return KeyEventResult.handled;
    }
    if (_controlsVisible) {
      if (key == LogicalKeyboardKey.arrowDown) {
        _tvSeekFocusNode.requestFocus();
        _scheduleControlsHide();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowLeft ||
          key == LogicalKeyboardKey.arrowRight) {
        final current = _tvControlFocusNodes.indexWhere(
          (focusNode) => focusNode.hasFocus,
        );
        final safeCurrent = current < 0 ? 1 : current;
        final delta = key == LogicalKeyboardKey.arrowRight ? 1 : -1;
        final next = (safeCurrent + delta).clamp(
          0,
          _tvControlFocusNodes.length - 1,
        );
        _tvControlFocusNodes[next].requestFocus();
        _scheduleControlsHide();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      unawaited(_seekRelative(-10));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      unawaited(_seekRelative(10));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown) {
      _showTvControls();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _scheduleControlsHide() {
    _controlsTimer?.cancel();
    _controlsTimer = Timer(Duration(seconds: widget.isTv ? 6 : 3), () {
      if (mounted && _controller?.value.isPlaying == true) {
        setState(() => _controlsVisible = false);
        if (widget.isTv) _tvPlayerFocusNode.requestFocus();
      }
    });
  }

  Future<void> _toggleFullscreen() async {
    _fullscreen = !_fullscreen;
    if (_fullscreen) {
      await _enterLandscapeMode();
    } else {
      await _restoreSystemUi();
    }
    if (mounted) setState(() {});
  }

  Future<void> _enterLandscapeMode() async {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (widget.isTv) return;
    await SystemChrome.setPreferredOrientations([_landscapeOrientation]);
  }

  Future<void> _rotateLandscape() async {
    _landscapeOrientation =
        _landscapeOrientation == DeviceOrientation.landscapeLeft
        ? DeviceOrientation.landscapeRight
        : DeviceOrientation.landscapeLeft;
    if (!_fullscreen) {
      setState(() => _fullscreen = true);
    }
    await _enterLandscapeMode();
    if (mounted) setState(() {});
  }

  Future<void> _restoreSystemUi() async {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    if (widget.isTv) return;
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  }

  Future<void> _exitPlayer() async {
    await _saveProgress();
    if (_fullscreen) {
      setState(() => _fullscreen = false);
      await _restoreSystemUi();
      await WidgetsBinding.instance.endOfFrame;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _seekRelative(int seconds) async {
    final controller = _controller;
    if (controller == null) return;
    final target = controller.value.position + Duration(seconds: seconds);
    final safe = target < Duration.zero
        ? Duration.zero
        : target > controller.value.duration
        ? controller.value.duration
        : target;
    await controller.seekTo(safe);
    _scheduleControlsHide();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controlsTimer?.cancel();
    _tvPlayerFocusNode.dispose();
    _tvSeekFocusNode.dispose();
    for (final focusNode in _tvControlFocusNodes) {
      focusNode.dispose();
    }
    unawaited(_saveProgress());
    _controller?.removeListener(_onPlayerChanged);
    _controller?.dispose();
    unawaited(_restoreSystemUi());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_fullscreen,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) return;
      if (widget.isTv && !_controlsVisible) {
        _showTvControls();
      } else {
        unawaited(_exitPlayer());
      }
    },
    child: Scaffold(
      backgroundColor: Colors.black,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _ErrorView(error: _error!, onRetry: _load)
          : SafeArea(
              top: !_fullscreen,
              bottom: !_fullscreen,
              child: Center(child: _player()),
            ),
    ),
  );

  Widget _player() {
    final controller = _controller!;
    final cue = _activeCue;
    final intro = _activeIntro;
    return Focus(
      focusNode: _tvPlayerFocusNode,
      autofocus: widget.isTv,
      onKeyEvent: _onTvKeyEvent,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggleControls,
        child: AspectRatio(
          aspectRatio: controller.value.aspectRatio,
          child: Stack(
            fit: StackFit.expand,
            children: [
              VideoPlayer(controller),
              if (cue != null)
                Positioned(
                  left: 22,
                  right: 22,
                  bottom: _controlsVisible ? 86 : 28,
                  child: Text(
                    cue.text,
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(
                      fontSize: 20,
                      height: 1.35,
                      color: Colors.white,
                      shadows: [
                        Shadow(color: Colors.black, blurRadius: 4),
                        Shadow(color: Colors.black, blurRadius: 8),
                      ],
                    ),
                  ),
                ),
              if (intro != null)
                Positioned(
                  right: 18,
                  bottom: _controlsVisible ? 102 : 22,
                  child: FilledButton(
                    onPressed: () => controller.seekTo(intro.end),
                    child: const Text('تخطي المقدمة'),
                  ),
                ),
              AnimatedOpacity(
                opacity: _controlsVisible ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: IgnorePointer(
                  ignoring: !_controlsVisible,
                  child: _ControlsOverlay(
                    title: _video.titleFor('ar'),
                    controller: controller,
                    fullscreen: _fullscreen,
                    subtitleLoading: _subtitleLoading,
                    tvMode: widget.isTv,
                    tvFocusNodes: _tvControlFocusNodes,
                    tvSeekFocusNode: _tvSeekFocusNode,
                    onBack: _exitPlayer,
                    onTogglePlay: () {
                      controller.value.isPlaying
                          ? controller.pause()
                          : controller.play();
                      setState(() {});
                      _scheduleControlsHide();
                    },
                    onBackward: () => _seekRelative(-10),
                    onForward: () => _seekRelative(10),
                    onSeekInteraction: _scheduleControlsHide,
                    onFullscreen: _toggleFullscreen,
                    onRotate: _rotateLandscape,
                    onQuality: _showQualityMenu,
                    onSubtitles: _showSubtitleMenu,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showQualityMenu() async {
    _controlsTimer?.cancel();
    if (widget.isTv) {
      final selected = await showDialog<Transcode>(
        context: context,
        builder: (context) => _TvOptionsDialog<Transcode>(
          title: 'جودة الفيديو',
          icon: Icons.high_quality_rounded,
          options: _transcodes.reversed
              .map(
                (item) => _TvOption(
                  value: item,
                  label: item.resolution,
                  selected: item == _selectedTranscode,
                ),
              )
              .toList(growable: false),
        ),
      );
      if (selected != null && selected != _selectedTranscode) {
        await _changeQuality(selected);
      }
      _scheduleControlsHide();
      return;
    }
    final selected = await showModalBottomSheet<Transcode>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _PlayerOptionsSheet(
        title: 'جودة الفيديو',
        icon: Icons.high_quality_outlined,
        children: _transcodes.reversed
            .map(
              (item) => ListTile(
                leading: item == _selectedTranscode
                    ? const Icon(Icons.check_circle)
                    : const SizedBox(width: 24),
                title: Text(item.resolution),
                onTap: () => Navigator.pop(context, item),
              ),
            )
            .toList(growable: false),
      ),
    );
    if (selected != null && selected != _selectedTranscode) {
      await _changeQuality(selected);
    }
  }

  Future<void> _showSubtitleMenu() async {
    _controlsTimer?.cancel();
    if (widget.isTv) {
      final options = <_TvOption<Object>>[
        _TvOption(
          value: const _SubtitleOff(),
          label: 'إيقاف الترجمة',
          selected: _selectedSubtitle == null,
        ),
        ..._video.translations.map(
          (track) => _TvOption<Object>(
            value: track,
            label: track.name.isEmpty ? track.language : track.name,
            detail: track.extension.toUpperCase(),
            selected: track == _selectedSubtitle,
          ),
        ),
      ];
      final selected = await showDialog<Object>(
        context: context,
        builder: (context) => _TvOptionsDialog<Object>(
          title: 'الترجمة',
          icon: Icons.subtitles_rounded,
          options: options,
        ),
      );
      if (selected is _SubtitleOff) {
        await _selectSubtitle(null);
      } else if (selected is SubtitleTrack) {
        await _selectSubtitle(selected);
      }
      _scheduleControlsHide();
      return;
    }
    final selected = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _PlayerOptionsSheet(
        title: 'الترجمة',
        icon: Icons.subtitles_outlined,
        children: [
          ListTile(
            leading: _selectedSubtitle == null
                ? const Icon(Icons.check_circle)
                : const SizedBox(width: 24),
            title: const Text('إيقاف الترجمة'),
            onTap: () => Navigator.pop(context, const _SubtitleOff()),
          ),
          ..._video.translations.map(
            (track) => ListTile(
              leading: track == _selectedSubtitle
                  ? const Icon(Icons.check_circle)
                  : const SizedBox(width: 24),
              title: Text(track.name.isEmpty ? track.language : track.name),
              subtitle: Text(track.extension.toUpperCase()),
              onTap: () => Navigator.pop(context, track),
            ),
          ),
        ],
      ),
    );
    if (selected is _SubtitleOff) {
      await _selectSubtitle(null);
    } else if (selected is SubtitleTrack) {
      await _selectSubtitle(selected);
    }
  }
}

final class _TvOption<T> {
  const _TvOption({
    required this.value,
    required this.label,
    required this.selected,
    this.detail,
  });
  final T value;
  final String label;
  final String? detail;
  final bool selected;
}

final class _TvOptionsDialog<T> extends StatelessWidget {
  const _TvOptionsDialog({
    required this.title,
    required this.icon,
    required this.options,
  });
  final String title;
  final IconData icon;
  final List<_TvOption<T>> options;

  @override
  Widget build(BuildContext context) => AlertDialog(
    icon: Icon(icon, size: 36),
    title: Text(title, textAlign: TextAlign.center),
    content: SizedBox(
      width: 520,
      height: (options.length * 66.0).clamp(90.0, 390.0),
      child: ListView.separated(
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (_, index) {
          final option = options[index];
          return FilledButton.tonalIcon(
            autofocus:
                option.selected ||
                (!options.any((item) => item.selected) && index == 0),
            onPressed: () => Navigator.pop(context, option.value),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(58),
              alignment: AlignmentDirectional.centerStart,
            ),
            icon: Icon(
              option.selected
                  ? Icons.check_circle_rounded
                  : Icons.circle_outlined,
            ),
            label: Row(
              children: [
                Expanded(
                  child: Text(
                    option.label,
                    style: const TextStyle(fontSize: 18),
                  ),
                ),
                if (option.detail != null)
                  Text(
                    option.detail!,
                    style: const TextStyle(color: Colors.white60),
                  ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

final class _PlayerOptionsSheet extends StatelessWidget {
  const _PlayerOptionsSheet({
    required this.title,
    required this.icon,
    required this.children,
  });
  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final height = (MediaQuery.sizeOf(context).height * .82).clamp(
      180.0,
      500.0,
    );
    return SafeArea(
      child: SizedBox(
        height: height,
        child: Column(
          children: [
            ListTile(leading: Icon(icon), title: Text(title)),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                children: [
                  for (var index = 0; index < children.length; index++)
                    if (index == 0)
                      Focus(autofocus: true, child: children[index])
                    else
                      children[index],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class _SubtitleOff {
  const _SubtitleOff();
}

final class _ControlsOverlay extends StatelessWidget {
  const _ControlsOverlay({
    required this.title,
    required this.controller,
    required this.fullscreen,
    required this.subtitleLoading,
    required this.tvMode,
    required this.tvFocusNodes,
    required this.tvSeekFocusNode,
    required this.onBack,
    required this.onTogglePlay,
    required this.onBackward,
    required this.onForward,
    required this.onSeekInteraction,
    required this.onFullscreen,
    required this.onRotate,
    required this.onQuality,
    required this.onSubtitles,
  });
  final String title;
  final VideoPlayerController controller;
  final bool fullscreen;
  final bool subtitleLoading;
  final bool tvMode;
  final List<FocusNode> tvFocusNodes;
  final FocusNode tvSeekFocusNode;
  final VoidCallback onBack;
  final VoidCallback onTogglePlay;
  final VoidCallback onBackward;
  final VoidCallback onForward;
  final VoidCallback onSeekInteraction;
  final VoidCallback onFullscreen;
  final VoidCallback onRotate;
  final VoidCallback onQuality;
  final VoidCallback onSubtitles;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.black54, Colors.transparent, Colors.black87],
        stops: [0, .45, 1],
      ),
    ),
    child: Stack(
      children: [
        Positioned(
          top: 4,
          left: 6,
          right: 6,
          child: Row(
            children: [
              Container(
                margin: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0xffe50914),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: Colors.white, width: 1.5),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black87,
                      blurRadius: 12,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: TextButton.icon(
                  onPressed: onBack,
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    minimumSize: const Size(104, 52),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  icon: const Icon(Icons.arrow_back_rounded, size: 30),
                  label: const Text('رجوع'),
                ),
              ),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        Center(
          child: tvMode
              ? FocusTraversalGroup(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _TvPlayerButton(
                        focusNode: tvFocusNodes[0],
                        icon: Icons.replay_10_rounded,
                        label: 'ترجيع',
                        onPressed: onBackward,
                      ),
                      const SizedBox(width: 12),
                      _TvPlayerButton(
                        focusNode: tvFocusNodes[1],
                        autofocus: true,
                        icon: controller.value.isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        label: controller.value.isPlaying
                            ? 'إيقاف مؤقت'
                            : 'تشغيل',
                        primary: true,
                        onPressed: onTogglePlay,
                      ),
                      const SizedBox(width: 12),
                      _TvPlayerButton(
                        focusNode: tvFocusNodes[2],
                        icon: Icons.forward_10_rounded,
                        label: 'تقديم',
                        onPressed: onForward,
                      ),
                      const SizedBox(width: 12),
                      _TvPlayerButton(
                        focusNode: tvFocusNodes[3],
                        icon: Icons.high_quality_rounded,
                        label: 'الجودة',
                        onPressed: onQuality,
                      ),
                      const SizedBox(width: 12),
                      _TvPlayerButton(
                        focusNode: tvFocusNodes[4],
                        icon: Icons.subtitles_rounded,
                        label: 'الترجمة',
                        onPressed: subtitleLoading ? null : onSubtitles,
                      ),
                    ],
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      iconSize: 34,
                      onPressed: onBackward,
                      icon: const Icon(Icons.replay_10_rounded),
                    ),
                    const SizedBox(width: 18),
                    IconButton.filled(
                      iconSize: 42,
                      onPressed: onTogglePlay,
                      icon: Icon(
                        controller.value.isPlaying
                            ? Icons.pause
                            : Icons.play_arrow,
                      ),
                    ),
                    const SizedBox(width: 18),
                    IconButton(
                      iconSize: 34,
                      onPressed: onForward,
                      icon: const Icon(Icons.forward_10_rounded),
                    ),
                  ],
                ),
        ),
        Positioned(
          left: 10,
          right: 10,
          bottom: 4,
          child: Column(
            children: [
              if (tvMode)
                _TvSeekBar(
                  controller: controller,
                  focusNode: tvSeekFocusNode,
                  controlsFocusNode: tvFocusNodes[1],
                  onInteraction: onSeekInteraction,
                )
              else
                VideoProgressIndicator(
                  controller,
                  allowScrubbing: true,
                  padding: const EdgeInsets.symmetric(vertical: 7),
                ),
              Row(
                children: [
                  Text(
                    '${_time(controller.value.position)} / ${_time(controller.value.duration)}',
                  ),
                  const Spacer(),
                  if (!tvMode) ...[
                    IconButton(
                      tooltip: 'الجودة',
                      onPressed: onQuality,
                      icon: const Icon(Icons.high_quality_outlined),
                    ),
                    IconButton(
                      tooltip: 'الترجمة',
                      onPressed: subtitleLoading ? null : onSubtitles,
                      icon: subtitleLoading
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.subtitles_outlined),
                    ),
                  ],
                  if (!tvMode) ...[
                    IconButton(
                      tooltip: fullscreen ? 'تصغير' : 'ملء الشاشة',
                      onPressed: onFullscreen,
                      icon: Icon(
                        fullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
                      ),
                    ),
                    IconButton(
                      tooltip: 'تدوير الشاشة',
                      onPressed: onRotate,
                      icon: const Icon(Icons.screen_rotation_rounded),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );

  static String _time(Duration value) {
    final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '${value.inHours > 0 ? '${value.inHours}:' : ''}$minutes:$seconds';
  }
}

final class _TvSeekBar extends StatefulWidget {
  const _TvSeekBar({
    required this.controller,
    required this.focusNode,
    required this.controlsFocusNode,
    required this.onInteraction,
  });
  final VideoPlayerController controller;
  final FocusNode focusNode;
  final FocusNode controlsFocusNode;
  final VoidCallback onInteraction;

  @override
  State<_TvSeekBar> createState() => _TvSeekBarState();
}

final class _TvSeekBarState extends State<_TvSeekBar> {
  Duration? _preview;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_focusChanged);
  }

  void _focusChanged() {
    final focused = widget.focusNode.hasFocus;
    setState(() {
      _focused = focused;
      _preview = focused
          ? Duration(minutes: widget.controller.value.position.inMinutes)
          : null;
    });
  }

  KeyEventResult _onKeyEvent(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      widget.controlsFocusNode.requestFocus();
      widget.onInteraction();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
        event.logicalKey == LogicalKeyboardKey.arrowRight) {
      final direction = event.logicalKey == LogicalKeyboardKey.arrowRight
          ? 1
          : -1;
      final duration = widget.controller.value.duration;
      final current = _preview ?? widget.controller.value.position;
      final target = current + Duration(minutes: direction);
      setState(() {
        _preview = target < Duration.zero
            ? Duration.zero
            : target > duration
            ? duration
            : target;
      });
      widget.onInteraction();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.select ||
        event.logicalKey == LogicalKeyboardKey.enter) {
      final target = _preview;
      if (target != null) unawaited(widget.controller.seekTo(target));
      widget.onInteraction();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_focusChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final duration = widget.controller.value.duration;
    final position = _preview ?? widget.controller.value.position;
    final fraction = duration.inMilliseconds <= 0
        ? 0.0
        : (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
    return Focus(
      focusNode: widget.focusNode,
      onKeyEvent: _onKeyEvent,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
        decoration: BoxDecoration(
          color: _focused ? Colors.black87 : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: _focused ? Colors.white : Colors.transparent,
            width: 2,
          ),
        ),
        child: Column(
          children: [
            if (_focused)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  'استخدم يمين/يسار للتحرك دقيقة • OK للانتقال  ${_ControlsOverlay._time(position)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            SizedBox(
              height: _focused ? 9 : 5,
              child: LayoutBuilder(
                builder: (context, constraints) => Stack(
                  fit: StackFit.expand,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white38,
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        width: constraints.maxWidth * fraction,
                        decoration: BoxDecoration(
                          color: const Color(0xffe50914),
                          borderRadius: BorderRadius.circular(20),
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

final class _TvPlayerButton extends StatefulWidget {
  const _TvPlayerButton({
    required this.focusNode,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.autofocus = false,
    this.primary = false,
  });
  final FocusNode focusNode;
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool autofocus;
  final bool primary;

  @override
  State<_TvPlayerButton> createState() => _TvPlayerButtonState();
}

final class _TvPlayerButtonState extends State<_TvPlayerButton> {
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (mounted) setState(() => _focused = widget.focusNode.hasFocus);
  }

  @override
  void didUpdateWidget(covariant _TvPlayerButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode == widget.focusNode) return;
    oldWidget.focusNode.removeListener(_onFocusChanged);
    widget.focusNode.addListener(_onFocusChanged);
    _focused = widget.focusNode.hasFocus;
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocusChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: _focused ? 1.04 : 1,
    duration: const Duration(milliseconds: 120),
    child: FilledButton.tonalIcon(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onPressed: widget.onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size(120, 58),
        backgroundColor: _focused ? const Color(0xffe3e3e6) : Colors.black54,
        foregroundColor: _focused ? Colors.black : Colors.white,
        side: BorderSide(
          color: _focused ? const Color(0xfff4f4f5) : Colors.white24,
          width: _focused ? 2.5 : 1,
        ),
      ),
      icon: Icon(widget.icon),
      label: Text(widget.label),
    ),
  );
}

final class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.error, required this.onRetry});
  final Object error;
  final Future<void> Function({
    int? requestedResolution,
    Duration? resumeAt,
    bool refreshDetails,
  })
  onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, size: 52),
          const SizedBox(height: 12),
          const Text('تعذر تشغيل الفيديو حالياً'),
          const SizedBox(height: 8),
          Text('$error', textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => onRetry(refreshDetails: true),
            icon: const Icon(Icons.refresh),
            label: const Text('إعادة المحاولة'),
          ),
        ],
      ),
    ),
  );
}
