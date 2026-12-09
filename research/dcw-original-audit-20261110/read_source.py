from pathlib import Path
import sys, re

sys.stdout.reconfigure(encoding='utf-8')
root = Path(__file__).parent / 'source'
for arg in sys.argv[1:]:
    parts = arg.split(':')
    target = root / parts[0]
    files = sorted(target.rglob('*')) if target.is_dir() else [target]
    for file in files:
        if file.suffix.lower() not in ('.sqf', '.hpp', '.ext', '.bikb'):
            continue
        text = file.read_text(encoding='utf-8-sig')
        text = re.sub(r'/\*[\s\S]*?\*/', lambda m: '\n' * m[0].count('\n'), text)
        start, end = (map(int, parts[1].split('-')) if len(parts) > 1 else (1, 1000000))
        print('\nFILE ' + file.relative_to(root).as_posix())
        for n, line in enumerate(text.splitlines(), 1):
            if start <= n <= end and line.strip() and not line.lstrip().startswith('//'):
                print(f'{n}: {line.strip()}')
