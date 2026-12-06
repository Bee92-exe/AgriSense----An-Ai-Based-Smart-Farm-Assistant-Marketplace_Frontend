import 'enums.dart';

/// The produce auction's clock, as the server hands it out.
///
/// Sessions are 06:00–24:00 Dhaka time, a new one every three hours. The app
/// only renders what the server says, so a phone with the wrong time zone still
/// sees the real session.
class AuctionWindow {
  const AuctionWindow({
    required this.open,
    this.startsAt,
    this.endsAt,
    this.nextOpenAt,
  });

  static const closedWindow = AuctionWindow(open: false);

  final bool open;
  final DateTime? startsAt;
  final DateTime? endsAt;
  final DateTime? nextOpenAt;

  factory AuctionWindow.fromJson(Map<String, dynamic>? json) {
    if (json == null) return closedWindow;
    return AuctionWindow(
      open: json['open'] as bool? ?? false,
      startsAt: DateTime.tryParse(json['starts_at'] as String? ?? ''),
      endsAt: DateTime.tryParse(json['ends_at'] as String? ?? ''),
      nextOpenAt: DateTime.tryParse(json['next_open_at'] as String? ?? ''),
    );
  }
}

/// A farmer's harvested lot in the auction.
///
/// The price is per maund (40 kg) because that is how the haat quotes it; the
/// quantity arrives in maunds already rounded by the server.
class CropLot {
  const CropLot({
    required this.id,
    required this.title,
    required this.district,
    required this.quantityMaund,
    required this.askingPricePerMaund,
    required this.status,
    required this.expiresAt,
    this.crop,
    this.description,
    this.imageUrl,
    this.currentBidPerMaund,
    this.bidClosesAt,
    this.bidsCount = 0,
    this.farmerName,
    this.isMine = false,
    this.winning = false,
    this.soldPricePerMaund,
    this.soldAt,
    this.buyerName,
    this.farmerPhone,
    this.buyerPhone,
  });

  final String id;
  final String title;
  final String district;
  final double quantityMaund;
  final int askingPricePerMaund;

  /// ACTIVE | SOLD | EXPIRED | WITHDRAWN
  final String status;
  final DateTime expiresAt;
  final CropType? crop;
  final String? description;
  final String? imageUrl;
  final int? currentBidPerMaund;
  final DateTime? bidClosesAt;
  final int bidsCount;
  final String? farmerName;
  final bool isMine;
  final bool winning;
  final int? soldPricePerMaund;

  /// When the lot was settled. Null for a lot that never sold.
  final DateTime? soldAt;

  final String? buyerName;
  final String? farmerPhone;
  final String? buyerPhone;

  bool get isLive => status == 'ACTIVE';
  bool get isSold => status == 'SOLD';
  bool get hasBid => currentBidPerMaund != null;

  /// The price a buyer would pay today: the highest bid, else the asking price.
  /// A sold lot reports what it actually fetched.
  int get effectiveRate =>
      soldPricePerMaund ?? currentBidPerMaund ?? askingPricePerMaund;

  /// What the whole lot costs at [rate] taka per maund.
  int totalAt(int rate) => (quantityMaund * rate).round();

  factory CropLot.fromJson(Map<String, dynamic> json) => CropLot(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? '',
        district: json['district'] as String? ?? '',
        quantityMaund: (json['quantity_maund'] as num?)?.toDouble() ?? 0,
        askingPricePerMaund:
            (json['asking_price_per_maund'] as num?)?.round() ?? 0,
        status: json['status'] as String? ?? 'ACTIVE',
        expiresAt: DateTime.tryParse(json['expires_at'] as String? ?? '') ??
            DateTime.now(),
        crop: CropType.fromWire(json['crop'] as String?),
        description: json['description'] as String?,
        imageUrl: json['image_url'] as String?,
        currentBidPerMaund: (json['current_bid_per_maund'] as num?)?.round(),
        bidClosesAt: DateTime.tryParse(json['bid_closes_at'] as String? ?? ''),
        bidsCount: (json['bids_count'] as num?)?.toInt() ?? 0,
        farmerName: json['farmer_name'] as String?,
        isMine: json['is_mine'] as bool? ?? false,
        winning: json['winning'] as bool? ?? false,
        soldPricePerMaund: (json['sold_price_per_maund'] as num?)?.round(),
        soldAt: DateTime.tryParse(json['sold_at'] as String? ?? ''),
        buyerName: json['buyer_name'] as String?,
        farmerPhone: json['farmer_phone'] as String?,
        buyerPhone: json['buyer_phone'] as String?,
      );
}

