#!/usr/bin/env python3
"""The mechanical checks of VALIDATION.md §Checks, over one generated package.

    tool/validate-generated.py <package dir> [--draft] [--root <repo root>]

Prints the pass/fail table; exit 1 on any FAIL. `--draft` lets GENERATOR and fill comments stand, and with them the
checks that need them gone. Check 13 (English names) stays with a reader. Python 3 standard library only.
"""
import argparse
import importlib.util
import json
import os
import posixpath
import re
import sys

HOME = os.path.dirname(os.path.abspath(__file__))
KIT = os.path.dirname(HOME)
MIRROR = '<!-- Mirror of CLAUDE.md — keep both in sync -->\n'


def load_assemble():
    spec = importlib.util.spec_from_file_location('assemble', os.path.join(HOME, 'assemble.py'))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def read(path):
    with open(path, encoding='utf-8') as f:
        return f.read()


def prose_links(text):
    out = []
    fence = False
    for line in text.split('\n'):
        if line.lstrip().startswith('```'):
            fence = not fence
            continue
        if fence:
            continue
        out += re.findall(r'\]\(([^) ]+)\)', re.sub(r'`[^`]*`', '', line))
    return [x for x in out if not re.match(r'^(https?:|mailto:|#)', x)]


def cap_for(path):
    if path == 'INDEX.md':
        return 200
    if path == 'PROJECT_MAP.md':
        return 180
    return 320 if path.startswith('examples/') else 200


def private_names():
    names = ['footmex', 'footlab', 'valtek', 'fdl']
    local = os.path.join(HOME, 'private-names.local')
    if os.path.exists(local):
        names += [l.strip() for l in read(local).split('\n') if l.strip() and not l.startswith('#')]
    return re.compile(r'\b(' + '|'.join(re.escape(n) for n in names) + r')\b', re.I)


def condition_keys():
    keys = set()
    for line in read(os.path.join(KIT, 'DISCOVERY.md')).split('\n'):
        if line.startswith('| `'):
            keys.update(k for k in re.findall(r'`([a-z_]+\.[a-z_.-]+)`', line.split(' | ')[0]) if not k.endswith('.md'))
    return keys


