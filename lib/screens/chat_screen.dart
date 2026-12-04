import 'dart:io';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:file_picker/file_picker.dart';

class ChatScreen extends StatefulWidget {
  final String? conversationId;
  final String otherUserId;
  final String otherUserName;
  final String otherUserAvatar;
  final String currentUserType;

  final bool isDeletedAccount;

  const ChatScreen({
    super.key,
    this.conversationId,
    required this.otherUserId,
    required this.otherUserName,
    required this.otherUserAvatar,
    required this.currentUserType,
    required this.isDeletedAccount,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _FullScreenImageViewer extends StatelessWidget {
  final String imageUrl;

  const _FullScreenImageViewer({required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.pop(context),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4,
                child: Image.network(
                  imageUrl,
                  errorBuilder: (_, __, ___) => const Icon(
                    Icons.broken_image,
                    color: Colors.white,
                    size: 64,
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white, size: 28),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  final supabase = Supabase.instance.client;

  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  RealtimeChannel? _channel;
  String? _conversationId;

  List<Map<String, dynamic>> messages = [];
  bool _showAttachmentOptions = false;

  String get userId => supabase.auth.currentUser!.id;

  bool _isBlocked = false;
  bool _otherUnverified = false;

  final Map<String, Future<String?>> _signedUrlFutures = {};

  Future<String?> _signedUrlFor(String fileUrl) {
    return _signedUrlFutures.putIfAbsent(fileUrl, () async {
      try {
        var path = fileUrl;
        const marker = '/chat_files/';
        final markerIndex = path.indexOf(marker);
        if (markerIndex != -1) {
          path = path.substring(markerIndex + marker.length);
          final queryIndex = path.indexOf('?');
          if (queryIndex != -1) path = path.substring(0, queryIndex);
        }
        return await supabase.storage
            .from('chat_files')
            .createSignedUrl(path, 60 * 60 * 24);
      } catch (e) {
        debugPrint('Error creating signed URL: $e');
        return null;
      }
    });
  }

  Future<void> _checkOtherVerified() async {
    if (widget.currentUserType != 'furrent') return;
    try {
      final res = await supabase
          .from('pawtners')
          .select('verified')
          .eq('id', widget.otherUserId)
          .maybeSingle();
      if (!mounted) return;
      setState(() => _otherUnverified = res != null && res['verified'] != true);
    } catch (e) {
      debugPrint('Error checking pawtner verification: $e');
    }
  }

  Future<void> _checkBlocked() async {
    try {
      final res = await supabase
          .rpc('is_blocked_with', params: {'other': widget.otherUserId});
      if (!mounted) return;
      setState(() => _isBlocked = res == true);
    } catch (e) {
      debugPrint('Error checking block status: $e');
    }
  }

  @override
  void initState() {
    super.initState();

    final currentUser = supabase.auth.currentUser;
    if (currentUser == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Your session expired. Please log in again.')),
        );
        Navigator.pop(context);
      });
      return;
    }

    _conversationId = widget.conversationId;
    _checkBlocked();
    _checkOtherVerified();

    WidgetsBinding.instance.addObserver(this);
    if (_conversationId != null) {
      _loadMessages();
      _setupRealtime();
    }
  }

  @override
  void dispose() {
    _markConversationRead();
    WidgetsBinding.instance.removeObserver(this);
    if (_channel != null) {
      supabase.removeChannel(_channel!);
    }
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    // no longer needed with reverse: true
  }

  Future<void> _loadMessages() async {
    if (_conversationId == null) return;

    try {
      final convo = await supabase
          .from('conversations')
          .select()
          .eq('id', _conversationId!)
          .single();

      final clearedAt = widget.currentUserType == 'furrent'
          ? convo['furrent_cleared_at']
          : convo['pawtner_cleared_at'];

      var query = supabase
          .from('messages')
          .select()
          .eq('conversation_id', _conversationId!);

      if (clearedAt != null) {
        query = query.gt('created_at', clearedAt);
      }

      final res = await query.order('created_at', ascending: true);

      if (!mounted) return;
      setState(() {
        messages = List<Map<String, dynamic>>.from(res);
      });

      await _markConversationRead();
    } catch (e) {
      debugPrint('Error loading messages: $e');
    }
  }

  Future<void> _markConversationRead() async {
    final convoId = _conversationId;
    final currentUserId = supabase.auth.currentUser?.id;
    if (convoId == null || currentUserId == null) return;

    final unreadColumn = widget.currentUserType == 'furrent'
        ? 'unread_count_furrent'
        : 'unread_count_pawtner';

    try {
      await supabase
          .from('messages')
          .update({'is_read': true})
          .eq('conversation_id', convoId)
          .neq('sender_id', currentUserId)
          .eq('is_read', false);

      await supabase
          .from('conversations')
          .update({unreadColumn: 0}).eq('id', convoId);
    } catch (e) {
      debugPrint('Error marking conversation read: $e');
    }
  }

  void _setupRealtime() {
    if (_conversationId == null) return;

    _channel = supabase
        .channel('messages-$_conversationId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: _conversationId,
          ),
          callback: (payload) {
            final newMessage = payload.newRecord;
            if (!mounted) return;
            setState(() {
              messages.add(newMessage);
            });
            if (newMessage['sender_id'] != supabase.auth.currentUser?.id) {
              _markConversationRead();
            }
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: _conversationId,
          ),
          callback: (payload) {
            final updated = payload.newRecord;
            final index = messages.indexWhere((m) => m['id'] == updated['id']);
            if (index != -1) {
              setState(() {
                messages[index] = updated;
              });
            }
          },
        )
        .subscribe();
  }

  Future<String?> _ensureConversationExists() async {
    if (_conversationId != null) return _conversationId;

    final currentUser = supabase.auth.currentUser;
    if (currentUser == null) return null;

    final isFurrent = widget.currentUserType == 'furrent';
    final furrentId = isFurrent ? currentUser.id : widget.otherUserId;
    final pawtnerId = isFurrent ? widget.otherUserId : currentUser.id;

    final existing = await supabase
        .from('conversations')
        .select('id')
        .eq('furrent_id', furrentId)
        .eq('pawtner_id', pawtnerId)
        .maybeSingle();

    String newId;
    if (existing != null) {
      newId = existing['id'];
    } else {
      final inserted = await supabase
          .from('conversations')
          .insert({
            'furrent_id': furrentId,
            'pawtner_id': pawtnerId,
            'last_message': '',
            'last_message_at': DateTime.now().toUtc().toIso8601String(),
          })
          .select('id')
          .single();
      newId = inserted['id'];
    }

    _conversationId = newId;
    _setupRealtime();
    return newId;
  }

  Future<void> _sendMessage(
      {String? text, String? fileUrl, bool isImageFile = false}) async {
    if (widget.isDeletedAccount) return;

    if ((text == null || text.trim().isEmpty) && fileUrl == null) return;

    final now = DateTime.now().toUtc().toIso8601String();

    try {
      final convoId = await _ensureConversationExists();
      if (convoId == null) return;

      final convo = await supabase
          .from('conversations')
          .select()
          .eq('id', convoId)
          .single();

      final isFurrent = convo['furrent_id'] == userId;

      await supabase.from('messages').insert({
        'conversation_id': convoId,
        'sender_id': userId,
        'sender_type': widget.currentUserType,
        'receiver_id': widget.otherUserId,
        'receiver_type':
            widget.currentUserType == 'pawtner' ? 'furrent' : 'pawtner',
        'message': (text == null || text.trim().isEmpty) ? null : text.trim(),
        'is_read': false,
        'last_message_at': now,
        'created_at': now,
        'file_url': fileUrl,
        'deleted_for_pawtner': isFurrent && convo['pawtner_cleared_at'] != null
            ? DateTime.parse(now)
                .isBefore(DateTime.parse(convo['pawtner_cleared_at']))
            : false,
      });

      await supabase.from('conversations').update({
        'last_message': text ??
            (fileUrl != null
                ? (isImageFile ? 'Sent a photo' : 'Sent a file')
                : ''),
        'last_message_sender_id': userId,
        'last_message_at': now,
        'hidden_for_pawtner': false,
        'hidden_for_furrent': false,
      }).eq('id', convoId);

      await supabase.rpc('increment_unread_count', params: {
        'convo_id': convoId,
        'is_furrent': isFurrent,
      });

      if (mounted) _messageController.clear();
    } catch (e) {
      debugPrint('Error sending message: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              (e is PostgrestException && e.code == '42501')
                  ? 'You can no longer message this user.'
                  : 'Failed to send message. Please try again.',
              style: GoogleFonts.dosis(color: const Color(0xFFF8F8F8)),
            ),
            backgroundColor: const Color(0xFF6E4B3A),
          ),
        );
      }
    }
  }

  Future<void> _uploadFile(File file) async {
    final fileSize = await file.length();

    if (fileSize > 6 * 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'File must be smaller than 6MB',
              style: GoogleFonts.dosis(color: const Color(0xFFF8F8F8)),
            ),
            backgroundColor: const Color(0xFF6E4B3A),
          ),
        );
      }
      return;
    }

    final ext = file.path.split('.').last;
    final fileName = '$userId/${DateTime.now().millisecondsSinceEpoch}.$ext';

    try {
      await supabase.storage.from('chat_files').upload(
            fileName,
            file,
            fileOptions: const FileOptions(
              cacheControl: '3600',
              upsert: false,
            ),
          );

      const imageExtensions = ['jpg', 'jpeg', 'png', 'gif', 'webp'];
      final isImage = imageExtensions.contains(ext.toLowerCase());

      await _sendMessage(fileUrl: fileName, isImageFile: isImage);
    } on StorageException catch (e) {
      debugPrint("Storage error: ${e.message}");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Unable to send this file. Unsupported file type or size.',
              style: GoogleFonts.dosis(color: const Color(0xFFF8F8F8)),
            ),
            backgroundColor: const Color(0xFF6E4B3A),
          ),
        );
      }
    } catch (e) {
      debugPrint("Upload error: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Unable to send this file. Please try again.',
              style: GoogleFonts.dosis(color: const Color(0xFFF8F8F8)),
            ),
            backgroundColor: const Color(0xFF6E4B3A),
          ),
        );
      }
    }
  }

  void _showHenloToast(String message, {double bottom = 16}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9)),
        ),
        backgroundColor: const Color(0xFF6E4B3A),
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.only(left: 16, right: 16, bottom: bottom),
      ),
    );
  }

  Future<void> _showReportDialog() async {
    const reasons = [
      'Spam',
      'Harassment or abusive behavior',
      'Inappropriate content',
      'Scam or fraud',
      'Other',
    ];
    String? selectedReason;
    String details = '';

    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFFF8F8F8),
          insetPadding: const EdgeInsets.symmetric(horizontal: 24),
          contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
          actionsPadding: const EdgeInsets.only(bottom: 28),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Center(
                    child: Icon(
                      Icons.gpp_maybe_outlined,
                      color: Color(0xFF8B0000),
                      size: 48,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: Text(
                      'Report ${widget.otherUserName}',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.dosis(
                        color: const Color(0xFF6E4B3A),
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...reasons.map(
                    (r) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        selectedReason == r
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                        color: const Color(0xFF6E4B3A),
                        size: 20,
                      ),
                      title: Text(
                        r,
                        style: GoogleFonts.dosis(
                          color: const Color(0xFF6E4B3A),
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      onTap: () => setDialogState(() => selectedReason = r),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    maxLines: 3,
                    maxLength: 500,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (v) => details = v,
                    style: GoogleFonts.dosis(
                      color: const Color(0xFF6E4B3A),
                      fontSize: 16, // <-- TYPED TEXT SIZE
                    ),
                    decoration: InputDecoration(
                      hintText: 'Additional details (optional)',
                      counterText: '',
                      hintStyle: GoogleFonts.dosis(
                        color: const Color(0xFFBDBDBD),
                        fontSize: 15,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderSide: const BorderSide(color: Color(0xFF6E4B3A)),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: const BorderSide(color: Color(0xFF6E4B3A)),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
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
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(
                  'Cancel',
                  style: GoogleFonts.dosis(
                    color: const Color(0xFFDDC7A9),
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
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
                  disabledBackgroundColor: const Color(0xFFD9D9D9),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: selectedReason == null
                    ? null
                    : () => Navigator.pop(dialogContext, true),
                child: Text(
                  'Report',
                  style: GoogleFonts.dosis(
                    color: const Color(0xFFFFFFFF),
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (submitted != true || selectedReason == null) return;

    final currentUserId = supabase.auth.currentUser?.id;
    if (currentUserId == null) return;

    try {
      await supabase.from('user_reports').insert({
        'reporter_id': currentUserId,
        'reported_id': widget.otherUserId,
        'conversation_id': _conversationId,
        'reason': selectedReason,
        'details': details.trim().isEmpty ? null : details.trim(),
      });
      if (!mounted) return;
      _showHenloToast('Report submitted. Thank you.', bottom: 80);
    } catch (e) {
      debugPrint('Error reporting user: $e');
      if (!mounted) return;
      _showHenloToast('Failed to submit report. Please try again.', bottom: 80);
    }
  }

  Future<void> _confirmBlockUser() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFFF8F8F8),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
        actionsPadding: const EdgeInsets.only(bottom: 28),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.block, color: Color(0xFF8B0000), size: 48),
              const SizedBox(height: 12),
              Text(
                'Block ${widget.otherUserName}?',
                textAlign: TextAlign.center,
                style: GoogleFonts.dosis(
                  color: const Color(0xFF6E4B3A),
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              ...[
                'They won\'t be able to message you.',
                'You won\'t be able to message them.',
                'They won\'t be notified that you blocked them.',
              ].map(
                (line) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '•  ',
                        style: GoogleFonts.dosis(
                          color: const Color(0xFF6E4B3A),
                          fontSize: 16,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          line,
                          style: GoogleFonts.dosis(
                            color: const Color(0xFF6E4B3A),
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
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
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(
                'Cancel',
                style: GoogleFonts.dosis(
                  color: const Color(0xFFDDC7A9),
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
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
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(
                'Block',
                style: GoogleFonts.dosis(
                  color: const Color(0xFFF8F8F8),
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final currentUserId = supabase.auth.currentUser?.id;
    if (currentUserId == null) return;

    try {
      await supabase.from('user_blocks').insert({
        'blocker_id': currentUserId,
        'blocked_id': widget.otherUserId,
      });
    } on PostgrestException catch (e) {
      // 23505 = already blocked, treat as success
      if (e.code != '23505') {
        debugPrint('Error blocking user: $e');
        if (!mounted) return;
        _showHenloToast('Failed to block user. Please try again.', bottom: 80);
        return;
      }
    } catch (e) {
      debugPrint('Error blocking user: $e');
      if (!mounted) return;
      _showHenloToast('Failed to block user. Please try again.', bottom: 80);
      return;
    }

    if (!mounted) return;
    _showHenloToast('${widget.otherUserName} has been blocked.');
    Navigator.pop(context);
  }

  bool _showDateHeader(int reversedIndex) {
    final index = messages.length - 1 - reversedIndex;
    if (index == 0) return true;

    final curr = DateTime.parse(messages[index]['created_at']).toLocal();
    final prev = DateTime.parse(messages[index - 1]['created_at']).toLocal();

    return curr.day != prev.day ||
        curr.month != prev.month ||
        curr.year != prev.year;
  }

  Widget _buildAttachmentPanel() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(left: 8),
        child: SizedBox(
          width: MediaQuery.of(context).size.width / 2,
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFFFFFFFF),
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  dense: true,
                  visualDensity:
                      const VisualDensity(horizontal: -3, vertical: -3),
                  minVerticalPadding: 4,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                  leading: const Icon(Icons.insert_drive_file,
                      color: Color(0xFF6E4B3A), size: 16),
                  title: Text(
                    'Choose File',
                    style: GoogleFonts.dosis(
                      color: const Color(0xFF6E4B3A),
                      fontWeight: FontWeight.w500,
                      fontSize: 16,
                    ),
                  ),
                  onTap: () async {
                    setState(() => _showAttachmentOptions = false);
                    final result = await FilePicker.platform.pickFiles(
                      type: FileType.custom,
                      allowedExtensions: [
                        'jpg',
                        'jpeg',
                        'png',
                        'pdf',
                        'doc',
                        'docx',
                        'mp4',
                      ],
                    );
                    if (result != null && result.files.single.path != null) {
                      _uploadFile(File(result.files.single.path!));
                    }
                  },
                ),
                const Divider(height: 2),
                ListTile(
                  dense: true,
                  visualDensity:
                      const VisualDensity(horizontal: -3, vertical: -3),
                  minVerticalPadding: 4,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                  leading: const Icon(Icons.image,
                      color: Color(0xFF6E4B3A), size: 16),
                  title: Text(
                    'Choose Image',
                    style: GoogleFonts.dosis(
                      color: const Color(0xFF6E4B3A),
                      fontWeight: FontWeight.w500,
                      fontSize: 16,
                    ),
                  ),
                  onTap: () async {
                    setState(() => _showAttachmentOptions = false);
                    final image = await ImagePicker()
                        .pickImage(source: ImageSource.gallery);
                    if (image != null) _uploadFile(File(image.path));
                  },
                ),
                const Divider(height: 2),
                ListTile(
                  dense: true,
                  visualDensity:
                      const VisualDensity(horizontal: -3, vertical: -3),
                  minVerticalPadding: 4,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                  leading: const Icon(Icons.camera_alt,
                      color: Color(0xFF6E4B3A), size: 16),
                  title: Text(
                    'Take Photo',
                    style: GoogleFonts.dosis(
                      color: const Color(0xFF6E4B3A),
                      fontWeight: FontWeight.w500,
                      fontSize: 16,
                    ),
                  ),
                  onTap: () async {
                    setState(() => _showAttachmentOptions = false);
                    try {
                      final photo = await ImagePicker().pickImage(
                        source: ImageSource.camera,
                        maxWidth: 800,
                        maxHeight: 800,
                        imageQuality: 80,
                      );
                      if (photo != null) _uploadFile(File(photo.path));
                    } catch (e) {
                      debugPrint('Error taking photo: $e');
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Could not open the camera.',
                              style: GoogleFonts.dosis(
                                  color: const Color(0xFFF8F8F8)),
                            ),
                            backgroundColor: const Color(0xFF6E4B3A),
                          ),
                        );
                      }
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    String? lastReadMessageId;
    for (int i = messages.length - 1; i >= 0; i--) {
      final msg = messages[i];
      if (msg['sender_id'] == userId && msg['is_read'] == true) {
        lastReadMessageId = msg['id'];
        break;
      }
    }

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        FocusScope.of(context).unfocus();
        if (_showAttachmentOptions) {
          setState(() => _showAttachmentOptions = false);
        }
      },
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        appBar: AppBar(
          backgroundColor: const Color(0xFFF8F8F8),
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Color(0xFF6E4B3A)),
            onPressed: () => Navigator.pop(context),
          ),
          titleSpacing: 0,
          title: Row(
            children: [
              CircleAvatar(
                backgroundImage: widget.otherUserAvatar.isNotEmpty
                    ? NetworkImage(widget.otherUserAvatar)
                    : null,
                backgroundColor: const Color(0xFFDDC7A9),
                child: widget.otherUserAvatar.isEmpty
                    ? const Icon(Icons.person, color: Color(0xFF6E4B3A))
                    : null,
              ),
              const SizedBox(width: 10),
              Text(
                widget.otherUserName,
                style: GoogleFonts.dosis(
                  color: const Color(0xFF6E4B3A),
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          actions: [
            PopupMenuButton<String>(
              position: PopupMenuPosition.under,
              offset: const Offset(0, 16),
              elevation: 8,
              shadowColor: const Color(0x33000000),
              icon: const Icon(Icons.more_vert, color: Color(0xFF6E4B3A)),
              color: const Color(0xFFF8F8F8),
              constraints: const BoxConstraints(
                minWidth: 160, // <-- BOX WIDTH
                maxWidth: 160, // <-- BOX WIDTH (keep same as above)
              ),
              onSelected: (value) {
                if (value == 'report') {
                  _showReportDialog();
                } else if (value == 'block') {
                  _confirmBlockUser();
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem<String>(
                  value: 'report',
                  height: 40, // <-- HEIGHT OF EACH ITEM
                  child: Text(
                    'Report User',
                    style: GoogleFonts.dosis(
                      color: const Color(0xFF6E4B3A),
                      fontSize: 16, // <-- FONT SIZE
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'block',
                  height: 40, // <-- HEIGHT OF EACH ITEM
                  child: Text(
                    'Block User',
                    style: GoogleFonts.dosis(
                      color: const Color(0xFF8B0000),
                      fontSize: 16, // <-- FONT SIZE
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(height: 1, color: Color(0xFFE0E0E0)),
          ),
        ),
        body: SafeArea(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Column(
                children: [
                  Expanded(
                    child: ListView.builder(
                      controller: _scrollController,
                      itemCount: messages.length,
                      reverse: true,
                      itemBuilder: (context, index) {
                        final msg = messages[messages.length - 1 - index];
                        final isMe = msg['sender_id'] == userId;
                        final time = DateFormat('hh:mm a').format(
                            DateTime.parse(msg['created_at']).toLocal());

                        return Column(
                          children: [
                            if (_showDateHeader(index))
                              Padding(
                                padding: const EdgeInsets.all(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF2F2F2),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    DateFormat('MMMM d, y').format(
                                        DateTime.parse(msg['created_at'])
                                            .toLocal()),
                                    style: GoogleFonts.dosis(
                                      color: const Color(0xFF6E4B3A),
                                      fontSize: 15,
                                    ),
                                  ),
                                ),
                              ),
                            Align(
                              alignment: isMe
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 250),
                                margin: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 4),
                                padding: const EdgeInsets.all(10),
                                constraints:
                                    const BoxConstraints(maxWidth: 280),
                                decoration: BoxDecoration(
                                  color: isMe
                                      ? const Color(0xFF6E4B3A)
                                      : const Color(0xFFF8F8F8),
                                  border: Border.all(
                                      color: const Color(0xFF6E4B3A)),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: IntrinsicWidth(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (msg['file_url'] != null)
                                        FutureBuilder<String?>(
                                          future: _signedUrlFor(
                                              msg['file_url'] as String),
                                          builder: (context, snapshot) {
                                            final contentColor = isMe
                                                ? const Color(0xFFF8F8F8)
                                                : const Color(0xFF6E4B3A);

                                            Widget unavailable() => Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(Icons.broken_image,
                                                        size: 16,
                                                        color: contentColor),
                                                    const SizedBox(width: 4),
                                                    Text(
                                                      'Photo unavailable',
                                                      style: GoogleFonts.dosis(
                                                        fontSize: 15,
                                                        color: contentColor,
                                                      ),
                                                    ),
                                                  ],
                                                );

                                            if (snapshot.connectionState !=
                                                ConnectionState.done) {
                                              return SizedBox(
                                                width: 200,
                                                height: 120,
                                                child: Center(
                                                  child: SizedBox(
                                                    width: 22,
                                                    height: 22,
                                                    child:
                                                        CircularProgressIndicator(
                                                      color: contentColor,
                                                      strokeWidth: 2,
                                                    ),
                                                  ),
                                                ),
                                              );
                                            }

                                            final url = snapshot.data;
                                            if (url == null) {
                                              return unavailable();
                                            }

                                            return GestureDetector(
                                              onTap: () async {
                                                final isImage = RegExp(
                                                        r'\.(jpg|jpeg|png|gif|webp)',
                                                        caseSensitive: false)
                                                    .hasMatch(msg['file_url']
                                                        as String);

                                                if (isImage) {
                                                  Navigator.push(
                                                    context,
                                                    MaterialPageRoute(
                                                      builder: (_) =>
                                                          _FullScreenImageViewer(
                                                              imageUrl: url),
                                                      fullscreenDialog: true,
                                                    ),
                                                  );
                                                } else {
                                                  final uri = Uri.parse(url);
                                                  await launchUrl(uri,
                                                      mode: LaunchMode
                                                          .externalApplication);
                                                }
                                              },
                                              child: Image.network(
                                                url,
                                                width: 200,
                                                errorBuilder: (_, __, ___) =>
                                                    unavailable(),
                                              ),
                                            );
                                          },
                                        ),
                                      if (msg['message'] != null &&
                                          msg['message'].toString().isNotEmpty)
                                        Text(
                                          msg['message'],
                                          style: GoogleFonts.dosis(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w500,
                                            color: isMe
                                                ? const Color(0xFFF8F8F8)
                                                : const Color(0xFF6E4B3A),
                                          ),
                                        ),
                                      const SizedBox(height: 4),
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: Text(
                                          time,
                                          style: GoogleFonts.dosis(
                                              fontSize: 13,
                                              color: isMe
                                                  ? const Color(0xFFF8F8F8)
                                                  : const Color(0xFF8C7A70)),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (msg['id'] == lastReadMessageId)
                              Align(
                                alignment: Alignment.centerRight,
                                child: Padding(
                                  padding: const EdgeInsets.only(
                                      right: 12, bottom: 4),
                                  child: CircleAvatar(
                                    radius: 10,
                                    backgroundColor: const Color(0xFFDDC7A9),
                                    backgroundImage: widget
                                            .otherUserAvatar.isNotEmpty
                                        ? NetworkImage(widget.otherUserAvatar)
                                        : null,
                                    child: widget.otherUserAvatar.isEmpty
                                        ? const Icon(Icons.person,
                                            size: 10, color: Color(0xFF6E4B3A))
                                        : null,
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 66),
                ],
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_showAttachmentOptions)
                      Transform.translate(
                        offset: const Offset(0, -4),
                        child: _buildAttachmentPanel(),
                      ),
                    Container(
                      color: const Color(0xFFF8F8F8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 8),
                        child: Row(
                          children: [
                            IconButton(
                              icon: Icon(
                                _showAttachmentOptions
                                    ? Icons.close
                                    : Icons.add,
                                color: const Color(0xFF6E4B3A),
                              ),
                              onPressed: (widget.isDeletedAccount ||
                                      _isBlocked ||
                                      _otherUnverified)
                                  ? null
                                  : () {
                                      setState(() => _showAttachmentOptions =
                                          !_showAttachmentOptions);
                                    },
                            ),
                            Expanded(
                              child: (widget.isDeletedAccount ||
                                      _isBlocked ||
                                      _otherUnverified)
                                  ? Container(
                                      height: 50,
                                      alignment: Alignment.centerLeft,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 16),
                                      decoration: BoxDecoration(
                                        border: Border.all(
                                            color: const Color(0xFF6E4B3A)),
                                        borderRadius: BorderRadius.circular(24),
                                      ),
                                      child: Text(
                                        widget.isDeletedAccount
                                            ? 'This account has been deleted.'
                                            : _otherUnverified
                                                ? 'This Pawtner is currently unavailable.'
                                                : 'You can no longer message this user.',
                                        style: GoogleFonts.dosis(
                                          fontSize: 17,
                                          color: const Color(0xFFBDBDBD),
                                        ),
                                      ),
                                    )
                                  : TextField(
                                      controller: _messageController,
                                      textCapitalization:
                                          TextCapitalization.sentences,
                                      minLines: 1,
                                      maxLines: 5,
                                      onTap: () {
                                        if (_showAttachmentOptions) {
                                          setState(() =>
                                              _showAttachmentOptions = false);
                                        }
                                      },
                                      style: GoogleFonts.dosis(
                                        fontSize: 17,
                                        color: const Color(0xFF6E4B3A),
                                      ),
                                      decoration: InputDecoration(
                                        hintText: 'Type a message',
                                        hintStyle: GoogleFonts.dosis(
                                          fontSize: 17,
                                          color: const Color(0xFFBDBDBD),
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderSide: const BorderSide(
                                            color: Color(0xFF6E4B3A),
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(24),
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderSide: const BorderSide(
                                            color: Color(0xFF6E4B3A),
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(24),
                                        ),
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 14,
                                        ),
                                      ),
                                    ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              decoration: const BoxDecoration(
                                color: Color(0xFF6E4B3A),
                                shape: BoxShape.circle,
                              ),
                              child: IconButton(
                                icon: const Icon(Icons.send,
                                    color: Color(0xFFDDC7A9)),
                                onPressed: (widget.isDeletedAccount ||
                                        _isBlocked ||
                                        _otherUnverified)
                                    ? null
                                    : () => _sendMessage(
                                          text: _messageController.text,
                                        ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
