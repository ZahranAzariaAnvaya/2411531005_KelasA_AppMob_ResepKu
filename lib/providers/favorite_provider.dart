import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:resepku/data/favorite_database.dart';
import 'package:resepku/models/favorite.dart';
import 'package:resepku/models/recipe.dart';

/// Daftar resep favorit. Isinya disimpan di memori agar
/// widget dapat membacanya tanpa await, dan setiap
/// perubahan ditulis ke FavoriteStore.
class FavoriteProvider extends ChangeNotifier {
  FavoriteProvider(this._store);

  final FavoriteStore _store;
  List<Favorite> _items = [];

  // Dari luar hanya boleh dibaca.
  UnmodifiableListView<Favorite> get items => UnmodifiableListView(_items);

  int get count => _items.length;

  bool isFavorite(Recipe recipe) => _items.any((f) => f.recipe.id == recipe.id);

  /// Mengisi memori dari penyimpanan saat aplikasi dibuka.
  Future<void> load() async {
    _items = await _store.getAll();
    notifyListeners();
  }

  Future<void> toggle(Recipe recipe) async {
    if (isFavorite(recipe)) {
      _items.removeWhere((f) => f.recipe.id == recipe.id);

      notifyListeners();
      await _store.delete(recipe.id);
    } else {
      final favorite = Favorite(recipe: recipe, savedAt: DateTime.now());

      _items.insert(0, favorite);
      notifyListeners();
      await _store.insert(favorite);
    }
  }

  Future<void> updateNote(int id, String note) async {
    final index = _items.indexWhere((item) => item.recipe.id == id);
    if (index < 0) return;

    final previous = _items[index];
    final updated = previous.copyWith(note: note);
    _items[index] = updated;
    notifyListeners();

    try {
      await _store.updateNote(id, note);
    } catch (_) {
      final updatedIndex = _items.indexWhere(
        (item) =>
            item.recipe.id == id &&
            item.savedAt == previous.savedAt &&
            item.note == note,
      );
      if (updatedIndex >= 0) {
        _items[updatedIndex] = _items[updatedIndex].copyWith(
          note: previous.note,
        );
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<void> incrementCooked(int id) async {
    final index = _items.indexWhere((item) => item.recipe.id == id);
    if (index < 0) return;

    final savedAt = _items[index].savedAt;
    if (await _store.incrementCooked(id) == 0) return;

    // Perbarui favorit yang sama jika masih ada setelah penulisan.
    final currentIndex = _items.indexWhere(
      (item) => item.recipe.id == id && item.savedAt == savedAt,
    );
    if (currentIndex < 0) return;

    final current = _items[currentIndex];
    _items[currentIndex] = current.copyWith(
      cookedCount: current.cookedCount + 1,
    );
    notifyListeners();
  }

  Future<void> clear() async {
    final clearedItems = _items;
    _items = [];
    notifyListeners();
    try {
      await _store.deleteAll();
    } catch (_) {
      final currentIds = _items.map((item) => item.recipe.id).toSet();
      _items.addAll(
        clearedItems.where((item) => !currentIds.contains(item.recipe.id)),
      );
      notifyListeners();
      rethrow;
    }
  }
}
