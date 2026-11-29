import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../../../shared/widgets/ts_button.dart';
import '../../../../shared/widgets/ts_snackbar.dart';
import '../../../library/presentation/widgets/ts_cached_image.dart';
import '../../data/creation_api.dart';
import '../../data/creation_models.dart';
import '../generation_controller.dart';
import '../resource_controller.dart';
import '../widgets/creation_form_widgets.dart';
import '../widgets/creation_resource_manager.dart';
import '../widgets/creation_screen_widgets.dart';

class ImageCreationScreen extends StatefulWidget {
  const ImageCreationScreen({
    super.key,
    required this.api,
    this.onLibrarySaved,
  });

  final CreationApi api;
  final VoidCallback? onLibrarySaved;

  @override
  State<ImageCreationScreen> createState() => _ImageCreationScreenState();
}

class _ImageCreationScreenState extends State<ImageCreationScreen> {
  final _form = GlobalKey<FormState>();
  final _action = TextEditingController();
  final _emotion = TextEditingController();
  final _moment = TextEditingController();
  final _prompt = TextEditingController();
  final _extra = TextEditingController();
  final _seed = TextEditingController();
  final _result = GlobalKey();
  late final _resources = ResourceController(widget.api);
  late final _generation = GenerationController(widget.api);
  late final _changes = Listenable.merge([_resources, _generation]);
  late final _promptChanges = Listenable.merge([
    _action,
    _emotion,
    _moment,
    _prompt,
    _extra,
  ]);

  bool _guided = true;
  Set<String> _characters = {};
  List<String> _objects = [];
  String? _scenarioId;
  String? _styleId;

  Map<String, dynamic> _payload() {
    final resources = _resources.resources;
    return imageGenerationPayload(
      guided: _guided,
      action: _action.text,
      emotion: _emotion.text,
      scenario: resources.find(CreationResourceKind.scenario, _scenarioId),
      moment: _moment.text,
      extra: _extra.text,
      freePrompt: _prompt.text,
      style: resources.find(CreationResourceKind.style, _styleId),
      characters: resources.namesFor(_characters),
      objects: _objects,
      seed: int.tryParse(_seed.text.trim()),
    );
  }

  String _promptPreview(Map<String, dynamic> payload) {
    return [
      if (_guided) ...[
        (payload['Characters'] as List<String>).join(', '),
        payload['Action'] as String,
        payload['Emotion'] as String,
        payload['Scene'] as String,
        payload['Moment'] as String,
        (payload['Objects'] as List<String>).join(', '),
        payload['Style'] as String,
      ],
      payload['FreePrompt'] as String,
      payload['Extra'] as String,
    ].where((part) => part.isNotEmpty).join(' · ');
  }

  Future<void> _generate() async {
    if (_generation.busy || _generation.canResume || _generation.saving) return;
    if (!(_form.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;
    final payload = _payload();
    final preview = _promptPreview(payload);
    if (preview.isEmpty) {
      TsSnackBar.showWarning(
        context,
        'Describe la escena o selecciona un elemento para generar la imagen.',
      );
      return;
    }
    final action = payload['Action'] as String;
    final prompt = payload['FreePrompt'] as String;
    final pending = _generation.start(
      kind: GenerationKind.image,
      payload: payload,
      name: action.isNotEmpty
          ? action
          : prompt.isNotEmpty
          ? prompt
          : 'Imagen generada',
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

  @override
  void dispose() {
    _resources.dispose();
    _generation.dispose();
    for (final controller in [
      _action,
      _emotion,
      _moment,
      _prompt,
      _extra,
      _seed,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _changes,
      builder: (context, child) {
        final resources = _resources.resources;
        return Form(
          key: _form,
          child: CreationScreen(
            title: 'Imágenes',
            actions: [
              IconButton(
                tooltip: 'Administrar personajes y escenarios',
                onPressed: () =>
                    showCreationResourceManager(context, widget.api),
                icon: const Icon(Icons.tune),
              ),
            ],
            children: [
              CreationSection(
                title: 'Crear imagen',
                children: [
                  CreationChoiceGroup<bool>(
                    label: 'Tipo de prompt',
                    selected: _guided,
                    choices: const [
                      CreationChoice(value: true, label: 'Prompt guiado'),
                      CreationChoice(value: false, label: 'Prompt libre'),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _guided = value);
                    },
                  ),
                  if (_resources.loading) const LinearProgressIndicator(),
                  if (_resources.error case final message?)
                    CreationProblem(message, onRetry: _resources.reload),
                  if (_guided) ...[
                    CreationCharacterPicker(
                      characters: resources.characters,
                      selected: _characters,
                      onChanged: (ids) => setState(() => _characters = ids),
                    ),
                    CreationMentionField(
                      key: const Key('image_action'),
                      controller: _action,
                      label: 'Acción principal',
                      characterNames: resources.characterNames,
                      maxLength: 200,
                      hintText: 'Describe qué sucede en la escena',
                    ),
                    CreationField(
                      controller: _emotion,
                      label: 'Emoción',
                      maxLength: 200,
                      hint: 'Alegres y curiosos',
                    ),
                    CreationTagsField(
                      label: 'Objetos visibles',
                      values: _objects,
                      onChanged: (values) => setState(() => _objects = values),
                    ),
                    CreationResourceField(
                      label: 'Escenario',
                      resources: resources.scenarios,
                      value: _scenarioId,
                      onChanged: (value) => setState(() => _scenarioId = value),
                    ),
                    CreationField(
                      controller: _moment,
                      label: 'Momento',
                      maxLength: 500,
                      hint: 'Al atardecer',
                    ),
                    CreationResourceField(
                      label: 'Estilo visual',
                      resources: resources.styles,
                      value: _styleId,
                      onChanged: (value) => setState(() => _styleId = value),
                    ),
                  ],
                  CreationMentionField(
                    key: const Key('image_free_prompt'),
                    controller: _prompt,
                    label: _guided ? 'Prompt libre (opcional)' : 'Prompt',
                    characterNames: resources.characterNames,
                    maxLines: _guided ? 2 : 5,
                    maxLength: 4000,
                    hintText: 'Escribe @ para mencionar un personaje',
                  ),
                  CreationMentionField(
                    controller: _extra,
                    label: 'Indicaciones adicionales',
                    characterNames: resources.characterNames,
                    maxLength: 2000,
                  ),
                  CreationField(
                    controller: _seed,
                    label: 'Semilla (opcional)',
                    numeric: true,
                    validator: validateCreationSeed,
                  ),
                ],
              ),
              ListenableBuilder(
                listenable: _promptChanges,
                builder: (context, child) {
                  final prompt = _promptPreview(_payload());
                  if (prompt.isEmpty) return const SizedBox.shrink();
                  return CreationSection(
                    title: 'Vista previa del prompt',
                    children: [
                      SelectableText(prompt),
                      TextButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: prompt));
                          if (context.mounted) {
                            TsSnackBar.showSuccess(context, 'Prompt copiado.');
                          }
                        },
                        icon: const Icon(Icons.copy_outlined),
                        label: const Text('Copiar prompt'),
                      ),
                    ],
                  );
                },
              ),
              TsButton(
                key: const Key('image_generate'),
                label: 'Generar imagen',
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
                      readyLabel: 'Imagen lista',
                    ),
                    if (_generation.assetId case final id?) ...[
                      TsCachedImage(
                        key: ValueKey(id),
                        imageUrl: creationAssetPath(id),
                        height: 328,
                        width: double.infinity,
                        fit: BoxFit.contain,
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
              const SizedBox(height: AppSpacing.sm),
            ],
          ),
        );
      },
    );
  }
}
