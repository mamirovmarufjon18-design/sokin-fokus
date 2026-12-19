import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../services/gemini_ai_service.dart';
import '../services/image_picker_service.dart';
import '../services/url_opener.dart';

class _AiChatMessage {
  final bool isUser;
  final String text;
  final Uint8List? imageBytes;
  final String? imageStatsLabel;
  final List<AiQuizQuestion>? quizQuestions;
  final bool isError;
  final bool rotatedKey;

  const _AiChatMessage({
    required this.isUser,
    required this.text,
    this.imageBytes,
    this.imageStatsLabel,
    this.quizQuestions,
    this.isError = false,
    this.rotatedKey = false,
  });
}

class AiAssistantScreen extends StatefulWidget {
  final List<String> apiKeys;
  final ValueChanged<List<String>> onSaveApiKeys;
  final GeminiAiService? aiService;
  final Future<PickedCompressedImage?> Function()? imagePicker;

  const AiAssistantScreen({
    super.key,
    required this.apiKeys,
    required this.onSaveApiKeys,
    this.aiService,
    this.imagePicker,
  });

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  static const List<String> _starterPrompts = [
    'Rasmdagi inglizcha matnni o\'zbekchaga tarjima qilib ber',
    'Shu test savolini yechimi bilan tushuntir',
    'Bugun chalg\'imasdan o\'qish uchun 3 ta amaliy maslahat ber',
  ];

  late final GeminiAiService _aiService;
  final TextEditingController _promptController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<_AiChatMessage> _messages = [];

  PickedCompressedImage? _pendingImage;
  bool _isSending = false;
  int _sentImageCount = 0;

  @override
  void initState() {
    super.initState();
    _aiService = widget.aiService ?? GeminiAiService();
  }

