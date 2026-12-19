import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/pro_license.dart';

class ProMembershipSheet extends StatefulWidget {
  final String? currentLicenseCode;
  final bool isAdmin;
  final ValueChanged<String?> onUpdateLicense;

  const ProMembershipSheet({
    super.key,
    required this.currentLicenseCode,
    required this.isAdmin,
    required this.onUpdateLicense,
  });

  @override
  State<ProMembershipSheet> createState() => _ProMembershipSheetState();
}

class _ProMembershipSheetState extends State<ProMembershipSheet> {
  late final TextEditingController _codeController;
  String? _errorText;
  String? _generatedAdminCode;

  bool get _isProActive =>
      ProLicenseValidator.isValidCode(widget.currentLicenseCode);

  @override
  void initState() {
    super.initState();
    _codeController = TextEditingController(
      text: widget.currentLicenseCode ?? '',
    );
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  void _activateCode() {
    final code = ProLicenseValidator.normalize(_codeController.text);
    if (!ProLicenseValidator.isValidCode(code)) {
      setState(() {
        _errorText =
            'Noto\'g\'ri kod. Misol formati: SFPRO-XXXX-YYYY';
      });
      return;
    }
    widget.onUpdateLicense(code);
    Navigator.of(context).pop(true);
  }

  void _generateCodeForBuyer() {
    final seed = 1000 + math.Random().nextInt(8999);
    setState(() {
      _generatedAdminCode = ProLicenseValidator.generateCode(seed);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.workspace_premium_rounded,
                  color: _isProActive ? Colors.amber.shade700 : scheme.primary,
                  size: 28,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isProActive
                            ? 'Sokin Fokus Pro faol!'
                            : 'Sokin Fokus Pro',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        _isProActive
                            ? 'Litsenziya kodi: ${widget.currentLicenseCode}'
                            : 'Obuna va aktivatsiya kodi bilan barcha imkoniyatlar',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pro imkoniyatlari:',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                  SizedBox(height: 6),
                  Text(
                    '• Instagram, TikTok, YouTube cheksiz jadval va Qat\'iy rejim\n'
                    '• Lo-fi musiqa, Kamin, O\'rmon va shaxsiy MP3 pleer\n'
                    '• AI Mini-testlar va rasmli o\'quv tahlili\n'
                    '• Click / Payme / Telegram orqali olingan kod bilan faollashtirish',
                    style: TextStyle(fontSize: 13, height: 1.45),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('pro_code_input'),
              controller: _codeController,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: 'Aktivatsiya kodi',
                hintText: 'SFPRO-XXXX-YYYY',
                errorText: _errorText,
                prefixIcon: const Icon(Icons.vpn_key_rounded),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const Key('pro_activate_btn'),
              onPressed: _activateCode,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              icon: const Icon(Icons.verified_rounded),
              label: Text(
                _isProActive ? 'Kodni yangilash' : 'Pro rejimni faollashtirish',
              ),
            ),
            if (_isProActive) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () {
                  widget.onUpdateLicense(null);
                  Navigator.of(context).pop(false);
                },
                child: const Text('Litsenziyani o\'chirish (Bepul rejim)'),
              ),
            ],
            if (widget.isAdmin) ...[
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 8),
              Text(
                'Admin uchun: Mijozga Pro kod yaratish',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                key: const Key('admin_generate_pro_code_btn'),
                onPressed: _generateCodeForBuyer,
                icon: const Icon(Icons.confirmation_number_rounded),
                label: const Text('Yangi mijoz uchun Pro kod yaratish'),
              ),
              if (_generatedAdminCode != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: SelectableText(
                          _generatedAdminCode!,
                          key: const Key('generated_pro_code_text'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Nusxalash',
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: _generatedAdminCode!),
                          );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 18),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
