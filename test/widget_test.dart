import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:resepku/main.dart';
import 'package:resepku/providers/favorite_provider.dart';
import 'package:resepku/providers/settings_provider.dart';
import 'package:resepku/services/recipe_service.dart';
import 'package:resepku/widgets/recipe_grid_card.dart';
import 'package:resepku/widgets/recipe_tile.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fakes.dart';
import 'fixtures.dart';

MockClient okClient() =>
    MockClient((_) async => http.Response(recipesJson, 200));

void usePhoneSize(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(360, 800);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget buildApp(
  http.Client client, {
  MemoryFavoriteStore? store,
  SettingsProvider? settings,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(
        create: (context) => settings ?? SettingsProvider(),
      ),
      ChangeNotifierProvider(
        create: (context) =>
            FavoriteProvider(store ?? MemoryFavoriteStore())..load(),
      ),
      Provider(
        create: (context) => RecipeService(client: client),
        dispose: (context, service) => service.close(),
      ),
    ],
    child: const ResepKuApp(),
  );
}

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  testWidgets(
    'Pilihan grid dibaca dari SharedPreferences saat aplikasi dibuka',
    (tester) async {
      usePhoneSize(tester);
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.withData({
            SettingsProvider.keyGrid: true,
          });
      final settings = SettingsProvider();
      await settings.load();

      await tester.pumpWidget(buildApp(okClient(), settings: settings));
      await tester.pumpAndSettle();

      expect(find.byType(RecipeGridCard), findsWidgets);
      expect(find.byType(RecipeTile), findsNothing);
    },
  );

  testWidgets(
    'Favorit dan catatan yang tersimpan tampil saat aplikasi dibuka',
    (tester) async {
      usePhoneSize(tester);
      final store = MemoryFavoriteStore([sampleFavorite(note: 'Tambah keju')]);
      await tester.pumpWidget(buildApp(okClient(), store: store));
      await tester.pumpAndSettle();

      expect(find.text('1'), findsOneWidget);
      await tester.tap(find.byTooltip('Favorit saya'));
      await tester.pumpAndSettle();

      expect(find.text('Classic Margherita Pizza'), findsOneWidget);
      expect(find.textContaining('Tambah keju'), findsOneWidget);
    },
  );

  testWidgets('hapus semua dapat dibatalkan dan perlu konfirmasi', (
    tester,
  ) async {
    usePhoneSize(tester);
    final store = MemoryFavoriteStore([sampleFavorite()]);
    await tester.pumpWidget(buildApp(okClient(), store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Pengaturan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus semua favorit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(await store.getAll(), hasLength(1));

    await tester.tap(find.text('Hapus semua favorit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(await store.getAll(), isEmpty);
    expect(find.text('Semua favorit dihapus.'), findsOneWidget);
  });

  testWidgets('Sudah dimasak menaikkan penghitung dan menjaga catatan', (
    tester,
  ) async {
    usePhoneSize(tester);
    final store = MemoryFavoriteStore([sampleFavorite(note: 'Kurangi garam')]);
    await tester.pumpWidget(buildApp(okClient(), store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Favorit saya'));
    await tester.pumpAndSettle();

    expect(find.text('Dimasak 0 kali'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Sudah dimasak'));
    await tester.pumpAndSettle();

    expect(find.text('Dimasak 1 kali'), findsOneWidget);
    expect(find.text('Kurangi garam'), findsOneWidget);
    expect((await store.getAll()).single.cookedCount, 1);
  });
}
