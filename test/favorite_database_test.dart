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

  test('migrasi versi 1 ke 2 tidak menghapus data', () async {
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
    await upgraded.updateNote(1, 'Pedas');
    expect((await upgraded.getAll()).single.note, 'Pedas');
  });
}
