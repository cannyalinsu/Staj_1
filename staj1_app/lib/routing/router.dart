import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../data/services/image_storage_service.dart';
import '../domain/models/drawing.dart';
import '../domain/models/note_pdf.dart';
import '../ui/core/view_models/paper_preference.dart';
import '../ui/features/drawing/view_models/drawing_view_model.dart';
import '../ui/features/drawing/views/drawing_screen.dart';
import '../ui/features/image_viewer/views/image_viewer_screen.dart';
import '../ui/features/pdf_viewer/view_models/pdf_viewer_view_model.dart';
import '../ui/features/pdf_viewer/views/pdf_viewer_screen.dart';
import '../ui/features/note_editor/view_models/note_editor_view_model.dart';
import '../ui/features/note_editor/views/note_editor_screen.dart';
import '../ui/features/notes/view_models/notes_view_model.dart';
import '../ui/features/notes/views/notes_screen.dart';
import 'routes.dart';

/// Hangi adreste hangi ekranın açılacağını tanımlar.
/// ViewModel'ler burada oluşturulup repository'ler içine verilir.
GoRouter createRouter() => GoRouter(
      initialLocation: Routes.home,
      routes: [
        GoRoute(
          path: Routes.home,
          builder: (context, state) => NotesScreen(
            createViewModel: () => NotesViewModel(
              noteRepository: context.read(),
              folderRepository: context.read(),
            ),
          ),
          routes: [
            // '/note/new', '/note/:id'den önce olmalı; yoksa "new" bir id sanılır.
            GoRoute(
              path: Routes.newNotePath.substring(1),
              builder: (context, state) => NoteEditorScreen(
                createViewModel: () => NoteEditorViewModel(
                  noteRepository: context.read(),
                  folderRepository: context.read(),
                  imageStorage: context.read(),
                  imagePicker: context.read(),
                  pdfStorage: context.read(),
                  pdfPicker: context.read(),
                  initialFolderId:
                      int.tryParse(state.uri.queryParameters['folder'] ?? ''),
                  initialTag: state.uri.queryParameters['tag'],
                ),
              ),
            ),
            GoRoute(
              path: Routes.notePath.substring(1),
              builder: (context, state) => NoteEditorScreen(
                createViewModel: () => NoteEditorViewModel(
                  noteRepository: context.read(),
                  folderRepository: context.read(),
                  imageStorage: context.read(),
                  imagePicker: context.read(),
                  pdfStorage: context.read(),
                  pdfPicker: context.read(),
                  noteId: int.tryParse(state.pathParameters['id']!),
                ),
              ),
            ),
          ],
        ),
        GoRoute(
          path: Routes.imageViewer,
          builder: (context, state) =>
              ImageViewerScreen(args: state.extra! as ImageViewerArgs),
        ),
        GoRoute(
          path: Routes.pdfViewer,
          builder: (context, state) {
            final pdf = state.extra! as NotePdf;
            return PdfViewerScreen(
              createViewModel: () => PdfViewerViewModel(
                renderer: context.read(),
                initial: pdf,
                path: context.read<PdfStorageService>().file(pdf.file).path,
              ),
            );
          },
        ),
        // Çizim ekranı: açılırken mevcut çizimi alır (extra), kapanırken
        // yeni çizimi geri döndürür.
        GoRoute(
          path: Routes.drawing,
          builder: (context, state) => DrawingScreen(
            createViewModel: () {
              final paper = context.read<PaperPreference>();
              return DrawingViewModel(
                initial: state.extra as Drawing?,
                defaultPaper: paper.value,
                onPaperChanged: paper.set,
              );
            },
          ),
        ),
      ],
    );
