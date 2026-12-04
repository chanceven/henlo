import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'furrent_pawtner_ratings_screen.dart';
import 'chat_screen.dart';
import 'furrent_add_pet_screen.dart';
import 'furrent_book_appointment_screen.dart';
import 'furrent_book_boarding_screen.dart';

class FurrentPawtnerDetailScreen extends StatefulWidget {
  final String pawtnerId;
  final String? initialServiceId;
  final String? initialTab;

  const FurrentPawtnerDetailScreen({
    super.key,
    required this.pawtnerId,
    this.initialServiceId,
    this.initialTab,
  });

  @override
  State<FurrentPawtnerDetailScreen> createState() =>
      _FurrentPawtnerDetailScreenState();
}

class _FurrentPawtnerDetailScreenState extends State<FurrentPawtnerDetailScreen>
    with TickerProviderStateMixin {
  final supabase = Supabase.instance.client;
  bool isLoading = true;
  Map<String, dynamic>? pawtner;
  Map<String, List<Map<String, dynamic>>> servicesByType = {};
  late final TabController _tabController =
      TabController(length: serviceTypes.length, vsync: this);
  int _lastTabIndex = 0;
  bool _openingChat = false;
  late final Future<({double average, int count})> _ratingFuture =
      _getAverageRating(widget.pawtnerId);
  List<String> serviceTypes = ['Grooming', 'Boarding', 'Training'];
  final Map<String, GlobalKey> _serviceKeys = {};
  String? _serviceIdToScroll;
  List<Map<String, dynamic>> furrentPets = [];

  String? _highlightedServiceId;
  late final AnimationController _pulseController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
  );
  late final Animation<double> _pulse = TweenSequence<double>([
    for (var i = 0; i < 3; i++) ...[
      TweenSequenceItem(
        tween: Tween(begin: 0.0, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 1,
      ),
    ],
  ]).animate(_pulseController);
  String _storeHours = '';

  @override
  void initState() {
    super.initState();
    _tabController.addListener(() {
      if (_tabController.index != _lastTabIndex && mounted) {
        setState(() => _lastTabIndex = _tabController.index);
      }
    });
    _loadPawtnerDetails();
    _loadFurrentPets();
  }

  String get _pawtnerDisplayName {
    final business = (pawtner?['business_name'] ?? '').toString().trim();
    if (business.isNotEmpty) return business;
    return (pawtner?['full_name'] ?? 'Pawtner').toString();
  }

  String _normalizeType(dynamic raw) {
    final t = (raw ?? '').toString().trim();
    if (t.isEmpty) return 'Other';
    return t[0].toUpperCase() + t.substring(1).toLowerCase();
  }

  String _formatTime(String t) {
    final parts = t.split(':');
    final h = int.parse(parts[0]);
    final m = int.parse(parts[1]);
    final suffix = h < 12 ? 'AM' : 'PM';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return m == 0
        ? '$h12 $suffix'
        : '$h12:${m.toString().padLeft(2, '0')} $suffix';
  }

  String _buildStoreHours(List rows) {
    if (rows.isEmpty) return '';
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final hoursByDay = <String, String>{};
    for (final r in rows) {
      final open = r['open_time']?.toString();
      final close = r['close_time']?.toString();
      if (r['is_open'] == true && open != null && close != null) {
        hoursByDay[r['day_of_week'].toString()] =
            '${_formatTime(open)}–${_formatTime(close)}';
      }
    }

    final labelsByHours = <String, List<String>>{};
    int i = 0;
    while (i < days.length) {
      final hours = hoursByDay[days[i]];
      if (hours == null) {
        i++;
        continue;
      }
      int j = i;
      while (j + 1 < days.length && hoursByDay[days[j + 1]] == hours) {
        j++;
      }
      final label = i == j ? days[i] : '${days[i]}–${days[j]}';
      labelsByHours.putIfAbsent(hours, () => []).add(label);
      i = j + 1;
    }

    return labelsByHours.entries
        .map((e) => '${e.value.join(', ')} ${e.key}')
        .join('\n');
  }

  bool _petPickerOpen = false;

  void _showToast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9)),
        ),
        backgroundColor: const Color(0xFF6E4B3A),
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.fromLTRB(
            16, 0, 16, 80 + MediaQuery.of(context).padding.bottom),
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

  Future<void> _loadPawtnerDetails() async {
    setState(() => isLoading = true);

    try {
      final pawtnerResponse = await supabase
          .from('pawtners')
          .select()
          .eq('id', widget.pawtnerId)
          .single();

      final servicesResponse = await supabase
          .from('services')
          .select()
          .eq('pawtner_id', widget.pawtnerId)
          .eq('is_public', true);

      final hoursResponse = await supabase
          .from('pawtner_hours')
          .select('day_of_week, is_open, open_time, close_time')
          .eq('pawtner_id', widget.pawtnerId);

      if (!mounted) return;

      pawtner = pawtnerResponse as Map<String, dynamic>?;
      _storeHours = _buildStoreHours(hoursResponse as List);

      final services = (servicesResponse as List)
          .map((e) => e as Map<String, dynamic>)
          .toList();

      servicesByType.clear();
      for (var s in services) {
        final type = _normalizeType(s['service_type']);
        if (!servicesByType.containsKey(type)) {
          servicesByType[type] = [];
        }
        servicesByType[type]!.add(s);
      }

      if (widget.initialServiceId != null) {
        _serviceIdToScroll = widget.initialServiceId;
        _highlightedServiceId = widget.initialServiceId;

        for (int i = 0; i < serviceTypes.length; i++) {
          final type = serviceTypes[i];
          final list = servicesByType[type] ?? [];
          if (list.any((s) => s['id'].toString() == widget.initialServiceId)) {
            _tabController.index = i;
            break;
          }
        }

        WidgetsBinding.instance.addPostFrameCallback((_) {
          Future.delayed(const Duration(milliseconds: 200), () {
            if (!mounted) return;
            final key = _serviceKeys[_serviceIdToScroll!];
            final cardContext = key?.currentContext;
            if (cardContext != null && cardContext.mounted) {
              final list = Scrollable.maybeOf(cardContext);
              final card = cardContext.findRenderObject();
              if (list != null && card != null) {
                list.position.ensureVisible(
                  card,
                  alignment: 0.1,
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOut,
                );
              }
            }
          });

          Future.delayed(const Duration(milliseconds: 500), () {
            if (!mounted) return;
            _pulseController.forward(from: 0).whenComplete(() {
              if (!mounted) return;
              setState(() => _highlightedServiceId = null);
            });
          });
        });
      } else if (widget.initialTab != null) {
        final tabIndex = serviceTypes.indexOf(widget.initialTab!);
        if (tabIndex != -1) _tabController.index = tabIndex;
      }

      if (!mounted) return;
      setState(() => isLoading = false);
    } catch (e) {
      debugPrint('Error loading pawtner details: $e');
      if (!mounted) return;
      setState(() => isLoading = false);
      _showToast('Failed to load pawtner details.');
    }
  }

  Future<void> _loadFurrentPets() async {
    final currentUserId = supabase.auth.currentUser?.id;
    if (currentUserId == null) return;

    try {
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

  Future<({double average, int count})> _getAverageRating(
      String pawtnerId) async {
    try {
      final reviewResponse = await supabase
          .from('bookings')
          .select('rating')
          .eq('pawtner_id', pawtnerId)
          .not('rating', 'is', null);

      final ratings =
          (reviewResponse as List).map((e) => e['rating'] as int).toList();

      final average = ratings.isNotEmpty
          ? ratings.reduce((a, b) => a + b) / ratings.length
          : 0.0;
      return (average: average, count: ratings.length);
    } catch (e) {
      debugPrint('Error fetching rating: $e');
      return (average: 0.0, count: 0);
    }
  }

  Widget _bookingScreen(String serviceId, String petId, bool isBoarding) {
    return isBoarding
        ? FurrentBookBoardingScreen(
            pawtnerId: pawtner!['id'],
            serviceId: serviceId,
            petId: petId,
            pawtnerName: _pawtnerDisplayName,
          )
        : FurrentBookAppointmentScreen(
            pawtnerId: pawtner!['id'],
            serviceId: serviceId,
            petId: petId,
            pawtnerName: _pawtnerDisplayName,
          );
  }

  void _showSelectPetModal(String serviceId, bool isBoarding) {
    if (_petPickerOpen) return;
    _petPickerOpen = true;
    int selectedIndex = furrentPets.length > 1 ? 1 : 0;
    bool navigating = false;
    final wheelController = FixedExtentScrollController(
      initialItem: furrentPets.length > 1 ? 1 : 0,
    );

    showDialog(
      context: context,
      builder: (_) {
        return Dialog(
          backgroundColor: Colors.transparent,
          child: Container(
            height: 210,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Text(
                  'Select Pet',
                  style: GoogleFonts.dosis(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF6E4B3A),
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: StatefulBuilder(
                    builder: (context, setStateSB) {
                      return ListWheelScrollView.useDelegate(
                        controller: wheelController,
                        itemExtent: 50,
                        diameterRatio: 100,
                        perspective: 0.001,
                        physics: const FixedExtentScrollPhysics(),
                        onSelectedItemChanged: (index) {
                          setStateSB(() {
                            selectedIndex = index;
                          });
                        },
                        childDelegate: ListWheelChildBuilderDelegate(
                          builder: (context, index) {
                            final isAddPet = index == furrentPets.length;
                            final isSelected = index == selectedIndex;

                            if (isAddPet) {
                              return Center(
                                child: GestureDetector(
                                  onTap: () async {
                                    if (navigating) return;
                                    navigating = true;
                                    final newPetId = await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            const FurrentAddPetScreen(
                                          isBookingFlow: true,
                                        ),
                                      ),
                                    );

                                    navigating = false;
                                    if (newPetId == null) return;
                                    _loadFurrentPets();
                                    if (!context.mounted) return;
                                    navigating = true;

                                    Navigator.pop(context);

                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => _bookingScreen(
                                            serviceId, newPetId, isBoarding),
                                      ),
                                    );
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 64, vertical: 6),
                                    decoration: isSelected
                                        ? BoxDecoration(
                                            color: const Color(0xFF6E4B3A),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          )
                                        : null,
                                    child: Text(
                                      '+ Add Pet',
                                      style: GoogleFonts.dosis(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                        color: isSelected
                                            ? const Color(0xFFDDC7A9)
                                            : Colors.grey,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }

                            final pet = furrentPets[index];

                            return Center(
                              child: GestureDetector(
                                onTap: () {
                                  if (navigating) return;
                                  navigating = true;
                                  Navigator.pop(context);
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => _bookingScreen(
                                          serviceId, pet['id'], isBoarding),
                                    ),
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 64, vertical: 6),
                                  decoration: isSelected
                                      ? BoxDecoration(
                                          color: const Color(0xFF6E4B3A),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        )
                                      : null,
                                  child: Text(
                                    '${pet['name']} (${pet['type']})',
                                    style: GoogleFonts.dosis(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: isSelected
                                          ? const Color(0xFFDDC7A9)
                                          : Colors.grey,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                          childCount: furrentPets.length + 1,
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ).whenComplete(() => _petPickerOpen = false);
  }

  Widget _buildServiceCard(Map<String, dynamic> service) {
    final serviceId = service['id'].toString();
    _serviceKeys.putIfAbsent(serviceId, () => GlobalKey());
    final isHighlighted = _highlightedServiceId == serviceId;

    final serviceName = service['service_name'] ?? 'Service';
    final description = service['description'] ?? '';
    final price = service['price']?.toStringAsFixed(0) ?? '0';
    final durationMinutes = service['duration_minutes'] ?? 0;
    final serviceType = _normalizeType(service['service_type']);

    String durationText;
    if (durationMinutes < 60) {
      durationText = '$durationMinutes minutes';
    } else {
      final hours = durationMinutes ~/ 60;
      final minutes = durationMinutes % 60;
      durationText = minutes == 0
          ? '$hours ${hours == 1 ? 'hour' : 'hours'}'
          : '$hours ${hours == 1 ? 'hour' : 'hours'} $minutes minutes';
    }

    const brown = Color(0xFF6E4B3A);
    const tan = Color(0xFFDDC7A9);
    const white = Color(0xFFFFFFFF);

    return GestureDetector(
      onHorizontalDragEnd: (details) {
        final currentIndex = serviceTypes.indexOf(serviceType);
        if (details.primaryVelocity != null) {
          if (details.primaryVelocity! < 0) {
            if (currentIndex < serviceTypes.length - 1) {
              _tabController.animateTo(currentIndex + 1);
              setState(() {});
            }
          } else if (details.primaryVelocity! > 0) {
            if (currentIndex > 0) {
              _tabController.animateTo(currentIndex - 1);
              setState(() {});
            }
          }
        }
      },
      child: AnimatedBuilder(
        key: _serviceKeys[serviceId],
        animation:
            isHighlighted ? _pulse : const AlwaysStoppedAnimation<double>(0),
        builder: (context, _) {
          final t = isHighlighted ? _pulse.value : 0.0;
          final cardColor = Color.lerp(white, brown, t)!;
          final textColor = Color.lerp(brown, tan, t)!;
          final buttonColor = _acceptingBookings
              ? Color.lerp(brown, tan, t)!
              : const Color(0xFFE0E0E0);
          final buttonTextColor = _acceptingBookings
              ? Color.lerp(tan, brown, t)!
              : const Color(0xFF9E9E9E);

          return Container(
            margin: const EdgeInsets.symmetric(vertical: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 4,
                  offset: Offset(0, 2),
                )
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        serviceName,
                        style: GoogleFonts.dosis(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: textColor,
                        ),
                      ),
                    ),
                    IntrinsicWidth(
                      child: Text(
                        '₱$price',
                        style: GoogleFonts.dosis(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: textColor,
                        ).copyWith(
                            fontFamilyFallback: const ['Roboto', 'Arial']),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: GoogleFonts.dosis(
                    fontSize: 15,
                    fontWeight: FontWeight.w400,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Duration: $durationText',
                        style: GoogleFonts.dosis(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: textColor,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () {
                        if (!_acceptingBookings) return;
                        _showSelectPetModal(
                            serviceId, serviceType == 'Boarding');
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 6),
                        decoration: BoxDecoration(
                          color: buttonColor,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Book Now',
                          style: GoogleFonts.dosis(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: buttonTextColor,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _formatAreas(String raw) {
    const metroManila = [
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
      'Valenzuela',
    ];
    final selected =
        raw.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toSet();
    final excluded =
        metroManila.where((city) => !selected.contains(city)).toList();

    if (excluded.isEmpty) return 'All of Metro Manila';
    if (excluded.length < metroManila.length / 2) {
      return 'Metro Manila except ${excluded.join(', ')}';
    }
    return raw;
  }

  TableRow _infoTableRow(String label, String value,
      {bool singleLine = false, VoidCallback? onTap}) {
    final style = GoogleFonts.dosis(
      fontSize: 17,
      fontWeight: FontWeight.w400,
      color: const Color(0xFF6E4B3A),
    );
    return TableRow(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.only(top: 8, right: 12),
            child: Text(
              label,
              style: style.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              value,
              maxLines: singleLine ? 1 : null,
              overflow: singleLine ? TextOverflow.ellipsis : null,
              style: style,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader() {
    if (pawtner == null) return const SizedBox();
    return _buildHeaderInner();
  }

  Widget _buildHeaderInner() {
    final businessName = pawtner?['business_name'] ?? '';
    final pawtnerFullName = pawtner?['full_name'] ?? 'Pawtner';
    final displayName =
        businessName.isNotEmpty ? businessName : pawtnerFullName;

    final ratingFuture = _ratingFuture;
    final businessAddress = pawtner?['business_address'] ?? '';
    final availableAreas = pawtner?['available_areas'] ?? '';

    final fullAddress = businessAddress.toString().trim();
    final addressParts = fullAddress
        .split(',')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    final displayAddress = addressParts.length >= 4
        ? '${addressParts.first}, ${addressParts[addressParts.length - 3]}'
        : fullAddress;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                displayName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.dosis(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF6E4B3A),
                ),
              ),
            ),
            const SizedBox(width: 12),
            FutureBuilder<({double average, int count})>(
              future: ratingFuture,
              builder: (context, snapshot) {
                final rating = snapshot.data?.average ?? 0.0;
                final count = snapshot.data?.count ?? 0;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => FurrentPawtnerRatingsScreen(
                            pawtnerId: widget.pawtnerId),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Row(
                      children: [
                        const Icon(Icons.star,
                            color: Color(0xFF6E4B3A), size: 22),
                        const SizedBox(width: 4),
                        Text(
                          '${rating.toStringAsFixed(1)} ($count)',
                          style: GoogleFonts.dosis(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF6E4B3A),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 8),
        Table(
          columnWidths: const {
            0: IntrinsicColumnWidth(),
            1: FlexColumnWidth(),
          },
          children: [
            if (fullAddress.isNotEmpty)
              _infoTableRow('Address:', displayAddress,
                  singleLine: true, onTap: () => _openMap(fullAddress)),
            if (_storeHours.isNotEmpty)
              _infoTableRow('Store Hours:', _storeHours),
            if (availableAreas.toString().trim().isNotEmpty)
              _infoTableRow('Home Service\nAreas:',
                  _formatAreas(availableAreas.toString())),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildPillTabs() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: List.generate(serviceTypes.length, (index) {
          final isSelected = _tabController.index == index;
          return Expanded(
            child: GestureDetector(
              onTap: () {
                _tabController.animateTo(index);
                setState(() {});
              },
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0xFF6E4B3A)
                      : const Color(0xFFFFFFFF),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF6E4B3A),
                    width: 1.5,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  serviceTypes[index],
                  textAlign: TextAlign.center,
                  style: GoogleFonts.dosis(
                    fontWeight: FontWeight.w600,
                    color: isSelected
                        ? const Color(0xFFDDC7A9)
                        : const Color(0xFF6E4B3A),
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  bool get _unavailable => pawtner != null && pawtner!['verified'] != true;

  bool get _acceptingBookings => pawtner?['accepting_bookings'] != false;

  String? get _closureText {
    final from = DateTime.tryParse(pawtner?['closed_from']?.toString() ?? '');
    final reopens = DateTime.tryParse(pawtner?['reopens_on']?.toString() ?? '');
    if (from == null || reopens == null) return null;

    final today = DateUtils.dateOnly(DateTime.now());
    if (!today.isBefore(reopens)) return null;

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
    final reopensText = '${months[reopens.month - 1]} ${reopens.day}';

    if (!today.isBefore(from)) {
      return 'Temporarily closed · Reopens $reopensText';
    }

    final lastDay = reopens.subtract(const Duration(days: 1));
    final fromText = '${months[from.month - 1]} ${from.day}';
    final String range;
    if (DateUtils.isSameDay(from, lastDay)) {
      range = fromText;
    } else if (from.month == lastDay.month) {
      range = '$fromText – ${lastDay.day}';
    } else {
      range = '$fromText – ${months[lastDay.month - 1]} ${lastDay.day}';
    }
    return 'Closed $range · Reopens $reopensText';
  }

  String? get _bannerText =>
      !_acceptingBookings ? 'Not accepting bookings right now.' : _closureText;

  bool get _showBanner => _bannerText != null;

  @override
  Widget build(BuildContext context) {
    if (!isLoading && _unavailable) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8F8F8),
        appBar: AppBar(
          backgroundColor: const Color(0xFFF8F8F8),
          elevation: 0,
          iconTheme: const IconThemeData(color: Color(0xFF6E4B3A)),
        ),
        body: Center(
          child: Text(
            'This Pawtner is currently unavailable.',
            style: GoogleFonts.dosis(
              fontSize: 18,
              color: const Color(0xFF6E4B3A),
            ),
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: const Color(0xFFF8F8F8),
      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF6E4B3A)),
            )
          : Stack(
              children: [
                Column(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: double.infinity,
                          height: _showBanner ? 231 : 184,
                          decoration: BoxDecoration(
                            image:
                                (pawtner?['profile_picture_url']?.toString() ??
                                            '')
                                        .isNotEmpty
                                    ? DecorationImage(
                                        image: NetworkImage(
                                            pawtner!['profile_picture_url']
                                                .toString()),
                                        fit: BoxFit.cover,
                                      )
                                    : null,
                            color: const Color(0xFFDDC7A9),
                          ),
                        ),
                        Container(
                          width: double.infinity,
                          height: _showBanner ? 231 : 184,
                          color: Colors.black.withValues(alpha: 0.5),
                        ),
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: AppBar(
                            backgroundColor: Colors.transparent,
                            elevation: 0,
                            leading: IconButton(
                              icon: const Icon(Icons.arrow_back,
                                  color: Color(0xFFDDC7A9)),
                              onPressed: () => Navigator.pop(context),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 104, 16, 0),
                          child: Stack(
                            children: [
                              if (_showBanner)
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 4),
                                  child: Container(
                                    padding: const EdgeInsets.fromLTRB(
                                        15, 13, 15, 31),
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFF3EADF),
                                      borderRadius:
                                          BorderRadius.all(Radius.circular(12)),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.event_busy_outlined,
                                            color: Color(0xFF6E4B3A), size: 25),
                                        const SizedBox(width: 11),
                                        Expanded(
                                          child: Text(
                                            _bannerText!,
                                            style: GoogleFonts.dosis(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w600,
                                              color: const Color(0xFF6E4B3A),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              Padding(
                                padding:
                                    EdgeInsets.only(top: _showBanner ? 47 : 0),
                                child: Card(
                                  elevation: 4,
                                  color: const Color(0xFFFFFFFF),
                                  surfaceTintColor: const Color(0x00000000),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12)),
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: _buildHeader(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Column(
                          children: [
                            _buildPillTabs(),
                            const SizedBox(height: 12),
                            Expanded(
                              child: TabBarView(
                                controller: _tabController,
                                children: serviceTypes.map((type) {
                                  final services = servicesByType[type] ?? [];
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16),
                                    child: services.isEmpty
                                        ? Center(
                                            child: Text(
                                              'No services available',
                                              style: GoogleFonts.dosis(
                                                  fontSize: 16,
                                                  color:
                                                      const Color(0xFF6E4B3A)),
                                            ),
                                          )
                                        : ListView.builder(
                                            itemCount: services.length,
                                            padding: EdgeInsets.only(
                                              bottom: 90 +
                                                  MediaQuery.of(context)
                                                      .padding
                                                      .bottom,
                                            ),
                                            itemBuilder: (context, index) =>
                                                _buildServiceCard(
                                                    services[index]),
                                          ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                if (pawtner != null)
                  Positioned(
                    bottom: 16 + MediaQuery.of(context).padding.bottom,
                    left: 16,
                    right: 16,
                    child: GestureDetector(
                      onTap: () async {
                        if (_openingChat) return;
                        final currentUserId = supabase.auth.currentUser?.id;
                        if (currentUserId == null) {
                          _showToast(
                              'Your session expired. Please log in again.');
                          return;
                        }
                        final pawtnerId = pawtner!['id'];

                        String? conversationId;
                        _openingChat = true;

                        try {
                          final existing = await supabase
                              .from('conversations')
                              .select()
                              .eq('furrent_id', currentUserId)
                              .eq('pawtner_id', pawtnerId)
                              .maybeSingle();

                          if (existing != null) {
                            conversationId = existing['id'];
                          }
                        } catch (e) {
                          debugPrint(
                              'Error checking existing conversation: $e');
                          _showToast('Failed to open chat. Please try again.');
                          return;
                        } finally {
                          _openingChat = false;
                        }

                        if (!context.mounted) return;

                        final displayName =
                            (pawtner!['business_name'] ?? '').isNotEmpty
                                ? pawtner!['business_name']
                                : pawtner!['full_name'];

                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ChatScreen(
                              conversationId: conversationId,
                              otherUserId: pawtnerId,
                              otherUserName: displayName,
                              otherUserAvatar:
                                  pawtner!['profile_picture_url'] ?? '',
                              currentUserType: 'furrent',
                              isDeletedAccount: false,
                            ),
                          ),
                        );
                      },
                      child: Container(
                        height: 50,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xFF6E4B3A),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Chat with Pawtner',
                          style: GoogleFonts.dosis(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFFDDC7A9),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _tabController.dispose();
    super.dispose();
  }
}
