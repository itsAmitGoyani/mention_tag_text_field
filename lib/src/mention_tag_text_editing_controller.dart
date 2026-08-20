import 'dart:math';

import 'package:flutter/material.dart';
import 'package:mention_tag_text_field/src/constants.dart';
import 'package:mention_tag_text_field/src/mention_tag_data.dart';
import 'package:mention_tag_text_field/src/mention_tag_decoration.dart';
import 'package:mention_tag_text_field/src/string_extensions.dart';

class MentionTagTextEditingController extends TextEditingController {
  MentionTagTextEditingController() {
    addListener(_updateCursorPostion);
  }

  @override
  void dispose() {
    removeListener(_updateCursorPostion);
    super.dispose();
  }

  void _updateCursorPostion() {
    _cursorPosition = selection.base.offset;
    if (_indexMentionEnd == null) return;
    if (_cursorPosition - _indexMentionEnd! == 1) {
      onChanged(super.text);
    } else if (_cursorPosition - _indexMentionEnd! != 1) {
      _updateOnMention(null);
    }
  }

  late int _cursorPosition;
  int? _indexMentionEnd;

  final List<MentionTagElement> _mentions = [];

  /// Get the list of data associated with you mentions, if no data was given the mention labels will be returned.
  List get mentions => List.from(_mentions.map((mention) => mention.data ?? mention.mention));

  /// Used to set initial text with mentions in it
  set setText(String newText) {
    text = newText;
  }

  /// Returns text with mentions in it
  String get getText {
    final List<MentionTagElement> tempList = List.from(_mentions);
    return super.text.replaceAllMapped(Constants.mentionEscape, (match) {
      // Orphan escape (external insertion, e.g. paste): drop it from the output
      // instead of crashing on an exhausted mention list.
      if (tempList.isEmpty) return '';
      final MentionTagElement removedMention = tempList.removeAt(0);
      final String mention = mentionTagDecoration.showMentionStartSymbol
          ? removedMention.mention
          : "${removedMention.mentionSymbol}${removedMention.mention}";
      return mention;
    });
  }

  /// True when the current selection covers at least one mention chip.
  ///
  /// The context menu builders use this to decide whether copy / cut must be
  /// replaced with mention-expanding versions (the raw buffer stores an
  /// invisible escape character per chip, so the system copy would put that
  /// character on the clipboard instead of the mention label).
  bool get selectionContainsMention {
    final TextSelection selection = this.selection;
    if (!selection.isValid || selection.isCollapsed) return false;
    final int start = selection.start.clamp(0, super.text.length);
    final int end = selection.end.clamp(0, super.text.length);
    return super.text.substring(start, end).contains(Constants.mentionEscape);
  }

  /// Returns selection text with mentions in it
  /// Used in conjunction with copy and cut
  String getSelectionText({bool cut = false}) {
    final selection = this.selection;

    final startIndex = max(selection.start, 0);
    final finalIndex = max(selection.end, 0);

    final beforeSelectionText = super.text.substring(0, startIndex);
    final beforeSectionMentionCount = beforeSelectionText.countChar(Constants.mentionEscape);

    final selectionText = super.text.substring(startIndex, finalIndex);
    final sectionMentionCount = selectionText.countChar(Constants.mentionEscape);

    // Clamp against the mention list: the buffer can transiently hold more
    // escape characters than mentions (e.g. pasted text before it is cleaned).
    final int mentionsFrom = min(beforeSectionMentionCount, _mentions.length);
    final tempList = _mentions.sublist(mentionsFrom);

    if (cut) {
      _mentions.removeRange(mentionsFrom, min(mentionsFrom + sectionMentionCount, _mentions.length));
      // Atomic update: text AND caret collapsed at the cut start. A plain text
      // assignment resets the selection to invalid, which breaks caret math in
      // value listeners (e.g. emoji bookkeeping in subclasses) and leaves the
      // field without a cursor position.
      value = TextEditingValue(
        text: super.text.replaceRange(startIndex, finalIndex, ''),
        selection: TextSelection.collapsed(offset: startIndex),
      );
      _temp = super.text;
    }

    return selectionText.replaceAllMapped(Constants.mentionEscape, (match) {
      if (tempList.isEmpty) return '';
      final MentionTagElement removedMention = tempList.removeAt(0);
      return mentionTagDecoration.showMentionStartSymbol
          ? removedMention.mention
          : "${removedMention.mentionSymbol}${removedMention.mention}";
    });
  }

