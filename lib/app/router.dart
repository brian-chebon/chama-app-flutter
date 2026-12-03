import 'package:chama_ledger/app/not_found_page.dart';
import 'package:chama_ledger/features/home/presentation/home_page.dart';
import 'package:go_router/go_router.dart';

/// Every path in the app, written once for links, notifications and deep links (SPEC §3.10, §3.11).
abstract final class Routes {
  static const home = '/';
}

/// The app's router. [initialLocation] lets tests start on any path, as a deep link would.
///
/// An unknown path, such as a notification for a screen this version doesn't have, shows [NotFoundPage] instead of
/// crashing.
GoRouter createRouter({String initialLocation = Routes.home}) => GoRouter(
  initialLocation: initialLocation,
  routes: [GoRoute(path: Routes.home, builder: (context, state) => const HomePage())],
  errorBuilder: (context, state) => const NotFoundPage(),
);
