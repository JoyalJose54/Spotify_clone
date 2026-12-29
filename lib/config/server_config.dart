/// The song server's secret key and internet address.
///
/// They come from `server_config.json`, which is not in the repository, when the app is built:
/// `flutter build windows --dart-define-from-file=server_config.json`
/// See `server_config.json.example`.
class ServerConfig {
  static const key = String.fromEnvironment('SERVER_KEY');
  static const tunnelUrl = String.fromEnvironment(
    'SERVER_URL',
    defaultValue: 'https://diary-lugged-petticoat.ngrok-free.dev',
  );

  static bool get hasKey => key.isNotEmpty;
}
