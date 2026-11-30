// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'pawtner_add_service_screen.dart'; // Add service screen
import 'pawtner_edit_service_screen.dart'; // Edit service screen

class PawtnerServicesGroomingScreen extends StatefulWidget {
  const PawtnerServicesGroomingScreen({super.key});

  @override
  State<PawtnerServicesGroomingScreen> createState() =>
      _PawtnerServicesGroomingScreenState();
}

class _PawtnerServicesGroomingScreenState
    extends State<PawtnerServicesGroomingScreen> {
  final supabase = Supabase.instance.client;

  List<Map<String, dynamic>> groomingServices = [];
  bool isLoading = true;
  bool isActionInProgress = false;

  @override
  void initState() {
    super.initState();
    fetchGroomingServices();
  }

  Future<void> fetchGroomingServices() async {
    if (!mounted) return;
    setState(() {
      isLoading = true;
    });

    final currentUser = supabase.auth.currentUser;
    if (currentUser == null) {
      if (mounted) setState(() => isLoading = false);
      return;
    }

    try {
      final response = await supabase
          .from('services')
          .select()
          .eq('pawtner_id', currentUser.id)
          .eq('service_type', 'Grooming')
          .order('created_at', ascending: false);

      if (!mounted) return;
      setState(() {
        groomingServices = List<Map<String, dynamic>>.from(response);
        isLoading = false;
      });
    } catch (e) {
      debugPrint('Error fetching grooming services: $e');
      if (!mounted) return;
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Failed to load services. Try again.',
            style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9)),
          ),
          backgroundColor: const Color(0xFF6E4B3A),
        ),
      );
    }
  }

  Future<void> deleteService(String serviceId) async {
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
                'Are you sure you want to delete this service?',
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
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8))),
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
                      borderRadius: BorderRadius.circular(8))),
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                'Delete',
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

    if (confirmed == true) {
      setState(() => isActionInProgress = true);
      try {
        await supabase
            .from('service_availability')
            .delete()
            .eq('service_id', serviceId);
        await supabase.from('services').delete().eq('id', serviceId);

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Service deleted successfully',
              style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9))),
          backgroundColor: const Color(0xFF6E4B3A),
        ));

        await fetchGroomingServices();
      } catch (e) {
        debugPrint('Error deleting service: $e');
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Failed to delete service. Please try again.',
              style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9))),
          backgroundColor: const Color(0xFF6E4B3A),
        ));
      } finally {
        if (mounted) setState(() => isActionInProgress = false);
      }
    }
  }

  Future<void> toggleServiceVisibility(Map<String, dynamic> service) async {
    final isVisible = service['is_public'] == true;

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
                isVisible
                    ? 'Are you sure you want to hide this service?'
                    : 'Are you sure you want to show this service?',
                textAlign: TextAlign.center,
                style: GoogleFonts.dosis(
                    fontWeight: FontWeight.w600,
                    fontSize: 18,
                    color: const Color(0xFF6E4B3A)),
              ),
              const SizedBox(height: 8),
              Text(
                isVisible
                    ? 'Furrents will not be able to see or book it until you show it again.'
                    : 'Furrents will be able to see and book it again.',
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
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8))),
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
                  backgroundColor: const Color(0xFFDDC7A9),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8))),
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                isVisible ? 'Hide' : 'Show',
                style: GoogleFonts.dosis(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                    color: const Color(0xFF6E4B3A)),
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() => isActionInProgress = true);
    try {
      await supabase
          .from('services')
          .update({'is_public': !isVisible}).eq('id', service['id']);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
            isVisible ? 'Service is now hidden' : 'Service is now visible',
            style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9))),
        backgroundColor: const Color(0xFF6E4B3A),
      ));

      await fetchGroomingServices();
    } catch (e) {
      debugPrint('Error updating service visibility: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Failed to update service. Please try again.',
            style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9))),
        backgroundColor: const Color(0xFF6E4B3A),
      ));
    } finally {
      if (mounted) setState(() => isActionInProgress = false);
    }
  }

  String formatPrice(dynamic price) {
    if (price == null) return '₱ 0';
    if (price is num && price % 1 == 0) {
      return '₱ ${price.toInt()}';
    } else {
      return '₱ $price';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F8F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF8F8F8),
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Color(0xFF6E4B3A)),
        title: Text(
          'Grooming Services',
          style: GoogleFonts.dosis(
              color: const Color(0xFF6E4B3A),
              fontSize: 24,
              fontWeight: FontWeight.w600),
        ),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: groomingServices.isEmpty
                      ? Center(
                          child: Text(
                            'No Grooming Services yet',
                            style: GoogleFonts.dosis(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: const Color(0xFF6E4B3A),
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: groomingServices.length,
                          itemBuilder: (context, index) {
                            final service = groomingServices[index];
                            return Dismissible(
                              key: Key(service['id'].toString()),
                              direction: DismissDirection.endToStart,
                              confirmDismiss: (_) async {
                                if (isActionInProgress) return false;
                                await deleteService(service['id']);
                                return false;
                              },
                              background: Container(
                                margin: const EdgeInsets.symmetric(vertical: 8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF8B0000),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                alignment: Alignment.centerRight,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 20),
                                child: const Icon(
                                  Icons.delete,
                                  color: Color(0xFFFFFFFF),
                                  size: 30,
                                ),
                              ),
                              child: Container(
                                margin: const EdgeInsets.symmetric(vertical: 8),
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: service['is_public'] == true
                                      ? const Color(0xFFFFFFFF)
                                      : const Color(0xFFE0E0E0),
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: const [
                                    BoxShadow(
                                        color: Color(0x1F000000),
                                        blurRadius: 4,
                                        offset: Offset(0, 2))
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            service['service_name'] ?? '',
                                            style: GoogleFonts.dosis(
                                                fontSize: 18,
                                                fontWeight: FontWeight.w600,
                                                color: const Color(0xFF6E4B3A)),
                                          ),
                                        ),
                                        Text(
                                          formatPrice(service['price']),
                                          style: GoogleFonts.dosis(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w500,
                                                  color:
                                                      const Color(0xFF6E4B3A))
                                              .copyWith(
                                                  fontFamilyFallback: const [
                                                'Roboto',
                                                'Arial'
                                              ]),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      service['description'] ?? '',
                                      style: GoogleFonts.dosis(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w400,
                                          color: const Color(0xFF6E4B3A)),
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: ElevatedButton(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  service['is_public'] == true
                                                      ? const Color(0xFFDDC7A9)
                                                      : const Color(0xFFFFFFFF),
                                              elevation:
                                                  service['is_public'] == true
                                                      ? null
                                                      : 0,
                                              side: service['is_public'] == true
                                                  ? BorderSide.none
                                                  : const BorderSide(
                                                      color: Color(0xFF6E4B3A),
                                                      width: 1.5),
                                              shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          12)),
                                            ),
                                            onPressed: isActionInProgress
                                                ? null
                                                : () async {
                                                    await toggleServiceVisibility(
                                                        service);
                                                  },
                                            child: Text(
                                              service['is_public'] == true
                                                  ? 'Hide Service'
                                                  : 'Show Service',
                                              style: GoogleFonts.dosis(
                                                  color:
                                                      const Color(0xFF6E4B3A),
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w600),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 16),
                                        Expanded(
                                          child: ElevatedButton(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  const Color(0xFF6E4B3A),
                                              shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          12)),
                                            ),
                                            onPressed: isActionInProgress
                                                ? null
                                                : () async {
                                                    setState(() =>
                                                        isActionInProgress =
                                                            true);
                                                    await Navigator.push(
                                                      context,
                                                      MaterialPageRoute(
                                                        builder: (_) =>
                                                            PawtnerEditServiceScreen(
                                                                serviceId:
                                                                    service[
                                                                        'id']),
                                                      ),
                                                    );
                                                    if (mounted) {
                                                      setState(() =>
                                                          isActionInProgress =
                                                              false);
                                                    }
                                                    await fetchGroomingServices();
                                                  },
                                            child: Text(
                                              'Edit Service',
                                              style: GoogleFonts.dosis(
                                                  color:
                                                      const Color(0xFFDDC7A9),
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w600),
                                            ),
                                          ),
                                        ),
                                      ],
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
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: isActionInProgress
                  ? null
                  : () async {
                      setState(() => isActionInProgress = true);
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const PawtnerAddServiceScreen(
                            preselectedServiceType: 'Grooming',
                          ),
                        ),
                      );
                      if (mounted) setState(() => isActionInProgress = false);
                      await fetchGroomingServices();
                    },
              child: Text(
                'Add Service',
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
    );
  }
}
