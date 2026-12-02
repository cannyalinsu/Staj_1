import 'package:material_ui/material_ui.dart';

/// AR olmadan dikdörtgen oda: en × boy (m). İptalde null.
Future<({double width, double length})?> showRectDialog(BuildContext context) =>
    showDialog(context: context, builder: (_) => const _RectDialog());

class _RectDialog extends StatefulWidget {
  const _RectDialog();

  @override
  State<_RectDialog> createState() => _RectDialogState();
}

class _RectDialogState extends State<_RectDialog> {
  final _w = TextEditingController();
  final _l = TextEditingController();
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _w.dispose();
    _l.dispose();
    super.dispose();
  }

  double? _parse(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

  String? _validate(String? v) {
    final d = _parse(v ?? '');
    return d == null || d <= 0.3 || d > 50 ? '0,3 – 50 m arası' : null;
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, (width: _parse(_w.text)!, length: _parse(_l.text)!));
  }

  @override
  Widget build(BuildContext context) {
    const kb = TextInputType.numberWithOptions(decimal: true);
    return AlertDialog(
      title: const Text('Ölçüleri gir'),
      content: Form(
        key: _form,
        child: Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _w,
                autofocus: true,
                keyboardType: kb,
                decoration: const InputDecoration(
                  labelText: 'En',
                  suffixText: 'm',
                ),
                validator: _validate,
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Text('×'),
            ),
            Expanded(
              child: TextFormField(
                controller: _l,
                keyboardType: kb,
                decoration: const InputDecoration(
                  labelText: 'Boy',
                  suffixText: 'm',
                ),
                validator: _validate,
                onFieldSubmitted: (_) => _submit(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Kaydet')),
      ],
    );
  }
}
