import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Six-digit OTP field with per-digit boxes and clipboard paste support.
class OtpInput extends StatefulWidget {
  final ValueChanged<String>? onCompleted;
  final ValueChanged<String>? onChanged;
  final bool autoSubmitOnComplete;
  final Color? focusedBorderColor;
  final bool enabled;

  const OtpInput({
    super.key,
    this.onCompleted,
    this.onChanged,
    this.autoSubmitOnComplete = true,
    this.focusedBorderColor,
    this.enabled = true,
  });

  @override
  State<OtpInput> createState() => OtpInputState();
}

class OtpInputState extends State<OtpInput> {
  final List<TextEditingController> _controllers =
      List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _focusNodes = List.generate(6, (_) => FocusNode());

  String get value => _controllers.map((c) => c.text).join();

  void clear() {
    for (final c in _controllers) {
      c.clear();
    }
    _focusNodes.first.requestFocus();
  }

  Future<void> pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final digits = (data?.text ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return;
    _fillDigits(digits, startIndex: 0);
  }

  void _fillDigits(String digits, {required int startIndex}) {
    final chars = digits.split('');
    for (var i = 0; i < 6; i++) {
      _controllers[i].text = i < chars.length ? chars[i] : '';
    }
    setState(() {});
    widget.onChanged?.call(value);

    final filled = chars.length.clamp(0, 6);
    if (filled == 6) {
      _focusNodes.last.unfocus();
      if (widget.autoSubmitOnComplete) {
        widget.onCompleted?.call(value);
      }
    } else {
      _focusNodes[filled.clamp(0, 5)].requestFocus();
    }
  }

  void _onChanged(int index, String raw) {
    if (!widget.enabled) return;

    final digits = raw.replaceAll(RegExp(r'\D'), '');

    if (digits.length > 1) {
      _fillDigits(digits, startIndex: index);
      return;
    }

    final digit = digits.isEmpty ? '' : digits[0];
    _controllers[index].text = digit;
    _controllers[index].selection = TextSelection.collapsed(offset: digit.length);

    if (digit.isEmpty && index > 0) {
      _focusNodes[index - 1].requestFocus();
    } else if (digit.isNotEmpty && index < 5) {
      _focusNodes[index + 1].requestFocus();
    }

    widget.onChanged?.call(value);

    if (value.length == 6 && widget.autoSubmitOnComplete) {
      widget.onCompleted?.call(value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final focusedColor = widget.focusedBorderColor ?? Theme.of(context).colorScheme.primary;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: List.generate(6, (index) {
            return SizedBox(
              width: 48,
              child: TextField(
                controller: _controllers[index],
                focusNode: _focusNodes[index],
                enabled: widget.enabled,
                textAlign: TextAlign.center,
                autofillHints: index == 0 ? const [AutofillHints.oneTimeCode] : null,
                keyboardType: TextInputType.number,
                maxLength: 6,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                decoration: InputDecoration(
                  counterText: '',
                  contentPadding: const EdgeInsets.symmetric(vertical: 16),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: focusedColor, width: 2),
                  ),
                ),
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (v) => _onChanged(index, v),
              ),
            );
          }),
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: widget.enabled ? pasteFromClipboard : null,
          icon: const Icon(Icons.content_paste, size: 18),
          label: const Text('Paste code'),
        ),
      ],
    );
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    for (final f in _focusNodes) {
      f.dispose();
    }
    super.dispose();
  }
}

/// OTP row with optional verify button (registration flow).
class OtpInputWithButton extends StatefulWidget {
  final Future<void> Function(String code)? onSubmit;
  final bool loading;
  final Color? focusedBorderColor;
  final Color? buttonColor;
  final String buttonLabel;
  final bool enabled;

  const OtpInputWithButton({
    super.key,
    required this.onSubmit,
    this.loading = false,
    this.focusedBorderColor,
    this.buttonColor,
    this.buttonLabel = 'Verify & Create Account',
    this.enabled = true,
  });

  @override
  State<OtpInputWithButton> createState() => _OtpInputWithButtonState();
}

class _OtpInputWithButtonState extends State<OtpInputWithButton> {
  final GlobalKey<OtpInputState> _otpKey = GlobalKey<OtpInputState>();
  String _code = '';

  Future<void> _submit(String code) async {
    if (widget.loading || !widget.enabled) return;
    await widget.onSubmit?.call(code);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        OtpInput(
          key: _otpKey,
          enabled: widget.enabled && !widget.loading,
          focusedBorderColor: widget.focusedBorderColor,
          autoSubmitOnComplete: false,
          onChanged: (code) => setState(() => _code = code),
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: widget.loading || _code.length != 6 || !widget.enabled
              ? null
              : () => _submit(_code),
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 48),
            backgroundColor: widget.buttonColor,
          ),
          child: widget.loading
              ? const SizedBox(
                  height: 24,
                  width: 24,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(widget.buttonLabel),
                    const SizedBox(width: 8),
                    const Icon(Icons.check),
                  ],
                ),
        ),
      ],
    );
  }
}
