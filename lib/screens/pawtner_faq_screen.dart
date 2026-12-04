// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PawtnerFAQScreen extends StatefulWidget {
  const PawtnerFAQScreen({super.key});

  @override
  State<PawtnerFAQScreen> createState() => _PawtnerFAQScreenState();
}

class _PawtnerFAQScreenState extends State<PawtnerFAQScreen> {
  final supabase = Supabase.instance.client;

  Map<String, List<Map<String, dynamic>>> faqsByCategory = {};
  Map<String, bool> expandedCategories = {};
  bool isLoading = true;
  String searchQuery = '';
  final Map<String, ExpansibleController> _faqControllers = {};

  @override
  void initState() {
    super.initState();
    _fetchFAQs();
  }

  @override
  void dispose() {
    for (final controller in _faqControllers.values) {
      controller.dispose();
    }
    _faqControllers.clear();
    super.dispose();
  }

  Future<void> _fetchFAQs() async {
    if (!mounted) return;
    setState(() => isLoading = true);

    try {
      final List<dynamic> response = await supabase
          .from('pawtner_faqs')
          .select('*')
          .order('sort_order', ascending: true);

      final faqList = response
          .where((item) => item != null)
          .map<Map<String, dynamic>>(
              (item) => Map<String, dynamic>.from(item as Map))
          .toList();

      final Map<String, List<Map<String, dynamic>>> grouped = {};
      for (final faq in faqList) {
        final category = faq['category']?.toString() ?? 'General';
        grouped.putIfAbsent(category, () => []);
        grouped[category]!.add(faq);
      }

      if (!mounted) return;
      setState(() {
        faqsByCategory = grouped;
        expandedCategories = {for (var k in grouped.keys) k: true};
      });
    } catch (e) {
      debugPrint('Error fetching FAQs: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Failed to load FAQs',
            style: GoogleFonts.dosis(
              color: const Color(0xFFDDC7A9),
            ),
          ),
          backgroundColor: const Color(0xFF6E4B3A),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        ),
      );
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Filter FAQs based on search query
    final Map<String, List<Map<String, dynamic>>> filteredFaqs = {};
    faqsByCategory.forEach((category, faqs) {
      final matchingFaqs = faqs.where((faq) {
        final question = faq['question']?.toString().toLowerCase() ?? '';
        final answer = faq['answer']?.toString().toLowerCase() ?? '';
        return question.contains(searchQuery.toLowerCase()) ||
            answer.contains(searchQuery.toLowerCase());
      }).toList();
      if (matchingFaqs.isNotEmpty) {
        filteredFaqs[category] = matchingFaqs;
      }
    });

    return Scaffold(
      backgroundColor: const Color(0xFFF8F8F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF8F8F8),
        elevation: 0,
        centerTitle: true,
        title: Text(
          'FAQ',
          style: GoogleFonts.dosis(
            fontSize: 24,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF6E4B3A),
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF6E4B3A)),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: isLoading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x14000000),
                            blurRadius: 4,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: SizedBox(
                        height: 48,
                        child: TextField(
                          textCapitalization: TextCapitalization.sentences,
                          onTapOutside: (_) {
                            FocusScope.of(context).unfocus();
                          },
                          style: GoogleFonts.dosis(
                            color: const Color(0xFF6E4B3A),
                            fontSize: 16,
                          ),
                          onChanged: (value) =>
                              setState(() => searchQuery = value),
                          decoration: InputDecoration(
                            hintText: 'Search',
                            hintStyle: GoogleFonts.dosis(
                              color: const Color(0xFFBDBDBD),
                              fontSize: 16,
                              fontWeight: FontWeight.w400,
                            ),
                            fillColor: const Color(0xFFFFFFFF),
                            filled: true,
                            prefixIcon: const Icon(Icons.search,
                                color: Color(0xFF6E4B3A)),
                            contentPadding: const EdgeInsets.symmetric(
                                vertical: 12, horizontal: 16),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: filteredFaqs.isEmpty
                        ? Center(
                            child: Text(
                              'No FAQs found',
                              style: GoogleFonts.dosis(
                                  fontSize: 16, color: const Color(0xFF6E4B3A)),
                            ),
                          )
                        : ListView(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            children: filteredFaqs.entries
                                .map((entry) => _buildCategorySection(
                                    entry.key, entry.value))
                                .toList(),
                          ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildCategorySection(
      String category, List<Map<String, dynamic>> faqs) {
    final isExpanded = expandedCategories[category] ?? true;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () {
            setState(() {
              expandedCategories[category] =
                  !(expandedCategories[category] ?? true);
            });
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    category,
                    style: GoogleFonts.dosis(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF6E4B3A),
                    ),
                  ),
                ),
                Icon(
                  isExpanded
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  color: const Color(0xFF6E4B3A),
                ),
              ],
            ),
          ),
        ),
        if (isExpanded) ...faqs.map((faq) => _buildFAQTile(faq)).toList(),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildFAQTile(Map<String, dynamic> faq) {
    final faqKey = faq['id']?.toString() ?? faq['question']?.toString() ?? '';
    final controller = _faqControllers.putIfAbsent(
      faqKey,
      () => ExpansibleController(),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(
          dividerColor: const Color(0xFF6E4B3A),
        ),
        child: ExpansionTile(
          controller: controller,
          iconColor: const Color(0xFF6E4B3A),
          collapsedIconColor: const Color(0xFF6E4B3A),
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          title: _highlightText(faq['question'] ?? 'No question'),
          onExpansionChanged: (expanded) {
            if (expanded) {
              for (final entry in _faqControllers.entries) {
                if (entry.key != faqKey && entry.value.isExpanded) {
                  entry.value.collapse();
                }
              }
            }
          },
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              color: const Color(0xFFF8F8F8),
              child: _highlightText(faq['answer'] ?? 'No answer'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _highlightText(String text) {
    if (searchQuery.isEmpty) {
      return Text(
        text,
        style: GoogleFonts.dosis(
            fontSize: 17,
            fontWeight: FontWeight.w500,
            color: const Color(0xFF6E4B3A)),
      );
    }

    final query = searchQuery.toLowerCase();
    final lowerText = text.toLowerCase();
    final spans = <TextSpan>[];
    int start = 0;

    while (true) {
      final index = lowerText.indexOf(query, start);
      if (index < 0) {
        spans.add(TextSpan(
            text: text.substring(start),
            style: GoogleFonts.dosis(
                fontSize: 17,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF6E4B3A))));
        break;
      }
      if (index > start) {
        spans.add(TextSpan(
            text: text.substring(start, index),
            style: GoogleFonts.dosis(
                fontSize: 17,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF6E4B3A))));
      }
      spans.add(TextSpan(
          text: text.substring(index, index + query.length),
          style: GoogleFonts.dosis(
              fontSize: 17,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF6E4B3A),
              backgroundColor: const Color(0xFFFFF59D))));
      start = index + query.length;
    }

    return Text.rich(
      TextSpan(children: spans),
      style: GoogleFonts.dosis(
        fontSize: 17,
        fontWeight: FontWeight.w500,
        color: const Color(0xFF6E4B3A),
      ),
    );
  }
}
