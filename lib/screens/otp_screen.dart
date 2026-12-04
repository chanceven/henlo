import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/services.dart';
import 'signin_screen.dart';

class OtpScreen extends StatefulWidget {
  final String email;
  final String name;
  final String contact;
  final String? businessName;
  final String? location;
  final String? typeOfService;
  final String? businessType;
  final String? availableAreas;
  final List<Map<String, dynamic>>? storeHours;
  final String? city;
  final num? locationLat;
  final num? locationLong;

  const OtpScreen({
    super.key,
    required this.email,
    required this.name,
    required this.contact,
    this.businessName,
    this.location,
    this.typeOfService,
    this.businessType,
    this.availableAreas,
    this.storeHours,
    this.city,
    this.locationLat,
    this.locationLong,
  });

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final _otpController = TextEditingController();
  final _otpFocusNode = FocusNode();
  bool _isLoading = false;
  bool _isResending = false;
  bool _isVerified = false;
  String _lastAutoSubmitted = '';
  int _secondsRemaining = 300; // 5 minutes
  Timer? _timer;
  bool get _canResend => _secondsRemaining == 0;

  @override
  void initState() {
    super.initState();

    _otpFocusNode.addListener(() {
      if (mounted) setState(() {});
    });

    _otpController.addListener(() {
      final code = _otpController.text;
      if (code.length == 6 && code != _lastAutoSubmitted && !_isLoading) {
        _lastAutoSubmitted = code;
        _otpFocusNode.unfocus();
        _verifyOtp();
      }
      if (code.length < 6) _lastAutoSubmitted = '';
    });

    _startTimer();
  }

