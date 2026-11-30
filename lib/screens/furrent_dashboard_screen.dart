import 'package:flutter/material.dart';
import '../main.dart' show openPendingNotification;
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';

import 'furrent_bookings_screen.dart';
import 'furrent_messages_screen.dart';
import 'furrent_profile_screen.dart';
import 'furrent_grooming_screen.dart';
import 'furrent_boarding_screen.dart';
import 'furrent_training_screen.dart';
import 'furrent_booking_detail_screen.dart';
import 'furrent_search_screen.dart';
import 'furrent_notifications_screen.dart';
import '../ph_time.dart';

class FurrentDashboardScreen extends StatefulWidget {
  const FurrentDashboardScreen({super.key});

  @override
  State<FurrentDashboardScreen> createState() => _FurrentDashboardScreenState();
}

class _FurrentDashboardScreenState extends State<FurrentDashboardScreen> {
  final supabase = Supabase.instance.client;
  bool isLoading = true;
  Map<String, dynamic>? furrentData;
  List<Map<String, dynamic>> bookingsUpcoming = [];
  int _selectedNavIndex = 0;
  final TextEditingController _searchController = TextEditingController();

  final List<Map<String, String>> mainServices = [
    {'service_name': 'Grooming', 'service_type': 'grooming'},
    {'service_name': 'Boarding', 'service_type': 'boarding'},
    {'service_name': 'Training', 'service_type': 'training'},
  ];

  int _unreadMessagesCount = 0;
  int _unreadNotificationsCount = 0;
  RealtimeChannel? _bookingsChannel;
  RealtimeChannel? _conversationsChannel;
  RealtimeChannel? _notificationsChannel;

  @override
  void initState() {
    super.initState();
    _loadData();
    _loadUnreadCount();
    _setupRealtimeBookings();
    _setupRealtimeConversations();
    _setupRealtimeNotifications();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      openPendingNotification();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    if (_bookingsChannel != null) {
      supabase.removeChannel(_bookingsChannel!);
    }
    _conversationsChannel?.unsubscribe();
    _notificationsChannel?.unsubscribe();
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      setState(() => isLoading = true);

      final user = supabase.auth.currentUser;
      if (user == null) throw 'User not logged in';

      final furrent = await supabase
          .from('furrents')
          .select('*')
          .eq('id', user.id)
          .maybeSingle();

      final bookingsQuery = await supabase
          .from('bookings')
          .select(
              '*, pets(name), services(service_name, service_type), pawtners(full_name, business_name, profile_picture_url)')
          .eq('furrent_id', user.id)
          .eq('status', 'Upcoming')
          .order('scheduled_start', ascending: true);

      final bookingsList = (bookingsQuery as List)
          .map((b) => b as Map<String, dynamic>)
          .toList();

      if (!mounted) return;
      setState(() {
        furrentData = furrent;
        bookingsUpcoming = bookingsList;
        isLoading = false;
      });
    } catch (e) {
      debugPrint('Error loading furrent dashboard: $e');
      if (mounted) {
        setState(() => isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              "Oops! Something went wrong. Please try again.",
              style: GoogleFonts.dosis(
                color: const Color(0xFFDDC7A9),
              ),
            ),
            backgroundColor: const Color(0xFF6E4B3A),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  Future<void> _loadUnreadCount() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;

    try {
      final data = await supabase
          .from('conversations')
          .select('unread_count_furrent')
          .eq('furrent_id', user.id);

      final count = (data as List).fold<int>(0, (sum, row) {
        return sum + ((row['unread_count_furrent'] ?? 0) as num).toInt();
      });

      final notifData = await supabase
          .from('notifications')
          .select('id')
          .eq('user_id', user.id)
          .eq('is_read', false);

      if (!mounted) return;
      setState(() {
        _unreadMessagesCount = count;
        _unreadNotificationsCount = (notifData as List).length;
      });
    } catch (e) {
      debugPrint('Error loading unread count: $e');
    }
  }

  void _setupRealtimeBookings() {
    final user = supabase.auth.currentUser;
    if (user == null) return;

    _bookingsChannel = supabase
        .channel('bookings-${user.id}')
        .onPostgresChanges(
          schema: 'public',
          table: 'bookings',
          event: PostgresChangeEvent.all,
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'furrent_id',
            value: user.id,
          ),
          callback: (payload) async {
            debugPrint('Realtime booking change detected');

            // VERY IMPORTANT — wait for DB commit + joins
            await Future.delayed(const Duration(milliseconds: 300));

            if (mounted) {
              _loadData();
            }
          },
        )
        .subscribe();
  }

