import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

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

class StoryCreationScreen extends StatefulWidget {
  const StoryCreationScreen({
    super.key,
    required this.api,
    this.onLibrarySaved,
  });

  final CreationApi api;
  final VoidCallback? onLibrarySaved;

  @override
  State<StoryCreationScreen> createState() => _StoryCreationScreenState();
}

class _StoryCreationScreenState extends State<StoryCreationScreen> {
  final _form = GlobalKey<FormState>();
  final _requests = CancelToken();
  final _number = TextEditingController(text: '1');
  final _action = TextEditingController();
  final _text = TextEditingController();
  final _emotion = TextEditingController();
  final _moment = TextEditingController();
  final _extra = TextEditingController();
  final _seed = TextEditingController();
  late final _resources = ResourceController(widget.api);
  late final _generation = GenerationController(widget.api);
  late final _changes = Listenable.merge([_resources, _generation]);

  List<CreationStory> _stories = [];
  List<CreationPage> _pages = [];
  CreationStory? _story;
  CreationPage? _page;
  CreationPage? _imageTarget;
  String? _imageTargetTitle;
  String? _scenarioId;
  String? _styleId;
  Set<String> _characters = {};
  List<String> _objects = [];
  final _savedItems = <String>{};
  bool _loadingStories = true;
  bool _loadingPages = false;
  bool _pagesFailed = false;
  bool _writing = false;
  bool _savingLibrary = false;
  bool _pageDirty = false;
  bool _applying = false;
  String? _storyError;
  String? _pageError;

  @override
  void initState() {
    super.initState();
    _loadStories();
  }

  Future<void> _loadStories() async {
    setState(() {
      _loadingStories = true;
      _storyError = null;
    });
    try {
      final stories = await widget.api.listStories(cancelToken: _requests);
      if (!mounted) return;
      setState(() => _stories = stories);
      if (_story == null && stories.isNotEmpty) await _loadPages(stories.first);
    } catch (error) {
      if (mounted) {
        setState(() => _storyError = CreationException.messageFor(error));
      }
    } finally {
      if (mounted) setState(() => _loadingStories = false);
    }
  }

  Future<void> _loadPages(CreationStory story) async {
    setState(() {
      _story = story;
      _loadingPages = true;
      _pagesFailed = false;
      _pages = [];
      _applyPage(null);
    });
    try {
      final pages = await widget.api.listPages(
        story.id,
        cancelToken: _requests,
      );
      if (!mounted || _story?.id != story.id) return;
      setState(() {
        _pages = pages..sort((a, b) => a.number.compareTo(b.number));
        _applyPage(_pages.firstOrNull);
      });
    } catch (error) {
      if (mounted && _story?.id == story.id) {
        setState(() {
          _pagesFailed = true;
          _pageError = CreationException.messageFor(error);
        });
      }
    } finally {
      if (mounted && _story?.id == story.id) {
        setState(() => _loadingPages = false);
      }
    }
  }

  Future<bool> _confirm(String title, String action, {String? message}) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
            content: message == null ? null : Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(action),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<bool> _mayDiscard() async =>
      !_pageDirty ||
      await _confirm('¿Descartar cambios de la página?', 'Descartar');

  Future<void> _selectStory(String? id) async {
    if (id == null || _story?.id == id || _writing || _loadingPages) return;
    if (!await _mayDiscard() || !mounted) {
      // Restore the dropdown selection when the user keeps the current draft.
      if (mounted) setState(() {});
      return;
    }
    await _loadPages(_stories.firstWhere((story) => story.id == id));
  }

  Future<void> _editStory([CreationStory? story]) async {
    if (_writing || _loadingPages) return;
    if (story == null && !await _mayDiscard()) return;
    if (!mounted) return;
    final updated = await showDialog<CreationStory>(
      context: context,
      builder: (context) => _StoryDialog(
        api: widget.api,
        resources: _resources.resources,
        story: story,
      ),
    );
    if (!mounted || updated == null) return;
    setState(() {
      _storyError = null;
      if (story == null) {
        _stories = [updated, ..._stories];
      } else {
        _stories = _stories
            .map((row) => row.id == updated.id ? updated : row)
            .toList();
        _story = updated;
      }
    });
    if (story == null) await _loadPages(updated);
  }

