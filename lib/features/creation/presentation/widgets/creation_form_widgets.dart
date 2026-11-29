import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radii.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../features/creation/data/creation_models.dart';
import '../../../../shared/widgets/ts_button.dart';
import '../../../../shared/widgets/ts_snackbar.dart';

final RegExp _mentionWordCharacter = RegExp(r'[\p{L}\p{N}_]', unicode: true);
final RegExp _mentionQueryCharacters = RegExp(
  r'^[\p{L}\p{N}_ -]*$',
  unicode: true,
);

/// Shared section heading and vertical spacing for generation forms.
class CreationSection extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final List<Widget> children;

  const CreationSection({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.titleSmall(
                      color: context.textPrimaryColor,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      subtitle!,
                      style: AppTypography.bodySmall(
                        color: context.textSecondaryColor,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: AppSpacing.sm),
              trailing!,
            ],
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        ..._withSpacing(children),
      ],
    );
  }

  List<Widget> _withSpacing(List<Widget> children) {
    final result = <Widget>[];
    for (var index = 0; index < children.length; index++) {
      if (index > 0) result.add(const SizedBox(height: AppSpacing.sm));
      result.add(children[index]);
    }
    return result;
  }
}

class CreationChoice<T> {
  final T value;
  final String label;
  final String? description;
  final IconData? icon;

  const CreationChoice({
    required this.value,
    required this.label,
    this.description,
    this.icon,
  });
}

/// Compact single-choice chips used for options such as guided/free mode.
class CreationChoiceGroup<T> extends StatelessWidget {
  final String label;
  final T? selected;
  final List<CreationChoice<T>> choices;
  final ValueChanged<T?> onChanged;

  const CreationChoiceGroup({
    super.key,
    required this.label,
    required this.selected,
    required this.choices,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkMode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.label(color: context.textPrimaryColor),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final choice in choices)
              Tooltip(
                message: choice.description ?? choice.label,
                child: ChoiceChip(
                  avatar: choice.icon == null
                      ? null
                      : Icon(choice.icon, size: 16),
                  label: Text(choice.label),
                  selected: selected == choice.value,
                  showCheckmark: false,
                  labelStyle: AppTypography.label(
                    color: selected == choice.value
                        ? (isDark ? AppColors.primary300 : AppColors.primary900)
                        : context.textSecondaryColor,
                  ),
                  selectedColor: isDark
                      ? AppColors.primary900.withAlpha(65)
                      : AppColors.primary100,
                  backgroundColor: context.surface2Color,
                  side: BorderSide(
                    color: selected == choice.value
                        ? (isDark ? AppColors.primary500 : AppColors.primary700)
                        : context.surface3Color,
                  ),
                  onSelected: (isSelected) =>
                      onChanged(isSelected ? choice.value : null),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

enum CreationGenerationStatus { queued, running, completed, failed }

/// Status presentation for an asynchronous generation job.
class CreationStatusCard extends StatelessWidget {
  final CreationGenerationStatus status;
  final String message;
  final String? title;
  final double? progress;

  const CreationStatusCard({
    super.key,
    required this.status,
    required this.message,
    this.title,
    this.progress,
  });

  @override
  Widget build(BuildContext context) {
    final (icon, accent, defaultTitle) = switch (status) {
      CreationGenerationStatus.queued => (
        Icons.schedule_outlined,
        AppColors.warning,
        'En cola',
      ),
      CreationGenerationStatus.running => (
        Icons.auto_awesome_outlined,
        AppColors.info,
        'Generando',
      ),
      CreationGenerationStatus.completed => (
        Icons.check_circle_outline,
        AppColors.success,
        'Completado',
      ),
      CreationGenerationStatus.failed => (
        Icons.error_outline,
        AppColors.danger,
        'No se pudo generar',
      ),
    };
    final safeProgress = progress?.clamp(0.0, 1.0);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: accent.withAlpha(context.isDarkMode ? 32 : 16),
        borderRadius: AppRadii.md,
        border: Border.all(
          color: accent.withAlpha(context.isDarkMode ? 110 : 75),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: accent, size: 21),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title ?? defaultTitle,
                      style: AppTypography.label(
                        color: context.textPrimaryColor,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      message,
                      style: AppTypography.bodySmall(
                        color: context.textSecondaryColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (status == CreationGenerationStatus.running) ...[
            const SizedBox(height: AppSpacing.sm),
            LinearProgressIndicator(
              value: safeProgress,
              minHeight: 4,
              borderRadius: AppRadii.pill,
              color: accent,
              backgroundColor: accent.withAlpha(30),
            ),
          ],
        ],
      ),
    );
  }
}

/// Consistent primary action row for generation forms.
class CreationActionFooter extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final String? secondaryLabel;
  final VoidCallback? onSecondaryPressed;

  const CreationActionFooter({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.secondaryLabel,
    this.onSecondaryPressed,
  });

  @override
  Widget build(BuildContext context) {
    if (secondaryLabel == null) {
      return TsButton(
        label: label,
        onPressed: onPressed,
        isLoading: isLoading,
        icon: Icons.auto_awesome,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final secondaryButton = TsButton(
          label: secondaryLabel!,
          onPressed: onSecondaryPressed,
          variant: TsButtonVariant.outline,
        );
        final primaryButton = TsButton(
          label: label,
          onPressed: onPressed,
          isLoading: isLoading,
          icon: Icons.auto_awesome,
        );
        if (constraints.maxWidth < 380) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              primaryButton,
              const SizedBox(height: AppSpacing.xs),
              secondaryButton,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: secondaryButton),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: primaryButton),
          ],
        );
      },
    );
  }
}

