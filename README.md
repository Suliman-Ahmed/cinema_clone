# Cinemana Clone

A Flutter movie and series streaming client for mobile and Android TV, built as a learning project.

> مشروع تعليمي لفهم طريقة عمل تطبيقات الأفلام والمسلسلات.

## Disclaimer

This is an **educational project**. I built it to learn how movie and streaming apps
work: browsing a catalog, search, details pages, video playback, and TV remote navigation.

- It is **not affiliated with, endorsed by, or connected to** Cinemana or Shabakaty.
- It hosts **no content**. No videos, posters or subtitles are stored in this repository.
- The API base URL is not included. See [Local setup](#local-setup).

## Features

**Mobile**

- Home screen with banners and content rows
- Categories, and search with movie/series filters and infinite scrolling
- Details page with rating, info and embedded YouTube trailer
- Series grouped by season, with episode search and sorting
- Video player with quality and subtitle selection
- Local watch history and "Continue watching" (no login)

**Android TV**

- Full-width hero banner with auto-rotation
- Remote/D-pad friendly rows that keep focus position between rows
- Collapsible side navigation (Home, Search, Watch history, Profile)
- TV search split into movie and series rows with lazy loading
- Landscape details page and a D-pad controlled player

## Tech and architecture

- Flutter (stable 3.38) / Dart SDK `^3.10.7`
- [dio](https://pub.dev/packages/dio) for HTTP, `video_player`, `youtube_player_iframe`,
  `shared_preferences`, `url_launcher`
- Feature-first, layered structure: presentation → domain contracts ← data implementations.
  Widgets never parse JSON or call Dio directly.
- One codebase for mobile and Android TV. `AdaptiveHome` detects TV at startup.

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for details.

## Project structure

```text
lib/
  main.dart
  app/            composition root, adaptive shell, dependencies
  core/           network client, config, secrets (local only)
  features/
    catalog/      models, repository contract, API repository
    categories/   categories UI
    details/      mobile details and season grouping
    history/      local watch history
    home/         mobile home
    playback/     player, quality, subtitles, progress
    search/       mobile search
    tv/           Android TV home, details, focus and navigation
```

## Local setup

Copy `lib/core/secrets.example.dart` to `lib/core/secrets.dart` and set the real
API base URL. `secrets.dart` is ignored by Git.

```bash
cp lib/core/secrets.example.dart lib/core/secrets.dart
flutter pub get
flutter run
```

Tests:

```bash
flutter test
```

## Docs

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): architecture and data decisions
