import 'package:chama_ledger/app/bootstrap.dart';
import 'package:chama_ledger/app/flavor.dart';

/// The demo: fake repositories and seeded fictional data, with no backend and no Firebase.
/// Build with `--flavor demo -t lib/main_demo.dart`.
void main() => bootstrap(Flavor.demo);
