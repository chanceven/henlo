// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'furrent_booking_detail_screen.dart';
import '../ph_time.dart';

class FurrentBookingsScreen extends StatefulWidget {
  const FurrentBookingsScreen({super.key});

  @override
  State<FurrentBookingsScreen> createState() => _FurrentBookingsScreenState();
}

class _FurrentBookingsScreenState extends State<FurrentBookingsScreen> {
  final supabase = Supabase.instance.client;

  bool isLoading = true;
  List<Map<String, dynamic>> upcomingBookings = [];
  List<Map<String, dynamic>> pastBookings = [];

  int selectedTabIndex = 0;

  List<Map<String, dynamic>> furrentPets = [];
  String? selectedPetId;
  bool showPetOptions = false;

  final OverlayPortalController _petDropdownController =
      OverlayPortalController();
  final LayerLink _layerLink = LayerLink();

  @override
  void initState() {
    super.initState();
    _loadBookings();
    _loadFurrentPets();
  }

  Future<void> _loadFurrentPets() async {
    try {
      final currentUser = supabase.auth.currentUser;
      if (currentUser == null) return;
      final currentUserId = currentUser.id;
      final response =
          await supabase.from('pets').select().eq('furrent_id', currentUserId);

      if (!mounted) return;
      setState(() {
        furrentPets =
            (response as List).map((e) => e as Map<String, dynamic>).toList();
      });
    } catch (e) {
      debugPrint('Error loading furrent pets: $e');
    }
  }

