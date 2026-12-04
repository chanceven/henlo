// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';

class FurrentReviewScreen extends StatefulWidget {
  final String bookingId;
  final String pawtnerId;

  const FurrentReviewScreen({
    super.key,
    required this.bookingId,
    required this.pawtnerId,
  });

  @override
  State<FurrentReviewScreen> createState() => _FurrentReviewScreenState();
}

class _FurrentReviewScreenState extends State<FurrentReviewScreen> {
  final supabase = Supabase.instance.client;

  double rating = 0;
  final TextEditingController reviewController = TextEditingController();
  Map<String, dynamic>? bookingData;
  bool isLoading = true;
  bool isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadBookingData();
  }

  @override
  void dispose() {
    reviewController.dispose();
    super.dispose();
  }

  void _showToast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: GoogleFonts.dosis(
            color: const Color(0xFFDDC7A9),
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        backgroundColor: const Color(0xFF6E4B3A),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _loadBookingData() async {
    try {
      final response = await supabase
          .from('bookings')
          .select('*, pawtners(*), services(*)')
          .eq('id', widget.bookingId)
          .single();

      bookingData = Map<String, dynamic>.from(response as Map);
      if (!mounted) return;
      setState(() => isLoading = false);
    } catch (e) {
      debugPrint('Error loading booking data: $e');
      if (mounted) {
        setState(() => isLoading = false);
        _showToast('Failed to load booking data.');
      }
    }
  }

  Future<void> submitReview() async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      _showToast('User not logged in.');
      return;
    }

    if (rating == 0) {
      _showToast('Please select a rating before submitting.');
      return;
    }

    setState(() => isSaving = true);
    try {
      await supabase.from('bookings').update({
        'rating': rating.toInt(),
        'review_comment': reviewController.text.trim(),
        'reviewed': true,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', widget.bookingId);

      if (!mounted) return;
      _showToast('Review submitted successfully.');
      Navigator.pop(context, true);
    } catch (e) {
      debugPrint('Error submitting review: $e');
      if (mounted) _showToast('Failed to submit review. Please try again.');
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pawtnerName =
        bookingData?['pawtners']?['business_name']?.toString().isNotEmpty ==
                true
            ? bookingData!['pawtners']!['business_name']
            : bookingData?['pawtners']?['full_name'] ?? '';
    final serviceName = bookingData?['services']?['service_name'] ?? '';
    final scheduledStart = bookingData?['scheduled_start'] != null
        ? DateFormat('MMM d, h:mm a')
            .format(DateTime.parse(bookingData!['scheduled_start']))
        : '';
    final profileUrl = bookingData?['pawtners']?['profile_picture_url'];

    return GestureDetector(
      onTap: () {
        FocusScope.of(context).unfocus();
      },
      behavior: HitTestBehavior.translucent,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xFFF8F8F8),
          elevation: 0,
          centerTitle: true,
          title: Text(
            'Add Review',
            style: GoogleFonts.dosis(
              fontSize: 24,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF6E4B3A),
            ),
          ),
          iconTheme: const IconThemeData(color: Color(0xFF6E4B3A)),
        ),
        body: isLoading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x33000000),
                            blurRadius: 4,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              color: const Color(0xFF6E4B3A),
                              image: profileUrl != null
                                  ? DecorationImage(
                                      image: NetworkImage(profileUrl),
                                      fit: BoxFit.cover,
                                    )
                                  : null,
                            ),
                            child: profileUrl == null
                                ? const Icon(Icons.person,
                                    color: Color(0xFFDDC7A9), size: 28)
                                : null,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  pawtnerName,
                                  style: GoogleFonts.dosis(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF6E4B3A),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  serviceName,
                                  style: GoogleFonts.dosis(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w500,
                                    color: const Color(0xFF6E4B3A),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  scheduledStart,
                                  style: GoogleFonts.dosis(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w400,
                                    color: const Color(0xFF6E4B3A),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 60),
                    Text(
                      'How was your experience?',
                      style: GoogleFonts.dosis(
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF6E4B3A),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(5, (index) {
                        return IconButton(
                          icon: Icon(
                            index < rating ? Icons.star : Icons.star_border,
                            color: const Color(0xFF6E4B3A),
                            size: 36,
                          ),
                          onPressed: () {
                            setState(() {
                              rating = index + 1.0;
                            });
                          },
                        );
                      }),
                    ),
                    const SizedBox(height: 40),
                    TextField(
                      controller: reviewController,
                      maxLines: 5,
                      style: GoogleFonts.dosis(
                        color: const Color(0xFF6E4B3A),
                        fontSize: 17,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Share your experience',
                        hintStyle: GoogleFonts.dosis(
                          color: const Color(0xFFAAAAAA),
                          fontSize: 17,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                              color: Color(0xFF6E4B3A), width: 1),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                              color: Color(0xFF6E4B3A), width: 1),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                              color: Color(0xFF6E4B3A), width: 1),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 12),
                      ),
                    ),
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
                onPressed: isSaving ? null : submitReview,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF6E4B3A),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: isSaving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFFDDC7A9),
                        ),
                      )
                    : Text(
                        'Submit Review',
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
      ),
    );
  }
}
