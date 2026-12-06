import 'package:agrisense/data/models/crop.dart';
import 'package:agrisense/data/models/enums.dart';
import 'package:agrisense/data/remote/api_client.dart';
import 'package:agrisense/data/remote/remote_crop_repository.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers `POST /crops/recommend` with a canned payload, without touching
/// the network.
class _StubApiClient extends ApiClient {
  _StubApiClient(this.payload) : super(baseUrl: 'http://example.test');

  final Map<String, dynamic> payload;

  @override
  Future<Map<String, dynamic>> post(
    String path, {
    Object? body,
    bool auth = true,
    Duration timeout = const Duration(seconds: 25),
  }) async =>
      payload;
}

void main() {
  test('a live answer with no decodable results is rejected, not empty', () async {
    final repository = RemoteCropRepository(
      _StubApiClient({
        'advice': {
          'id': 'adv-1',
          'weather_included': true,
          'district': 'ঢাকা',
          'soil_type': 'দোআঁশ',
          'season': Seasons.rabi,
          'created_at': '2026-12-06T00:00:00.000Z',
          'results': ['not an object'],
        },
      }),
    );

    await expectLater(
      repository.recommend(
        district: 'ঢাকা',
        soilType: 'দোআঁশ',
        season: Seasons.rabi,
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('a live answer with only empty entries is rejected, not empty', () async {
    final repository = RemoteCropRepository(
      _StubApiClient({
        'advice': {
          'id': 'adv-1',
          'weather_included': true,
          'district': 'ঢাকা',
          'soil_type': 'দোআঁশ',
          'season': Seasons.rabi,
          'created_at': '2026-12-06T00:00:00.000Z',
          'results': [{}],
        },
      }),
    );

    await expectLater(
      repository.recommend(
        district: 'ঢাকা',
        soilType: 'দোআঁশ',
        season: Seasons.rabi,
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('a malformed leading row does not occupy the top-pick slot',
      () async {
    final repository = RemoteCropRepository(
      _StubApiClient({
        'advice': {
          'id': 'adv-1',
          'weather_included': true,
          'district': 'ঢাকা',
          'soil_type': 'দোআঁশ',
          'season': Seasons.rabi,
          'created_at': '2026-12-06T00:00:00.000Z',
          'results': [
            {},
            {
              'rank': 2,
              'crop_key': 'potato',
              'name_bn': 'আলু',
              'reason_bn': 'কারণ',
              'score': 0.8,
            },
          ],
        },
      }),
    );

    final advice = await repository.recommend(
      district: 'ঢাকা',
      soilType: 'দোআঁশ',
      season: Seasons.rabi,
    );

    expect(advice.results, hasLength(1));
    expect(advice.results.first.cropKey, 'potato');
  });

  test('a live answer with one usable result is returned', () async {
    final repository = RemoteCropRepository(
      _StubApiClient({
        'advice': {
          'id': 'adv-1',
          'weather_included': true,
          'district': 'ঢাকা',
          'soil_type': 'দোআঁশ',
          'season': Seasons.rabi,
          'created_at': '2026-12-06T00:00:00.000Z',
          'results': [
            {
              'rank': 1,
              'crop_key': 'potato',
              'name_bn': 'আলু',
              'reason_bn': 'কারণ',
              'score': 0.8,
            },
          ],
        },
      }),
    );

    final advice = await repository.recommend(
      district: 'ঢাকা',
      soilType: 'দোআঁশ',
      season: Seasons.rabi,
    );

    expect(advice.results, hasLength(1));
    expect(advice.results.first.crop, CropType.potato);
  });
}
