import '../models/enums.dart';
import '../models/produce.dart';
import '../repositories/produce_repository.dart';
import 'api_client.dart';

/// `/api/produce` — the crop auction over HTTP.
class RemoteProduceRepository implements ProduceRepository {
  RemoteProduceRepository(this._api);

  final ApiClient _api;

  @override
  Future<ProduceFeed> auction() async {
    final json = await _api.get('/produce/auction');
    return _feed(json);
  }

  @override
  Future<List<CropLot>> auctionHistory() async {
    final json = await _api.get('/produce/auction/history');
    return ((json['lots'] as List<dynamic>?) ?? const [])
        .map((e) => CropLot.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<ProduceFeed> myLots() async {
    final json = await _api.get('/produce/lots');
    return _feed(json);
  }

  @override
  Future<CropLot> listLot({
    required CropType crop,
    required String title,
    required double quantityMaund,
    required int askingPricePerMaund,
    required String district,
    String? description,
  }) async {
    final json = await _api.post('/produce/lots', body: {
      'crop': crop.wire,
      'title': title,
      'quantity_maund': quantityMaund,
      'asking_price_per_maund': askingPricePerMaund,
      'district': district,
      if (description != null && description.isNotEmpty)
        'description': description,
    });
    return CropLot.fromJson(json['lot'] as Map<String, dynamic>? ?? const {});
  }

  @override
  Future<void> withdrawLot(String lotId) =>
      _api.delete('/produce/lots/$lotId');

  @override
  Future<String> uploadPhoto({
    required String lotId,
    required List<int> bytes,
    required String filename,
  }) async {
    final json = await _api.multipartPost(
      '/produce/lots/$lotId/image',
      fileBytes: bytes,
      filename: filename,
      fieldName: 'image',
    );
    return json['image_url'] as String? ?? '';
  }

  @override
  Future<BidResult> placeBid({
    required String lotId,
    required int amountPerMaund,
  }) async {
    final json = await _api.post('/produce/lots/$lotId/bids', body: {
      'amount_per_maund': amountPerMaund,
    });
    return BidResult(
      currentBidPerMaund:
          (json['current_bid_per_maund'] as num?)?.round() ?? amountPerMaund,
      closesAt: DateTime.tryParse(json['bid_closes_at'] as String? ?? '') ??
          DateTime.now().add(const Duration(seconds: 60)),
    );
  }

  @override
  Future<List<CropSale>> sales() async {
    final json = await _api.get('/produce/sales');
    return ((json['sales'] as List<dynamic>?) ?? const [])
        .map((e) => CropSale.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<ProduceSummary> summary() async {
    final json = await _api.get('/produce/summary');
    return ProduceSummary.fromJson(
      json['summary'] as Map<String, dynamic>? ?? const {},
    );
  }

  ProduceFeed _feed(Map<String, dynamic> json) => ProduceFeed(
        window: AuctionWindow.fromJson(
          json['auction'] as Map<String, dynamic>?,
        ),
        lots: ((json['lots'] as List<dynamic>?) ?? const [])
            .map((e) => CropLot.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
