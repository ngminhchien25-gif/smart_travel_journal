class AiConfig {
  const AiConfig({
    this.baseUrl = const String.fromEnvironment('AI_PROXY_URL'),
    this.appKey = const String.fromEnvironment('AI_APP_KEY'),
  });

  final String baseUrl;
  final String appKey;

  bool get isConfigured => baseUrl.isNotEmpty && appKey.isNotEmpty;

  String get normalizedBaseUrl => baseUrl.replaceFirst(RegExp(r'/+$'), '');
}