import '../../../core/constants/api_constants.dart';

enum CreationResourceKind {
  character('characters', 'personaje'),
  scenario('scenarios', 'escenario'),
  style('style-profiles', 'perfil de estilo');

  const CreationResourceKind(this.endpoint, this.label);
  final String endpoint;
  final String label;
}

class CreationResource {
  const CreationResource({
    required this.id,
    required this.name,
    this.description = '',
    this.visualDescription = '',
    this.attributes = const {},
    this.seed,
  });

  factory CreationResource.fromJson(Map<String, dynamic> json) {
    return CreationResource(
      id: json['id'] as String,
      name: json['name'] as String,
      description: json['description'] as String? ?? '',
      visualDescription:
          (json['visual_description'] ?? json['prompt_modifier']) as String? ??
          '',
      attributes: Map<String, dynamic>.unmodifiable(
        json['attributes'] as Map<String, dynamic>? ?? const {},
      ),
      seed: (json['seed'] as num?)?.toInt(),
    );
  }

  final String id;
  final String name;
  final String description;
  final String visualDescription;
  final Map<String, dynamic> attributes;
  final int? seed;
}

class CreationResources {
  const CreationResources({
    this.characters = const [],
    this.scenarios = const [],
    this.styles = const [],
  });

  final List<CreationResource> characters;
  final List<CreationResource> scenarios;
  final List<CreationResource> styles;

  List<CreationResource> ofKind(CreationResourceKind kind) => switch (kind) {
    CreationResourceKind.character => characters,
    CreationResourceKind.scenario => scenarios,
    CreationResourceKind.style => styles,
  };

  CreationResource? find(CreationResourceKind kind, String? id) {
    for (final resource in ofKind(kind)) {
      if (resource.id == id) return resource;
    }
    return null;
  }

  List<String> get characterNames =>
      characters.map((character) => character.name).toList();

  List<String> namesFor(Set<String> ids) => characters
      .where((character) => ids.contains(character.id))
      .map((character) => character.name)
      .toList();
}

enum GenerationKind {
  image('images', 'image'),
  music('music', 'music');

  const GenerationKind(this.endpoint, this.libraryType);
  final String endpoint;
  final String libraryType;
}

enum GenerationStatus { pending, processing, succeeded, failed }

class CreationJob {
  const CreationJob({
    required this.id,
    required this.status,
    this.error,
    this.result = const {},
  });

  factory CreationJob.fromJson(Map<String, dynamic> json) {
    return CreationJob(
      id: json['id'] as String,
      status: switch (json['status']) {
        'Pending' => GenerationStatus.pending,
        'Processing' => GenerationStatus.processing,
        'Succeeded' => GenerationStatus.succeeded,
        'Failed' => GenerationStatus.failed,
        _ => throw const FormatException('Estado de generación inválido.'),
      },
      error: json['error_message'] as String?,
      result: Map<String, dynamic>.unmodifiable(
        json['result'] as Map<String, dynamic>? ?? const {},
      ),
    );
  }

  final String id;
  final GenerationStatus status;
  final String? error;
  final Map<String, dynamic> result;

  String? get assetId {
    final value = result['asset_id'];
    return value is String && value.isNotEmpty ? value : null;
  }

  String get mediaType => result['media_type'] as String? ?? '';
  int? get seed => (result['seed'] as num?)?.toInt();

  bool get isPending =>
      status == GenerationStatus.pending ||
      status == GenerationStatus.processing;
}

class CreationStory {
  const CreationStory({
    required this.id,
    required this.title,
    this.description = '',
    this.scenarioId,
    this.styleId,
    this.seed,
  });

  factory CreationStory.fromJson(Map<String, dynamic> json) {
    return CreationStory(
      id: json['id'] as String,
      title: json['title'] as String,
      description: json['description'] as String? ?? '',
      scenarioId: json['scenario_id'] as String?,
      styleId: json['style_profile_id'] as String?,
      seed: (json['seed'] as num?)?.toInt(),
    );
  }

  final String id;
  final String title;
  final String description;
  final String? scenarioId;
  final String? styleId;
  final int? seed;
}

class CreationPage {
  const CreationPage({
    required this.id,
    required this.storyId,
    required this.number,
    this.action = '',
    this.text = '',
    this.visual = const {},
    this.characterIds = const {},
    this.seed,
  });

  factory CreationPage.fromJson(Map<String, dynamic> json) {
    return CreationPage(
      id: json['id'] as String,
      storyId: json['story_id'] as String,
      number: json['page_number'] as int,
      action: json['action'] as String? ?? '',
      text: json['text'] as String? ?? '',
      visual: Map<String, dynamic>.unmodifiable(
        json['visual_config'] as Map<String, dynamic>? ?? const {},
      ),
      characterIds: Set<String>.unmodifiable(
        (json['character_ids'] as List<dynamic>? ?? const [])
            .whereType<String>(),
      ),
      seed: (json['seed'] as num?)?.toInt(),
    );
  }

  final String id;
  final String storyId;
  final int number;
  final String action;
  final String text;
  final Map<String, dynamic> visual;
  final Set<String> characterIds;
  final int? seed;

  String visualText(String key) =>
      visual[key] is String ? visual[key] as String : '';
  List<String> get objects => switch (visual['objects']) {
    final List<dynamic> items => items.whereType<String>().toList(),
    _ => const [],
  };

  String? get assetId => switch (visualText('asset_id')) {
    '' => null,
    final id => id,
  };
}

String creationAssetPath(String id) =>
    ApiConstants.mediaAsset(Uri.encodeComponent(id));

String creationLimit(String value, int limit) =>
    String.fromCharCodes(value.runes.take(limit));

const creationSeedMaximum = 4294967295;
String? validateCreationSeed(String? value) {
  if (value == null || value.trim().isEmpty) return null;
  final seed = int.tryParse(value.trim());
  if (seed == null || seed < 0 || seed > creationSeedMaximum) {
    return 'Usa un número entero entre 0 y $creationSeedMaximum.';
  }
  return null;
}

Map<String, dynamic> imageGenerationPayload({
  bool guided = true,
  String action = '',
  String emotion = '',
  CreationResource? scenario,
  String moment = '',
  String extra = '',
  String freePrompt = '',
  CreationResource? style,
  List<String> characters = const [],
  List<String> objects = const [],
  int? seed,
}) {
  final scene = scenario?.visualDescription.trim() ?? '';
  return {
    'Action': guided ? creationLimit(action.trim(), 200) : '',
    'Emotion': guided ? creationLimit(emotion.trim(), 200) : '',
    'Scene': guided
        ? creationLimit(scene.isEmpty ? scenario?.name ?? '' : scene, 500)
        : '',
    'Moment': guided ? creationLimit(moment.trim(), 500) : '',
    'Extra': creationLimit(extra.trim(), 2000),
    'FreePrompt': creationLimit(freePrompt.trim(), 4000),
    'Style': guided ? style?.name ?? '' : '',
    'Characters': guided ? characters : const <String>[],
    'Objects': guided ? objects : const <String>[],
    'Seed': seed,
  };
}
