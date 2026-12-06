import 'package:flutter_secure_storage/flutter_secure_storage.dart';

enum VoiceProvider {
  cartesia('Cartesia'),
  elevenLabs('ElevenLabs');

  const VoiceProvider(this.label);
  final String label;
}

class VoiceSettings {
  const VoiceSettings({
    required this.cartesiaApiKey,
    required this.elevenLabsApiKey,
    required this.preferredProvider,
  });

  final String cartesiaApiKey;
  final String elevenLabsApiKey;
  final VoiceProvider preferredProvider;
}

class VoiceSettingsStore {
  VoiceSettingsStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const _kCartesiaKey = 'inzaa_cartesia_api_key';
  static const _kElevenLabsKey = 'inzaa_elevenlabs_api_key';
  static const _kPreferredProvider = 'inzaa_preferred_voice_provider';

  final FlutterSecureStorage _storage;

  Future<VoiceSettings> load() async {
    final cartesia = (await _storage.read(key: _kCartesiaKey)) ?? '';
    final eleven = (await _storage.read(key: _kElevenLabsKey)) ?? '';
    final prefName = await _storage.read(key: _kPreferredProvider);
    final preferred = VoiceProvider.values.firstWhere(
      (p) => p.name == prefName,
      orElse: () => VoiceProvider.cartesia,
    );
    return VoiceSettings(
      cartesiaApiKey: cartesia,
      elevenLabsApiKey: eleven,
      preferredProvider: preferred,
    );
  }

  Future<void> save(VoiceSettings settings) async {
    await _storage.write(
      key: _kCartesiaKey,
      value: settings.cartesiaApiKey.trim(),
    );
    await _storage.write(
      key: _kElevenLabsKey,
      value: settings.elevenLabsApiKey.trim(),
    );
    await _storage.write(
      key: _kPreferredProvider,
      value: settings.preferredProvider.name,
    );
  }
}