/// A lot that was bought at auction. The farmer sees a sale, the vendor a
/// purchase — same row, `iAm` says which side is looking.
class CropSale {
  const CropSale({
    required this.id,
    required this.title,
    required this.district,
    required this.quantityMaund,
    required this.ratePerMaund,
    required this.total,
    required this.status,
    required this.createdAt,
    this.crop,
    this.imageUrl,
    this.farmerName,
    this.farmerPhone,
    this.vendorName,
    this.vendorPhone,
    this.iAm = 'vendor',
  });

  final String id;
  final String title;
  final String district;
  final double quantityMaund;
  final int ratePerMaund;
  final int total;
  final String status;
  final DateTime createdAt;
  final CropType? crop;
  final String? imageUrl;
  final String? farmerName;
  final String? farmerPhone;
  final String? vendorName;
  final String? vendorPhone;
  final String iAm;

  /// The name and number of whoever is on the other side of the deal.
  String? get counterpartyName => iAm == 'farmer' ? vendorName : farmerName;
  String? get counterpartyPhone => iAm == 'farmer' ? vendorPhone : farmerPhone;

  factory CropSale.fromJson(Map<String, dynamic> json) => CropSale(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? '',
        district: json['district'] as String? ?? '',
        quantityMaund: (json['quantity_maund'] as num?)?.toDouble() ?? 0,
        ratePerMaund: (json['rate_per_maund'] as num?)?.round() ?? 0,
        total: (json['total'] as num?)?.round() ?? 0,
        status: json['status'] as String? ?? 'CONFIRMED',
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
            DateTime.now(),
        crop: CropType.fromWire(json['crop'] as String?),
        imageUrl: json['image_url'] as String?,
        farmerName: json['farmer_name'] as String?,
        farmerPhone: json['farmer_phone'] as String?,
        vendorName: json['vendor_name'] as String?,
        vendorPhone: json['vendor_phone'] as String?,
        iAm: json['i_am'] as String? ?? 'vendor',
      );
}

/// The session plus the lots in it.
class ProduceFeed {
  const ProduceFeed({required this.window, required this.lots});

  final AuctionWindow window;
  final List<CropLot> lots;
}

/// What the server accepted: the new price and when the lot closes.
class BidResult {
  const BidResult({required this.currentBidPerMaund, required this.closesAt});

  final int currentBidPerMaund;
  final DateTime closesAt;
}

/// What the auction has been worth to one account, over all time.
///
/// The list endpoint returns a page of sales; these are aggregates over every
/// row, so a farmer who has sold more than a page still sees a true total.
class ProduceSummary {
  const ProduceSummary({
    required this.total,
    required this.quantityMaund,
    required this.salesCount,
    required this.liveLots,
    this.byDay = const [],
  });

  const ProduceSummary.empty()
      : total = 0,
        quantityMaund = 0,
        salesCount = 0,
        liveLots = 0,
        byDay = const [];

  /// Money earned (a farmer) or spent (a shop), in whole taka.
  final int total;
  final double quantityMaund;
  final int salesCount;

  /// Lots still on the block — what could still turn into money.
  final int liveLots;
  final List<ProduceDayTotal> byDay;

  bool get isEmpty => salesCount == 0;

  factory ProduceSummary.fromJson(Map<String, dynamic> json) => ProduceSummary(
        total: (json['total'] as num?)?.round() ?? 0,
        quantityMaund: (json['quantity_maund'] as num?)?.toDouble() ?? 0,
        salesCount: (json['sales_count'] as num?)?.toInt() ?? 0,
        liveLots: (json['live_lots'] as num?)?.toInt() ?? 0,
        byDay: ((json['by_day'] as List<dynamic>?) ?? const [])
            .map((e) => ProduceDayTotal.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// One Dhaka day of trade.
class ProduceDayTotal {
  const ProduceDayTotal({
    required this.day,
    required this.total,
    required this.quantityMaund,
    required this.count,
  });

  /// `YYYY-MM-DD` in Dhaka time, bucketed by the server.
  final String day;
  final int total;
  final double quantityMaund;
  final int count;

  factory ProduceDayTotal.fromJson(Map<String, dynamic> json) => ProduceDayTotal(
        day: json['day'] as String? ?? '',
        total: (json['total'] as num?)?.round() ?? 0,
        quantityMaund: (json['quantity_maund'] as num?)?.toDouble() ?? 0,
        count: (json['count'] as num?)?.toInt() ?? 0,
      );
}
