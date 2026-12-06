import '../models/crop.dart';
import '../models/enums.dart';
import '../repositories/crop_repository.dart';
import 'api_client.dart';

class RemoteCropRepository implements CropRepository {
  RemoteCropRepository(this._client);

  final ApiClient _client;

  Future<List<String>> _strings(String path, String key) async {
    final response = await _client.get(path);
    return ((response[key] as List<dynamic>?) ?? const [])
        .map((e) => e.toString())
        .toList();
  }

  @override
  Future<List<String>> soilTypes() => _strings('/meta/soil-types', 'soil_types');

  @override
  Future<List<String>> seasons() => _strings('/meta/seasons', 'seasons');

  @override
  Future<List<String>> districts() => _strings('/meta/districts', 'districts');

  @override
  Future<CropAdvice> recommend({
    required String district,
    required String soilType,
    required String season,
  }) async {
    final response = await _client.post(
      '/crops/recommend',
      body: {'district': district, 'soil_type': soilType, 'season': season},
    );
    final data = response['advice'] as Map<String, dynamic>? ?? const {};
    final advice = CropAdvice.fromJson(data);
    // Tolerant decoding must not turn a live answer with no usable results
    // into an empty success: the screen would show the results heading
    // with no cards and no retry. An entry with no crop identity and no
    // display text is not usable either — `{}` decodes to an empty
    // recommendation, which is the same empty success. Reject the answer
    // so the caller enters the retryable error state. Saved history keeps
    // the tolerant decode.
    final usable = advice.results.any(
      (r) =>
          r.cropKey.isNotEmpty ||
          r.nameBn.isNotEmpty ||
          r.nameEn.isNotEmpty ||
          r.descriptionBn.isNotEmpty ||
          r.reasonBn.isNotEmpty,
    );
    if (!usable) {
      throw const FormatException(
        'Crop advice answer contained no usable results.',
      );
    }
    return advice;
  }

  @override
  Future<List<CropAdvice>> savedRecommendations() async {
    final response = await _client.get('/crops/recommendations');
    final list = (response['recommendations'] as List<dynamic>?) ?? const [];
    // A malformed saved entry must not reject the whole saved list; entries
    // that are not objects are skipped, and CropAdvice.fromJson isolates
    // the rest per entry.
    return list
        .whereType<Map<String, dynamic>>()
        .map(CropAdvice.fromJson)
        .toList();
  }

  @override
  Future<CropCalendar> calendar(CropType crop) async {
    final response = await _client.get(
      '/calendar',
      query: {'crop': crop.wire},
    );
    final data = response['calendar'] as Map<String, dynamic>? ?? const {};
    return CropCalendar.fromJson(data);
  }
}
