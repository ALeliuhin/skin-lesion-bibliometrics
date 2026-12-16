#!/usr/bin/env python3
"""OpenAlex coverage and citation cross-check for the curated primary corpus.

Looks up every included DOI in the public OpenAlex API (no key, 50 DOIs per
request, about 145 requests) and compares coverage, publication years and
citation counts with the Scopus snapshot. It also records the OpenAlex primary
topic of each work. Only DOIs are sent; no personal data or key is used.

Output: results/openalex/
  works.csv        one row per matched DOI
  summary.json     coverage, year agreement, citation correlation, top topics
"""
import csv
import json
import math
import time
import urllib.parse
import urllib.request
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / 'results/curation/primary-decisions.csv'
OUT = ROOT / 'results/openalex'
OUT.mkdir(parents=True, exist_ok=True)
CACHE = OUT / 'responses.jsonl'
FIELDS = 'id,doi,publication_year,cited_by_count,primary_topic,referenced_works_count,countries_distinct_count'
BATCH = 50


def norm_doi(d):
    d = (d or '').strip().lower()
    for p in ('https://doi.org/', 'http://doi.org/', 'doi:'):
        if d.startswith(p):
            d = d[len(p):]
    return d


def fetch(dois):
    flt = 'doi:' + '|'.join(dois)
    url = 'https://api.openalex.org/works?' + urllib.parse.urlencode(
        {'filter': flt, 'select': FIELDS, 'per_page': 100})
    for attempt in range(4):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers={'User-Agent': 'bibliometric-coursework-check'}), timeout=60) as r:
                return json.load(r)['results']
        except Exception as exc:  # retry transient errors
            if attempt == 3:
                raise
            time.sleep(2 * (attempt + 1))


def spearman(x, y):
    def ranks(v):
        order = sorted(range(len(v)), key=lambda i: v[i])
        r = [0.0] * len(v)
        i = 0
        while i < len(v):
            j = i
            while j + 1 < len(v) and v[order[j + 1]] == v[order[i]]:
                j += 1
            for k in range(i, j + 1):
                r[order[k]] = (i + j) / 2 + 1
            i = j + 1
        return r
    rx, ry = ranks(x), ranks(y)
    mx, my = sum(rx) / len(rx), sum(ry) / len(ry)
    cov = sum((a - mx) * (b - my) for a, b in zip(rx, ry))
    return cov / math.sqrt(sum((a - mx) ** 2 for a in rx) * sum((b - my) ** 2 for b in ry))


def main():
    rows = [r for r in csv.DictReader(SRC.open(encoding='utf-8')) if r['decision'] == 'included']
    with_doi = {norm_doi(r['DOI']): r for r in rows if norm_doi(r['DOI']).startswith('10.')}
    # The Scopus citation snapshot lives in the cached curated corpus; read it from the raw export.
    raw = ROOT / 'data/raw/scopus-primary.csv'
    csv.field_size_limit(10 ** 9)
    scopus_tc = {r['EID'].upper(): int(r['Cited by'] or 0) for r in csv.DictReader(raw.open(encoding='utf-8-sig'))}

    done = {}
    if CACHE.exists():
        for line in CACHE.open():
            for w in json.loads(line):
                done[norm_doi(w.get('doi'))] = w
    todo = [d for d in with_doi if d not in done]
    # DOIs containing commas or pipes break the OR filter; look them up alone.
    simple = [d for d in todo if ',' not in d and '|' not in d]
    batches = [simple[i:i + BATCH] for i in range(0, len(simple), BATCH)]
    with CACHE.open('a') as fh:
        for n, b in enumerate(batches, 1):
            res = fetch(b)
            fh.write(json.dumps(res) + '\n')
            for w in res:
                done[norm_doi(w.get('doi'))] = w
            if n % 20 == 0:
                print(f'{n}/{len(batches)} batches')
            time.sleep(0.15)

    out, pairs, year_match, topics, subfields = [], [], 0, Counter(), Counter()
    for d, r in with_doi.items():
        w = done.get(d)
        if not w:
            continue
        pt = w.get('primary_topic') or {}
        sf = (pt.get('subfield') or {}).get('display_name', '')
        tc_s = scopus_tc.get(r['EID'].upper())
        out.append(dict(EID=r['EID'], doi=d, openalex_id=w['id'], scopus_year=r['year'], openalex_year=w.get('publication_year'),
                        scopus_citations=tc_s, openalex_citations=w.get('cited_by_count'), topic=pt.get('display_name', ''),
                        subfield=sf, field=(pt.get('field') or {}).get('display_name', ''),
                        referenced_works_count=w.get('referenced_works_count')))
        if tc_s is not None and w.get('cited_by_count') is not None:
            pairs.append((tc_s, w['cited_by_count']))
        year_match += str(w.get('publication_year')) == r['year']
        topics[pt.get('display_name', '(none)')] += 1
        subfields[sf or '(none)'] += 1
    with (OUT / 'works.csv').open('w', newline='', encoding='utf-8') as fh:
        wr = csv.DictWriter(fh, fieldnames=list(out[0]))
        wr.writeheader()
        wr.writerows(out)
    xs, ys = [p[0] for p in pairs], [p[1] for p in pairs]
    summary = dict(
        checked_on=time.strftime('%Y-%m-%d'), included_records=len(rows), with_doi=len(with_doi), matched=len(out),
        coverage_of_doi_records=round(len(out) / len(with_doi), 4), same_publication_year=round(year_match / len(out), 4),
        citation_spearman=round(spearman(xs, ys), 4), scopus_citations_total=sum(xs), openalex_citations_total=sum(ys),
        median_ratio_openalex_to_scopus=sorted((y + 1) / (x + 1) for x, y in pairs)[len(pairs) // 2],
        top_topics=topics.most_common(15), top_subfields=subfields.most_common(10))
    (OUT / 'summary.json').write_text(json.dumps(summary, indent=2))
    print(json.dumps({k: v for k, v in summary.items() if k not in ('top_topics',)}, indent=2))
    print('top topics:', topics.most_common(8))


if __name__ == '__main__':
    main()