  void _showKeyboard() {
    if (_otpFocusNode.hasFocus) {
      SystemChannels.textInput.invokeMethod('TextInput.show');
    } else {
      _otpFocusNode.requestFocus();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otpController.dispose();
    _otpFocusNode.dispose();
    super.dispose();
  }

  void _startTimer() {
    _secondsRemaining = 300;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsRemaining == 0) {
        timer.cancel();
      } else {
        setState(() => _secondsRemaining--);
      }
    });
  }

  String get _timerText {
    final minutes = _secondsRemaining ~/ 60;
    final seconds = _secondsRemaining % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  Future<void> _resendOtp() async {
    if (!_canResend) return;
    setState(() => _isResending = true);
    try {
      await Supabase.instance.client.auth.resend(
        type: OtpType.signup,
        email: widget.email,
      );
      _otpController.clear();
      _startTimer();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("A new code has been sent to your email.",
              style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9))),
          backgroundColor: const Color(0xFF6E4B3A),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 140),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Failed to resend code. Please try again.",
              style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9))),
          backgroundColor: const Color(0xFF6E4B3A),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 140),
        ),
      );
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  Future<void> _verifyOtp() async {
    if (!_isVerified) {
      if (_otpController.text.trim().length != 6) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Please enter the 6-digit OTP.",
                style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9))),
            backgroundColor: const Color(0xFF6E4B3A),
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 140),
          ),
        );
        return;
      }
    }

    setState(() => _isLoading = true);

    if (!_isVerified) {
      try {
        await Supabase.instance.client.auth.verifyOTP(
          email: widget.email,
          token: _otpController.text.trim(),
          type: OtpType.signup,
        );
        _isVerified = true;
      } catch (e) {
        debugPrint('Error verifying OTP: $e');
        if (!mounted) return;
        setState(() => _isLoading = false);
        _otpController.clear();
        _otpFocusNode.requestFocus();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Invalid or expired OTP. Please try again.",
                style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9))),
            backgroundColor: const Color(0xFF6E4B3A),
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 140),
          ),
        );
        return;
      }
    }

    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) {
        throw Exception('No authenticated user after OTP verification.');
      }

      if (widget.businessName != null) {
        // pawtner
        await Supabase.instance.client.from('pawtners').upsert({
          'id': user.id,
          'full_name': widget.name,
          'email': widget.email,
          'contact_number': widget.contact,
          'business_name': widget.businessName,
          'business_address': widget.location,
          'city': widget.city,
          'location_lat': widget.locationLat,
          'location_long': widget.locationLong,
          'service_type': widget.typeOfService,
          'business_type': widget.businessType,
          'available_areas': widget.availableAreas,
          'verified': false,
          'created_at': DateTime.now().toUtc().toIso8601String(),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
          'verified_at': null,
        });

        final hours = widget.storeHours;
        if (hours != null && hours.isNotEmpty) {
          await Supabase.instance.client.from('pawtner_hours').upsert(
                hours.map((h) => {...h, 'pawtner_id': user.id}).toList(),
                onConflict: 'pawtner_id,day_of_week',
              );
        }
      } else {
        // furrent
        await Supabase.instance.client.from('furrents').upsert({
          'id': user.id,
          'full_name': widget.name,
          'email': widget.email,
          'contact_number': widget.contact,
          'created_at': DateTime.now().toUtc().toIso8601String(),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        });
      }

      await Supabase.instance.client.auth.signOut();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            "Email verified! Please sign in.",
            style: GoogleFonts.dosis(
              color: const Color(0xFFDDC7A9),
            ),
          ),
          backgroundColor: const Color(0xFF6E4B3A),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 140),
          duration: const Duration(seconds: 3),
        ),
      );

      await Future.delayed(const Duration(seconds: 3));

      if (!mounted) return;

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const SignInScreen()),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              "Your email was verified, but we couldn't finish setting up your account. Please tap Verify to try again.",
              style: GoogleFonts.dosis(color: const Color(0xFFDDC7A9))),
          backgroundColor: const Color(0xFF6E4B3A),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 140),
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: const Color(0xFFF8F8F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF8F8F8),
        elevation: 0,
        leading: BackButton(
          color: const Color(0xFF6E4B3A),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            } else {
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const SignInScreen()),
                (route) => false,
              );
            }
          },
        ),
        title: const SizedBox.shrink(),
        centerTitle: true,
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          FocusScope.of(context).unfocus();
        },
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Stack(
              children: [
                // Top Content
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      "We've sent a 6-digit\nverification code to",
                      textAlign: TextAlign.left,
                      style: GoogleFonts.dosis(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF6E4B3A),
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.email,
                      textAlign: TextAlign.left,
                      style: GoogleFonts.dosis(
                        fontSize: 18,
                        fontWeight: FontWeight.w400,
                        color: const Color(0xFF6E4B3A),
                      ),
                    ),
                    const SizedBox(height: 40),
                    SizedBox(
                      height: 56,
                      child: Stack(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: List.generate(6, (index) {
                              final text = _otpController.text;
                              final active = _otpFocusNode.hasFocus &&
                                  index == (text.length < 6 ? text.length : 5);
                              return Container(
                                width: 48,
                                height: 56,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: const Color(0xFF6E4B3A),
                                    width: active ? 4 : 2,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  index < text.length ? text[index] : '',
                                  style: GoogleFonts.dosis(
                                    fontSize: 28,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF6E4B3A),
                                  ),
                                ),
                              );
                            }),
                          ),
                          Positioned.fill(
                            child: TextField(
                              controller: _otpController,
                              focusNode: _otpFocusNode,
                              autofocus: true,
                              keyboardType: TextInputType.number,
                              autofillHints: const [AutofillHints.oneTimeCode],
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(6),
                              ],
                              showCursor: false,
                              expands: true,
                              maxLines: null,
                              minLines: null,
                              style: const TextStyle(
                                color: Colors.transparent,
                                fontSize: 1,
                              ),
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                counterText: '',
                              ),
                              onTap: () {
                                _otpController.selection =
                                    TextSelection.collapsed(
                                  offset: _otpController.text.length,
                                );
                                _showKeyboard();
                              },
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                // Fixed Bottom Controls
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!_canResend)
                        Text(
                          'Code expires in $_timerText',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.dosis(
                            fontSize: 14,
                            color: Colors.grey[500],
                          ),
                        )
                      else
                        GestureDetector(
                          onTap: _isResending ? null : _resendOtp,
                          child: Text(
                            'Resend code',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.dosis(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF6E4B3A),
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      const SizedBox(height: 28),
                      SizedBox(
                        height: 52,
                        child: ElevatedButton(
                          onPressed: _isLoading ? null : _verifyOtp,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF6E4B3A),
                            foregroundColor: const Color(0xFFDDC7A9),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: _isLoading
                              ? const CircularProgressIndicator(
                                  color: Color(0xFFDDC7A9),
                                  strokeWidth: 2.5,
                                )
                              : Text(
                                  'Verify',
                                  style: GoogleFonts.dosis(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w600,
                                  ),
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
      ),
    );
  }
}