  /// The mentions or tags will be removed automatically using backspaces in TextField.
  /// If you encounter a scenario where you need to remove a custom tag or mention on some action, you need to call remove and give it index of the mention or tag in _controller.mentions.
  ///
  /// Note: _controller.mentions is a custom getter, mentions removed from it won't be removed from TextField so you must call _controller.remove to remove mention or tag from both _controller and TextField.
  void remove({required int index}) {
    try {
      _mentions.removeAt(index);
      super.text = super.text.removeCharacterAtCount(Constants.mentionEscape, index + 1);
    } catch (e) {
      debugPrint(e.toString());
    }
  }

  late MentionTagDecoration mentionTagDecoration;
  void Function(String?)? onMention;

  set initialMentions(List<(String, Object?, Widget?)> value) {
    for (final mentionTuple in value) {
      if (!super.text.contains(mentionTuple.$1)) return;
      super.text = super.text.replaceFirst(mentionTuple.$1, Constants.mentionEscape);
      _temp = super.text;

      final mentionSymbol = mentionTuple.$1.checkMentionSymbol(mentionTagDecoration.mentionStart);
      if (mentionSymbol.isEmpty) throw 'No mention symbol with initialMention';

      final mention = mentionTagDecoration.showMentionStartSymbol
          ? mentionTuple.$1
          : mentionTuple.$1.removeMentionStart(mentionTagDecoration.mentionStart);

      _mentions.add(MentionTagElement(
          mentionSymbol: mentionSymbol, mention: mention, data: mentionTuple.$2, stylingWidget: mentionTuple.$3));
    }
  }

  String _temp = '';
  String? _mentionInput;

  /// Mention or Tag label, this label will be visible in the Text Field.
  ///
  /// The data associated with this mention. You can get this data using _controller.mentions property.
  /// If you do not pass any data, a list of the mention labels will be returned.
  /// If you skip some values, mentioned labels will be added in those places.
  void addMention({
    required String label,
    Object? data,
    Widget? stylingWidget,
  }) {
    final indexCursor = selection.base.offset;
    final mentionSymbol = _mentionInput!.first;

    final mention = mentionTagDecoration.showMentionStartSymbol ? "$mentionSymbol$label" : label;
    final MentionTagElement mentionTagElement =
        MentionTagElement(mentionSymbol: mentionSymbol, mention: mention, data: data, stylingWidget: stylingWidget);

    final textPart = super.text.substring(0, indexCursor);
    final indexPosition = textPart.countChar(Constants.mentionEscape);
    _mentions.insert(indexPosition, mentionTagElement);

    _replaceLastSubstringWithEscaping(indexCursor, _mentionInput!);
  }

  void _replaceLastSubstringWithEscaping(int indexCursor, String replacement) {
    try {
      _replaceLastSubstring(indexCursor, Constants.mentionEscape, allowDecrement: false);

      selection = TextSelection.collapsed(
          offset: indexCursor - replacement.length + (1 + mentionTagDecoration.mentionBreak.length));
    } catch (e) {
      debugPrint(e.toString());
    }
  }

  void _replaceLastSubstring(int indexCursor, String replacement, {bool allowDecrement = true}) {
    if (super.text.length == 1) {
      super.text = !allowDecrement
          ? "$replacement${mentionTagDecoration.mentionBreak}"
          : "$text$replacement${mentionTagDecoration.mentionBreak}";
      _temp = super.text;
      return;
    }

    var indexMentionStart = _getIndexFromMentionStart(indexCursor, super.text);
    indexMentionStart = indexCursor - indexMentionStart;

    super.text = super.text.replaceRange(!allowDecrement ? indexMentionStart - 1 : indexMentionStart, indexCursor,
        "$replacement${mentionTagDecoration.mentionBreak}");

    _temp = super.text;
  }

