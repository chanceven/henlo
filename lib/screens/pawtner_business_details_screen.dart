import '../places_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'time_segment_input.dart';

class PawtnerBusinessDetailsScreen extends StatefulWidget {
  final Map<String, dynamic> pawtnerData;
  final Function(Map<String, dynamic>) onProfileUpdated;

  const PawtnerBusinessDetailsScreen({
    super.key,
    required this.pawtnerData,
    required this.onProfileUpdated,
  });

  @override
  State<PawtnerBusinessDetailsScreen> createState() =>
      _PawtnerBusinessDetailsScreenState();
}

class _PawtnerBusinessDetailsScreenState
    extends State<PawtnerBusinessDetailsScreen> {
  final supabase = Supabase.instance.client;

  late Map<String, dynamic> pawtner;
  bool isLoading = true;
  bool _isSaving = false;

  final TextEditingController businessNameController = TextEditingController();
  final TextEditingController serviceTypeController = TextEditingController();
  final TextEditingController businessTypeController = TextEditingController();
  final TextEditingController locationController = TextEditingController();
  final TextEditingController availableAreasController =
      TextEditingController();

  // Full address saved to the database; the field shows street and city only.
  String _businessAddress = '';
  String? _city;
  num? _lat;
  num? _lng;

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

  String? businessPermitName;
  String? governmentIdName;

  bool get _verificationInProgress =>
      pawtner['verified'] != true &&
      pawtner['rejected_at'] == null &&
      pawtner['revoked_at'] == null &&
      (pawtner['business_permit_url']?.toString() ?? '').isNotEmpty &&
      (pawtner['govt_id_url']?.toString() ?? '').isNotEmpty;

  bool get _isRejected =>
      pawtner['verified'] != true && pawtner['rejected_at'] != null;

  bool get _permitWasRejected {
    final neither = pawtner['permit_rejected'] != true &&
        pawtner['govt_id_rejected'] != true;
    return neither || pawtner['permit_rejected'] == true;
  }

  bool get _govtIdWasRejected {
    final neither = pawtner['permit_rejected'] != true &&
        pawtner['govt_id_rejected'] != true;
    return neither || pawtner['govt_id_rejected'] == true;
  }

  bool get _permitLocked =>
      _verificationInProgress || (_isRejected && !_permitWasRejected);

  bool get _govtIdLocked =>
      _verificationInProgress || (_isRejected && !_govtIdWasRejected);

  // Same width as the value text: screen − page padding (32) − label (130)
  // − icon and its gap (28).
  double get _dropdownWidth =>
      MediaQuery.of(context).size.width - 32 - 130 - 28;

  bool dropdownOpenServiceType = false;
  bool dropdownOpenBusinessType = false;
  bool dropdownOpenAvailableAreas = false;

  OverlayEntry? _dropdownOverlay;
  final LayerLink _businessTypeLink = LayerLink();
  final LayerLink _serviceTypeLink = LayerLink();
  final LayerLink _availableAreasLink = LayerLink();

  final List<String> serviceOptions = ["Grooming", "Boarding", "Training"];
  final List<String> businessTypeOptions = ["Home", "Shop"];
  List<String> selectedServices = [];
  List<String> selectedBusinessTypes = [];
  List<String> selectedAreas = [];

  final List<String> metroManilaCities = [
    'Caloocan',
    'Las Piñas',
    'Makati',
    'Malabon',
    'Mandaluyong',
    'Manila',
    'Marikina',
    'Muntinlupa',
    'Navotas',
    'Parañaque',
    'Pasay',
    'Pasig',
    'Quezon City',
    'San Juan',
    'Taguig',
    'Valenzuela'
  ];

  @override
  void initState() {
    super.initState();
    pawtner = widget.pawtnerData;
    loadData();
    _loadStoreHours();
  }

  static const List<String> _days = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  final Map<String, Map<String, dynamic>> _hours = {
    for (final d in _days)
      d: {'open': '9:00 AM', 'close': '7:00 PM', 'enabled': true},
  };
  bool _hoursLoaded = false;

  Future<void> _loadStoreHours() async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      if (mounted) setState(() => _hoursLoaded = true);
      return;
    }

    try {
      final rows = await supabase
          .from('pawtner_hours')
          .select()
          .eq('pawtner_id', user.id);

      if (!mounted) return;
      setState(() {
        for (final row in rows as List) {
          final day = row['day_of_week']?.toString();
          if (day == null || !_hours.containsKey(day)) continue;
          _hours[day] = {
            'open': _dbToDisplay(row['open_time']?.toString(), '9:00 AM'),
            'close': _dbToDisplay(row['close_time']?.toString(), '7:00 PM'),
            'enabled': row['is_open'] == true,
          };
        }
        _hoursLoaded = true;
      });
    } catch (e) {
      debugPrint('Error loading store hours: $e');
      if (mounted) setState(() => _hoursLoaded = true);
    }
  }

  // "09:00:00" -> "9:00 AM"
  String _dbToDisplay(String? dbTime, String fallback) {
    if (dbTime == null || dbTime.isEmpty) return fallback;
    final parts = dbTime.split(':');
    if (parts.length < 2) return fallback;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return fallback;
    final period = h >= 12 ? 'PM' : 'AM';
    final hour12 = h % 12 == 0 ? 12 : h % 12;
    return '$hour12:${m.toString().padLeft(2, '0')} $period';
  }

  // "9:00 AM" -> minutes since midnight
  int _toMinutes(String display) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)$', caseSensitive: false)
        .firstMatch(display.trim());
    if (match == null) return 0;
    var h = int.parse(match.group(1)!);
    final m = int.parse(match.group(2)!);
    final pm = match.group(3)!.toUpperCase() == 'PM';
    if (h == 12) h = 0;
    if (pm) h += 12;
    return h * 60 + m;
  }

  // "9:00 AM" -> "09:00:00"
  String _displayToDb(String display) {
    final total = _toMinutes(display);
    final h = (total ~/ 60).toString().padLeft(2, '0');
    final m = (total % 60).toString().padLeft(2, '0');
    return '$h:$m:00';
  }

  bool _tempClosed = false;
  DateTime? _closedFrom;
  DateTime? _reopensOn;

  // DateTime -> "Dec 24, 2026"
  String _formatDate(DateTime d) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[d.month - 1]} ${d.day}, ${d.year}';
  }

  // DateTime -> "2026-12-24"
  String _dateToDb(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  DateTime _calendarMonth = DateTime.now();

  Future<void> _pickClosureDate(bool isFrom) async {
    FocusScope.of(context).unfocus();
    final base =
        (isFrom ? _closedFrom : (_reopensOn ?? _closedFrom)) ?? DateTime.now();
    _calendarMonth = DateTime(base.year, base.month, 1);

    final picked = await showDialog<DateTime>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: const Color(0xFFF8F8F8),
        surfaceTintColor: const Color(0x00000000),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: StatefulBuilder(
            builder: (context, setDialogState) =>
                _buildClosureCalendar(isFrom, setDialogState, dialogContext),
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;

    setState(() {
      if (isFrom) {
        _closedFrom = picked;
        if (_reopensOn != null && !_reopensOn!.isAfter(picked)) {
          _reopensOn = null;
        }
      } else {
        _reopensOn = picked;
      }
    });

    if (isFrom && _reopensOn == null) {
      await _pickClosureDate(false);
    }
  }

  Widget _buildClosureCalendar(
    bool isFrom,
    StateSetter setDialogState,
    BuildContext dialogContext,
  ) {
    const monthNames = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];

    final today = DateUtils.dateOnly(DateTime.now());
    final firstSelectable =
        isFrom ? today : (_closedFrom ?? today).add(const Duration(days: 1));

    final firstOfMonth = DateTime(_calendarMonth.year, _calendarMonth.month, 1);
    final startingWeekday = firstOfMonth.weekday % 7;
    final daysInMonth =
        DateTime(_calendarMonth.year, _calendarMonth.month + 1, 0).day;

    final dayWidgets = <Widget>[];

    for (int i = 0; i < startingWeekday; i++) {
      dayWidgets.add(Container());
    }

    for (int day = 1; day <= daysInMonth; day++) {
      final current = DateTime(_calendarMonth.year, _calendarMonth.month, day);
      final isDisabled = current.isBefore(firstSelectable);
      final isStart =
          _closedFrom != null && DateUtils.isSameDay(_closedFrom!, current);
      final isEnd =
          _reopensOn != null && DateUtils.isSameDay(_reopensOn!, current);
      final isInRange = _closedFrom != null &&
          _reopensOn != null &&
          current.isAfter(_closedFrom!) &&
          current.isBefore(_reopensOn!);

      dayWidgets.add(
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap:
              isDisabled ? null : () => Navigator.pop(dialogContext, current),
          child: Container(
            width: double.infinity,
            height: double.infinity,
            alignment: Alignment.center,
            child: Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: isStart || isEnd
                  ? const BoxDecoration(
                      color: Color(0xFF6E4B3A),
                      shape: BoxShape.circle,
                    )
                  : isInRange
                      ? const BoxDecoration(
                          color: Color(0x336E4B3A),
                          shape: BoxShape.circle,
                        )
                      : null,
              child: Text(
                '$day',
                style: GoogleFonts.dosis(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: isStart || isEnd
                      ? const Color(0xFFFFFFFF)
                      : isDisabled
                          ? const Color(0xFF9E9E9E)
                          : const Color(0xFF6E4B3A),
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
                  height: 44,
                  alignment: Alignment.center,
                  child: Text(
                    d,
                    style: GoogleFonts.dosis(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF6E4B3A),
                    ),
                  ),
                ))
            .toList(),
      ),
    ];

    for (int i = 0; i < dayWidgets.length; i += 7) {
      rows.add(TableRow(
        children: dayWidgets.sublist(i, i + 7).map((w) {
          return Container(
            height: 44,
            alignment: Alignment.center,
            child: w,
          );
        }).toList(),
      ));
    }

    return Container(
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Row(
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    final currentMonth = DateTime(today.year, today.month, 1);
                    final prevMonth = DateTime(
                        _calendarMonth.year, _calendarMonth.month - 1, 1);
                    if (prevMonth.isBefore(currentMonth)) return;
                    setDialogState(() => _calendarMonth = prevMonth);
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      '<',
                      style: GoogleFonts.dosis(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF6E4B3A),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      '${monthNames[_calendarMonth.month - 1]} ${_calendarMonth.year}',
                      style: GoogleFonts.dosis(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF6E4B3A),
                      ),
                    ),
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    setDialogState(() {
                      _calendarMonth = DateTime(
                          _calendarMonth.year, _calendarMonth.month + 1, 1);
                    });
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      '>',
                      style: GoogleFonts.dosis(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF6E4B3A),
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

  Widget _closureDateLine(String label, DateTime? date, VoidCallback onTap) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            SizedBox(
              width: 130,
              child: Text(
                label,
                style: GoogleFonts.dosis(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF6E4B3A),
                ),
              ),
            ),
            Expanded(
              child: Text(
                date == null ? 'Select date' : _formatDate(date),
                style: GoogleFonts.dosis(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: date == null
                      ? const Color(0xFFBDBDBD)
                      : const Color(0xFF6E4B3A),
                ),
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              Icons.calendar_today_outlined,
              size: 20,
              color: Color(0xFF6E4B3A),
            ),
          ],
        ),
      ),
    );
  }

  Future<bool> _confirmCancelClosureBookings(int count) async {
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
                count == 1
                    ? 'You have 1 booking during this closure.'
                    : 'You have $count bookings during this closure.',
                textAlign: TextAlign.center,
                style: GoogleFonts.dosis(
                    fontWeight: FontWeight.w600,
                    fontSize: 18,
                    color: const Color(0xFF6E4B3A)),
              ),
              const SizedBox(height: 8),
              Text(
                count == 1
                    ? 'It will be cancelled. This action cannot be undone.'
                    : 'They will be cancelled. This action cannot be undone.',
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
                'Go Back',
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
                count == 1 ? 'Cancel Booking' : 'Cancel Bookings',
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
    return confirmed == true;
  }

  final FocusNode _businessNameFocus = FocusNode();

  @override
  void dispose() {
    _businessNameFocus.dispose();
    _dropdownOverlay?.remove();
    _dropdownOverlay = null;
    businessNameController.dispose();
    serviceTypeController.dispose();
    businessTypeController.dispose();
    locationController.dispose();
    availableAreasController.dispose();
    super.dispose();
  }

  void _toggleBusinessTypeDropdown() {
    _dropdownOverlay?.remove();
    _dropdownOverlay = null;

    if (dropdownOpenBusinessType) {
      setState(() => dropdownOpenBusinessType = false);
      return;
    }

    setState(() => dropdownOpenBusinessType = true);

    _dropdownOverlay = OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () {
                _dropdownOverlay?.remove();
                _dropdownOverlay = null;
                setState(() => dropdownOpenBusinessType = false);
              },
            ),
          ),
          CompositedTransformFollower(
            link: _businessTypeLink,
            showWhenUnlinked: false,
            targetAnchor: Alignment.bottomLeft,
            offset: const Offset(130, 4),
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: _dropdownWidth,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFFFF),
                  border: Border.all(color: const Color(0xFFE6E6E6)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: businessTypeOptions.map((s) {
                    final selected = selectedBusinessTypes.contains(s);

                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          if (!selected) {
                            selectedBusinessTypes.add(s);
                          } else {
                            selectedBusinessTypes.remove(s);
                          }

                          businessTypeController.text =
                              selectedBusinessTypes.join(", ");
                        });

                        _dropdownOverlay?.markNeedsBuild();
                      },
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        color: selected
                            ? const Color(0xFF6E4B3A).withValues(alpha: 0.2)
                            : Colors.transparent,
                        child: Text(
                          s,
                          style: GoogleFonts.dosis(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF6E4B3A),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    Overlay.of(context).insert(_dropdownOverlay!);
  }

  void _toggleServiceTypeDropdown() {
    _dropdownOverlay?.remove();
    _dropdownOverlay = null;

    if (dropdownOpenServiceType) {
      setState(() => dropdownOpenServiceType = false);
      return;
    }

    setState(() => dropdownOpenServiceType = true);

    _dropdownOverlay = OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () {
                _dropdownOverlay?.remove();
                _dropdownOverlay = null;
                setState(() => dropdownOpenServiceType = false);
              },
            ),
          ),
          CompositedTransformFollower(
            link: _serviceTypeLink,
            showWhenUnlinked: false,
            targetAnchor: Alignment.bottomLeft,
            offset: const Offset(130, 4),
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: _dropdownWidth,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFFFF),
                  border: Border.all(color: const Color(0xFFE6E6E6)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: serviceOptions.map((s) {
                    final selected = selectedServices.contains(s);

                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          if (!selected) {
                            selectedServices.add(s);
                          } else {
                            selectedServices.remove(s);
                          }

                          serviceTypeController.text =
                              selectedServices.join(", ");
                        });

                        _dropdownOverlay?.markNeedsBuild();
                      },
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        color: selected
                            ? const Color(0xFF6E4B3A).withValues(alpha: 0.2)
                            : Colors.transparent,
                        child: Text(
                          s,
                          style: GoogleFonts.dosis(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF6E4B3A),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    Overlay.of(context).insert(_dropdownOverlay!);
  }

  void _toggleAvailableAreasDropdown() {
    _dropdownOverlay?.remove();
    _dropdownOverlay = null;

    if (dropdownOpenAvailableAreas) {
      setState(() => dropdownOpenAvailableAreas = false);
      return;
    }

    setState(() => dropdownOpenAvailableAreas = true);

    _dropdownOverlay = OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () {
                _dropdownOverlay?.remove();
                _dropdownOverlay = null;
                setState(() => dropdownOpenAvailableAreas = false);
              },
            ),
          ),
          CompositedTransformFollower(
            link: _availableAreasLink,
            showWhenUnlinked: false,
            targetAnchor: Alignment.bottomLeft,
            offset: const Offset(130, 4),
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: _dropdownWidth,
                constraints: const BoxConstraints(maxHeight: 300),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFFFF),
                  border: Border.all(color: const Color(0xFFE6E6E6)),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: metroManilaCities.map((area) {
                      final selected = selectedAreas.contains(area);

                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            if (!selected) {
                              selectedAreas.add(area);
                            } else {
                              selectedAreas.remove(area);
                            }

                            availableAreasController.text =
                                selectedAreas.join(", ");
                          });

                          _dropdownOverlay?.markNeedsBuild();
                        },
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          color: selected
                              ? const Color(0xFF6E4B3A).withValues(alpha: 0.2)
                              : Colors.transparent,
                          child: Text(
                            area,
                            style: GoogleFonts.dosis(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: const Color(0xFF6E4B3A),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    Overlay.of(context).insert(_dropdownOverlay!);
  }

  void loadData() {
    businessNameController.text = pawtner['business_name']?.toString() ?? '';
    _businessAddress = pawtner['business_address']?.toString() ?? '';
    locationController.text = _shortAddress(_businessAddress);
    _city = pawtner['city']?.toString();
    _lat = pawtner['location_lat'] as num?;
    _lng = pawtner['location_long'] as num?;

    // Service Type
    final dbServices = pawtner['service_type']?.toString() ?? '';
    selectedServices =
        dbServices.split(", ").where((s) => s.isNotEmpty).toList();
    serviceTypeController.text = selectedServices.join(", ");

    // Business Type
    final dbBusinessType = pawtner['business_type']?.toString() ?? '';
    selectedBusinessTypes =
        dbBusinessType.split(", ").where((s) => s.isNotEmpty).toList();
    businessTypeController.text = selectedBusinessTypes.join(", ");

    // Available Areas
    final dbAreas = pawtner['available_areas']?.toString() ?? '';
    selectedAreas = dbAreas.split(", ").where((s) => s.isNotEmpty).toList();
    availableAreasController.text = selectedAreas.join(", ");

    // Temporary Closure
    _closedFrom = DateTime.tryParse(pawtner['closed_from']?.toString() ?? '');
    _reopensOn = DateTime.tryParse(pawtner['reopens_on']?.toString() ?? '');
    _tempClosed = _closedFrom != null && _reopensOn != null;

    businessPermitName =
        pawtner['business_permit_url']?.toString().split('/').last;
    governmentIdName = pawtner['govt_id_url']?.toString().split('/').last;

    setState(() => isLoading = false);
  }

  void _showToast(String message, {bool isError = true}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: GoogleFonts.dosis(
            color: const Color(0xFFDDC7A9),
          ),
        ),
        backgroundColor: const Color(0xFF6E4B3A),
      ),
    );
  }

  Future<String?> _uploadBytesToStorage({
    required String bucket,
    required String remotePath,
    required Uint8List bytes,
    required String contentType,
  }) async {
    try {
      await supabase.storage.from(bucket).uploadBinary(
            remotePath,
            bytes,
            fileOptions: FileOptions(
              cacheControl: '3600',
              upsert: true,
              contentType: contentType,
            ),
          );
      final publicUrl = supabase.storage.from(bucket).getPublicUrl(remotePath);
      return publicUrl;
    } catch (e) {
      debugPrint('Supabase upload error: $e');
      return null;
    }
  }

  Future<void> _chooseAndUploadFile(String type) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFE0E0E0),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.folder, color: Color(0xFF6E4B3A)),
              title: Text('Select a file',
                  style: GoogleFonts.dosis(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF6E4B3A))),
              onTap: () => Navigator.pop(sheetContext, 'file'),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt, color: Color(0xFF6E4B3A)),
              title: Text('Take a photo',
                  style: GoogleFonts.dosis(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF6E4B3A))),
              onTap: () => Navigator.pop(sheetContext, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.close, color: Color(0xFF8B0000)),
              title: Text('Cancel',
                  style: GoogleFonts.dosis(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF8B0000))),
              onTap: () => Navigator.pop(sheetContext),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (choice == null) return;

    Uint8List? bytes;
    String name = '';

    try {
      if (choice == 'camera') {
        final XFile? image = await ImagePicker().pickImage(
          source: ImageSource.camera,
          maxWidth: 800,
          maxHeight: 800,
          imageQuality: 80,
        );
        if (image == null) return;
        bytes = await image.readAsBytes();
        name = image.name;
      } else {
        final picked = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
          withData: true,
        );
        if (picked == null || picked.files.isEmpty) return;
        bytes = picked.files.first.bytes;
        name = picked.files.first.name;
      }
    } catch (e) {
      debugPrint('Error picking $type file: $e');
      if (mounted) _showToast('Could not open camera or files.');
      return;
    }

    if (bytes == null) return;

    if (bytes.length > 6 * 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('File must be smaller than 6MB.',
              style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9))),
          backgroundColor: const Color(0xFF6E4B3A),
        ));
      }
      return;
    }

    final user = supabase.auth.currentUser;
    if (user == null) return;

    final ext = name.split('.').last.toLowerCase();
    final remoteFileName = type == "permit"
        ? '${user.id}/business_permit.$ext'
        : '${user.id}/govt_id.$ext';
    final bucketName = type == "permit" ? 'business_permits' : 'govt_ids';

    final contentType = ext == 'pdf'
        ? 'application/pdf'
        : (ext == 'png' ? 'image/png' : 'image/jpeg');

    // If an old file exists at a different path (different extension),
    // delete it first so it doesn't get orphaned in storage.
    final oldUrl = type == "permit"
        ? pawtner['business_permit_url']?.toString()
        : pawtner['govt_id_url']?.toString();
    if (oldUrl != null && oldUrl.isNotEmpty) {
      final marker = '/$bucketName/';
      final markerIndex = oldUrl.indexOf(marker);
      if (markerIndex != -1) {
        final oldPath = oldUrl.substring(markerIndex + marker.length);
        if (oldPath != remoteFileName) {
          try {
            await supabase.storage.from(bucketName).remove([oldPath]);
          } catch (e) {
            debugPrint('Error deleting old $type file: $e');
          }
        }
      }
    }

    final publicUrl = await _uploadBytesToStorage(
      bucket: bucketName,
      remotePath: remoteFileName,
      bytes: bytes,
      contentType: contentType,
    );

    if (publicUrl == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Upload failed.',
              style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9))),
          backgroundColor: const Color(0xFF6E4B3A),
        ));
      }
      return;
    }

    try {
      if (type == "permit") {
        final govtStillRejected = _isRejected && _govtIdWasRejected;
        final changes = <String, dynamic>{
          'business_permit_url': publicUrl,
          'permit_rejected': false,
          'govt_id_rejected': govtStillRejected,
          if (!govtStillRejected) 'rejected_at': null,
          if (!govtStillRejected) 'rejection_reason': null,
        };
        await supabase.from('pawtners').update(changes).eq('id', user.id);
        if (!mounted) return;
        setState(() {
          businessPermitName = name;
          pawtner['business_permit_url'] = publicUrl;
          pawtner['permit_rejected'] = false;
          pawtner['govt_id_rejected'] = govtStillRejected;
          if (!govtStillRejected) {
            pawtner['rejected_at'] = null;
            pawtner['rejection_reason'] = null;
          }
        });
      } else {
        final permitStillRejected = _isRejected && _permitWasRejected;
        final changes = <String, dynamic>{
          'govt_id_url': publicUrl,
          'govt_id_rejected': false,
          'permit_rejected': permitStillRejected,
          if (!permitStillRejected) 'rejected_at': null,
          if (!permitStillRejected) 'rejection_reason': null,
        };
        await supabase.from('pawtners').update(changes).eq('id', user.id);
        if (!mounted) return;
        setState(() {
          governmentIdName = name;
          pawtner['govt_id_url'] = publicUrl;
          pawtner['govt_id_rejected'] = false;
          pawtner['permit_rejected'] = permitStillRejected;
          if (!permitStillRejected) {
            pawtner['rejected_at'] = null;
            pawtner['rejection_reason'] = null;
          }
        });
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Upload successful.',
              style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9))),
          backgroundColor: const Color(0xFF6E4B3A),
        ));
      }
    } catch (e) {
      debugPrint('DB update error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Failed to save file info.',
              style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9))),
          backgroundColor: const Color(0xFF6E4B3A),
        ));
      }
    }
  }

  Future<void> _deletePermitName() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    try {
      await supabase
          .from('pawtners')
          .update({'business_permit_url': null}).eq('id', user.id);
      if (!mounted) return;
      setState(() => businessPermitName = null);
    } catch (e) {
      debugPrint('Error deleting business permit: $e');
      if (mounted) _showToast('Failed to remove file. Please try again.');
    }
  }

  Future<void> _deleteGovtIdName() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    try {
      await supabase
          .from('pawtners')
          .update({'govt_id_url': null}).eq('id', user.id);
      if (!mounted) return;
      setState(() => governmentIdName = null);
    } catch (e) {
      debugPrint('Error deleting government ID: $e');
      if (mounted) _showToast('Failed to remove file. Please try again.');
    }
  }

  Future<void> _pickLocation() async {
    final TextEditingController searchController = TextEditingController();
    List<Map<String, dynamic>> searchResults = [];
    bool isSearching = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFFF8F8F8),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.only(
            left: 24,
            right: 24,
            top: 24,
            bottom: MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enter your location',
                style: GoogleFonts.dosis(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF6E4B3A),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: searchController,
                autofocus: true,
                style: GoogleFonts.dosis(
                  fontSize: 16,
                  color: const Color(0xFF6E4B3A),
                ),
                decoration: InputDecoration(
                  hintText: 'e.g. 123 Rizal St, Makati',
                  hintStyle: GoogleFonts.dosis(
                    fontSize: 16,
                    color: const Color(0xFFBDBDBD),
                  ),
                  suffixIcon: isSearching
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: Padding(
                            padding: EdgeInsets.all(12),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFF6E4B3A),
                            ),
                          ),
                        )
                      : null,
                  enabledBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF6E4B3A), width: 1),
                  ),
                  focusedBorder: const UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF6E4B3A), width: 1),
                  ),
                ),
                onChanged: (value) async {
                  if (value.trim().length < 3) {
                    setModalState(() => searchResults = []);
                    return;
                  }

                  setModalState(() => isSearching = true);

                  try {
                    final response = await PlacesService.autocomplete(value);

                    if (!mounted) return;
                    final suggestions = response['suggestions'] as List? ?? [];

                    setModalState(() {
                      searchResults = suggestions
                          .map((e) =>
                              e['placePrediction'] as Map<String, dynamic>)
                          .toList();
                      isSearching = false;
                    });
                  } catch (e) {
                    if (!mounted) return;
                    debugPrint('Autocomplete error: $e');
                    setModalState(() => isSearching = false);
                  }
                },
              ),
              const SizedBox(height: 8),
              if (searchResults.isNotEmpty)
                Container(
                  constraints: const BoxConstraints(maxHeight: 220),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE6E6E6)),
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: searchResults.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 1, color: Color(0xFFE6E6E6)),
                    itemBuilder: (context, index) {
                      final result = searchResults[index];
                      final mainText = result['structuredFormat']?['mainText']
                              ?['text'] ??
                          '';
                      final secondaryText = result['structuredFormat']
                              ?['secondaryText']?['text'] ??
                          '';
                      final placeId = result['placeId'] ?? '';

                      return ListTile(
                        dense: true,
                        leading: const Icon(Icons.location_on,
                            color: Color(0xFF6E4B3A), size: 20),
                        title: Text(
                          mainText,
                          style: GoogleFonts.dosis(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF6E4B3A),
                          ),
                        ),
                        subtitle: Text(
                          secondaryText,
                          style: GoogleFonts.dosis(
                            fontSize: 14,
                            color: const Color(0xFF9E9E9E),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () async {
                          try {
                            final detailResponse =
                                await PlacesService.details(placeId);

                            final formattedAddress =
                                (detailResponse['formattedAddress'] ?? mainText)
                                    .toString();
                            final components =
                                (detailResponse['addressComponents']
                                        as List?) ??
                                    [];
                            String? city;
                            for (final c in components) {
                              final types = (c['types'] as List?) ?? [];
                              if (types.contains('locality')) {
                                city = c['longText']?.toString();
                                break;
                              }
                            }
                            final location = detailResponse['location'];

                            if (!context.mounted) return;
                            setState(() {
                              _businessAddress = formattedAddress;
                              locationController.text =
                                  _shortAddress(formattedAddress);
                              if (city != null) _city = city;
                              if (location != null) {
                                _lat = location['latitude'] as num?;
                                _lng = location['longitude'] as num?;
                              }
                            });
                            Navigator.pop(context);
                          } catch (e) {
                            debugPrint('Place detail error: $e');
                          }
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget sectionTitle(String title) {
    return Text(
      title,
      style: GoogleFonts.dosis(
        textStyle: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: Color(0xFF6E4B3A),
        ),
      ),
    );
  }

  Widget infoLine(
    String label,
    TextEditingController controller, {
    FocusNode? focusNode,
  }) {
    final isDropdown = label == "Service Type" ||
        label == "Business Type" ||
        label == "Available Areas";
    final wraps = isDropdown || label == "Location";

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: SizedBox(
              width: 130,
              child: Text(
                label,
                style: GoogleFonts.dosis(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF8C7A70),
                ),
              ),
            ),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              readOnly: isDropdown,
              maxLines: wraps ? null : 1,
              textCapitalization: label == "Business Name"
                  ? TextCapitalization.words
                  : TextCapitalization.none,
              style: GoogleFonts.dosis(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF6E4B3A),
              ),
              decoration: const InputDecoration(
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 6),
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: focusNode == null ? null : () => focusNode.requestFocus(),
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Icon(
                isDropdown ? Icons.keyboard_arrow_down : Icons.edit_outlined,
                size: 20,
                color: const Color(0xFF6E4B3A),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget uploadBox({
    required String? fileName,
    required VoidCallback onUpload,
    required VoidCallback onDelete,
    bool locked = false,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        border: Border.all(color: const Color(0xFF6E4B3A)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              fileName ?? "No file uploaded",
              style: GoogleFonts.dosis(
                textStyle: const TextStyle(
                  fontSize: 16,
                  color: Color(0xFF6E4B3A),
                ),
              ),
            ),
          ),
          SizedBox(
            height: 42,
            width: 100,
            child: TextButton(
              onPressed: locked ? null : onUpload,
              style: TextButton.styleFrom(
                backgroundColor:
                    locked ? const Color(0xFFE0E0E0) : const Color(0xFFDDC7A9),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                "Upload",
                style: GoogleFonts.dosis(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: locked
                      ? const Color(0xFF9E9E9E)
                      : const Color(0xFF6E4B3A),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8F8F8),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6E4B3A),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _isSaving
                  ? null
                  : () async {
                      final user = supabase.auth.currentUser;
                      if (user == null) return;

                      // Finish any time being typed before checking it.
                      FocusScope.of(context).unfocus();
                      await Future.delayed(Duration.zero);
                      if (!mounted) return;

                      if (!_hours.values.any((d) => d['enabled'] == true)) {
                        _showToast('Please open at least one day.');
                        return;
                      }
                      for (final day in _days) {
                        final d = _hours[day]!;
                        if (d['enabled'] != true) continue;
                        if (_toMinutes(d['close']) <= _toMinutes(d['open'])) {
                          _showToast(
                              '$day: closing time must be after opening time.');
                          return;
                        }
                      }
                      if (_tempClosed &&
                          (_closedFrom == null || _reopensOn == null)) {
                        _showToast('Please select both closure dates.');
                        return;
                      }

                      List<String> closureBookingIds = [];
                      if (_tempClosed) {
                        try {
                          // Closure dates are in Philippine time (UTC+8).
                          final startUtc = DateTime.utc(_closedFrom!.year,
                                  _closedFrom!.month, _closedFrom!.day)
                              .subtract(const Duration(hours: 8));
                          final endUtc = DateTime.utc(_reopensOn!.year,
                                  _reopensOn!.month, _reopensOn!.day)
                              .subtract(const Duration(hours: 8));
                          final nowUtc = DateTime.now().toUtc();
                          final fromUtc =
                              startUtc.isAfter(nowUtc) ? startUtc : nowUtc;

                          final rows = await supabase
                              .from('bookings')
                              .select('id')
                              .eq('pawtner_id', user.id)
                              .eq('status', 'Upcoming')
                              .gte('scheduled_start', fromUtc.toIso8601String())
                              .lt('scheduled_start', endUtc.toIso8601String());

                          closureBookingIds = (rows as List)
                              .map((r) => r['id'].toString())
                              .toList();
                        } catch (e) {
                          debugPrint('Error checking closure bookings: $e');
                          if (mounted) {
                            _showToast(
                                'Could not save changes. Please try again.');
                          }
                          return;
                        }

                        if (!mounted) return;
                        if (closureBookingIds.isNotEmpty) {
                          final confirmed = await _confirmCancelClosureBookings(
                              closureBookingIds.length);
                          if (!confirmed || !mounted) return;
                        }
                      }

                      setState(() => _isSaving = true);

                      try {
                        await supabase.from('pawtners').update({
                          'business_name': businessNameController.text,
                          'service_type': serviceTypeController.text,
                          'business_type': businessTypeController.text,
                          'business_address': _businessAddress,
                          'city': _city,
                          'location_lat': _lat,
                          'location_long': _lng,
                          'available_areas': availableAreasController.text,
                          'closed_from':
                              _tempClosed ? _dateToDb(_closedFrom!) : null,
                          'reopens_on':
                              _tempClosed ? _dateToDb(_reopensOn!) : null,
                        }).eq('id', user.id);

                        await supabase.from('pawtner_hours').upsert(
                              _days.map((day) {
                                final d = _hours[day]!;
                                return {
                                  'pawtner_id': user.id,
                                  'day_of_week': day,
                                  'is_open': d['enabled'] == true,
                                  'open_time': _displayToDb(d['open']),
                                  'close_time': _displayToDb(d['close']),
                                };
                              }).toList(),
                              onConflict: 'pawtner_id,day_of_week',
                            );

                        if (closureBookingIds.isNotEmpty) {
                          await supabase.from('bookings').update({
                            'status': 'Cancelled',
                            'cancelled_reason':
                                'The Pawtner is temporarily closed on this date.',
                            'cancelled_at':
                                DateTime.now().toUtc().toIso8601String(),
                            'cancelled_by': 'Pawtner',
                          }).inFilter('id', closureBookingIds);
                        }
                      } catch (e) {
                        debugPrint('Business details update error: $e');
                        if (mounted) {
                          _showToast(
                              'Could not save changes. Please try again.');
                          setState(() => _isSaving = false);
                        }
                        return;
                      }

                      final updatedData = {
                        ...pawtner,
                        'business_name': businessNameController.text,
                        'service_type': serviceTypeController.text,
                        'business_type': businessTypeController.text,
                        'business_address': _businessAddress,
                        'city': _city,
                        'location_lat': _lat,
                        'location_long': _lng,
                        'available_areas': availableAreasController.text,
                        'closed_from':
                            _tempClosed ? _dateToDb(_closedFrom!) : null,
                        'reopens_on':
                            _tempClosed ? _dateToDb(_reopensOn!) : null,
                      };

                      widget.onProfileUpdated(updatedData);

                      if (!context.mounted) return;

                      _showToast('Business details updated.', isError: false);

                      Navigator.pop(context);
                    },
              child: _isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFFDDC7A9),
                      ),
                    )
                  : Text(
                      'Save Changes',
                      style: GoogleFonts.dosis(
                        color: const Color(0xFFDDC7A9),
                        fontWeight: FontWeight.w600,
                        fontSize: 18,
                      ),
                    ),
            ),
          ),
        ),
      ),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF8F8F8),
        elevation: 0,
        centerTitle: true,
        title: Text(
          'Business Details',
          style: GoogleFonts.dosis(
            fontSize: 24,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF6E4B3A),
          ),
        ),
        iconTheme: const IconThemeData(color: Color(0xFF6E4B3A)),
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () {
          FocusScope.of(context).unfocus();
        },
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                children: [
                  infoLine(
                    "Business Name",
                    businessNameController,
                    focusNode: _businessNameFocus,
                  ),
                  CompositedTransformTarget(
                    link: _businessTypeLink,
                    child: GestureDetector(
                      onTap: _toggleBusinessTypeDropdown,
                      child: AbsorbPointer(
                        child: infoLine(
                          "Business Type",
                          businessTypeController,
                        ),
                      ),
                    ),
                  ),
                  CompositedTransformTarget(
                    link: _serviceTypeLink,
                    child: GestureDetector(
                      onTap: _toggleServiceTypeDropdown,
                      child: AbsorbPointer(
                        child: infoLine(
                          "Service Type",
                          serviceTypeController,
                        ),
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () async {
                      await _pickLocation();
                    },
                    child: AbsorbPointer(
                      child: infoLine("Location", locationController),
                    ),
                  ),
                  if (selectedBusinessTypes.contains("Home"))
                    CompositedTransformTarget(
                      link: _availableAreasLink,
                      child: GestureDetector(
                        onTap: _toggleAvailableAreasDropdown,
                        child: AbsorbPointer(
                          child: infoLine(
                            "Available Areas",
                            availableAreasController,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(color: Color(0xFFBDBDBD)),
              const SizedBox(height: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  sectionTitle("Store Hours"),
                  const SizedBox(height: 12),
                  if (!_hoursLoaded)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFF6E4B3A),
                          ),
                        ),
                      ),
                    )
                  else
                    ..._days.map((day) {
                      final d = _hours[day]!;
                      final enabled = d['enabled'] == true;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 48,
                              child: Text(
                                day,
                                style: GoogleFonts.dosis(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF6E4B3A),
                                ),
                              ),
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(right: 12),
                                child: TimeSegmentInput(
                                  key: ValueKey('$day-open'),
                                  initialTime: d['open'],
                                  enabled: enabled,
                                  onChanged: (t) =>
                                      setState(() => d['open'] = t),
                                ),
                              ),
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: TimeSegmentInput(
                                  key: ValueKey('$day-close'),
                                  initialTime: d['close'],
                                  enabled: enabled,
                                  onChanged: (t) =>
                                      setState(() => d['close'] = t),
                                ),
                              ),
                            ),
                            Switch(
                              value: enabled,
                              activeThumbColor: const Color(0xFF6E4B3A),
                              onChanged: (val) {
                                FocusScope.of(context).unfocus();
                                setState(() => d['enabled'] = val);
                              },
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(color: Color(0xFFBDBDBD)),
              const SizedBox(height: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: sectionTitle("Temporary Closure"),
                      ),
                      Switch(
                        value: _tempClosed,
                        activeThumbColor: const Color(0xFF6E4B3A),
                        onChanged: (val) {
                          FocusScope.of(context).unfocus();
                          setState(() => _tempClosed = val);
                        },
                      ),
                    ],
                  ),
                  if (_tempClosed) ...[
                    _closureDateLine(
                      'Closed From',
                      _closedFrom,
                      () => _pickClosureDate(true),
                    ),
                    _closureDateLine(
                      'Reopens On',
                      _reopensOn,
                      () => _pickClosureDate(false),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              const Divider(color: Color(0xFFBDBDBD)),
              const SizedBox(height: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  sectionTitle("Uploads"),
                  const SizedBox(height: 12),
                  Text("Business Permit",
                      style: GoogleFonts.dosis(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF6E4B3A))),
                  const SizedBox(height: 6),
                  uploadBox(
                    fileName: businessPermitName,
                    onUpload: () => _chooseAndUploadFile("permit"),
                    onDelete: _deletePermitName,
                    locked: _permitLocked,
                  ),
                  const SizedBox(height: 8),
                  Text("Government ID",
                      style: GoogleFonts.dosis(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF6E4B3A))),
                  const SizedBox(height: 6),
                  uploadBox(
                    fileName: governmentIdName,
                    onUpload: () => _chooseAndUploadFile("govt"),
                    onDelete: _deleteGovtIdName,
                    locked: _govtIdLocked,
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}
