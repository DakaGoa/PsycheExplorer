import 'dart:convert';

import 'package:http/http.dart' as http;

/// A real, retrievable research record (paper, preprint or registered trial).
class ResearchRecord {
  const ResearchRecord({
    required this.title,
    required this.url,
    required this.origin,
    this.authors = '',
    this.venue = '',
    this.year = '',
    this.summary = '',
    this.kind = '',
    this.identifier = '',
  });

  final String title;
  final String url;

  /// 'Europe PMC' or 'ClinicalTrials.gov'.
  final String origin;
  final String authors;
  final String venue;
  final String year;
  final String summary;

  /// Publication type(s) or trial phase/status.
  final String kind;

  /// PMID / DOI / NCT number.
  final String identifier;
}

/// Queries public scholarly databases. No API keys are needed.
class LiteratureService {
  LiteratureService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _timeout = Duration(seconds: 30);
  static const _maxSummaryChars = 1400;

  /// Europe PMC covers all of PubMed/MEDLINE, PubMed Central and preprints.
  Future<List<ResearchRecord>> searchEuropePmc(String query, {int max = 6}) async {
    final uri = Uri.https('www.ebi.ac.uk', '/europepmc/webservices/rest/search', {
      'query': '($query) AND HAS_ABSTRACT:y',
      'format': 'json',
      'resultType': 'core',
      'pageSize': '$max',
    });
    final res = await _client.get(uri).timeout(_timeout);
    if (res.statusCode != 200) {
      throw Exception('Europe PMC returned HTTP ${res.statusCode}');
    }
    return parseEuropePmc(utf8.decode(res.bodyBytes));
  }

  static List<ResearchRecord> parseEuropePmc(String body) {
    final json = jsonDecode(body) as Map<String, dynamic>;
    final results =
        ((json['resultList'] as Map?)?['result'] as List?) ?? const [];
    return [
      for (final r in results.whereType<Map<String, dynamic>>()) _fromEpmc(r),
    ];
  }

  static ResearchRecord _fromEpmc(Map<String, dynamic> r) {
    final pmid = r['pmid'] as String?;
    final doi = r['doi'] as String?;
    final source = r['source'] as String? ?? 'MED';
    final id = r['id'] as String? ?? '';
    final url = pmid != null
        ? 'https://pubmed.ncbi.nlm.nih.gov/$pmid/'
        : doi != null
            ? 'https://doi.org/$doi'
            : 'https://europepmc.org/article/$source/$id';
    final journal =
        ((r['journalInfo'] as Map?)?['journal'] as Map?)?['title'] as String? ??
            r['journalTitle'] as String? ??
            (source == 'PPR' ? 'Preprint' : '');
    final types = ((r['pubTypeList'] as Map?)?['pubType'] as List?)
            ?.whereType<String>()
            .join(', ') ??
        '';
    return ResearchRecord(
      title: _clean(r['title'] as String? ?? 'Untitled'),
      url: url,
      origin: 'Europe PMC',
      authors: _shortAuthors(r['authorString'] as String? ?? ''),
      venue: journal,
      year: r['pubYear'] as String? ?? '',
      summary: _truncate(_clean(r['abstractText'] as String? ?? '')),
      kind: source == 'PPR' ? 'Preprint (not peer reviewed)' : types,
      identifier: pmid != null ? 'PMID $pmid' : (doi != null ? 'DOI $doi' : id),
    );
  }

  /// ClinicalTrials.gov API v2 (NIH/NLM registry).
  Future<List<ResearchRecord>> searchClinicalTrials(String query,
      {int max = 5}) async {
    final uri = Uri.https('clinicaltrials.gov', '/api/v2/studies', {
      'query.term': query,
      'pageSize': '$max',
      'format': 'json',
    });
    final res = await _client.get(uri).timeout(_timeout);
    if (res.statusCode != 200) {
      throw Exception('ClinicalTrials.gov returned HTTP ${res.statusCode}');
    }
    return parseClinicalTrials(utf8.decode(res.bodyBytes));
  }

  static List<ResearchRecord> parseClinicalTrials(String body) {
    final json = jsonDecode(body) as Map<String, dynamic>;
    final studies = (json['studies'] as List?) ?? const [];
    final out = <ResearchRecord>[];
    for (final s in studies.whereType<Map<String, dynamic>>()) {
      final p = (s['protocolSection'] as Map?) ?? const {};
      final ident = (p['identificationModule'] as Map?) ?? const {};
      final status = (p['statusModule'] as Map?) ?? const {};
      final desc = (p['descriptionModule'] as Map?) ?? const {};
      final design = (p['designModule'] as Map?) ?? const {};
      final sponsor =
          ((p['sponsorCollaboratorsModule'] as Map?)?['leadSponsor'] as Map?)?[
                  'name'] as String? ??
              '';
      final nct = ident['nctId'] as String? ?? '';
      final phases =
          (design['phases'] as List?)?.whereType<String>().join('/') ?? '';
      final enrollment = (design['enrollmentInfo'] as Map?)?['count'];
      final start =
          (status['startDateStruct'] as Map?)?['date'] as String? ?? '';
      out.add(ResearchRecord(
        title: ident['briefTitle'] as String? ?? nct,
        url: 'https://clinicaltrials.gov/study/$nct',
        origin: 'ClinicalTrials.gov',
        authors: sponsor,
        venue: 'ClinicalTrials.gov',
        year: start.length >= 4 ? start.substring(0, 4) : start,
        summary: _truncate(_clean(desc['briefSummary'] as String? ?? '')),
        kind: [
          if (phases.isNotEmpty) phases,
          if (status['overallStatus'] != null) status['overallStatus'],
          if (enrollment != null) 'n=$enrollment',
        ].join(' · '),
        identifier: nct,
      ));
    }
    return out;
  }

  static String _clean(String s) => s
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static String _truncate(String s) =>
      s.length <= _maxSummaryChars ? s : '${s.substring(0, _maxSummaryChars)}…';

  static String _shortAuthors(String s) {
    final parts = s.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty);
    final list = parts.toList();
    if (list.length <= 3) return list.join(', ').replaceAll(RegExp(r'\.$'), '');
    return '${list.take(3).join(', ')} et al.';
  }
}
