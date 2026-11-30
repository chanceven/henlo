import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

class TimeSegmentInput extends StatefulWidget {
  final String initialTime;
  final ValueChanged<String> onChanged;
  final VoidCallback? onClosingDropdowns;
  final bool enabled;
  final Color borderColor;
  final double borderRadius;

  const TimeSegmentInput({
    super.key,
    required this.initialTime,
    required this.onChanged,
    this.onClosingDropdowns,
    this.enabled = true,
    this.borderColor = const Color(0xFF6E4B3A),
    this.borderRadius = 8,
  });

  @override
  State<TimeSegmentInput> createState() => _TimeSegmentInputState();
}

class _TimeSegmentInputState extends State<TimeSegmentInput> {
  bool _editing = false;
  String _displayTime = '';

  late final TextEditingController _hourCtrl;
  late final TextEditingController _minuteCtrl;
  late final TextEditingController _periodCtrl;

  final FocusNode _hourFocus = FocusNode(debugLabel: 'time-hour');
  final FocusNode _minuteFocus = FocusNode(debugLabel: 'time-minute');
  final FocusNode _periodFocus = FocusNode(debugLabel: 'time-period');
  final FocusScopeNode _scopeNode = FocusScopeNode(debugLabel: 'time-scope');

  @override
  void initState() {
    super.initState();
    _displayTime = widget.initialTime;
    final parsed = _parse(_displayTime);
    _hourCtrl = TextEditingController(text: parsed.hour);
    _minuteCtrl = TextEditingController(text: parsed.minute);
    _periodCtrl = TextEditingController(text: parsed.period);
    _scopeNode.addListener(_handleScopeFocusChange);
  }