/// Editable, comma-friendly tag chips (for genres, moods, instruments, etc.).
class CreationTagsField extends StatefulWidget {
  final String label;
  final List<String> values;
  final ValueChanged<List<String>> onChanged;
  final int maxItems;
  final String? hintText;

  const CreationTagsField({
    super.key,
    required this.label,
    required this.values,
    required this.onChanged,
    this.maxItems = 50,
    this.hintText,
  });

  @override
  State<CreationTagsField> createState() => _CreationTagsFieldState();
}

class _CreationTagsFieldState extends State<CreationTagsField> {
  final TextEditingController _draftController = TextEditingController();

  @override
  void dispose() {
    _draftController.dispose();
    super.dispose();
  }

  void _addValues(Iterable<String> entries) {
    final next = List<String>.of(widget.values);
    final existing = next.map((value) => value.toLowerCase()).toSet();
    for (final entry in entries) {
      final value = entry.trim();
      if (value.isEmpty || !existing.add(value.toLowerCase())) continue;
      if (next.length >= widget.maxItems) break;
      next.add(value);
    }
    if (next.length != widget.values.length) widget.onChanged(next);
  }

  void _commitDraft() {
    final draft = _draftController.text;
    if (draft.trim().isEmpty) return;
    _addValues(draft.split(','));
    _draftController.clear();
  }

