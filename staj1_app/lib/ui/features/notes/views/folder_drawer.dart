import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/folder.dart';

/// Soldan açılan menü: "Tüm notlar", klasörler ve "Yeni klasör".
class FolderDrawer extends StatelessWidget {
  const FolderDrawer({
    super.key,
    required this.folders,
    required this.selectedFolderId,
    required this.onSelect,
    required this.onCreateFolder,
  });

  final List<Folder> folders;
  final int? selectedFolderId;
  final ValueChanged<int?> onSelect;
  final VoidCallback onCreateFolder;

  @override
  Widget build(BuildContext context) {
    // NavigationDrawer seçimi sıra numarasıyla tutar:
    // 0 = Tüm notlar, 1.. = klasörler.
    final folderIndex = folders.indexWhere((f) => f.id == selectedFolderId);
    final selectedIndex = selectedFolderId == null ? 0 : folderIndex + 1;

    return NavigationDrawer(
      selectedIndex: selectedIndex,
      onDestinationSelected: (index) {
        Navigator.of(context).pop(); // menüyü kapat
        onSelect(index == 0 ? null : folders[index - 1].id);
      },
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 16, 16, 12),
          child: Text('Notlarım', style: Theme.of(context).textTheme.titleLarge),
        ),
        const NavigationDrawerDestination(
          icon: Icon(Icons.notes_outlined),
          selectedIcon: Icon(Icons.notes),
          label: Text('Tüm notlar'),
        ),
        if (folders.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 16, 16, 8),
            child: Text('Klasörler', style: Theme.of(context).textTheme.titleSmall),
          ),
        for (final folder in folders)
          NavigationDrawerDestination(
            icon: const Icon(Icons.folder_outlined),
            selectedIcon: const Icon(Icons.folder),
            label: Text(folder.name, maxLines: 1, overflow: TextOverflow.ellipsis),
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
      ],
    );
  }
}
