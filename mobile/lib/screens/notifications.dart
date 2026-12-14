// Notifications: all or unread, mark one or all as read.
import 'package:flutter/material.dart';

import '../api/client.dart';
import '../core/format.dart';
import '../core/scope.dart';
import '../ui/theme.dart';
import '../ui/tid.dart';
import '../ui/widgets.dart';
import 'nav.dart';

const _kindIcon = {
  'transaction': Icons.receipt_long_outlined,
  'security': Icons.verified_user_outlined,
  'card': Icons.credit_card_rounded,
  'bill': Icons.bolt_rounded,
  'support': Icons.support_agent_rounded,
  'info': Icons.info_outline_rounded,
};

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  String _tab = 'all';
  List<Json>? _items;
  int _unread = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await context.api.get<Json>('/notifications');
      if (!mounted) return;
      setState(() {
        _items = r.l('notifications');
        _unread = r.i('unread');
      });
    } catch (e) {
      if (mounted) setState(() => _error = splitError(e).message);
    }
  }

  Future<void> _markRead(Json n) async {
    if (n['read'] == true) return;
    setState(() {
      n['read'] = true;
      _unread = (_unread - 1).clamp(0, 1 << 30);
    });
    final session = context.session;
    try {
      await context.api.post<dynamic>('/notifications/${n.s('id')}/read');
    } catch (_) {/* best effort */}
    session.refresh();
  }

  Future<void> _markAll() async {
    final session = context.session;
    try {
      await context.api.post<dynamic>('/notifications/read-all');
    } catch (_) {/* reload shows the truth */}
    await _load();
    session.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final all = _items ?? const <Json>[];
    final items = all.where((n) => _tab == 'all' || n['read'] != true).toList();
    return BsScaffold(
      title: 'Notifications',
      testId: 'notifications-screen',
      body: ScreenBody(
        onRefresh: _load,
        band: Band(
          title: 'Notifications',
          actions: [Btn('Mark all as read', small: true, kind: BtnKind.secondary, testId: 'notifications-read-all', onPressed: _unread > 0 ? _markAll : null)],
        ),
        children: [
          PillTabs(
            testId: 'notifications-tabs',
            active: _tab,
            onChange: (t) => setState(() => _tab = t),
            tabs: [TabSpec('all', 'All', count: _items?.length), TabSpec('unread', 'Unread', count: _items == null ? null : _unread)],
          ),
          if (_error != null) LoadError(_error!, onRetry: _load, testId: 'notifications-error'),
          Tid.box(
            'notifications-list',
            child: Panel(
              padding: EdgeInsets.zero,
              child: _items == null
                  ? const Loading()
                  : items.isEmpty
                      ? EmptyState(
                          icon: Icons.notifications_none_rounded,
                          title: _tab == 'unread' ? 'You’re all caught up' : 'No notifications',
                          message: _tab == 'unread' ? 'You have no unread notifications.' : 'We’ll let you know about transactions, bills and security here.',
                          testId: 'notifications-empty',
                        )
                      : Column(children: [
                          for (final n in items)
                            Tid.box(
                              'notification-${n.s('id')}',
                              child: Container(
                                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                                decoration: BoxDecoration(
                                  color: n['read'] == true ? null : p.sun.withValues(alpha: p.dark ? 0.08 : 0.16),
                                  border: Border(bottom: BorderSide(color: p.border)),
                                ),
                                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(color: p.surface2, shape: BoxShape.circle, border: Border.all(color: p.border)),
                                    child: Icon(_kindIcon[n.s('kind')] ?? Icons.info_outline_rounded, size: 18, color: p.ink),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        Expanded(child: Text(n.s('title'), style: ts(15, FontWeight.w800, p.text))),
                                        Text(relDay(n.i('createdAt')), style: ts(12, FontWeight.w500, p.text2)),
                                      ]),
                                      const SizedBox(height: 2),
                                      Text(n.s('body'), style: ts(14, FontWeight.w500, p.text2, height: 1.4)),
                                      if (n['read'] != true) LinkBtn('Mark as read', small: true, testId: 'notification-${n.s('id')}-read', onTap: () => _markRead(n)),
                                    ]),
                                  ),
                                ]),
                              ),
                            ),
                        ]),
            ),
          ),
        ],
      ),
    );
  }
}

void openNotifications(BuildContext context) => push(context, const NotificationsScreen(), '/notifications');
