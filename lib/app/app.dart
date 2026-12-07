import 'package:flutter/material.dart';

import 'adaptive_home.dart';
import 'app_dependencies.dart';

final class CinemanaApp extends StatelessWidget {
  const CinemanaApp({super.key, this.home, this.dependencies});

  final Widget? home;
  final AppDependencies? dependencies;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cinemana Clone',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xffe50914),
        scaffoldBackgroundColor: const Color(0xff101014),
        useMaterial3: true,
      ),
      home: home ?? _home(dependencies ?? AppDependencies.create()),
    );
  }

  Widget _home(AppDependencies resolved) =>
      AdaptiveHome(dependencies: resolved);
}
