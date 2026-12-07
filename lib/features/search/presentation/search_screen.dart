import 'dart:async';

import 'package:flutter/material.dart';

import '../../catalog/domain/models/video.dart';
import '../../catalog/domain/repositories/catalog_repository.dart';
import '../../details/presentation/video_details_screen.dart';
import '../../history/domain/repositories/watch_history_repository.dart';
import '../../playback/domain/repositories/playback_repository.dart';

final class SearchScreen extends StatefulWidget {
  const SearchScreen({
    required this.catalogRepository,
    required this.playbackRepository,
    required this.watchHistoryRepository,
    super.key,
  });

  final CatalogRepository catalogRepository;
  final PlaybackRepository playbackRepository;
  final WatchHistoryRepository watchHistoryRepository;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

final class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  ContentType? _type;
  List<Video> _results = const [];
  int _page = 0;
  bool _searched = false;
  bool _loading = false;
  bool _loadingMore = false;
  bool _hasNextPage = false;
  Object? _error;
  int _queryRevision = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onTextChanged(String value) {
    _debounce?.cancel();
    final revision = ++_queryRevision;
    if (value.trim().length < 2) {
      setState(() {
        _searched = false;
        _results = const [];
        _loading = false;
      });
      return;
    }
    _debounce = Timer(
      const Duration(milliseconds: 900),
      () => _search(page: 0, revision: revision),
    );
  }

  Future<void> _search({
    required int page,
    int? revision,
    bool dismissKeyboard = false,
    bool append = false,
  }) async {
    final requestRevision = revision ?? ++_queryRevision;
    final searchText = _controller.text.trim();
    final searchType = _type;
    if (dismissKeyboard) FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _loading = !append;
      _loadingMore = append;
      _error = null;
      _searched = true;
      if (!append) _page = page;
    });
    try {
      final results = await widget.catalogRepository.search(
        SearchQuery(
          videoTitle: searchText.isEmpty ? null : searchText,
          type: searchType,
          page: page,
        ),
      );
      if (!mounted || requestRevision != _queryRevision) return;
      setState(() {
        if (append) {
          final merged = <String, Video>{
            for (final item in _results) item.id: item,
            for (final item in results) item.id: item,
          };
          _results = merged.values.toList(growable: false);
        } else {
          _results = results;
        }
        _page = page;
        _hasNextPage = results.length >= 12;
        _loading = false;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted || requestRevision != _queryRevision) return;
      if (append) {
        setState(() => _loadingMore = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تحميل المزيد من النتائج')),
        );
        return;
      }
      setState(() {
        _error = error;
        _loading = false;
      });
    }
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
      appBar: AppBar(title: const Text('البحث')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: SearchBar(
              controller: _controller,
              hintText: 'ابحث عن فيلم أو مسلسل',
              leading: const Icon(Icons.search),
              trailing: [
                if (_controller.text.isNotEmpty)
                  IconButton(
                    onPressed: () {
                      _debounce?.cancel();
                      _queryRevision++;
                      _controller.clear();
                      setState(() {
                        _searched = false;
                        _results = const [];
                      });
                    },
                    icon: const Icon(Icons.close),
                  ),
              ],
              onChanged: (value) {
                setState(() {});
                _onTextChanged(value);
              },
              onSubmitted: (_) => _search(page: 0, dismissKeyboard: true),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _FilterChip(
                  label: 'الكل',
                  selected: _type == null,
                  onTap: () => _changeType(null),
                ),
                const SizedBox(width: 8),
                _FilterChip(
                  label: 'أفلام',
                  selected: _type == ContentType.movies,
                  onTap: () => _changeType(ContentType.movies),
                ),
                const SizedBox(width: 8),
                _FilterChip(
                  label: 'مسلسلات',
                  selected: _type == ContentType.series,
                  onTap: () => _changeType(ContentType.series),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Expanded(child: _body()),
        ],
      ),
    ),
  );

  void _changeType(ContentType? type) {
    setState(() => _type = type);
    if (_searched || _controller.text.trim().isNotEmpty) _search(page: 0);
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return _SearchMessage(
        icon: Icons.wifi_off,
        title: 'تعذر إكمال البحث',
        action: FilledButton.icon(
          onPressed: () => _search(page: _page),
          icon: const Icon(Icons.refresh),
          label: const Text('إعادة المحاولة'),
        ),
      );
    }
    if (!_searched) {
      return const _SearchMessage(
        icon: Icons.manage_search_rounded,
        title: 'اكتب اسم العمل الذي تبحث عنه',
      );
    }
    if (_results.isEmpty) {
      return const _SearchMessage(
        icon: Icons.search_off_rounded,
        title: 'لا توجد نتائج مطابقة',
      );
    }
    return Column(
      children: [
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 14,
              crossAxisSpacing: 12,
              childAspectRatio: .62,
            ),
            itemCount: _results.length,
            itemBuilder: (_, index) {
              final video = _results[index];
              return _SearchCard(video: video, open: () => _open(video));
            },
          ),
        ),
        if (_hasNextPage || _loadingMore)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _loadingMore
                  ? const CircularProgressIndicator()
                  : FilledButton.tonalIcon(
                      onPressed: () => _search(page: _page + 1, append: true),
                      icon: const Icon(Icons.expand_more_rounded),
                      label: const Text('تحميل المزيد'),
                    ),
            ),
          ),
      ],
    );
  }
}

final class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ChoiceChip(
    label: Text(label),
    selected: selected,
    onSelected: (_) => onTap(),
  );
}

final class _SearchCard extends StatelessWidget {
  const _SearchCard({required this.video, required this.open});
  final Video video;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: open,
    borderRadius: BorderRadius.circular(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: video.thumbnailUrl == null && video.imageUrl == null
                ? const ColoredBox(color: Color(0xff24242b))
                : Image.network(
                    (video.thumbnailUrl ?? video.imageUrl).toString(),
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) =>
                        const ColoredBox(color: Color(0xff24242b)),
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
        Text(
          [
            if (video.year != null) '${video.year}',
            video.kind == 2 ? 'مسلسل' : 'فيلم',
          ].join(' • '),
          style: const TextStyle(color: Colors.white54, fontSize: 12),
        ),
      ],
    ),
  );
}

final class _SearchMessage extends StatelessWidget {
  const _SearchMessage({required this.icon, required this.title, this.action});
  final IconData icon;
  final String title;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 56, color: Colors.white30),
        const SizedBox(height: 12),
        Text(title, style: const TextStyle(color: Colors.white60)),
        if (action != null) ...[const SizedBox(height: 16), action!],
      ],
    ),
  );
}
