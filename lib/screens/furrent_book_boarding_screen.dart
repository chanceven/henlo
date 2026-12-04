import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../ph_time.dart';

class FurrentBookBoardingScreen extends StatefulWidget {
  final String pawtnerId;
  final String serviceId;
  final String petId;
  final String pawtnerName;
  final String? bookingId;

  const FurrentBookBoardingScreen({
    super.key,
    required this.pawtnerId,
    required this.serviceId,
    required this.petId,
    required this.pawtnerName,
    this.bookingId,
  });

  @override
  State<FurrentBookBoardingScreen> createState() =>
      _FurrentBookBoardingScreenState();
}

class _FurrentBookBoardingScreenState extends State<FurrentBookBoardingScreen> {
  static const _brown = Color(0xFF6E4B3A);
  static const _tan = Color(0xFFDDC7A9);
  static const _muted = Color(0xFF8C7A70);
  static const _disabledBg = Color(0xFFE0E0E0);
  static const _disabledText = Color(0xFF9E9E9E);

  final supabase = Supabase.instance.client;
  final TextEditingController notesController = TextEditingController();
  final _money = NumberFormat('#,##0.##');

  bool isLoading = true;
  bool isSaving = false;
  bool isLoadingSlots = false;
  int _slotsSeq = 0;

  // Service
  String serviceName = '';
  double servicePrice = 0;
  int serviceDurationMinutes = 1440;
  int maxBookingsPerSlot = 1;
  int? _checkInMin;
  int? _checkOutMin;
  String _earlyType = 'not_allowed';
  int? _earlyMin;
  double? _earlyAmount;
  String _lateType = 'none';
  double? _lateAmount;

  // Pawtner (full address; the screen shows street and city only)
  String pawtnerAddress = '';

  String _shortAddress(String fullAddress) {
    final parts = fullAddress
        .split(',')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    return parts.length >= 4
        ? '${parts.first}, ${parts[parts.length - 3]}'
        : fullAddress;
  }
  DateTime? _closedFrom;
  DateTime? _reopensOn;
  final Map<String, ({int open, int close})> _hours = {};

  String petName = '';
  final List<String> subtypeTabs = ['Pet Hotel', 'Home Boarding'];
  List<String> _availableSubtypes = [];
  String selectedSubtype = '';

  // Selection
  DateTime selectedDate = PhTime.today();
  DateTime? selectedEndDate;
  bool _startPicked = false;
  DateTime calendarMonth = PhTime.today();
  int? _dropoff;
  int? _pickup;

