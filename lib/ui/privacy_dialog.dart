import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import 'message_view.dart';

/// Shows the bundled privacy policy (PRIVACY.md / PRIVACY.sr.md).
Future<void> showPrivacyPolicy(BuildContext context, AppLang lang) async {
  var text = await rootBundle.loadString(lang.isSerbian ? 'PRIVACY.sr.md' : 'PRIVACY.md');
  if (lang == AppLang.srCyrl) text = latinToCyrillic(text);
  // Headings become bold lines for the answer renderer.
  text = text.replaceAllMapped(RegExp(r'^#+\s*(.+)$', multiLine: true), (m) => '**${m[1]}**');
  if (!context.mounted) return;
  final s = Strings(lang);
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(child: RichAnswer(text: text)),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.close))],
    ),
  );
}
