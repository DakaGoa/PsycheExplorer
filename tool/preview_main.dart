// Preview-only entry point: seeds a sample conversation so the chat UI can
// be checked visually without an API key. Not part of the shipped app.
// Build: flutter build web -t tool/preview_main.dart --dart-define=ANTHROPIC_API_KEY=preview
import 'package:material_ui/material_ui.dart';
import 'package:psyche_explorer/head/head_controller.dart';
import 'package:psyche_explorer/l10n/strings.dart';
import 'package:psyche_explorer/main.dart';
import 'package:psyche_explorer/services/research_agent.dart';
import 'package:psyche_explorer/services/settings_store.dart';
import 'package:psyche_explorer/state/chat_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await SettingsStore.load();
  await settings.setLang(AppLang.en);
  final head = HeadController();
  final chat = ChatController(settings: settings, head: head);

  chat.messages.addAll([
    ChatMessage(Sender.user, 'What do clinical trials show about psilocybin for depression?'),
    ChatMessage(
      Sender.assistant,
      'Randomized trials suggest psilocybin, given with psychological support, can produce '
      'rapid and sometimes sustained reductions in depressive symptoms.\n\n'
      '- In a phase 2 trial of 233 people with **treatment-resistant depression**, a single 25 mg '
      'dose reduced scores more than 1 mg at week 3, though adverse events such as headache and '
      'nausea were common [S1].\n'
      '- A head-to-head trial against escitalopram in 59 patients found no significant '
      'difference on the primary outcome, with secondary measures favoring psilocybin [S2].\n'
      '- An earlier small randomized trial reported large effects in major depression [S3].\n\n'
      'Samples are small and blinding is difficult, so larger, longer trials are still needed.',
      steps: const [
        AgentStep(AgentStepKind.literature, 'psilocybin AND depression AND randomized'),
        AgentStep(AgentStepKind.literature, 'psilocybin "treatment-resistant depression" phase 2'),
        AgentStep(AgentStepKind.trials, 'psilocybin depression'),
      ],
      sources: const [
        SourceRef(
            label: 'S1',
            title: 'Single-Dose Psilocybin for a Treatment-Resistant Episode of Major Depression',
            url: 'https://pubmed.ncbi.nlm.nih.gov/36322843/',
            detail: 'Goodwin GM, Aaronson ST, Alvarez O et al. · N Engl J Med',
            year: '2022',
            kind: SourceKind.paper),
        SourceRef(
            label: 'S2',
            title: 'Trial of Psilocybin versus Escitalopram for Depression',
            url: 'https://pubmed.ncbi.nlm.nih.gov/33852780/',
            detail: 'Carhart-Harris R, Giribaldi B, Watts R et al. · N Engl J Med',
            year: '2021',
            kind: SourceKind.paper),
        SourceRef(
            label: 'S3',
            title: 'Effects of Psilocybin-Assisted Therapy on Major Depressive Disorder',
            url: 'https://pubmed.ncbi.nlm.nih.gov/33146667/',
            detail: 'Davis AK, Barrett FS, May DG et al. · JAMA Psychiatry',
            year: '2021',
            kind: SourceKind.paper),
      ],
    ),
    ChatMessage(Sender.user, 'How does MDMA-assisted therapy work for PTSD?'),
  ]);
  chat.busy = true;
  chat.phase = AgentStepKind.literature;
  chat.liveSteps.addAll(const [
    AgentStep(AgentStepKind.literature, 'MDMA-assisted therapy PTSD randomized'),
    AgentStep(AgentStepKind.trials, 'MDMA PTSD phase 3'),
  ]);
  head.mood = HeadMood.thinking;

  runApp(PsycheExplorerApp(settings: settings, chat: chat, head: head));
}