  @override
  void dispose() {
    _promptController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  String _formatKb(int bytes) {
    final kb = (bytes / 1024).round();
    if (kb >= 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '$kb KB';
  }

  String _buildImageStatsLabel(PickedCompressedImage img) {
    if (img.savedPercent <= 0) {
      return '${img.fileName} (${_formatKb(img.compressedBytes)})';
    }
    return '${_formatKb(img.originalBytes)} → ${_formatKb(img.compressedBytes)} (-${img.savedPercent}% tejaldi)';
  }

  Future<void> _pickImage() async {
    final picked = await (widget.imagePicker?.call() ?? pickAndCompressImage());
    if (!mounted || picked == null) return;
    setState(() {
      _pendingImage = picked;
    });
  }

  Future<void> _sendMessage([String? quickPrompt]) async {
    if (_isSending) return;

    if (widget.apiKeys.isEmpty) {
      await _showApiKeysDialog();
      if (!mounted || widget.apiKeys.isEmpty) return;
    }

    final text = (quickPrompt ?? _promptController.text).trim();
    final attachedImage = _pendingImage;
    if (text.isEmpty && attachedImage == null) return;

    final userPrompt = text.isEmpty
        ? 'Ushbu rasmdagi matn yoki savolni tushuntirib ber.'
        : text;
    final imgStats =
        attachedImage != null ? _buildImageStatsLabel(attachedImage) : null;

    final historySnapshot = _messages
        .where((m) => !m.isError)
        .map((m) => AiConversationTurn(isUser: m.isUser, text: m.text))
        .toList();

    setState(() {
      _isSending = true;
      _messages.add(
        _AiChatMessage(
          isUser: true,
          text: userPrompt,
          imageBytes: attachedImage?.bytes,
          imageStatsLabel: imgStats,
        ),
      );
      if (quickPrompt == null) {
        _promptController.clear();
      }
      _pendingImage = null;
    });
    _scrollToBottom();

    try {
      final result = await _aiService.ask(
        apiKeys: widget.apiKeys,
        prompt: userPrompt,
        compressedImageBytes: attachedImage?.bytes,
        imageMimeType: attachedImage?.mimeType ?? 'image/jpeg',
        recentHistory: historySnapshot,
      );
      if (!mounted) return;
      setState(() {
        _isSending = false;
        if (attachedImage != null) {
          _sentImageCount += 1;
        }
        _messages.add(
          _AiChatMessage(
            isUser: false,
            text: result.text,
            rotatedKey: result.rotatedFromExhaustedKey,
          ),
        );
      });
    } on GeminiAiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _messages.add(
          _AiChatMessage(
            isUser: false,
            text: e.message,
            isError: true,
          ),
        );
      });
    }
    _scrollToBottom();
  }

  Future<void> _generateQuiz() async {
    if (_isSending) return;

    if (widget.apiKeys.isEmpty) {
      await _showApiKeysDialog();
      if (!mounted || widget.apiKeys.isEmpty) return;
    }

    final topic = _promptController.text.trim();
    final attachedImage = _pendingImage;
    final userLabel = topic.isEmpty && attachedImage == null
        ? 'Tezkor ingliz tili va fokus mini-testi'
        : topic.isEmpty
            ? 'Rasmdan 3 savolli mini-test tuz'
            : 'Mini-test: $topic';
    final imgStats =
        attachedImage != null ? _buildImageStatsLabel(attachedImage) : null;

    setState(() {
      _isSending = true;
      _messages.add(
        _AiChatMessage(
          isUser: true,
          text: userLabel,
          imageBytes: attachedImage?.bytes,
          imageStatsLabel: imgStats,
        ),
      );
      _promptController.clear();
      _pendingImage = null;
    });
    _scrollToBottom();

    try {
      final result = await _aiService.generateMiniQuiz(
        apiKeys: widget.apiKeys,
        topic: topic,
        compressedImageBytes: attachedImage?.bytes,
        imageMimeType: attachedImage?.mimeType ?? 'image/jpeg',
      );
      if (!mounted) return;
      setState(() {
        _isSending = false;
        if (attachedImage != null) {
          _sentImageCount += 1;
        }
        _messages.add(
          _AiChatMessage(
            isUser: false,
            text: '3 savolli tezkor mini-test tayyor!',
            quizQuestions: result.questions,
            rotatedKey: result.rotated,
          ),
        );
      });
    } on GeminiAiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _messages.add(
          _AiChatMessage(
            isUser: false,
            text: e.message,
            isError: true,
          ),
        );
      });
    }
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _showApiKeysDialog() async {
    final controller = TextEditingController(
      text: widget.apiKeys.join('\n'),
    );

    final updated = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) {
        final scheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          title: const Text('Gemini AI kalitlari'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Bepul kalitni Google AI Studio dan oling. Limit tugab qolmasligi uchun har bir qatorga 1 tadan zaxira kalit ham kiritishingiz mumkin:',
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        openExternalUrl('https://aistudio.google.com/apikey'),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('Bepul kalit olish'),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('ai_keys_input'),
                  controller: controller,
                  minLines: 2,
                  maxLines: 5,
                  decoration: InputDecoration(
                    labelText: 'API kalit(lar) — har qatorga bitta',
                    hintText: 'AIzaSy...\nAIzaSy... (zaxira kalit)',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Bekor qilish'),
            ),
            FilledButton(
              key: const Key('ai_keys_save_btn'),
              onPressed: () {
                final parsed = controller.text
                    .split(RegExp(r'[\r\n,;]+'))
                    .map((e) => e.trim())
                    .where((e) => e.isNotEmpty)
                    .toList();
                Navigator.of(dialogContext).pop(parsed);
              },
              child: const Text('Saqlash'),
            ),
          ],
        );
      },
    );

    controller.dispose();
    if (updated != null && mounted) {
      widget.onSaveApiKeys(updated);
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              updated.isEmpty
                  ? 'API kalitlari tozalandi.'
                  : '${updated.length} ta Gemini API kalit saqlandi!',
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final keysCount = widget.apiKeys.length;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Sokin Fokus AI',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            Text(
              keysCount > 0
                  ? '$keysCount ta API kalit • Avto rasm siqish faol'
                  : 'Dars va rasmlar bo\'yicha AI yordamchi',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          if (_messages.isNotEmpty)
            IconButton(
              tooltip: 'Suhbatni tozalash',
              onPressed: () {
                setState(() {
                  _messages.clear();
                });
              },
              icon: const Icon(Icons.delete_sweep_rounded),
            ),
          IconButton(
            key: const Key('ai_keys_settings_btn'),
            tooltip: 'API kalitlar',
            onPressed: _showApiKeysDialog,
            icon: const Icon(Icons.key_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Row(
                children: [
                  Icon(Icons.compress_rounded, size: 18, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      keysCount > 0
                          ? 'Limit tejash yoqilgan: rasmlar <=1024px ga siqiladi • yuborilgan rasm: $_sentImageCount'
                          : 'Boshlash uchun bepul Gemini API kalitini ulang (zaxira kalit ham qo\'shish mumkin).',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (keysCount == 0) ...[
                    const SizedBox(width: 8),
                    FilledButton(
                      key: const Key('ai_setup_key_banner_btn'),
                      onPressed: _showApiKeysDialog,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text('Kalit ulash'),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: _messages.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      children: [
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: scheme.outlineVariant),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.auto_awesome_rounded,
                                    color: scheme.primary,
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    'Nimalarda yordam bera olaman?',
                                    style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '• Kitob yoki test rasmini yuklang — siqib yuboraman va tushuntirib beraman\n'
                                '• Inglizcha so\'z, grammatika va tarjimada yordam beraman\n'
                                '• Bir nechta zaxira kalit kiritsangiz, biri tugasa keyingisiga avtomatik o\'tadi',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  height: 1.45,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  ActionChip(
                                    key: const Key('ai_starter_quiz_chip'),
                                    avatar: Icon(
                                      Icons.quiz_rounded,
                                      size: 16,
                                      color: scheme.primary,
                                    ),
                                    label: const Text('3 savolli Mini-test tuzish'),
                                    onPressed: _generateQuiz,
                                  ),
                                  ..._starterPrompts.map((prompt) {
                                    return ActionChip(
                                      label: Text(prompt),
                                      onPressed: () => _sendMessage(prompt),
                                    );
                                  }),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      itemCount: _messages.length + (_isSending ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == _messages.length) {
                          return const Align(
                            alignment: Alignment.centerLeft,
                            child: Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                  SizedBox(width: 10),
                                  Text('AI javob tayyorlamoqda...'),
                                ],
                              ),
                            ),
                          );
                        }

                        final msg = _messages[index];
                        final bubbleColor = msg.isError
                            ? scheme.errorContainer
                            : msg.isUser
                                ? scheme.primaryContainer
                                : scheme.surfaceContainerLow;
                        final textColor = msg.isError
                            ? scheme.onErrorContainer
                            : msg.isUser
                                ? scheme.onPrimaryContainer
                                : scheme.onSurface;

                        return Align(
                          alignment: msg.isUser
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 560),
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: bubbleColor,
                              borderRadius: BorderRadius.circular(18),
                              border: msg.isUser
                                  ? null
                                  : Border.all(color: scheme.outlineVariant),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (msg.imageBytes != null) ...[
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: Image.memory(
                                      msg.imageBytes!,
                                      height: 150,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                  if (msg.imageStatsLabel != null) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      msg.imageStatsLabel!,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: textColor.withValues(alpha: 0.78),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                ],
                                if (msg.rotatedKey)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Text(
                                      'Zaxira API kalitga avtomatik o\'tildi',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: scheme.primary,
                                      ),
                                    ),
                                  ),
                                SelectableText(
                                  msg.text,
                                  style: TextStyle(
                                    color: textColor,
                                    fontSize: 14,
                                    height: 1.4,
                                  ),
                                ),
                                if (msg.quizQuestions != null &&
                                    msg.quizQuestions!.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  _AiQuizCard(questions: msg.quizQuestions!),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            if (_pendingImage != null)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(
                        _pendingImage!.bytes,
                        width: 44,
                        height: 44,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _pendingImage!.fileName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                          ),
                          Text(
                            _buildImageStatsLabel(_pendingImage!),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: scheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        setState(() {
                          _pendingImage = null;
                        });
                      },
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              ),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border(top: BorderSide(color: scheme.outlineVariant)),
              ),
              child: Row(
                children: [
                  IconButton.filledTonal(
                    key: const Key('ai_pick_image_btn'),
                    tooltip: 'Rasm yuklash (siqib yuboriladi)',
                    onPressed: _isSending ? null : _pickImage,
                    icon: const Icon(Icons.add_photo_alternate_rounded),
                  ),
                  const SizedBox(width: 4),
                  IconButton.filledTonal(
                    key: const Key('ai_quiz_btn'),
                    tooltip: 'Mavzu yoki rasmdan Mini-test tuzish',
                    onPressed: _isSending ? null : _generateQuiz,
                    icon: const Icon(Icons.quiz_rounded),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('ai_prompt_input'),
                      controller: _promptController,
                      minLines: 1,
                      maxLines: 3,
                      onSubmitted: (_) => _sendMessage(),
                      decoration: InputDecoration(
                        hintText: 'Savol yozing yoki rasm yuklang...',
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    key: const Key('ai_send_btn'),
                    tooltip: 'Yuborish',
                    onPressed: _isSending ? null : () => _sendMessage(),
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AiQuizCard extends StatefulWidget {
  final List<AiQuizQuestion> questions;

  const _AiQuizCard({required this.questions});

  @override
  State<_AiQuizCard> createState() => _AiQuizCardState();
}

class _AiQuizCardState extends State<_AiQuizCard> {
  final Map<int, int> _selectedOptions = {};

  int get _correctCount {
    var score = 0;
    for (var i = 0; i < widget.questions.length; i++) {
      if (_selectedOptions[i] == widget.questions[i].correctIndex) {
        score += 1;
      }
    }
    return score;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final answeredAll = _selectedOptions.length == widget.questions.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...List.generate(widget.questions.length, (qIdx) {
          final q = widget.questions[qIdx];
          final chosen = _selectedOptions[qIdx];
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${qIdx + 1}. ${q.question}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 8),
                ...List.generate(q.options.length, (optIdx) {
                  final isSelected = chosen == optIdx;
                  final isCorrect = optIdx == q.correctIndex;
                  Color? tileColor;
                  if (chosen != null) {
                    if (isCorrect) {
                      tileColor = Colors.green.withValues(alpha: 0.16);
                    } else if (isSelected) {
                      tileColor = scheme.errorContainer.withValues(alpha: 0.7);
                    }
                  }
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: InkWell(
                      onTap: chosen != null
                          ? null
                          : () {
                              setState(() {
                                _selectedOptions[qIdx] = optIdx;
                              });
                            },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: tileColor ??
                              scheme.surfaceContainerLow.withValues(alpha: 0.8),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isSelected
                                ? scheme.primary
                                : scheme.outlineVariant.withValues(alpha: 0.6),
                          ),
                        ),
                        child: Text(
                          q.options[optIdx],
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ),
                  );
                }),
                if (chosen != null && q.explanation.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    q.explanation,
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          );
        }),
        if (answeredAll)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Natija: $_correctCount / ${widget.questions.length} ta to\'g\'ri!',
              key: const Key('ai_quiz_score_banner'),
              style: TextStyle(
                color: scheme.onPrimaryContainer,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
      ],
    );
  }
}