  void _onDraftChanged(String value) {
    if (!value.contains(',')) return;
    final parts = value.split(',');
    if (parts.length < 2) return;
    _addValues(parts.take(parts.length - 1));
    final remainder = parts.last;
    _draftController.value = TextEditingValue(
      text: remainder,
      selection: TextSelection.collapsed(offset: remainder.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          style: AppTypography.label(color: context.textPrimaryColor),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (widget.values.isNotEmpty) ...[
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (var index = 0; index < widget.values.length; index++)
                InputChip(
                  label: Text(widget.values[index]),
                  onDeleted: () {
                    final next = List<String>.of(widget.values)
                      ..removeAt(index);
                    widget.onChanged(next);
                  },
                  labelStyle: AppTypography.bodySmall(
                    color: context.textSecondaryColor,
                  ),
                  backgroundColor: context.surface2Color,
                  side: BorderSide(color: context.surface3Color),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
        ],
        TextField(
          controller: _draftController,
          textInputAction: TextInputAction.done,
          onChanged: _onDraftChanged,
          onSubmitted: (_) => _commitDraft(),
          onTapOutside: (_) => _commitDraft(),
          decoration: InputDecoration(
            hintText: widget.hintText ?? 'Escribe y pulsa Enter o coma',
            suffixIcon: IconButton(
              tooltip: 'Agregar',
              onPressed: widget.values.length >= widget.maxItems
                  ? null
                  : _commitDraft,
              icon: const Icon(Icons.add),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          '${widget.values.length} de ${widget.maxItems} valores',
          style: AppTypography.caption(color: context.textTertiaryColor),
        ),
      ],
    );
  }
}

/// Multi-line prompt field with lightweight `@character` suggestions.
class CreationMentionField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final List<String> characterNames;
  final int? maxLength;
  final int maxLines;
  final String? hintText;
  final ValueChanged<String>? onChanged;

  const CreationMentionField({
    super.key,
    required this.controller,
    required this.label,
    required this.characterNames,
    this.maxLength,
    this.maxLines = 2,
    this.hintText,
    this.onChanged,
  });

  @override
  State<CreationMentionField> createState() => _CreationMentionFieldState();
}

class _CreationMentionFieldState extends State<CreationMentionField> {
  final FocusNode _focusNode = FocusNode();
  TextEditingValue? _valueBeforeSelection;
  _MentionMatch? _mentionBeforeSelection;

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          style: AppTypography.label(color: context.textPrimaryColor),
        ),
        const SizedBox(height: AppSpacing.xs),
        RawAutocomplete<String>(
          textEditingController: widget.controller,
          focusNode: _focusNode,
          // Avoid RawAutocomplete replacing the full prompt with the option.
          displayStringForOption: (_) => widget.controller.text,
          optionsBuilder: (value) {
            _valueBeforeSelection = value;
            final mention = _activeMention(value);
            _mentionBeforeSelection = mention;
            if (mention == null || widget.characterNames.isEmpty) {
              return const <String>[];
            }
            final query = mention.query.trim().toLowerCase();
            return widget.characterNames
                .where((name) => name.toLowerCase().startsWith(query))
                .take(8);
          },
          onSelected: _insertMention,
          fieldViewBuilder:
              (context, textController, focusNode, onFieldSubmitted) {
                return TextField(
                  controller: textController,
                  focusNode: focusNode,
                  minLines: widget.maxLines,
                  maxLines: widget.maxLines,
                  maxLength: widget.maxLength,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  onChanged: widget.onChanged,
                  decoration: InputDecoration(
                    hintText: widget.hintText,
                    alignLabelWithHint: true,
                  ),
                );
              },
          optionsViewBuilder: (context, onSelected, options) {
            final width = MediaQuery.sizeOf(context).width;
            return Align(
              alignment: Alignment.topLeft,
              child: Material(
                elevation: 8,
                color: context.surfaceColor,
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadii.sm,
                  side: BorderSide(color: context.surface3Color),
                ),
                clipBehavior: Clip.antiAlias,
                child: SizedBox(
                  width: width < 360 ? width - 32 : 320,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 240),
                    child: ListView.builder(
                      padding: const EdgeInsets.all(AppSpacing.xxs),
                      shrinkWrap: true,
                      itemCount: options.length,
                      itemBuilder: (context, index) {
                        final name = options.elementAt(index);
                        return ListTile(
                          dense: true,
                          leading: const Text('@'),
                          title: Text(
                            name,
                            style: AppTypography.label(
                              color: context.textPrimaryColor,
                            ),
                          ),
                          onTap: () => onSelected(name),
                        );
                      },
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  _MentionMatch? _activeMention(TextEditingValue value) {
    final cursor = value.selection.baseOffset;
    if (!value.selection.isValid ||
        !value.selection.isCollapsed ||
        cursor < 0 ||
        cursor > value.text.length) {
      return null;
    }
    final beforeCursor = value.text.substring(0, cursor);
    final atIndex = beforeCursor.lastIndexOf('@');
    if (atIndex < 0) return null;
    if (atIndex > 0 &&
        _mentionWordCharacter.hasMatch(beforeCursor[atIndex - 1])) {
      return null;
    }
    final query = beforeCursor.substring(atIndex + 1);
    if (!_mentionQueryCharacters.hasMatch(query)) return null;
    return _MentionMatch(atIndex, query);
  }

  void _insertMention(String name) {
    final value = _valueBeforeSelection ?? widget.controller.value;
    final mention = _mentionBeforeSelection ?? _activeMention(value);
    if (mention == null) return;
    final cursor = value.selection.baseOffset;
    final suffix = value.text.substring(cursor);
    final trailingSpace = suffix.startsWith(RegExp(r'\s')) ? '' : ' ';
    final insertedMention = '@$name$trailingSpace';
    final text = value.text.replaceRange(
      mention.start,
      cursor,
      insertedMention,
    );
    final nextCursor = mention.start + insertedMention.length;
    widget.controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: nextCursor),
    );
    widget.onChanged?.call(text);
    _valueBeforeSelection = null;
    _mentionBeforeSelection = null;
  }
}

class _MentionMatch {
  final int start;
  final String query;

  const _MentionMatch(this.start, this.query);
}

/// Selectable character cards that mirror the saved-character choices on web.
class CreationCharacterPicker extends StatelessWidget {
  final List<CreationResource> characters;
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;
  final String label;
  final String? subtitle;
  final int maxSelections;

  const CreationCharacterPicker({
    super.key,
    required this.characters,
    required this.selected,
    required this.onChanged,
    this.label = 'Personajes',
    this.subtitle,
    this.maxSelections = 50,
  });

  @override
  Widget build(BuildContext context) {
    return CreationSection(
      title: label,
      subtitle:
          subtitle ?? 'Selecciona personajes guardados para esta creación.',
      children: [
        if (characters.isEmpty)
          Text(
            'Aún no tienes personajes guardados.',
            style: AppTypography.bodySmall(color: context.textSecondaryColor),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 600 ? 2 : 1;
              return GridView.builder(
                itemCount: characters.length,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: AppSpacing.xs,
                  mainAxisSpacing: AppSpacing.xs,
                  mainAxisExtent: 76,
                ),
                itemBuilder: (context, index) {
                  final character = characters[index];
                  final isSelected = selected.contains(character.id);
                  final description = character.description.trim().isEmpty
                      ? (character.visualDescription.trim().isEmpty
                            ? 'Personaje guardado'
                            : character.visualDescription)
                      : character.description;
                  return Material(
                    color: isSelected
                        ? (context.isDarkMode
                              ? AppColors.primary900.withAlpha(50)
                              : AppColors.primary100.withAlpha(180))
                        : context.surface2Color,
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadii.sm,
                      side: BorderSide(
                        color: isSelected
                            ? (context.isDarkMode
                                  ? AppColors.primary500
                                  : AppColors.primary700)
                            : context.surface3Color,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        final next = Set<String>.of(selected);
                        if (isSelected) {
                          next.remove(character.id);
                        } else {
                          if (next.length >= maxSelections) {
                            TsSnackBar.showWarning(
                              context,
                              'Puedes seleccionar hasta $maxSelections personajes.',
                            );
                            return;
                          }
                          next.add(character.id);
                        }
                        onChanged(next);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.xs,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                borderRadius: AppRadii.sm,
                                gradient: LinearGradient(
                                  colors: isSelected
                                      ? [
                                          AppColors.primary700,
                                          AppColors.primary900,
                                        ]
                                      : [
                                          AppColors.primary300,
                                          AppColors.primary700,
                                        ],
                                ),
                              ),
                              child: const Icon(
                                Icons.face_retouching_natural_outlined,
                                color: Colors.white,
                                size: 19,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    character.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.label(
                                      color: context.textPrimaryColor,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    description,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.caption(
                                      color: context.textTertiaryColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (isSelected) ...[
                              const SizedBox(width: AppSpacing.xs),
                              const Icon(
                                Icons.check_circle,
                                color: AppColors.primary900,
                                size: 18,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
      ],
    );
  }
}
