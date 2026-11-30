// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'chat_screen.dart';

class NewChatScreen extends StatefulWidget {
  final String currentUserType; // "furrent" or "pawtner"

  const NewChatScreen({super.key, required this.currentUserType});

  @override
  State<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends State<NewChatScreen> {
  final supabase = Supabase.instance.client;

  String searchQuery = '';
  List<Map<String, dynamic>> users = [];
  bool isSearching = false;
  bool noResults = false;
  int _searchRequestId = 0;
  bool _isStartingChat = false;

  Future<void> _searchUsers(String query) async {
    final requestId = ++_searchRequestId;

    setState(() {
      isSearching = true;
      noResults = false;
      users = [];
    });

    final tableName =
        widget.currentUserType == "furrent" ? "pawtners" : "furrents";

    try {
      List<Map<String, dynamic>> results;

      if (widget.currentUserType == "pawtner") {
        // Pawtner searching furrents by full_name (start-of-word)
        results = List<Map<String, dynamic>>.from(await supabase
            .from(tableName)
            .select('id, full_name, profile_picture_url')
            .ilike('full_name', '$query%')
            .limit(20));
      } else {
        // Furrent searching pawtners by business_name (start-of-word), fallback to full_name
        results = List<Map<String, dynamic>>.from(await supabase
            .from(tableName)
            .select('id, full_name, business_name, profile_picture_url')
            .eq('verified', true)
            .or('business_name.ilike.$query%,full_name.ilike.$query%')
            .limit(20));
      }

      if (!mounted || requestId != _searchRequestId) return;
      setState(() {
        users = results;
        noResults = results.isEmpty;
      });
    } catch (e) {
      debugPrint('Error searching users: $e');
      if (!mounted || requestId != _searchRequestId) return;
      setState(() {
        users = [];
        noResults = true;
      });
    }
  }

  Future<void> _startChat(Map<String, dynamic> otherUser) async {
    if (_isStartingChat) return;
    _isStartingChat = true;

    final currentUser = supabase.auth.currentUser;
    if (currentUser == null) {
      _isStartingChat = false;
      return;
    }

    final String furrentId =
        widget.currentUserType == "furrent" ? currentUser.id : otherUser['id'];

    final String pawtnerId =
        widget.currentUserType == "pawtner" ? currentUser.id : otherUser['id'];

    Map<String, dynamic>? existingConversation;

    try {
      existingConversation = await supabase
          .from('conversations')
          .select('*')
          .eq('furrent_id', furrentId)
          .eq('pawtner_id', pawtnerId)
          .maybeSingle();
    } catch (e) {
      debugPrint('Error checking existing conversation: $e');
      _isStartingChat = false;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Failed to open chat. Please try again.')),
        );
      }
      return;
    }

    final displayName = (widget.currentUserType == "furrent" &&
            otherUser['business_name'] != null &&
            otherUser['business_name'].toString().trim().isNotEmpty)
        ? otherUser['business_name']
        : (otherUser['full_name'] ?? 'Unknown User');

    if (!mounted) {
      _isStartingChat = false;
      return;
    }

    final convoReturned = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChatScreen(
          conversationId: existingConversation?['id'],
          otherUserId: otherUser['id'],
          otherUserName: displayName,
          otherUserAvatar: otherUser['profile_picture_url'] ?? '',
          currentUserType: widget.currentUserType,
          isDeletedAccount: false,
        ),
      ),
    );

    _isStartingChat = false;

    if (convoReturned != null && mounted) {
      Navigator.pop(context, convoReturned);
    }
  }

  Widget customText(String text,
      {double fontSize = 14, FontWeight fontWeight = FontWeight.normal}) {
    return Text(
      text,
      style: GoogleFonts.dosis(
        textStyle: TextStyle(
          fontSize: fontSize,
          fontWeight: fontWeight,
          color: const Color(0xFF6E4B3A),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hintText = widget.currentUserType == "furrent"
        ? 'Search pawtners'
        : 'Search furrents';

    return Scaffold(
      appBar: AppBar(
        title:
            customText('New Chat', fontSize: 24, fontWeight: FontWeight.w600),
        backgroundColor: const Color(0xFFF8F8F8),
        centerTitle: true,
        iconTheme: const IconThemeData(color: Color(0xFF6E4B3A)),
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () {
          FocusScope.of(context).unfocus();
        },
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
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
                    textAlignVertical: TextAlignVertical.center,
                    onChanged: (value) {
                      searchQuery = value;
                      if (value.isNotEmpty) {
                        _searchUsers(value);
                      } else {
                        setState(() {
                          users = [];
                          isSearching = false;
                          noResults = false;
                        });
                      }
                    },
                    style: GoogleFonts.dosis(
                      fontSize: 16,
                      color: const Color(0xFF6E4B3A),
                    ),
                    decoration: InputDecoration(
                      hintText: hintText,
                      hintStyle: GoogleFonts.dosis(
                        color: const Color(0xFFBDBDBD),
                        fontSize: 16,
                        fontWeight: FontWeight.w400,
                      ),
                      prefixIcon:
                          const Icon(Icons.search, color: Color(0xFF6E4B3A)),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 16,
                      ),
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
              child: isSearching
                  ? users.isNotEmpty
                      ? ListView.builder(
                          itemCount: users.length,
                          itemBuilder: (context, index) {
                            final user = users[index];

                            final displayName =
                                (widget.currentUserType == "furrent" &&
                                        user['business_name'] != null &&
                                        user['business_name']
                                            .toString()
                                            .trim()
                                            .isNotEmpty)
                                    ? user['business_name']
                                    : user['full_name'];

                            return ListTile(
                              leading: CircleAvatar(
                                backgroundImage: user['profile_picture_url'] !=
                                        null
                                    ? NetworkImage(user['profile_picture_url'])
                                    : null,
                                backgroundColor: const Color(0xFFDDC7A9),
                                child: user['profile_picture_url'] == null
                                    ? const Icon(Icons.person,
                                        color: Color(0xFF6E4B3A))
                                    : null,
                              ),
                              title: customText(displayName,
                                  fontSize: 16, fontWeight: FontWeight.w500),
                              onTap: () => _startChat(user),
                            );
                          },
                        )
                      : noResults
                          ? Center(
                              child: customText('No users found', fontSize: 16))
                          : const SizedBox.shrink()
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}
