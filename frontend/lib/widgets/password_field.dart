import 'package:flutter/material.dart';

import '../utils/validators.dart';

// A password field with a show/hide toggle and a LIVE checklist of the
// password rules. Each rule turns green the instant it's satisfied, so the
// user sees exactly what's left while typing. It also reports validity to
// the parent (via onValidityChanged) so the parent can enable/disable the
// submit button.
class PasswordField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final bool showChecklist;
  final ValueChanged<bool>? onValidityChanged;
  final String? Function(String?)? validator;

  const PasswordField({
    super.key,
    required this.controller,
    this.label = 'Password',
    this.showChecklist = true,
    this.onValidityChanged,
    this.validator,
  });

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _obscure = true;
  bool _wasValid = false;

  @override
  void initState() {
    super.initState();
    // Listen to the text so the checklist updates on every keystroke.
    widget.controller.addListener(_handleChange);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleChange);
    super.dispose();
  }

  void _handleChange() {
    final isValid = passwordMeetsAll(widget.controller.text);
    if (isValid != _wasValid) {
      _wasValid = isValid;
      widget.onValidityChanged?.call(isValid); // tell the parent
    }
    setState(() {}); // repaint the checklist colors
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = widget.controller.text;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          controller: widget.controller,
          obscureText: _obscure,
          decoration: InputDecoration(
            labelText: widget.label,
            prefixIcon: const Icon(Icons.lock_outline),
            suffixIcon: IconButton(
              tooltip: _obscure ? 'Show password' : 'Hide password',
              icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
          validator: widget.validator ?? Validators.password,
        ),
        if (widget.showChecklist) ...[
          const SizedBox(height: 12),
          ...kPasswordRules.map((rule) {
            final met = rule.test(text);
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Icon(
                    met ? Icons.check_circle : Icons.circle_outlined,
                    size: 18,
                    color: met
                        ? theme.colorScheme.primary
                        : const Color(0xFFB8B0A6),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      rule.label,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: met
                            ? theme.colorScheme.primary
                            : const Color(0xFF8A8178),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ],
    );
  }
}
