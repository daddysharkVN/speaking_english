# Project Context & Rules (Flutter - TED Speaking App)

## 1. Environment & Dependencies
- **Target OS:** Ubuntu (Dev) / Android & iOS (Target).
- **Strict Version Lock:** DO NOT modify Dart SDK constraints or upgrade existing package versions in `pubspec.yaml` unless explicitly instructed.
- **Inspect First:** Before adding any package, inspect `pubspec.yaml` and `lib/` to detect the existing state management (e.g., Riverpod, Bloc, Provider), HTTP client (`dio`, `http`), audio recording (`record`), audio playback (`audioplayers`, `just_audio`), and TTS (`flutter_tts`). Reuse existing packages whenever possible.

## 2. Architecture & Code Style
- Strictly follow the existing folder structure (e.g., Clean Architecture, feature-first, or MVC) and state management pattern already established in `lib/`.
- Separate data fetching/parsing (TED scraping/RSS/API) from UI widgets.
- Use `const` constructors wherever possible to minimize widget rebuilds.
- **Resource Cleanup:** Strictly dispose all `AudioPlayer`, `AudioRecorder`, `FlutterTts`, `TextEditingController`, and `ScrollController` instances inside `dispose()` to prevent audio lockups and memory leaks.

## 3. Data & Audio Performance Rules
- **Network & Caching:** Cache fetched TED Talks (6 months x 10 talks) locally (e.g., `shared_preferences`, `hive`, or local JSON file) so the app does not re-fetch all 60 talks on every launch. Provide a manual refresh option and graceful fallback/mock data if offline.
- **Background Parsing:** Offload HTML/XML/JSON parsing of the 60 talks to `compute()` (Isolate) to prevent UI frame drops.
- **List Rendering:** Use `ListView.builder` or `SliverList` for rendering monthly groups and talk lists.
- **Audio Concurrency:** Ensure sample playback (TTS/audio) automatically stops before user recording or user playback starts, and vice versa.

## 4. Verification Workflow
- After making code changes, ALWAYS run `flutter analyze` via bash tool and resolve all errors/warnings.
- Verify that permissions (such as Microphone in `AndroidManifest.xml` / `Info.plist`) are properly configured if audio recording is added or updated.

