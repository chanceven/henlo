import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../main.dart' show openPendingNotification;
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';

import 'pawtner_bookings_screen.dart';
import 'pawtner_messages_screen.dart';
import 'pawtner_profile_screen.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'pawtner_booking_detail_screen.dart';
import 'pawtner_business_details_screen.dart';
import 'support_screen.dart';
import 'pawtner_notifications_screen.dart';
import '../ph_time.dart';

class PawtnerDashboardScreen extends StatefulWidget {
  const PawtnerDashboardScreen({super.key});

  @override
  State<PawtnerDashboardScreen> createState() => _PawtnerDashboardScreenState();
}

class _PawtnerDashboardScreenState extends State<PawtnerDashboardScreen> {
  final supabase = Supabase.instance.client;
  bool isLoading = true;
  Map<String, dynamic>? pawtnerData;
  List<Map<String, dynamic>> bookingsToday = [];
  List<Map<String, dynamic>> bookingsUpcoming = [];
  double? pawtnerRating;
  int _selectedNavIndex = 0;
  int _unreadMessagesCount = 0;
  int _unreadNotificationsCount = 0;

  final List<Map<String, String>> mainServices = [
    {'service_name': 'Grooming', 'service_type': 'grooming'},
    {'service_name': 'Boarding', 'service_type': 'boarding'},
    {'service_name': 'Training', 'service_type': 'training'},
  ];

  RealtimeChannel? _bookingsChannel;
  RealtimeChannel? _pawtnerChannel;
  RealtimeChannel? _notificationsChannel;
  RealtimeChannel? _conversationsChannel;

