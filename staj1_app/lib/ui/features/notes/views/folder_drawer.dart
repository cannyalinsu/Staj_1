import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/folder.dart';

/// Soldan açılan menü: "Tüm notlar", klasörler, etiketler ve "Yeni klasör".
class FolderDrawer extends StatelessWidget {
  const FolderDrawer({
    super.key,
    required this.folders,
    required this.tags,
    required this.selectedFolderId,
    required this.selectedTag,
    required this.onSelectFolder,
    required this.onSelectTag,
    required this.onCreateFolder,
    required this.onOpenTrash,
  });

  final List<Folder> folders;
  final List<String> tags;
  final int? selectedFolderId;
  final String? selectedTag;
  final ValueChanged<int?> onSelectFolder;
  final ValueChanged<String> onSelectTag;
  final VoidCallback onCreateFolder;
  final VoidCallback onOpenTrash;

  @override
  Widget build(BuildContext context) {
    // NavigationDrawer seçimi sıra numarasıyla tutar:
    // 0 = Tüm notlar, 1..F = klasörler, F+1.. = etiketler.
    final tagStart = 1 + folders.length;
    final int selectedIndex;
    if (selectedTag != null) {
      selectedIndex = tagStart + tags.indexOf(selectedTag!);
    } else if (selectedFolderId != null) {
      selectedIndex = 1 + folders.indexWhere((f) => f.id == selectedFolderId);
    } else {
      selectedIndex = 0;
    }

    final sectionStyle = Theme.of(context).textTheme.titleSmall;

    return NavigationDrawer(
      selectedIndex: selectedIndex,
      onDestinationSelected: (index) {
        Navigator.of(context).pop(); // menüyü kapat
        if (index == 0) {
          onSelectFolder(null);
        } else if (index < tagStart) {
          onSelectFolder(folders[index - 1].id);
        } else {
          onSelectTag(tags[index - tagStart]);
        }
      },
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 16, 16, 12),
          child: Text(
            'Notlarım',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        const NavigationDrawerDestination(
          icon: Icon(Icons.notes_outlined),
          selectedIcon: Icon(Icons.notes),
          label: Text('Tüm notlar'),
        ),
        if (folders.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 16, 16, 8),
            child: Text('Klasörler', style: sectionStyle),
          ),
        for (final folder in folders)
          NavigationDrawerDestination(
            icon: const Icon(Icons.folder_outlined),
            selectedIcon: const Icon(Icons.folder),
            label: Text(
              folder.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        if (tags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 16, 16, 8),
            child: Text('Etiketler', style: sectionStyle),
          ),
        for (final tag in tags)
          NavigationDrawerDestination(
            icon: const Icon(Icons.sell_outlined),
            selectedIcon: const Icon(Icons.sell),
            label: Text('#$tag', maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 28, vertical: 8),
          child: Divider(),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: ListTile(
            leading: const Icon(Icons.create_new_folder_outlined),
            title: const Text('Yeni klasör'),
            shape: const StadiumBorder(),
            onTap: () {
              Navigator.of(context).pop();
              onCreateFolder();
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: ListTile(
            leading: const Icon(Icons.delete_outline),
            title: const Text('Çöp kutusu'),
            shape: const StadiumBorder(),
            onTap: () {
              Navigator.of(context).pop();
              onOpenTrash();
            },
          ),
        ),
      ],
    );
  }
}
