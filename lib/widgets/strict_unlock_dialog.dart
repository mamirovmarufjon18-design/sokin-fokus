import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

Future<bool> showStrictUnlockDialog(
  BuildContext context, {
  required String actionTitle,
  String description =
      'Qat\'iy rejim yoqilgan. Chiqish uchun quyidagi amalni yeching:',
  int? leftOperand,
  int? rightOperand,
}) async {
  final random = math.Random();
  final a = leftOperand ?? (12 + random.nextInt(8));
  final b = rightOperand ?? (3 + random.nextInt(5));

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => StrictUnlockDialog(
      actionTitle: actionTitle,
      description: description,
      leftOperand: a,
      rightOperand: b,
    ),
  );
  return result ?? false;
}

class StrictUnlockDialog extends StatefulWidget {
  final String actionTitle;
  final String description;
  final int leftOperand;
  final int rightOperand;

  const StrictUnlockDialog({
    super.key,
    required this.actionTitle,
    required this.description,
    required this.leftOperand,
    required this.rightOperand,
  });

  int get expectedAnswer => leftOperand * rightOperand;

  @override
  State<StrictUnlockDialog> createState() => _StrictUnlockDialogState();
}

class _StrictUnlockDialogState extends State<StrictUnlockDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _verifyAndSubmit() {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed == widget.expectedAnswer) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _errorText = 'Noto\'g\'ri javob. Diqqatni jamlashda davom eting!';
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      icon: Icon(Icons.lock_clock_rounded, color: scheme.error, size: 30),
      title: Text(widget.actionTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.description,
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13.5),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            decoration: BoxDecoration(
              color: scheme.primaryContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              '${widget.leftOperand} × ${widget.rightOperand} = ?',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('strict_unlock_input'),
            controller: _controller,
            keyboardType: TextInputType.number,
            autofocus: true,
            onSubmitted: (_) => _verifyAndSubmit(),
            decoration: InputDecoration(
              labelText: 'Javobni kiriting',
              errorText: _errorText,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Fokusda qolish'),
        ),
        FilledButton(
          key: const Key('strict_unlock_confirm'),
          onPressed: _verifyAndSubmit,
          style: FilledButton.styleFrom(
            backgroundColor: scheme.error,
            foregroundColor: scheme.onError,
          ),
          child: const Text('Tasdiqlash'),
        ),
      ],
    );
  }
}
