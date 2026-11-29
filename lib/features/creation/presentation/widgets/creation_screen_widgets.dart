import 'package:flutter/material.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../../../shared/widgets/ts_app_bar.dart';
import '../../../../shared/widgets/ts_button.dart';
import '../../data/creation_models.dart';
import '../generation_controller.dart';
import 'creation_form_widgets.dart';

class CreationScreen extends StatelessWidget {
  const CreationScreen({
    super.key,
    required this.title,
    required this.children,
    this.actions,
  });

  final String title;
  final List<Widget> children;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TsAppBar(title: title, actions: actions),
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: AppSpacing.md),
                child: Text(
                  'En esta demo, el servidor devuelve muestras preexistentes '
                  'de imágenes, ilustraciones y audio.',
                ),
              ),
              for (final child in children)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: child,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class CreationField extends StatelessWidget {
  const CreationField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.maxLength,
    this.maxLines = 1,
    this.numeric = false,
    this.validator,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final int? maxLength;
  final int maxLines;
  final bool numeric;
  final FormFieldValidator<String>? validator;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      validator: validator,
      maxLength: maxLength,
      maxLines: maxLines,
      keyboardType: numeric ? TextInputType.number : null,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        counterText: '',
        alignLabelWithHint: maxLines > 1,
      ),
    );
  }
}

class CreationResourceField extends StatelessWidget {
  const CreationResourceField({
    super.key,
    required this.label,
    required this.resources,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final List<CreationResource> resources;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final selected = resources.any((resource) => resource.id == value)
        ? value
        : '';
    return DropdownButtonFormField<String>(
      key: ValueKey(selected),
      initialValue: selected,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        const DropdownMenuItem(value: '', child: Text('Sin selección')),
        for (final resource in resources)
          DropdownMenuItem(
            value: resource.id,
            child: Text(resource.name, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (id) => onChanged(id == '' ? null : id),
    );
  }
}

class CreationProblem extends StatelessWidget {
  const CreationProblem(this.message, {super.key, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.errorContainer,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message, style: TextStyle(color: scheme.onErrorContainer)),
            if (onRetry != null)
              TextButton(onPressed: onRetry, child: const Text('Reintentar')),
          ],
        ),
      ),
    );
  }
}

class GenerationFeedback extends StatelessWidget {
  const GenerationFeedback({
    super.key,
    required this.controller,
    required this.readyLabel,
  });

  final GenerationController controller;
  final String readyLabel;

  @override
  Widget build(BuildContext context) {
    final error = controller.error;
    if (error != null) {
      return CreationProblem(
        error,
        onRetry: controller.canResume
            ? controller.resume
            : controller.canRetryCompletion
            ? controller.retryCompletion
            : null,
      );
    }
    switch (controller.job?.status) {
      case GenerationStatus.pending:
        return const CreationStatusCard(
          status: CreationGenerationStatus.queued,
          message: 'En cola',
        );
      case GenerationStatus.processing:
        return const CreationStatusCard(
          status: CreationGenerationStatus.running,
          message: 'Generando…',
        );
      case GenerationStatus.succeeded:
        return CreationStatusCard(
          status: controller.busy
              ? CreationGenerationStatus.running
              : CreationGenerationStatus.completed,
          message: controller.busy
              ? 'Guardando la ilustración de la página…'
              : readyLabel,
        );
      default:
        return const CreationStatusCard(
          status: CreationGenerationStatus.running,
          message: 'Enviando solicitud…',
        );
    }
  }
}

class SaveGenerationButton extends StatelessWidget {
  const SaveGenerationButton({
    super.key,
    required this.controller,
    this.onSaved,
  });

  final GenerationController controller;
  final VoidCallback? onSaved;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TsButton(
          label: controller.saved
              ? 'Guardado en Biblioteca'
              : 'Guardar en Biblioteca',
          icon: controller.saved ? Icons.check : Icons.bookmark_add_outlined,
          isLoading: controller.saving,
          variant: TsButtonVariant.outline,
          onPressed: controller.saved
              ? null
              : () async {
                  if (await controller.saveResult() && context.mounted) {
                    onSaved?.call();
                  }
                },
        ),
        if (controller.saveError case final error?)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: CreationProblem(error),
          ),
      ],
    );
  }
}
