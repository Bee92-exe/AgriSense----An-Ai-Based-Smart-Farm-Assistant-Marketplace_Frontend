import '../models/enums.dart';
import '../models/produce.dart';
import '../repositories/produce_repository.dart';

/// Demo data for the auction, used by widget tests and the mock build.
///
/// Times are relative to now so a screenshot always shows a live session and a
/// lot that is a minute from closing, instead of whatever happened at the time
/// the fixture was written.
class MockProduceRepository implements ProduceRepository {
  MockProduceRepository();

  final List<CropLot> _lots = [];
  final List<CropSale> _sales = [
    CropSale(
      id: 'sale-1',
      title: 'আলু — ডায়মন্ড',
      district: 'বগুড়া',
      quantityMaund: 12,
      ratePerMaund: 1150,
      total: 13800,
      status: 'CONFIRMED',
      createdAt: DateTime.now().subtract(const Duration(days: 1)),
      crop: CropType.potato,
      farmerName: 'রহিম উদ্দিন',
      farmerPhone: '+8801711000000',
      vendorName: 'সবুজ কৃষি ভাণ্ডার',
      vendorPhone: '+8801811000000',
      iAm: 'vendor',
    ),
  ];

  Future<void> _lag() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  AuctionWindow get _window => AuctionWindow(
    open: true,
    startsAt: DateTime.now(),
    endsAt: DateTime.now().add(const Duration(hours: 2)),
  );

  void _seed() {
    if (_lots.isNotEmpty) return;
    final now = DateTime.now();
    _lots.addAll([
      CropLot(
        id: 'lot-1',
        title: 'সোনালিকা ধান',
        district: 'দিনাজপুর',
        quantityMaund: 8,
        askingPricePerMaund: 1200,
        status: 'ACTIVE',
        expiresAt: now.add(const Duration(hours: 20)),
        crop: CropType.rice,
        currentBidPerMaund: 1240,
        bidClosesAt: now.add(const Duration(seconds: 42)),
        bidsCount: 6,
        farmerName: 'করিম মিয়া',
        description: 'একবার ধান, রোদে শুকানো।',
      ),
      CropLot(
        id: 'lot-2',
        title: 'আলু — ডায়মন্ড',
        district: 'বগুড়া',
        quantityMaund: 15,
        askingPricePerMaund: 1050,
        status: 'ACTIVE',
        expiresAt: now.add(const Duration(hours: 40)),
        crop: CropType.potato,
        currentBidPerMaund: 1080,
        bidsCount: 3,
        farmerName: 'আপনি',
        isMine: true,
      ),
      CropLot(
        id: 'lot-3',
        title: 'টমেটো — রোমা',
        district: 'যশোর',
        quantityMaund: 4,
        askingPricePerMaund: 900,
        status: 'ACTIVE',
        expiresAt: now.add(const Duration(hours: 8)),
        crop: CropType.tomato,
        bidsCount: 0,
        farmerName: 'জাহিদ হাসান',
        isMine: false,
      ),
    ]);
  }

  @override
  Future<ProduceFeed> auction() async {
    await _lag();
    _seed();
    // Open lots first, then the ones already sold — the same order the server
    // returns, so the mock does not teach the UI a different shape.
    final open = _lots.where((lot) => lot.isLive).toList()
      ..sort((a, b) => a.expiresAt.compareTo(b.expiresAt));
    final sold = _lots.where((lot) => lot.isSold).toList()
      ..sort(
        (a, b) => (b.soldAt ?? b.expiresAt).compareTo(a.soldAt ?? a.expiresAt),
      );
    return ProduceFeed(window: _window, lots: [...open, ...sold]);
  }

  @override
  Future<List<CropLot>> auctionHistory() async {
    await _lag();
    _seed();
    return _lots.where((lot) => !lot.isLive).toList()..sort(
      (a, b) => (b.soldAt ?? b.expiresAt).compareTo(a.soldAt ?? a.expiresAt),
    );
  }

