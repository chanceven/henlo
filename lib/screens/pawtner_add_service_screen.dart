// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter/services.dart'; // for input formatters
import 'package:supabase_flutter/supabase_flutter.dart';
import 'time_segment_input.dart';

class PawtnerAddServiceScreen extends StatefulWidget {
  final String? preselectedServiceType;
  const PawtnerAddServiceScreen({super.key, this.preselectedServiceType});

  @override
  State<PawtnerAddServiceScreen> createState() =>
      _PawtnerAddServiceScreenState();
}

class _PawtnerAddServiceScreenState extends State<PawtnerAddServiceScreen> {
  final supabase = Supabase.instance.client;

  final _serviceNameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _durationController = TextEditingController();
  final _durationHoursController = TextEditingController();
  final _durationMinutesController = TextEditingController();
  final _priceController = TextEditingController();
  final _maxBookingsController = TextEditingController(text: '1');

  String? serviceType;
  List<String> serviceSubType = [];
  bool serviceTypeLocked = false;

  bool _isSaving = false;

  // Boarding only
  String _boardingType = 'Overnight';
  bool boardingTypeDropdownOpen = false;
  final LayerLink _boardingTypeLink = LayerLink();
  String _checkIn = '2:00 PM';
  String _checkOut = '12:00 PM';
  String _lateFeeType = 'None';
  final _lateFeeAmountController = TextEditingController();
  bool lateFeeDropdownOpen = false;
  final LayerLink _lateFeeLink = LayerLink();
  final ScrollController _scrollController = ScrollController();

  String _earlyDropoffType = 'Not allowed';
  String _earliestDropoff = '10:00 AM';
  final _earlyDropoffAmountController = TextEditingController();
  bool earlyDropoffDropdownOpen = false;
  final LayerLink _earlyDropoffLink = LayerLink();

  // Label shown in the dropdown -> value saved in the database
  static const Map<String, String> _lateFeeTypes = {
    'None': 'none',
    'Per hour': 'per_hour',
    'Half day': 'half_day',
    'Full day': 'full_day',
    'Fixed rate': 'fixed',
  };

  static const Map<String, String> _earlyDropoffTypes = {
    'Not allowed': 'not_allowed',
    'Free': 'free',
    'Fixed fee': 'fixed',
  };