  List<({DateTime start, DateTime end})> _existing = [];

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    notesController.dispose();
    super.dispose();
  }

  void _showToast(String message, {bool floating = true}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: GoogleFonts.dosis(
            color: _tan,
            fontWeight: FontWeight.w500,
          ),
        ),
        backgroundColor: _brown,
        behavior: floating ? SnackBarBehavior.floating : null,
        margin: floating ? const EdgeInsets.fromLTRB(16, 0, 16, 80) : null,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  // "14:00:00" -> minutes since midnight
  int? _parseDbTime(dynamic value) {
    if (value == null) return null;
    final parts = value.toString().split(':');
    final h = int.tryParse(parts[0]);
    final m = parts.length > 1 ? int.tryParse(parts[1]) : 0;
    if (h == null || m == null) return null;
    return h * 60 + m;
  }

  String _fmtTime(int minutes) => DateFormat('h:mm a')
      .format(DateTime(2000, 1, 1, minutes ~/ 60, minutes % 60));

  String _peso(double amount) => '₱${_money.format(amount)}';

  DateTime _at(DateTime date, int minutes) =>
      DateTime(date.year, date.month, date.day, minutes ~/ 60, minutes % 60);

  bool _isClosedDay(DateTime d) {
    final day = DateUtils.dateOnly(d);
    return _closedFrom != null &&
        _reopensOn != null &&
        !day.isBefore(_closedFrom!) &&
        day.isBefore(_reopensOn!);
  }

  bool _hasClosureBetween(DateTime start, DateTime end) {
    var d = DateTime(start.year, start.month, start.day + 1);
    while (d.isBefore(end)) {
      if (_isClosedDay(d)) return true;
      d = DateTime(d.year, d.month, d.day + 1);
    }
    return false;
  }

  ({int open, int close})? _hoursFor(DateTime date) {
    const dayNames = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    return _hours[dayNames[date.weekday % 7]];
  }

  int get boardingDays {
    final end = selectedEndDate;
    if (end == null) return 0;
    return DateTime.utc(end.year, end.month, end.day)
        .difference(DateTime.utc(
            selectedDate.year, selectedDate.month, selectedDate.day))
        .inDays;
  }

  int _overlapCount(DateTime start, DateTime end) => _existing
      .where((b) => b.start.isBefore(end) && b.end.isAfter(start))
      .length;

  double _earlyFee(int dropoff) {
    if (_earlyType != 'fixed' || _checkInMin == null) return 0;
    return dropoff < _checkInMin! ? (_earlyAmount ?? 0) : 0;
  }

  bool get _isHalfDay => serviceDurationMinutes < 1440;

  // Overnight: the check-out time. Half-day: drop-off + duration.
  int? get _pickupDueMin => _isHalfDay
      ? (_dropoff != null ? _dropoff! + serviceDurationMinutes : null)
      : _checkOutMin;

  String get _durationText {
    final h = serviceDurationMinutes ~/ 60;
    final m = serviceDurationMinutes % 60;
    return [
      if (h > 0) '$h ${h == 1 ? 'hour' : 'hours'}',
      if (m > 0) '$m ${m == 1 ? 'minute' : 'minutes'}',
    ].join(' and ');
  }

  int _lateHours(int pickup) {
    final due = _pickupDueMin;
    if (due == null || pickup <= due) return 0;
    return (pickup - due + 59) ~/ 60;
  }

  double _lateFee(int pickup) {
    final hours = _lateHours(pickup);
    if (hours == 0) return 0;
    switch (_lateType) {
      case 'per_hour':
        return hours * (_lateAmount ?? 0);
      case 'half_day':
        return servicePrice * 0.5;
      case 'full_day':
        return servicePrice;
      case 'fixed':
        return _lateAmount ?? 0;
      default:
        return 0;
    }
  }

  String get _dropoffRule {
    final parts = <String>[];
    if (_checkInMin != null) parts.add('Check-in ${_fmtTime(_checkInMin!)}');
    if (_earlyMin != null && _earlyType == 'free') {
      parts.add('Early drop-off from ${_fmtTime(_earlyMin!)} (free)');
    } else if (_earlyMin != null && _earlyType == 'fixed') {
      parts.add('Early drop-off from ${_fmtTime(_earlyMin!)}: '
          '${_peso(_earlyAmount ?? 0)}');
    }
    return parts.join(' · ');
  }

  String get _pickupRule {
    final parts = <String>[];
    if (_isHalfDay) {
      parts.add('Pick-up within $_durationText of drop-off');
      if (_checkOutMin != null) {
        parts.add('Latest pick-up ${_fmtTime(_checkOutMin!)}');
      }
    } else if (_checkOutMin != null) {
      parts.add('Check-out ${_fmtTime(_checkOutMin!)}');
    }
    final rate = _isHalfDay ? 'price' : 'daily rate';
    if (_lateType == 'per_hour') {
      parts.add('Late pick-up: ${_peso(_lateAmount ?? 0)} per hour');
    } else if (_lateType == 'half_day') {
      parts.add('Late pick-up: 50% of the $rate');
    } else if (_lateType == 'full_day') {
      parts.add('Late pick-up: 100% of the $rate');
    } else if (_lateType == 'fixed') {
      parts.add('Late pick-up: ${_peso(_lateAmount ?? 0)} (Fixed Rate)');
    }
    return parts.join(' · ');
  }

  Future<void> _init() async {
    try {
      final service = await supabase
          .from('services')
          .select(
              'service_name, service_subtype, price, duration_minutes, max_bookings_per_slot, check_in_time, check_out_time, early_dropoff_type, early_dropoff_time, early_dropoff_amount, late_fee_type, late_fee_amount')
          .eq('id', widget.serviceId)
          .maybeSingle();

      if (!mounted) return;
      if (service == null) {
        _showToast('Service is no longer available.', floating: false);
        Navigator.pop(context);
        return;
      }

      final pawtner = await supabase
          .from('pawtners')
          .select('business_address, closed_from, reopens_on')
          .eq('id', widget.pawtnerId)
          .maybeSingle();

      final hours = await supabase
          .from('pawtner_hours')
          .select('day_of_week, is_open, open_time, close_time')
          .eq('pawtner_id', widget.pawtnerId);

      final pet = await supabase
          .from('pets')
          .select('name')
          .eq('id', widget.petId)
          .maybeSingle();

      final booking = widget.bookingId == null
          ? null
          : await supabase
              .from('bookings')
              .select(
                  'scheduled_start, scheduled_end, notes, chosen_service_subtype')
              .eq('id', widget.bookingId!)
              .maybeSingle();

      if (!mounted) return;
      if (widget.bookingId != null && booking == null) {
        _showToast('Booking not found.', floating: false);
        Navigator.pop(context);
        return;
      }
      setState(() {
        serviceName = service['service_name'] ?? '';
        servicePrice = (service['price'] ?? 0).toDouble();
        serviceDurationMinutes = (service['duration_minutes'] ?? 1440) as int;
        if (_isHalfDay) selectedEndDate = selectedDate;
        maxBookingsPerSlot = (service['max_bookings_per_slot'] ?? 1) as int;
        _checkInMin = _parseDbTime(service['check_in_time']);
        _checkOutMin = _parseDbTime(service['check_out_time']);
        _earlyType =
            (service['early_dropoff_type'] ?? 'not_allowed').toString();
        _earlyMin = _parseDbTime(service['early_dropoff_time']);
        _earlyAmount = (service['early_dropoff_amount'] as num?)?.toDouble();
        _lateType = (service['late_fee_type'] ?? 'none').toString();
        _lateAmount = (service['late_fee_amount'] as num?)?.toDouble();

        _availableSubtypes = (service['service_subtype'] ?? '')
            .toString()
            .split(',')
            .map((s) => s.trim().toLowerCase())
            .toList();
        selectedSubtype = subtypeTabs.firstWhere(
            (s) => _availableSubtypes.contains(s.toLowerCase()),
            orElse: () => subtypeTabs.first);

        pawtnerAddress = pawtner?['business_address'] as String? ?? '';
        _closedFrom =
            DateTime.tryParse(pawtner?['closed_from']?.toString() ?? '');
        _reopensOn =
            DateTime.tryParse(pawtner?['reopens_on']?.toString() ?? '');

        for (final row in hours) {
          final open = _parseDbTime(row['open_time']);
          final close = _parseDbTime(row['close_time']);
          if (row['is_open'] == true && open != null && close != null) {
            _hours[row['day_of_week'] as String] = (open: open, close: close);
          }
        }

        petName = pet?['name'] ?? '';

        if (booking != null) {
          final start =
              PhTime.fromUtc(DateTime.parse(booking['scheduled_start']));
          final end = PhTime.fromUtc(DateTime.parse(booking['scheduled_end']));
          selectedDate = DateUtils.dateOnly(start);
          selectedEndDate = DateUtils.dateOnly(end);
          calendarMonth = DateTime(start.year, start.month);
          _startPicked = true;
          _dropoff = start.hour * 60 + start.minute;
          _pickup = end.hour * 60 + end.minute;
          notesController.text = booking['notes'] as String? ?? '';
          final subtype = booking['chosen_service_subtype'] as String? ?? '';
          if (subtypeTabs.contains(subtype) &&
              _availableSubtypes.contains(subtype.toLowerCase())) {
            selectedSubtype = subtype;
          }
        }

        isLoading = false;
      });

      _loadBookings();
    } catch (e) {
      debugPrint('Error loading boarding details: $e');
      if (!mounted) return;
      _showToast('Failed to load service details.', floating: false);
      Navigator.pop(context);
    }
  }

  Future<void> _loadBookings() async {
    final seq = ++_slotsSeq;
    if (mounted) setState(() => isLoadingSlots = true);
    try {
      final lastDay = selectedEndDate ?? selectedDate;
      final from = PhTime.toUtc(selectedDate);
      final to =
          PhTime.toUtc(DateTime(lastDay.year, lastDay.month, lastDay.day + 1));

      var query = supabase
          .from('bookings')
          .select('scheduled_start, scheduled_end')
          .eq('pawtner_id', widget.pawtnerId)
          .eq('service_id', widget.serviceId)
          .neq('status', 'Cancelled');
      if (widget.bookingId != null) {
        query = query.neq('id', widget.bookingId!);
      }
      final rows = await query
          .lt('scheduled_start', to.toIso8601String())
          .gt('scheduled_end', from.toIso8601String());

      if (!mounted || seq != _slotsSeq) return;
      setState(() {
        _existing = (rows as List)
            .map((r) => (
                  start: PhTime.fromUtc(DateTime.parse(r['scheduled_start'])),
                  end: PhTime.fromUtc(DateTime.parse(r['scheduled_end'])),
                ))
            .toList();
        isLoadingSlots = false;
      });
    } catch (e) {
      debugPrint('Error loading boarding availability: $e');
      if (!mounted || seq != _slotsSeq) return;
      setState(() {
        _existing = [];
        isLoadingSlots = false;
      });
      _showToast('Failed to load available times.');
    }
  }

  // Half-day: the latest pick-up is Check-out, but never after closing.
  int _halfDayLatest(({int open, int close}) h) {
    final checkOut = _checkOutMin ?? h.close;
    return checkOut < h.close ? checkOut : h.close;
  }

  List<int> get _dropoffSlots {
    final h = _hoursFor(selectedDate);
    if (h == null || _isClosedDay(selectedDate)) return [];

    var start = _isHalfDay
        ? (_checkInMin ?? h.open)
        : (_earlyType != 'not_allowed' && _earlyMin != null)
            ? _earlyMin!
            : (_checkInMin ?? h.open);
    if (start < h.open) start = h.open;

    final now = PhTime.now();
    final end = selectedEndDate;
    final pickupAt =
        (end != null && _pickup != null) ? _at(end, _pickup!) : null;

    final slots = <int>[];
    for (var m = start; m < h.close; m += 60) {
      if (_isHalfDay && m + serviceDurationMinutes > _halfDayLatest(h)) {
        break;
      }
      final at = _at(selectedDate, m);
      if (!at.isAfter(now)) continue;
      final rangeEnd = _isHalfDay
          ? at.add(Duration(minutes: serviceDurationMinutes))
          : (pickupAt ?? at.add(const Duration(hours: 1)));
      if (_overlapCount(at, rangeEnd) < maxBookingsPerSlot) slots.add(m);
    }
    return slots;
  }

  List<int> get _pickupSlots {
    final end = selectedEndDate;
    if (end == null) return [];
    final h = _hoursFor(end);
    if (h == null || _isClosedDay(end)) return [];

    final dropoffAt = _dropoff != null ? _at(selectedDate, _dropoff!) : null;

    if (_isHalfDay) {
      if (dropoffAt == null) return [];
      final latest = _halfDayLatest(h);
      final halfDaySlots = <int>[];
      for (var m = _dropoff! + serviceDurationMinutes; m <= latest; m += 60) {
        if (_overlapCount(dropoffAt, _at(end, m)) < maxBookingsPerSlot) {
          halfDaySlots.add(m);
        }
      }
      return halfDaySlots;
    }

    final slots = <int>[];
    for (var m = h.open; m < h.close; m += 60) {
      final at = _at(end, m);
      final rangeStart = dropoffAt ?? at.subtract(const Duration(hours: 1));
      if (_overlapCount(rangeStart, at) < maxBookingsPerSlot) slots.add(m);
    }
    return slots;
  }

  void _onSelectDate(DateTime date) {
    if (date.isBefore(PhTime.today())) return;

    if (_isHalfDay) {
      setState(() {
        _startPicked = true;
        selectedDate = date;
        selectedEndDate = date;
        _dropoff = null;
        _pickup = null;
      });
    } else if (_startPicked &&
        selectedEndDate == null &&
        date.isAfter(selectedDate)) {
      if (_hasClosureBetween(selectedDate, date)) {
        _showToast(
            'The Pawtner is closed during part of this stay. Please choose other dates.');
        return;
      }
      setState(() {
        selectedEndDate = date;
        _pickup = null;
      });
    } else {
      setState(() {
        _startPicked = true;
        selectedDate = date;
        selectedEndDate = null;
        _dropoff = null;
        _pickup = null;
      });
    }

    _loadBookings();
  }

  Future<void> _book(int dropoff, int pickup) async {
    if (isSaving) return;
    final endDate = selectedEndDate;
    if (endDate == null) return;

    setState(() => isSaving = true);
    bool booked = false;
    try {
      final currentUser = supabase.auth.currentUser;
      if (currentUser == null) {
        _showToast('Your session expired. Please log in again.');
        return;
      }

      final furrentResponse = await supabase
          .from('furrents')
          .select('full_name')
          .eq('id', currentUser.id)
          .maybeSingle();
      final furrentName = furrentResponse?['full_name'] as String? ?? '';

      final scheduledStart = _at(selectedDate, dropoff);
      final scheduledEnd = _at(endDate, pickup);
      final days = boardingDays;
      final earlyFee = _earlyFee(dropoff);
      final lateHours = _lateHours(pickup);
      final lateFee = _lateFee(pickup);
      final total = servicePrice * (_isHalfDay ? 1 : days) + earlyFee + lateFee;

      if (!mounted) return;

      final confirm = await _showReviewModal(
        start: scheduledStart,
        end: scheduledEnd,
        days: days,
        earlyFee: earlyFee,
        lateHours: lateHours,
        lateFee: lateFee,
        total: total,
      );

      if (confirm != true || !mounted) return;

      if (!scheduledStart.isAfter(PhTime.now())) {
        _showToast(
            'Selected time has already passed. Please choose a later time.');
        return;
      }

      var conflictQuery = supabase
          .from('bookings')
          .select('id')
          .eq('pawtner_id', widget.pawtnerId)
          .eq('service_id', widget.serviceId)
          .neq('status', 'Cancelled');
      if (widget.bookingId != null) {
        conflictQuery = conflictQuery.neq('id', widget.bookingId!);
      }
      final conflictCheck = await conflictQuery
          .lt('scheduled_start', PhTime.toUtc(scheduledEnd).toIso8601String())
          .gt('scheduled_end', PhTime.toUtc(scheduledStart).toIso8601String());

      if (!mounted) return;
      if (conflictCheck.length >= maxBookingsPerSlot) {
        _showToast('Selected date/time is no longer available.');
        _loadBookings();
        return;
      }

      final notes = notesController.text.trim().isEmpty
          ? null
          : notesController.text.trim();

      if (widget.bookingId != null) {
        await supabase.from('bookings').update({
          'price': servicePrice,
          'early_dropoff_fee': earlyFee > 0 ? earlyFee : null,
          'late_pickup_fee': lateFee > 0 ? lateFee : null,
          'total_price': total,
          'scheduled_start': PhTime.toUtc(scheduledStart).toIso8601String(),
          'scheduled_end': PhTime.toUtc(scheduledEnd).toIso8601String(),
          'notes': notes,
          'chosen_service_subtype': selectedSubtype,
        }).eq('id', widget.bookingId!);
      } else {
        await supabase.from('bookings').insert({
          'furrent_id': currentUser.id,
          'pawtner_id': widget.pawtnerId,
          'service_id': widget.serviceId,
          'pet_id': widget.petId,
          'furrent_name': furrentName,
          'pawtner_name': widget.pawtnerName,
          'service_name': serviceName,
          'pet_name': petName,
          'price': servicePrice,
          'early_dropoff_fee': earlyFee > 0 ? earlyFee : null,
          'late_pickup_fee': lateFee > 0 ? lateFee : null,
          'total_price': total,
          'scheduled_start': PhTime.toUtc(scheduledStart).toIso8601String(),
          'scheduled_end': PhTime.toUtc(scheduledEnd).toIso8601String(),
          'furrent_address': null,
          'status': 'Upcoming',
          'booking_source': 'App',
          'notes': notes,
          'chosen_service_subtype': selectedSubtype,
        });
      }

      booked = true;
      _showToast(
        widget.bookingId != null
            ? 'Booking rescheduled.'
            : 'Booking successful.',
        floating: false,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      debugPrint('Error saving boarding booking: $e');
      _showToast(widget.bookingId != null
          ? 'Failed to reschedule. Please try again.'
          : 'Failed to create booking. Please try again.');
    } finally {
      if (mounted && !booked) setState(() => isSaving = false);
    }
  }

  Future<bool?> _showReviewModal({
    required DateTime start,
    required DateTime end,
    required int days,
    required double earlyFee,
    required int lateHours,
    required double lateFee,
    required double total,
  }) {
    TextStyle style(double size, FontWeight weight, {Color color = _brown}) =>
        GoogleFonts.dosis(fontSize: size, fontWeight: weight, color: color)
            .copyWith(fontFamilyFallback: const ['Roboto', 'Arial']);

    Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: style(17, FontWeight.w500, color: _muted)),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  style: style(17, FontWeight.w600),
                ),
              ),
            ],
          ),
        );

    Widget divider() => const Padding(
          padding: EdgeInsets.only(top: 12, bottom: 4),
          child: Divider(height: 1, color: Color(0xFFE0E0E0)),
        );

    Widget feeRow(String label, String value) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(label,
                    style: style(17, FontWeight.w500, color: _muted)),
              ),
              const SizedBox(width: 16),
              Text(value, style: style(17, FontWeight.w600)),
            ],
          ),
        );

    final dateFormat = DateFormat('d MMM yy');
    final dropoffText =
        '${dateFormat.format(start)}, ${_fmtTime(start.hour * 60 + start.minute)}';
    final pickupText =
        '${dateFormat.format(end)}, ${_fmtTime(end.hour * 60 + end.minute)}';

    final stayMinutes = end.difference(start).inMinutes;
    final stayHours = stayMinutes ~/ 60;
    final stayMins = stayMinutes % 60;
    final stayText = [
      if (stayHours > 0) '$stayHours ${stayHours == 1 ? 'hour' : 'hours'}',
      if (stayMins > 0) '$stayMins ${stayMins == 1 ? 'minute' : 'minutes'}',
    ].join(' and ');

    final rateBase = _isHalfDay ? 'Price' : 'Daily Rate';
    final lateLabel = switch (_lateType) {
      'per_hour' =>
        'Late Pick-up Fee (${_peso(_lateAmount ?? 0)} per Hour, $lateHours ${lateHours == 1 ? 'hr' : 'hrs'})',
      'fixed' => 'Late Pick-up Fee (Fixed Rate)',
      'half_day' => 'Late Pick-up Fee (50% of $rateBase)',
      'full_day' => 'Late Pick-up Fee (100% of $rateBase)',
      _ => 'Late Pick-up Fee',
    };

    return showDialog<bool>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Text('Review Booking',
                        style: style(22, FontWeight.w600)),
                  ),
                  const SizedBox(height: 20),
                  Text(serviceName, style: style(20, FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(widget.pawtnerName, style: style(17, FontWeight.w500)),
                  if (pawtnerAddress.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(_shortAddress(pawtnerAddress),
                        style: style(16, FontWeight.w500, color: _muted)),
                  ],
                  divider(),
                  row('Pet', petName),
                  row('Drop-off', dropoffText),
                  row('Pick-up', pickupText),
                  divider(),
                  if (_isHalfDay) ...[
                    row('Length of Stay', stayText),
                    row('Price', _peso(servicePrice)),
                  ] else ...[
                    row('Length of Stay',
                        '$days ${days == 1 ? 'day' : 'days'}'),
                    row('Price per Day', _peso(servicePrice)),
                  ],
                  if (earlyFee > 0)
                    feeRow('Early Drop-off Fee (Fixed Rate)', _peso(earlyFee)),
                  if (lateFee > 0) feeRow(lateLabel, _peso(lateFee)),
                  divider(),
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child:
                              Text('Total', style: style(20, FontWeight.w700)),
                        ),
                        Text(_peso(total), style: style(20, FontWeight.w700)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Payments are made directly to the Pawtner. Henlo does not handle payments and is not responsible for any payment issues or disputes between Furrents and Pawtners.',
                    style: GoogleFonts.dosis(
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      color: _disabledText,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 140,
                        height: 40,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF8B0000),
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () => Navigator.pop(context, false),
                          child: Text(
                            'Cancel',
                            style: GoogleFonts.dosis(
                              color: const Color(0xFFF8F8F8),
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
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
                            backgroundColor: _brown,
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () => Navigator.pop(context, true),
                          child: Text(
                            'Confirm',
                            style: GoogleFonts.dosis(
                              color: _tan,
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(String text) => Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Text(
          text,
          style: GoogleFonts.dosis(
            color: _brown,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  Widget _ruleText(String text, {String? bold}) {
    if (text.isEmpty) return const SizedBox.shrink();
    final base = GoogleFonts.dosis(
      color: _muted,
      fontSize: 16,
      fontWeight: FontWeight.w500,
    ).copyWith(fontFamilyFallback: const ['Roboto', 'Arial']);
    final index = bold == null ? -1 : text.indexOf(bold);
    return Padding(
      padding: const EdgeInsets.only(left: 8, top: 4),
      child: index < 0
          ? Text(text, style: base)
          : Text.rich(
              TextSpan(
                style: base,
                children: [
                  TextSpan(text: text.substring(0, index)),
                  TextSpan(
                    text: bold,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(text: text.substring(index + bold!.length)),
                ],
              ),
            ),
    );
  }

  Widget _buildSubtypeTabs() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: subtypeTabs.map((tab) {
            final isSelected = selectedSubtype == tab;
            final isDisabled = !_availableSubtypes.contains(tab.toLowerCase());
            return Expanded(
              child: GestureDetector(
                onTap: isDisabled
                    ? null
                    : () => setState(() => selectedSubtype = tab),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(
                    color: isDisabled
                        ? _disabledBg
                        : isSelected
                            ? _brown
                            : const Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDisabled ? _disabledText : _brown,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    tab,
                    style: GoogleFonts.dosis(
                      fontWeight: FontWeight.w600,
                      color: isDisabled
                          ? _disabledText
                          : isSelected
                              ? _tan
                              : _brown,
                      fontSize: 17,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            pawtnerAddress.isNotEmpty
                ? 'Location: ${_shortAddress(pawtnerAddress)}'
                : 'Location not provided',
            style: GoogleFonts.dosis(
              color: _brown,
              fontSize: 17,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCalendar() {
    final firstOfMonth = DateTime(calendarMonth.year, calendarMonth.month, 1);
    final startingWeekday = firstOfMonth.weekday % 7;
    final daysInMonth =
        DateTime(calendarMonth.year, calendarMonth.month + 1, 0).day;
    final today = PhTime.today();

    final dayWidgets = <Widget>[];
    for (int i = 0; i < startingWeekday; i++) {
      dayWidgets.add(Container());
    }

    for (int day = 1; day <= daysInMonth; day++) {
      final current = DateTime(calendarMonth.year, calendarMonth.month, day);
      final isPast = current.isBefore(today) || _isClosedDay(current);
      final isStart = DateUtils.isSameDay(current, selectedDate);
      final isEnd = selectedEndDate != null &&
          DateUtils.isSameDay(current, selectedEndDate);
      final isInRange = selectedEndDate != null &&
          current.isAfter(selectedDate) &&
          current.isBefore(selectedEndDate!);

      dayWidgets.add(
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: isPast ? null : () => _onSelectDate(current),
          child: Container(
            width: double.infinity,
            height: double.infinity,
            alignment: Alignment.center,
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: isStart || isEnd
                  ? const BoxDecoration(
                      color: _brown,
                      shape: BoxShape.circle,
                    )
                  : isInRange
                      ? BoxDecoration(
                          color: _brown.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                        )
                      : null,
              child: Text(
                '$day',
                style: GoogleFonts.dosis(
                  fontSize: 17,
                  color: isPast
                      ? _disabledText
                      : (isStart || isEnd ? const Color(0xFFFFFFFF) : _brown),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      );
    }

    while (dayWidgets.length % 7 != 0) {
      dayWidgets.add(Container());
    }

    final rows = <TableRow>[
      TableRow(
        children: ['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa']
            .map((d) => Container(
                  height: 40,
                  alignment: Alignment.center,
                  child: Text(
                    d,
                    style: GoogleFonts.dosis(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: _brown,
                    ),
                  ),
                ))
            .toList(),
      ),
    ];

    for (int i = 0; i < dayWidgets.length; i += 7) {
      rows.add(TableRow(
        children: dayWidgets
            .sublist(i, i + 7)
            .map((w) => Container(
                  height: 40,
                  alignment: Alignment.center,
                  child: w,
                ))
            .toList(),
      ));
    }

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        border: Border.all(color: _brown),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Row(
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    final now = PhTime.now();
                    final currentMonth = DateTime(now.year, now.month, 1);
                    final prevMonth = DateTime(
                        calendarMonth.year, calendarMonth.month - 1, 1);
                    if (prevMonth.isBefore(currentMonth)) return;
                    setState(() => calendarMonth = prevMonth);
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      '<',
                      style: GoogleFonts.dosis(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: _brown,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      DateFormat('MMMM y').format(calendarMonth),
                      style: GoogleFonts.dosis(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: _brown,
                      ),
                    ),
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    setState(() {
                      calendarMonth = DateTime(
                          calendarMonth.year, calendarMonth.month + 1, 1);
                    });
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      '>',
                      style: GoogleFonts.dosis(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: _brown,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Table(
            defaultColumnWidth: const FlexColumnWidth(),
            children: rows,
          ),
        ],
      ),
    );
  }

  Widget _buildSlotGrid({
    required List<int> slots,
    required int? selected,
    required ValueChanged<int> onSelect,
    String emptyText = 'No available slots',
  }) {
    if (isLoadingSlots) {
      return const SizedBox(
        height: 50,
        child: Center(child: CircularProgressIndicator(color: _brown)),
      );
    }
    if (slots.isEmpty) {
      return SizedBox(
        height: 50,
        child: Center(
          child: Text(
            emptyText,
            textAlign: TextAlign.center,
            style: GoogleFonts.dosis(
              color: _brown,
              fontSize: 17,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 275),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 3,
            ),
            itemCount: slots.length,
            itemBuilder: (context, index) {
              final minutes = slots[index];
              final isSelected = selected == minutes;
              return GestureDetector(
                onTap: () => onSelect(minutes),
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isSelected ? _brown : null,
                    border: Border.all(color: _brown),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _fmtTime(minutes),
                    style: GoogleFonts.dosis(
                      color: isSelected ? const Color(0xFFFFFFFF) : _brown,
                      fontWeight: FontWeight.w600,
                      fontSize: 17,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dropoffSlots = isLoading ? <int>[] : _dropoffSlots;
    final pickupSlots = isLoading ? <int>[] : _pickupSlots;
    final dropoff = dropoffSlots.contains(_dropoff) ? _dropoff : null;
    final pickup = pickupSlots.contains(_pickup) ? _pickup : null;

    final canBook = !isLoading &&
        !isLoadingSlots &&
        !isSaving &&
        selectedEndDate != null &&
        dropoff != null &&
        pickup != null &&
        selectedSubtype.isNotEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F8F8),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: _brown),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.bookingId != null
              ? 'Reschedule Appointment'
              : 'Book Appointment',
          style: GoogleFonts.dosis(
            fontSize: 24,
            fontWeight: FontWeight.w600,
            color: _brown,
          ),
        ),
        centerTitle: true,
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _brown,
                disabledBackgroundColor: _disabledBg,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: canBook ? () => _book(dropoff, pickup) : null,
              child: isSaving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        valueColor: AlwaysStoppedAnimation<Color>(_tan),
                      ),
                    )
                  : Text(
                      widget.bookingId != null ? 'Reschedule' : 'Book Now',
                      style: GoogleFonts.dosis(
                        color: canBook ? _tan : _disabledText,
                        fontWeight: FontWeight.w600,
                        fontSize: 18,
                      ),
                    ),
            ),
          ),
        ),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: _brown))
          : SafeArea(
              child: GestureDetector(
                onTap: () => FocusScope.of(context).unfocus(),
                behavior: HitTestBehavior.opaque,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildSubtypeTabs(),
                      const SizedBox(height: 16),
                      _sectionLabel(_isHalfDay
                          ? 'Select Date'
                          : 'Select Drop-off and Pick-up Dates'),
                      const SizedBox(height: 8),
                      _buildCalendar(),
                      const SizedBox(height: 16),
                      _sectionLabel('Drop-off Time'),
                      _ruleText(_dropoffRule),
                      const SizedBox(height: 8),
                      _buildSlotGrid(
                        slots: dropoffSlots,
                        selected: dropoff,
                        onSelect: (m) => setState(() => _dropoff = m),
                      ),
                      const SizedBox(height: 16),
                      _sectionLabel('Pick-up Time'),
                      _ruleText(_pickupRule,
                          bold: _isHalfDay ? _durationText : null),
                      const SizedBox(height: 8),
                      _buildSlotGrid(
                        slots: pickupSlots,
                        selected: pickup,
                        onSelect: (m) => setState(() => _pickup = m),
                        emptyText: _isHalfDay
                            ? (dropoff == null
                                ? 'Select a drop-off time first'
                                : 'No available slots')
                            : (selectedEndDate == null
                                ? 'Select a pick-up date first'
                                : 'No available slots'),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: notesController,
                        textCapitalization: TextCapitalization.sentences,
                        style: GoogleFonts.dosis(color: _brown, fontSize: 17),
                        decoration: InputDecoration(
                          hintText: 'Notes to Pawtner',
                          hintStyle: GoogleFonts.dosis(
                            color: const Color(0xFFBDBDBD),
                            fontSize: 17,
                            fontWeight: FontWeight.w400,
                          ),
                          filled: true,
                          fillColor: const Color(0xFFFFFFFF),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: _brown),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: _brown, width: 1.5),
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        maxLines: 3,
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
