import 'package:flutter/material.dart';

// A dropdown that shows chosen values as removable tags.
// Tap it -> a checklist drops down. Each pick becomes a chip inside the
// field, and each chip's X removes it. Selection is optional.
class MultiSelectField extends StatefulWidget {
  final String hint;
  final IconData icon;
  final List<String> options;
  final Set<String> initialValue;
  final ValueChanged<Set<String>> onChanged;

  const MultiSelectField({
    super.key,
    required this.hint,
    required this.icon,
    required this.options,
    required this.onChanged,
    this.initialValue = const {},
  });

  @override
  State<MultiSelectField> createState() => _MultiSelectFieldState();
}

class _MultiSelectFieldState extends State<MultiSelectField> {
  // This widget owns the current selection and reports it upward.
  late final Set<String> _selected = {...widget.initialValue};

  void _toggle(String option, bool isSelected) {
    setState(() {
      if (isSelected) {
        _selected.add(option);
      } else {
        _selected.remove(option);
      }
    });
    widget.onChanged(_selected); // parent reads these at submit time
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const borderColor = Color(0xFFD7E0D8);

    // LayoutBuilder tells us the field's width so the dropdown matches it.
    return LayoutBuilder(
      builder: (context, constraints) {
        final fieldWidth = constraints.maxWidth;

        return MenuAnchor(
          style: MenuStyle(
            backgroundColor: const WidgetStatePropertyAll(Colors.white),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(vertical: 8),
            ),
          ),

          // The checklist that drops down.
          menuChildren: [
            ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: fieldWidth,
                maxWidth: fieldWidth,
                maxHeight: 320,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: widget.options.map((option) {
                    final isSelected = _selected.contains(option);
                    return CheckboxListTile(
                      value: isSelected,
                      onChanged: (v) => _toggle(option, v ?? false),
                      title: Text(option),
                      controlAffinity: ListTileControlAffinity.leading,
                      dense: true,
                      activeColor: theme.colorScheme.primary,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ],

          // The field the user sees and taps.
          builder: (context, controller, child) {
            return InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () =>
                  controller.isOpen ? controller.close() : controller.open(),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  children: [
                    Icon(widget.icon, size: 22, color: const Color(0xFF6B756D)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _selected.isEmpty
                          // Nothing picked yet -> show the hint.
                          ? Text(
                              widget.hint,
                              style: const TextStyle(
                                color: Color(0xFF8A938C),
                                fontSize: 16,
                              ),
                            )
                          // Picks -> show them as removable tags.
                          : Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: _selected.map((option) {
                                return Chip(
                                  label: Text(option),
                                  onDeleted: () => _toggle(option, false),
                                  deleteIcon: const Icon(Icons.close, size: 16),
                                  backgroundColor:
                                      theme.colorScheme.primaryContainer,
                                  labelStyle: TextStyle(
                                    color: theme.colorScheme.onPrimaryContainer,
                                    fontSize: 13,
                                  ),
                                  side: BorderSide.none,
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                );
                              }).toList(),
                            ),
                    ),
                    Icon(
                      controller.isOpen
                          ? Icons.arrow_drop_up
                          : Icons.arrow_drop_down,
                      color: const Color(0xFF6B756D),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
