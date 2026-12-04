import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';

import 'signin_screen.dart';
import 'pawtner_business_details_screen.dart';
import 'pawtner_services_screen.dart';
import 'support_screen.dart';
import 'settings_screen.dart';
import 'account_screen.dart';

class PawtnerProfileScreen extends StatefulWidget {
  final VoidCallback? onProfileUpdated;
  final bool? verified;

  const PawtnerProfileScreen({super.key, this.onProfileUpdated, this.verified});

  @override
  State<PawtnerProfileScreen> createState() => _PawtnerProfileScreenState();
}

class _PawtnerProfileScreenState extends State<PawtnerProfileScreen> {
  final supabase = Supabase.instance.client;
  Uint8List? profileImageBytes;

  Map<String, dynamic>? pawtnerData;
  bool isLoading = true;
  bool _isSaving = false;

  bool _editingName = false;
  bool _editingContact = false;
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _contactController = TextEditingController();
  String? _nameError;
  String? _contactError;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _contactController.dispose();
    super.dispose();
  }

  void _showToast(String message) {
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

  bool _isValidContactNumber(String value) {
    final trimmed = value.trim();
    return RegExp(r'^(09[0-9]{9}|(\+63|63)9[0-9]{9})$').hasMatch(trimmed);
  }

  Future<void> _saveField(String column, String value) async {
    setState(() => _isSaving = true);
    try {
      final user = supabase.auth.currentUser;
      if (user == null) throw 'User not logged in';

      await supabase.from('pawtners').update({column: value}).eq('id', user.id);

      if (!mounted) return;
      setState(() {
        pawtnerData?[column] = value;
        if (column == 'full_name') _editingName = false;
        if (column == 'contact_number') _editingContact = false;
      });
      _showToast('Updated successfully');
      if (widget.onProfileUpdated != null) widget.onProfileUpdated!();
    } catch (e) {
      debugPrint('Error updating $column: $e');
      if (mounted) _showToast('Failed to update. Please try again.');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Widget _editableField({
    required bool isEditing,
    required String value,
    required TextEditingController controller,
    required String? errorText,
    required TextInputType keyboardType,
    required VoidCallback onEditTap,
    required VoidCallback onConfirm,
    required VoidCallback onCancel,
    double fontSize = 20,
    FontWeight fontWeight = FontWeight.w600,
  }) {
    if (!isEditing) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: customText(value,
                fontSize: fontSize,
                fontWeight: fontWeight,
                textAlign: TextAlign.start),
          ),
          InkWell(
            onTap: _isSaving ? null : onEditTap,
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(Icons.edit, size: 16, color: Color(0xFF6E4B3A)),
            ),
          ),
        ],
      );
    }

    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: keyboardType,
            style: GoogleFonts.dosis(color: const Color(0xFF6E4B3A)),
            decoration: InputDecoration(
              isDense: true,
              errorText: errorText,
              enabledBorder: const UnderlineInputBorder(
                borderSide: BorderSide(color: Color(0xFF6E4B3A)),
              ),
              focusedBorder: const UnderlineInputBorder(
                borderSide: BorderSide(color: Color(0xFF6E4B3A), width: 2),
              ),
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.check, color: Color(0xFF2E7D32)),
          onPressed: _isSaving ? null : onConfirm,
        ),
        IconButton(
          icon: const Icon(Icons.close, color: Color(0xFF8B0000)),
          onPressed: _isSaving ? null : onCancel,
        ),
      ],
    );
  }

  Future<void> _loadProfile() async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) throw 'User not logged in';

      final resp = await supabase
          .from('pawtners')
          .select()
          .eq('id', user.id)
          .maybeSingle();

      if (!mounted) return;
      setState(() {
        pawtnerData = resp;
        isLoading = false;
      });
    } catch (e) {
      debugPrint('Error loading profile: $e');
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> _deleteOldProfilePhoto(String? oldUrl) async {
    if (oldUrl == null || oldUrl.isEmpty) return;
    try {
      const marker = '/profile_pictures/';
      final markerIndex = oldUrl.indexOf(marker);
      if (markerIndex == -1) return;
      final oldPath = oldUrl.substring(markerIndex + marker.length);
      await supabase.storage.from('profile_pictures').remove([oldPath]);
    } catch (e) {
      debugPrint('Error deleting old profile photo: $e');
    }
  }

  Future<void> _pickProfileImage() async {
    try {
      final picker = ImagePicker();

      final choice = await showModalBottomSheet<String>(
        context: context,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        builder: (_) => SafeArea(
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
                leading:
                    const Icon(Icons.photo_library, color: Color(0xFF6E4B3A)),
                title: customText('Select profile picture',
                    fontSize: 16, fontWeight: FontWeight.w600),
                onTap: () => Navigator.pop(_, 'gallery'),
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt, color: Color(0xFF6E4B3A)),
                title: customText('Take a photo',
                    fontSize: 16, fontWeight: FontWeight.w600),
                onTap: () => Navigator.pop(_, 'camera'),
              ),
              ListTile(
                leading: const Icon(Icons.delete, color: Color(0xFF8B0000)),
                title: customText('Remove profile picture',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF8B0000)),
                onTap: () => Navigator.pop(_, 'remove'),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );

      if (choice == null) return;

      if (choice == 'remove') {
        final userId = supabase.auth.currentUser?.id;
        if (userId == null) return;
        final oldUrl = pawtnerData?['profile_picture_url'] as String?;
        try {
          await supabase
              .from('pawtners')
              .update({'profile_picture_url': null}).eq('id', userId);
          await _deleteOldProfilePhoto(oldUrl);
          if (!mounted) return;
          setState(() => pawtnerData?['profile_picture_url'] = null);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Profile picture has been removed',
                style: GoogleFonts.dosis(
                  color: const Color(0xFFDDC7A9),
                ),
              ),
              backgroundColor: const Color(0xFF6E4B3A),
            ),
          );
          if (widget.onProfileUpdated != null) widget.onProfileUpdated!();
        } catch (e) {
          debugPrint('Error removing profile picture: $e');
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Failed to remove profile picture. Please try again.',
                style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9)),
              ),
              backgroundColor: const Color(0xFF6E4B3A),
            ),
          );
        }
        return;
      }

      final source =
          choice == 'camera' ? ImageSource.camera : ImageSource.gallery;

      final XFile? image = await picker.pickImage(
        source: source,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 80,
      );

      if (image != null) {
        if (source == ImageSource.camera) {
          // Let Android fully reattach the Activity/surface after the
          // external camera Activity closes before we touch context or
          // start network I/O. Gallery already works, so it's untouched.
          await Future.delayed(const Duration(milliseconds: 300));
          if (!mounted) return;
        }

        final bytes = await image.readAsBytes();

        if (bytes.length > 3 * 1024 * 1024) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Image must be smaller than 3MB',
                  style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9)),
                ),
                backgroundColor: const Color(0xFF6E4B3A),
              ),
            );
          }
          return;
        }

        final userId = supabase.auth.currentUser?.id;
        if (userId == null) return;
        final ext = image.path.split('.').last.toLowerCase();
        final contentType = ext == 'png' ? 'image/png' : 'image/jpeg';
        final filePath =
            '$userId/profile_${DateTime.now().millisecondsSinceEpoch}.$ext';
        final oldUrl = pawtnerData?['profile_picture_url'] as String?;

        try {
          await supabase.storage.from('profile_pictures').uploadBinary(
                filePath,
                bytes,
                fileOptions: FileOptions(
                    cacheControl: '3600',
                    upsert: true,
                    contentType: contentType),
              );

          final publicUrl =
              supabase.storage.from('profile_pictures').getPublicUrl(filePath);

          await supabase
              .from('pawtners')
              .update({'profile_picture_url': publicUrl}).eq('id', userId);

          await _deleteOldProfilePhoto(oldUrl);

          if (!mounted) return;
          setState(() {
            profileImageBytes = bytes;
            pawtnerData?['profile_picture_url'] = publicUrl;
          });

          if (widget.onProfileUpdated != null) {
            widget.onProfileUpdated!();
          }
        } catch (e) {
          debugPrint('Error uploading profile picture: $e');
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Failed to upload profile picture. Please try again.',
                style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9)),
              ),
              backgroundColor: const Color(0xFF6E4B3A),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Error picking profile image: $e');
    }
  }

  Widget customText(String text,
      {double fontSize = 14,
      FontWeight fontWeight = FontWeight.normal,
      Color color = const Color(0xFF6E4B3A),
      TextAlign textAlign = TextAlign.start}) {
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

  Widget _buildCard(
      {required IconData icon,
      required String label,
      required VoidCallback onTap,
      Color color = const Color(0xFF6E4B3A)}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFFFF),
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1F000000),
              blurRadius: 4,
              offset: Offset(0, 2),
            )
          ],
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(width: 16),
            customText(label,
                fontSize: 16, fontWeight: FontWeight.w600, color: color),
          ],
        ),
      ),
    );
  }

  Widget _menuRow({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(icon, color: const Color(0xFF6E4B3A), size: 24),
            const SizedBox(width: 16),
            customText(label, fontSize: 16, fontWeight: FontWeight.w600),
          ],
        ),
      ),
    );
  }

  Widget _menuDivider() => const Divider(
        height: 2,
        thickness: 2,
        color: Color(0xFFEEEEEE),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F8F8),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top,
              ),
              child: Column(
                children: [
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(16, 36, 16, 0),
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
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
                    child: Column(
                      children: [
                        // PROFILE PICTURE
                        Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.bottomRight,
                          children: [
                            SizedBox(
                              width: 96,
                              height: 96,
                              child: CircleAvatar(
                                backgroundColor:
                                    pawtnerData?['profile_picture_url'] != null
                                        ? Colors.transparent
                                        : const Color(0xFFDDC7A9),
                                backgroundImage: pawtnerData?[
                                            'profile_picture_url'] !=
                                        null
                                    ? NetworkImage(
                                        '${pawtnerData!['profile_picture_url']}')
                                    : null,
                                child:
                                    pawtnerData?['profile_picture_url'] == null
                                        ? const Icon(
                                            Icons.person,
                                            size: 40,
                                            color: Color(0xFF6E4B3A),
                                          )
                                        : null,
                              ),
                            ),
                            Positioned(
                              right: 2,
                              bottom: 2,
                              child: GestureDetector(
                                onTap: _pickProfileImage,
                                child: Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF6E4B3A),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.camera_alt,
                                    color: Color(0xFFDDC7A9),
                                    size: 14,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 12),

                        // BUSINESS NAME
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: customText(
                                pawtnerData?['business_name'] ?? '',
                                fontSize: 22,
                                fontWeight: FontWeight.w600,
                                textAlign: TextAlign.center,
                              ),
                            ),
                            if (pawtnerData?['verified'] == true)
                              const Padding(
                                padding: EdgeInsets.all(4),
                                child: Icon(
                                  Icons.verified,
                                  size: 20,
                                  color: Color(0xFF2E7D32),
                                ),
                              ),
                          ],
                        ),

                        const SizedBox(height: 20),

                        // NAME + CONTACT + EMAIL
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // FULL NAME
                            Row(
                              children: [
                                const Icon(
                                  Icons.person_outline,
                                  size: 18,
                                  color: Color(0xFF6E4B3A),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _editableField(
                                    isEditing: _editingName,
                                    value: pawtnerData?['full_name'] ?? '',
                                    controller: _nameController,
                                    errorText: _nameError,
                                    keyboardType: TextInputType.name,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w400,
                                    onEditTap: () {
                                      _nameController.text =
                                          pawtnerData?['full_name'] ?? '';
                                      setState(() {
                                        _nameError = null;
                                        _editingName = true;
                                      });
                                    },
                                    onConfirm: () {
                                      if (_nameController.text.trim().isEmpty) {
                                        setState(() {
                                          _nameError = 'Name cannot be empty';
                                        });
                                        return;
                                      }
                                      _saveField(
                                        'full_name',
                                        _nameController.text.trim(),
                                      );
                                    },
                                    onCancel: () {
                                      setState(() => _editingName = false);
                                    },
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 12),

                            // CONTACT NUMBER
                            Row(
                              children: [
                                const Icon(
                                  Icons.phone_outlined,
                                  size: 18,
                                  color: Color(0xFF6E4B3A),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _editableField(
                                    isEditing: _editingContact,
                                    value: pawtnerData?['contact_number'] ?? '',
                                    controller: _contactController,
                                    errorText: _contactError,
                                    keyboardType: TextInputType.phone,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w400,
                                    onEditTap: () {
                                      _contactController.text =
                                          pawtnerData?['contact_number'] ?? '';
                                      setState(() {
                                        _contactError = null;
                                        _editingContact = true;
                                      });
                                    },
                                    onConfirm: () {
                                      if (!_isValidContactNumber(
                                        _contactController.text,
                                      )) {
                                        setState(() {
                                          _contactError =
                                              'Please enter a valid contact number';
                                        });
                                        return;
                                      }
                                      _saveField(
                                        'contact_number',
                                        _contactController.text.trim(),
                                      );
                                    },
                                    onCancel: () {
                                      setState(() => _editingContact = false);
                                    },
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 12),

                            // EMAIL
                            Row(
                              children: [
                                const Icon(
                                  Icons.email_outlined,
                                  size: 18,
                                  color: Color(0xFF6E4B3A),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: customText(
                                    pawtnerData?['email'] ?? '',
                                    fontSize: 16,
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 32),

                  // BUSINESS MENU
                  Container(
                    margin:
                        const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                    clipBehavior: Clip.antiAlias,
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
                    child: Column(
                      children: [
                        // BUSINESS DETAILS
                        _menuRow(
                          icon: Icons.storefront_outlined,
                          label: 'Business Details',
                          onTap: () async {
                            if (pawtnerData == null) return;

                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => PawtnerBusinessDetailsScreen(
                                  pawtnerData: pawtnerData!,
                                  onProfileUpdated: (updated) {
                                    if (!mounted) return;
                                    setState(() {
                                      pawtnerData = updated;
                                    });
                                    if (widget.onProfileUpdated != null) {
                                      widget.onProfileUpdated!();
                                    }
                                  },
                                ),
                              ),
                            );

                            if (!mounted) return;
                            await _loadProfile();
                          },
                        ),
                        _menuDivider(),

                        // MY SERVICES
                        Opacity(
                          opacity: (widget.verified ??
                                  pawtnerData?['verified'] == true)
                              ? 1.0
                              : 0.5,
                          child: IgnorePointer(
                            ignoring: !(widget.verified ??
                                pawtnerData?['verified'] == true),
                            child: _menuRow(
                              icon: Icons.access_time,
                              label: 'My Services',
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        const PawtnerServicesScreen(),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 8),

                  // MENU
                  Container(
                    margin:
                        const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                    clipBehavior: Clip.antiAlias,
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
                    child: Column(
                      children: [
                        // ACCOUNT
                        _menuRow(
                          icon: Icons.manage_accounts_outlined,
                          label: 'Account',
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const AccountScreen(),
                              ),
                            );
                          },
                        ),
                        _menuDivider(),

                        // SETTINGS
                        _menuRow(
                          icon: Icons.settings_outlined,
                          label: 'Settings',
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const SettingsScreen(),
                              ),
                            );
                          },
                        ),
                        _menuDivider(),

                        // SUPPORT
                        _menuRow(
                          icon: Icons.support_agent,
                          label: 'Support',
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const SupportScreen(
                                  userType: 'pawtner',
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 8),
                  _buildCard(
                    icon: Icons.logout,
                    label: 'Logout',
                    onTap: () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                          backgroundColor: const Color(0xFFF8F8F8),
                          insetPadding:
                              const EdgeInsets.symmetric(horizontal: 24),
                          contentPadding:
                              const EdgeInsets.fromLTRB(24, 24, 24, 24),
                          actionsPadding: const EdgeInsets.only(bottom: 28),
                          content: SizedBox(
                            width: double.maxFinite,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Are you sure you want to log out?',
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.dosis(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 18,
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
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(8))),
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
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(8))),
                                onPressed: () => Navigator.pop(context, true),
                                child: Text(
                                  'Logout',
                                  style: GoogleFonts.dosis(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 16,
                                      color: const Color(0xFFF8F8F8)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );

                      if (confirmed != true) return;
                      if (!context.mounted) return;

                      try {
                        final uid = supabase.auth.currentUser?.id;
                        if (uid != null) {
                          await supabase
                              .from('pawtners')
                              .update({'fcm_token': null}).eq('id', uid);
                        }
                      } catch (e) {
                        debugPrint('Error clearing FCM token: $e');
                      }

                      try {
                        await supabase.auth.signOut();
                      } catch (e) {
                        debugPrint('Error signing out: $e');
                      }
                      if (!context.mounted) return;
                      Navigator.pushAndRemoveUntil(
                        context,
                        MaterialPageRoute(builder: (_) => const SignInScreen()),
                        (route) => false,
                      );
                    },
                    color: const Color(0xFF8B0000),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }
}
