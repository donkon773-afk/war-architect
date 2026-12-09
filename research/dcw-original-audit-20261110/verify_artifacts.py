from pathlib import Path
import datetime
import hashlib
import json
import re

root = Path(__file__).resolve().parent
manifest = json.loads((root / 'manifest.json').read_text(encoding='utf-8'))
parse = json.loads((root / 'parse-results.json').read_text(encoding='utf-8'))


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


changed = [row['path'] for row in manifest['files'] if sha(root / 'source' / row['path']) != row['sha256']]
expected = {row['path'].casefold() for row in manifest['files']}
actual = {path.relative_to(root / 'source').as_posix().casefold() for path in (root / 'source').rglob('*') if path.is_file()}
bad_links = []
link_count = 0
for report in [root / 'REPORT_RU.md', root / 'FILE_INDEX_RU.md']:
    body = report.read_text(encoding='utf-8')
    for raw in re.findall(r'\]\(<([^>]+)>\)', body):
        link_count += 1
        match = re.match(r'^(.*?):(\d+)$', raw)
        target = Path(match[1] if match else raw)
        if not target.exists():
            bad_links.append({'document': report.name, 'target': raw, 'reason': 'missing'})
        elif match and int(match[2]) > len(target.read_text(encoding='utf-8-sig').splitlines()):
            bad_links.append({'document': report.name, 'target': raw, 'reason': 'line out of range'})

result = {
    'checkedAtUtc': datetime.datetime.now(datetime.timezone.utc).isoformat(),
    'spPboUnchanged': sha(manifest['pbo']) == manifest['pboSha256'],
    'mpPboUnchanged': sha(manifest['mpPbo']) == manifest['mpSha256'],
    'sourceFiles': len(actual), 'changedSourceFiles': changed,
    'missingSourceFiles': sorted(expected - actual), 'extraSourceFiles': sorted(actual - expected),
    'checkedDocumentLinks': link_count, 'invalidDocumentLinks': bad_links,
    'sqfFiles': parse['sqfCount'], 'parsePassed': parse['passed'],
    'parseFailedFiles': [r['path'] for r in parse['files'] if not r['passed']],
    'runtimeExecuted': False,
}
(root / 'verification.json').write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding='utf-8')
print(json.dumps(result, ensure_ascii=False, indent=2))
if changed or expected != actual or bad_links or not result['spPboUnchanged'] or not result['mpPboUnchanged']:
    raise SystemExit(1)