  int _getIndexFromMentionStart(int indexCursor, String value) {
    final mentionStartPattern = RegExp(mentionTagDecoration.mentionStart.join('|'));
    var indexMentionStart = value.substring(0, indexCursor).reversed.indexOf(mentionStartPattern);
    return indexMentionStart;
  }

  bool _isMentionEmbeddedOrDistinct(String value, int indexMentionStart) {
    final indexMentionStartSymbol = indexMentionStart - 1;
    if (indexMentionStartSymbol == 0) return true;
    if (mentionTagDecoration.allowEmbedding) return true;
    if (value[indexMentionStartSymbol - 1] == '\n') return true;
    if (value[indexMentionStartSymbol - 1] == Constants.mentionEscape) {
      return true;
    }
    if (value[indexMentionStartSymbol - 1] == ' ') return true;
    return false;
  }

  String? _getMention(String value) {
    final indexCursor = selection.base.offset;

    final indexMentionFromStart = _getIndexFromMentionStart(indexCursor, value);

    if (mentionTagDecoration.maxWords != null) {
      final indexMentionEnd = value.substring(0, indexCursor).reversed.indexOfNthSpace(mentionTagDecoration.maxWords!);

      if (indexMentionEnd != -1 && indexMentionEnd < indexMentionFromStart) {
        return null;
      }
    }

    if (indexMentionFromStart != -1) {
      final indexMentionStart = indexCursor - indexMentionFromStart;
      _indexMentionEnd = indexCursor - 1;

      if (value.length == 1) return value.first;

      if (!_isMentionEmbeddedOrDistinct(value, indexMentionStart)) return null;

      if (indexMentionStart != -1 && indexMentionStart >= 0 && indexMentionStart <= indexCursor) {
        return value.substring(indexMentionStart - 1, indexCursor);
      }
    }
    return null;
  }

  void _updateOnMention(String? mention) {
    onMention!(mention);
    _mentionInput = mention;
  }

  /// Removes mention escape characters that entered the text from outside
  /// [addMention] / [initialMentions]. The raw buffer holds the invisible
  /// escape character in place of every mention, so text copied out of the
  /// field carries it; pasting that text back would leave the buffer with more
  /// escape characters than [_mentions] entries, and every positional lookup
  /// ([buildTextSpan], [getText]) would crash on an exhausted list.
  ///
  /// Only the changed region (diff against [_temp]) is cleaned so existing
  /// mentions keep their positional mapping. Returns the current, possibly
  /// cleaned, text.
  String _stripExternalMentionEscapes() {
    final String current = super.text;
    int excess = current.countChar(Constants.mentionEscape) - _mentions.length;
    if (excess <= 0) return current;

    final String previous = _temp;
    int prefix = 0;
    final int maxCommon = min(current.length, previous.length);
    while (prefix < maxCommon && current[prefix] == previous[prefix]) {
      prefix++;
    }
    int suffix = 0;
    while (suffix < maxCommon - prefix && current[current.length - 1 - suffix] == previous[previous.length - 1 - suffix]) {
      suffix++;
    }
    int regionStart = prefix;
    int regionEnd = current.length - suffix;
    if (regionEnd <= regionStart) {
      // No inserted region found ([_temp] was stale): clean the whole text.
      regionStart = 0;
      regionEnd = current.length;
    }

    final int caret = selection.base.offset;
    int removedBeforeCaret = 0;
    final StringBuffer cleaned = StringBuffer(current.substring(0, regionStart));
    for (int i = regionStart; i < regionEnd; i++) {
      final String char = current[i];
      if (excess > 0 && char == Constants.mentionEscape) {
        excess--;
        if (caret >= 0 && i < caret) removedBeforeCaret++;
        continue;
      }
      cleaned.write(char);
    }
    cleaned.write(current.substring(regionEnd));

    final String result = cleaned.toString();
    if (result == current) return current;

    final int newOffset = caret < 0 ? result.length : (caret - removedBeforeCaret).clamp(0, result.length);
    value = TextEditingValue(
      text: result,
      selection: TextSelection.collapsed(offset: newOffset),
    );
    return result;
  }

