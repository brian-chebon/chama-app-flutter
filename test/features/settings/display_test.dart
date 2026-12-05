import 'package:chama_ledger/app/app.dart';
import 'package:chama_ledger/app/di.dart';
import 'package:chama_ledger/features/settings/data/display_settings_stores.dart';
import 'package:chama_ledger/features/settings/domain/display.dart';
import 'package:chama_ledger/features/settings/presentation/display_cubit.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/demo_app.dart';

void main() {
  group('the secure store', () {
    setUp(() => FlutterSecureStorage.setMockInitialValues({}));

    test('follows the phone until something is picked, then keeps it', () async {
      final store = SecureDisplaySettingsStore();
      expect(await store.read(), const DisplayPreferences());

      await store.write(const DisplayPreferences(languageCode: 'sw', themeMode: ThemeMode.dark));
      expect(
        await SecureDisplaySettingsStore().read(),
        const DisplayPreferences(languageCode: 'sw', themeMode: ThemeMode.dark),
      );

      await store.write(const DisplayPreferences(themeMode: ThemeMode.light));
      expect(await store.read(), const DisplayPreferences(themeMode: ThemeMode.light));
    });

    test('ignores a language the app does not ship', () async {
      FlutterSecureStorage.setMockInitialValues({'display_language': 'fr', 'display_theme': 'nonsense'});

      expect(await SecureDisplaySettingsStore().read(), const DisplayPreferences());
    });
  });

  test('the cubit changes one thing at a time and keeps both', () async {
    final store = InMemoryDisplaySettingsStore();
    final cubit = DisplayCubit(store);
    addTearDown(cubit.close);

    await cubit.setLanguage('sw');
    await cubit.setThemeMode(ThemeMode.dark);
    await cubit.setLanguage(null);

    expect(cubit.state, const DisplayPreferences(themeMode: ThemeMode.dark));
    expect(await store.read(), cubit.state);
  });

  group('in the app', () {
    setUp(setUpDemo);
    tearDown(getIt.reset);

    testWidgets('switches to Kiswahili from settings, at once', (tester) async {
      await tester.pumpWidget(const ChamaApp());
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Show menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButton<String?>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kiswahili').last);
      await tester.pumpAndSettle();

      expect(find.text('Mipangilio'), findsOneWidget);
      expect((await getIt<DisplaySettingsStore>().read()).languageCode, 'sw');
    });

    testWidgets('opens in the language picked before', (tester) async {
      await getIt<DisplaySettingsStore>().write(const DisplayPreferences(languageCode: 'sw'));

      await tester.pumpWidget(const ChamaApp());
      await tester.pumpAndSettle();

      expect(find.byTooltip('Onyesha menyu'), findsOneWidget);
    });
  });
}
