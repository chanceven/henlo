import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'furrent_add_pet_screen.dart';
import 'furrent_edit_pet_screen.dart';

class FurrentMyPetsScreen extends StatefulWidget {
  const FurrentMyPetsScreen({super.key});

  @override
  State<FurrentMyPetsScreen> createState() => _FurrentMyPetsScreenState();
}

class _FurrentMyPetsScreenState extends State<FurrentMyPetsScreen> {
  final supabase = Supabase.instance.client;

  List<dynamic> pets = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadPets();
  }

  Future<void> _loadPets() async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) throw "No user found";

      final resp =
          await supabase.from('pets').select().eq('furrent_id', user.id);

      if (!mounted) return;
      setState(() {
        pets = resp;
        isLoading = false;
      });
    } catch (e) {
      debugPrint("Error loading pets: $e");
      if (!mounted) return;
      setState(() => isLoading = false);
    }
  }

  String calculateAge(String? birthDate) {
    if (birthDate == null || birthDate.isEmpty) return "";

    final date = DateTime.tryParse(birthDate);
    if (date == null) return "";

    final now = DateTime.now();

    int years = now.year - date.year;
    int months = now.month - date.month;

    if (now.day < date.day) {
      months--;
    }
    if (months < 0) {
      years--;
      months += 12;
    }

    if (years == 0 && months == 0) return "0m";
    if (years == 0) return "${months}m";
    if (months == 0) return "${years}y";

    return "${years}y ${months}m";
  }

  void _showDeleteToast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        content: Text(
          message,
          style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9)),
        ),
        backgroundColor: const Color(0xFF6E4B3A),
      ),
    );
  }

  Future<void> deletePet(String petId, String? profilePictureUrl) async {
    try {
      if (profilePictureUrl != null && profilePictureUrl.isNotEmpty) {
        const marker = '/profile_pictures/';
        final markerIndex = profilePictureUrl.indexOf(marker);
        if (markerIndex != -1) {
          final oldPath =
              profilePictureUrl.substring(markerIndex + marker.length);
          await supabase.storage.from('profile_pictures').remove([oldPath]);
        }
      }

      await supabase.from('pets').delete().eq('id', petId);

      _showDeleteToast('Pet deleted successfully');
      _loadPets();
    } catch (e) {
      debugPrint("Delete error: $e");
      _showDeleteToast('Failed to delete pet. Please try again.');
      _loadPets();
    }
  }

  Text styledText(String text,
      {double fontSize = 14,
      FontWeight fontWeight = FontWeight.w400,
      Color color = const Color(0xFF6E4B3A)}) {
    return Text(
      text,
      style: GoogleFonts.dosis(
        textStyle:
            TextStyle(fontSize: fontSize, fontWeight: fontWeight, color: color),
      ),
    );
  }

  Widget _petCard(Map<String, dynamic> pet) {
    final age = calculateAge(pet['birth_date']);
    final breed = (pet['breed']?.isNotEmpty == true) ? pet['breed'] : 'N/A';

    return Dismissible(
      key: Key(pet['id']),
      direction: DismissDirection.endToStart,
      confirmDismiss: (direction) async {
        return await showDialog(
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
                    'Are you sure you want to delete this pet?',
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
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(
                    'Cancel',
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
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(
                    'Delete',
                    style: GoogleFonts.dosis(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                      color: const Color(0xFFF8F8F8),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
      onDismissed: (direction) async {
        await deletePet(pet['id'], pet['profile_picture_url']);
      },
      background: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF8B0000),
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: const Icon(Icons.delete, color: Color(0xFFFFFFFF), size: 30),
      ),
      movementDuration: const Duration(milliseconds: 200),
      resizeDuration: const Duration(milliseconds: 200),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => FurrentEditPetScreen(petData: pet),
            ),
          );
          _loadPets();
        },
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFFFF),
            borderRadius: BorderRadius.circular(12),
            boxShadow: const [
              BoxShadow(
                color: Color(0x10000000),
                blurRadius: 4,
                offset: Offset(0, 2),
              )
            ],
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: pet['profile_picture_url'] != null
                    ? Image.network(
                        pet['profile_picture_url'],
                        width: 80,
                        height: 80,
                        fit: BoxFit.cover,
                      )
                    : Container(
                        width: 80,
                        height: 80,
                        color: const Color(0xFF6E4B3A),
                        child: const Icon(Icons.pets,
                            color: Color(0xFFDDC7A9), size: 36),
                      ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    styledText(
                      pet['name'] ?? '',
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF6E4B3A),
                    ),
                    const SizedBox(height: 4),
                    styledText(
                      "${pet['type'] ?? ''} • $breed",
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF6E4B3A),
                    ),
                    const SizedBox(height: 4),
                    styledText(
                      "$age • ${pet['gender'] ?? ''}",
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF6E4B3A),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right,
                color: Color(0xFF6E4B3A),
                size: 28,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F8F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF8F8F8),
        elevation: 0,
        centerTitle: true,
        title: styledText("My Pets",
            fontSize: 24,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF6E4B3A)),
        iconTheme: const IconThemeData(color: Color(0xFF6E4B3A)),
      ),
      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFFFDCB58)))
          : pets.isEmpty
              ? Center(
                  child: styledText(
                    "No pet yet",
                    fontSize: 20,
                    fontWeight: FontWeight.w400,
                    color: const Color(0xFF6E4B3A),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 120),
                  itemCount: pets.length,
                  itemBuilder: (_, i) => _petCard(pets[i]),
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
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const FurrentAddPetScreen(),
                  ),
                );
                _loadPets();
              },
              child: Text(
                'Add Pet',
                style: GoogleFonts.dosis(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFFDDC7A9),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