  void onChanged(String value) async {
    // Source of truth is the controller text: it may have just been cleaned,
    // and the [value] the TextField hands over predates listener updates.
    value = _stripExternalMentionEscapes();
    if (onMention == null) {
      _temp = value;
      return;
    }
    _indexMentionEnd = null;
    String? mention = _getMention(value);
    _updateOnMention(mention);

    if (value.length < _temp.length) {
      _updadeMentions(value);
    }

    _temp = value;
  }

  void _checkAndUpdateOnMention(
    String value,
    int mentionsCountTillCursor,
    int indexCursor,
  ) {
    if (_temp.length - value.length != 1) return;
    if (mentionsCountTillCursor < 1) return;

    var indexMentionEscape = value.substring(0, indexCursor).reversed.indexOf(Constants.mentionEscape);
    indexMentionEscape = indexCursor - indexMentionEscape - 1;
    final isCursorAtMention = (indexCursor - indexMentionEscape) == 1;
    if (isCursorAtMention) {
      final MentionTagElement cursorMention = _mentions[mentionsCountTillCursor - 1];
      final mentionText = mentionTagDecoration.showMentionStartSymbol
          ? cursorMention.mention
          : "${cursorMention.mentionSymbol}${cursorMention.mention}";
      _updateOnMention(mentionText);
    }
  }

  void _updadeMentions(String value) {
    try {
      final indexCursor = selection.base.offset;

      final mentionsCount = value.countChar(Constants.mentionEscape);
      final textPart = super.text.substring(0, indexCursor);
      final mentionsCountTillCursor = textPart.countChar(Constants.mentionEscape);

      _checkAndUpdateOnMention(value, mentionsCountTillCursor, indexCursor);
      if (mentionsCount == _mentions.length) return;

      final MentionTagElement removedMention = _mentions.removeAt(mentionsCountTillCursor);

      if (mentionTagDecoration.allowDecrement && _temp.length - value.length == 1) {
        String replacementText = removedMention.mention.substring(0, removedMention.mention.length - 1);

        replacementText = mentionTagDecoration.showMentionStartSymbol
            ? replacementText
            : "${removedMention.mentionSymbol}$replacementText";

        super.text = super.text.replaceRange(indexCursor, indexCursor, replacementText);

        final offset = mentionTagDecoration.showMentionStartSymbol
            ? indexCursor + removedMention.mention.length - 1
            : indexCursor + removedMention.mention.length;
        selection = TextSelection.collapsed(offset: offset);
        _updateOnMention(replacementText);
      }
    } catch (e) {
      debugPrint(e.toString());
    }
  }

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final regexp = RegExp('(?=${Constants.mentionEscape})|(?<=${Constants.mentionEscape})');
    final res = super.text.split(regexp);
    final List tempList = List.from(_mentions);

    return TextSpan(
      style: style,
      children: res.map((e) {
        if (e == Constants.mentionEscape) {
          if (tempList.isEmpty) {
            // Orphan escape (external insertion, e.g. paste, not yet cleaned):
            // render an empty one-slot box so the span length still matches the
            // buffer and the caret math stays intact, instead of crashing on an
            // exhausted mention list.
            return const WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: SizedBox.shrink(),
            );
          }
          final mention = tempList.removeAt(0);

          return WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: mention.stylingWidget ??
                Text(
                  mention.mention,
                  style: mentionTagDecoration.mentionTextStyle,
                ),
          );
        }
        return TextSpan(text: e, style: style);
      }).toList(),
    );
  }
}
