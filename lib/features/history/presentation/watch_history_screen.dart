import 'dart:async';

import 'package:flutter/material.dart';

import '../../catalog/domain/models/video.dart';
import '../../catalog/domain/repositories/catalog_repository.dart';
import '../../details/presentation/video_details_screen.dart';
import '../../playback/domain/repositories/playback_repository.dart';
import '../domain/models/watch_progress.dart';
import '../domain/repositories/watch_history_repository.dart';

final class WatchHistoryScreen extends StatefulWidget {
  const WatchHistoryScreen({
    required this.catalogRepository,
    required this.playbackRepository,
    required this.watchHistoryRepository,
    super.key,
  });

  final CatalogRepository catalogRepository;
  final PlaybackRepository playbackRepository;
  final WatchHistoryRepository watchHistoryRepository;

  @override
  State<WatchHistoryScreen> createState() => _WatchHistoryScreenState();
}

final class _WatchHistoryScreenState extends State<WatchHistoryScreen> {
  static const _pageSize = 20;
  List<WatchProgress> _history = const [];
  List<_HistoryItem> _items = const [];
  int _page = 0;
  bool _loading = true;
  bool _loadingMore = false;
  Object? _error;

  int get _pageCount => (_history.length / _pageSize).ceil();

  @override
  void initState() {
    super.initState();
    unawaited(_reload());
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
      _page = 0;
      _items = const [];
    });
    try {
      _history = await widget.watchHistoryRepository.getHistory();
      await _loadPage();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _loadPage({bool append = false}) async {
    if (_history.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    if (mounted) {
      setState(() {
        _loading = !append;
        _loadingMore = append;
      });
    }
    final start = _page * _pageSize;
    final end = (start + _pageSize).clamp(0, _history.length);
    final progressItems = _history.sublist(start, end);
    final results = await Future.wait(
      progressItems.map((progress) async {
        try {
          final video = await widget.catalogRepository.getVideo(
            progress.videoId,
          );
          return _HistoryItem(video, progress);
        } catch (_) {
          return null;
        }
      }),
    );
    if (!mounted) return;
    setState(() {
      final loaded = results.whereType<_HistoryItem>();
      _items = append ? [..._items, ...loaded] : loaded.toList(growable: false);
      _loading = false;
      _loadingMore = false;
    });
  }

  Future<void> _loadMore() async {
    setState(() => _page++);
    try {
      await _loadPage(append: true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _page--;
        _loadingMore = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر تحميل المزيد من السجل')),
      );
    }
  }

  Future<void> _remove(String videoId) async {
    await widget.watchHistoryRepository.remove(videoId);
    await _reload();
  }

  Future<void> _clear() async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('مسح سجل المشاهدة؟'),
        content: const Text('سيتم حذف سجل المشاهدة المحلي بالكامل.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('مسح'),
          ),
        ],
      ),
    );
    if (approved != true) return;
    await widget.watchHistoryRepository.clear();
    await _reload();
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
      appBar: AppBar(
        title: const Text('سجل المشاهدة'),
        actions: [
          if (_history.isNotEmpty)
            IconButton(
              tooltip: 'مسح السجل',
              onPressed: _clear,
              icon: const Icon(Icons.delete_sweep_outlined),
            ),
        ],
      ),
      body: _body(),
    ),
  );

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return _HistoryMessage(
        icon: Icons.error_outline,
        title: 'تعذر تحميل سجل المشاهدة',
        action: FilledButton.icon(
          onPressed: _reload,
          icon: const Icon(Icons.refresh),
          label: const Text('إعادة المحاولة'),
        ),
      );
    }
    if (_history.isEmpty) {
      return const _HistoryMessage(
        icon: Icons.history_rounded,
        title: 'سجل المشاهدة فارغ',
        subtitle: 'ستظهر هنا الأفلام والحلقات التي شاهدتها.',
      );
    }
    return Column(
      children: [
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: _items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 11),
            itemBuilder: (_, index) {
              final item = _items[index];
              return _HistoryCard(
                item: item,
                open: () => _open(item.video),
                remove: () => _remove(item.video.id),
              );
            },
          ),
        ),
        if (_page < _pageCount - 1 || _loadingMore)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: _loadingMore
                  ? const CircularProgressIndicator()
                  : FilledButton.tonalIcon(
                      onPressed: _loadMore,
                      icon: const Icon(Icons.expand_more_rounded),
                      label: const Text('تحميل المزيد'),
                    ),
            ),
          ),
      ],
    );
  }
}

final class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    required this.item,
    required this.open,
    required this.remove,
  });
  final _HistoryItem item;
  final VoidCallback open;
  final VoidCallback remove;

  @override
  Widget build(BuildContext context) {
    final complete = item.progress.fraction >= .90;
    return Material(
      color: Colors.white.withValues(alpha: .05),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: open,
        child: SizedBox(
          height: 112,
          child: Row(
            children: [
              SizedBox(
                width: 158,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _HistoryArtwork(
                      url: item.video.thumbnailUrl ?? item.video.imageUrl,
                    ),
                    const Center(child: Icon(Icons.play_circle_fill, size: 38)),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: LinearProgressIndicator(
                        value: item.progress.fraction,
                        minHeight: 4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _title(item.video),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      complete
                          ? 'مكتمل'
                          : 'شوهد ${(item.progress.fraction * 100).round()}٪',
                      style: TextStyle(
                        color: complete ? Colors.greenAccent : Colors.white54,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'حذف من السجل',
                onPressed: remove,
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _title(Video video) => video.kind == 2 && video.episodeNumber != null
      ? '${video.titleFor('ar')} — الحلقة ${video.episodeNumber}'
      : video.titleFor('ar');
}

final class _HistoryArtwork extends StatelessWidget {
  const _HistoryArtwork({required this.url});
  final Uri? url;
  @override
  Widget build(BuildContext context) => url == null
      ? const ColoredBox(color: Color(0xff24242b))
      : Image.network(
          url.toString(),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const ColoredBox(color: Color(0xff24242b)),
        );
}

final class _HistoryMessage extends StatelessWidget {
  const _HistoryMessage({
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 54, color: Colors.white38),
          const SizedBox(height: 12),
          Text(title, style: const TextStyle(fontSize: 18)),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(subtitle!, style: const TextStyle(color: Colors.white54)),
          ],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    ),
  );
}

final class _HistoryItem {
  const _HistoryItem(this.video, this.progress);
  final Video video;
  final WatchProgress progress;
}