  ({String hour, String minute, String period}) _parse(String time) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)$', caseSensitive: false)
        .firstMatch(time.trim());
    if (match != null) {
      return (
        hour: match.group(1)!,
        minute: match.group(2)!,
        period: match.group(3)!.toUpperCase(),
      );
    }
    return (hour: '9', minute: '00', period: 'AM');
  }

  void _handleScopeFocusChange() {
    if (!_scopeNode.hasFocus && _editing) {
      _commit();
    }
  }

  void _commit() {
    int hour = int.tryParse(_hourCtrl.text) ?? 9;
    if (hour < 1) hour = 1;
    if (hour > 12) hour = 12;

    int minute = int.tryParse(_minuteCtrl.text) ?? 0;
    if (minute < 0) minute = 0;
    if (minute > 59) minute = 59;

    String period = _periodCtrl.text.toUpperCase();
    if (period != 'AM' && period != 'PM') period = 'AM';

    final formatted = '$hour:${minute.toString().padLeft(2, '0')} $period';

    _hourCtrl.text = hour.toString();
    _minuteCtrl.text = minute.toString().padLeft(2, '0');
    _periodCtrl.text = period;

    if (!mounted) {
      _displayTime = formatted;
      _editing = false;
      widget.onChanged(formatted);
      return;
    }

    setState(() {
      _displayTime = formatted;
      _editing = false;
    });

    widget.onChanged(formatted);
  }

  void _startEditing() {
    if (!widget.enabled) return;
    widget.onClosingDropdowns?.call();

    final parsed = _parse(_displayTime);
    _hourCtrl.text = parsed.hour;
    _minuteCtrl.text = parsed.minute;
    _periodCtrl.text = parsed.period;

    setState(() {
      _editing = true;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _hourFocus.requestFocus();
      _hourCtrl.selection =
          TextSelection(baseOffset: 0, extentOffset: _hourCtrl.text.length);
    });
  }

  @override
  void dispose() {
    _scopeNode.removeListener(_handleScopeFocusChange);
    _hourFocus.dispose();
    _minuteFocus.dispose();
    _periodFocus.dispose();
    _scopeNode.dispose();
    _hourCtrl.dispose();
    _minuteCtrl.dispose();
    _periodCtrl.dispose();
    super.dispose();
  }

  void _onHourChanged(String val) {
    if (val.isEmpty) return;
    final n = int.tryParse(val) ?? 0;
    final shouldAdvance = val.length == 2 || n >= 2;
    if (shouldAdvance) {
      if (val.length == 2 && n > 12) {
        _hourCtrl.text = '12';
      }
      if (val.length == 1 && n == 0) {
        return;
      }
      _minuteFocus.requestFocus();
      _minuteCtrl.selection =
          TextSelection(baseOffset: 0, extentOffset: _minuteCtrl.text.length);
    }
  }

  void _onMinuteChanged(String val) {
    if (val.isEmpty) return;
    final n = int.tryParse(val) ?? 0;
    final shouldAdvance = val.length == 2 || n >= 6;
    if (shouldAdvance) {
      if (val.length == 2 && n > 59) {
        _minuteCtrl.text = '59';
      }
      _periodFocus.requestFocus();
      _periodCtrl.selection =
          TextSelection(baseOffset: 0, extentOffset: _periodCtrl.text.length);
    }
  }

  Widget _segment({
    required TextEditingController controller,
    required FocusNode focusNode,
    required int maxLength,
    required List<TextInputFormatter> formatters,
    required ValueChanged<String> onTextChanged,
    double width = 24,
  }) {
    return SizedBox(
      width: width,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        maxLength: maxLength,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.text,
        inputFormatters: formatters,
        style: GoogleFonts.dosis(
          color: const Color(0xFF6E4B3A),
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        decoration: const InputDecoration(
          counterText: '',
          isDense: true,
          contentPadding: EdgeInsets.symmetric(vertical: 4),
          border: InputBorder.none,
        ),
        onChanged: onTextChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_editing) {
      return GestureDetector(
        onTap: _startEditing,
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            border: Border.all(
              color:
                  widget.enabled ? widget.borderColor : const Color(0xFFE0E0E0),
            ),
            color: widget.enabled
                ? const Color(0xFFFFFFFF)
                : const Color(0xFFF2F2F2),
          ),
          child: Text(
            _displayTime,
            textAlign: TextAlign.center,
            style: GoogleFonts.dosis(
              color: widget.enabled
                  ? const Color(0xFF6E4B3A)
                  : const Color(0xFF9E9E9E),
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }

    return FocusScope(
      node: _scopeNode,
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          border: Border.all(color: const Color(0xFF6E4B3A), width: 1.4),
          color: const Color(0xFFFFFFFF),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            _segment(
              controller: _hourCtrl,
              focusNode: _hourFocus,
              maxLength: 2,
              formatters: [FilteringTextInputFormatter.digitsOnly],
              onTextChanged: _onHourChanged,
            ),
            Text(
              ':',
              style: GoogleFonts.dosis(
                  color: const Color(0xFF6E4B3A),
                  fontSize: 17,
                  fontWeight: FontWeight.w600),
            ),
            _segment(
              controller: _minuteCtrl,
              focusNode: _minuteFocus,
              maxLength: 2,
              formatters: [FilteringTextInputFormatter.digitsOnly],
              onTextChanged: _onMinuteChanged,
            ),
            const SizedBox(width: 4),
            _segment(
              controller: _periodCtrl,
              focusNode: _periodFocus,
              maxLength: 2,
              width: 34,
              formatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[AaPp]')),
                TextInputFormatter.withFunction((oldValue, newValue) {
                  if (newValue.text.isEmpty) return newValue;
                  final letter =
                      newValue.text[newValue.text.length - 1].toUpperCase();
                  final period = letter == 'P' ? 'PM' : 'AM';
                  return TextEditingValue(
                    text: period,
                    selection: TextSelection.collapsed(offset: period.length),
                  );
                }),
              ],
              onTextChanged: (_) {},
            ),
          ],
        ),
      ),
    );
  }
}
