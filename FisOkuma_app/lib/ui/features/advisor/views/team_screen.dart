import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../data/repositories/ledger.dart';
import '../../../../data/services/api_store.dart' show OfficeTeam, StaffMember;
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/parts.dart';
import '../../start/views/invite_sheets.dart';

/// Büro ekibi (yalnız büro sahibi): çalışan davet kodu üretir, çalışanı bürodan çıkarır.
/// Firmaya atama firmanın kuyruğundan ([showCompanyStaff]).
class TeamScreen extends StatefulWidget {
  const TeamScreen({super.key});

  @override
  State<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends State<TeamScreen> {
  late Future<List<OfficeTeam>> _teams = context.read<Ledger>().teams();

  void _reload() {
    final next = context.read<Ledger>().teams();
    setState(() {
      _teams = next;
    });
  }

  Future<void> _invite(OfficeTeam office) async {
    await showInvite(context, office.id, InviteRole.staff);
    if (mounted) _reload();
  }

  Future<void> _remove(OfficeTeam office, StaffMember s) async {
    final ledger = context.read<Ledger>();
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Bürodan çıkarılsın mı?'),
        content: Text('${s.name} ${office.name} bürosundan çıkarılır; firma atamaları da kalkar.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Çıkar')),
        ],
      ),
    );
    if (ok != true) return;
    final err = await ledger.removeStaff(office.id, s.id);
    messenger.showSnackBar(SnackBar(content: Text(err ?? '${s.name} bürodan çıkarıldı.')));
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    return Scaffold(
      body: Column(
        children: [
          const TopBar(title: 'Büro ekibi', subtitle: 'Çalışan kodla katılır; firmaları ona firmanın kuyruğundan atarsın.'),
          Expanded(
            child: FutureBuilder<List<OfficeTeam>>(
              future: _teams,
              builder: (context, s) {
                if (s.hasError) {
                  return const EmptyNote(title: 'Ekip yüklenemedi', text: 'İnternet bağlantını kontrol edip tekrar dene.');
                }
                final teams = s.data;
                if (teams == null) {
                  return Center(child: CircularProgressIndicator(color: p.accent));
                }
                if (teams.isEmpty) {
                  return const EmptyNote(title: 'Büron yok', text: 'Ekibi yalnız müşavir bürosunun sahibi yönetir.');
                }
                return RefreshIndicator(
                  onRefresh: () async {
                    _reload();
                    await _teams;
                  },
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      for (final office in teams) ...[
                        Panel(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                office.name,
                                style: AppText.row.copyWith(color: p.ink, fontWeight: FontWeight.w700),
                              ),
                              Text(
                                office.activeInvites == 0
                                    ? '${office.staff.length} çalışan'
                                    : '${office.staff.length} çalışan · ${office.activeInvites} kullanılmamış kod',
                                style: AppText.reason.copyWith(color: p.muted),
                              ),
                              const SizedBox(height: 4),
                              for (final s in office.staff)
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(s.name, style: AppText.body.copyWith(color: p.ink)),
                                  subtitle: Text('${s.email} · ${s.companies} firma', style: AppText.reason.copyWith(color: p.muted)),
                                  trailing: IconButton(
                                    tooltip: 'Bürodan çıkar',
                                    onPressed: () => _remove(office, s),
                                    icon: Icon(Icons.person_remove_outlined, color: p.err),
                                  ),
                                ),
                              const SizedBox(height: 4),
                              OutlinedButton(
                                onPressed: () => _invite(office),
                                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: p.accent),
                                child: const Text('Çalışan davet kodu oluştur'),
                              ),
                              const SizedBox(height: 8),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Firmaya atanacak büro çalışanları (yalnız büro sahibi).
Future<void> showCompanyStaff(BuildContext context, String companyId) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _CompanyStaffSheet(companyId: companyId),
);

class _CompanyStaffSheet extends StatefulWidget {
  const _CompanyStaffSheet({required this.companyId});
  final String companyId;

  @override
  State<_CompanyStaffSheet> createState() => _CompanyStaffSheetState();
}

class _CompanyStaffSheetState extends State<_CompanyStaffSheet> {
  List<StaffMember>? _staff;
  String? _error;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final staff = await context.read<Ledger>().companyStaff(widget.companyId);
      if (mounted) setState(() => _staff = staff);
    } catch (_) {
      if (mounted) setState(() => _error = 'Çalışanlar yüklenemedi. İnternet bağlantını kontrol et.');
    }
  }

  Future<void> _set(StaffMember s, bool assigned) async {
    setState(() => _busy.add(s.id));
    final err = await context.read<Ledger>().setAssignment(widget.companyId, s.id, assigned: assigned);
    if (!mounted) return;
    setState(() {
      _busy.remove(s.id);
      _error = err;
      if (err == null) {
        _staff = [for (final x in _staff!) x.id == s.id ? StaffMember(id: x.id, name: x.name, email: x.email, assigned: assigned) : x];
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = MizanPalette.of(context);
    final staff = _staff;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 0, 28, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Çalışan ata',
              textAlign: TextAlign.center,
              style: AppText.title.copyWith(color: p.ink, fontSize: 19),
            ),
            const SizedBox(height: 8),
            Text(
              'Atanan çalışan bu firmanın belgelerini görür ve kontrol eder.',
              textAlign: TextAlign.center,
              style: AppText.body.copyWith(color: p.ink2),
            ),
            const SizedBox(height: 12),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: AppText.body.copyWith(color: p.err),
                ),
              ),
            if (staff == null && _error == null)
              Center(
                child: SizedBox.square(dimension: 28, child: CircularProgressIndicator(strokeWidth: 3, color: p.accent)),
              )
            else if (staff != null && staff.isEmpty)
              Text(
                'Büronda çalışan yok. Ayarlar › Büro ekibi\'nden davet kodu oluştur.',
                textAlign: TextAlign.center,
                style: AppText.body.copyWith(color: p.muted),
              )
            else if (staff != null)
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final s in staff)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: s.assigned,
                        onChanged: _busy.contains(s.id) ? null : (v) => _set(s, v),
                        title: Text(s.name, style: AppText.body.copyWith(color: p.ink)),
                        subtitle: Text(s.email, style: AppText.reason.copyWith(color: p.muted)),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
