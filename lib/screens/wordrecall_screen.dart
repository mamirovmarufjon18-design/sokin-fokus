import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../models/study_resource.dart';
import '../services/http_transport.dart';
import '../services/http_transport_stub.dart'
    if (dart.library.js_interop) '../services/http_transport_web.dart'
    if (dart.library.io) '../services/http_transport_io.dart';
import '../services/url_opener.dart';
import '../widgets/wordrecall_embed_stub.dart'
    if (dart.library.js_interop) '../widgets/wordrecall_embed_web.dart'
    if (dart.library.io) '../widgets/wordrecall_embed_io.dart';

class WordRecallScreen extends StatefulWidget {
  final String url;
  final List<StudyResource> resources;
  final bool isShieldActive;
  final String shieldLabel;
  final ValueListenable<int>? activeTimerSecondsListenable;
  final String activeTaskTitle;
  final HttpTransport? dictionaryTransport;

  const WordRecallScreen({
    super.key,
    this.url = 'https://wordrecalluz.netlify.app/',
    this.resources = const [],
    this.isShieldActive = false,
    this.shieldLabel = '',
    this.activeTimerSecondsListenable,
    this.activeTaskTitle = '',
    this.dictionaryTransport,
  });

  @override
  State<WordRecallScreen> createState() => _WordRecallScreenState();
}

class _WordRecallScreenState extends State<WordRecallScreen> {
  int _reloadVersion = 0;
  late String _activeUrl;

  @override
  void initState() {
    super.initState();
    _activeUrl = _resolveInitialUrl();
  }

