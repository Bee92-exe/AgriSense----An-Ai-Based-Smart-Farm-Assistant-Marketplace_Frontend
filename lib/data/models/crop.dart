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
    final wire = json['crop_key'] as String? ?? json['crop'] as String? ?? '';
    return CropRecommendation(
      rank: (json['rank'] as num?)?.toInt() ?? 1,
      cropKey: wire,
      nameBn: json['name_bn'] as String? ?? '',
      nameEn: json['name_en'] as String? ?? '',
      descriptionBn: json['description_bn'] as String? ?? '',
      imageUrl: json['image_url'] as String?,
      imageCredit: json['image_credit'] as String? ?? '',
      reasonBn: json['reason_bn'] as String? ?? '',
      score: (json['score'] as num?)?.toDouble() ?? 0,
      crop: CropType.fromWire(wire),
    );
  }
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
        id: json['id'] as String? ?? '',
        weatherIncluded: json['weather_included'] as bool? ?? false,
        results: ((json['results'] as List<dynamic>?) ?? const [])
            .map((e) => CropRecommendation.fromJson(e as Map<String, dynamic>))
            .toList(),
        district: json['district'] as String? ?? '',
        soilType: json['soil_type'] as String? ?? '',
        season: json['season'] as String? ?? '',
        createdAt:
            DateTime.tryParse(json['created_at'] as String? ?? '') ??
                DateTime.now(),
      );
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
