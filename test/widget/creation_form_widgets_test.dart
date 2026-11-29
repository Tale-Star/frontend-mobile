import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:startale_mobile/features/creation/presentation/widgets/creation_form_widgets.dart';

void main() {
  testWidgets('mention selection preserves prompt around the cursor', (
    tester,
  ) async {
    final controller = TextEditingController.fromValue(
      TextEditingValue(
        text: 'before @N after',
        selection: TextSelection.collapsed(offset: 'before @N'.length),
      ),
    );
    String? changedText;
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CreationMentionField(
            controller: controller,
            label: 'Prompt',
            characterNames: const ['Niño'],
            onChanged: (value) => changedText = value,
          ),
        ),
      ),
    );

    final field = find.byType(TextField);
    await tester.tap(field);
    await tester.pump();
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: 'before @Ni after',
        selection: TextSelection.collapsed(offset: 'before @Ni'.length),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Niño'), findsOneWidget);
    await tester.tap(find.text('Niño'));
    await tester.pumpAndSettle();

    expect(controller.text, 'before @Niño after');
    expect(changedText, 'before @Niño after');
  });

  testWidgets('tag draft commits when tapping outside the field', (
    tester,
  ) async {
    var values = <String>[];
    const generateKey = Key('generate');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CreationTagsField(
                label: 'Género',
                values: values,
                onChanged: (next) => values = next,
              ),
              ElevatedButton(
                key: generateKey,
                onPressed: () {},
                child: const Text('Generar'),
              ),
            ],
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'Lo-fi');
    await tester.pump();
    await tester.tap(find.byKey(generateKey));
    await tester.pump();

    expect(values, ['Lo-fi']);
  });
}
