import 'package:flutter/foundation.dart' show kProfileMode, kReleaseMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers/settings_provider.dart';
import 'local/diagnosis_queue.dart';
import 'models/product.dart';
import 'local/pending_diagnosis_store.dart';
import 'mock/mock_article_repository.dart';
import 'mock/mock_ops_repositories.dart';
import 'mock/mock_produce_repository.dart';
import 'mock/mock_repositories.dart';
import 'mock/mock_notification_repository.dart';
import 'remote/api_client.dart';
import 'remote/remote_admin_repository.dart';
import 'remote/remote_article_repository.dart';
import 'remote/remote_call_repository.dart';
import 'remote/remote_auth_repository.dart';
import 'remote/remote_crop_repository.dart';
import 'remote/remote_diagnosis_repository.dart';
import 'remote/remote_expert_repository.dart';
import 'remote/remote_market_repository.dart';
import 'remote/remote_notification_repository.dart';
import 'remote/remote_news_repository.dart';
import 'remote/remote_produce_repository.dart';
import 'remote/remote_vendor_repository.dart';
import 'remote/remote_weather_repository.dart';
import 'remote/remote_voice_repository.dart';
import 'remote/token_store.dart';
import 'repositories/admin_repository.dart';
import 'repositories/article_repository.dart';
import 'repositories/auth_repository.dart';
import 'repositories/call_repository.dart';
import 'repositories/crop_repository.dart';
import 'repositories/diagnosis_repository.dart';
import 'repositories/expert_repository.dart';
import 'repositories/expert_review_repository.dart';
import 'repositories/market_repository.dart';
import 'repositories/notification_repository.dart';
import 'repositories/news_repository.dart';
import 'repositories/produce_repository.dart';
import 'models/produce.dart';
import 'repositories/vendor_repository.dart';
import 'repositories/voice_repository.dart';
import 'repositories/weather_repository.dart';

/// Shared so a failure rate raised in the debug menu applies to every remaining
/// mock at once instead of one repository at a time.
final mockConfigProvider = Provider<MockConfig>((ref) => MockConfig());

final tokenStoreProvider = Provider<TokenStore>((ref) => TokenStore());

final apiClientProvider = Provider<ApiClient>(
  (ref) => ApiClient(tokens: ref.watch(tokenStoreProvider)),
);

/// Mock repositories exist for the widget tests only.
///
/// A real build must never fall through to them. An earlier version returned
/// `true` when `WidgetsBinding` was not yet initialised, which meant that reading
/// any provider before `runApp` silently turned the whole app into demo data.
/// Release and profile builds are always remote; the test binding is the only
/// automatic signal.
final useMockRepositoriesProvider = Provider<bool>((ref) {
  if (kReleaseMode || kProfileMode) return false;
  if (const bool.fromEnvironment('USE_MOCKS')) return true;

  try {
    final binding = WidgetsBinding.instance;
    return binding.runtimeType.toString().contains('Test');
  } catch (_) {
    // No binding yet: a real launch, so use the real repositories.
    return false;
  }
});

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => RemoteAuthRepository(ref.watch(apiClientProvider)),
);

final diagnosisRepositoryProvider = Provider<DiagnosisRepository>((ref) {
  final useMock = ref.watch(useMockRepositoriesProvider);
  if (useMock) {
    return MockDiagnosisRepository(config: ref.watch(mockConfigProvider));
  }
  return RemoteDiagnosisRepository(
    ref.watch(apiClientProvider),
  );
});

final pendingDiagnosisStoreProvider = Provider<PendingDiagnosisStore>(
  (ref) => PendingDiagnosisStore(ref.watch(sharedPreferencesProvider)),
);

/// Photos captured without signal. Kept next to the repositories because it
/// drives `diagnosisRepositoryProvider` rather than living above it.
final diagnosisQueueProvider = Provider<DiagnosisQueue>(
  (ref) => DiagnosisQueue(
    repository: ref.watch(diagnosisRepositoryProvider),
    store: ref.watch(pendingDiagnosisStoreProvider),
  ),
);

final marketRepositoryProvider = Provider<MarketRepository>((ref) {
  if (ref.watch(useMockRepositoriesProvider)) {
    return MockMarketRepository(config: ref.watch(mockConfigProvider));
  }
  return RemoteMarketRepository(ref.watch(apiClientProvider));
});

/// Every verified listing, unfiltered.
///
/// The farmer's price watch is not a search result: it answers "what does the
/// haat cost right now" regardless of whatever was last typed into the market
/// screen, so it cannot reuse that screen's filtered provider.
// autoDispose: a price or stock change made after the farmer closed the card
// would otherwise stay invisible for the rest of the session.
final marketFeedProvider = FutureProvider.autoDispose<List<Product>>(
  (ref) => ref.watch(marketRepositoryProvider).products(),
);

