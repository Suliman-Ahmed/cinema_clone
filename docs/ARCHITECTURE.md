# Cinemana Clone architecture

The app uses a feature-first, layered structure:

```text
lib/
  app/                         composition root, theme, navigation
  core/network/                HTTP configuration and typed failures
  features/<feature>/
    domain/models/             UI-independent entities
    domain/repositories/       contracts used by presentation
    data/dto/                  tolerant API mapping
    data/repositories/         remote or local implementations
    presentation/              screens and state (next phase)
```

Dependencies point inward: presentation depends on domain contracts, while data
implements those contracts. Widgets never parse JSON or call Dio directly.

## Mobile now, Android TV later

- Domain models, repositories, and use cases are shared by every form factor.
- Mobile and TV should have separate presentation shells and navigation. A
  layout breakpoint/device capability selects the shell at the app boundary.
- TV screens use focusable content cards, explicit `FocusTraversalPolicy`,
  D-pad key handling, large landscape grids, and player controls designed for
  remote input. None of those concerns enter repositories.
- Route intents (open details, play, search) should be semantic rather than tied
  to taps, so the same action can originate from touch, keyboard, or D-pad.

## Data decisions

- API values are normalized at the DTO boundary because the server mixes JSON
  strings, numbers, and booleans. Upstream misspellings remain in mapping code.
- Signed playback and subtitle URLs are never persisted. They are refreshed
  from details/transcode endpoints when playback starts.
- Authentication endpoints are intentionally absent.
- Watch history and continue-watching use `SharedPreferencesAsync` through a
  replaceable local-store interface. The repository caps history at 200 items;
  a database implementation can replace it later without affecting the UI.
- Parental level and language are request inputs, not hard-coded global state.

## Next presentation phase

Add a state-management package only when screens are implemented. Keep each
controller dependent on repository interfaces and inject dependencies from
`AppDependencies`; this preserves testability and avoids committing the data
layer to a particular UI state library.