  @override
  Future<ProduceFeed> myLots() async {
    await _lag();
    _seed();
    return ProduceFeed(
      window: _window,
      lots: _lots.where((lot) => lot.isMine).toList(),
    );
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
    await _lag();
    final lot = CropLot(
      id: 'lot-${_lots.length + 1}',
      title: title,
      district: district,
      quantityMaund: quantityMaund,
      askingPricePerMaund: askingPricePerMaund,
      status: 'ACTIVE',
      expiresAt: DateTime.now().add(const Duration(days: 3)),
      crop: crop,
      description: description,
      farmerName: 'আপনি',
      isMine: true,
    );
    _lots.add(lot);
    return lot;
  }

  @override
  Future<void> withdrawLot(String lotId) async {
    await _lag();
    final index = _lots.indexWhere((lot) => lot.id == lotId);
    if (index < 0) return;
    final lot = _lots[index];
    _lots[index] = CropLot(
      id: lot.id,
      title: lot.title,
      district: lot.district,
      quantityMaund: lot.quantityMaund,
      askingPricePerMaund: lot.askingPricePerMaund,
      status: 'WITHDRAWN',
      expiresAt: lot.expiresAt,
      crop: lot.crop,
      isMine: true,
    );
  }

  @override
  Future<String> uploadPhoto({
    required String lotId,
    required List<int> bytes,
    required String filename,
  }) async {
    await _lag();
    return 'https://example.invalid/produce/$filename';
  }

  @override
  Future<BidResult> placeBid({
    required String lotId,
    required int amountPerMaund,
  }) async {
    await _lag();
    final closesAt = DateTime.now().add(const Duration(seconds: 60));
    final index = _lots.indexWhere((lot) => lot.id == lotId);
    if (index >= 0) {
      final lot = _lots[index];
      _lots[index] = CropLot(
        id: lot.id,
        title: lot.title,
        district: lot.district,
        quantityMaund: lot.quantityMaund,
        askingPricePerMaund: lot.askingPricePerMaund,
        status: 'ACTIVE',
        expiresAt: lot.expiresAt,
        crop: lot.crop,
        currentBidPerMaund: amountPerMaund,
        bidClosesAt: closesAt,
        bidsCount: lot.bidsCount + 1,
        farmerName: lot.farmerName,
        winning: true,
      );
    }
    return BidResult(currentBidPerMaund: amountPerMaund, closesAt: closesAt);
  }

  @override
  Future<List<CropSale>> sales() async {
    await _lag();
    return List.unmodifiable(_sales);
  }

  @override
  Future<ProduceSummary> summary() async {
    await _lag();
    // Seeded first: on a fresh repository `_lots` is empty until something calls
    // `myLots()`, so the summary reported no live lots on the screen that opens
    // before it.
    _seed();
    final total = _sales.fold<int>(0, (sum, sale) => sum + sale.total);
    final maund = _sales.fold<double>(
      0,
      (sum, sale) => sum + sale.quantityMaund,
    );
    // Bucketed by calendar day so the chart has more than one bar to draw.
    final days = <String, ProduceDayTotal>{};
    for (final sale in _sales) {
      final day = sale.createdAt.toIso8601String().substring(0, 10);
      final existing = days[day];
      days[day] = ProduceDayTotal(
        day: day,
        total: (existing?.total ?? 0) + sale.total,
        quantityMaund: (existing?.quantityMaund ?? 0) + sale.quantityMaund,
        count: (existing?.count ?? 0) + 1,
      );
    }
    final ordered = days.values.toList()
      ..sort((a, b) => a.day.compareTo(b.day));
    return ProduceSummary(
      total: total,
      quantityMaund: maund,
      salesCount: _sales.length,
      // `isMine` matters: `ProduceSummary.liveLots` is this farmer's lots on the
      // block, and counting the seeded neighbour's made the number wrong.
      liveLots: _lots.where((lot) => lot.isLive && lot.isMine).length,
      byDay: ordered,
    );
  }
}
