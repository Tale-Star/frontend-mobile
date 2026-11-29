import 'package:flutter/material.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../../../shared/widgets/ts_button.dart';
import '../../data/creation_api.dart';
import '../../data/creation_models.dart';
import '../generation_controller.dart';
import '../widgets/creation_audio_preview.dart';
import '../widgets/creation_form_widgets.dart';
import '../widgets/creation_screen_widgets.dart';

class MusicCreationScreen extends StatefulWidget {
  const MusicCreationScreen({
    super.key,
    required this.api,
    this.onLibrarySaved,
  });

  final CreationApi api;
  final VoidCallback? onLibrarySaved;

  @override
  State<MusicCreationScreen> createState() => _MusicCreationScreenState();
}

class _MusicCreationScreenState extends State<MusicCreationScreen> {
  static const _tagLabels = {
    'Genre': 'Género',
    'Mood': 'Estado de ánimo',
    'Instruments': 'Instrumentos',
    'Production': 'Producción',
  };
  static const _sectionTypes = [
    'Intro',
    'Verse',
    'Pre-Chorus',
    'Chorus',
    'Bridge',
    'Outro',
  ];

  final _form = GlobalKey<FormState>();
  final _result = GlobalKey();
  final _caption = TextEditingController();
  final _duration = TextEditingController(text: '120');
  final _bpm = TextEditingController(text: '120');
  final _voice = TextEditingController();
  final _seed = TextEditingController();
  final _tags = <String, List<String>>{};
  final _sections = <_MusicSection>[];
  late final _generation = GenerationController(widget.api);

  String _language = 'Español';
  String _output = 'song';

  String get _previewCaption {
    final parts = [
      if (_caption.text.trim().isNotEmpty) _caption.text.trim(),
      for (final key in _tagLabels.keys)
        if (_tags[key] case final tags? when tags.isNotEmpty)
          '$key: ${tags.join(', ')}',
      if (_voice.text.trim().isNotEmpty)
        'Vocal direction: ${_voice.text.trim()}',
    ];
    return parts.isEmpty
        ? 'Tale Star original music'
        : creationLimit(parts.join('; '), 512);
  }

  String get _previewLyrics {
    if (_output == 'instrumental') return '[Instrumental]';
    final blocks = <String>[];
    for (final section in _sections) {
      final lyrics = section.text.text.trim();
      if (lyrics.isEmpty) continue;
      final type = section.type.text.trim();
      final modifier = section.modifier.text.trim();
      final label = type.isEmpty ? 'Verse' : type;
      blocks.add(
        '[${modifier.isEmpty ? label : '$label: $modifier'}]\n$lyrics',
      );
    }
    return creationLimit(blocks.join('\n\n'), 4096);
  }

  String? _validateInt(String? text, int lower, int upper) {
    final value = int.tryParse(text?.trim() ?? '');
    return value == null || value < lower || value > upper
        ? 'Usa un número entero entre $lower y $upper.'
        : null;
  }

