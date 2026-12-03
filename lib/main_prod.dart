import 'package:chama_ledger/app/bootstrap.dart';
import 'package:chama_ledger/app/flavor.dart';

/// The Play Store build, against the production platform: --dart-define-from-file=env/prod.json.
/// Build with `--flavor prod -t lib/main_prod.dart`.
void main() => bootstrap(Flavor.prod);
