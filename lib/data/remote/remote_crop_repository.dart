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
    // recommendation, which is the same empty success. Unusable rows are
    // dropped from the live answer, so a malformed leading row cannot
    // occupy the top-pick slot and suppress the calendar for the first
    // identifiable crop. If nothing usable remains, reject the answer so
    // the caller enters the retryable error state. Saved history keeps
    // the tolerant decode and every decoded row.
    final usableResults = advice.results.where(_isUsable).toList();
    if (usableResults.isEmpty) {
      throw const FormatException(
        'Crop advice answer contained no usable results.',
      );
    }
    return CropAdvice(
      id: advice.id,
      weatherIncluded: advice.weatherIncluded,
      results: usableResults,
      district: advice.district,
      soilType: advice.soilType,
      season: advice.season,
      createdAt: advice.createdAt,
    );
  }

  /// A decoded row counts as usable when it identifies a crop or carries
  /// something to show: a key, a name, a description, or the model's reason.
  static bool _isUsable(CropRecommendation result) =>
      result.cropKey.isNotEmpty ||
      result.nameBn.isNotEmpty ||
      result.nameEn.isNotEmpty ||
      result.descriptionBn.isNotEmpty ||
      result.reasonBn.isNotEmpty;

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
