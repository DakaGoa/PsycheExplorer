/// UI strings for English, Serbian (Latin) and Serbian (Cyrillic).
///
/// Serbian Cyrillic is produced from the Latin strings by transliteration,
/// so only two dictionaries have to be maintained.
library;

enum AppLang { en, srLatn, srCyrl }

extension AppLangX on AppLang {
  String get label => switch (this) {
        AppLang.en => 'English',
        AppLang.srLatn => 'Srpski (latinica)',
        AppLang.srCyrl => 'Српски (ћирилица)',
      };

  String get short => switch (this) {
        AppLang.en => 'EN',
        AppLang.srLatn => 'SR',
        AppLang.srCyrl => 'СР',
      };

  bool get isSerbian => this != AppLang.en;

  /// Instruction appended to the model's system prompt.
  String get modelInstruction => switch (this) {
        AppLang.en => 'Respond in English.',
        AppLang.srLatn =>
          'Always respond in Serbian written in the Latin script (latinica), '
              'whatever language the sources are in. Keep study titles in their '
              'original language.',
        AppLang.srCyrl =>
          'Always respond in Serbian written in the Cyrillic script (ћирилица), '
              'whatever language the sources are in. Keep study titles in their '
              'original language.',
      };
}

class Strings {
  const Strings(this.lang);
  final AppLang lang;

  String _t(String key) {
    final dict = lang == AppLang.en ? _en : _sr;
    final value = dict[key] ?? _en[key] ?? key;
    return lang == AppLang.srCyrl ? latinToCyrillic(value) : value;
  }

  String get appTitle => 'PsycheExplorer';
  String get tagline => _t('tagline');
  String get inputHint => _t('inputHint');
  String get emptyTitle => _t('emptyTitle');
  String get emptyBody => _t('emptyBody');
  String get statusThinking => _t('statusThinking');
  String statusSearchLit(String q) => _t('statusSearchLit').replaceAll('{q}', q);
  String statusSearchTrials(String q) =>
      _t('statusSearchTrials').replaceAll('{q}', q);
  String get statusComposing => _t('statusComposing');
  String get statusSpeaking => _t('statusSpeaking');
  String get sources => _t('sources');
  String get settings => _t('settings');
  String get apiKey => _t('apiKey');
  String get apiKeyHelp => _t('apiKeyHelp');
  String get baseUrl => _t('baseUrl');
  String get save => _t('save');
  String get cancel => _t('cancel');
  String get needKey => _t('needKey');
  String get openSettings => _t('openSettings');
  String get voiceOn => _t('voiceOn');
  String get voiceOff => _t('voiceOff');
  String get language => _t('language');
  String get newChat => _t('newChat');
  String get disclaimer => _t('disclaimer');
  String get errAuth => _t('errAuth');
  String get errRate => _t('errRate');
  String get errNetwork => _t('errNetwork');
  String errGeneric(String e) => _t('errGeneric').replaceAll('{e}', e);
  String get refusal => _t('refusal');
  String get replay => _t('replay');
  String get stop => _t('stop');
  String get poweredBy => _t('poweredBy');
  String get send => _t('send');
  List<String> get starters => [
        for (var i = 1; i <= 4; i++) _t('starter$i'),
      ];
  List<String> get starterTopics => [
        for (var i = 1; i <= 4; i++) _t('topic$i'),
      ];
  String get heroTitle => _t('heroTitle');
  String get heroBody => _t('heroBody');
  String get scope => _t('scope');
  String get statusSearchWeb => _t('statusSearchWeb');
  String get statusReady => _t('statusReady');
  String researchedN(int n) => _t('researchedN').replaceAll('{n}', '$n');
  String get researching => _t('researching');
  String get copy => _t('copy');
  String get copied => _t('copied');
  String get voice => _t('voice');
  String get voiceHelp => _t('voiceHelp');
  String get connection => _t('connection');
  String get preferences => _t('preferences');
  String get liveSources => _t('liveSources');
  String get you => _t('you');
  String get kindPaper => _t('kindPaper');
  String get kindPreprint => _t('kindPreprint');
  String get kindReview => _t('kindReview');
  String get kindTrial => _t('kindTrial');
  String get kindWeb => _t('kindWeb');
  String get stepLit => _t('stepLit');
  String get stepTrials => _t('stepTrials');
  String get stepWeb => _t('stepWeb');
  String get stepWriting => _t('stepWriting');
  String get keySet => _t('keySet');
  String get keyMissing => _t('keyMissing');
  String get testConnection => _t('testConnection');
  String get testing => _t('testing');
  String get connectionOk => _t('connectionOk');
  String get resetUrl => _t('resetUrl');
  String get openRouterKey => _t('openRouterKey');
  String get model => _t('model');
  String get browseModels => _t('browseModels');
  String get searchModels => _t('searchModels');
  String get openRouterNote => _t('openRouterNote');
  String get customBaseUrl => _t('customBaseUrl');
  String get customKey => _t('customKey');
  String get customNote => _t('customNote');
  String get googleSignIn => _t('googleSignIn');
  String get googleSignOut => _t('googleSignOut');
  String get googleWaiting => _t('googleWaiting');
  String get googleConnected => _t('googleConnected');
  String get googleNotConnected => _t('googleNotConnected');
  String get googleNote => _t('googleNote');
  String get googleSetup => _t('googleSetup');
  String get googleSetupHelp => _t('googleSetupHelp');
  String get googleNeedsSetup => _t('googleNeedsSetup');
  String get googleClientId => _t('googleClientId');
  String get googleClientSecret => _t('googleClientSecret');
  String get googleProject => _t('googleProject');
  String get geminiKey => _t('geminiKey');
  String get getGeminiKey => _t('getGeminiKey');
  String get orSignIn => _t('orSignIn');
  String get deleteData => _t('deleteData');
  String get deleteDataHelp => _t('deleteDataHelp');
  String get deleteConfirmTitle => _t('deleteConfirmTitle');
  String get deleteConfirm => _t('deleteConfirm');
  String get deleted => _t('deleted');
  String get privacyPolicy => _t('privacyPolicy');
  String get close => _t('close');
  String get consentTitle => _t('consentTitle');
  String consentBody(String provider) => _t('consentBody').replaceAll('{p}', provider);
  String get consentAgree => _t('consentAgree');

