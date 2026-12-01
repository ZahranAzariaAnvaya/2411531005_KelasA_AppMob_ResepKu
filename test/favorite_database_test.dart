import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:resepku/data/favorite_database.dart';
import 'package:resepku/models/favorite.dart';
import 'package:resepku/models/recipe.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const rendang = Recipe(
  id: 1,
  name: 'Rendang',
  cuisine: 'Indonesian',
  difficulty: 'Hard',
  prepTimeMinutes: 30,
  cookTimeMinutes: 180,
  servings: 6,
  caloriesPerServing: 450,
  rating: 4.9,
  image: '',
  ingredients: ['Daging sapi', 'Santan', 'Cabai'],
  instructions: ['Tumis bumbu.', 'Masak dengan santan hingga kering.'],
);

final favRendang = Favorite(recipe: rendang, savedAt: DateTime(2026, 10, 1));
final favSoto = Favorite(
  recipe: Recipe.fromJson({'id': 2, 'name': 'Soto Padang'}),
  savedAt: DateTime(2026, 10, 2),
);

void main() {
  sqfliteFfiInit();
  late FavoriteDatabase db;
  setUp(() {
    db = FavoriteDatabase(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
  });
  tearDown(() => db.close());

  test('insert lalu getAll, yang terbaru di atas', () async {
    await db.insert(favRendang);
    await db.insert(favSoto);
    final all = await db.getAll();
    expect(all.map((item) => item.recipe.name), ['Soto Padang', 'Rendang']);
  });

  test('resep tersimpan utuh, termasuk bahan dan langkah', () async {
    await db.insert(favRendang);
    final saved = (await db.getAll()).single;
    expect(saved.recipe.ingredients, rendang.ingredients);
    expect(saved.recipe.instructions, rendang.instructions);
    expect(saved.savedAt, favRendang.savedAt);
  });

  test('insert id yang sama mengganti baris lama', () async {
    await db.insert(favRendang);
    await db.insert(favRendang.copyWith(note: 'versi baru'));
    expect((await db.getAll()).single.note, 'versi baru');
  });

  test('updateNote dan delete', () async {
    await db.insert(favRendang);
    await db.updateNote(1, 'Kurangi santan');
    expect((await db.getAll()).single.note, 'Kurangi santan');
    await db.delete(1);
    expect(await db.getAll(), isEmpty);
  });

  test('deleteAll menghapus seluruh favorit dan catatan', () async {
    await db.insert(favRendang.copyWith(note: 'Pedas'));
    await db.insert(favSoto);
    await db.deleteAll();
    expect(await db.getAll(), isEmpty);
  });

  test(
    'incrementCooked menambah hanya penghitung resep yang dipilih',
    () async {
      await db.insert(favRendang.copyWith(note: 'Kurangi garam'));
      await db.insert(favSoto);

      expect(
        await Future.wait([db.incrementCooked(1), db.incrementCooked(1)]),
        [1, 1],
      );
      expect(await db.incrementCooked(999), 0);

      final all = await db.getAll();
      expect(all.map((item) => item.cookedCount), [0, 2]);
      expect(all.last.note, 'Kurangi garam');
    },
  );

  test('migrasi langsung dari versi 1 ke 3 menjaga favorit lama', () async {
    final dir = await Directory.systemTemp.createTemp('resepku_test');
    addTearDown(() => dir.delete(recursive: true));
    final path = p.join(dir.path, 'lama.db');

    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) => db.execute(
          'CREATE TABLE favorites (id INTEGER PRIMARY KEY, name TEXT NOT NULL, '
          'data TEXT NOT NULL, saved_at INTEGER NOT NULL)',
        ),
      ),
    );
    try {
      final row = favRendang.toMap();
      await old.insert('favorites', {
        for (final column in ['id', 'name', 'data', 'saved_at'])
          column: row[column],
      });
    } finally {
      await old.close();
    }

    final upgraded = FavoriteDatabase(factory: databaseFactoryFfi, path: path);
    addTearDown(upgraded.close);
    final saved = (await upgraded.getAll()).single;
    expect(saved.recipe.name, 'Rendang');
    expect(saved.savedAt, favRendang.savedAt);
    expect(saved.note, '');
    expect(saved.cookedCount, 0);
    await upgraded.updateNote(1, 'Pedas');
    expect((await upgraded.getAll()).single.note, 'Pedas');
  });

  test('migrasi versi 2 ke 3 menjaga catatan dan menyimpan jumlah dimasak', () async {
    final dir = await Directory.systemTemp.createTemp('resepku_test');
    addTearDown(() => dir.delete(recursive: true));
    final path = p.join(dir.path, 'versi_2.db');
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, version) => db.execute(
          'CREATE TABLE favorites (id INTEGER PRIMARY KEY, name TEXT NOT NULL, '
          "data TEXT NOT NULL, note TEXT NOT NULL DEFAULT '', "
          'saved_at INTEGER NOT NULL)',
        ),
      ),
    );
    try {
      final row = favRendang.copyWith(note: 'Kurangi garam').toMap()
        ..remove('cooked_count');
      await old.insert('favorites', row);
    } finally {
      await old.close();
    }

    final upgraded = FavoriteDatabase(factory: databaseFactoryFfi, path: path);
    addTearDown(upgraded.close);
    final saved = (await upgraded.getAll()).single;
    expect(saved.recipe.name, 'Rendang');
    expect(saved.savedAt, favRendang.savedAt);
    expect(saved.note, 'Kurangi garam');
    expect(saved.cookedCount, 0);

    await upgraded.incrementCooked(saved.recipe.id);
    await upgraded.close();
    final reopened = (await upgraded.getAll()).single;
    expect(reopened.cookedCount, 1);
    expect(reopened.note, 'Kurangi garam');
  });
}
