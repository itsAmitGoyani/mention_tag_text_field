import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mention_tag_text_field/mention_tag_text_field.dart';
import 'package:mention_tag_text_field/src/constants.dart';

/// Tests for mention-aware copy / cut: when the selection covers a mention
/// chip, the context menu actions must put the label-expanded selection text
/// on the clipboard, never the raw escape character.
void main() {
  const String esc = Constants.mentionEscape;

  final List<String> clipboardWrites = [];

  setUp(() {
    clipboardWrites.clear();
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (MethodCall call) async {
      switch (call.method) {
        case 'Clipboard.setData':
          clipboardWrites.add((call.arguments as Map<Object?, Object?>)['text']! as String);
          return null;
        case 'Clipboard.getData':
          return <String, dynamic>{'text': clipboardWrites.isEmpty ? '' : clipboardWrites.last};
        case 'Clipboard.hasStrings':
          return <String, dynamic>{'value': true};
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });

  const decoration = MentionTagDecoration(
    mentionStart: ['@'],
    mentionBreak: ' ',
    allowDecrement: false,
    allowEmbedding: false,
    showMentionStartSymbol: true,
    maxWords: 1,
  );

  /// Pumps a field whose buffer is `hi ‡ yo` with one mention `@rowan`.
  Future<MentionTagTextEditingController> pumpField(WidgetTester tester, {bool systemMenuSupported = false}) async {
    final controller = MentionTagTextEditingController();
    controller.text = 'hi @rowan yo';
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(supportsShowingSystemContextMenu: systemMenuSupported),
            child: Scaffold(
              body: MentionTagTextField(
                controller: controller,
                initialMentions: const [('@rowan', null, null)],
                mentionTagDecoration: decoration,
                onMention: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    expect(controller.text, 'hi $esc yo');
    return controller;
  }

  EditableTextState editableState(WidgetTester tester) => tester.state<EditableTextState>(find.byType(EditableText));

  ContextMenuButtonItem buttonOfType(Widget menu, ContextMenuButtonType type) {
    final toolbar = menu as AdaptiveTextSelectionToolbar;
    return toolbar.buttonItems!.firstWhere((item) => item.type == type);
  }

  testWidgets('toolbar copy with a mention puts the expanded label on the clipboard', (tester) async {
    final controller = await pumpField(tester);
    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 5); // 'hi ‡ '

    final Widget menu = MentionAwareContextMenu.material(tester.element(find.byType(MentionTagTextField)), editableState(tester));
    expect(menu, isA<AdaptiveTextSelectionToolbar>());
    buttonOfType(menu, ContextMenuButtonType.copy).onPressed!();

    expect(clipboardWrites, ['hi @rowan ']);
    // Mirrors the stock toolbar copy: the selection collapses to its end.
    expect(controller.selection, const TextSelection.collapsed(offset: 5));
    // The buffer is untouched.
    expect(controller.text, 'hi $esc yo');
    expect(controller.mentions.length, 1);
  });

  testWidgets('toolbar cut with a mention expands the clipboard and removes the range atomically', (tester) async {
    final controller = await pumpField(tester);
    controller.selection = const TextSelection(baseOffset: 3, extentOffset: 5); // '‡ '

    final Widget menu = MentionAwareContextMenu.material(tester.element(find.byType(MentionTagTextField)), editableState(tester));
    buttonOfType(menu, ContextMenuButtonType.cut).onPressed!();

    expect(clipboardWrites, ['@rowan ']);
    expect(controller.text, 'hi yo');
    expect(controller.mentions, isEmpty);
    expect(controller.selection, const TextSelection.collapsed(offset: 3));
    expect(controller.getText, 'hi yo');
  });

  testWidgets('selection without a mention keeps the stock toolbar and raw copy', (tester) async {
    final controller = await pumpField(tester);
    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 2); // 'hi'

    final Widget menu = MentionAwareContextMenu.material(tester.element(find.byType(MentionTagTextField)), editableState(tester));
    expect(menu, isA<AdaptiveTextSelectionToolbar>());
    expect((menu as AdaptiveTextSelectionToolbar).buttonItems!.firstWhere((item) => item.type == ContextMenuButtonType.copy).onPressed, isNotNull);
    menu.buttonItems!.firstWhere((item) => item.type == ContextMenuButtonType.copy).onPressed!();
    await tester.pump();

    expect(clipboardWrites, ['hi']);
    expect(controller.text, 'hi $esc yo');
  });

  testWidgets('native system menu swaps copy and cut for custom expanding items', variant: TargetPlatformVariant.only(TargetPlatform.iOS), (tester) async {
    final controller = await pumpField(tester, systemMenuSupported: true);
    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 5); // 'hi ‡ '

    final Widget menu = MentionAwareContextMenu.material(tester.element(find.byType(MentionTagTextField)), editableState(tester));
    expect(menu, isA<SystemContextMenu>());
    final List<IOSSystemContextMenuItem> items = (menu as SystemContextMenu).items;

    // The plain copy / cut items are gone; custom ones carry the toolbar labels.
    expect(items.whereType<IOSSystemContextMenuItemCopy>(), isEmpty);
    expect(items.whereType<IOSSystemContextMenuItemCut>(), isEmpty);
    final customs = items.whereType<IOSSystemContextMenuItemCustom>().toList();
    expect(customs.map((item) => item.title), containsAll(<String>['Copy', 'Cut']));

    customs.firstWhere((item) => item.title == 'Copy').onPressed();
    expect(clipboardWrites, ['hi @rowan ']);
    expect(controller.selection, const TextSelection.collapsed(offset: 5));

    controller.selection = const TextSelection(baseOffset: 3, extentOffset: 5); // '‡ '
    final Widget menu2 = MentionAwareContextMenu.material(tester.element(find.byType(MentionTagTextField)), editableState(tester));
    (menu2 as SystemContextMenu).items.whereType<IOSSystemContextMenuItemCustom>().firstWhere((item) => item.title == 'Cut').onPressed();
    expect(clipboardWrites, ['hi @rowan ', '@rowan ']);
    expect(controller.text, 'hi yo');
    expect(controller.mentions, isEmpty);
  });

  testWidgets('native system menu stays fully stock when the selection has no mention', variant: TargetPlatformVariant.only(TargetPlatform.iOS), (tester) async {
    final controller = await pumpField(tester, systemMenuSupported: true);
    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 2); // 'hi'

    final Widget menu = MentionAwareContextMenu.material(tester.element(find.byType(MentionTagTextField)), editableState(tester));
    expect(menu, isA<SystemContextMenu>());
    expect((menu as SystemContextMenu).items.whereType<IOSSystemContextMenuItemCustom>(), isEmpty);
  });

  test('getSelectionText honors showMentionStartSymbol = false', () {
    final controller = MentionTagTextEditingController();
    controller.mentionTagDecoration = const MentionTagDecoration(
      mentionStart: ['@'],
      showMentionStartSymbol: false,
    );
    controller.text = 'hi @rowan yo';
    controller.initialMentions = const [('@rowan', null, null)];
    expect(controller.text, 'hi $esc yo');

    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 5);
    expect(controller.getSelectionText(), 'hi @rowan ');
    controller.dispose();
  });
}