  Future<void> _loadBookings() async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) throw 'User not logged in';

      final bookingsQuery = await supabase
          .from('bookings')
          .select(
              '*, pets(name), services(service_name, service_type), pawtners(full_name, business_name, profile_picture_url)')
          .eq('furrent_id', user.id)
          .order('scheduled_start', ascending: true);

      final upcoming = <Map<String, dynamic>>[];
      final past = <Map<String, dynamic>>[];

      for (var booking in bookingsQuery as List) {
        final b = booking as Map<String, dynamic>;

        var status = b['status'] as String? ?? 'Upcoming';
        b['status'] = status;

        if (status == 'Upcoming') {
          upcoming.add(b);
        } else {
          past.add(b);
        }
      }

      past.sort((a, b) {
        final aTime =
            DateTime.tryParse(a['scheduled_start'] ?? '') ?? DateTime.now();
        final bTime =
            DateTime.tryParse(b['scheduled_start'] ?? '') ?? DateTime.now();
        return bTime.compareTo(aTime); // descending
      });

      if (!mounted) return;
      setState(() {
        upcomingBookings = upcoming;
        pastBookings = past;
        isLoading = false;
      });
    } catch (e) {
      debugPrint('Error loading bookings: $e');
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

  void _hideDropdowns() {
    if (showPetOptions) {
      setState(() {
        showPetOptions = false;
      });
    }
  }

  Widget customText(String text,
      {double fontSize = 14,
      FontWeight fontWeight = FontWeight.normal,
      Color color = const Color(0xFF000000),
      TextAlign textAlign = TextAlign.center}) {
    return Text(
      text,
      style: GoogleFonts.dosis(
        textStyle:
            TextStyle(fontSize: fontSize, fontWeight: fontWeight, color: color),
      ),
      textAlign: textAlign,
    );
  }

  Widget _buildPetFilterDropdown() {
    if (furrentPets.isEmpty) return const SizedBox();

    final selectedPet = furrentPets.cast<Map<String, dynamic>?>().firstWhere(
          (pet) => pet?['id'].toString() == selectedPetId,
          orElse: () => null,
        );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: CompositedTransformTarget(
        link: _layerLink,
        child: OverlayPortal(
          controller: _petDropdownController,
          overlayChildBuilder: (BuildContext context) {
            return Stack(
              children: [
                // 1. Transparent full-screen layer that captures taps outside the dropdown
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () {
                    _petDropdownController.hide();
                  },
                  child: const SizedBox.expand(),
                ),

                // 2. The floating dropdown menu
                Positioned(
                  width: MediaQuery.of(context).size.width - 32,
                  child: CompositedTransformFollower(
                    link: _layerLink,
                    showWhenUnlinked: false,
                    offset: const Offset(0, 52),
                    child: Material(
                      elevation: 8,
                      borderRadius: BorderRadius.circular(12),
                      color: const Color(0xFFFFFFFF),
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFFFF),
                          border: Border.all(color: const Color(0xFF6E4B3A)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GestureDetector(
                              onTap: () {
                                setState(() => selectedPetId = null);
                                _petDropdownController.hide();
                              },
                              child: Container(
                                width: double.infinity,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                alignment: Alignment.center,
                                child: Text(
                                  'All Pets',
                                  style: GoogleFonts.dosis(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF6E4B3A),
                                  ),
                                ),
                              ),
                            ),
                            ...furrentPets.map((pet) {
                              final isSelected =
                                  selectedPetId == pet['id'].toString();
                              return GestureDetector(
                                onTap: () {
                                  setState(() =>
                                      selectedPetId = pet['id'].toString());
                                  _petDropdownController.hide();
                                },
                                child: Container(
                                  width: double.infinity,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                  alignment: Alignment.center,
                                  color: isSelected
                                      ? const Color(0xFF6E4B3A)
                                          .withValues(alpha: 0.2)
                                      : Colors.transparent,
                                  child: Text(
                                    pet['name'],
                                    style: GoogleFonts.dosis(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF6E4B3A),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
          child: GestureDetector(
            onTap: () {
              _petDropdownController.toggle();
            },
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFFFF),
                border: Border.all(color: const Color(0xFF6E4B3A)),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      selectedPetId == null
                          ? 'All Pets'
                          : selectedPet?['name'] ?? 'All Pets',
                      style: GoogleFonts.dosis(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF6E4B3A),
                      ),
                    ),
                  ),
                  Icon(
                    _petDropdownController.isShowing
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    color: const Color(0xFF6E4B3A),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tabs = ['Upcoming', 'Past'];
    final baseBookings =
        selectedTabIndex == 0 ? upcomingBookings : pastBookings;
    final bookingsToShow = selectedPetId == null
        ? baseBookings
        : baseBookings
            .where((b) => b['pet_id']?.toString() == selectedPetId)
            .toList();

    return GestureDetector(
      onTap: _hideDropdowns,
      behavior: HitTestBehavior.opaque,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8F8F8),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(
            'Bookings',
            style: GoogleFonts.dosis(
              textStyle: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w600,
                color: Color(0xFF6E4B3A),
              ),
            ),
          ),
          centerTitle: true,
          backgroundColor: const Color(0xFFF8F8F8),
          elevation: 0,
          iconTheme: const IconThemeData(color: Color(0xFF6E4B3A)),
        ),
        body: isLoading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      children: List.generate(tabs.length, (index) {
                        final isSelected = selectedTabIndex == index;
                        return Expanded(
                          child: GestureDetector(
                            onTap: () {
                              setState(() => selectedTabIndex = index);
                            },
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 8),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? const Color(0xFF6E4B3A)
                                    : const Color(0xFFF2F2F2),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Center(
                                child: Text(
                                  tabs[index],
                                  style: GoogleFonts.dosis(
                                    fontSize: 18,
                                    fontWeight: isSelected
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    color: isSelected
                                        ? const Color(0xFFDDC7A9)
                                        : const Color(0xFF6E4B3A),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildPetFilterDropdown(),
                  const SizedBox(height: 8),
                  Expanded(
                    child: bookingsToShow.isEmpty
                        ? Center(
                            child: Text(
                              'No bookings',
                              style: GoogleFonts.dosis(
                                fontSize: 16,
                                color: const Color(0xFF6E4B3A),
                              ),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: bookingsToShow.length,
                            itemBuilder: (context, index) {
                              final booking = bookingsToShow[index];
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

                              final serviceName = booking['service_name'] ??
                                  service?['service_name'] ??
                                  '';
                              final businessName =
                                  pawtner?['business_name'] ?? '';
                              final profileUrl =
                                  pawtner?['profile_picture_url'];

                              final status = booking['status'];
                              final isOngoing = status == 'Upcoming' &&
                                  scheduledStart != null &&
                                  !PhTime.now().isBefore(scheduledStart);

                              return GestureDetector(
                                onTap: () async {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) =>
                                          FurrentBookingDetailsScreen(
                                              booking: booking),
                                    ),
                                  );
                                  if (mounted) _loadBookings();
                                },
                                child: Container(
                                  margin:
                                      const EdgeInsets.symmetric(vertical: 4),
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFFFFF),
                                    borderRadius: BorderRadius.circular(12),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0x1F000000),
                                        blurRadius: 4,
                                        offset: Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Container(
                                        width: 100,
                                        height: 100,
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          color: const Color(0xFF6E4B3A),
                                          image: profileUrl != null
                                              ? DecorationImage(
                                                  image:
                                                      NetworkImage(profileUrl),
                                                  fit: BoxFit.cover,
                                                )
                                              : null,
                                        ),
                                        child: profileUrl == null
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
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    serviceName,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: GoogleFonts.dosis(
                                                        fontSize: 18,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: const Color(
                                                            0xFF6E4B3A)),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                if (selectedTabIndex == 1 ||
                                                    isOngoing)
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
                                                      color: (() {
                                                        if (status ==
                                                            'Completed') {
                                                          return const Color(
                                                              0xFF2E7D32);
                                                        }
                                                        if (status ==
                                                            'Cancelled') {
                                                          return const Color(
                                                              0xFF8B0000);
                                                        }
                                                        if (status ==
                                                            'Missed') {
                                                          return const Color(
                                                              0xFFFFB300);
                                                        }
                                                        return const Color(
                                                            0xFF6E4B3A);
                                                      })(),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              8),
                                                    ),
                                                    child: Text(
                                                      isOngoing
                                                          ? 'Ongoing'
                                                          : status,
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
                                            Text(
                                              businessName,
                                              style: GoogleFonts.dosis(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w500,
                                                  color:
                                                      const Color(0xFF6E4B3A)),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              'Pet: ${pet?['name'] ?? ''}',
                                              style: GoogleFonts.dosis(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w500,
                                                  color:
                                                      const Color(0xFF6E4B3A)),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              formattedDate,
                                              style: GoogleFonts.dosis(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w500,
                                                  color:
                                                      const Color(0xFF6E4B3A)),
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
                  ),
                ],
              ),
      ),
    );
  }
}
