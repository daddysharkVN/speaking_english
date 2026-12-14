/// Base URL of the AI server (Discute-derived FastAPI service in `server/`).
///
/// Override per environment, e.g.:
/// - Android emulator: `--dart-define=API_BASE_URL=http://10.0.2.2:3000`
///   (the default below, since the host machine is `10.0.2.2` inside the
///   emulator and `localhost` inside an iOS simulator on the same host)
/// - Physical device on the same Wi-Fi:
///   `--dart-define=API_BASE_URL=http://192.168.1.10:3000`
const String apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://10.0.2.2:3000',
);
