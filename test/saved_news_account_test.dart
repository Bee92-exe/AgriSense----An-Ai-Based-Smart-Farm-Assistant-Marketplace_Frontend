import 'package:agrisense/core/providers/session_provider.dart';
import 'package:agrisense/data/mock/mock_repositories.dart';
import 'package:agrisense/data/models/enums.dart';
import 'package:agrisense/data/models/news_item.dart';
import 'package:agrisense/data/models/user.dart';
import 'package:agrisense/data/providers.dart';
import 'package:agrisense/features/news/saved_news_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Bookmarks belong to an account, not to the phone.
///
/// `savedNewsProvider` was a plain `FutureProvider`, so its result survived a
/// sign-out. On a shared handset — the common case this app is built for — the
/// next farmer to sign in was shown the previous farmer's list without a single
/// request being made. The provider is now keyed on the signed-in user, and
/// this is the test that says so.

/// A mutable "who is signed in" source, so the test can change accounts the way
/// the session notifier does at runtime.
class _SignedIn extends Notifier<AppUser?> {
  @override
  AppUser? build() => _farmerA;

  void signInAs(AppUser? user) => state = user;
}

final _signedIn = NotifierProvider<_SignedIn, AppUser?>(_SignedIn.new);

class _CountingNewsRepository extends MockNewsRepository {
  int savedCalls = 0;

  @override
  Future<List<NewsItem>> saved({int page = 1}) async {
    savedCalls++;
    return const [];
  }
}

const _farmerA = AppUser(
  id: 'usr-0001',
  name: 'আব্দুল করিম',
  mobile: '01711000001',
  role: Role.farmer,
  status: AccountStatus.active,
);

const _farmerB = AppUser(
  id: 'usr-0002',
  name: 'রহিম উদ্দিন',
  mobile: '01711000002',
  role: Role.farmer,
  status: AccountStatus.active,
);

void main() {
  test('a new account does not inherit the previous bookmarks', () async {
    final repository = _CountingNewsRepository();

    final container = ProviderContainer(
      overrides: [
        newsRepositoryProvider.overrideWithValue(repository),
        currentUserProvider.overrideWith((ref) => ref.watch(_signedIn)),
      ],
    );
    addTearDown(container.dispose);

    // Keep the provider alive across the account change; autoDispose would
    // otherwise drop it between the two reads and the test would pass for the
    // wrong reason.
    container.listen(savedNewsProvider, (_, _) {});

    await container.read(savedNewsProvider.future);
    expect(repository.savedCalls, 1, reason: 'first account loads its bookmarks');

    container.read(_signedIn.notifier).signInAs(_farmerB);
    await container.read(savedNewsProvider.future);

    expect(
      repository.savedCalls,
      2,
      reason: 'a different account must ask the server, not reuse the cache',
    );
  });

  test('signing out drops the list instead of keeping it', () async {
    final repository = _CountingNewsRepository();

    final container = ProviderContainer(
      overrides: [
        newsRepositoryProvider.overrideWithValue(repository),
        currentUserProvider.overrideWith((ref) => ref.watch(_signedIn)),
      ],
    );
    addTearDown(container.dispose);

    container.listen(savedNewsProvider, (_, _) {});

    await container.read(savedNewsProvider.future);
    expect(repository.savedCalls, 1);

    container.read(_signedIn.notifier).signInAs(null);
    final bookmarks = await container.read(savedNewsProvider.future);

    expect(bookmarks, isEmpty);
    expect(
      repository.savedCalls,
      1,
      reason: 'nobody is signed in, so there is nothing to ask for',
    );
  });
}
