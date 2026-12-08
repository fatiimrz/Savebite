import 'package:flutter/material.dart';

//Written by Vincent Nguyen 
//The "X" for the top left corner to dismiss/close
class CloseForm extends StatelessWidget {
  final String title;
  final VoidCallback onClose;

  const CloseForm({
    super.key,
    required this.title,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context){
    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Close',
          onPressed: onClose,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          visualDensity: VisualDensity.compact,
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(title)),
      ],
    );
  }
}