def validate(package, draft=False, root=None):
    asm = load_assemble()
    ctx = os.path.join(package, 'ai-context')
    txt = {}
    for folder, _, names in os.walk(ctx):
        for name in names:
            path = os.path.join(folder, name)
            txt[os.path.relpath(path, ctx)] = read(path)
    rows = []

    def check(number, name, bad):
        rows.append((number, name, 'PASS' if not bad else 'FAIL', bad))

    def skip(number, name, why):
        rows.append((number, name, 'n/a', [why]))

    stamp = {}
    stamp_bad = []
    try:
        stamp = json.loads(txt.get('context.stamp.json', ''))
    except ValueError:
        stamp_bad.append('context.stamp.json does not parse')
    template = stamp.get('template')
    keys = dict(stamp.get('conditions') or {})
    profile = stamp.get('profile')
    if stamp.get('family'):
        keys['product.family'] = stamp['family']
    if stamp.get('lane'):
        keys['frontend.lane'] = stamp['lane']
    if stamp.get('look'):
        keys['frontend.look'] = stamp['look']
    if template in asm.PROFILE_KEYS and profile:
        keys[asm.PROFILE_KEYS[template]] = profile

    docs = {f: s for f, s in txt.items() if f.endswith('.md')}
    m = re.search(r'^## Template docs not generated.*?(?=^## |\Z)', txt.get('MAINTENANCE_NOTES.md', ''), re.S | re.M)
    not_generated = m.group(0) if m else ''
    index = txt.get('INDEX.md', '')
    entries = re.findall(r'^(\d+)\. \[[^\]]*\]\(([^)]+)\)', index, re.M)
    paths = [e[1] for e in entries]
    check('2b', 'No doc listed twice in the INDEX', sorted({p for p in paths if paths.count(p) > 1}))

    # 1. tokens and IF markers; 1b. what a generation must not leave behind
    check(1, 'No leftover tokens or IF markers', [f'{f}: {m}' for f, s in txt.items() for m in re.findall(r'\{\{[A-Z0-9_]+\}\}', s)] + [f for f, s in txt.items() if '<!-- IF:' in s or '<!-- /IF' in s])
    notes = [f for f, s in docs.items() if re.search(r'^> ?Template note', s, re.M) or 'delete on generation' in s]
    comments = [f for f, s in docs.items() if re.search(r'<!--\s*(GENERATOR|fill|SKIPPED)', s)]
    check('1b', 'No template notes or generator comments', notes + ([] if draft else comments))
    told = [f for f, s in docs.items() if f != 'MAINTENANCE_NOTES.md' and re.search(r'during discovery|[Dd]iscovery (regenerates|fills)|the generated doc', s)]
    check('1d', 'No instruction to the generator in a doc the project reads', told)

    vocabulary = condition_keys()
    leaks = []
    for f, s in docs.items():
        if f == 'MAINTENANCE_NOTES.md' or f.startswith('domain/'):
            continue
        for span in re.findall(r'`([^`]+)`', re.sub(r'```.*?```', '', s, flags=re.S)):
            if span.split('=')[0].replace('not ', '').strip() in vocabulary:
                leaks.append(f'{f}: {span}')
    if template in ('backend', 'frontend'):
        check('1c', 'No condition key in a doc the project reads', leaks)
    else:
        rows.append(('1c', 'No condition key in a doc the project reads', 'warn' if leaks else 'PASS', leaks))

    # 2. INDEX and files, both directions
    listed = {p for _, p in entries}
    orphans = [f'INDEX -> missing {p}' for p in sorted(listed) if p not in txt]
    orphans += [f'not in INDEX: {f}' for f in sorted(docs) if f not in listed and f != 'INDEX.md' and not (f.startswith('examples/core-modules/') and f != 'examples/core-modules/README.md')]
    check(2, 'INDEX and files, both directions', orphans)

    # 3. numbering and sections
    numbers = [int(a) for a, _ in entries]
    bad = [] if numbers == list(range(1, len(numbers) + 1)) else [f'numbering {numbers[:8]}…']
    if not re.search(r'^#+ .*[Rr]ules', index, re.M):
        bad.append('no Rules summary')
    if not re.search(r'^#+ .*[Rr]outing', index, re.M):
        bad.append('no task routing')
    bad += [f'marker left in INDEX: {l[:80]}' for l in index.split('\n') if re.search(r'\*\((conditional:|[a-z-]+ profile)', l)]
    check(3, 'INDEX numbering and sections', bad)

    # 4. conditional docs exist exactly when their condition holds
    bad = []
    if template:
        rows4 = asm.manifest_rows(os.path.join(KIT, 'templates', template, 'MANIFEST.md'))
        wanted = {}
        for row in rows4:
            if '&lt;' in row['gen'] or '*' in row['gen'] or (row['pkg'] not in ('—', '') and row['pkg'] != profile):
                continue
            wanted[row['gen']] = wanted.get(row['gen'], False) or asm.cond(row['cond'], keys)
        for gen, holds in wanted.items():
            if holds and gen not in txt and f'`{gen}`' not in not_generated:
                bad.append(f'condition holds, doc absent: {gen}')
            if not holds and gen in txt:
                bad.append(f'condition false, doc present: {gen}')
    check(4, 'Conditional docs match their conditions', bad)

    # 5. routing table and every link
    bad = []
    m = re.search(r'^#+ [^\n]*[Rr]outing.*', index, re.S | re.M)
    if m:
        bad += [f'routing -> {p}' for p in re.findall(r'`([\w./-]+\.md)`', m.group(0)) + re.findall(r'\]\(([^)#]+\.md)', m.group(0)) if p not in txt]
    for f, s in docs.items():
        for link in prose_links(s):
            target = link.split('#')[0]
            if not target:
                continue
            path = os.path.normpath(os.path.join(ctx, posixpath.dirname(f), target))
            if not os.path.exists(path):
                bad.append(f'{f} -> {link}')
    check(5, 'Routing table and every link resolve', bad)

    # 6. digest
    bad = []
    claude = os.path.join(package, 'CLAUDE.md')
    agents = os.path.join(package, 'AGENTS.md')
    if not os.path.exists(claude) or not os.path.exists(agents):
        bad.append('CLAUDE.md or AGENTS.md missing')
    else:
        cl = read(claude)
        if read(agents) != MIRROR + cl:
            bad.append('AGENTS.md is not the mirror line plus CLAUDE.md')
        if cl.count('\n') > 35:
            bad.append(f'CLAUDE.md is {cl.count(chr(10))} lines')
        for bullet in re.findall(r'^- .*$', cl.split('## Rules digest')[-1].split('\n## ')[0], re.M):
            if bullet.replace('](ai-context/', '](') not in index:
                bad.append(f'digest not in Rules: {bullet[:70]}')
        for link in prose_links(cl):
            if not os.path.exists(os.path.join(package, link.split('#')[0])):
                bad.append(f'CLAUDE.md link {link}')
    if root:
        rc, ra = read(os.path.join(root, 'CLAUDE.md')), read(os.path.join(root, 'AGENTS.md'))
        if ra != MIRROR + rc:
            bad.append('root AGENTS.md is not the mirror line plus CLAUDE.md')
        bad += [f'root link {l}' for l in prose_links(rc) if not os.path.exists(os.path.join(root, l.split('#')[0]))]
    check(6, 'Digest integrity', bad)

    # 7. leak scan
    names = private_names()
    bad = [f for f, s in txt.items() if names.search(s)]
    footer = re.compile(r'Generated with altek-context v[0-9.]+ on \d{4}-\d{2}-\d{2}|Adapted from ')
    for f, s in txt.items():
        if f == 'context.stamp.json':
            continue
        rest = footer.sub('', s) if f == 'INDEX.md' else s
        if 'altek-context' in rest:
            bad.append(f'{f} names the kit')
    check(7, 'Leak scan', bad)

    # 8. one language in prose; the words the kit's own self-check bans, code blocks left out
    turkish = re.compile(r'\b(ve|için|yasak|zorunlu|kural|değil|olarak|ile)\b')
    check(8, 'Single language in prose', [f for f, s in docs.items() if turkish.search(re.sub(r'```.*?```', '', s, flags=re.S))])

    # 9. style and architecture docs are concrete
    bad = []
    if template == 'backend' and not re.search(r'Architecture style: \*\*[\w-]+\*\*', txt.get('architecture/architecture.md', '')):
        bad.append('architecture/architecture.md records no style')
    if template == 'backend' and 'The chosen style' not in txt.get('architecture/architecture.md', '') and not draft:
        bad.append('architecture/architecture.md has no chosen-style section')
    if template in ('frontend', 'mobile'):
        doc = txt.get('standards/design-language.md', '')
        if not doc:
            bad.append('standards/design-language.md missing')
        elif not draft:
            if template == 'frontend' and '## Measured contrast' not in doc:
                bad.append('no Measured contrast table')
            if re.search(r'\bTBD\b', doc):
                bad.append('TBD in design language')
    check(9, 'Style and architecture docs are concrete', bad)

    # 10. caps
    check(10, 'Length caps', [f'{f}: {s.count(chr(10))} > {cap_for(f)}' for f, s in docs.items() if s.count('\n') > cap_for(f)])

    # 11. footer
    version = re.search(r'altek-context v([0-9.]+)', index)
    check(11, 'Version footer', [] if re.search(r'(Generated with|Adapted from .*) altek-context v[0-9.]+ on \d{4}-\d{2}-\d{2}', index) else ['no footer'])

    # 12. skipped rows are recorded
    bad = []
    if template in ('backend', 'frontend', 'agent'):
        if 'MAINTENANCE_NOTES.md' not in txt:
            bad.append('MAINTENANCE_NOTES.md missing')
        for row in asm.manifest_rows(os.path.join(KIT, 'templates', template, 'MANIFEST.md')):
            if '&lt;' in row['gen'] or '*' in row['gen'] or (row['pkg'] not in ('—', '') and row['pkg'] != profile):
                continue
            if row['gen'] not in txt and f"`{row['gen']}`" not in not_generated:
                bad.append(f"not recorded: {row['gen']}")
    check(12, 'Maintenance notes list every skipped row', bad)

    skip(13, 'English names', 'read by a person: identifiers cannot be told from prose here')

    # 14. stamp
    bad = list(stamp_bad)
    if stamp and version and stamp.get('kitVersion') != version.group(1):
        bad.append(f"stamp {stamp.get('kitVersion')}, footer {version.group(1)}")
    check(14, 'Stamp', bad)

    # 15. overlays
    bad = []
    if stamp.get('family') and stamp['family'] != 'none':
        family = asm.read_overlay('families', stamp['family'])
        for row in family['rows']:
            if row['pkg'] in ('any', template) and asm.cond(row['cond'], keys) and row['gen'] not in txt and f"`{row['gen']}`" not in not_generated:
                bad.append(f"family doc absent: {row['gen']}")
        if '### Product family' not in index:
            bad.append('no Product family group in INDEX')
        fam = txt.get('domain/product-family.md', '')
        if fam and ('## When to pick this family' in fam or 'Template note' in fam):
            bad.append('domain/product-family.md keeps its template note or When to pick')
    if stamp.get('lane') and template == 'frontend':
        lane = asm.read_overlay('lanes', stamp['lane'])
        for row in lane['rows']:
            if row['pkg'] in ('any', template) and asm.cond(row['cond'], keys) and row['gen'] not in txt:
                bad.append(f"lane doc absent: {row['gen']}")
        if '### UI kit lane' not in index:
            bad.append('no UI kit lane group in INDEX')
    check(15, 'Overlays', bad)
    return rows


def main():
    parser = argparse.ArgumentParser(description='The mechanical checks of VALIDATION.md, over one generated package.')
    parser.add_argument('package')
    parser.add_argument('--draft', action='store_true', help='GENERATOR and fill comments may stand')
    parser.add_argument('--root', help='monorepo root, to check the router too')
    args = parser.parse_args()
    rows = validate(args.package, draft=args.draft, root=args.root)
    for number, name, verdict, details in rows:
        print(f'{str(number):4} {verdict:5} {len(details) if verdict in ("FAIL", "warn") else "":>4}  {name}')
        if verdict in ('FAIL', 'warn'):
            for detail in details[:15]:
                print(f'       {detail}')
    return 1 if any(r[2] == 'FAIL' for r in rows) else 0


if __name__ == '__main__':
    sys.exit(main())
