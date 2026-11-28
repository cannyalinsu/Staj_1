import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../data/catalog/popular_services.dart';
import '../../../../l10n/app_strings.dart';
import '../../../../utils/money.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/view_models/pro_status.dart';
import '../../../core/widgets/brutal.dart';
import '../../../core/widgets/deadline_card.dart';
import '../../../core/widgets/monogram.dart';
import '../view_models/cancel_assistant_view_model.dart';

/// İptal asistanı: adımlar, iptal sayfası, Google Play, dilekçe ve
/// "İptal ettim".
class CancelAssistantScreen extends StatefulWidget {
  const CancelAssistantScreen({super.key, required this.createViewModel});

  final CancelAssistantViewModel Function() createViewModel;

  @override
  State<CancelAssistantScreen> createState() => _CancelAssistantScreenState();
}

class _CancelAssistantScreenState extends State<CancelAssistantScreen> {
  late final CancelAssistantViewModel _vm = widget.createViewModel();

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  Future<void> _open(Future<bool> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = AppStrings.of(context).linkOpenFailed;
    if (!await action()) {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
  }

  Future<void> _markCancelled() async {
    await _vm.markCancelled();
    if (mounted) context.pop();
  }

  Future<void> _letter() async {
    if (!requirePro(context)) return;
    final s = AppStrings.of(context);
    final path = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _LetterForm(vm: _vm, strings: s),
    );
    if (path == null || !mounted) return;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(path)],
        subject: s.letterSubject(_vm.subscription!.name),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final sub = _vm.subscription;
        return Scaffold(
          appBar: AppBar(title: Text(s.cancelAssistant)),
          body: _vm.loading || sub == null
              ? const SizedBox.shrink()
              : _body(context, s),
          bottomNavigationBar: sub == null || !sub.isActive
              ? null
              : _bottom(context, s),
        );
      },
    );
  }

  Widget _bottom(BuildContext context, AppStrings s) {
    final p = SubPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: p.ground,
        border: Border(
          top: BorderSide(color: p.edge, width: Brutal.border),
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 24, 16),
          child: BrutalButton(
            label: s.markCancelled,
            icon: Icons.close_sharp,
            color: p.warn,
            onPressed: _vm.busy ? null : _markCancelled,
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, AppStrings s) {
    final p = SubPalette.of(context);
    final text = Theme.of(context).textTheme;
    final sub = _vm.subscription!;
    final deadline = _vm.deadline;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 24, 28),
      children: [
        Row(
          children: [
            Monogram(
              name: sub.name,
              colorIndex: sub.colorIndex,
              category: sub.category,
              size: 56,
              faded: !sub.isActive,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(sub.name, style: text.headlineSmall),
                  Text(
                    '${formatMoney(sub.amountMinor, sub.currency, s.localeName)}'
                    ' · ${s.cycleLabel(sub.cycleUnit, sub.cycleCount)}',
                    style: AppTheme.monoStyle(context, size: 13),
                  ),
                ],
              ),
            ),
            if (!sub.isActive) Stamp(s.stampCancelled, size: 14),
          ],
        ),
        if (deadline != null) ...[
          const SizedBox(height: 20),
          DeadlineCard(subscription: sub, deadline: deadline, today: _vm.today),
        ],
        const SizedBox(height: 24),
        ReceiptPaper(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MonoLabel(s.stepsTitle),
              const DashedLine(),
              for (final (i, step) in s.cancelSteps.indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 34,
                        child: Text(
                          (i + 1).toString().padLeft(2, '0'),
                          style: AppTheme.monoStyle(context, size: 13),
                        ),
                      ),
                      Expanded(child: Text(step, style: text.bodyMedium)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        if (_vm.hasCancelUrl) ...[
          BrutalButton(
            label: s.openCancelPage,
            icon: Icons.open_in_new_sharp,
            onPressed: () => _open(_vm.openCancelPage),
          ),
          const SizedBox(height: 16),
        ],
        BrutalButton(
          label: s.openPlay,
          icon: Icons.shop_sharp,
          color: p.paper,
          onPressed: () => _open(_vm.openPlay),
        ),
        const SizedBox(height: 8),
        Text(s.playHint, style: text.bodySmall?.copyWith(color: p.inkMuted)),
        const SizedBox(height: 24),
        BrutalBox(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MonoLabel(s.letterTitle),
              const SizedBox(height: 8),
              Text(s.letterHint, style: text.bodyMedium),
              const SizedBox(height: 14),
              BrutalButton(
                label: s.createLetter,
                icon: Icons.description_outlined,
                color: p.paper,
                height: 48,
                onPressed: _letter,
              ),
              const SizedBox(height: 8),
              Text(
                s.notLegalAdvice,
                style: text.bodySmall?.copyWith(color: p.inkMuted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          s.upper(s.linkCheckedOn(catalogCheckedOn)),
          style: AppTheme.monoStyle(
            context,
            size: 10,
            fontWeight: FontWeight.w400,
            color: p.inkMuted,
          ),
        ),
      ],
    );
  }
}

/// Dilekçe bilgileri; PDF'i oluşturup yolunu geri verir.
class _LetterForm extends StatefulWidget {
  const _LetterForm({required this.vm, required this.strings});

  final CancelAssistantViewModel vm;
  final AppStrings strings;

  @override
  State<_LetterForm> createState() => _LetterFormState();
}

class _LetterFormState extends State<_LetterForm> {
  final _name = TextEditingController();
  final _customer = TextEditingController();
  final _address = TextEditingController();
  bool _nameMissing = false;

  @override
  void dispose() {
    _name.dispose();
    _customer.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _nameMissing = true);
      return;
    }
    final path = await widget.vm.createLetter(
      fullName: _name.text,
      customerNo: _customer.text,
      address: _address.text,
      strings: widget.strings,
    );
    if (mounted) Navigator.pop(context, path);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MonoLabel(s.letterTitle),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: s.letterFullName,
              errorText: _nameMissing ? s.nameRequired : null,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _customer,
            decoration: InputDecoration(labelText: s.letterCustomerNo),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _address,
            minLines: 1,
            maxLines: 3,
            decoration: InputDecoration(labelText: s.letterAddress),
          ),
          const SizedBox(height: 20),
          ListenableBuilder(
            listenable: widget.vm,
            builder: (context, _) => BrutalButton(
              label: s.letterCreate,
              icon: Icons.ios_share_sharp,
              onPressed: widget.vm.busy ? null : _create,
            ),
          ),
        ],
      ),
    );
  }
}
