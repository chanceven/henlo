import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'furrent_pawtner_detail_screen.dart';

class FurrentSearchScreen extends StatefulWidget {
  const FurrentSearchScreen({super.key});

  @override
  State<FurrentSearchScreen> createState() => _FurrentSearchScreenState();
}

class _FurrentSearchScreenState extends State<FurrentSearchScreen> {
  final supabase = Supabase.instance.client;
  final TextEditingController _controller = TextEditingController();

  Timer? _debounce;
  bool isLoading = false;
  int _searchRequestId = 0;

  List<Map<String, dynamic>> results = [];

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();

    _debounce = Timer(const Duration(milliseconds: 400), () {
      _search(query);
    });
  }

  Future<void> _search(String query) async {
    final requestId = ++_searchRequestId;

    if (query.trim().isEmpty) {
      if (mounted) setState(() => results = []);
      return;
    }

    setState(() => isLoading = true);

    final escapedQuery = query.replaceAll('%', r'\%').replaceAll('_', r'\_');

    try {
      // Search services
      final services = await supabase
          .from('services')
          .select(
              'id, service_name, service_type, pawtner_id, pawtners!inner(business_name, verified)')
          .eq('pawtners.verified', true)
          .ilike('service_name', '%$escapedQuery%')
          .eq('is_public', true)
          .limit(10);

      // Search pawtners
      final pawtners = await supabase
          .from('pawtners')
          .select('id, full_name, business_name')
          .eq('verified', true)
          .or('full_name.ilike.%$escapedQuery%,business_name.ilike.%$escapedQuery%')
          .limit(10);

      // Merge results
      final merged = [
        ...(services as List).map((e) => {
              'title': e['service_name'],
              'subtitle':
                  "${e['service_type']} • ${e['pawtners']['business_name'] ?? ''}",
              'icon': Icons.pets,
              'pawtnerId': e['pawtner_id'],
              'serviceId': e['id'],
            }),
        ...(pawtners as List).map((e) => {
              'title': e['business_name']?.isNotEmpty == true
                  ? e['business_name']
                  : e['full_name'],
              'subtitle': '',
              'icon': Icons.store,
              'pawtnerId': e['id'],
            }),
      ];

      if (!mounted || requestId != _searchRequestId) return;
      setState(() {
        results = merged.cast<Map<String, dynamic>>();
        isLoading = false;
      });
    } catch (e) {
      debugPrint('Error searching: $e');
      if (!mounted || requestId != _searchRequestId) return;
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Search failed. Please try again.',
            style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9)),
          ),
          backgroundColor: const Color(0xFF6E4B3A),
        ),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF6E4B3A);

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        FocusScope.of(context).unfocus();
      },
      child: Scaffold(
        appBar: AppBar(
          elevation: 0,
          backgroundColor: const Color(0xFFF8F8F8),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            color: primaryColor,
            onPressed: () => Navigator.pop(context),
          ),
          title: TextField(
            controller: _controller,
            autofocus: true,
            onChanged: _onSearchChanged,
            textInputAction: TextInputAction.search,
            style: GoogleFonts.dosis(
              color: primaryColor,
            ),
            decoration: InputDecoration(
              hintText: 'Search for services or pawtners',
              hintStyle: GoogleFonts.dosis(
                color: const Color(0xFFBDBDBD),
                fontSize: 16,
                fontWeight: FontWeight.w400,
              ),
              border: InputBorder.none,
            ),
          ),
        ),
        body: isLoading
            ? const Center(child: CircularProgressIndicator())
            : results.isEmpty
                ? const SizedBox.shrink()
                : ListView.builder(
                    itemCount: results.length,
                    itemBuilder: (context, index) {
                      final item = results[index];

                      final isService =
                          item['subtitle'] != ''; // service vs pawtner

                      return GestureDetector(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => FurrentPawtnerDetailScreen(
                                pawtnerId: item['pawtnerId'],
                                initialServiceId:
                                    isService ? item['serviceId'] : null,
                              ),
                            ),
                          );
                        },
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 4),
                          leading: CircleAvatar(
                            backgroundColor: Colors.brown.shade100,
                            child: Icon(item['icon'], color: primaryColor),
                          ),
                          title: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              item['title'] ?? '',
                              style: GoogleFonts.dosis(
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF6E4B3A),
                              ),
                            ),
                          ),
                          subtitle: isService
                              ? Text(
                                  item['subtitle'] ?? '',
                                  style: GoogleFonts.dosis(
                                    color: const Color(0xFF6E4B3A),
                                  ),
                                )
                              : null,
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}