/// The farmer-to-vendor crop auction.
final produceRepositoryProvider = Provider<ProduceRepository>((ref) {
  if (ref.watch(useMockRepositoriesProvider)) {
    return MockProduceRepository();
  }
  return RemoteProduceRepository(ref.watch(apiClientProvider));
});

/// The live session and its lots. autoDispose so walking away from the auction
/// and coming back re-reads the price rather than showing a stale bid.
final auctionFeedProvider = FutureProvider.autoDispose<ProduceFeed>(
  (ref) => ref.watch(produceRepositoryProvider).auction(),
);

/// Lots that have left the live grid. Fetched only when the archive is opened,
/// so the auction page does not pay for it on every poll.
final auctionHistoryProvider = FutureProvider.autoDispose<List<CropLot>>(
  (ref) => ref.watch(produceRepositoryProvider).auctionHistory(),
);

final myLotsProvider = FutureProvider.autoDispose<ProduceFeed>(
  (ref) => ref.watch(produceRepositoryProvider).myLots(),
);

final produceSalesProvider = FutureProvider.autoDispose<List<CropSale>>(
  (ref) => ref.watch(produceRepositoryProvider).sales(),
);

/// Auction totals for the dashboard: earned, sold, still on the block.
final produceSummaryProvider = FutureProvider.autoDispose<ProduceSummary>(
  (ref) => ref.watch(produceRepositoryProvider).summary(),
);

final newsRepositoryProvider = Provider<NewsRepository>((ref) {
  if (ref.watch(useMockRepositoriesProvider)) {
    return MockNewsRepository(config: ref.watch(mockConfigProvider));
  }
  return RemoteNewsRepository(ref.watch(apiClientProvider));
});

final weatherRepositoryProvider = Provider<WeatherRepository>((ref) {
  if (ref.watch(useMockRepositoriesProvider)) {
    return MockWeatherRepository(config: ref.watch(mockConfigProvider));
  }
  return RemoteWeatherRepository(ref.watch(apiClientProvider));
});

final voiceRepositoryProvider = Provider<VoiceRepository>((ref) {
  final useMock = ref.watch(useMockRepositoriesProvider);
  if (useMock) {
    return MockVoiceRepository(config: ref.watch(mockConfigProvider));
  }
  return RemoteVoiceRepository(
    ref.watch(apiClientProvider),
  );
});

final cropRepositoryProvider = Provider<CropRepository>((ref) {
  if (ref.watch(useMockRepositoriesProvider)) {
    return MockCropRepository(config: ref.watch(mockConfigProvider));
  }
  return RemoteCropRepository(ref.watch(apiClientProvider));
});

final vendorRepositoryProvider = Provider<VendorRepository>((ref) {
  if (ref.watch(useMockRepositoriesProvider)) {
    return MockVendorRepository(config: ref.watch(mockConfigProvider));
  }
  return RemoteVendorRepository(ref.watch(apiClientProvider));
});

/// The callback queue behind the call buttons — shared by every role.
final callRepositoryProvider = Provider<CallRepository>((ref) {
  if (ref.watch(useMockRepositoriesProvider)) {
    return MockCallRepository();
  }
  return RemoteCallRepository(ref.watch(apiClientProvider));
});

final expertRepositoryProvider = Provider<ExpertRepository>((ref) {
  if (ref.watch(useMockRepositoriesProvider)) {
    return MockExpertRepository(config: ref.watch(mockConfigProvider));
  }
  return RemoteExpertRepository(ref.watch(apiClientProvider));
});

/// The review queue is the same desk, so it is the same instance. A second
/// object would let the tab badge and the queue list disagree.
final expertReviewRepositoryProvider = Provider<ExpertReviewRepository>(
  (ref) => ref.watch(expertRepositoryProvider) as ExpertReviewRepository,
);

/// The farmer's advisory feed, backed by the articles experts publish.
final articleRepositoryProvider = Provider<ArticleRepository>((ref) {
  if (ref.watch(useMockRepositoriesProvider)) {
    return MockArticleRepository(
      expert: ref.watch(expertRepositoryProvider) as MockExpertRepository,
    );
  }
  return RemoteArticleRepository(ref.watch(apiClientProvider));
});

/// Unlike every other repository this one used to be remote-only, so the
/// admin console could not be opened against the mock data at all — its
/// overview sat on a loading skeleton forever.
final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  if (ref.watch(useMockRepositoriesProvider)) {
    return MockAdminRepository(config: ref.watch(mockConfigProvider));
  }
  return RemoteAdminRepository(ref.watch(apiClientProvider));
});

/// The bell every role carries in its header.
final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  if (ref.watch(useMockRepositoriesProvider)) {
    return MockNotificationRepository();
  }
  return RemoteNotificationRepository(ref.watch(apiClientProvider));
});

/// Unread rows and the list itself, fetched together so the badge and the sheet
/// cannot disagree about what is new.
