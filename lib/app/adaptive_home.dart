import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../features/home/presentation/home_screen.dart';
import '../features/tv/presentation/tv_home_screen.dart';
import 'app_dependencies.dart';

final class AdaptiveHome extends StatefulWidget {
  const AdaptiveHome({required this.dependencies, super.key});
  final AppDependencies dependencies;

  @override
  State<AdaptiveHome> createState() => _AdaptiveHomeState();
}

final class _AdaptiveHomeState extends State<AdaptiveHome> {
  static const _deviceChannel = MethodChannel('cinemana/device');
  bool? _isTv;

  @override
  void initState() {
    super.initState();
    _detectDevice();
  }

  Future<void> _detectDevice() async {
    var isTv = false;
    try {
      isTv = await _deviceChannel.invokeMethod<bool>('isAndroidTv') ?? false;
    } on PlatformException {
      isTv = false;
    } on MissingPluginException {
      isTv = false;
    }
    if (mounted) setState(() => _isTv = isTv);
  }

  @override
  Widget build(BuildContext context) {
    if (_isTv == null) {
      return const ColoredBox(
        color: Color(0xff101014),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final dependencies = widget.dependencies;
    return _isTv!
        ? TvHomeScreen(
            catalogRepository: dependencies.catalog,
            playbackRepository: dependencies.playback,
            watchHistoryRepository: dependencies.watchHistory,
          )
        : HomeScreen(
            catalogRepository: dependencies.catalog,
            playbackRepository: dependencies.playback,
            watchHistoryRepository: dependencies.watchHistory,
          );
  }
}
