import 'package:material_ui/material_ui.dart';

/// Oda adı ve tavan yüksekliği sorar. İptalde null döner.
Future<({String name, double ceiling})?> showRoomDialog(
  BuildContext context, {
  String title = 'Yeni oda',
  String initialName = '',
  double initialCeiling = 2.7,
}) {
  return showDialog(
    context: context,
    builder: (_) => _RoomDialog(title, initialName, initialCeiling),
  );
}

class _RoomDialog extends StatefulWidget {
  const _RoomDialog(this.title, this.name, this.ceiling);
  final String title;
  final String name;
  final double ceiling;

  @override
  State<_RoomDialog> createState() => _RoomDialogState();
}

class _RoomDialogState extends State<_RoomDialog> {
  late final _name = TextEditingController(text: widget.name);
  late final _ceiling = TextEditingController(
    text: widget.ceiling.toStringAsFixed(2).replaceAll('.', ','),
  );
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _name.dispose();
    _ceiling.dispose();
    super.dispose();
  }

  double? _parse(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, (
      name: _name.text.trim(),
      ceiling: _parse(_ceiling.text)!,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _name,
              autofocus: true,
              maxLength: 80,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Oda adı',
                hintText: 'Örn. Salon',
              ),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Bir ad yaz' : null,
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _ceiling,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Tavan yüksekliği',
                suffixText: 'm',
              ),
              validator: (v) {
                final d = _parse(v ?? '');
                if (d == null || d < 1.5 || d > 10) return '1,5 – 10 m arası';
                return null;
              },
              onFieldSubmitted: (_) => _submit(),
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