  Future<void> _deleteStory() async {
    final story = _story;
    if (story == null ||
        _writing ||
        _loadingPages ||
        (_imageActive && _imageTarget?.storyId == story.id)) {
      return;
    }
    if (!await _confirm(
          '¿Eliminar «${story.title}»?',
          'Eliminar',
          message: 'También se eliminarán sus páginas.',
        ) ||
        !mounted) {
      return;
    }
    setState(() {
      _writing = true;
      _storyError = null;
    });
    try {
      await widget.api.deleteStory(story.id, cancelToken: _requests);
      if (!mounted) return;
      setState(() {
        _stories.removeWhere((row) => row.id == story.id);
        _story = null;
        _pages = [];
        _applyPage(null);
      });
      if (_stories.isNotEmpty) await _loadPages(_stories.first);
    } catch (error) {
      if (mounted) {
        setState(() => _storyError = CreationException.messageFor(error));
      }
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  void _applyPage(CreationPage? page) {
    _applying = true;
    _page = page;
    final next = _pages.isEmpty ? 1 : _pages.last.number + 1;
    _number.text = (page?.number ?? next.clamp(1, 1000)).toString();
    _action.text = page?.action ?? '';
    _text.text = page?.text ?? '';
    _emotion.text = page?.visualText('emotion') ?? '';
    _moment.text = page?.visualText('moment') ?? '';
    _extra.text = page?.visualText('extra') ?? '';
    _seed.text = page?.seed?.toString() ?? '';
    _scenarioId = page?.visual.containsKey('scenario_id') == true
        ? page!.visualText('scenario_id')
        : _story?.scenarioId;
    _styleId = page?.visual.containsKey('style_profile_id') == true
        ? page!.visualText('style_profile_id')
        : _story?.styleId;
    _objects = List<String>.of(page?.objects ?? []);
    _characters = Set<String>.of(page?.characterIds ?? {});
    _pageError = null;
    _pageDirty = false;
    _applying = false;
  }

  Future<void> _selectPage(CreationPage? page) async {
    if (_loadingPages || _writing || (_page?.id == page?.id && page != null)) {
      return;
    }
    if (!await _mayDiscard() || !mounted) return;
    setState(() => _applyPage(page));
  }

  void _markPageDirty() {
    if (!_applying && !_pageDirty) setState(() => _pageDirty = true);
  }

  void _upsertPage(CreationPage saved) {
    final index = _pages.indexWhere((row) => row.id == saved.id);
    if (index == -1) {
      _pages.add(saved);
    } else {
      _pages[index] = saved;
    }
    _pages.sort((a, b) => a.number.compareTo(b.number));
  }

  bool get _imageTargetsPage =>
      _imageTarget != null &&
      _imageTarget?.storyId == _story?.id &&
      _imageTarget?.id == _page?.id;

  bool get _imageActive => _generation.busy || _generation.canResume;

  Future<CreationPage?> _savePage({bool quiet = false}) async {
    final story = _story;
    if (story == null ||
        _writing ||
        _loadingPages ||
        (_imageActive && _imageTargetsPage)) {
      return null;
    }
    if (!(_form.currentState?.validate() ?? false)) return null;
    if (_characters.length > 50 || _objects.length > 50) {
      setState(
        () => _pageError = 'Usa hasta 50 personajes y 50 objetos por página.',
      );
      return null;
    }
    if (!_pageDirty && _page != null && quiet) return _page;
    setState(() {
      _writing = true;
      _pageError = null;
    });
    final payload = <String, dynamic>{
      'page_number': int.parse(_number.text.trim()),
      'action': _action.text,
      'text': _text.text,
      'visual_config': {
        ...?_page?.visual,
        'emotion': _emotion.text,
        'objects': _objects,
        'scenario_id': _scenarioId ?? '',
        'moment': _moment.text,
        'style_profile_id': _styleId ?? '',
        'extra': _extra.text,
      },
      'character_ids': _characters.toList(),
      'seed': int.tryParse(_seed.text.trim()),
    };
    try {
      final saved = await widget.api.savePage(
        story.id,
        payload,
        id: _page?.id,
        cancelToken: _requests,
      );
      if (!mounted) return null;
      setState(() {
        _upsertPage(saved);
        _applyPage(saved);
      });
      if (!quiet) TsSnackBar.showSuccess(context, 'Página guardada.');
      return saved;
    } catch (error) {
      if (mounted) {
        final message = error is CreationException && error.status == 409
            ? 'Ya existe una página con ese número.'
            : CreationException.messageFor(error);
        setState(() => _pageError = message);
        TsSnackBar.showError(context, message);
      }
      return null;
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  Future<void> _deletePage() async {
    final page = _page;
    if (page == null || _writing || (_imageActive && _imageTargetsPage)) {
      return;
    }
    if (!await _confirm('¿Eliminar la página ${page.number}?', 'Eliminar') ||
        !mounted) {
      return;
    }
    setState(() {
      _writing = true;
      _pageError = null;
    });
    try {
      await widget.api.deletePage(
        page.storyId,
        page.id,
        cancelToken: _requests,
      );
      if (!mounted) return;
      setState(() {
        final priorIndex = _pages.indexWhere((row) => row.id == page.id);
        _pages.removeWhere((row) => row.id == page.id);
        _applyPage(
          _pages.isEmpty
              ? null
              : _pages[priorIndex.clamp(0, _pages.length - 1)],
        );
      });
    } catch (error) {
      if (mounted) {
        setState(() => _pageError = CreationException.messageFor(error));
      }
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  Future<void> _generatePage() async {
    if (_generation.busy || _generation.canResume || _writing) return;
    FocusScope.of(context).unfocus();
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;
    final page = await _savePage(quiet: true);
    if (!mounted || page == null) return;
    final storyTitle = _story?.title ?? 'Cuento';
    final resources = _resources.resources;
    final payload = imageGenerationPayload(
      action: page.action,
      emotion: page.visualText('emotion'),
      scenario: resources.find(CreationResourceKind.scenario, _scenarioId),
      moment: page.visualText('moment'),
      extra: page.visualText('extra'),
      freePrompt: page.text,
      style: resources.find(CreationResourceKind.style, _styleId),
      characters: resources.namesFor(page.characterIds),
      objects: page.objects,
      seed: page.seed,
    );
    setState(() {
      _imageTarget = page;
      _imageTargetTitle = storyTitle;
    });
    await _generation.start(
      kind: GenerationKind.image,
      payload: payload,
      name: '$storyTitle · página ${page.number}',
      description: [
        page.action,
        page.text,
      ].where((value) => value.isNotEmpty).join(' · '),
      onComplete: (assetId, token) async {
        final latest = await widget.api.getPage(
          page.storyId,
          page.id,
          cancelToken: token,
        );
        if (token.isCancelled) return;
        final updated = await widget.api.savePage(
          page.storyId,
          {
            'visual_config': {...latest.visual, 'asset_id': assetId},
          },
          id: page.id,
          cancelToken: token,
        );
        if (!mounted || _story?.id != updated.storyId) return;
        setState(() {
          _upsertPage(updated);
          if (_page?.id == updated.id) _page = updated;
        });
      },
    );
  }

  Future<void> _saveLibrary({
    required String type,
    required String id,
    required String name,
    required String description,
  }) async {
    if (_savingLibrary || _savedItems.contains(id)) return;
    setState(() => _savingLibrary = true);
    try {
      try {
        await widget.api.saveToLibrary(
          type: type,
          resourceId: id,
          name: name,
          description: description,
          cancelToken: _requests,
        );
      } on CreationException catch (error) {
        if (error.status != 409) rethrow;
      }
      if (!mounted) return;
      setState(() => _savedItems.add(id));
      widget.onLibrarySaved?.call();
      TsSnackBar.showSuccess(context, 'Guardado en Biblioteca.');
    } catch (error) {
      if (mounted) {
        TsSnackBar.showError(context, CreationException.messageFor(error));
      }
    } finally {
      if (mounted) setState(() => _savingLibrary = false);
    }
  }

  @override
  void dispose() {
    _requests.cancel();
    _resources.dispose();
    _generation.dispose();
    for (final controller in [
      _number,
      _action,
      _text,
      _emotion,
      _moment,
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
        final story = _story;
        final resources = _resources.resources;
        final page = _page;
        final assetId =
            (_imageTargetsPage ? _generation.assetId : null) ?? page?.assetId;
        final editDisabled = _writing || _loadingPages;
        final generateDisabled =
            editDisabled || _generation.busy || _generation.canResume;
        final targetPending = _imageActive && _imageTargetsPage;
        return CreationScreen(
          title: 'Cuentos',
          actions: [
            IconButton(
              tooltip: 'Administrar personajes y escenarios',
              onPressed: () => showCreationResourceManager(context, widget.api),
              icon: const Icon(Icons.tune),
            ),
          ],
          children: [
            CreationSection(
              title: 'Cuentos editables',
              children: [
                if (_loadingStories || _resources.loading)
                  const LinearProgressIndicator(),
                if (_storyError case final message?)
                  CreationProblem(message, onRetry: _loadStories),
                if (_resources.error case final message?)
                  CreationProblem(message, onRetry: _resources.reload),
                TsButton(
                  key: const Key('create_story'),
                  label: 'Nuevo cuento',
                  icon: Icons.add,
                  onPressed: editDisabled || _loadingStories
                      ? null
                      : _editStory,
                ),
                if (_stories.isNotEmpty)
                  DropdownButton<String>(
                    value: story?.id,
                    hint: const Text('Seleccionar cuento'),
                    isExpanded: true,
                    items: [
                      for (final item in _stories)
                        DropdownMenuItem(
                          value: item.id,
                          child: Text(
                            item.title,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: editDisabled ? null : _selectStory,
                  ),
                if (story != null) ...[
                  if (story.description.isNotEmpty) Text(story.description),
                  Wrap(
                    spacing: AppSpacing.sm,
                    children: [
                      TextButton.icon(
                        onPressed: editDisabled
                            ? null
                            : () => _editStory(story),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Editar cuento'),
                      ),
                      TextButton.icon(
                        onPressed:
                            editDisabled ||
                                (_imageActive &&
                                    _imageTarget?.storyId == story.id)
                            ? null
                            : _deleteStory,
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Eliminar cuento'),
                      ),
                    ],
                  ),
                  TsButton(
                    label: _savedItems.contains(story.id)
                        ? 'Cuento guardado en Biblioteca'
                        : 'Guardar cuento en Biblioteca',
                    variant: TsButtonVariant.outline,
                    icon: Icons.bookmark_add_outlined,
                    onPressed: _savingLibrary || _savedItems.contains(story.id)
                        ? null
                        : () => _saveLibrary(
                            type: 'story',
                            id: story.id,
                            name: story.title,
                            description: story.description,
                          ),
                  ),
                ],
              ],
            ),
            if (story != null) ...[
              CreationSection(
                title: 'Páginas',
                children: [
                  if (_loadingPages) const LinearProgressIndicator(),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final item in _pages)
                        ChoiceChip(
                          label: Text('Página ${item.number}'),
                          selected: item.id == page?.id,
                          onSelected: editDisabled
                              ? null
                              : (_) => _selectPage(item),
                        ),
                      ActionChip(
                        avatar: const Icon(Icons.add, size: 16),
                        label: const Text('Nueva página'),
                        onPressed: editDisabled || _pagesFailed
                            ? null
                            : () => _selectPage(null),
                      ),
                    ],
                  ),
                  if (_pageError case final message?)
                    CreationProblem(
                      message,
                      onRetry: _pagesFailed ? () => _loadPages(story) : null,
                    ),
                ],
              ),
              if (!_loadingPages && !_pagesFailed)
                Form(
                  key: _form,
                  onChanged: _markPageDirty,
                  child: AbsorbPointer(
                    absorbing: _writing,
                    child: CreationSection(
                      title: page == null
                          ? 'Nueva página'
                          : 'Editar página ${page.number}',
                      children: [
                        CreationField(
                          controller: _number,
                          label: 'Número de página',
                          numeric: true,
                          validator: (value) {
                            final parsed = int.tryParse(value?.trim() ?? '');
                            return parsed == null || parsed < 1 || parsed > 1000
                                ? 'Usa un número entre 1 y 1000.'
                                : null;
                          },
                        ),
                        CreationCharacterPicker(
                          characters: resources.characters,
                          selected: _characters,
                          onChanged: (ids) => setState(() {
                            _characters = ids;
                            _pageDirty = true;
                          }),
                        ),
                        CreationMentionField(
                          controller: _action,
                          label: 'Acción de la escena',
                          characterNames: resources.characterNames,
                          maxLength: 2000,
                          onChanged: (_) => _markPageDirty(),
                        ),
                        CreationMentionField(
                          controller: _text,
                          label: 'Texto de la página',
                          characterNames: resources.characterNames,
                          maxLength: 20000,
                          maxLines: 5,
                          onChanged: (_) => _markPageDirty(),
                        ),
                        CreationField(
                          controller: _emotion,
                          label: 'Emoción',
                          maxLength: 200,
                        ),
                        CreationTagsField(
                          key: ValueKey('page_objects_${story.id}_${page?.id}'),
                          label: 'Objetos visibles',
                          values: _objects,
                          onChanged: (values) => setState(() {
                            _objects = values;
                            _pageDirty = true;
                          }),
                        ),
                        CreationResourceField(
                          label: 'Escenario',
                          resources: resources.scenarios,
                          value: _scenarioId,
                          onChanged: (value) => setState(() {
                            _scenarioId = value;
                            _pageDirty = true;
                          }),
                        ),
                        CreationField(
                          controller: _moment,
                          label: 'Momento',
                          maxLength: 500,
                        ),
                        CreationResourceField(
                          label: 'Estilo visual',
                          resources: resources.styles,
                          value: _styleId,
                          onChanged: (value) => setState(() {
                            _styleId = value;
                            _pageDirty = true;
                          }),
                        ),
                        CreationMentionField(
                          controller: _extra,
                          label: 'Indicaciones adicionales',
                          characterNames: resources.characterNames,
                          maxLength: 2000,
                          onChanged: (_) => _markPageDirty(),
                        ),
                        CreationField(
                          controller: _seed,
                          label: 'Semilla (opcional)',
                          numeric: true,
                          validator: validateCreationSeed,
                        ),
                        TsButton(
                          label: 'Guardar página',
                          icon: Icons.save_outlined,
                          isLoading: _writing,
                          onPressed: editDisabled || targetPending
                              ? null
                              : () async {
                                  FocusScope.of(context).unfocus();
                                  await Future<void>.delayed(Duration.zero);
                                  if (mounted) await _savePage();
                                },
                        ),
                        TsButton(
                          label: 'Generar ilustración',
                          icon: Icons.auto_awesome_outlined,
                          variant: TsButtonVariant.outline,
                          onPressed: generateDisabled ? null : _generatePage,
                        ),
                        if (page != null)
                          TextButton.icon(
                            onPressed: editDisabled || targetPending
                                ? null
                                : _deletePage,
                            icon: const Icon(Icons.delete_outline),
                            label: const Text('Eliminar página'),
                          ),
                      ],
                    ),
                  ),
                ),
              if (_imageTarget != null &&
                  (_generation.busy ||
                      _generation.job != null ||
                      _generation.error != null))
                CreationSection(
                  title: 'Ilustración de la página ${_imageTarget!.number}',
                  subtitle: _imageTargetTitle,
                  children: [
                    GenerationFeedback(
                      controller: _generation,
                      readyLabel: 'Ilustración guardada en la página',
                    ),
                  ],
                ),
              if (assetId != null && page != null)
                CreationSection(
                  title: 'Ilustración de la página ${page.number}',
                  children: [
                    TsCachedImage(
                      key: ValueKey(assetId),
                      imageUrl: creationAssetPath(assetId),
                      height: 300,
                      width: double.infinity,
                      fit: BoxFit.contain,
                    ),
                    TsButton(
                      label: _savedItems.contains(assetId)
                          ? 'Ilustración guardada'
                          : 'Guardar ilustración en Biblioteca',
                      icon: Icons.bookmark_add_outlined,
                      variant: TsButtonVariant.outline,
                      onPressed: _savingLibrary || _savedItems.contains(assetId)
                          ? null
                          : () => _saveLibrary(
                              type: 'image',
                              id: assetId,
                              name: '${story.title} · página ${page.number}',
                              description: [
                                page.action,
                                page.text,
                              ].where((value) => value.isNotEmpty).join(' · '),
                            ),
                    ),
                  ],
                ),
            ],
          ],
        );
      },
    );
  }
}

class _StoryDialog extends StatefulWidget {
  const _StoryDialog({required this.api, required this.resources, this.story});

  final CreationApi api;
  final CreationResources resources;
  final CreationStory? story;

  @override
  State<_StoryDialog> createState() => _StoryDialogState();
}

class _StoryDialogState extends State<_StoryDialog> {
  final _form = GlobalKey<FormState>();
  final _token = CancelToken();
  late final _title = TextEditingController(text: widget.story?.title);
  late final _description = TextEditingController(
    text: widget.story?.description,
  );
  late final _seed = TextEditingController(
    text: widget.story?.seed?.toString(),
  );
  late String? _scenarioId = widget.story?.scenarioId;
  late String? _styleId = widget.story?.styleId;
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (_saving || !(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final story = await widget.api.saveStory(
        {
          'title': _title.text.trim(),
          'description': _description.text.trim(),
          'scenario_id': _scenarioId,
          'style_profile_id': _styleId,
          'seed': int.tryParse(_seed.text.trim()),
        },
        id: widget.story?.id,
        cancelToken: _token,
      );
      if (mounted) Navigator.pop(context, story);
    } catch (error) {
      if (mounted) setState(() => _error = CreationException.messageFor(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _token.cancel();
    _title.dispose();
    _description.dispose();
    _seed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(widget.story == null ? 'Nuevo cuento' : 'Editar cuento'),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CreationField(
              controller: _title,
              label: 'Título',
              maxLength: 200,
              validator: (value) =>
                  value!.trim().isEmpty ? 'Escribe un título.' : null,
            ),
            const SizedBox(height: AppSpacing.sm),
            CreationField(
              controller: _description,
              label: 'Descripción',
              maxLength: 10000,
              maxLines: 3,
            ),
            const SizedBox(height: AppSpacing.sm),
            CreationResourceField(
              label: 'Escenario',
              resources: widget.resources.scenarios,
              value: _scenarioId,
              onChanged: (id) => setState(() => _scenarioId = id),
            ),
            const SizedBox(height: AppSpacing.sm),
            CreationResourceField(
              label: 'Estilo visual',
              resources: widget.resources.styles,
              value: _styleId,
              onChanged: (id) => setState(() => _styleId = id),
            ),
            const SizedBox(height: AppSpacing.sm),
            CreationField(
              controller: _seed,
              label: 'Semilla (opcional)',
              numeric: true,
              validator: validateCreationSeed,
            ),
            if (_error case final message?) CreationProblem(message),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Guardando…' : 'Guardar cuento'),
        ),
      ],
    );
  }
}
