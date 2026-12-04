// ignore_for_file: deprecated_member_use, use_build_context_synchronously

import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'chat_screen.dart';
import '../ph_time.dart';

class PawtnerBookingDetailsScreen extends StatefulWidget {
  final Map<String, dynamic> booking;
  final bool fromPawtnerBookingsScreen;

  const PawtnerBookingDetailsScreen({
    super.key,
    required this.booking,
    this.fromPawtnerBookingsScreen = false,
  });

  @override
  State<PawtnerBookingDetailsScreen> createState() =>
      _PawtnerBookingDetailsScreenState();
}

class _PawtnerBookingDetailsScreenState
    extends State<PawtnerBookingDetailsScreen> {
  final supabase = Supabase.instance.client;
  RealtimeChannel? _bookingsChannel;
  bool _isSaving = false;
  Timer? _windowTimer;

  @override
  void initState() {
    super.initState();
    _setupRealtimeBooking();
    _fetchBookingDetails();
    _scheduleWindowRefresh();
  }

  @override
  void dispose() {
    _windowTimer?.cancel();
    final channel = _bookingsChannel;
    if (channel != null) supabase.removeChannel(channel);
    super.dispose();
  }

  // Refreshes the screen when the Mark as Done / Missed window opens
  // (at the scheduled end) and again when it closes (30 minutes later).
  void _scheduleWindowRefresh() {
    _windowTimer?.cancel();

    final start =
        DateTime.tryParse(widget.booking['scheduled_start'] ?? '')?.toLocal();
    final end =
        DateTime.tryParse(widget.booking['scheduled_end'] ?? '')?.toLocal();
    if (end == null) return;

    final now = DateTime.now();
    final windowClose = end.add(const Duration(minutes: 30));

    Duration? wait;
    if (start != null && now.isBefore(start)) {
      wait = start.difference(now);
    } else if (now.isBefore(end)) {
      wait = end.difference(now);
    } else if (now.isBefore(windowClose)) {
      wait = windowClose.difference(now);
    }
    if (wait == null) return;

    _windowTimer = Timer(wait + const Duration(seconds: 1), () {
      if (!mounted) return;
      setState(() {});
      _scheduleWindowRefresh();
    });
  }

  void _showToast(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: GoogleFonts.dosis(
            color: const Color(0xFFDDC7A9),
          ),
        ),
        backgroundColor: const Color(0xFF6E4B3A),
        behavior: widget.fromPawtnerBookingsScreen
            ? SnackBarBehavior.floating
            : SnackBarBehavior.fixed,
        margin: widget.fromPawtnerBookingsScreen
            ? const EdgeInsets.fromLTRB(16, 0, 16, 80)
            : null,
      ),
    );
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
            if (!mounted) return;
            await _fetchBookingDetails();
          },
        )
        .subscribe();
  }

  Future<void> _fetchBookingDetails() async {
    final bookingId = widget.booking['id'];

    try {
      final response = await supabase
          .from('bookings')
          .select('*, pets(*), furrents(*), services(*)')
          .eq('id', bookingId)
          .maybeSingle();

      if (!mounted) return;
      if (response != null) {
        setState(() {
          widget.booking.clear();
          widget.booking.addAll(response);
        });
        _scheduleWindowRefresh();
      }
    } catch (e) {
      debugPrint('Error fetching booking details: $e');
    }
  }

  Future<void> _cancelBooking() async {
    if (_isSaving) return;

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
                    color: const Color(0xFF6E4B3A)),
              ),
              const SizedBox(height: 8),
              Text(
                'This action cannot be undone.',
                textAlign: TextAlign.center,
                style: GoogleFonts.dosis(
                    fontWeight: FontWeight.w500,
                    fontSize: 16,
                    color: const Color(0xFF6E4B3A)),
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
                    color: const Color(0xFFDDC7A9)),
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
                    color: const Color(0xFFFFFFFF)),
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
                      offset: Offset(0, 2))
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
                          color: const Color(0xFF6E4B3A)),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      textCapitalization: TextCapitalization.sentences,
                      maxLines: 3,
                      onChanged: (value) {
                        setDialogState(() => reasonText = value);
                      },
                      decoration: InputDecoration(
                        hintText: 'Enter your reason for cancellation',
                        hintStyle: GoogleFonts.dosis(
                            fontSize: 14, color: const Color(0xFFAAAAAA)),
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
                          fontSize: 14, color: const Color(0xFF6E4B3A)),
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
                              color: const Color(0xFFFFFFFF)),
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
    if (_isSaving) return;

    final bookingId = widget.booking['id'];
    setState(() => _isSaving = true);
    try {
      await supabase.from('bookings').update({
        'status': 'Cancelled',
        'cancelled_reason': reasonText.trim(),
        'cancelled_at': DateTime.now().toUtc().toIso8601String(),
        'cancelled_by': 'Pawtner',
      }).eq('id', bookingId);

      _showToast('Booking cancelled.');
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      debugPrint('Error cancelling booking: $e');
      _showToast('Failed to cancel booking.');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _openChat() async {
    if (_isSaving) return;

    final booking = widget.booking;
    final currentUser = supabase.auth.currentUser;
    if (currentUser == null) {
      _showToast('Your session expired. Please log in again.');
      return;
    }

    final furrent = booking['furrents'] as Map<String, dynamic>?;
    if (furrent == null) return;
    final furrentId = furrent['id'];
    if (furrentId == null) return;

    setState(() => _isSaving = true);
    String? conversationId;
    try {
      final existing = await supabase
          .from('conversations')
          .select('id')
          .eq('furrent_id', furrentId)
          .eq('pawtner_id', currentUser.id)
          .maybeSingle();
      conversationId = existing?['id']?.toString();
    } catch (e) {
      debugPrint('Error opening chat: $e');
      _showToast('Failed to open chat.');
      return;
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }

    if (!mounted) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          conversationId: conversationId,
          otherUserId: furrentId,
          otherUserName: furrent['full_name'] ?? '',
          otherUserAvatar: furrent['profile_picture_url'] ?? '',
          currentUserType: 'pawtner',
          isDeletedAccount: false,
        ),
      ),
    );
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

  Future<void> _markAsMissed() async {
    if (_isSaving) return;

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
                'Are you sure you want to mark this booking as missed?',
                textAlign: TextAlign.center,
                style: GoogleFonts.dosis(
                    fontWeight: FontWeight.w600,
                    fontSize: 18,
                    color: const Color(0xFF6E4B3A)),
              ),
              const SizedBox(height: 8),
              Text(
                'This action cannot be undone.',
                textAlign: TextAlign.center,
                style: GoogleFonts.dosis(
                    fontWeight: FontWeight.w500,
                    fontSize: 16,
                    color: const Color(0xFF6E4B3A)),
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
                'Cancel',
                style: GoogleFonts.dosis(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                    color: const Color(0xFFDDC7A9)),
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
                    color: const Color(0xFFFFFFFF)),
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final reasonController = TextEditingController();

    final reasonSubmitted = await showDialog<bool>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: const Color(0xFFF8F8F8),
              borderRadius: BorderRadius.circular(12),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Why are you marking this booking as missed?',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.dosis(
                        fontWeight: FontWeight.w600,
                        fontSize: 18,
                        color: const Color(0xFF6E4B3A)),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: reasonController,
                    textCapitalization: TextCapitalization.sentences,
                    maxLines: 3,
                    decoration: InputDecoration(
                      hintText: 'Enter your reason',
                      hintStyle: GoogleFonts.dosis(
                          fontSize: 14, color: const Color(0xFFAAAAAA)),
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
                        fontSize: 14, color: const Color(0xFF6E4B3A)),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: 140,
                    height: 40,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF8B0000),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: () {
                        if (reasonController.text.trim().isEmpty) return;
                        Navigator.pop(context, true);
                      },
                      child: Text(
                        'Submit',
                        style: GoogleFonts.dosis(
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                            color: const Color(0xFFFFFFFF)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (reasonSubmitted != true || !mounted) return;

    final bookingId = widget.booking['id'];
    setState(() => _isSaving = true);

    try {
      await supabase.from('bookings').update({
        'status': 'Missed',
        'missed_reason': reasonController.text.trim(),
        'missed_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', bookingId);

      _showToast('Booking marked as missed.');
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      debugPrint('Error marking booking missed: $e');
      _showToast('Failed to mark booking as missed.');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _markAsDone() async {
    if (_isSaving) return;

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
                'Are you sure you want to mark this booking as done?',
                textAlign: TextAlign.center,
                style: GoogleFonts.dosis(
                    fontWeight: FontWeight.w600,
                    fontSize: 18,
                    color: const Color(0xFF6E4B3A)),
              ),
              const SizedBox(height: 8),
              Text(
                'This action cannot be undone.',
                textAlign: TextAlign.center,
                style: GoogleFonts.dosis(
                    fontWeight: FontWeight.w500,
                    fontSize: 16,
                    color: const Color(0xFF6E4B3A)),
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
                'Cancel',
                style: GoogleFonts.dosis(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                    color: const Color(0xFFDDC7A9)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 140,
            height: 40,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2E7D32),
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
                    color: const Color(0xFFFFFFFF)),
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final bookingId = widget.booking['id'];
    setState(() => _isSaving = true);

    try {
      await supabase.from('bookings').update({
        'status': 'Completed',
        'completed_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', bookingId);

      _showToast('Booking marked as completed.');
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      debugPrint('Error completing booking: $e');
      _showToast('Failed to complete booking.');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final booking = widget.booking;
    final pet = booking['pets'] as Map<String, dynamic>?;
    final service = booking['services'] as Map<String, dynamic>?;
    final furrent = booking['furrents'] as Map<String, dynamic>?;

    final wasRealFurrentAccount = booking['guest_name'] == null;
    final furrentAccountDeleted =
        wasRealFurrentAccount && booking['furrent_id'] == null;
    final displayFurrentName = (booking['furrent_name'] ??
            furrent?['full_name'] ??
            booking['guest_name'] ??
            '-') +
        (furrentAccountDeleted ? ' (Deleted User)' : '');
    final displayFurrentPetName =
        booking['pet_name'] ?? pet?['name'] ?? booking['guest_pet_name'] ?? '-';
    final displayServiceName =
        (booking['service_name'] ?? service?['service_name'] ?? '') +
            (booking['service_id'] == null ? ' (Deleted Service)' : '');

    DateTime? toPh(String? value) {
      final parsed = DateTime.tryParse(value ?? '');
      return parsed == null ? null : PhTime.fromUtc(parsed);
    }

    final scheduledStart = toPh(booking['scheduled_start']);

    final scheduledEnd = toPh(booking['scheduled_end']);

    final now = PhTime.now();
    bool canMarkDone = false;

    if (scheduledEnd != null) {
      final autoCompleteTime = scheduledEnd.add(const Duration(minutes: 30));

      canMarkDone =
          !now.isBefore(scheduledEnd) && now.isBefore(autoCompleteTime);
    }

    int stayDays = 0;
    if (scheduledStart != null && scheduledEnd != null) {
      stayDays = DateTime.utc(
              scheduledEnd.year, scheduledEnd.month, scheduledEnd.day)
          .difference(DateTime.utc(
              scheduledStart.year, scheduledStart.month, scheduledStart.day))
          .inDays;
    }
    final isBoarding = stayDays > 0;

    final subtype = (booking['chosen_service_subtype'] ?? '').toString();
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

    final dateTimeFormat = DateFormat('d MMM yy, h:mm a');
    final formattedSchedule =
        scheduledStart != null ? dateTimeFormat.format(scheduledStart) : '-';
    final formattedPickup =
        scheduledEnd != null ? dateTimeFormat.format(scheduledEnd) : '-';

    final cancelledAt = toPh(booking['cancelled_at']);
    final formattedCancelledAt = cancelledAt != null
        ? DateFormat('d MMM yy, h:mm a').format(cancelledAt)
        : '-';

    final completedAt = toPh(booking['completed_at']);
    final formattedCompletedAt = completedAt != null
        ? DateFormat('d MMM yy, h:mm a').format(completedAt)
        : '';

    final bookingRating = booking['rating'] ?? 0;
    final bookingComment = booking['review_comment'] ?? '-';

    final missedAt = toPh(booking['missed_at']);
    final formattedMissedAt = missedAt != null
        ? DateFormat('d MMM yy, h:mm a').format(missedAt)
        : '-';

    final price = booking['price'] ?? service?['price'] ?? 0;
    final earlyFee = booking['early_dropoff_fee'] as num?;
    final lateFee = booking['late_pickup_fee'] as num?;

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
    final total = (booking['total_price'] as num?) ??
        (isBoarding ? price * stayDays : price);

    String peso(num value) => '₱${NumberFormat('#,##0.##').format(value)}';

    Widget priceRow(String label, String value) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Text(
                label,
                style: GoogleFonts.dosis(
                  fontSize: 17,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF8C7A70),
                ).copyWith(fontFamilyFallback: const ['Roboto', 'Arial']),
              ),
              const Spacer(),
              Text(
                value,
                style: GoogleFonts.dosis(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF6E4B3A),
                ).copyWith(fontFamilyFallback: const ['Roboto', 'Arial']),
              ),
            ],
          ),
        );

    final status = (booking['status'] ?? 'Upcoming').toString();

    final isOngoing = status.toLowerCase() == 'upcoming' &&
        scheduledStart != null &&
        !now.isBefore(scheduledStart);
    final displayStatus = isOngoing ? 'Ongoing' : status;

    String summaryTitle = 'Service Details';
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
      bottomNavigationBar: status.toLowerCase() == 'upcoming'
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 50,
                            child: ElevatedButton(
                              onPressed: (canMarkDone && !_isSaving)
                                  ? _markAsMissed
                                  : null,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFFFFFFF),
                                disabledBackgroundColor:
                                    const Color(0xFFE0E0E0),
                                elevation: 0,
                                side: canMarkDone
                                    ? const BorderSide(
                                        color: Color(0xFF6E4B3A), width: 1.5)
                                    : BorderSide.none,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12)),
                              ),
                              child: Text(
                                'Mark as Missed',
                                style: GoogleFonts.dosis(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: canMarkDone
                                      ? const Color(0xFF6E4B3A)
                                      : const Color(0xFF9E9E9E),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SizedBox(
                            height: 50,
                            child: ElevatedButton(
                              onPressed: (canMarkDone && !_isSaving)
                                  ? _markAsDone
                                  : null,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF6E4B3A),
                                disabledBackgroundColor:
                                    const Color(0xFFE0E0E0),
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12)),
                              ),
                              child: Text(
                                'Mark as Done',
                                style: GoogleFonts.dosis(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: canMarkDone
                                      ? const Color(0xFFDDC7A9)
                                      : const Color(0xFF9E9E9E),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (!canMarkDone) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Available once the service ends',
                        style: GoogleFonts.dosis(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF8C7A70),
                        ),
                      ),
                    ],
                    if (!isOngoing) const SizedBox(height: 12),
                    if (!isOngoing)
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton(
                          onPressed: _isSaving ? null : _cancelBooking,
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
                      _showToast('Booking ID copied.');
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

              final isClosed = status.toLowerCase() == 'cancelled' ||
                  status.toLowerCase() == 'missed';
              final notes = (booking['notes'] ?? '').toString().trim();
              final address =
                  (booking['furrent_address'] ?? booking['guest_address'] ?? '')
                      .toString();
              final addressParts = address
                  .split(',')
                  .map((p) => p.trim())
                  .where((p) => p.isNotEmpty)
                  .toList();
              final displayAddress = addressParts.length >= 4
                  ? '${addressParts.first}, ${addressParts[addressParts.length - 3]}'
                  : address;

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
                        const SizedBox(height: 4),
                        infoRow(
                          'Service Type',
                          '${booking['chosen_service_subtype'] ?? service?['service_subtype'] ?? '-'}',
                        ),
                        if (isBoarding || isHalfDay) ...[
                          infoRow('Drop-off', formattedSchedule),
                          infoRow('Pick-up', formattedPickup),
                        ] else
                          infoRow('Schedule', formattedSchedule),
                        if (address.isNotEmpty)
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _openMap(address),
                            child: infoRow('Address', displayAddress),
                          ),
                      ],
                    ),
                  ),
                  if (status.toLowerCase() != 'upcoming') ...[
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
                        sectionTitle('Pet'),
                        infoRow('Type',
                            '${pet?['type'] ?? booking['guest_pet_type'] ?? '-'}'),
                        infoRow('Name', '$displayFurrentPetName'),
                        if (pet?['breed'] != null)
                          infoRow('Breed', '${pet?['breed']}'),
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
                        Row(
                          children: [
                            Expanded(child: sectionTitle('Furrent')),
                            if (booking['furrent_id'] != null &&
                                status.toLowerCase() == 'upcoming')
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: _isSaving ? null : _openChat,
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
                        infoRow('Name', '$displayFurrentName'),
                        Builder(builder: (context) {
                          final contact = (furrent?['contact_number'] ??
                                  booking['guest_contact_number'] ??
                                  '')
                              .toString()
                              .trim();
                          if (contact.isEmpty) {
                            return infoRow('Contact Number', '-');
                          }
                          return GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _callNumber(contact),
                            onLongPress: () async {
                              await Clipboard.setData(
                                  ClipboardData(text: contact));
                              _showToast('Contact number copied.');
                            },
                            child: infoRow('Contact Number', contact),
                          );
                        }),
                        infoRow('Booking Source',
                            '${booking['booking_source'] ?? '-'}'),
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
                          sectionTitle('Notes from Furrent'),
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
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (isBoarding) ...[
                            priceRow('Length of Stay',
                                '$stayDays ${stayDays == 1 ? 'day' : 'days'}'),
                            priceRow('Price per Day', peso(price)),
                            if (earlyFee != null && earlyFee > 0)
                              priceRow(earlyRateLabel, peso(earlyFee))
                            else if (earlyRateValue.isNotEmpty)
                              priceRow(earlyRateLabel, earlyRateValue),
                            if (lateFee != null && lateFee > 0)
                              priceRow(lateRateLabel, peso(lateFee))
                            else if (lateRateValue.isNotEmpty)
                              priceRow(lateRateLabel, lateRateValue),
                            const Padding(
                              padding: EdgeInsets.only(bottom: 8),
                              child:
                                  Divider(height: 1, color: Color(0xFFE0E0E0)),
                            ),
                          ],
                          if (isHalfDay) ...[
                            priceRow('Length of Stay', stayText),
                            priceRow('Price', peso(price)),
                            if (lateFee != null && lateFee > 0)
                              priceRow(lateRateLabel, peso(lateFee))
                            else if (lateRateValue.isNotEmpty)
                              priceRow(lateRateLabel, lateRateValue),
                            const Padding(
                              padding: EdgeInsets.only(bottom: 8),
                              child:
                                  Divider(height: 1, color: Color(0xFFE0E0E0)),
                            ),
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
                                peso(total),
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
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
