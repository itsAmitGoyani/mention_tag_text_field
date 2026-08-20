import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mention_tag_text_field/src/mention_tag_text_editing_controller.dart';

/// Builds the default context menus for the mention text fields.
///
/// When the selection covers a mention chip, the copy and cut actions are
/// replaced with versions that put the label-expanded selection text
/// ([MentionTagTextEditingController.getSelectionText]) on the clipboard.
/// The raw buffer stores an invisible escape character per chip, so the
/// system's own copy would put that character on the clipboard instead of
/// the mention label.
///
/// When the selection has no mention, the stock menus are returned unchanged:
/// the NATIVE system context menu (iOS 16+) is preferred over the
/// Flutter-drawn toolbar, exactly like the stock TextField default.
abstract final class MentionAwareContextMenu {
  /// Default builder for the Material fields.
  static Widget material(BuildContext context, EditableTextState editableTextState) {
    final MentionTagTextEditingController? controller = _mentionController(editableTextState);
    if (controller != null && controller.selectionContainsMention) {
      if (SystemContextMenu.isSupportedByField(editableTextState)) {
        return _systemMenu(context, editableTextState, controller);
      }
      return AdaptiveTextSelectionToolbar.buttonItems(
        anchors: editableTextState.contextMenuAnchors,
        buttonItems: _expandedButtonItems(editableTextState, controller),
      );
    }
    if (SystemContextMenu.isSupportedByField(editableTextState)) {
      return SystemContextMenu.editableText(editableTextState: editableTextState);
    }
    return AdaptiveTextSelectionToolbar.editableText(editableTextState: editableTextState);
  }

  /// Default builder for the Cupertino field.
  static Widget cupertino(BuildContext context, EditableTextState editableTextState) {
    final MentionTagTextEditingController? controller = _mentionController(editableTextState);
    if (controller != null && controller.selectionContainsMention) {
      if (SystemContextMenu.isSupportedByField(editableTextState)) {
        return _systemMenu(context, editableTextState, controller);
      }
      return CupertinoAdaptiveTextSelectionToolbar.buttonItems(
        anchors: editableTextState.contextMenuAnchors,
        buttonItems: _expandedButtonItems(editableTextState, controller),
      );
    }
    if (SystemContextMenu.isSupportedByField(editableTextState)) {
      return SystemContextMenu.editableText(editableTextState: editableTextState);
    }
    return CupertinoAdaptiveTextSelectionToolbar.editableText(editableTextState: editableTextState);
  }

  static MentionTagTextEditingController? _mentionController(EditableTextState editableTextState) {
    final TextEditingController controller = editableTextState.widget.controller;
    return controller is MentionTagTextEditingController ? controller : null;
  }

  /// The native system context menu with copy / cut swapped for
  /// mention-expanding custom items. All other items (paste, select all,
  /// Look Up, share, Live Text) stay native.
  static Widget _systemMenu(BuildContext context, EditableTextState editableTextState, MentionTagTextEditingController controller) {
    // The custom buttons need explicit titles; the framework localizations
    // carry the same "Copy" / "Cut" strings the Flutter toolbar shows.
    final MaterialLocalizations? material = Localizations.of<MaterialLocalizations>(context, MaterialLocalizations);
    final CupertinoLocalizations? cupertino = Localizations.of<CupertinoLocalizations>(context, CupertinoLocalizations);
    final String copyTitle = material?.copyButtonLabel ?? cupertino?.copyButtonLabel ?? 'Copy';
    final String cutTitle = material?.cutButtonLabel ?? cupertino?.cutButtonLabel ?? 'Cut';

    final List<IOSSystemContextMenuItem> items = SystemContextMenu.getDefaultItems(editableTextState).map((item) {
      return switch (item) {
        IOSSystemContextMenuItemCopy() => IOSSystemContextMenuItemCustom(
            title: copyTitle,
            onPressed: () => _copyExpanded(editableTextState, controller),
          ),
        IOSSystemContextMenuItemCut() => IOSSystemContextMenuItemCustom(
            title: cutTitle,
            onPressed: () => _cutExpanded(editableTextState, controller),
          ),
        _ => item,
      };
    }).toList();

    return SystemContextMenu.editableText(editableTextState: editableTextState, items: items);
  }

  /// The Flutter-drawn toolbar buttons with copy / cut handlers swapped. The
  /// labels and the button set stay the stock ones.
  static List<ContextMenuButtonItem> _expandedButtonItems(EditableTextState editableTextState, MentionTagTextEditingController controller) {
    return editableTextState.contextMenuButtonItems.map((item) {
      return switch (item.type) {
        ContextMenuButtonType.copy => ContextMenuButtonItem(
            type: ContextMenuButtonType.copy,
            label: item.label,
            onPressed: () => _copyExpanded(editableTextState, controller),
          ),
        ContextMenuButtonType.cut => ContextMenuButtonItem(
            type: ContextMenuButtonType.cut,
            label: item.label,
            onPressed: () => _cutExpanded(editableTextState, controller),
          ),
        _ => item,
      };
    }).toList();
  }

  /// Mirrors the toolbar behavior of EditableTextState.copySelection:
  /// clipboard, collapse the selection to its end, hide the menu.
  static void _copyExpanded(EditableTextState editableTextState, MentionTagTextEditingController controller) {
    final String expanded = controller.getSelectionText();
    Clipboard.setData(ClipboardData(text: expanded));
    final TextSelection selection = controller.selection;
    if (selection.isValid && !selection.isCollapsed) {
      controller.selection = TextSelection.collapsed(offset: selection.end);
    }
    editableTextState.hideToolbar(false);
  }

  /// Cut: clipboard gets the expanded text, then the controller removes the
  /// selected range atomically (text, mentions, caret at the cut start).
  static void _cutExpanded(EditableTextState editableTextState, MentionTagTextEditingController controller) {
    final String expanded = controller.getSelectionText(cut: true);
    Clipboard.setData(ClipboardData(text: expanded));
    editableTextState.hideToolbar(false);
  }
}
