import '../../../core/network/api_config.dart';

class AiConfig {
  const AiConfig({
    this.baseUrl = const String.fromEnvironment(
      'AI_PROXY_URL',
      defaultValue: ApiConfig.baseUrl,
    ),
    this.appKey = const String.fromEnvironment('AI_APP_KEY'),
  });

  final String baseUrl;
  final String appKey;

  bool get isConfigured => baseUrl.isNotEmpty && appKey.isNotEmpty;

  bool get hasServer => baseUrl.isNotEmpty;

  bool get hasAppKey => appKey.isNotEmpty;

  String get normalizedBaseUrl => baseUrl.replaceFirst(RegExp(r'/+$'), '');
}
