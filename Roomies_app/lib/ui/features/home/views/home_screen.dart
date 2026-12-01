import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../data/services/notification_service.dart';
import '../../../../domain/invite_code.dart';
import '../../../../domain/models/home.dart';
import '../../../../domain/models/list_item.dart';
import '../../../core/themes/app_theme.dart';
import '../../../core/widgets/door.dart';
import '../../session/view_models/session_view_model.dart';
import '../view_models/chores_view_model.dart';
import '../view_models/expenses_view_model.dart';
import '../view_models/home_alerts.dart';
import '../view_models/lists_view_model.dart';
import '../view_models/sync_view_model.dart';
import '../view_models/write_tracker.dart';
import 'chores_section.dart';
import 'expenses_section.dart';
import 'list_paper.dart';
import 'sync_strip.dart';

/// Evin kapısı: ev arkadaşları, ortak listeler, ev işleri ve masraflar.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.session,
    required this.home,
    required this.createLists,
    required this.createChores,
    required this.createExpenses,
    required this.createAlerts,
    required this.createSync,
  });

  final SessionViewModel session;
  final Home home;
  final ListsViewModel Function() createLists;
  final ChoresViewModel Function() createChores;
  final ExpensesViewModel Function() createExpenses;
  final HomeAlerts Function() createAlerts;
  final SyncViewModel Function(List<PendingSource> sources) createSync;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final _lists = widget.createLists();
  late final _chores = widget.createChores();
  late final _expenses = widget.createExpenses();
  late final _alerts = widget.createAlerts();
  late final _sync = widget.createSync([_lists, _chores, _expenses]);
  late final StreamSubscription<AlertTab> _tapSub;
  late int _tab = (_alerts.takeLaunchTab() ?? AlertTab.lists).index;

  SessionViewModel get session => widget.session;
  Home get home => widget.home;

  @override
  void initState() {
    super.initState();
    _tapSub = _alerts.taps.listen((tab) => setState(() => _tab = tab.index));
    _lists.onRemoteItems = (items) {
      if (!_isShowing(AlertTab.lists)) _alerts.itemsAdded(items, home);
    };
    _chores.onTurnToMe = (chore) {
      if (!_isShowing(AlertTab.chores)) {
        _alerts.turnToMe(chore, _chores.daysLeft(chore));
      }
    };
    _expenses.onRemoteExpense = (expense) {
      if (!_isShowing(AlertTab.expenses)) {
        _alerts.expenseAdded(expense, session.user?.id ?? '', home);
      }
    };
    _chores.addListener(_syncAlerts);
    _syncAlerts();
  }

  @override
  void didUpdateWidget(HomeScreen old) {
    super.didUpdateWidget(old);
    _syncAlerts();
  }

  void _syncAlerts() {
    _alerts.syncReminders(_chores, home);
    if (home.members.length > 1 || _chores.chores.isNotEmpty) {
      _alerts.askPermission();
    }
  }

  /// Kullanıcı o sekmeye bakıyorsa bildirime gerek yok.
  bool _isShowing(AlertTab tab) {
    final state = WidgetsBinding.instance.lifecycleState;
    return _tab == tab.index &&
        (state == null || state == AppLifecycleState.resumed);
  }

  @override
  void dispose() {
    _tapSub.cancel();
    _sync.dispose();
    _lists.dispose();
    _chores.dispose();
    _expenses.dispose();
    super.dispose();
  }

  void _invite() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: _InvitePaper(home: home),
    ),
  );

  Future<void> _leave(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final last = home.members.length == 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Evden ayrıl'),
        content: Text(
          last
              ? 'Evdeki son kişisin. Ayrılırsan ev kalıcı olarak silinir.'
              : _expenses.myBalance != 0
              ? 'Masraf hesabın kapanmadı; borçlar sen yokken de kalır. '
                    'Geri dönmek için davet kodu gerekir.'
              : 'Geri dönmek için davet kodu gerekir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ayrıl'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (!await session.leaveHome()) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Ayrılamadın. İnternetini kontrol edip tekrar dene.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    final alone = home.members.length == 1;
    final userId = session.user?.id ?? '';
    Widget error(String? text) => text == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              text,
              style: TextStyle(
                color: p.onDoor,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          );
    return Door(
      bottom: ListenableBuilder(
        listenable: _chores,
        builder: (context, _) {
          final waiting = _chores.waitingForMe(home);
          return NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.checklist),
                label: 'Listeler',
              ),
              NavigationDestination(
                icon: Badge.count(
                  count: waiting,
                  isLabelVisible: waiting > 0,
                  child: const Icon(Icons.cleaning_services),
                ),
                label: 'Ev işleri',
              ),
              const NavigationDestination(
                icon: Icon(Icons.payments),
                label: 'Masraflar',
              ),
            ],
          );
        },
      ),
      trailing: PopupMenuButton<VoidCallback>(
        tooltip: 'Menü',
        icon: Icon(Icons.more_vert, color: p.onDoor),
        onSelected: (action) => action(),
        itemBuilder: (_) => [
          PopupMenuItem(
            value: () => _leave(context),
            child: const Text('Evden ayrıl'),
          ),
          PopupMenuItem(value: session.signOut, child: const Text('Çıkış yap')),
        ],
      ),
      children: [
        SyncStrip(viewModel: _sync),
        MagnetLetters(home.name, size: 44),
        const SizedBox(height: 24),
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final m in home.members)
              _MemberMagnet(member: m, isMe: m.id == session.user?.id),
            if (!alone) _InviteMagnet(onTap: _invite),
          ],
        ),
        const SizedBox(height: 28),
        if (_tab == AlertTab.expenses.index)
          ListenableBuilder(
            listenable: Listenable.merge([_expenses, _sync]),
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                error(_expenses.error),
                ExpensesSection(
                  viewModel: _expenses,
                  home: home,
                  userId: userId,
                  sync: _sync,
                ),
              ],
            ),
          )
        else if (_tab == AlertTab.chores.index)
          ListenableBuilder(
            listenable: Listenable.merge([_chores, _sync]),
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                error(_chores.error),
                ChoresSection(
                  viewModel: _chores,
                  home: home,
                  userId: userId,
                  sync: _sync,
                ),
              ],
            ),
          )
        else
          ListenableBuilder(
            listenable: Listenable.merge([_lists, _sync]),
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                error(_lists.error),
                for (final list in ListKind.values) ...[
                  ListPaper(
                    viewModel: _lists,
                    list: list,
                    home: home,
                    userId: userId,
                    sync: _sync,
                  ),
                  const SizedBox(height: 24),
                ],
              ],
            ),
          ),
        // Tek başınayken davet hep görünür; sonra "Çağır" mıknatısında.
        if (alone && _tab == 0) _InvitePaper(home: home),
      ],
    );
  }
}

