import 'package:chama_ledger/app/bootstrap.dart';
import 'package:chama_ledger/app/flavor.dart';

/// Development, against a local or staging platform: --dart-define-from-file=env/dev.json.
/// Build with `--flavor dev -t lib/main_dev.dart`.
void main() => bootstrap(Flavor.dev);