  static const _en = <String, String>{
    'tagline': 'Evidence-based AI for psychedelics, mental health & spirituality',
    'inputHint': 'Ask about the research…',
    'emptyTitle': 'Ask the molecule',
    'emptyBody':
        'Every answer is built from peer-reviewed studies and clinical trials '
            'retrieved live from Europe PMC, PubMed and ClinicalTrials.gov — '
            'with sources you can open.',
    'statusThinking': 'Thinking…',
    'statusSearchLit': 'Searching literature: “{q}”',
    'statusSearchTrials': 'Searching clinical trials: “{q}”',
    'statusComposing': 'Reading the studies…',
    'statusSpeaking': 'Speaking',
    'sources': 'Sources',
    'settings': 'Settings',
    'apiKey': 'Anthropic API key',
    'apiKeyHelp': 'Stored only in this device’s secure storage.',
    'baseUrl': 'API base URL (optional proxy)',
    'save': 'Save',
    'cancel': 'Cancel',
    'needKey': 'Add an Anthropic or OpenRouter API key in Settings to start.',
    'openSettings': 'Open settings',
    'voiceOn': 'Voice on',
    'voiceOff': 'Voice off',
    'language': 'Language',
    'newChat': 'New conversation',
    'disclaimer':
        'Research summaries for education — not medical advice. '
            'In crisis, contact your local emergency services.',
    'errAuth': 'The API key was rejected. Check it in Settings.',
    'errRate': 'Too many requests right now. Please try again in a moment.',
    'errNetwork':
        'Could not reach the research services. Check your internet connection.',
    'errGeneric': 'Something went wrong: {e}',
    'refusal': 'I can’t help with that request.',
    'replay': 'Read aloud',
    'stop': 'Stop',
    'send': 'Send',
    'poweredBy': 'Europe PMC · PubMed · ClinicalTrials.gov · peer-reviewed journals',
    'starter1': 'What do clinical trials show about psilocybin for depression?',
    'starter2': 'How does MDMA-assisted therapy work for PTSD?',
    'starter3': 'What happens in the brain during meditation?',
    'starter4': 'Are mystical experiences linked to therapeutic outcomes?',
    'topic1': 'Psychedelic therapy',
    'topic2': 'Trauma & PTSD',
    'topic3': 'Neuroscience',
    'topic4': 'Spirituality',
    'heroTitle': 'Ask the evidence.',
    'heroBody':
        'Answers grounded in peer-reviewed studies and registered clinical '
            'trials — retrieved live and cited sentence by sentence.',
    'scope': 'Psychedelics · Mental health · Spirituality',
    'statusSearchWeb': 'Searching scholarly sources…',
    'statusReady': 'Ready',
    'researchedN': 'Researched · {n} searches',
    'researching': 'Researching',
    'copy': 'Copy',
    'copied': 'Copied to clipboard',
    'voice': 'Read answers aloud',
    'voiceHelp': 'The molecular head speaks each answer.',
    'connection': 'Connection',
    'preferences': 'Preferences',
    'liveSources': 'Live sources',
    'you': 'You',
    'kindPaper': 'Study',
    'kindPreprint': 'Preprint',
    'kindReview': 'Review',
    'kindTrial': 'Trial',
    'kindWeb': 'Web',
    'stepLit': 'Literature',
    'stepTrials': 'Trial registry',
    'stepWeb': 'Scholarly web',
    'stepWriting': 'Writing the answer',
    'keySet': 'API key saved',
    'keyMissing': 'No API key yet',
    'testConnection': 'Test connection',
    'testing': 'Testing…',
    'connectionOk': 'Connected — the key, URL and model all work.',
    'resetUrl': 'Reset to default',
    'openRouterKey': 'OpenRouter API key',
    'model': 'Model',
    'browseModels': 'Browse models',
    'searchModels': 'Search tool-capable models',
    'openRouterNote':
        'With OpenRouter, answers are researched in Europe PMC and ClinicalTrials.gov. '
            'The extra search of scholarly websites works only with Anthropic.',
    'customBaseUrl': 'API base URL (OpenAI-compatible)',
    'customKey': 'API key for this service',
    'customNote':
        'Any gateway that speaks the OpenAI chat-completions format with tool calling. '
            'Answers are researched in Europe PMC and ClinicalTrials.gov. Your questions and '
            'key are sent to this service, so use only one you trust.',
    'googleSignIn': 'Sign in with Google',
    'googleSignOut': 'Sign out',
    'googleWaiting': 'Finish signing in in your browser…',
    'googleConnected': 'Connected to Google',
    'googleNotConnected': 'Not signed in',
    'googleNote':
        'Uses Gemini with your Google account — no API key. Answers are researched in '
            'Europe PMC and ClinicalTrials.gov.',
    'googleSetup': 'Google Cloud setup (one-time)',
    'googleSetupHelp':
        'In Google Cloud: enable the Gemini API, set up the Google Auth platform with your account '
            'as a test user, and create an OAuth client of type "Desktop app". Paste its client ID '
            'and secret and your project ID here.',
    'googleNeedsSetup': 'Finish the one-time Google Cloud setup below first.',
    'googleClientId': 'OAuth client ID',
    'googleClientSecret': 'OAuth client secret',
    'googleProject': 'Google Cloud project ID',
    'geminiKey': 'Gemini API key (free, from Google AI Studio)',
    'getGeminiKey': 'Get a free key in Google AI Studio',
    'orSignIn': 'or sign in with Google',
    'deleteData': 'Delete account data',
    'deleteDataHelp':
        'Signs you out of Google and permanently erases every API key, sign-in, setting and '
            'this conversation from this device. PsycheExplorer keeps no data on any server.',
    'deleteConfirmTitle': 'Delete all account data?',
    'deleteConfirm': 'Delete',
    'deleted': 'All account data was deleted.',
    'privacyPolicy': 'Privacy policy',
    'close': 'Close',
    'consentTitle': 'Before your first question',
    'consentBody':
        'To answer, PsycheExplorer sends your question and this conversation to {p}, the AI '
            'provider you chose, and short search terms to Europe PMC and ClinicalTrials.gov. '
            'Nothing is stored on any PsycheExplorer server. Answers are educational, not medical advice.',
    'consentAgree': 'Agree and ask',
  };