  @override
  void didUpdateWidget(covariant WordRecallScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url || oldWidget.resources != widget.resources) {
      final matching = _effectiveResources.any((r) => r.url == _activeUrl);
      if (!matching) {
        _activeUrl = _resolveInitialUrl();
      }
    }
  }

  List<StudyResource> get _effectiveResources {
    if (widget.resources.isNotEmpty) return widget.resources;
    return [
      StudyResource(
        id: 'primary',
        title: 'WordRecallUZ',
        subtitle: '4000 Essential English Words',
        url: widget.url,
      ),
    ];
  }

  String _resolveInitialUrl() {
    if (widget.url.trim().isNotEmpty) return widget.url.trim();
    return _effectiveResources.first.url;
  }

  StudyResource get _currentResource {
    for (final res in _effectiveResources) {
      if (res.url == _activeUrl) return res;
    }
    return _effectiveResources.first;
  }

  bool get _isBuiltInCambridgeView {
    final res = _currentResource;
    return res.id == 'cambridge' ||
        res.url.toLowerCase().contains('dictionary.cambridge.org');
  }

  String _formatRemaining(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final hours = safe ~/ 3600;
    final minutes = ((safe % 3600) ~/ 60).toString().padLeft(2, '0');
    final seconds = (safe % 60).toString().padLeft(2, '0');
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:$minutes:$seconds';
    }
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final resources = _effectiveResources;
    final current = _currentResource;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Dars: ${current.title}',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            Text(
              current.subtitle.isEmpty
                  ? 'Fokus paytidagi o\'quv resursi'
                  : current.subtitle,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          if (widget.isShieldActive)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Chip(
                avatar: Icon(
                  Icons.shield_rounded,
                  size: 16,
                  color: scheme.primary,
                ),
                label: Text(
                  widget.shieldLabel.isEmpty ? 'Himoya faol' : widget.shieldLabel,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                visualDensity: VisualDensity.compact,
              ),
            ),
          IconButton(
            tooltip: 'Yangi oynada ochish',
            onPressed: () => openExternalUrl(_activeUrl),
            icon: const Icon(Icons.open_in_new_rounded),
          ),
          if (!_isBuiltInCambridgeView)
            IconButton(
              tooltip: 'Yangilash',
              onPressed: () {
                setState(() {
                  _reloadVersion += 1;
                });
              },
              icon: const Icon(Icons.refresh_rounded),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (widget.activeTimerSecondsListenable != null)
              ValueListenableBuilder<int>(
                valueListenable: widget.activeTimerSecondsListenable!,
                builder: (context, seconds, _) {
                  return Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    color: const Color(0xFF0C1815),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.timer_rounded,
                          size: 16,
                          color: Color(0xFF4FD1B5),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            widget.activeTaskTitle.isEmpty
                                ? 'Fokus taymeri faol'
                                : widget.activeTaskTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFF4FD1B5).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _formatRemaining(seconds),
                            key: const Key('wordrecall_live_timer'),
                            style: const TextStyle(
                              color: Color(0xFF7BE3CC),
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            if (resources.length > 1)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  border: Border(
                    bottom: BorderSide(color: scheme.outlineVariant),
                  ),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: resources.map((resource) {
                      final selected = resource.url == _activeUrl;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(resource.title),
                          selected: selected,
                          onSelected: (_) {
                            setState(() {
                              _activeUrl = resource.url;
                            });
                          },
                          visualDensity: VisualDensity.compact,
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
            Expanded(
              child: _isBuiltInCambridgeView
                  ? _BuiltInDictionaryPanel(
                      cambridgeBaseUrl: _activeUrl,
                      transport: widget.dictionaryTransport,
                    )
                  : buildWordRecallEmbed(
                      url: _activeUrl,
                      reloadVersion: _reloadVersion,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DictionaryDefinition {
  final String english;
  final String? uzbek;

  const _DictionaryDefinition({
    required this.english,
    this.uzbek,
  });
}

class _DictionaryMeaning {
  final String partOfSpeech;
  final List<_DictionaryDefinition> definitions;
  final String? example;
  final String? exampleUzbek;

  const _DictionaryMeaning({
    required this.partOfSpeech,
    required this.definitions,
    this.example,
    this.exampleUzbek,
  });
}

class _DictionaryEntry {
  final String word;
  final String phonetic;
  final String? uzbekWord;
  final List<String> uzbekAlternatives;
  final List<_DictionaryMeaning> meanings;

  const _DictionaryEntry({
    required this.word,
    required this.phonetic,
    this.uzbekWord,
    this.uzbekAlternatives = const [],
    required this.meanings,
  });
}

class _BuiltInDictionaryPanel extends StatefulWidget {
  final String cambridgeBaseUrl;
  final HttpTransport? transport;

  const _BuiltInDictionaryPanel({
    required this.cambridgeBaseUrl,
    this.transport,
  });

  @override
  State<_BuiltInDictionaryPanel> createState() =>
      _BuiltInDictionaryPanelState();
}

class _BuiltInDictionaryPanelState extends State<_BuiltInDictionaryPanel> {
  static const Map<String, _DictionaryEntry> _starterEntries = {
    'focus': _DictionaryEntry(
      word: 'focus',
      phonetic: '/ˈfəʊ.kəs/',
      uzbekWord: 'diqqat',
      uzbekAlternatives: ['fokus', 'markaz', 'e\'tibor qaratmoq'],
      meanings: [
        _DictionaryMeaning(
          partOfSpeech: 'noun / verb',
          definitions: [
            _DictionaryDefinition(
              english: 'The center of interest, attention, or activity.',
              uzbek: 'Qiziqish, e\'tibor yoki faoliyat markazi.',
            ),
            _DictionaryDefinition(
              english: 'To give your full attention to one task without distraction.',
              uzbek: 'Chalg\'imasdan bitta vazifaga butun e\'tiborni qaratmoq.',
            ),
          ],
          example: 'Keep your focus on one important goal at a time.',
          exampleUzbek:
              'Bir vaqtning o\'zida bitta muhim maqsadga e\'tiboringizni qarating.',
        ),
      ],
    ),
    'discipline': _DictionaryEntry(
      word: 'discipline',
      phonetic: '/ˈdɪs.ə.plɪn/',
      uzbekWord: 'intizom',
      uzbekAlternatives: ['tartib', 'qat\'iyat'],
      meanings: [
        _DictionaryMeaning(
          partOfSpeech: 'noun',
          definitions: [
            _DictionaryDefinition(
              english:
                  'The ability to control your behavior and keep working steadily even when it is difficult.',
              uzbek:
                  'O\'zini boshqara olish va qiyin bo\'lganda ham izchil ishlashda davom etish qobiliyati.',
            ),
          ],
          example: 'Daily study builds strong discipline over time.',
          exampleUzbek:
              'Har kunlik o\'qish vaqt o\'tishi bilan kuchli intizomni shakllantiradi.',
        ),
      ],
    ),
    'resilient': _DictionaryEntry(
      word: 'resilient',
      phonetic: '/rɪˈzɪl.i.ənt/',
      uzbekWord: 'bardoshli',
      uzbekAlternatives: ['chidamli', 'matonatli'],
      meanings: [
        _DictionaryMeaning(
          partOfSpeech: 'adjective',
          definitions: [
            _DictionaryDefinition(
              english: 'Able to recover quickly after difficulties or setbacks.',
              uzbek:
                  'Qiyinchiliklar yoki muvaffaqiyatsizliklardan keyin tez o\'ziga kela oladigan.',
            ),
          ],
          example: 'Resilient learners keep improving after every mistake.',
          exampleUzbek:
              'Matonatli o\'quvchilar har bir xatodan keyin rivojlanishda davom etadi.',
        ),
      ],
    ),
  };

  late final TextEditingController _controller;
  late final HttpTransport _transport;
  _DictionaryEntry _currentEntry = _starterEntries['focus']!;
  bool _isLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: 'focus');
    _transport = widget.transport ?? createHttpTransport();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<({String? main, List<String> alternatives})> _translateWordToUzbek(
    String word,
  ) async {
    try {
      final res = await _transport.request(
        'GET',
        'https://translate.googleapis.com/translate_a/single?client=gtx&sl=en&tl=uz&dt=t&dt=bd&q=${Uri.encodeComponent(word)}',
      );
      if (!res.isOk) return (main: null, alternatives: const <String>[]);
      final decoded = jsonDecode(res.body);
      if (decoded is! List || decoded.isEmpty) {
        return (main: null, alternatives: const <String>[]);
      }

      String? main;
      if (decoded[0] is List) {
        final buffer = StringBuffer();
        for (final seg in (decoded[0] as List)) {
          if (seg is List && seg.isNotEmpty && seg[0] is String) {
            buffer.write(seg[0] as String);
          }
        }
        final combined = buffer.toString().trim();
        if (combined.isNotEmpty) {
          main = combined;
        }
      }

      final alts = <String>[];
      if (decoded.length > 1 && decoded[1] is List) {
        for (final group in (decoded[1] as List)) {
          if (group is List && group.length > 1 && group[1] is List) {
            for (final candidate in (group[1] as List)) {
              if (candidate is String &&
                  candidate.trim().isNotEmpty &&
                  candidate.trim().toLowerCase() != main?.toLowerCase() &&
                  !alts.contains(candidate.trim()) &&
                  alts.length < 4) {
                alts.add(candidate.trim());
              }
            }
          }
        }
      }
      return (main: main, alternatives: alts);
    } catch (_) {
      return (main: null, alternatives: const <String>[]);
    }
  }

  Future<List<String?>> _translateLinesToUzbek(List<String> lines) async {
    if (lines.isEmpty) return const [];
    try {
      final joined = lines.map((l) => l.replaceAll('\n', ' ').trim()).join('\n');
      final res = await _transport.request(
        'GET',
        'https://translate.googleapis.com/translate_a/single?client=gtx&sl=en&tl=uz&dt=t&q=${Uri.encodeComponent(joined)}',
      );
      if (!res.isOk) return List<String?>.filled(lines.length, null);
      final decoded = jsonDecode(res.body);
      if (decoded is! List || decoded.isEmpty || decoded[0] is! List) {
        return List<String?>.filled(lines.length, null);
      }
      final buffer = StringBuffer();
      for (final seg in (decoded[0] as List)) {
        if (seg is List && seg.isNotEmpty && seg[0] is String) {
          buffer.write(seg[0] as String);
        }
      }
      final translatedLines = buffer
          .toString()
          .split('\n')
          .map((s) => s.trim())
          .toList();
      if (translatedLines.length != lines.length) {
        return List<String?>.filled(lines.length, null);
      }
      return translatedLines
          .map((s) => s.isEmpty ? null : s)
          .toList();
    } catch (_) {
      return List<String?>.filled(lines.length, null);
    }
  }

  Future<void> _lookupWord([String? overrideWord]) async {
    final raw = (overrideWord ?? _controller.text).trim().toLowerCase();
    if (raw.isEmpty) return;
    if (overrideWord != null) {
      _controller.text = raw;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final dictFuture = _transport.request(
        'GET',
        'https://api.dictionaryapi.dev/api/v2/entries/en/${Uri.encodeComponent(raw)}',
      );
      final wordTrFuture = _translateWordToUzbek(raw);

      final res = await dictFuture;
      final wordTr = await wordTrFuture;
      if (!mounted) return;

      if (res.isOk) {
        final decoded = jsonDecode(res.body);
        if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
          final parsed = _parseEntry(
            Map<String, dynamic>.from(decoded.first as Map),
            uzbekWord: wordTr.main,
            uzbekAlternatives: wordTr.alternatives,
          );
          final enriched = await _attachUzbekLines(parsed);
          if (!mounted) return;
          setState(() {
            _currentEntry = enriched;
            _isLoading = false;
          });
          return;
        }
      }

      if (_starterEntries.containsKey(raw)) {
        setState(() {
          _currentEntry = _starterEntries[raw]!;
          _isLoading = false;
        });
        return;
      }

      if (wordTr.main != null && wordTr.main!.isNotEmpty) {
        setState(() {
          _currentEntry = _DictionaryEntry(
            word: raw,
            phonetic: '',
            uzbekWord: wordTr.main,
            uzbekAlternatives: wordTr.alternatives,
            meanings: const [],
          );
          _isLoading = false;
        });
        return;
      }

      setState(() {
        _isLoading = false;
        _error =
            '"$raw" so\'zi bo\'yicha izoh topilmadi. Pastdagi Cambridge tugmasi orqali brauzerda ko\'rishingiz mumkin.';
      });
    } catch (_) {
      if (!mounted) return;
      if (_starterEntries.containsKey(raw)) {
        setState(() {
          _currentEntry = _starterEntries[raw]!;
          _isLoading = false;
        });
        return;
      }
      setState(() {
        _isLoading = false;
        _error =
            'Internet ulanishini tekshiring yoki Cambridge saytida oching.';
      });
    }
  }

  Future<_DictionaryEntry> _attachUzbekLines(_DictionaryEntry entry) async {
    final textsToTranslate = <String>[];
    for (final meaning in entry.meanings.take(2)) {
      for (final def in meaning.definitions.take(2)) {
        textsToTranslate.add(def.english);
      }
      if (meaning.example != null && meaning.example!.isNotEmpty) {
        textsToTranslate.add(meaning.example!);
      }
    }
    if (textsToTranslate.isEmpty) return entry;

    final translated = await _translateLinesToUzbek(textsToTranslate);
    var cursor = 0;
    final updatedMeanings = <_DictionaryMeaning>[];
    for (var mIdx = 0; mIdx < entry.meanings.length; mIdx++) {
      final meaning = entry.meanings[mIdx];
      if (mIdx >= 2) {
        updatedMeanings.add(meaning);
        continue;
      }
      final updatedDefs = <_DictionaryDefinition>[];
      for (var dIdx = 0; dIdx < meaning.definitions.length; dIdx++) {
        final def = meaning.definitions[dIdx];
        String? uz;
        if (dIdx < 2 && cursor < translated.length) {
          uz = translated[cursor++];
        }
        updatedDefs.add(_DictionaryDefinition(english: def.english, uzbek: uz));
      }
      String? exampleUz;
      if (meaning.example != null &&
          meaning.example!.isNotEmpty &&
          cursor < translated.length) {
        exampleUz = translated[cursor++];
      }
      updatedMeanings.add(
        _DictionaryMeaning(
          partOfSpeech: meaning.partOfSpeech,
          definitions: updatedDefs,
          example: meaning.example,
          exampleUzbek: exampleUz,
        ),
      );
    }

    return _DictionaryEntry(
      word: entry.word,
      phonetic: entry.phonetic,
      uzbekWord: entry.uzbekWord,
      uzbekAlternatives: entry.uzbekAlternatives,
      meanings: updatedMeanings,
    );
  }

  _DictionaryEntry _parseEntry(
    Map<String, dynamic> map, {
    String? uzbekWord,
    List<String> uzbekAlternatives = const [],
  }) {
    final word = map['word'] as String? ?? _controller.text.trim();
    var phonetic = map['phonetic'] as String? ?? '';
    if (phonetic.isEmpty && map['phonetics'] is List) {
      for (final p in (map['phonetics'] as List).whereType<Map>()) {
        final text = p['text'] as String?;
        if (text != null && text.isNotEmpty) {
          phonetic = text;
          break;
        }
      }
    }

    final meanings = <_DictionaryMeaning>[];
    if (map['meanings'] is List) {
      for (final m in (map['meanings'] as List).whereType<Map>()) {
        final pos = m['partOfSpeech'] as String? ?? '';
        final defs = <_DictionaryDefinition>[];
        String? example;
        if (m['definitions'] is List) {
          for (final d in (m['definitions'] as List).whereType<Map>()) {
            final defText = d['definition'] as String?;
            if (defText != null && defText.isNotEmpty && defs.length < 3) {
              defs.add(_DictionaryDefinition(english: defText));
            }
            example ??= d['example'] as String?;
          }
        }
        if (defs.isNotEmpty) {
          meanings.add(
            _DictionaryMeaning(
              partOfSpeech: pos,
              definitions: defs,
              example: example,
            ),
          );
        }
      }
    }

    return _DictionaryEntry(
      word: word,
      phonetic: phonetic,
      uzbekWord: uzbekWord,
      uzbekAlternatives: uzbekAlternatives,
      meanings: meanings,
    );
  }

  String _cambridgeWordUrl() {
    final word = _controller.text.trim().toLowerCase();
    if (word.isEmpty) return widget.cambridgeBaseUrl;
    return 'https://dictionary.cambridge.org/dictionary/english/${Uri.encodeComponent(word)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.translate_rounded, color: scheme.primary),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Inglizcha tezkor lug\'at',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => openExternalUrl(_cambridgeWordUrl()),
                          icon: const Icon(Icons.open_in_new_rounded, size: 16),
                          label: const Text('Cambridge sayti'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('dictionary_search_input'),
                            controller: _controller,
                            onSubmitted: (_) => _lookupWord(),
                            decoration: InputDecoration(
                              hintText: 'Inglizcha so\'z yozing (masalan: focus)',
                              prefixIcon: const Icon(Icons.search_rounded),
                              isDense: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          key: const Key('dictionary_search_btn'),
                          onPressed: _isLoading ? null : () => _lookupWord(),
                          child: _isLoading
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Qidirish'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: _starterEntries.keys.map((word) {
                        return ActionChip(
                          label: Text(word),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _lookupWord(word),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (_error != null)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _error!,
                        style: TextStyle(
                          color: scheme.onErrorContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () => openExternalUrl(_cambridgeWordUrl()),
                        icon: const Icon(Icons.open_in_new_rounded, size: 16),
                        label: const Text('Cambridge Dictionary da ochish'),
                      ),
                    ],
                  ),
                )
              else
                Container(
                  key: const Key('dictionary_result_card'),
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            _currentEntry.word,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (_currentEntry.phonetic.isNotEmpty) ...[
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.primaryContainer,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                _currentEntry.phonetic,
                                style: TextStyle(
                                  color: scheme.onPrimaryContainer,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (_currentEntry.uzbekWord != null &&
                          _currentEntry.uzbekWord!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.tertiaryContainer.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'O\'zbekcha: ${_currentEntry.uzbekWord}',
                                style: TextStyle(
                                  color: scheme.onTertiaryContainer,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (_currentEntry.uzbekAlternatives.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    'Ma\'nodoshlar: ${_currentEntry.uzbekAlternatives.join(', ')}',
                                    style: TextStyle(
                                      color: scheme.onTertiaryContainer
                                          .withValues(alpha: 0.85),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      ..._currentEntry.meanings.map(
                        (meaning) => Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                meaning.partOfSpeech,
                                style: TextStyle(
                                  color: scheme.primary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 6),
                              ...meaning.definitions.asMap().entries.map(
                                (entry) => Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${entry.key + 1}. ${entry.value.english}',
                                        style: const TextStyle(
                                          fontSize: 14.5,
                                          height: 1.4,
                                        ),
                                      ),
                                      if (entry.value.uzbek != null &&
                                          entry.value.uzbek!.isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            left: 14,
                                            top: 2,
                                          ),
                                          child: Text(
                                            entry.value.uzbek!,
                                            style: TextStyle(
                                              color: scheme.primary,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              height: 1.35,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              if (meaning.example != null &&
                                  meaning.example!.isNotEmpty)
                                Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(top: 4),
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: scheme.surfaceContainerHigh
                                        .withValues(alpha: 0.6),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Misol: "${meaning.example}"',
                                        style: TextStyle(
                                          fontStyle: FontStyle.italic,
                                          color: scheme.onSurfaceVariant,
                                          fontSize: 13,
                                        ),
                                      ),
                                      if (meaning.exampleUzbek != null &&
                                          meaning.exampleUzbek!.isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 3),
                                          child: Text(
                                            'Tarjimasi: "${meaning.exampleUzbek}"',
                                            style: TextStyle(
                                              color: scheme.primary,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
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
