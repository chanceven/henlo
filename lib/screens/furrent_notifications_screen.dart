import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:app_badge_plus/app_badge_plus.dart';
import 'furrent_booking_detail_screen.dart';
import '../ph_time.dart';

class _NotifTab {
  final String type;
  final String label;
  final String emptyText;
  final IconData icon;
  final Color background;
  final Color iconColor;

  const _NotifTab({
    required this.type,
    required this.label,
    required this.emptyText,
    required this.icon,
    required this.background,
    required this.iconColor,
  });
}

class FurrentNotificationsScreen extends StatefulWidget {
  const FurrentNotificationsScreen({super.key});

  @override
  State<FurrentNotificationsScreen> createState() =>
      _FurrentNotificationsScreenState();
}

class _FurrentNotificationsScreenState
    extends State<FurrentNotificationsScreen> {
  final supabase = Supabase.instance.client;

  static const _tabs = [
    _NotifTab(
      type: 'booking',
      label: 'Bookings',
      emptyText: 'No booking notifications',
      icon: Icons.calendar_month_rounded,
      background: Color(0xFFA08072),
      iconColor: Color(0xFF4A2F22),
    ),
    _NotifTab(
      type: 'reminder',
      label: 'Reminders',
      emptyText: 'No reminders',
      icon: Icons.notifications_rounded,
      background: Color(0xFFC9A87C),
      iconColor: Color(0xFF3A2A20),
    ),
  ];

  List<Map<String, dynamic>> notifications = [];
  bool isLoading = true;
  int _selectedTab = 0;
  bool _isOpening = false;
  Map<String, Map<String, dynamic>> _bookingsById = {};

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      if (!mounted) return;
      setState(() {
        notifications = [];
        isLoading = false;
      });
      return;
    }

    try {
      final data = await supabase
          .from('notifications')
          .select('*')
          .eq('user_id', user.id)
          .order('created_at', ascending: false);

      final list = List<Map<String, dynamic>>.from(data);

      final bookingIds = list
          .map((n) => n['booking_id']?.toString())
          .whereType<String>()
          .toSet()
          .toList();

      final bookingsById = <String, Map<String, dynamic>>{};
      if (bookingIds.isNotEmpty) {
        final bookings = await supabase
            .from('bookings')
            .select(
                'id, scheduled_start, service_name, pet_name, services(service_name), pets(name)')
            .inFilter('id', bookingIds);
        for (final b in bookings) {
          bookingsById[b['id'].toString()] = Map<String, dynamic>.from(b);
        }
      }

      if (!mounted) return;
      setState(() {
        notifications = list;
        _bookingsById = bookingsById;
        isLoading = false;
      });
    } catch (e) {
      debugPrint('Error loading notifications: $e');
      if (mounted) setState(() => isLoading = false);
    }
  }

  int _unreadCount(String type) {
    return notifications
        .where((n) => n['type'] == type && n['is_read'] != true)
        .length;
  }

  Future<void> _updateAppBadge() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;

    try {
      final chatData = await supabase
          .from('conversations')
          .select('unread_count_furrent')
          .eq('furrent_id', user.id)
          .eq('hidden_for_furrent', false)
          .not('last_message', 'is', null)
          .neq('last_message', '');

      final unreadChats = (chatData as List).fold<int>(0, (sum, row) {
        return sum + ((row['unread_count_furrent'] ?? 0) as num).toInt();
      });

      final unreadNotifications =
          notifications.where((n) => n['is_read'] != true).length;

      await AppBadgePlus.updateBadge(unreadChats + unreadNotifications);
    } catch (e) {
      debugPrint('Error updating app badge: $e');
    }
  }

  Future<void> _openNotification(Map<String, dynamic> item) async {
    if (_isOpening) return;
    _isOpening = true;

    try {
      if (item['is_read'] != true) {
        await supabase
            .from('notifications')
            .update({'is_read': true}).eq('id', item['id']);
        if (!mounted) return;
        setState(() => item['is_read'] = true);
        _updateAppBadge();
      }

      final bookingId = item['booking_id'];
      if (bookingId == null) return;

      final booking = await supabase
          .from('bookings')
          .select('*, pets(*), furrents(*), services(*), pawtners(*)')
          .eq('id', bookingId)
          .maybeSingle();

      if (booking == null || !mounted) return;

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => FurrentBookingDetailsScreen(booking: booking),
        ),
      );
    } catch (e) {
      debugPrint('Error opening notification: $e');
    } finally {
      _isOpening = false;
    }
  }

  Widget customText(String text,
      {double fontSize = 14,
      FontWeight fontWeight = FontWeight.normal,
      Color color = const Color(0xFF000000)}) {
    return Text(
      text,
      style: GoogleFonts.dosis(
        textStyle: TextStyle(
          fontSize: fontSize,
          fontWeight: fontWeight,
          color: color,
        ),
      ),
      textAlign: TextAlign.start,
    );
  }

  String formatTime12Hour(DateTime dateTime) {
    final hour = dateTime.hour > 12
        ? dateTime.hour - 12
        : (dateTime.hour == 0 ? 12 : dateTime.hour);
    final minute = dateTime.minute.toString().padLeft(2, '0');
    final ampm = dateTime.hour >= 12 ? 'PM' : 'AM';
    return "$hour:$minute $ampm";
  }

  List<Widget> _buildDetailLines(Map<String, dynamic> item) {
    Widget fallback() => customText(
          item['message'] ?? '',
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: const Color(0xFF6E4B3A),
        );

    final booking = _bookingsById[item['booking_id']?.toString()];
    if (item['type'] != 'booking' || booking == null) return [fallback()];

    final service = (booking['service_name'] ??
            (booking['services'] as Map?)?['service_name'] ??
            '')
        .toString();
    final pet =
        (booking['pet_name'] ?? (booking['pets'] as Map?)?['name'] ?? '')
            .toString();
    final parsedStart = DateTime.tryParse(booking['scheduled_start'] ?? '');
    final start = parsedStart == null ? null : PhTime.fromUtc(parsedStart);

    final serviceLine = [service, pet].where((s) => s.isNotEmpty).join(' · ');
    if (serviceLine.isEmpty && start == null) return [fallback()];

    return [
      if (serviceLine.isNotEmpty)
        customText(
          serviceLine,
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: const Color(0xFF6E4B3A),
        ),
      if (start != null) ...[
        const SizedBox(height: 2),
        customText(
          DateFormat('d MMM yy, h:mm a').format(start),
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: const Color(0xFF6E4B3A),
        ),
      ],
    ];
  }

  Widget _buildTab(int index) {
    final tab = _tabs[index];
    final selected = _selectedTab == index;
    final unread = _unreadCount(tab.type);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _selectedTab = index),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedOpacity(
                opacity: selected ? 1 : 0.45,
                duration: const Duration(milliseconds: 150),
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: tab.background,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(tab.icon, color: tab.iconColor, size: 28),
                ),
              ),
              if (unread > 0)
                Positioned(
                  top: -4,
                  right: -6,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 22),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.red,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: const Color(0xFFF8F8F8),
                        width: 2,
                      ),
                    ),
                    child: Text(
                      unread > 99 ? '99+' : unread.toString(),
                      textAlign: TextAlign.center,
                      style: GoogleFonts.dosis(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          customText(
            tab.label,
            fontSize: 15,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? const Color(0xFF6E4B3A) : const Color(0xFF8C7A70),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tab = _tabs[_selectedTab];
    final itemsToShow =
        notifications.where((n) => n['type'] == tab.type).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF8F8F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF8F8F8),
        elevation: 0,
        iconTheme: const IconThemeData(color: Color(0xFF6E4B3A)),
        title: customText(
          'Notifications',
          fontSize: 24,
          fontWeight: FontWeight.w600,
          color: const Color(0xFF6E4B3A),
        ),
        centerTitle: true,
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (int i = 0; i < _tabs.length; i++) ...[
                      if (i > 0) const SizedBox(width: 96),
                      _buildTab(i),
                    ],
                  ],
                ),
                const SizedBox(height: 24),
                Expanded(
                  child: itemsToShow.isEmpty
                      ? Center(
                          child: customText(
                            tab.emptyText,
                            fontSize: 16,
                            color: const Color(0xFFAAAAAA),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: itemsToShow.length,
                          itemBuilder: (context, index) {
                            final item = itemsToShow[index];
                            final type = item['type'] ?? '';
                            final title = item['title'] ?? '';
                            final isReadNotif = item['is_read'] == true;

                            final createdAt = item['created_at'] != null
                                ? DateTime.parse(item['created_at']).toLocal()
                                : null;

                            String formattedDate = '';
                            if (createdAt != null) {
                              final now = DateTime.now();
                              if (createdAt.year == now.year &&
                                  createdAt.month == now.month &&
                                  createdAt.day == now.day) {
                                formattedDate = formatTime12Hour(createdAt);
                              } else {
                                formattedDate =
                                    "${createdAt.month}/${createdAt.day}/${createdAt.year.toString().substring(2)}";
                              }
                            }

                            IconData notifIcon;
                            Color notifColor;
                            if (title == 'Booking Confirmed') {
                              notifIcon = Icons.event_available;
                              notifColor = const Color(0xFF6E4B3A);
                            } else if (title == 'Booking Cancelled') {
                              notifIcon = Icons.cancel;
                              notifColor = const Color(0xFFFF3B30);
                            } else if (title == 'Booking Completed') {
                              notifIcon = Icons.check_circle;
                              notifColor = const Color(0xFF34C759);
                            } else if (title == 'Booking Missed') {
                              notifIcon = Icons.event_busy;
                              notifColor = const Color(0xFFFF9500);
                            } else if (title == 'Booking Rescheduled') {
                              notifIcon = Icons.event_repeat;
                              notifColor = const Color(0xFFFF9500);
                            } else if (type == 'reminder') {
                              notifIcon = Icons.alarm;
                              notifColor = const Color(0xFFFF9500);
                            } else {
                              notifIcon = Icons.campaign;
                              notifColor = const Color(0xFF007AFF);
                            }

                            return GestureDetector(
                              onTap: () => _openNotification(item),
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: isReadNotif
                                      ? const Color(0xFFFFFFFF)
                                      : notifColor.withValues(alpha: 0.07),
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: const [
                                    BoxShadow(
                                        color: Color(0x1F000000),
                                        blurRadius: 4,
                                        offset: Offset(0, 2))
                                  ],
                                ),
                                child: Builder(
                                  builder: (_) => Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Container(
                                        width: 58,
                                        height: 58,
                                        decoration: BoxDecoration(
                                          color: notifColor.withValues(
                                              alpha: 0.15),
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(notifIcon,
                                            color: notifColor, size: 26),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: customText(
                                                    title,
                                                    fontSize: 15,
                                                    fontWeight: isReadNotif
                                                        ? FontWeight.w600
                                                        : FontWeight.w800,
                                                    color:
                                                        const Color(0xFF6E4B3A),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                customText(
                                                  formattedDate,
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w500,
                                                  color:
                                                      const Color(0xFF6E4B3A),
                                                ),
                                                if (!isReadNotif) ...[
                                                  const SizedBox(width: 6),
                                                  Container(
                                                    width: 8,
                                                    height: 8,
                                                    decoration: BoxDecoration(
                                                      color: notifColor,
                                                      shape: BoxShape.circle,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            ..._buildDetailLines(item),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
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
