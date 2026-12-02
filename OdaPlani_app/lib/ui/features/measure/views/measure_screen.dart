import 'package:flutter/rendering.dart' show PlatformViewHitTestBehavior;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/services/ar_measure_service.dart';
import '../../../../domain/geometry.dart';
import '../../../core/format.dart';
import '../../../core/themes/app_theme.dart';
import '../view_models/measure_view_model.dart';
import 'measure_overlay.dart';

class MeasureScreen extends ConsumerWidget {
  const MeasureScreen({super.key, required this.roomId});
  final int roomId;

  Future<void> _finish(BuildContext context, WidgetRef ref) async {
    await ref.read(measureViewModelProvider.notifier).save(roomId);
    // Taranan oda doğrudan 3B görünümde açılır.
    if (context.mounted) context.pushReplacement('/room/$roomId/furniture');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(measureViewModelProvider);
    final vm = ref.read(measureViewModelProvider.notifier);
    final p = OdaPalette.of(context);

    final Widget body;
    if (s.camera == CameraAccess.denied) {
      body = _Message(
        'Ölçüm için kamera izni gerekli.',
        action: ('Ayarları aç', vm.openSettings),
      );
    } else if (s.error != null) {
      body = _Message(_errorText(s.error!));
    } else if (s.camera == CameraAccess.unknown) {
      body = const SizedBox();
    } else {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      body = Stack(
        fit: StackFit.expand,
        children: [
          _ArView(onCreated: () => vm.attach(dpr)),
          IgnorePointer(
            child: MeasureOverlay(
              frame: s.frame,
              nearStart: s.nearStart,
              objects: s.objects,
            ),
          ),
        ],
      );
    }

    final corners = s.corners;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: p.ink,
        body: Stack(
          fit: StackFit.expand,
          children: [
            body,
            SafeArea(
              child: Column(
                children: [
                  _TopBar(state: s),
                  const Spacer(),
                  if (s.camera == CameraAccess.granted && s.error == null)
                    _Controls(
                      canAdd: s.frame?.aim != null,
                      canUndo: corners.isNotEmpty,
                      canFinish: corners.length >= 3,
                      closing: s.nearStart,
                      onAdd: () async {
                        if (await vm.add() && context.mounted) {
                          _finish(context, ref);
                        }
                      },
                      onUndo: vm.undo,
                      onFinish: () => _finish(context, ref),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _errorText(String code) => switch (code) {
    'CameraNotAvailable' =>
      'Kamera başka bir uygulama tarafından kullanılıyor.',
    'UnavailableArcoreNotInstalledException' ||
    'UnavailableApkTooOldException' =>
      'Google Play Hizmetleri (AR) kurulu değil ya da eski.',
    'UnavailableDeviceNotCompatibleException' => 'Bu cihaz AR desteklemiyor.',
    _ => 'AR başlatılamadı ($code).',
  };
}

/// Hibrit kompozisyon: GLSurfaceView'ın Flutter katmanlarıyla doğru üst üste binmesi için.
class _ArView extends StatelessWidget {
  const _ArView({required this.onCreated});
  final VoidCallback onCreated;

  @override
  Widget build(BuildContext context) {
    return PlatformViewLink(
      viewType: ArMeasureService.viewType,
      surfaceFactory: (context, controller) => AndroidViewSurface(
        controller: controller as AndroidViewController,
        gestureRecognizers: const {},
        hitTestBehavior: PlatformViewHitTestBehavior.transparent,
      ),
      onCreatePlatformView: (params) =>
          PlatformViewsService.initExpensiveAndroidView(
              id: params.id,
              viewType: ArMeasureService.viewType,
              layoutDirection: TextDirection.ltr,
              creationParamsCodec: const StandardMessageCodec(),
              onFocus: () => params.onFocusChanged(true),
            )
            ..addOnPlatformViewCreatedListener(params.onPlatformViewCreated)
            ..addOnPlatformViewCreatedListener((_) => onCreated())
            ..create(),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.state});
  final MeasureState state;

  String get _hint {
    final f = state.frame;
    if (f == null) return 'AR başlatılıyor…';
    if (!f.tracking) {
      return switch (f.failureReason) {
        'INSUFFICIENT_LIGHT' => 'Ortam çok karanlık',
        'EXCESSIVE_MOTION' => 'Telefonu daha yavaş hareket ettir',
        'INSUFFICIENT_FEATURES' => 'Desenli bir yüzeye doğrult',
        _ => 'Telefonu yavaşça gezdir',
      };
    }
    if (!f.planeFound) return 'Zemini bulmak için telefonu yere doğru gezdir';
    if (f.aim == null) return 'Nişangâhı zemine getir';
    if (state.corners.isEmpty) {
      return 'İlk köşeye nişan al, + bas. Eşyalar gezinirken kendiliğinden bulunur.';
    }
    if (state.nearStart) return 'Odayı kapatmak için + bas';
    return 'Sonraki köşeye nişan al';
  }

  @override
  Widget build(BuildContext context) {
    final p = OdaPalette.of(context);
    final t = Theme.of(context).textTheme;
    final corners = state.corners;
    final area = corners.length >= 3 ? polygonArea(corners) : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconButton(
            onPressed: () => context.pop(),
            icon: const Icon(Icons.close),
            color: p.paper,
            tooltip: 'Kapat',
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              decoration: BoxDecoration(
                color: p.ink.withValues(alpha: 0.8),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_hint, style: t.bodyMedium?.copyWith(color: p.paper)),
                  if (corners.isNotEmpty)
                    Text(
                      '${corners.length} köşe'
                      '${area != null ? ' · ${squareMeters(area)}' : ''}',
                      style: t.labelMedium?.copyWith(
                        color: p.tape,
                        fontFeatures: AppTheme.figures,
                      ),
                    ),
                  if (state.foundCount > 0)
                    Text(
                      '${state.foundCount} eşya bulundu: '
                      '${state.objects.where((o) => o.confirmed).map((o) => o.kind.label).toSet().join(', ')}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.labelMedium?.copyWith(color: p.paper),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.canAdd,
    required this.canUndo,
    required this.canFinish,
    required this.closing,
    required this.onAdd,
    required this.onUndo,
    required this.onFinish,
  });

  final bool canAdd, canUndo, canFinish, closing;
  final VoidCallback onAdd, onUndo, onFinish;

  @override
  Widget build(BuildContext context) {
    final p = OdaPalette.of(context);
    Widget side(IconData icon, String label, VoidCallback? onTap) => SizedBox(
      width: 88,
      child: TextButton.icon(
        onPressed: onTap,
        icon: Icon(icon),
        label: Text(label),
        style: TextButton.styleFrom(
          foregroundColor: p.paper,
          disabledForegroundColor: p.paper.withValues(alpha: 0.35),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          side(Icons.undo, 'Geri', canUndo ? onUndo : null),
          SizedBox.square(
            dimension: 76,
            child: FilledButton(
              onPressed: canAdd ? onAdd : null,
              style: FilledButton.styleFrom(
                shape: const CircleBorder(),
                padding: EdgeInsets.zero,
                backgroundColor: p.tape,
                foregroundColor: p.onTape,
                disabledBackgroundColor: p.paper.withValues(alpha: 0.3),
              ),
              child: Icon(closing ? Icons.check : Icons.add, size: 36),
            ),
          ),
          side(Icons.done_all, 'Bitir', canFinish ? onFinish : null),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text, {this.action});
  final String text;
  final (String, VoidCallback)? action;

  @override
  Widget build(BuildContext context) {
    final p = OdaPalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(color: p.paper),
            ),
            if (action case (final label, final onTap)) ...[
              const SizedBox(height: 16),
              FilledButton(
                onPressed: onTap,
                style: FilledButton.styleFrom(
                  backgroundColor: p.tape,
                  foregroundColor: p.onTape,
                ),
                child: Text(label),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