  static const _sr = <String, String>{
    'tagline': 'AI zasnovan na dokazima: psihodelici, mentalno zdravlje i duhovnost',
    'inputHint': 'Pitajte o istraživanjima…',
    'emptyTitle': 'Pitajte molekul',
    'emptyBody':
        'Svaki odgovor nastaje iz recenziranih studija i kliničkih ispitivanja '
            'koja se uživo preuzimaju sa Europe PMC, PubMed i ClinicalTrials.gov — '
            'uz izvore koje možete otvoriti.',
    'statusThinking': 'Razmišljam…',
    'statusSearchLit': 'Pretražujem literaturu: „{q}”',
    'statusSearchTrials': 'Pretražujem klinička ispitivanja: „{q}”',
    'statusComposing': 'Čitam studije…',
    'statusSpeaking': 'Govorim',
    'sources': 'Izvori',
    'settings': 'Podešavanja',
    'apiKey': 'Anthropic API ključ',
    'apiKeyHelp': 'Čuva se samo u bezbednom skladištu ovog uređaja.',
    'baseUrl': 'Osnovni URL za API (opcioni proksi)',
    'save': 'Sačuvaj',
    'cancel': 'Otkaži',
    'needKey': 'Dodajte Anthropic ili OpenRouter API ključ u podešavanjima da biste počeli.',
    'openSettings': 'Otvori podešavanja',
    'voiceOn': 'Glas uključen',
    'voiceOff': 'Glas isključen',
    'language': 'Jezik',
    'newChat': 'Novi razgovor',
    'disclaimer':
        'Sažeci istraživanja u edukativne svrhe — nisu medicinski savet. '
            'U krizi se obratite lokalnoj hitnoj službi.',
    'errAuth': 'API ključ je odbijen. Proverite ga u podešavanjima.',
    'errRate': 'Trenutno ima previše zahteva. Pokušajte ponovo za trenutak.',
    'errNetwork': 'Servisi nisu dostupni. Proverite internet vezu.',
    'errGeneric': 'Došlo je do greške: {e}',
    'refusal': 'Ne mogu da pomognem sa tim zahtevom.',
    'replay': 'Pročitaj naglas',
    'stop': 'Zaustavi',
    'send': 'Pošalji',
    'poweredBy': 'Europe PMC · PubMed · ClinicalTrials.gov · recenzirani časopisi',
    'starter1': 'Šta klinička ispitivanja pokazuju o psilocibinu kod depresije?',
    'starter2': 'Kako funkcioniše terapija uz MDMA kod PTSP-a?',
    'starter3': 'Šta se dešava u mozgu tokom meditacije?',
    'starter4': 'Da li su mistična iskustva povezana sa ishodima terapije?',
    'topic1': 'Psihodelična terapija',
    'topic2': 'Trauma i PTSP',
    'topic3': 'Neuronauka',
    'topic4': 'Duhovnost',
    'heroTitle': 'Pitajte dokaze.',
    'heroBody':
        'Odgovori zasnovani na recenziranim studijama i registrovanim kliničkim '
            'ispitivanjima — preuzetim uživo i citiranim rečenicu po rečenicu.',
    'scope': 'Psihodelici · Mentalno zdravlje · Duhovnost',
    'statusSearchWeb': 'Pretražujem naučne izvore…',
    'statusReady': 'Spreman',
    'researchedN': 'Istraženo · pretraga: {n}',
    'researching': 'Istražujem',
    'copy': 'Kopiraj',
    'copied': 'Kopirano',
    'voice': 'Čitaj odgovore naglas',
    'voiceHelp': 'Molekularna glava izgovara svaki odgovor.',
    'connection': 'Veza',
    'preferences': 'Postavke',
    'liveSources': 'Izvori uživo',
    'you': 'Vi',
    'kindPaper': 'Studija',
    'kindPreprint': 'Preprint',
    'kindReview': 'Pregled',
    'kindTrial': 'Ispitivanje',
    'kindWeb': 'Veb',
    'stepLit': 'Literatura',
    'stepTrials': 'Registar ispitivanja',
    'stepWeb': 'Naučni veb',
    'stepWriting': 'Pišem odgovor',
    'keySet': 'API ključ je sačuvan',
    'keyMissing': 'API ključ još nije unet',
    'testConnection': 'Proveri vezu',
    'testing': 'Proveravam…',
    'connectionOk': 'Povezano — ključ, URL i model rade.',
    'resetUrl': 'Vrati podrazumevano',
    'openRouterKey': 'OpenRouter API ključ',
    'model': 'Model',
    'browseModels': 'Pregledaj modele',
    'searchModels': 'Pretraži modele sa alatima',
    'openRouterNote':
        'Sa OpenRouter-om odgovori se istražuju u Europe PMC i ClinicalTrials.gov. '
            'Dodatna pretraga naučnih sajtova radi samo sa Anthropic-om.',
    'customBaseUrl': 'Osnovni URL za API (kompatibilan sa OpenAI)',
    'customKey': 'API ključ za ovaj servis',
    'customNote':
        'Bilo koji gateway koji koristi OpenAI chat-completions format sa pozivanjem alata. '
            'Odgovori se istražuju u Europe PMC i ClinicalTrials.gov. Vaša pitanja i ključ '
            'šalju se ovom servisu, zato koristite samo onaj kome verujete.',
    'googleSignIn': 'Prijavi se preko Google naloga',
    'googleSignOut': 'Odjavi se',
    'googleWaiting': 'Završite prijavu u pregledaču…',
    'googleConnected': 'Povezano sa Google nalogom',
    'googleNotConnected': 'Niste prijavljeni',
    'googleNote':
        'Koristi Gemini preko vašeg Google naloga — bez API ključa. Odgovori se istražuju u '
            'Europe PMC i ClinicalTrials.gov.',
    'googleSetup': 'Google Cloud podešavanje (jednom)',
    'googleSetupHelp':
        'U Google Cloud-u: uključite Gemini API, podesite Google Auth platformu sa svojim nalogom '
            'kao test korisnikom i napravite OAuth klijent tipa „Desktop app”. Ovde nalepite njegov '
            'client ID, secret i ID projekta.',
    'googleNeedsSetup': 'Prvo završite jednokratno Google Cloud podešavanje ispod.',
    'googleClientId': 'OAuth client ID',
    'googleClientSecret': 'OAuth client secret',
    'googleProject': 'ID Google Cloud projekta',
    'geminiKey': 'Gemini API ključ (besplatan, iz Google AI Studio)',
    'getGeminiKey': 'Nabavite besplatan ključ u Google AI Studio',
    'orSignIn': 'ili se prijavite preko Google-a',
    'deleteData': 'Obriši podatke naloga',
    'deleteDataHelp':
        'Odjavljuje vas sa Google naloga i trajno briše sve API ključeve, prijave, podešavanja i '
            'ovaj razgovor sa ovog uređaja. PsycheExplorer ne čuva podatke ni na jednom serveru.',
    'deleteConfirmTitle': 'Obrisati sve podatke naloga?',
    'deleteConfirm': 'Obriši',
    'deleted': 'Svi podaci naloga su obrisani.',
    'privacyPolicy': 'Politika privatnosti',
    'close': 'Zatvori',
    'consentTitle': 'Pre vašeg prvog pitanja',
    'consentBody':
        'Da bi odgovorio, PsycheExplorer šalje vaše pitanje i ovaj razgovor provajderu {p} koji '
            'ste izabrali, a kratke pojmove za pretragu servisima Europe PMC i ClinicalTrials.gov. '
            'Ništa se ne čuva ni na jednom PsycheExplorer serveru. Odgovori su edukativni, nisu medicinski savet.',
    'consentAgree': 'Prihvatam i pitam',
  };
}

