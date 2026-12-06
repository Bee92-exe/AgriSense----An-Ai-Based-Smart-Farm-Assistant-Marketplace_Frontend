import 'package:flutter/foundation.dart';

import 'enums.dart';

/// The three growing seasons Bangladesh plans by.
///
/// A season is what `/meta/seasons` returns: a display string, like districts
/// are. The auto-suggestion below is a calendar fact, not a server fact, which
/// is why it lives here rather than behind an endpoint.
abstract final class Seasons {
  const Seasons._();

  static const rabi = 'রবি';
  static const kharif1 = 'খরিফ-১';
  static const kharif2 = 'খরিফ-২';

  static const all = [rabi, kharif1, kharif2];

  /// Rabi planting runs November to March, kharif-1 April to June, kharif-2
  /// July to October.
  static String forMonth(int month) => switch (month) {
        11 || 12 || 1 || 2 || 3 => rabi,
        4 || 5 || 6 => kharif1,
        _ => kharif2,
      };
}

/// One ranked crop from `POST /crops/recommend`.
///
/// The server answers with the corpus row, not with the model's prose: the
/// name, the photo and the description are the ones stored for that crop, so a
/// card can never show a picture or a yield the model made up. Only [reasonBn]
/// is written by the model, and only it is presented as an opinion.
@immutable
class CropRecommendation {
  const CropRecommendation({
    required this.rank,
    required this.cropKey,
    required this.nameBn,
    required this.reasonBn,
    required this.score,
    this.nameEn = '',
    this.descriptionBn = '',
    this.imageUrl,
    this.imageCredit = '',
    this.crop,
  });

  /// 1, 2, 3 — the order the cards are shown in, not a position in a list.
  final int rank;

  /// The corpus key, e.g. `potato` or `rice_boro`. Not the same thing as [crop]:
  /// the corpus knows about 25 crops, the calendar only models three.
  final String cropKey;

  final String nameBn;
  final String nameEn;
  final String descriptionBn;
  final String? imageUrl;
  final String imageCredit;

  /// The corpus name for the app's language, following the same rule the
  /// diagnosis screen uses for disease names: Bangla unless the app is
  /// in English and an English name exists. The description and the reason
  /// stay Bangla — the corpus stores them in Bangla only — but the name
  /// is the one field stored in both languages, so an English screen
  /// should show it.
  String displayName(String locale) =>
      locale == 'en' && nameEn.isNotEmpty ? nameEn : nameBn;

  /// Why this crop, in Bangla and in the farmer's terms. The reason is the
  /// whole feature: a ranked name without a reason is a guess.
  final String reasonBn;

  /// 0.0-1.0 — how closely the crop's stored profile matches this field. Real
  /// retrieval output, not a probability, which is why the card shows the rank
  /// rather than a percentage.
  final double score;

  /// Set only when the seasonal calendar has data for this crop. Null means the
  /// card must not offer a calendar it cannot fill.
  final CropType? crop;

  factory CropRecommendation.fromJson(Map<String, dynamic> json) {
    // `crop` is the old rule-table key and `crop_key` the corpus key; a saved
    // recommendation from before the pipeline has only the first.
    final wire = json['crop_key'] is String
        ? json['crop_key'] as String
        : (json['crop'] is String ? json['crop'] as String : '');
    return CropRecommendation(
      rank: _asInt(json['rank'], 1),
      cropKey: wire,
      nameBn: _asString(json['name_bn']),
      nameEn: _asString(json['name_en']),
      descriptionBn: _asString(json['description_bn']),
      imageUrl: _asNullableString(json['image_url']),
      imageCredit: _asString(json['image_credit']),
      reasonBn: _asString(json['reason_bn']),
      score: _asDouble(json['score'], 0),
      crop: CropType.fromWire(wire),
    );
  }

  /// Display fields are optional decoration: a value of the wrong type
  /// (a number where a string was expected, for example) falls back per
  /// field instead of rejecting the whole answer or the whole saved list.
  static String _asString(dynamic value) => value is String ? value : '';

