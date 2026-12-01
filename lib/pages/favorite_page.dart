import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:resepku/models/favorite.dart';
import 'package:resepku/pages/detail_page.dart';
import 'package:resepku/providers/favorite_provider.dart';
import 'package:resepku/providers/settings_provider.dart';
import 'package:resepku/widgets/recipe_image.dart';

class FavoritePage extends StatelessWidget {
  const FavoritePage({super.key});

  Future<void> _editNote(BuildContext context, Favorite item) async {
    final note = await showDialog<String>(
      context: context,
      builder: (context) => _NoteDialog(initial: item.note),
    );
    if (note == null || !context.mounted) return;

    try {
      await context.read<FavoriteProvider>().updateNote(
        item.recipe.id,
        note.trim(),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Catatan gagal disimpan.')));
    }
  }

  Future<void> _markCooked(BuildContext context, int id) async {
    try {
      await context.read<FavoriteProvider>().incrementCooked(id);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Jumlah dimasak gagal disimpan.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();

    return Consumer<FavoriteProvider>(
      builder: (context, favorite, child) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Favorit Saya'),
            actions: [
              PopupMenuButton<FavoriteSort>(
                tooltip: 'Urutan favorit',
                initialValue: settings.favoriteSort,
                icon: const Icon(Icons.sort),
                onSelected: settings.setFavoriteSort,
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: FavoriteSort.newest,
                    child: Text('Terbaru disimpan'),
                  ),
                  PopupMenuItem(
                    value: FavoriteSort.name,
                    child: Text('Nama A–Z'),
                  ),
                ],
              ),
            ],
          ),
          body: favorite.count == 0
              ? const Center(
                  child: Text(
                    'Belum ada resep favorit.\n'
                    'Tekan ikon hati di daftar resep.',
                    textAlign: TextAlign.center,
                  ),
                )
              : _buildList(context, favorite, settings.favoriteSort),
        );
      },
    );
  }

  Widget _buildList(
    BuildContext context,
    FavoriteProvider favorite,
    FavoriteSort sort,
  ) {
    final items = [...favorite.items];
    if (sort == FavoriteSort.name) {
      items.sort(
        (a, b) =>
            a.recipe.name.toLowerCase().compareTo(b.recipe.name.toLowerCase()),
      );
    }

    return ListView.separated(
      itemCount: items.length,
      separatorBuilder: (context, index) => const Divider(height: 1),
      itemBuilder: (context, index) {
        // Perubahan Modul 9: items kini berisi Favorite
        final item = items[index];
        final recipe = item.recipe;

        return Dismissible(
          // key unik dan stabil: id resep, bukan index
          key: ValueKey(recipe.id),
          direction: DismissDirection.endToStart,
          background: Container(
            color: Colors.red,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 16),
            child: const Icon(Icons.delete, color: Colors.white),
          ),
          onDismissed: (_) {
            favorite.toggle(recipe);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('${recipe.name} dihapus dari favorit')),
            );
          },
          child: ListTile(
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 56,
                height: 56,
                child: RecipeImage(url: recipe.image, cacheWidth: 168),
              ),
            ),
            title: Text(recipe.name),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  item.note.isEmpty ? 'Belum ada catatan' : item.note,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                Text('Dimasak ${item.cookedCount} kali'),
                TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: () => _markCooked(context, recipe.id),
                  child: const Text('Sudah dimasak'),
                ),
              ],
            ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => DetailPage(recipe: recipe),
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Catatan',
                  icon: const Icon(Icons.edit_note),
                  onPressed: () => _editNote(context, item),
                ),
                IconButton(
                  tooltip: 'Hapus dari favorit',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => favorite.toggle(recipe),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Dialog memiliki dan membuang controller teksnya sendiri.
class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.initial});

  final String initial;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Catatan pribadi'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLines: 3,
        decoration: const InputDecoration(hintText: 'Contoh: kurangi garam'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