// ---------------------------------------------------------------------------
// Serbian transliteration
// ---------------------------------------------------------------------------

/// Names that must stay in Latin script inside Cyrillic text.
final RegExp _protected = RegExp(
  r'(https?://\S+|Europe PMC|PubMed|ClinicalTrials\.gov|OpenRouter|Anthropic|Claude|PsycheExplorer|Google|Gemini|'
  r'Android Keystore|iOS Keychain|Windows Credential Manager|EMBL-EBI|API|URL|AI)',
);

const _latDigraphs = <String, String>{
  'Lj': 'Љ', 'LJ': 'Љ', 'lj': 'љ',
  'Nj': 'Њ', 'NJ': 'Њ', 'nj': 'њ',
  'Dž': 'Џ', 'DŽ': 'Џ', 'dž': 'џ',
};

const _latSingles = <String, String>{
  'A': 'А', 'B': 'Б', 'C': 'Ц', 'Č': 'Ч', 'Ć': 'Ћ', 'D': 'Д', 'Đ': 'Ђ',
  'E': 'Е', 'F': 'Ф', 'G': 'Г', 'H': 'Х', 'I': 'И', 'J': 'Ј', 'K': 'К',
  'L': 'Л', 'M': 'М', 'N': 'Н', 'O': 'О', 'P': 'П', 'R': 'Р', 'S': 'С',
  'Š': 'Ш', 'T': 'Т', 'U': 'У', 'V': 'В', 'Z': 'З', 'Ž': 'Ж',
  'a': 'а', 'b': 'б', 'c': 'ц', 'č': 'ч', 'ć': 'ћ', 'd': 'д', 'đ': 'ђ',
  'e': 'е', 'f': 'ф', 'g': 'г', 'h': 'х', 'i': 'и', 'j': 'ј', 'k': 'к',
  'l': 'л', 'm': 'м', 'n': 'н', 'o': 'о', 'p': 'п', 'r': 'р', 's': 'с',
  'š': 'ш', 't': 'т', 'u': 'у', 'v': 'в', 'z': 'з', 'ž': 'ж',
};