  // "2:00 PM" -> minutes since midnight
  int _toMinutes(String display) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)$', caseSensitive: false)
        .firstMatch(display.trim());
    if (m == null) return 0;
    var h = int.parse(m.group(1)!);
    final min = int.parse(m.group(2)!);
    if (h == 12) h = 0;
    if (m.group(3)!.toUpperCase() == 'PM') h += 12;
    return h * 60 + min;
  }

  List<String> serviceTypeOptions = ['Grooming', 'Boarding', 'Training'];

  Map<String, List<String>> subTypeOptions = {
    'Grooming': ['Pet Shop', 'Home Service'],
    'Boarding': ['Pet Hotel', 'Home Boarding'],
    'Training': ['Training Center', 'Home Training'],
  };

  bool serviceTypeDropdownOpen = false;
  bool businessTypeDropdownOpen = false;

  final LayerLink _serviceTypeLink = LayerLink();
  final LayerLink _businessTypeLink = LayerLink();
  OverlayEntry? _dropdownOverlay;

  void _openOnly(String which) {
    setState(() {
      serviceTypeDropdownOpen = which == 'serviceType';
      businessTypeDropdownOpen = which == 'businessType';
      boardingTypeDropdownOpen = which == 'boardingType';
      lateFeeDropdownOpen = which == 'lateFee';
      earlyDropoffDropdownOpen = which == 'earlyDropoff';
    });
    if (which == 'none') {
      _closeDropdownOverlay();
    }
  }

  void _closeDropdownOverlay() {
    _dropdownOverlay?.remove();
    _dropdownOverlay = null;
  }

  void _showDropdownOverlay({
    required LayerLink link,
    required double width,
    required List<String> items,
    required List<String> selectedValues,
    required bool multiSelect,
    required ValueChanged<List<String>> onChanged,
    required VoidCallback onCloseAfterSelect,
  }) {
    _closeDropdownOverlay();
    _dropdownOverlay = OverlayEntry(
      builder: (context) => Positioned(
        width: width,
        child: CompositedTransformFollower(
          link: link,
          showWhenUnlinked: false,
          offset: const Offset(0, 54),
          child: Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: items.map((e) {
                final selected = selectedValues.contains(e);
                return InkWell(
                  onTap: () {
                    if (multiSelect) {
                      List<String> newValue = List.from(selectedValues);
                      if (selected) {
                        newValue.remove(e);
                      } else {
                        newValue.add(e);
                      }
                      onChanged(newValue);
                      _showDropdownOverlay(
                        link: link,
                        width: width,
                        items: items,
                        selectedValues: newValue,
                        multiSelect: multiSelect,
                        onChanged: onChanged,
                        onCloseAfterSelect: onCloseAfterSelect,
                      );
                    } else {
                      onChanged([e]);
                      onCloseAfterSelect();
                    }
                  },
                  child: Container(
                    height: 50,
                    alignment: Alignment.center,
                    color: selected ? const Color(0xFF6E4B3A) : Colors.white,
                    child: Text(
                      e,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.dosis(
                          color: selected
                              ? const Color(0xFFDDC7A9)
                              : const Color(0xFF6E4B3A),
                          fontSize: 17,
                          fontWeight: FontWeight.w500),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ),
    );
    Overlay.of(context).insert(_dropdownOverlay!);
  }

  // Overnight is always 24 hours. Half-day is entered by the Pawtner.
  void _applyBoardingType(String type) {
    _boardingType = type;
    if (type == 'Overnight') {
      _durationHoursController.text = '24';
      _durationMinutesController.text = '0';
    } else {
      _durationHoursController.clear();
      _durationMinutesController.clear();
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.preselectedServiceType != null) {
      serviceType = widget.preselectedServiceType;
      serviceTypeLocked = true;
      if (serviceType == 'Boarding') _applyBoardingType('Overnight');
    }
  }

  @override
  void dispose() {
    _dropdownOverlay?.remove();
    _serviceNameController.dispose();
    _descriptionController.dispose();
    _durationController.dispose();
    _durationHoursController.dispose();
    _durationMinutesController.dispose();
    _priceController.dispose();
    _maxBookingsController.dispose();
    _lateFeeAmountController.dispose();
    _earlyDropoffAmountController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  String? _validate() {
    if (serviceType == null) {
      return 'Please select a service type.';
    }
    if (serviceSubType.isEmpty) {
      return 'Please select at least one business type.';
    }
    if (_serviceNameController.text.trim().isEmpty) {
      return 'Please enter a service name.';
    }
    if (_descriptionController.text.trim().isEmpty) {
      return 'Please enter a description.';
    }

    final isOvernight =
        serviceType == 'Boarding' && _boardingType == 'Overnight';
    if (!isOvernight) {
      final hours = int.tryParse(_durationHoursController.text) ?? 0;
      final minutes = int.tryParse(_durationMinutesController.text) ?? 0;
      final duration = (hours * 60) + minutes;
      if (duration <= 0) {
        return 'Please enter a valid duration (hours and/or minutes).';
      }
      if (serviceType == 'Boarding' && duration >= 1440) {
        return 'Half-day duration must be less than 24 hours.';
      }
      if (serviceType == 'Boarding' &&
          _toMinutes(_checkOut) - _toMinutes(_checkIn) < duration) {
        final durationText = [
          if (hours > 0) '$hours ${hours == 1 ? 'hour' : 'hours'}',
          if (minutes > 0) '$minutes ${minutes == 1 ? 'minute' : 'minutes'}',
        ].join(' and ');
        return 'Check-out must be at least $durationText after check-in.';
      }
    }

    final price = double.tryParse(_priceController.text);
    if (price == null || price <= 0) {
      return 'Please enter a valid price.';
    }

    final maxBookings = int.tryParse(_maxBookingsController.text);
    if (maxBookings == null || maxBookings < 1) {
      return 'Max bookings per time slot must be at least 1.';
    }

    if (serviceType == 'Boarding' &&
        (_lateFeeType == 'Per hour' || _lateFeeType == 'Fixed rate')) {
      final amount = double.tryParse(_lateFeeAmountController.text);
      if (amount == null || amount <= 0) {
        return 'Please enter a valid late fee amount.';
      }
    }

    if (serviceType == 'Boarding' &&
        _boardingType == 'Overnight' &&
        _earlyDropoffType != 'Not allowed') {
      if (_toMinutes(_earliestDropoff) >= _toMinutes(_checkIn)) {
        return 'Earliest drop-off must be before check-in time.';
      }
      if (_earlyDropoffType == 'Fixed fee') {
        final amount = double.tryParse(_earlyDropoffAmountController.text);
        if (amount == null || amount <= 0) {
          return 'Please enter a valid early drop-off fee amount.';
        }
      }
    }

    return null;
  }

  Future<void> _saveService() async {
    if (_isSaving) return;

    final currentUser = supabase.auth.currentUser;
    if (currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('You must be logged in to add a service.',
            style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9))),
        backgroundColor: const Color(0xFF6E4B3A),
      ));
      return;
    }

    final validationError = _validate();
    if (validationError != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(validationError,
            style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9))),
        backgroundColor: const Color(0xFF6E4B3A),
      ));
      return;
    }

    setState(() => _isSaving = true);

    final hours = int.tryParse(_durationHoursController.text) ?? 0;
    final minutes = int.tryParse(_durationMinutesController.text) ?? 0;
    final duration = (serviceType == 'Boarding' && _boardingType == 'Overnight')
        ? 1440
        : (hours * 60) + minutes;
    final price = double.tryParse(_priceController.text) ?? 0;
    final maxBookingsPerSlot = int.tryParse(_maxBookingsController.text) ?? 1;

    try {
      // "2:00 PM" -> "14:00:00"
      String toDbTime(String display) {
        final m = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)$', caseSensitive: false)
            .firstMatch(display.trim());
        if (m == null) return '00:00:00';
        var h = int.parse(m.group(1)!);
        final min = int.parse(m.group(2)!);
        final pm = m.group(3)!.toUpperCase() == 'PM';
        if (h == 12) h = 0;
        if (pm) h += 12;
        return '${h.toString().padLeft(2, '0')}:'
            '${min.toString().padLeft(2, '0')}:00';
      }

      final isBoarding = serviceType == 'Boarding';
      final lateFeeValue = _lateFeeTypes[_lateFeeType] ?? 'none';
      final needsAmount = lateFeeValue == 'per_hour' || lateFeeValue == 'fixed';
      final earlyValue = _boardingType == 'Half-day'
          ? 'not_allowed'
          : (_earlyDropoffTypes[_earlyDropoffType] ?? 'not_allowed');

      await supabase.from('services').insert({
        'pawtner_id': currentUser.id,
        'service_type': serviceType,
        'service_subtype': serviceSubType.join(', '),
        'service_name': _serviceNameController.text.trim(),
        'description': _descriptionController.text.trim(),
        'duration_minutes': duration,
        'price': price,
        'max_bookings_per_slot': maxBookingsPerSlot,
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'check_in_time': isBoarding ? toDbTime(_checkIn) : null,
        'check_out_time': isBoarding ? toDbTime(_checkOut) : null,
        'late_fee_type': isBoarding ? lateFeeValue : 'none',
        'late_fee_amount': isBoarding && needsAmount
            ? double.tryParse(_lateFeeAmountController.text)
            : null,
        'early_dropoff_type': isBoarding ? earlyValue : 'not_allowed',
        'early_dropoff_time': isBoarding && earlyValue != 'not_allowed'
            ? toDbTime(_earliestDropoff)
            : null,
        'early_dropoff_amount': isBoarding && earlyValue == 'fixed'
            ? double.tryParse(_earlyDropoffAmountController.text)
            : null,
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Service added successfully.',
            style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9))),
        backgroundColor: const Color(0xFF6E4B3A),
      ));
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Failed to save service. Please try again.',
            style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9))),
        backgroundColor: const Color(0xFF6E4B3A),
      ));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Widget _buildDropdown({
    required String label,
    required LayerLink layerLink,
    required List<String> value,
    required List<String> items,
    required ValueChanged<List<String>> onChanged,
    required bool dropdownOpen,
    required VoidCallback toggleDropdown,
    bool multiSelect = false,
    bool enabled = true,
  }) {
    void handleToggle() {
      final willOpen = !dropdownOpen;
      toggleDropdown();
      if (willOpen) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _showDropdownOverlay(
            link: layerLink,
            width: MediaQuery.of(context).size.width - 32,
            items: items,
            selectedValues: value,
            multiSelect: multiSelect,
            onChanged: onChanged,
            onCloseAfterSelect: toggleDropdown,
          );
        });
      } else {
        _closeDropdownOverlay();
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.dosis(
              color: const Color(0xFF6E4B3A),
              fontSize: 17,
              fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        CompositedTransformTarget(
          link: layerLink,
          child: GestureDetector(
            onTap: enabled ? handleToggle : null,
            child: Container(
              height: 50,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF6E4B3A)),
                color: enabled ? Colors.white : Colors.grey[200],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      value.isEmpty
                          ? ''
                          : (multiSelect ? value.join(', ') : value[0]),
                      textAlign: TextAlign.center,
                      style: GoogleFonts.dosis(
                          color: const Color(0xFF6E4B3A),
                          fontSize: 17,
                          fontWeight: FontWeight.w500),
                    ),
                  ),
                  if (enabled)
                    Icon(
                      dropdownOpen
                          ? Icons.arrow_drop_up
                          : Icons.arrow_drop_down,
                      color: const Color(0xFF6E4B3A),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTextField({
    required String label,
    required TextEditingController controller,
    TextInputType keyboardType = TextInputType.text,
    String? prefixText,
  }) {
    List<TextInputFormatter> inputFormatters = [];

    if (label.contains('Duration')) {
      inputFormatters.add(FilteringTextInputFormatter.digitsOnly);
    } else if (label.contains('Price') || label.contains('Amount')) {
      inputFormatters
          .add(FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')));
    } else if (label.contains('Max Bookings')) {
      inputFormatters.add(FilteringTextInputFormatter.digitsOnly);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        label.contains('Duration')
            ? RichText(
                text: TextSpan(
                  text: 'Duration ',
                  style: GoogleFonts.dosis(
                      color: const Color(0xFF6E4B3A),
                      fontSize: 16,
                      fontWeight: FontWeight.w600),
                  children: [
                    TextSpan(
                      text: '(minutes)',
                      style: GoogleFonts.dosis(
                          color: const Color(0xFFA0A0A0),
                          fontSize: 16,
                          fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              )
            : Text(
                label,
                style: GoogleFonts.dosis(
                    color: const Color(0xFF6E4B3A),
                    fontSize: 17,
                    fontWeight: FontWeight.w600),
              ),
        const SizedBox(height: 8),
        TextField(
          onTap: () {
            _openOnly('none');
          },
          controller: controller,
          keyboardType: keyboardType,
          textCapitalization: label == 'Service Name'
              ? TextCapitalization.words
              : label == 'Description'
                  ? TextCapitalization.sentences
                  : TextCapitalization.none,
          inputFormatters: inputFormatters,
          style: GoogleFonts.dosis(
            color: const Color(0xFF6E4B3A),
            fontSize: 17,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0xFFFFFFFF),
            prefixText: prefixText,
            prefixStyle:
                GoogleFonts.dosis(color: const Color(0xFF6E4B3A), fontSize: 17)
                    .copyWith(fontFamilyFallback: const ['Roboto', 'Arial']),
            contentPadding:
                const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: Color(0xFF6E4B3A)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: Color(0xFF6E4B3A)),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: Color(0xFF6E4B3A)),
            ),
            disabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: Color(0xFF6E4B3A)),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        _openOnly('none');
        FocusScope.of(context).unfocus();
      },
      behavior: HitTestBehavior.opaque,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8F8F8),
        appBar: AppBar(
          backgroundColor: const Color(0xFFF8F8F8),
          elevation: 0,
          centerTitle: true,
          iconTheme: const IconThemeData(color: Color(0xFF6E4B3A)),
          title: Text(
            'Add Service',
            style: GoogleFonts.dosis(
                color: const Color(0xFF6E4B3A),
                fontSize: 24,
                fontWeight: FontWeight.w600),
          ),
        ),
        body: SingleChildScrollView(
          controller: _scrollController,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildDropdown(
                label: 'Service Type',
                layerLink: _serviceTypeLink,
                value: serviceType != null ? [serviceType!] : [],
                items: serviceTypeOptions,
                dropdownOpen: serviceTypeDropdownOpen,
                toggleDropdown: () {
                  if (!serviceTypeLocked) {
                    _openOnly(
                      serviceTypeDropdownOpen ? 'none' : 'serviceType',
                    );
                  }
                },
                onChanged: (val) {
                  setState(() {
                    serviceType = val[0];
                    serviceSubType.clear();
                    if (serviceType == 'Boarding') {
                      _applyBoardingType('Overnight');
                    }
                  });
                },
                enabled: !serviceTypeLocked,
              ),
              const SizedBox(height: 16),
              _buildDropdown(
                label: 'Business Type',
                layerLink: _businessTypeLink,
                value: serviceSubType,
                items: serviceType != null
                    ? subTypeOptions[serviceType!]!
                    : ['Select service type first'],
                dropdownOpen: businessTypeDropdownOpen,
                toggleDropdown: () {
                  if (serviceType != null) {
                    _openOnly(
                      businessTypeDropdownOpen ? 'none' : 'businessType',
                    );
                  }
                },
                onChanged: (val) {
                  setState(() {
                    serviceSubType = val;
                  });
                },
                multiSelect: true,
                enabled: serviceType != null,
              ),
              if (serviceType == 'Boarding') ...[
                const SizedBox(height: 16),
                _buildDropdown(
                  label: 'Boarding Type',
                  layerLink: _boardingTypeLink,
                  value: [_boardingType],
                  items: const ['Overnight', 'Half-day'],
                  dropdownOpen: boardingTypeDropdownOpen,
                  toggleDropdown: () {
                    _openOnly(
                      boardingTypeDropdownOpen ? 'none' : 'boardingType',
                    );
                  },
                  onChanged: (val) {
                    setState(() => _applyBoardingType(val[0]));
                  },
                ),
              ],
              const SizedBox(height: 16),
              _buildTextField(
                  label: 'Service Name', controller: _serviceNameController),
              const SizedBox(height: 16),
              _buildTextField(
                  label: 'Description', controller: _descriptionController),
              const SizedBox(height: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Duration',
                    style: GoogleFonts.dosis(
                      color: const Color(0xFF6E4B3A),
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          readOnly: serviceType == 'Boarding' &&
                              _boardingType == 'Overnight',
                          onTap: () => _openOnly('none'),
                          controller: _durationHoursController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          style: GoogleFonts.dosis(
                            color: const Color(0xFF6E4B3A),
                            fontSize: 17,
                          ),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: serviceType == 'Boarding' &&
                                    _boardingType == 'Overnight'
                                ? const Color(0xFFEEEEEE)
                                : const Color(0xFFFFFFFF),
                            hintText: 'Hours',
                            hintStyle: GoogleFonts.dosis(
                              color: const Color(0xFFBDBDBD),
                              fontSize: 17,
                              fontWeight: FontWeight.w400,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                                vertical: 12, horizontal: 12),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide:
                                  const BorderSide(color: Color(0xFF6E4B3A)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide:
                                  const BorderSide(color: Color(0xFF6E4B3A)),
                            ),
                            errorBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide:
                                  const BorderSide(color: Color(0xFF6E4B3A)),
                            ),
                            disabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide:
                                  const BorderSide(color: Color(0xFF6E4B3A)),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          readOnly: serviceType == 'Boarding' &&
                              _boardingType == 'Overnight',
                          onTap: () => _openOnly('none'),
                          controller: _durationMinutesController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          style: GoogleFonts.dosis(
                            color: const Color(0xFF6E4B3A),
                            fontSize: 17,
                          ),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: serviceType == 'Boarding' &&
                                    _boardingType == 'Overnight'
                                ? const Color(0xFFEEEEEE)
                                : const Color(0xFFFFFFFF),
                            hintText: 'Minutes',
                            hintStyle: GoogleFonts.dosis(
                              color: const Color(0xFFBDBDBD),
                              fontSize: 17,
                              fontWeight: FontWeight.w400,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                                vertical: 12, horizontal: 12),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide:
                                  const BorderSide(color: Color(0xFF6E4B3A)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide:
                                  const BorderSide(color: Color(0xFF6E4B3A)),
                            ),
                            errorBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide:
                                  const BorderSide(color: Color(0xFF6E4B3A)),
                            ),
                            disabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide:
                                  const BorderSide(color: Color(0xFF6E4B3A)),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildTextField(
                  label: 'Price',
                  controller: _priceController,
                  keyboardType: TextInputType.number,
                  prefixText: '₱ '),
              const SizedBox(height: 16),
              _buildTextField(
                  label: 'Max Bookings Per Time Slot',
                  controller: _maxBookingsController,
                  keyboardType: TextInputType.number),
              if (serviceType == 'Boarding') ...[
                const SizedBox(height: 16),
                const Divider(color: Color(0xFFBDBDBD)),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Check-in',
                            style: GoogleFonts.dosis(
                                color: const Color(0xFF6E4B3A),
                                fontSize: 17,
                                fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: TimeSegmentInput(
                              key: const ValueKey('check-in'),
                              initialTime: _checkIn,
                              onClosingDropdowns: () => _openOnly('none'),
                              onChanged: (t) => setState(() => _checkIn = t),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Check-out',
                            style: GoogleFonts.dosis(
                                color: const Color(0xFF6E4B3A),
                                fontSize: 17,
                                fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: TimeSegmentInput(
                              key: const ValueKey('check-out'),
                              initialTime: _checkOut,
                              onClosingDropdowns: () => _openOnly('none'),
                              onChanged: (t) => setState(() => _checkOut = t),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (_boardingType == 'Overnight') ...[
                  const SizedBox(height: 16),
                  _buildDropdown(
                    label: 'Early Drop-off',
                    layerLink: _earlyDropoffLink,
                    value: [_earlyDropoffType],
                    items: _earlyDropoffTypes.keys.toList(),
                    dropdownOpen: earlyDropoffDropdownOpen,
                    toggleDropdown: () {
                      final opening = !earlyDropoffDropdownOpen;
                      _openOnly(opening ? 'earlyDropoff' : 'none');
                      if (opening) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (!mounted || !_scrollController.hasClients) {
                            return;
                          }
                          _scrollController.animateTo(
                            _scrollController.position.maxScrollExtent,
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeOut,
                          );
                        });
                      }
                    },
                    onChanged: (val) {
                      setState(() => _earlyDropoffType = val[0]);
                    },
                  ),
                  // Room to scroll so all 3 options fit below the field
                  if (earlyDropoffDropdownOpen) const SizedBox(height: 160),
                  if (_earlyDropoffType != 'Not allowed') ...[
                    const SizedBox(height: 16),
                    Text(
                      'Earliest Drop-off',
                      style: GoogleFonts.dosis(
                          color: const Color(0xFF6E4B3A),
                          fontSize: 17,
                          fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: TimeSegmentInput(
                        key: const ValueKey('earliest-dropoff'),
                        initialTime: _earliestDropoff,
                        onClosingDropdowns: () => _openOnly('none'),
                        onChanged: (t) => setState(() => _earliestDropoff = t),
                      ),
                    ),
                  ],
                  if (_earlyDropoffType == 'Fixed fee') ...[
                    const SizedBox(height: 16),
                    _buildTextField(
                      label: 'Early Drop-off Fee Amount',
                      controller: _earlyDropoffAmountController,
                      keyboardType: TextInputType.number,
                      prefixText: '₱ ',
                    ),
                  ],
                ],
                const SizedBox(height: 16),
                _buildDropdown(
                  label: 'Late Pick-up Fee',
                  layerLink: _lateFeeLink,
                  value: [_lateFeeType],
                  items: _lateFeeTypes.keys.toList(),
                  dropdownOpen: lateFeeDropdownOpen,
                  toggleDropdown: () {
                    final opening = !lateFeeDropdownOpen;
                    _openOnly(opening ? 'lateFee' : 'none');
                    if (opening) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (!mounted || !_scrollController.hasClients) return;
                        _scrollController.animateTo(
                          _scrollController.position.maxScrollExtent,
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOut,
                        );
                      });
                    }
                  },
                  onChanged: (val) {
                    setState(() => _lateFeeType = val[0]);
                  },
                ),
                // Room to scroll so all 5 options fit below the field
                if (lateFeeDropdownOpen) const SizedBox(height: 260),
                if (_lateFeeType == 'Per hour' ||
                    _lateFeeType == 'Fixed rate') ...[
                  const SizedBox(height: 16),
                  _buildTextField(
                    label: _lateFeeType == 'Per hour'
                        ? 'Late Fee Amount (per hour)'
                        : 'Late Fee Amount',
                    controller: _lateFeeAmountController,
                    keyboardType: TextInputType.number,
                    prefixText: '₱ ',
                  ),
                ],
              ],
            ],
          ),
        ),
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
                onPressed: _isSaving ? null : _saveService,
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
      ),
    );
  }
}
