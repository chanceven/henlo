import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'chat_screen.dart';
import 'furrent_review_screen.dart';
import 'furrent_reschedule_screen.dart';
import 'furrent_book_boarding_screen.dart';
import '../ph_time.dart';

class FurrentBookingDetailsScreen extends StatefulWidget {
  final Map<String, dynamic> booking;

  const FurrentBookingDetailsScreen({super.key, required this.booking});

  @override
  State<FurrentBookingDetailsScreen> createState() =>
      _FurrentBookingDetailsScreenState();
}

class _FurrentBookingDetailsScreenState
    extends State<FurrentBookingDetailsScreen> {
  final supabase = Supabase.instance.client;
  RealtimeChannel? _bookingsChannel;
  Timer? _startTimer;

  @override
  void initState() {
    super.initState();
    _setupRealtimeBooking();
    _fetchBookingDetails();
    _scheduleStartRefresh();
  }

  @override
  void dispose() {
    _startTimer?.cancel();
    if (_bookingsChannel != null) {
      supabase.removeChannel(_bookingsChannel!);
    }
    super.dispose();
  }

  // Refreshes the screen when the booking starts, so it switches to Ongoing
  // and hides Reschedule / Cancel even if the screen is left open.
  void _scheduleStartRefresh() {
    _startTimer?.cancel();

    final start =
        DateTime.tryParse(widget.booking['scheduled_start'] ?? '')?.toLocal();
    if (start == null) return;

    final wait = start.difference(DateTime.now());
    if (wait.isNegative) return;

    _startTimer = Timer(wait + const Duration(seconds: 1), () {
      if (mounted) setState(() {});
    });
  }

  void _setupRealtimeBooking() {
    final bookingId = widget.booking['id'];
    _bookingsChannel = supabase
        .channel('bookings-$bookingId')
        .onPostgresChanges(
          schema: 'public',
          table: 'bookings',
          event: PostgresChangeEvent.all,
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: bookingId,
          ),
          callback: (payload) async {
            debugPrint('Realtime booking change detected');
            await Future.delayed(const Duration(milliseconds: 300));
            if (mounted) {
              await _fetchBookingDetails();
            }
          },
        )
        .subscribe();
  }

  Future<void> _fetchBookingDetails() async {
    try {
      final bookingId = widget.booking['id'];
      final response = await supabase
          .from('bookings')
          .select('*, pets(*), furrents(*), services(*), pawtners(*)')
          .eq('id', bookingId)
          .maybeSingle();

      if (!mounted) return;
      if (response != null) {
        setState(() {
          widget.booking.clear();
          widget.booking.addAll(response);
        });
        _scheduleStartRefresh();
      }
    } catch (e) {
      debugPrint('Error fetching booking details: $e');
    }
  }

  void _showToast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9)),
        ),
        backgroundColor: const Color(0xFF6E4B3A),
      ),
    );
  }

  Future<void> _openMap(String address) async {
    final query = address.trim();
    if (query.isEmpty) return;

    try {
      final opened = await launchUrl(
        Uri.https('www.google.com', '/maps/search/', {
          'api': '1',
          'query': query,
        }),
        mode: LaunchMode.externalApplication,
      );
      if (!opened) _showToast('Unable to open Google Maps.');
    } catch (e) {
      debugPrint('Error opening map: $e');
      _showToast('Unable to open Google Maps.');
    }
  }

  Future<void> _callNumber(String number) async {
    final cleaned = number.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return;

    try {
      final opened = await launchUrl(Uri(scheme: 'tel', path: cleaned));
      if (!opened) _showToast('Unable to open the phone app.');
    } catch (e) {
      debugPrint('Error opening dialer: $e');
      _showToast('Unable to open the phone app.');
    }
  }

  Future<void> _openChat() async {
    final currentUser = supabase.auth.currentUser;
    if (currentUser == null) {
      _showToast('Your session expired. Please log in again.');
      return;
    }

    final pawtner = widget.booking['pawtners'] as Map<String, dynamic>?;
    final pawtnerId = pawtner?['id'];
    if (pawtner == null || pawtnerId == null) return;

    String? conversationId;
    try {
      final existing = await supabase
          .from('conversations')
          .select('id')
          .eq('pawtner_id', pawtnerId)
          .eq('furrent_id', currentUser.id)
          .maybeSingle();
      conversationId = existing?['id']?.toString();
    } catch (e) {
      debugPrint('Error checking existing conversation: $e');
      _showToast('Failed to open chat. Please try again.');
      return;
    }

    if (!mounted) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          conversationId: conversationId,
          otherUserId: pawtnerId,
          otherUserName: pawtner['business_name'] ?? pawtner['full_name'] ?? '',
          otherUserAvatar: pawtner['profile_picture_url'] ?? '',
          currentUserType: 'furrent',
          isDeletedAccount: false,
        ),
      ),
    );
  }

  Future<void> _cancelBooking() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFFF8F8F8),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
        actionsPadding: const EdgeInsets.only(bottom: 28),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Are you sure you want to cancel this booking?',
                textAlign: TextAlign.center,
                style: GoogleFonts.dosis(
                  fontWeight: FontWeight.w600,
                  fontSize: 18,
                  color: const Color(0xFF6E4B3A),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'This action cannot be undone.',
                textAlign: TextAlign.center,
                style: GoogleFonts.dosis(
                  fontWeight: FontWeight.w500,
                  fontSize: 16,
                  color: const Color(0xFF6E4B3A),
                ),
              ),
            ],
          ),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          SizedBox(
            width: 140,
            height: 40,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6E4B3A),
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () => Navigator.pop(context, false),
              child: Text(
                'Keep Booking',
                style: GoogleFonts.dosis(
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                  color: const Color(0xFFDDC7A9),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 140,
            height: 40,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF8B0000),
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                'Confirm',
                style: GoogleFonts.dosis(
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                  color: const Color(0xFFFFFFFF),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    String reasonText = '';

    final reasonSubmitted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: const Color(0xFFF8F8F8),
                borderRadius: BorderRadius.circular(12),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 4,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Why are you cancelling this booking?',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.dosis(
                        fontWeight: FontWeight.w600,
                        fontSize: 18,
                        color: const Color(0xFF6E4B3A),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (value) {
                        setDialogState(() => reasonText = value);
                      },
                      maxLines: 3,
                      decoration: InputDecoration(
                        hintText: 'Enter your reason for cancellation',
                        hintStyle: GoogleFonts.dosis(
                          fontSize: 14,
                          color: const Color(0xFFAAAAAA),
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(
                              color: Color(0xFF6E4B3A), width: 1.5),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(
                              color: Color(0xFF6E4B3A), width: 1.5),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(
                              color: Color(0xFF6E4B3A), width: 2),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                      ),
                      style: GoogleFonts.dosis(
                        fontSize: 14,
                        color: const Color(0xFF6E4B3A),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: 140,
                      height: 40,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: reasonText.trim().isEmpty
                              ? const Color(0xFFD9D9D9)
                              : const Color(0xFF8B0000),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: reasonText.trim().isEmpty
                            ? null
                            : () => Navigator.pop(context, true),
                        child: Text(
                          'Submit',
                          style: GoogleFonts.dosis(
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                            color: const Color(0xFFFFFFFF),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (reasonSubmitted != true || !mounted) return;

    reasonText = reasonText.trim();

    try {
      final cancelledAtUtc = DateTime.now().toUtc().toIso8601String();

      await supabase.from('bookings').update({
        'status': 'Cancelled',
        'cancelled_reason': reasonText,
        'cancelled_at': cancelledAtUtc,
        'cancelled_by': 'Furrent',
      }).eq('id', widget.booking['id']);

      if (!mounted) return;

      setState(() {
        widget.booking['status'] = 'Cancelled';
        widget.booking['cancelled_reason'] = reasonText;
        widget.booking['cancelled_at'] = cancelledAtUtc;
        widget.booking['cancelled_by'] = 'Furrent';
      });

      _showToast('Booking cancelled.');
    } catch (e) {
      debugPrint('Error cancelling booking: $e');
      _showToast('Failed to cancel booking.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final booking = widget.booking;
    final pet = booking['pets'] as Map<String, dynamic>?;
    final service = booking['services'] as Map<String, dynamic>?;
    final pawtner = booking['pawtners'] as Map<String, dynamic>?;

    final displayServiceName =
        (booking['service_name'] ?? service?['service_name'] ?? '') +
            (booking['service_id'] == null ? ' (Deleted Service)' : '');
    final displayPetName = (booking['pet_name'] ?? pet?['name'] ?? '') +
        (booking['pet_id'] == null ? ' (Deleted Pet)' : '');
    final displayPawtnerName = (booking['pawtner_name'] ??
            pawtner?['business_name'] ??
            pawtner?['full_name'] ??
            '') +
        (booking['pawtner_id'] == null ? ' (Deleted User)' : '');
    final subtype = (booking['chosen_service_subtype'] ?? '').toString();
    final location =
        (subtype.contains('Home Service') || subtype.contains('Home Training'))
            ? booking['furrent_address']
            : pawtner?['business_address'];

    DateTime? toPh(String? value) {
      final parsed = DateTime.tryParse(value ?? '');
      return parsed == null ? null : PhTime.fromUtc(parsed);
    }

    final scheduledStart = toPh(booking['scheduled_start']);

    final scheduledEnd = toPh(booking['scheduled_end']);

    String formattedSchedule = '-';

    if (scheduledStart != null &&
        scheduledEnd != null &&
        scheduledEnd.difference(scheduledStart).inDays >= 1) {
      final time = DateFormat('h:mm a').format(scheduledStart);

      final start = DateFormat('d MMM yy').format(scheduledStart);
      final end = DateFormat('d MMM yy').format(scheduledEnd);
      formattedSchedule = "$start – $end, $time";
    } else if (scheduledStart != null) {
      formattedSchedule = DateFormat('d MMM yy, h:mm a').format(scheduledStart);
    }

    final cancelledAt = toPh(booking['cancelled_at']);
    final formattedCancelledAt = cancelledAt != null
        ? DateFormat('d MMM yy, h:mm a').format(cancelledAt)
        : '-';

    final completedAt = toPh(booking['completed_at']);
    final formattedCompletedAt = completedAt != null
        ? DateFormat('d MMM yy, h:mm a').format(completedAt)
        : '-';

    final bookingRating = booking['rating'] ?? 0;
    final bookingComment = booking['review_comment'] ?? '-';

    final missedAt = toPh(booking['missed_at']);
    final formattedMissedAt = missedAt != null
        ? DateFormat('d MMM yy, h:mm a').format(missedAt)
        : '-';

    final double price =
        (booking['price'] ?? service?['price'] ?? 0).toDouble();

    final isBoarding = scheduledStart != null &&
        scheduledEnd != null &&
        !DateUtils.isSameDay(scheduledStart, scheduledEnd);

    final stayDays = isBoarding
        ? DateTime.utc(scheduledEnd.year, scheduledEnd.month, scheduledEnd.day)
            .difference(DateTime.utc(
                scheduledStart.year, scheduledStart.month, scheduledStart.day))
            .inDays
        : 0;

    final isHalfDay = !isBoarding &&
        scheduledStart != null &&
        scheduledEnd != null &&
        (subtype == 'Pet Hotel' || subtype == 'Home Boarding');
    final stayMinutes =
        isHalfDay ? scheduledEnd.difference(scheduledStart).inMinutes : 0;
    final stayText = [
      if (stayMinutes ~/ 60 > 0)
        '${stayMinutes ~/ 60} ${stayMinutes ~/ 60 == 1 ? 'hour' : 'hours'}',
      if (stayMinutes % 60 > 0)
        '${stayMinutes % 60} ${stayMinutes % 60 == 1 ? 'minute' : 'minutes'}',
    ].join(' and ');

    final earlyFee = (booking['early_dropoff_fee'] as num?)?.toDouble();
    final lateFee = (booking['late_pickup_fee'] as num?)?.toDouble();

    final feeMoney = NumberFormat('#,##0.##');
    final earlyType =
        (service?['early_dropoff_type'] ?? 'not_allowed').toString();
    final earlyAmount = (service?['early_dropoff_amount'] as num?) ?? 0;
    final earlyRateLabel = earlyType == 'fixed'
        ? 'Early Drop-off Fee (Fixed Rate)'
        : 'Early Drop-off Fee';
    final earlyRateValue = switch (earlyType) {
      'fixed' => '₱${feeMoney.format(earlyAmount)}',
      'free' => 'Free',
      _ => '',
    };
    final lateType = (service?['late_fee_type'] ?? 'none').toString();
    final lateAmount = (service?['late_fee_amount'] as num?) ?? 0;
    final rateBase = isHalfDay ? 'Price' : 'Daily Rate';
    final lateRateLabel = switch (lateType) {
      'per_hour' =>
        'Late Pick-up Fee (₱${feeMoney.format(lateAmount)} per Hour)',
      'fixed' => 'Late Pick-up Fee (Fixed Rate)',
      'half_day' => 'Late Pick-up Fee (50% of $rateBase)',
      'full_day' => 'Late Pick-up Fee (100% of $rateBase)',
      _ => 'Late Pick-up Fee',
    };
    final lateRateValue = switch (lateType) {
      'per_hour' || 'fixed' => '₱${feeMoney.format(lateAmount)}',
      'half_day' => '₱${feeMoney.format(price * 0.5)}',
      'full_day' => '₱${feeMoney.format(price)}',
      _ => '',
    };
    final double total = (booking['total_price'] as num?)?.toDouble() ??
        (isBoarding ? price * stayDays : price);

    final status = (booking['status'] ?? 'Upcoming').toString();

    final isOngoing = status.toLowerCase() == 'upcoming' &&
        scheduledStart != null &&
        !PhTime.now().isBefore(scheduledStart);
    final displayStatus = isOngoing ? 'Ongoing' : status;

    String summaryTitle = '';
    if (status.toLowerCase() == 'completed') {
      summaryTitle = 'Completion Summary';
    }
    if (status.toLowerCase() == 'cancelled') {
      summaryTitle = 'Cancellation Summary';
    }
    if (status.toLowerCase() == 'missed') summaryTitle = 'Missed Summary';

    Color getStatusColor(String status) {
      switch (status.toLowerCase()) {
        case 'completed':
          return const Color(0xFF2E7D32);
        case 'cancelled':
          return const Color(0xFF8B0000);
        case 'missed':
          return const Color(0xFFFFB300);
        case 'ongoing':
          return const Color(0xFF6E4B3A);
        case 'upcoming':
        default:
          return const Color(0xFFDDC7A9);
      }
    }

    String capitalize(String text) {
      if (text.isEmpty) return '';
      return text[0].toUpperCase() + text.substring(1).toLowerCase();
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Booking Details',
          style: GoogleFonts.dosis(
            fontSize: 24,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF6E4B3A),
          ),
        ),
        centerTitle: true,
        backgroundColor: const Color(0xFFF8F8F8),
        iconTheme: const IconThemeData(color: Color(0xFF6E4B3A)),
        elevation: 0,
      ),
      backgroundColor: const Color(0xFFF8F8F8),
      bottomNavigationBar: ((status.toLowerCase() == 'upcoming' &&
                  !isOngoing) ||
              (status.toLowerCase() == 'completed' &&
                  (booking['reviewed'] ?? false) == false))
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (status.toLowerCase() == 'upcoming') ...[
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton(
                          onPressed: () {
                            if (booking['pawtner_id'] == null ||
                                booking['service_id'] == null ||
                                booking['pet_id'] == null) {
                              _showToast(
                                  'This booking can no longer be rescheduled.');
                              return;
                            }
                            final isBoardingService =
                                (service?['service_type'] ?? '')
                                            .toString()
                                            .toLowerCase() ==
                                        'boarding' ||
                                    subtype == 'Pet Hotel' ||
                                    subtype == 'Home Boarding';

                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => isBoardingService
                                    ? FurrentBookBoardingScreen(
                                        pawtnerId: booking['pawtner_id'],
                                        serviceId: booking['service_id'],
                                        petId: booking['pet_id'],
                                        pawtnerName: booking['pawtner_name'] ??
                                            pawtner?['business_name'] ??
                                            '',
                                        bookingId: booking['id'],
                                      )
                                    : FurrentRescheduleScreen(
                                        bookingId: booking['id'],
                                        pawtnerId: booking['pawtner_id'],
                                        serviceId: booking['service_id'],
                                        petId: booking['pet_id'],
                                      ),
                              ),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF6E4B3A),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          child: Text(
                            'Reschedule',
                            style: GoogleFonts.dosis(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFFDDC7A9),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton(
                          onPressed: _cancelBooking,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF8B0000),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          child: Text(
                            'Cancel Booking',
                            style: GoogleFonts.dosis(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFFFFFFFF),
                            ),
                          ),
                        ),
                      ),
                    ] else ...[
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => FurrentReviewScreen(
                                  bookingId: booking['id'],
                                  pawtnerId: booking['pawtner_id'] ?? '',
                                ),
                              ),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF6E4B3A),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          child: Text(
                            'Add Review',
                            style: GoogleFonts.dosis(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFFDDC7A9),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            )
          : null,
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
            16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFEFEFEF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Text(
                    'Booking ID',
                    style: GoogleFonts.dosis(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF6E4B3A),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    (booking['id'] ?? '')
                        .toString()
                        .split('-')
                        .first
                        .toUpperCase(),
                    style: GoogleFonts.dosis(
                      fontSize: 16,
                      fontWeight: FontWeight.w400,
                      letterSpacing: 0.5,
                      color: const Color(0xFF6E4B3A),
                    ),
                  ),
                  const SizedBox(width: 12),
                  GestureDetector(
                    onTap: () async {
                      final shortId = (booking['id'] ?? '')
                          .toString()
                          .split('-')
                          .first
                          .toUpperCase();
                      if (shortId.isEmpty) return;
                      await Clipboard.setData(ClipboardData(text: shortId));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Booking ID copied.',
                            style: GoogleFonts.dosis(
                              color: const Color(0xFFDDC7A9),
                            ),
                          ),
                          backgroundColor: const Color(0xFF6E4B3A),
                        ),
                      );
                    },
                    child: const Icon(
                      Icons.copy_outlined,
                      size: 18,
                      color: Color(0xFF6E4B3A),
                    ),
                  ),
                ],
              ),
            ),
            Builder(builder: (context) {
              const brown = Color(0xFF6E4B3A);
              const muted = Color(0xFF8C7A70);
              final money = NumberFormat('#,##0.##');

              BoxDecoration cardDecoration() => BoxDecoration(
                    color: const Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x1F000000),
                        blurRadius: 4,
                        offset: Offset(0, 2),
                      ),
                    ],
                  );

              Widget sectionTitle(String text) => Text(
                    text,
                    style: GoogleFonts.dosis(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: brown,
                    ),
                  );

              Widget infoRow(String label, String value) => Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: GoogleFonts.dosis(
                            fontSize: 17,
                            fontWeight: FontWeight.w500,
                            color: muted,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              value,
                              textAlign: TextAlign.left,
                              style: GoogleFonts.dosis(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                color: brown,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );

              Widget stackedRow(String label, String value) => Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: GoogleFonts.dosis(
                            fontSize: 17,
                            fontWeight: FontWeight.w500,
                            color: muted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          value,
                          style: GoogleFonts.dosis(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: brown,
                          ),
                        ),
                      ],
                    ),
                  );

              final isUpcoming = status.toLowerCase() == 'upcoming';
              final isClosed = status.toLowerCase() == 'cancelled' ||
                  status.toLowerCase() == 'missed';
              final notes = (booking['notes'] ?? '').toString().trim();
              final fullLocation = (location ?? '').toString().trim();
              final locationParts = fullLocation
                  .split(',')
                  .map((p) => p.trim())
                  .where((p) => p.isNotEmpty)
                  .toList();
              final locationText = locationParts.length >= 4
                  ? '${locationParts.first}, ${locationParts[locationParts.length - 3]}'
                  : fullLocation;
              Widget priceRow(String label, String value) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Text(
                          label,
                          style: GoogleFonts.dosis(
                            fontSize: 17,
                            fontWeight: FontWeight.w500,
                            color: muted,
                          ).copyWith(
                              fontFamilyFallback: const ['Roboto', 'Arial']),
                        ),
                        const Spacer(),
                        Text(
                          value,
                          style: GoogleFonts.dosis(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: brown,
                          ).copyWith(
                              fontFamilyFallback: const ['Roboto', 'Arial']),
                        ),
                      ],
                    ),
                  );

              final dateTimeFormat = DateFormat('d MMM yy, h:mm a');

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: cardDecoration(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                displayServiceName,
                                style: GoogleFonts.dosis(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w600,
                                  color: brown,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Container(
                              constraints: const BoxConstraints(minWidth: 96),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: getStatusColor(displayStatus),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                capitalize(displayStatus),
                                textAlign: TextAlign.center,
                                style: GoogleFonts.dosis(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color:
                                      displayStatus.toLowerCase() == 'upcoming'
                                          ? const Color(0xFF6E4B3A)
                                          : const Color(0xFFFFFFFF),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (!isUpcoming && summaryTitle.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: cardDecoration(),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          sectionTitle(summaryTitle),
                          if (status.toLowerCase() == 'cancelled') ...[
                            infoRow('Cancelled At', formattedCancelledAt),
                            infoRow('Cancelled By',
                                '${booking['cancelled_by'] ?? '-'}'),
                            stackedRow('Reason',
                                '${booking['cancelled_reason'] ?? '-'}'),
                          ] else if (status.toLowerCase() == 'completed') ...[
                            infoRow('Date Completed', formattedCompletedAt),
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Row(
                                children: [
                                  Text(
                                    'Rating',
                                    style: GoogleFonts.dosis(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w500,
                                      color: muted,
                                    ),
                                  ),
                                  const Spacer(),
                                  ...List.generate(5, (index) {
                                    return Icon(
                                      Icons.star,
                                      color: index < bookingRating
                                          ? brown
                                          : const Color(0xFFCCCCCC),
                                      size: 20,
                                    );
                                  }),
                                ],
                              ),
                            ),
                            stackedRow('Review', '$bookingComment'),
                          ] else if (status.toLowerCase() == 'missed') ...[
                            infoRow('Date Marked as Missed', formattedMissedAt),
                            stackedRow(
                                'Reason', '${booking['missed_reason'] ?? '-'}'),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: cardDecoration(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '$displayPawtnerName',
                                style: GoogleFonts.dosis(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  color: brown,
                                ),
                              ),
                            ),
                            if (isUpcoming && booking['pawtner_id'] != null)
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: _openChat,
                                child: const SizedBox(
                                  width: 36,
                                  height: 28,
                                  child: Align(
                                    alignment: Alignment.centerRight,
                                    child: Icon(
                                      CupertinoIcons.ellipses_bubble,
                                      color: Color(0xFF6E4B3A),
                                      size: 24,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        infoRow(
                          'Service Type',
                          '${booking['chosen_service_subtype'] ?? service?['service_subtype'] ?? '-'}',
                        ),
                        if (isBoarding || isHalfDay) ...[
                          infoRow('Drop-off',
                              dateTimeFormat.format(scheduledStart)),
                          infoRow(
                              'Pick-up', dateTimeFormat.format(scheduledEnd)),
                        ] else
                          infoRow('Schedule', formattedSchedule),
                        if (locationText.isNotEmpty)
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _openMap(fullLocation),
                            child: infoRow('Location', locationText),
                          ),
                        if (isUpcoming &&
                            booking['pawtner_id'] != null &&
                            (pawtner?['contact_number'] ?? '')
                                .toString()
                                .trim()
                                .isNotEmpty)
                          Builder(builder: (context) {
                            final pawtnerContact =
                                (pawtner?['contact_number'] ?? '')
                                    .toString()
                                    .trim();
                            return GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _callNumber(pawtnerContact),
                              onLongPress: () async {
                                await Clipboard.setData(
                                    ClipboardData(text: pawtnerContact));
                                _showToast('Contact number copied.');
                              },
                              child: infoRow('Contact Number', pawtnerContact),
                            );
                          }),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: cardDecoration(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        sectionTitle('Pet'),
                        infoRow('Name', '$displayPetName'),
                        if (pet?['type'] != null)
                          infoRow('Type', '${pet?['type']}'),
                        if (pet?['breed'] != null)
                          infoRow('Breed', '${pet?['breed']}'),
                      ],
                    ),
                  ),
                  if (!isClosed && notes.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: cardDecoration(),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          sectionTitle('Notes'),
                          const SizedBox(height: 8),
                          Text(
                            notes,
                            style: GoogleFonts.dosis(
                              fontSize: 17,
                              fontWeight: FontWeight.w500,
                              color: brown,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (!isClosed) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: cardDecoration(),
                      child: Column(
                        children: [
                          if (isBoarding) ...[
                            priceRow('Length of Stay',
                                '$stayDays ${stayDays == 1 ? 'day' : 'days'}'),
                            priceRow(
                                'Price per Day', '₱${money.format(price)}'),
                            if (earlyFee != null && earlyFee > 0)
                              priceRow(
                                  earlyRateLabel, '₱${money.format(earlyFee)}')
                            else if (earlyRateValue.isNotEmpty)
                              priceRow(earlyRateLabel, earlyRateValue),
                            if (lateFee != null && lateFee > 0)
                              priceRow(
                                  lateRateLabel, '₱${money.format(lateFee)}')
                            else if (lateRateValue.isNotEmpty)
                              priceRow(lateRateLabel, lateRateValue),
                            const Divider(height: 1, color: Color(0xFFE0E0E0)),
                            const SizedBox(height: 8),
                          ],
                          if (isHalfDay) ...[
                            priceRow('Length of Stay', stayText),
                            priceRow('Price', '₱${money.format(price)}'),
                            if (lateFee != null && lateFee > 0)
                              priceRow(
                                  lateRateLabel, '₱${money.format(lateFee)}')
                            else if (lateRateValue.isNotEmpty)
                              priceRow(lateRateLabel, lateRateValue),
                            const Divider(height: 1, color: Color(0xFFE0E0E0)),
                            const SizedBox(height: 8),
                          ],
                          Row(
                            children: [
                              Text(
                                'Total',
                                style: GoogleFonts.dosis(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  color: brown,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '₱${money.format(total)}',
                                style: GoogleFonts.dosis(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  color: brown,
                                ).copyWith(fontFamilyFallback: const [
                                  'Roboto',
                                  'Arial'
                                ]),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              );
            }),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