  Future<void> _generate() async {
    if (_generation.busy || _generation.canResume || _generation.saving) return;
    if (!(_form.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;
    final preview = _previewCaption;
    final caption = _caption.text.trim();
    final pending = _generation.start(
      kind: GenerationKind.music,
      payload: {
        'Caption': caption,
        'Duration': int.parse(_duration.text.trim()),
        'Bpm': int.parse(_bpm.text.trim()),
        'Voice': _voice.text.trim(),
        'Language': _language,
        'Output': _output,
        for (final key in _tagLabels.keys) key: _tags[key] ?? const <String>[],
        'Sections': _output == 'song'
            ? _sections.map((section) => section.toJson()).toList()
            : const <Map<String, String>>[],
        'Seed': int.tryParse(_seed.text.trim()),
      },
      name: caption.isEmpty ? preview : caption,
      description: preview,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final result = _result.currentContext;
      if (mounted && result != null) {
        Scrollable.ensureVisible(
          result,
          duration: const Duration(milliseconds: 300),
          alignment: 0.15,
        );
      }
    });
    await pending;
  }

  void _addSection([String type = '']) {
    if (_sections.length < 50) {
      setState(() => _sections.add(_MusicSection(type)));
    }
  }

  void _moveSection(int from, int to) {
    if (to >= 0 && to < _sections.length) {
      setState(() => _sections.insert(to, _sections.removeAt(from)));
    }
  }

  void _removeSection(int index) {
    final section = _sections[index];
    setState(() => _sections.removeAt(index));
    WidgetsBinding.instance.addPostFrameCallback((_) => section.dispose());
  }

  @override
  void dispose() {
    _generation.dispose();
    for (final controller in [_caption, _duration, _bpm, _voice, _seed]) {
      controller.dispose();
    }
    for (final section in _sections) {
      section.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _generation,
      builder: (context, child) => Form(
        key: _form,
        child: CreationScreen(
          title: 'Música',
          children: [
            CreationSection(
              title: 'Crear música',
              children: [
                CreationField(
                  key: const Key('music_caption'),
                  controller: _caption,
                  label: 'Descripción musical',
                  hint: 'Describe cómo quieres que suene',
                  maxLength: 4000,
                  maxLines: 3,
                ),
                CreationChoiceGroup<String>(
                  label: 'Tipo de salida',
                  selected: _output,
                  choices: const [
                    CreationChoice(value: 'song', label: 'Canción'),
                    CreationChoice(
                      value: 'instrumental',
                      label: 'Instrumental',
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _output = value);
                  },
                ),
                CreationChoiceGroup<String>(
                  label: 'Idioma',
                  selected: _language,
                  choices: const [
                    CreationChoice(value: 'Español', label: 'Español'),
                    CreationChoice(value: 'English', label: 'English'),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _language = value);
                  },
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: CreationField(
                        controller: _duration,
                        label: 'Duración (s)',
                        numeric: true,
                        validator: (value) => _validateInt(value, 30, 210),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: CreationField(
                        controller: _bpm,
                        label: 'BPM',
                        numeric: true,
                        validator: (value) => _validateInt(value, 30, 300),
                      ),
                    ),
                  ],
                ),
                CreationField(controller: _voice, label: 'Voz', maxLength: 100),
                for (final entry in _tagLabels.entries)
                  CreationTagsField(
                    key: ValueKey(entry.key),
                    label: entry.value,
                    values: _tags[entry.key] ?? const [],
                    onChanged: (values) =>
                        setState(() => _tags[entry.key] = values),
                  ),
                CreationField(
                  controller: _seed,
                  label: 'Semilla (opcional)',
                  numeric: true,
                  validator: validateCreationSeed,
                ),
              ],
            ),
            if (_output == 'song')
              CreationSection(
                title: 'Letra y secciones',
                children: [
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final type in _sectionTypes)
                        ActionChip(
                          label: Text(type),
                          avatar: const Icon(Icons.add, size: 16),
                          onPressed: _sections.length < 50
                              ? () => _addSection(type)
                              : null,
                        ),
                    ],
                  ),
                  for (var index = 0; index < _sections.length; index++)
                    _MusicSectionEditor(
                      key: ObjectKey(_sections[index]),
                      section: _sections[index],
                      position: index + 1,
                      onUp: index > 0
                          ? () => _moveSection(index, index - 1)
                          : null,
                      onDown: index < _sections.length - 1
                          ? () => _moveSection(index, index + 1)
                          : null,
                      onRemove: () => _removeSection(index),
                    ),
                  TextButton.icon(
                    onPressed: _sections.length < 50 ? _addSection : null,
                    icon: const Icon(Icons.add),
                    label: const Text('Agregar sección'),
                  ),
                ],
              ),
            ListenableBuilder(
              listenable: Listenable.merge([
                _caption,
                _voice,
                for (final section in _sections) ...[
                  section.type,
                  section.modifier,
                  section.text,
                ],
              ]),
              builder: (context, child) {
                final lyrics = _previewLyrics;
                return CreationSection(
                  title: 'Vista previa musical',
                  children: [
                    SelectableText(_previewCaption),
                    if (lyrics.isNotEmpty)
                      ExpansionTile(
                        title: const Text('Letra preparada'),
                        expandedCrossAxisAlignment: CrossAxisAlignment.start,
                        expandedAlignment: Alignment.centerLeft,
                        children: [SelectableText(lyrics)],
                      ),
                  ],
                );
              },
            ),
            TsButton(
              key: const Key('music_generate'),
              label: 'Generar música',
              icon: Icons.auto_awesome_outlined,
              onPressed:
                  _generation.busy ||
                      _generation.canResume ||
                      _generation.saving
                  ? null
                  : _generate,
            ),
            if (_generation.busy ||
                _generation.job != null ||
                _generation.error != null)
              CreationSection(
                key: _result,
                title: 'Resultado',
                children: [
                  GenerationFeedback(
                    controller: _generation,
                    readyLabel: 'Música lista',
                  ),
                  if (_generation.assetId case final id?) ...[
                    CreationAudioPreview(
                      key: ValueKey(id),
                      path: creationAssetPath(id),
                    ),
                    if (_generation.job?.result['duration']
                        case final num seconds)
                      Text('${seconds.round()} segundos'),
                    if (_generation.job?.result['bpm'] case final num bpm)
                      Text('${bpm.round()} BPM'),
                    if (_generation.job?.result['language']
                        case final String language when language.isNotEmpty)
                      Text(
                        'Idioma ${switch (language) {
                          'es' => 'Español',
                          'en' => 'English',
                          _ => language,
                        }}',
                      ),
                    if (_generation.job?.result['extension']
                        case final String extension when extension.isNotEmpty)
                      Text(
                        'Formato ${extension.replaceFirst('.', '').toUpperCase()}',
                      ),
                    if (_generation.job?.seed case final seed?)
                      Text('Semilla $seed'),
                    SaveGenerationButton(
                      controller: _generation,
                      onSaved: widget.onLibrarySaved,
                    ),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _MusicSection {
  _MusicSection(String name) : type = TextEditingController(text: name);

  final TextEditingController type;
  final modifier = TextEditingController();
  final text = TextEditingController();

  Map<String, String> toJson() => {
    'Type': type.text.trim(),
    'Modifier': modifier.text.trim(),
    'Text': text.text.trim(),
  };

  void dispose() {
    type.dispose();
    modifier.dispose();
    text.dispose();
  }
}

class _MusicSectionEditor extends StatelessWidget {
  const _MusicSectionEditor({
    super.key,
    required this.section,
    required this.position,
    required this.onUp,
    required this.onDown,
    required this.onRemove,
  });

  final _MusicSection section;
  final int position;
  final VoidCallback? onUp;
  final VoidCallback? onDown;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: CreationSection(
          title: 'Sección $position',
          children: [
            CreationField(
              controller: section.type,
              label: 'Tipo',
              maxLength: 100,
            ),
            CreationField(
              controller: section.modifier,
              label: 'Modificador',
              maxLength: 300,
            ),
            CreationField(
              controller: section.text,
              label: 'Letra',
              maxLength: 2000,
              maxLines: 3,
            ),
            Row(
              children: [
                IconButton(
                  onPressed: onUp,
                  tooltip: 'Subir sección',
                  icon: const Icon(Icons.arrow_upward),
                ),
                IconButton(
                  onPressed: onDown,
                  tooltip: 'Bajar sección',
                  icon: const Icon(Icons.arrow_downward),
                ),
                const Spacer(),
                IconButton(
                  onPressed: onRemove,
                  tooltip: 'Eliminar sección',
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
