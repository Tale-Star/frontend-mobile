import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../data/creation_api.dart';
import '../../data/creation_models.dart';
import 'creation_screen_widgets.dart';

Future<void> showCreationResourceManager(
  BuildContext context,
  CreationApi api,
) {
  return showDialog<void>(
    context: context,
    builder: (context) => _ResourceManager(api: api),
  );
}

class _ResourceManager extends StatefulWidget {
  const _ResourceManager({required this.api});
  final CreationApi api;

  @override
  State<_ResourceManager> createState() => _ResourceManagerState();
}

class _ResourceManagerState extends State<_ResourceManager> {
  final _token = CancelToken();
  CreationResourceKind _kind = CreationResourceKind.character;
  List<CreationResource> _rows = [];
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final rows = await widget.api.listResources(_kind, cancelToken: _token);
      if (mounted) setState(() => _rows = rows);
    } catch (error) {
      if (mounted) setState(() => _error = CreationException.messageFor(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit([CreationResource? value]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) =>
          _ResourceEditor(api: widget.api, kind: _kind, resource: value),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _delete(CreationResource value) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('¿Eliminar «${value.name}»?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.deleteResource(_kind, value.id, cancelToken: _token);
      if (mounted) await _load();
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = CreationException.messageFor(error);
        });
      }
    }
  }

  @override
  void dispose() {
    _token.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Administrar recursos'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<CreationResourceKind>(
              initialValue: _kind,
              items: const [
                DropdownMenuItem(
                  value: CreationResourceKind.character,
                  child: Text('Personajes'),
                ),
                DropdownMenuItem(
                  value: CreationResourceKind.scenario,
                  child: Text('Escenarios'),
                ),
              ],
              onChanged: _busy
                  ? null
                  : (kind) {
                      if (kind == null || kind == _kind) return;
                      setState(() {
                        _kind = kind;
                        _rows = [];
                      });
                      _load();
                    },
            ),
            if (_busy) const LinearProgressIndicator(),
            if (_error case final message?)
              CreationProblem(message, onRetry: _load),
            if (!_busy && _rows.isEmpty && _error == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: Text('Aún no hay recursos guardados.'),
              ),
            if (_rows.isNotEmpty)
              SizedBox(
                height: MediaQuery.sizeOf(context).height * 0.30,
                child: ListView.builder(
                  itemCount: _rows.length,
                  itemBuilder: (context, index) {
                    final row = _rows[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(row.name),
                      onTap: _busy ? null : () => _edit(row),
                      trailing: IconButton(
                        tooltip: 'Eliminar ${row.name}',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: _busy ? null : () => _delete(row),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cerrar'),
        ),
        FilledButton(
          onPressed: _busy ? null : _edit,
          child: Text('Nuevo ${_kind.label}'),
        ),
      ],
    );
  }
}

class _ResourceEditor extends StatefulWidget {
  const _ResourceEditor({required this.api, required this.kind, this.resource});

  final CreationApi api;
  final CreationResourceKind kind;
  final CreationResource? resource;

  @override
  State<_ResourceEditor> createState() => _ResourceEditorState();
}

class _ResourceEditorState extends State<_ResourceEditor> {
  final _form = GlobalKey<FormState>();
  final _token = CancelToken();
  late final _name = TextEditingController(text: widget.resource?.name);
  late final _description = TextEditingController(
    text: widget.resource?.description,
  );
  late final _visual = TextEditingController(
    text: widget.resource?.visualDescription,
  );
  late final _details = TextEditingController(
    text: widget.kind == CreationResourceKind.character
        ? const JsonEncoder.withIndent(
            '  ',
          ).convert(widget.resource?.attributes ?? const <String, dynamic>{})
        : widget.resource?.seed?.toString(),
  );
  bool _saving = false;
  String? _error;

  bool get _isCharacter => widget.kind == CreationResourceKind.character;

  Future<void> _save() async {
    if (_saving || !(_form.currentState?.validate() ?? false)) return;
    final payload = <String, dynamic>{
      'name': _name.text.trim(),
      'description': _description.text.trim(),
      'visual_description': _visual.text.trim(),
    };
    if (_isCharacter) {
      try {
        final attributes = jsonDecode(
          _details.text.trim().isEmpty ? '{}' : _details.text,
        );
        if (attributes is! Map<String, dynamic>) throw const FormatException();
        payload['attributes'] = attributes;
      } on FormatException {
        setState(
          () => _error = 'Escribe un objeto JSON válido para los atributos.',
        );
        return;
      }
    } else {
      payload['seed'] = int.tryParse(_details.text.trim());
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.api.saveResource(
        widget.kind,
        payload,
        id: widget.resource?.id,
        cancelToken: _token,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = CreationException.messageFor(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _token.cancel();
    for (final controller in [_name, _description, _visual, _details]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(
        '${widget.resource == null ? 'Nuevo' : 'Editar'} ${widget.kind.label}',
      ),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CreationField(
              controller: _name,
              label: 'Nombre',
              maxLength: 120,
              validator: (value) =>
                  value!.trim().isEmpty ? 'Escribe un nombre.' : null,
            ),
            const SizedBox(height: AppSpacing.sm),
            CreationField(
              controller: _description,
              label: 'Descripción',
              maxLength: 5000,
              maxLines: 3,
            ),
            const SizedBox(height: AppSpacing.sm),
            CreationField(
              controller: _visual,
              label: 'Descripción visual',
              maxLength: 4000,
              maxLines: 3,
            ),
            const SizedBox(height: AppSpacing.sm),
            if (_isCharacter)
              CreationField(
                controller: _details,
                label: 'Atributos (JSON opcional)',
                maxLines: 3,
              )
            else
              CreationField(
                controller: _details,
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
          child: Text(_saving ? 'Guardando…' : 'Guardar'),
        ),
      ],
    );
  }
}
