import '../models/enums.dart';
import '../models/produce.dart';

/// The farmer-to-vendor crop auction.
///
/// Listing is a farmer's action, bidding is a vendor's, and both read the same
/// session. The server owns every rule (session hours, the 60-second window,
/// expiry), so this interface has no clock of its own.
abstract interface class ProduceRepository {
  /// The session in progress, the lots still open, and the day's sales.
  Future<ProduceFeed> auction();

  /// Lots that have left the live grid: sold more than a day ago, expired, or
  /// withdrawn.
  Future<List<CropLot>> auctionHistory();

  /// The signed-in farmer's own lots, any status.
  Future<ProduceFeed> myLots();

  Future<CropLot> listLot({
    required CropType crop,
    required String title,
    required double quantityMaund,
    required int askingPricePerMaund,
    required String district,
    String? description,
  });

  Future<void> withdrawLot(String lotId);

  /// Returns the public URL of the stored photo.
  Future<String> uploadPhoto({
    required String lotId,
    required List<int> bytes,
    required String filename,
  });

  /// Bids the farmer's asking price or more; the server restarts the minute.
  Future<BidResult> placeBid({
    required String lotId,
    required int amountPerMaund,
  });

  Future<List<CropSale>> sales();

  /// Totals over every sale, not just the page [sales] returns.
  Future<ProduceSummary> summary();
}
