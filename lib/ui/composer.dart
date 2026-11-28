import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import 'theme.dart';

/// Message input. Enter sends on desktop; Shift+Enter adds a new line.
class Composer extends StatefulWidget {
  const Composer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.strings,
    required this.busy,
    required this.onSend,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final Strings strings;
  final bool busy;
  final VoidCallback onSend;

  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_rebuild);
    widget.focusNode.addListener(_onFocus);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_rebuild);
    widget.focusNode.removeListener(_onFocus);
    super.dispose();
  }

  void _rebuild() => setState(() {});
  void _onFocus() => setState(() => _focused = widget.focusNode.hasFocus);

  @override
  Widget build(BuildContext context) {
    final canSend = !widget.busy && widget.controller.text.trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
              decoration: BoxDecoration(
                color: Tokens.surface,
                borderRadius: BorderRadius.circular(Tokens.rLg + 2),
                border: Border.all(
                    color: _focused ? Tokens.accent.withValues(alpha: 0.55) : Tokens.border),
                boxShadow: _focused
                    ? [BoxShadow(color: Tokens.accent.withValues(alpha: 0.08), blurRadius: 18)]
                    : null,
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: CallbackShortcuts(
                    bindings: {
                      const SingleActivator(LogicalKeyboardKey.enter): () {
                        if (canSend) widget.onSend();
                      },
                    },
                    child: TextField(
                      controller: widget.controller,
                      focusNode: widget.focusNode,
                      minLines: 1,
                      maxLines: 6,
                      enabled: !widget.busy,
                      textInputAction: TextInputAction.newline,
                      style: const TextStyle(fontSize: 15, height: 1.45),
                      decoration: InputDecoration(
                        hintText: widget.strings.inputHint,
                        filled: false,
                        isDense: true,
                        contentPadding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Tooltip(
                  message: widget.strings.send,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: canSend ? Tokens.accent : Tokens.surfaceHigh,
                      borderRadius: BorderRadius.circular(Tokens.rMd),
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(Tokens.rMd),
                        onTap: canSend ? widget.onSend : null,
                        child: widget.busy
                            ? const Padding(
                                padding: EdgeInsets.all(11),
                                child: CircularProgressIndicator(strokeWidth: 2, color: Tokens.textMuted),
                              )
                            : Icon(Icons.arrow_upward_rounded,
                                size: 19,
                                color: canSend ? const Color(0xFF04201C) : Tokens.textFaint),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 8),
            Text(
              widget.strings.disclaimer,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: Tokens.textFaint, height: 1.35),
            ),
          ]),
        ),
      ),
    );
  }
}
