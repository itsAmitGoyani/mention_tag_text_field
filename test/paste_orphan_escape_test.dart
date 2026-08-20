import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mention_tag_text_field/mention_tag_text_field.dart';
import 'package:mention_tag_text_field/src/constants.dart';

/// Regression tests for the paste crash: text copied out of the field carries
/// the invisible mention escape character. Pasting it back inserted escape
/// characters with no matching mention, and buildTextSpan / getText crashed
/// with a RangeError (removeAt on an exhausted list).
void main() {
  const String esc = Constants.mentionEscape;

  Widget harness(MentionTagTextEditingController controller) {
    return MaterialApp(
      home: Scaffold(
        body: MentionTagTextField(
          controller: controller,
          onMention: (_) {},
        ),
      ),
    );
  }

  testWidgets('paste of an orphan escape into an empty field does not crash and strips it', (tester) async {
    final controller = MentionTagTextEditingController();
    await tester.pumpWidget(harness(controller));

    // Simulates the user flow: copy (raw buffer with the escape), clear all,
    // paste. enterText drives the same IME path a paste uses.
    await tester.enterText(find.byType(MentionTagTextField), '$esc The only way I could do that was');
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(controller.text.contains(esc), isFalse);
    expect(controller.text, ' The only way I could do that was');
    expect(controller.getText, ' The only way I could do that was');
    expect(controller.selection.baseOffset, controller.text.length);

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('paste of an orphan escape keeps an existing mention mapped correctly', (tester) async {
    final controller = MentionTagTextEditingController();
    controller.text = 'hi @rowan ';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MentionTagTextField(
            controller: controller,
            initialMentions: const [('@rowan', null, null)],
            onMention: (_) {},
          ),
        ),
      ),
    );
    expect(controller.text, 'hi $esc ');

    // Select-all + copy + paste-at-end: the pasted text repeats the raw buffer.
    await tester.enterText(find.byType(MentionTagTextField), 'hi $esc hi $esc ');
    await tester.pump();

    expect(tester.takeException(), isNull);
    // The pasted escape is stripped; the original mention chip survives. The
    // stripped escape sat between two spaces, so two spaces remain at the end.
    expect(controller.text, 'hi $esc hi  ');
    expect(controller.mentions.length, 1);
    expect(controller.getText, 'hi @rowan hi  ');

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('buildTextSpan and getText survive a programmatic text with orphan escapes', (tester) async {
    // Programmatic sets skip onChanged, so no cleanup runs: the guards must
    // render an empty one-slot box instead of crashing.
    final controller = MentionTagTextEditingController();
    await tester.pumpWidget(harness(controller));

    controller.text = '${esc}abc';
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(controller.getText, 'abc');

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
}