class _MemberMagnet extends StatelessWidget {
  const _MemberMagnet({required this.member, required this.isMe});

  final Member member;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    final first = member.name.split(' ').first;
    return SizedBox(
      width: 80,
      child: Column(
        children: [
          ExcludeSemantics(
            child: Magnet(
              color: p.magnets[member.color],
              label: first.isEmpty ? '?' : first.characters.first,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isMe ? 'Sen' : first,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.onDoor,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _InviteMagnet extends StatelessWidget {
  const _InviteMagnet({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    return SizedBox(
      width: 80,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: p.onDoor, width: 2),
              ),
              child: Icon(Icons.add, color: p.onDoor),
            ),
            const SizedBox(height: 6),
            Text(
              'Çağır',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.onDoor,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InvitePaper extends StatelessWidget {
  const _InvitePaper({required this.home});

  final Home home;

  @override
  Widget build(BuildContext context) {
    final p = DoorPalette.of(context);
    final code = home.inviteCode;
    return PinnedPaper(
      magnet: 2,
      angle: -0.015,
      child: Column(
        children: [
          const Text(
            'Ev arkadaşını çağır',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
          QrImageView(
            data: InviteCode.toQr(code),
            size: 168,
            padding: EdgeInsets.zero,
            semanticsLabel: 'Davet QR kodu',
            eyeStyle: QrEyeStyle(eyeShape: QrEyeShape.square, color: p.ink),
            dataModuleStyle: QrDataModuleStyle(
              dataModuleShape: QrDataModuleShape.square,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              await Clipboard.setData(ClipboardData(text: code));
              messenger.showSnackBar(
                const SnackBar(content: Text('Kod kopyalandı')),
              );
            },
            style: TextButton.styleFrom(foregroundColor: p.ink),
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.copy, size: 20, semanticLabel: 'Kopyala'),
            label: Text(
              code,
              style: const TextStyle(
                fontFamily: AppTheme.display,
                fontSize: 30,
                letterSpacing: 4,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 8),
          MagnetButton(
            label: 'Daveti paylaş',
            icon: Icons.share,
            color: 2,
            onPressed: () => SharePlus.instance.share(
              ShareParams(
                text:
                    'Roomies\'te "${home.name}" evine katıl. Davet kodu: $code',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