  @override
  void initState() {
    super.initState();
    _loadData();
    _loadUnreadCount();
    _setupRealtimeBookings();
    _setupRealtimePawtner();
    _loadUnreadNotificationsCount();
    _setupRealtimeNotifications();
    _setupRealtimeConversations();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      openPendingNotification();
    });
  }

  @override
  void dispose() {
    if (_bookingsChannel != null) {
      supabase.removeChannel(_bookingsChannel!);
    }
    _notificationsChannel?.unsubscribe();
    if (_pawtnerChannel != null) {
      supabase.removeChannel(_pawtnerChannel!);
    }
    _conversationsChannel?.unsubscribe();
    super.dispose();
  }

  Future<void> _showDocumentUploadModal(
      Map<String, dynamic> pawtnerData) async {
    String? businessPermitName =
        pawtnerData['business_permit_url']?.toString().split('/').last;
    String? governmentIdName =
        pawtnerData['govt_id_url']?.toString().split('/').last;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => PopScope(
          canPop: false,
          child: Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.all(16),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: const Color(0xFFF8F8F8),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Text(
                      'Complete Your Profile',
                      style: GoogleFonts.dosis(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF6E4B3A),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: Text(
                      'Please upload your documents to start using the app.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.dosis(
                        fontSize: 14,
                        color: const Color(0xFF6E4B3A),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text('Business Permit',
                      style: GoogleFonts.dosis(
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF6E4B3A))),
                  const SizedBox(height: 6),
                  _uploadBoxModal(
                    fileName: businessPermitName,
                    onUpload: () async {
                      final name = await _uploadDocumentFromModal(
                        'permit',
                        oldUrl: pawtnerData['business_permit_url']?.toString(),
                      );
                      if (name != null && mounted) {
                        final userId = supabase.auth.currentUser?.id;
                        setModalState(() {
                          businessPermitName = name;
                          if (userId != null) {
                            pawtnerData['business_permit_url'] = supabase
                                .storage
                                .from('business_permits')
                                .getPublicUrl('$userId/business_permit.'
                                    '${name.split('.').last.toLowerCase()}');
                          }
                        });
                      }
                    },
                    onDelete: () async {
                      final user = supabase.auth.currentUser;
                      if (user == null) return;
                      try {
                        final oldUrl =
                            pawtnerData['business_permit_url']?.toString();
                        await supabase.from('pawtners').update(
                            {'business_permit_url': null}).eq('id', user.id);
                        if (oldUrl != null && oldUrl.isNotEmpty) {
                          const marker = '/business_permits/';
                          final markerIndex = oldUrl.indexOf(marker);
                          if (markerIndex != -1) {
                            final oldPath =
                                oldUrl.substring(markerIndex + marker.length);
                            await supabase.storage
                                .from('business_permits')
                                .remove([oldPath]);
                          }
                        }
                        if (!mounted) return;
                        setModalState(() => businessPermitName = null);
                      } catch (e) {
                        debugPrint('Error deleting business permit: $e');
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  Text('Government ID',
                      style: GoogleFonts.dosis(
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF6E4B3A))),
                  const SizedBox(height: 6),
                  _uploadBoxModal(
                    fileName: governmentIdName,
                    onUpload: () async {
                      final name = await _uploadDocumentFromModal(
                        'govt',
                        oldUrl: pawtnerData['govt_id_url']?.toString(),
                      );
                      if (name != null && mounted) {
                        final userId = supabase.auth.currentUser?.id;
                        setModalState(() {
                          governmentIdName = name;
                          if (userId != null) {
                            pawtnerData['govt_id_url'] = supabase.storage
                                .from('govt_ids')
                                .getPublicUrl('$userId/govt_id.'
                                    '${name.split('.').last.toLowerCase()}');
                          }
                        });
                      }
                    },
                    onDelete: () async {
                      final user = supabase.auth.currentUser;
                      if (user == null) return;
                      try {
                        final oldUrl = pawtnerData['govt_id_url']?.toString();
                        await supabase
                            .from('pawtners')
                            .update({'govt_id_url': null}).eq('id', user.id);
                        if (oldUrl != null && oldUrl.isNotEmpty) {
                          const marker = '/govt_ids/';
                          final markerIndex = oldUrl.indexOf(marker);
                          if (markerIndex != -1) {
                            final oldPath =
                                oldUrl.substring(markerIndex + marker.length);
                            await supabase.storage
                                .from('govt_ids')
                                .remove([oldPath]);
                          }
                        }
                        if (!mounted) return;
                        setModalState(() => governmentIdName = null);
                      } catch (e) {
                        debugPrint('Error deleting government ID: $e');
                      }
                    },
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: businessPermitName != null &&
                                governmentIdName != null
                            ? const Color(0xFF6E4B3A)
                            : Colors.grey,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed:
                          businessPermitName != null && governmentIdName != null
                              ? () => Navigator.pop(context)
                              : null,
                      child: Text(
                        'Done',
                        style: GoogleFonts.dosis(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFFDDC7A9),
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
    );
  }

  Widget _uploadBoxModal({
    required String? fileName,
    required VoidCallback onUpload,
    required VoidCallback onDelete,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        border: Border.all(color: const Color(0xFF6E4B3A)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          if (fileName != null)
            GestureDetector(
              onTap: onDelete,
              child: const Icon(Icons.close, color: Color(0xFF8B0000)),
            ),
          if (fileName != null) const SizedBox(width: 10),
          Expanded(
            child: Text(
              fileName ?? 'No file uploaded',
              style: GoogleFonts.dosis(
                fontSize: 14,
                color: const Color(0xFF6E4B3A),
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SizedBox(
            height: 42,
            width: 100,
            child: TextButton(
              onPressed: onUpload,
              style: TextButton.styleFrom(
                backgroundColor: const Color(0xFFDDC7A9),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              child: Text(
                'Upload',
                style: GoogleFonts.dosis(color: const Color(0xFF6E4B3A)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<String?> _uploadDocumentFromModal(String type,
      {String? oldUrl}) async {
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
                color: Colors.grey[300],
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

    if (choice == null) return null;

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
        if (image == null) return null;
        bytes = await image.readAsBytes();
        name = image.name;
      } else {
        final picked = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
          withData: true,
        );
        if (picked == null || picked.files.isEmpty) return null;
        bytes = picked.files.first.bytes;
        name = picked.files.first.name;
      }
    } catch (e) {
      debugPrint('Error picking $type file: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open camera or files.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return null;
    }

    if (bytes == null) return null;

    if (bytes.length > 6 * 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('File must be smaller than 6MB.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return null;
    }

    final user = supabase.auth.currentUser;
    if (user == null) return null;

    final ext = name.split('.').last.toLowerCase();
    final remoteFileName = type == 'permit'
        ? '${user.id}/business_permit.$ext'
        : '${user.id}/govt_id.$ext';
    final bucketName = type == 'permit' ? 'business_permits' : 'govt_ids';
    final contentType = ext == 'pdf'
        ? 'application/pdf'
        : (ext == 'png' ? 'image/png' : 'image/jpeg');

    // If an old file exists at a different path (different extension),
    // delete it first so it doesn't get orphaned in storage.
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

    try {
      await supabase.storage.from(bucketName).uploadBinary(
            remoteFileName,
            bytes,
            fileOptions: FileOptions(
              cacheControl: '3600',
              upsert: true,
              contentType: contentType,
            ),
          );
      final publicUrl =
          supabase.storage.from(bucketName).getPublicUrl(remoteFileName);

      if (type == 'permit') {
        await supabase
            .from('pawtners')
            .update({'business_permit_url': publicUrl}).eq('id', user.id);
      } else {
        await supabase
            .from('pawtners')
            .update({'govt_id_url': publicUrl}).eq('id', user.id);
      }

      return name;
    } catch (e) {
      debugPrint('Upload error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Upload failed. Please try again.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return null;
    }
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    try {
      setState(() => isLoading = true);

      final user = supabase.auth.currentUser;
      if (user == null) throw 'User not logged in';

      final pawtner = await supabase
          .from('pawtners')
          .select('*')
          .eq('id', user.id)
          .maybeSingle();

      final todayStart = PhTime.toUtc(PhTime.today());
      final todayEnd = todayStart.add(const Duration(days: 1));

      final todayBookingsQuery = await supabase
          .from('bookings')
          .select(
              '*, pets(type, name, profile_picture_url), services(service_name, service_type), furrents(*)')
          .eq('pawtner_id', user.id)
          .eq('status', 'Upcoming')
          .lt('scheduled_start', todayEnd.toIso8601String())
          .gte('scheduled_end', todayStart.toIso8601String())
          .order('scheduled_start', ascending: true);

      final todayBookings = (todayBookingsQuery as List)
          .map((b) => b as Map<String, dynamic>)
          .toList();

      final upcomingBookingsQuery = await supabase
          .from('bookings')
          .select(
              '*, pets(type, name, profile_picture_url), services(service_name, service_type), furrents(*)')
          .eq('pawtner_id', user.id)
          .eq('status', 'Upcoming')
          .gte('scheduled_start', todayEnd.toIso8601String())
          .order('scheduled_start', ascending: true);

      final upcomingBookings = (upcomingBookingsQuery as List)
          .map((b) => b as Map<String, dynamic>)
          .toList();

      if (!mounted) return;
      setState(() {
        pawtnerData = pawtner;
        bookingsToday = todayBookings;
        bookingsUpcoming = upcomingBookings;
        isLoading = false;
      });

      if (pawtner != null) {
        var current = pawtner;
        bool docsMissing(Map<String, dynamic> p) =>
            (p['business_permit_url']?.toString() ?? '').isEmpty ||
            (p['govt_id_url']?.toString() ?? '').isEmpty;

        while (mounted && docsMissing(current)) {
          await _showDocumentUploadModal(current);
          if (!mounted) return;
          final fresh = await supabase
              .from('pawtners')
              .select('*')
              .eq('id', user.id)
              .maybeSingle();
          if (fresh == null) break;
          current = fresh;
        }

        if (mounted) setState(() => pawtnerData = current);
      }
    } catch (e) {
      debugPrint('Error loading dashboard: $e');
      if (mounted) {
        setState(() => isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Oops! Something went wrong. Please try again."),
            duration: Duration(seconds: 3),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _setupRealtimePawtner() {
    final user = supabase.auth.currentUser;
    if (user == null) return;

    _pawtnerChannel = supabase
        .channel('pawtner-status-${user.id}')
        .onPostgresChanges(
          schema: 'public',
          table: 'pawtners',
          event: PostgresChangeEvent.update,
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: user.id,
          ),
          callback: (payload) {
            if (!mounted) return;
            setState(() => pawtnerData = payload.newRecord);
          },
        )
        .subscribe();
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
            column: 'pawtner_id',
            value: user.id,
          ),
          callback: (payload) async {
            await Future.delayed(const Duration(milliseconds: 300));

            if (mounted) {
              _loadData();
            }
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
            if (mounted) _loadUnreadNotificationsCount();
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
            column: 'pawtner_id',
            value: user.id,
          ),
          callback: (payload) {
            if (mounted) _loadUnreadCount();
          },
        )
        .subscribe();
  }

  Future<void> _loadUnreadCount() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;

    try {
      final data = await supabase
          .from('conversations')
          .select('unread_count_pawtner')
          .eq('pawtner_id', user.id);

      final count = (data as List).fold<int>(0, (sum, row) {
        return sum + ((row['unread_count_pawtner'] ?? 0) as num).toInt();
      });

      if (!mounted) return;
      setState(() => _unreadMessagesCount = count);
    } catch (e) {
      debugPrint('Error loading unread count: $e');
    }
  }

  Future<void> _loadUnreadNotificationsCount() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;

    try {
      final data = await supabase
          .from('notifications')
          .select('id')
          .eq('user_id', user.id)
          .eq('is_read', false);

      if (!mounted) return;
      setState(() => _unreadNotificationsCount = (data as List).length);
    } catch (e) {
      debugPrint('Error loading unread notifications count: $e');
    }
  }

  void _onNavTapped(int index) {
    setState(() => _selectedNavIndex = index);
  }

  bool _savingAccepting = false;

  Future<void> _setAcceptingBookings(bool value) async {
    final user = supabase.auth.currentUser;
    if (user == null || _savingAccepting) return;

    final previous = pawtnerData?['accepting_bookings'] != false;
    setState(() {
      _savingAccepting = true;
      pawtnerData?['accepting_bookings'] = value;
    });

    try {
      await supabase
          .from('pawtners')
          .update({'accepting_bookings': value}).eq('id', user.id);
    } catch (e) {
      debugPrint('Error updating accepting bookings: $e');
      if (!mounted) return;
      setState(() => pawtnerData?['accepting_bookings'] = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Failed to update. Please try again.',
            style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9)),
          ),
          backgroundColor: const Color(0xFF6E4B3A),
        ),
      );
    } finally {
      if (mounted) setState(() => _savingAccepting = false);
    }
  }

  Widget _getBody() {
    if (!isLoading && !_isVerified && _selectedNavIndex != 3) {
      return _buildPendingVerification();
    }
    switch (_selectedNavIndex) {
      case 0:
        return _buildHome();
      case 1:
        return const PawtnerBookingsScreen();
      case 2:
        return const PawtnerMessagesScreen();
      case 3:
        return PawtnerProfileScreen(
          verified: _isVerified,
          onProfileUpdated: () {
            _loadData();
          },
        );
      default:
        return _buildHome();
    }
  }

  bool isServiceActive(String serviceType) {
    final typeOfServiceRaw = pawtnerData?['type_of_service'];
    if (typeOfServiceRaw == null) return false;

    List<String> services = [];

    if (typeOfServiceRaw is List) {
      services = typeOfServiceRaw.map((s) => s.toString()).toList();
    } else if (typeOfServiceRaw is String) {
      services = typeOfServiceRaw.split(',').map((s) => s.trim()).toList();
    }

    return services.contains(serviceType);
  }

  Widget customText(String text,
      {double fontSize = 14,
      FontWeight fontWeight = FontWeight.normal,
      Color color = Colors.black,
      TextAlign textAlign = TextAlign.left}) {
    return Text(
      text,
      style: GoogleFonts.dosis(
        textStyle: TextStyle(
          fontSize: fontSize,
          fontWeight: fontWeight,
          color: color,
        ),
      ),
      textAlign: textAlign,
    );
  }

  bool get _isVerified => pawtnerData?['verified'] == true;

  bool get _permitRejected {
    final neither = pawtnerData?['permit_rejected'] != true &&
        pawtnerData?['govt_id_rejected'] != true;
    return neither || pawtnerData?['permit_rejected'] == true;
  }

  bool get _govtIdRejected {
    final neither = pawtnerData?['permit_rejected'] != true &&
        pawtnerData?['govt_id_rejected'] != true;
    return neither || pawtnerData?['govt_id_rejected'] == true;
  }

  String get _rejectedDocsText {
    final docs = [
      if (_permitRejected) 'Business Permit',
      if (_govtIdRejected) 'Government ID',
    ];
    return docs.join(' and ');
  }

  Future<void> _openEditProfile() async {
    if (pawtnerData == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PawtnerBusinessDetailsScreen(
          pawtnerData: Map<String, dynamic>.from(pawtnerData!),
          onProfileUpdated: (_) {},
        ),
      ),
    );
    if (!mounted) return;
    _loadData();
  }

  void _openSupport() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const SupportScreen(userType: 'pawtner'),
      ),
    );
  }

  Widget _buildPendingVerification() {
    const brown = Color(0xFF6E4B3A);
    const red = Color(0xFF8B0000);

    final revoked = pawtnerData?['revoked_at'] != null;
    final rejected = !revoked && pawtnerData?['rejected_at'] != null;
    final pending = !revoked && !rejected;
    final dynamic rawReason;
    if (revoked) {
      rawReason = pawtnerData?['revocation_reason'];
    } else {
      rawReason = pawtnerData?['rejection_reason'];
    }
    final reason = (rawReason ?? '').toString().trim();
    final bothRejected = _permitRejected && _govtIdRejected;

    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                pending ? Icons.hourglass_top : Icons.error_outline,
                size: 64,
                color: pending ? brown : red,
              ),
              const SizedBox(height: 16),
              customText(
                revoked
                    ? 'Verification Revoked'
                    : rejected
                        ? 'Documents Rejected'
                        : 'Pending Verification',
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: brown,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              if (pending)
                customText(
                  'Your documents are uploaded. Please wait 24-48 hours for verification.',
                  fontSize: 16,
                  color: brown,
                  textAlign: TextAlign.center,
                )
              else ...[
                customText(
                  rejected
                      ? 'Your $_rejectedDocsText was not approved.'
                      : 'Your Pawtner verification has been removed.',
                  fontSize: 16,
                  color: brown,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: red.withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Reason',
                        style: GoogleFonts.dosis(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: red,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        reason.isEmpty ? 'No reason provided.' : reason,
                        style: GoogleFonts.dosis(fontSize: 16, color: brown),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: brown,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: rejected ? _openEditProfile : _openSupport,
                    child: Text(
                      rejected
                          ? (bothRejected
                              ? 'Upload New Documents'
                              : 'Upload New $_rejectedDocsText')
                          : 'Contact Support',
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
                        child: customText(
                          'Hi, ${pawtnerData?['full_name']?.split(' ').first ?? ''}',
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF6E4B3A),
                        ),
                      ),
                      const SizedBox(width: 12),
                      GestureDetector(
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  const PawtnerNotificationsScreen(),
                            ),
                          );
                          if (mounted) _loadUnreadNotificationsCount();
                        },
                        behavior: HitTestBehavior.opaque,
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: Stack(
                            alignment: Alignment.centerRight,
                            clipBehavior: Clip.none,
                            children: [
                              const Icon(
                                Icons.notifications_rounded,
                                color: Color(0xFF6E4B3A),
                                size: 28,
                              ),
                              if (_unreadNotificationsCount > 0)
                                Positioned(
                                  top: 8,
                                  right: 1,
                                  child: Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: Colors.red,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: const Color(0xFFF8F8F8),
                                        width: 1.5,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Builder(builder: (context) {
                    final accepting =
                        pawtnerData?['accepting_bookings'] != false;
                    return Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 13),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3EADF),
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
                          Icon(
                            accepting
                                ? Icons.event_available_outlined
                                : Icons.event_busy_outlined,
                            color: const Color(0xFF6E4B3A),
                            size: 29,
                          ),
                          const SizedBox(width: 12),
                          Container(
                            width: 1.5,
                            height: 44,
                            color: const Color(0xFF6E4B3A),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                customText(
                                  'Accepting Bookings',
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF6E4B3A),
                                ),
                                const SizedBox(height: 2),
                                customText(
                                  accepting
                                      ? 'You\'re accepting new bookings.'
                                      : 'New bookings are paused.',
                                  fontSize: 15,
                                  color: const Color(0xFF6E4B3A),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: _savingAccepting
                                ? null
                                : () => _setAcceptingBookings(!accepting),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: 66,
                              height: 33,
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: accepting
                                    ? const Color(0xFF6E4B3A)
                                    : const Color(0xFFDDC7A9),
                                borderRadius: BorderRadius.circular(17),
                              ),
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Align(
                                    alignment: accepting
                                        ? Alignment.centerLeft
                                        : Alignment.centerRight,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6),
                                      child: customText(
                                        accepting ? 'ON' : 'OFF',
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: accepting
                                            ? const Color(0xFFFFFFFF)
                                            : const Color(0xFF6E4B3A),
                                      ),
                                    ),
                                  ),
                                  AnimatedAlign(
                                    duration: const Duration(milliseconds: 200),
                                    alignment: accepting
                                        ? Alignment.centerRight
                                        : Alignment.centerLeft,
                                    child: Container(
                                      width: 27,
                                      height: 27,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFFF8F8F8),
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
                    );
                  }),
                  const SizedBox(height: 16),
                  customText('Today\'s Bookings',
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF6E4B3A)),
                  const SizedBox(height: 12),
                  bookingsToday.isEmpty
                      ? customText('No bookings for today.',
                          fontSize: 16, color: const Color(0xFFAAAAAA))
                      : ListView.builder(
                          physics: const NeverScrollableScrollPhysics(),
                          shrinkWrap: true,
                          itemCount: bookingsToday.length,
                          itemBuilder: (context, index) {
                            final booking = bookingsToday[index];
                            final pet =
                                booking['pets'] as Map<String, dynamic>?;
                            final service =
                                booking['services'] as Map<String, dynamic>?;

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
                              behavior: HitTestBehavior.opaque,
                              onTap: () async {
                                final result = await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => PawtnerBookingDetailsScreen(
                                      booking: booking,
                                    ),
                                  ),
                                );
                                if (result == true) _loadData();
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
                                        color: const Color(0xFFDDC7A9),
                                        image:
                                            pet?['profile_picture_url'] != null
                                                ? DecorationImage(
                                                    image: NetworkImage(pet?[
                                                        'profile_picture_url']),
                                                    fit: BoxFit.cover,
                                                  )
                                                : null,
                                      ),
                                      child: pet?['profile_picture_url'] == null
                                          ? const Icon(Icons.pets,
                                              color: Color(0xFF6E4B3A),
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
                                            'Furrent: ${booking['furrent_name'] ?? booking['furrents']?['full_name'] ?? booking['guest_name'] ?? ''}',
                                            fontSize: 16,
                                            fontWeight: FontWeight.w500,
                                            color: const Color(0xFF6E4B3A),
                                          ),
                                          const SizedBox(height: 4),
                                          customText(
                                            booking['furrent_id'] == null
                                                ? 'Pet: ${booking['guest_pet_name'] ?? ''} (${booking['guest_pet_type'] ?? ''})'
                                                : 'Pet: ${pet?['name'] ?? ''} (${pet?['type'] ?? ''})',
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
                              behavior: HitTestBehavior.opaque,
                              onTap: () async {
                                final result = await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => PawtnerBookingDetailsScreen(
                                      booking: booking,
                                    ),
                                  ),
                                );
                                if (result == true) _loadData();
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
                                        color: const Color(0xFFDDC7A9),
                                        image:
                                            pet?['profile_picture_url'] != null
                                                ? DecorationImage(
                                                    image: NetworkImage(pet![
                                                        'profile_picture_url']),
                                                    fit: BoxFit.cover,
                                                  )
                                                : null,
                                      ),
                                      child: pet?['profile_picture_url'] == null
                                          ? const Icon(Icons.pets,
                                              color: Color(0xFF6E4B3A),
                                              size: 40)
                                          : null,
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            booking['service_name'] ??
                                                service?['service_name'] ??
                                                '',
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.dosis(
                                              fontSize: 18,
                                              fontWeight: FontWeight.w700,
                                              color: const Color(0xFF6E4B3A),
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          customText(
                                            'Furrent: ${booking['furrent_name'] ?? booking['furrents']?['full_name'] ?? booking['guest_name'] ?? ''}',
                                            fontSize: 16,
                                            fontWeight: FontWeight.w500,
                                            color: const Color(0xFF6E4B3A),
                                          ),
                                          const SizedBox(height: 4),
                                          customText(
                                            booking['furrent_id'] == null
                                                ? 'Pet: ${booking['guest_pet_name'] ?? ''} (${booking['guest_pet_type'] ?? ''})'
                                                : 'Pet: ${pet?['name'] ?? ''} (${pet?['type'] ?? ''})',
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
                ],
              ),
            ),
          );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: const Color(0xFFF8F8F8),
      body: _getBody(),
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
            if (index == 2) {
              _loadUnreadCount();
              _loadUnreadNotificationsCount();
            }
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
