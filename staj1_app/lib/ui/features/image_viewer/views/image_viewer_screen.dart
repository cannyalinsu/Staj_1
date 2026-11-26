import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/note_image.dart';

/// Görüntüleyiciye açılırken verilen bilgiler.
class ImageViewerArgs {
  const ImageViewerArgs({required this.images, this.initialIndex = 0});

  final List<String> images;
  final int initialIndex;
}

/// Fotoğrafları tam ekran gösterir: kaydırarak geçiş, iki parmakla yakınlaştırma.
class ImageViewerScreen extends StatefulWidget {
  const ImageViewerScreen({super.key, required this.args});

  final ImageViewerArgs args;

  @override
  State<ImageViewerScreen> createState() => _ImageViewerScreenState();
}

class _ImageViewerScreenState extends State<ImageViewerScreen> {
  late final _controller = PageController(
    initialPage: widget.args.initialIndex,
  );
  late int _index = widget.args.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final images = widget.args.images;
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.black54,
        foregroundColor: Colors.white,
        title: images.length > 1
            ? Text('${_index + 1} / ${images.length}')
            : null,
      ),
      body: PageView.builder(
        controller: _controller,
        itemCount: images.length,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (context, i) => InteractiveViewer(
          maxScale: 5,
          child: Center(
            child: NoteImage(name: images[i], fit: BoxFit.contain),
          ),
        ),
      ),
    );
  }
}