  static String? _asNullableString(dynamic value) =>
      value is String ? value : null;

  static int _asInt(dynamic value, int fallback) =>
      value is num ? value.toInt() : int.tryParse(value.toString()) ?? fallback;

  static double _asDouble(dynamic value, double fallback) =>
      value is num
          ? value.toDouble()
          : double.tryParse(value.toString()) ?? fallback;
}

/// A whole recommendation answer: what the farmer asked with, and what came
/// back.
@immutable
class CropAdvice {
  const CropAdvice({
    required this.id,
    required this.weatherIncluded,
    required this.results,
    required this.district,
    required this.soilType,
    required this.season,
    required this.createdAt,
  });

  final String id;

  /// True when the ranking took the district's live weather into account. Shown
  /// to the farmer either way, because "we ignored the forecast" is a real
  /// difference in how much to trust the answer.
  final bool weatherIncluded;

  final List<CropRecommendation> results;
  final String district;
  final String soilType;
  final String season;
  final DateTime createdAt;

  factory CropAdvice.fromJson(Map<String, dynamic> json) => CropAdvice(
        id: CropRecommendation._asString(json['id']),
        weatherIncluded:
            json['weather_included'] is bool ? json['weather_included'] : false,
        results: _results(json['results']),
        district: CropRecommendation._asString(json['district']),
        soilType: CropRecommendation._asString(json['soil_type']),
        season: CropRecommendation._asString(json['season']),
        createdAt:
            DateTime.tryParse(CropRecommendation._asString(json['created_at'])) ??
                DateTime.now(),
      );

  /// One malformed entry must not reject the unrelated entries around it:
  /// a saved-history retry would otherwise repeat the same whole-list
  /// failure instead of showing the entries that decode.
  static List<CropRecommendation> _results(dynamic value) {
    final results = <CropRecommendation>[];
    if (value is! List) return results;
    for (final entry in value) {
      if (entry is! Map<String, dynamic>) continue;
      try {
        results.add(CropRecommendation.fromJson(entry));
      } catch (_) {
        continue;
      }
    }
    return results;
  }
}

/// Planting or harvest — the two things a calendar window can mean.
enum CropActivity {
  planting('planting'),
  harvest('harvest');

  const CropActivity(this.wire);

  final String wire;

  static CropActivity fromWire(String? value) => CropActivity.values.firstWhere(
        (a) => a.wire == value,
        orElse: () => CropActivity.planting,
      );
}

/// One window from `GET /calendar?crop=rice`.
@immutable
class CropWindow {
  const CropWindow({
    required this.activity,
    required this.startMonth,
    required this.endMonth,
    this.noteBn,
  });

  final CropActivity activity;

  /// 1-12, inclusive.
  final int startMonth;
  final int endMonth;
  final String? noteBn;

  /// Months are inclusive on both ends, and a window may wrap the new year.
  bool covers(int month) {
    if (startMonth <= endMonth) {
      return month >= startMonth && month <= endMonth;
    }
    return month >= startMonth || month <= endMonth;
  }

  factory CropWindow.fromJson(Map<String, dynamic> json) => CropWindow(
        activity: CropActivity.fromWire(json['activity'] as String?),
        startMonth: (json['start_month'] as num?)?.toInt() ?? 1,
        endMonth: (json['end_month'] as num?)?.toInt() ?? 1,
        noteBn: json['note_bn'] as String?,
      );
}

@immutable
class CropCalendar {
  const CropCalendar({required this.crop, required this.windows});

  final CropType crop;
  final List<CropWindow> windows;

  bool hasActivityIn(int month) =>
      windows.any((w) => w.covers(month));

  factory CropCalendar.fromJson(Map<String, dynamic> json) => CropCalendar(
        crop: CropType.fromWire(json['crop'] as String?) ?? CropType.rice,
        windows: ((json['windows'] as List<dynamic>?) ?? const [])
            .map((e) => CropWindow.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