String _latChunkToCyr(String s) {
  final out = StringBuffer();
  var i = 0;
  while (i < s.length) {
    if (i + 1 < s.length) {
      final two = s.substring(i, i + 2);
      final d = _latDigraphs[two];
      if (d != null) {
        out.write(d);
        i += 2;
        continue;
      }
    }
    final ch = s[i];
    out.write(_latSingles[ch] ?? ch);
    i++;
  }
  return out.toString();
}

/// Converts Serbian Latin text to Serbian Cyrillic, leaving URLs and
/// brand names untouched.
String latinToCyrillic(String input) {
  final out = StringBuffer();
  var last = 0;
  for (final m in _protected.allMatches(input)) {
    out.write(_latChunkToCyr(input.substring(last, m.start)));
    out.write(m.group(0));
    last = m.end;
  }
  out.write(_latChunkToCyr(input.substring(last)));
  return out.toString();
}

final Map<String, String> _cyrToLat = () {
  final map = <String, String>{};
  _latSingles.forEach((lat, cyr) => map[cyr] = lat);
  map['Љ'] = 'Lj';
  map['љ'] = 'lj';
  map['Њ'] = 'Nj';
  map['њ'] = 'nj';
  map['Џ'] = 'Dž';
  map['џ'] = 'dž';
  return map;
}();

/// Converts Serbian Cyrillic text to Latin (used to feed text-to-speech
/// voices that only read Latin script).
String cyrillicToLatin(String input) {
  final out = StringBuffer();
  for (final rune in input.runes) {
    final ch = String.fromCharCode(rune);
    out.write(_cyrToLat[ch] ?? ch);
  }
  return out.toString();
}