  void _setupRealtimeConversations() {
    final user = supabase.auth.currentUser;
    if (user == null) return;

    _conversationsChannel = supabase
        .channel('conversations-unread-${user.id}')
        .onPostgresChanges(
          schema: 'public',
          table: 'conversations',
          event: PostgresChangeEvent.all,
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'furrent_id',
            value: user.id,
          ),
          callback: (payload) {
            if (mounted) _loadUnreadCount();
          },
        )
        .subscribe();
  }

  void _setupRealtimeNotifications() {
    final user = supabase.auth.currentUser;
    if (user == null) return;

    _notificationsChannel = supabase
        .channel('notifications-${user.id}')
        .onPostgresChanges(
          schema: 'public',
          table: 'notifications',
          event: PostgresChangeEvent.all,
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: user.id,
          ),
          callback: (payload) {
            if (mounted) _loadUnreadCount();
          },
        )
        .subscribe();
  }

  void _onNavTapped(int index) {
    setState(() => _selectedNavIndex = index);
  }

  Widget customText(String text,
      {double fontSize = 14,
      FontWeight fontWeight = FontWeight.normal,
      Color color = const Color(0xFF000000),
      TextAlign textAlign = TextAlign.left}) {
    return Text(
      text,
      style: GoogleFonts.dosis(
        textStyle:
            TextStyle(fontSize: fontSize, fontWeight: fontWeight, color: color),
      ),
      textAlign: textAlign,
    );
  }

  IconData _iconForService(String serviceType) {
    switch (serviceType.toLowerCase()) {
      case 'grooming':
        return Icons.content_cut;
      case 'boarding':
        return Icons.home;
      case 'training':
        return Icons.fitness_center;
      default:
        return Icons.pets;
    }
  }

  Widget _buildServiceButton(String service, IconData icon) {
    return GestureDetector(
      onTap: () {
        if (service.toLowerCase() == 'grooming') {
          Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (context) => const FurrentGroomingScreen()));
        } else if (service.toLowerCase() == 'boarding') {
          Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (context) => const FurrentBoardingScreen()));
        } else if (service.toLowerCase() == 'training') {
          Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (context) => const FurrentTrainingScreen()));
        }
      },
      child: Column(
        children: [
          Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              color: const Color(0xFF6E4B3A),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Icon(icon, color: const Color(0xFFDDC7A9), size: 40),
            ),
          ),
          const SizedBox(height: 8),
          customText(service,
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF6E4B3A)),
        ],
      ),
    );
  }

  Widget _buildHome() {
    return isLoading
        ? const Center(child: CircularProgressIndicator())
        : SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 48,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFFFF),
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: const [
                              BoxShadow(
                                  color: Color(0x14000000),
                                  blurRadius: 4,
                                  offset: Offset(0, 2)),
                            ],
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.search,
                                  color: Color(0xFF6E4B3A)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: GestureDetector(
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            const FurrentSearchScreen(),
                                      ),
                                    );
                                  },
                                  child: AbsorbPointer(
                                    child: TextField(
                                      decoration: InputDecoration(
                                        hintText:
                                            'Search for services or pawtners',
                                        hintStyle: GoogleFonts.dosis(
                                          color: const Color(0xFFBDBDBD),
                                          fontSize: 16,
                                          fontWeight: FontWeight.w400,
                                        ),
                                        border: InputBorder.none,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      GestureDetector(
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  const FurrentNotificationsScreen(),
                            ),
                          );
                          if (mounted) _loadUnreadCount();
                        },
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFFFF),
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: const [
                              BoxShadow(
                                  color: Color(0x14000000),
                                  blurRadius: 4,
                                  offset: Offset(0, 2)),
                            ],
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            clipBehavior: Clip.none,
                            children: [
                              const Icon(
                                Icons.notifications_outlined,
                                color: Color(0xFF6E4B3A),
                              ),
                              if (_unreadNotificationsCount > 0)
                                Positioned(
                                  top: 12,
                                  right: 13,
                                  child: Container(
                                    width: 8,
                                    height: 8,
                                    decoration: const BoxDecoration(
                                      color: Colors.red,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  customText('Services Offered',
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF6E4B3A)),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: mainServices.map((s) {
                      final name = s['service_name'] ?? '';
                      final type = s['service_type'] ?? '';
                      return _buildServiceButton(name, _iconForService(type));
                    }).toList(),
                  ),
                  const SizedBox(height: 20),
                  customText('Upcoming Bookings',
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF6E4B3A)),
                  const SizedBox(height: 12),
                  bookingsUpcoming.isEmpty
                      ? customText('No upcoming bookings.',
                          fontSize: 16, color: const Color(0xFFAAAAAA))
                      : ListView.builder(
                          physics: const NeverScrollableScrollPhysics(),
                          shrinkWrap: true,
                          itemCount: bookingsUpcoming.length,
                          itemBuilder: (context, index) {
                            final booking = bookingsUpcoming[index];
                            final pet =
                                booking['pets'] as Map<String, dynamic>?;
                            final service =
                                booking['services'] as Map<String, dynamic>?;
                            final pawtner =
                                booking['pawtners'] as Map<String, dynamic>?;

                            final parsedStart = DateTime.tryParse(
                                booking['scheduled_start'] ?? '');
                            final scheduledStart = parsedStart == null
                                ? null
                                : PhTime.fromUtc(parsedStart);
                            final formattedDate = scheduledStart != null
                                ? DateFormat('d MMM yy, h:mm a')
                                    .format(scheduledStart)
                                : '';

                            return GestureDetector(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        FurrentBookingDetailsScreen(
                                      booking: booking,
                                    ),
                                  ),
                                );
                              },
                              child: Container(
                                margin: const EdgeInsets.symmetric(vertical: 4),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFFFFF),
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: const [
                                    BoxShadow(
                                        color: Color(0x1F000000),
                                        blurRadius: 4,
                                        offset: Offset(0, 2))
                                  ],
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Container(
                                      width: 100,
                                      height: 100,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(12),
                                        color: const Color(0xFF6E4B3A),
                                        image:
                                            pawtner?['profile_picture_url'] !=
                                                    null
                                                ? DecorationImage(
                                                    image: NetworkImage(pawtner![
                                                        'profile_picture_url']),
                                                    fit: BoxFit.cover,
                                                  )
                                                : null,
                                      ),
                                      child: pawtner?['profile_picture_url'] ==
                                              null
                                          ? const Icon(Icons.person,
                                              color: Color(0xFFDDC7A9),
                                              size: 40)
                                          : null,
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  booking['service_name'] ??
                                                      service?[
                                                          'service_name'] ??
                                                      '',
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: GoogleFonts.dosis(
                                                    fontSize: 18,
                                                    fontWeight: FontWeight.w700,
                                                    color:
                                                        const Color(0xFF6E4B3A),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              if (scheduledStart != null &&
                                                  !PhTime.now()
                                                      .isBefore(scheduledStart))
                                                Container(
                                                  constraints:
                                                      const BoxConstraints(
                                                          minWidth: 80),
                                                  alignment: Alignment.center,
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 8,
                                                      vertical: 4),
                                                  decoration: BoxDecoration(
                                                    color:
                                                        const Color(0xFF6E4B3A),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                  ),
                                                  child: Text(
                                                    'Ongoing',
                                                    style: GoogleFonts.dosis(
                                                      fontSize: 14,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      color: const Color(
                                                          0xFFFFFFFF),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          customText(
                                            pawtner?['business_name'] ?? '',
                                            fontSize: 16,
                                            fontWeight: FontWeight.w500,
                                            color: const Color(0xFF6E4B3A),
                                          ),
                                          const SizedBox(height: 4),
                                          customText(
                                            'Pet: ${pet?['name'] ?? ''}',
                                            fontSize: 16,
                                            fontWeight: FontWeight.w500,
                                            color: const Color(0xFF6E4B3A),
                                          ),
                                          const SizedBox(height: 4),
                                          customText(
                                            formattedDate,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w500,
                                            color: const Color(0xFF6E4B3A),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          );
  }

  @override
  Widget build(BuildContext context) {
    Widget getBody() {
      switch (_selectedNavIndex) {
        case 0:
          return _buildHome();
        case 1:
          return const FurrentBookingsScreen();
        case 2:
          return const FurrentMessagesScreen();
        case 3:
          return const FurrentProfileScreen();
        default:
          return _buildHome();
      }
    }

    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: const Color(0xFFF8F8F8),
      body: getBody(),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFF8F8F8),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 12,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: BottomNavigationBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          currentIndex: _selectedNavIndex,
          onTap: (index) {
            _onNavTapped(index);
            if (index == 2) _loadUnreadCount();
          },
          selectedItemColor: const Color(0xFF6E4B3A),
          unselectedItemColor: const Color(0xFFBBBBBB),
          type: BottomNavigationBarType.fixed,
          items: [
            const BottomNavigationBarItem(
                icon: Icon(Icons.home), label: 'Home'),
            const BottomNavigationBarItem(
                icon: Icon(Icons.book_online), label: 'Bookings'),
            BottomNavigationBarItem(
              label: 'Messages',
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(Icons.message),
                  if (_unreadMessagesCount > 0)
                    Positioned(
                      right: -2,
                      top: -2,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const BottomNavigationBarItem(
                icon: Icon(Icons.person), label: 'Profile'),
          ],
        ),
      ),
    );
  }
}
