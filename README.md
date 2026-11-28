<p align="center">
  <img src="docs/icon-1024.png" width="120" alt="PsycheExplorer logo">
</p>

<h1 align="center">PsycheExplorer</h1>

<p align="center">
  An evidence-based AI research assistant for <b>psychedelics, mental health and spirituality</b>,<br>
  with a 3D talking head made of molecules. Free and open source. English and Serbian.
</p>

<p align="center">
  <a href="https://github.com/DakaGoa/PsycheExplorer/releases/latest"><b>⬇ Download</b></a> ·
  <a href="PRIVACY.md">Privacy</a> ·
  <a href="#build-from-source">Build from source</a>
</p>

<p align="center">
  <img src="docs/head-thinking.png" width="420" alt="The molecular head while thinking: signals firing along its bonds">
</p>

## What it does

- **Real research only.** Every answer is built from studies the app retrieves live, with nothing taken from the AI's memory:
  - peer-reviewed papers and preprints from [Europe PMC](https://europepmc.org), which covers all of PubMed,
  - registered clinical trials from [ClinicalTrials.gov](https://clinicaltrials.gov).

  Claims are cited inline (`S1`, `S2`…) and every source opens with a tap.
- **On topic.** It discusses only psychedelic science, mental health, and the scientific study of spirituality (meditation, mystical experience, consciousness), and politely declines anything else.
- **Shows its work.** You can watch each search as it happens, and every answer lists the searches that produced it.
- **A molecular talking head.**
  - About 900 atoms bonded into a sculpted face, with aromatic-ring eyes and carbon-chain lips.
  - It reads answers aloud with lip sync, blinks, glances around, and moves its brows.
  - Signals fire along its bonds like neurons: calm when idle, a storm while it thinks.
- **Languages:** English, Srpski (latinica) and Српски (ћирилица), for both the interface and the answers.
- **Your choice of AI:**

| Provider | What you need |
|---|---|
| Anthropic (Claude) | An Anthropic API key |
| OpenRouter | An OpenRouter key (Claude, Gemini, GPT and more) |
| Google Gemini | A **free** key from [Google AI Studio](https://aistudio.google.com/apikey), or Google sign-in |
| Custom gateway | Any OpenAI-compatible `/v1` endpoint |

Keys are stored only in your device's secure storage. The app has no servers, accounts, ads or tracking. See [PRIVACY.md](PRIVACY.md).

> Answers summarize published research for education. They are **not medical advice**. Intended for adults (18+).

## Install

Get the files from the [latest release](https://github.com/DakaGoa/PsycheExplorer/releases/latest).

| Platform | File | How |
|---|---|---|
| **Windows 10/11** | `…-Windows-Setup.exe` | Run the installer. No admin rights needed. Windows may warn about an unknown publisher, because the app isn't code-signed: choose **More info → Run anyway**. |
| Windows (portable) | `…-Windows-x64.zip` | Unzip anywhere and run `psyche_explorer.exe`. |
| **Android 7+** | `…-Android.zip` | Unzip and install `…-arm64.apk` on almost any modern phone (see `INSTALL.txt`). Allow installing from this source when asked. |
| **iOS / iPadOS** | `…-iOS-Xcode-project.zip` | Apple only allows iOS apps to be built and signed on a Mac with Xcode. The zip is the ready-to-build project; see `BUILD-ON-MAC.txt`. |

On first launch, open **Settings**, pick a provider and paste your key. The free Gemini key is the easiest way to start.

## Build from source

Requirements: [Flutter](https://docs.flutter.dev/get-started/install) (stable channel). Then, per platform:
- **Android:** the Android SDK and a JDK 17–21.
- **Windows:** Visual Studio with *Desktop development with C++*, plus the NuGet CLI (`winget install Microsoft.NuGet`), which the text-to-speech plugin needs.
- **iOS:** Xcode on macOS.

```bash
flutter pub get
flutter test
flutter run                                   # debug on a connected device
flutter build apk --release --split-per-abi   # Android
flutter build windows --release               # Windows
flutter build ipa                             # iOS (on a Mac)
```

You can preload a key for your own builds; never publish such a build:

```bash
flutter build apk --release --dart-define=OPENROUTER_API_KEY=sk-or-...
```

To produce all the release packages, including the Windows installer (needs [Inno Setup](https://jrsoftware.org/isinfo.php)), run `powershell -File tool\package_release.ps1` on Windows.

Notes:
- **Windows Developer Mode:** Flutter plugins need it on Windows (Settings → System → For developers).
- **Projects on a second drive:** if the project and the pub cache are on different Windows drives, Kotlin's incremental build fails, so `android/gradle.properties` sets `kotlin.incremental=false`.

## Project layout

```
lib/
  head/        molecular head: geometry (SDF + atoms), renderer, neural spikes, animation
  services/    research agent (Claude, OpenRouter, Gemini, custom), literature search, TTS, settings, Google sign-in
  state/       chat state
  ui/          screens, theme, settings, message views
  l10n/        English and Serbian (Latin/Cyrillic) strings
test/          unit and widget tests
tool/          icon generator, head renderer preview, release packaging
installer/     Windows installer script (Inno Setup)
```

## License

[MIT](LICENSE). Bundled fonts: [Inter](assets/fonts/Inter-OFL.txt) and [JetBrains Mono](assets/fonts/JetBrainsMono-OFL.txt), both under the SIL Open Font License.
