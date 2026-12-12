#!/usr/bin/env python3
"""Lab: the code blocks of the altek-ui lane's example docs into real files of the lab frontend.

    extract.py <examples-dir> <app>          write the files
    extract.py <examples-dir> <app> --check  fail when a file differs from what the docs give

A ts/tsx block starts with `// src/<path>`: it IS that file, or the next part of it, verbatim.
`// src/.../routes.tsx (excerpt)` is one entry of that feature's route array.
A later block may leave out an import the doc's first block shows, and any import between the docs' own
files: the extractor adds those at the top of the file, and nothing else in the file is touched. An import
a file already has is dropped from a later part. Any other ts/tsx block is an error: nothing goes uncompiled.
"""
import os
import re
import sys

DOCS = ['admin-users-page', 'admin-record-page', 'admin-dashboard', 'admin-hub-page', 'admin-settings-hub', 'wizard-flow', '../list-params']
IMPORT = re.compile(r'^import\s+(?:(type)\s+)?(?:([\w$]+)\s*,?\s*)?(?:\{([^}]*)\}\s*)?(?:\*\s+as\s+([\w$]+)\s+)?from\s+"([^"]+)";[ \t]*\n?', re.M)
PATH = re.compile(r'^// (src/\S+\.tsx?)(?:\s*\(excerpt\))?(?::.*)?\s*$')


def blocks_of(path):
    fence, body, out = None, [], []
    for n, line in enumerate(open(path, encoding='utf-8'), 1):
        if fence is None:
            m = re.match(r'^```(\w*)\s*$', line)
            if m:
                fence, body, start = m.group(1), [], n
            continue
        if line.startswith('```'):
            if fence in ('ts', 'tsx'):
                out.append((start, ''.join(body)))
            fence = None
            continue
        body.append(line)
    if fence is not None:
        raise SystemExit(f'{path}: fence not closed')
    return out


def names_of(match):
    """every local name one import statement binds -> (imported spelling, is it a type)"""
    all_type, default, named, star, module = match.groups()
    out = {}
    if default:
        out[default] = ('default', bool(all_type))
    if star:
        out[star] = ('*', bool(all_type))
    for part in (named or '').split(','):
        part = part.strip()
        if not part:
            continue
        one_type = part.startswith('type ')
        if one_type:
            part = part[5:].strip()
        original, _, local = part.partition(' as ')
        out[(local or original).strip()] = (original.strip(), bool(all_type) or one_type)
    return out


def code_only(text):
    text = IMPORT.sub('', text)
    text = re.sub(r'/\*.*?\*/', ' ', text, flags=re.S)
    text = re.sub(r'(?m)(^|[^:"\'`])//.*$', r'\1', text)
    text = re.sub(r'"[^"\n]*"', '""', text)
    return text


def statement(name, spec, module):
    original, is_type = spec
    if original == 'default':
        return f'import {"type " if is_type else ""}{name} from "{module}";\n'
    if original == '*':
        return f'import {"type " if is_type else ""}* as {name} from "{module}";\n'
    return f'import {{ {"type " if is_type else ""}{original}{"" if original == name else " as " + name} }} from "{module}";\n'


def build(examples):
    files, entries = {}, {}
    for doc in DOCS:
        path = os.path.join(examples, doc + '.md')
        if not os.path.exists(path):
            continue
        blocks = blocks_of(path)
        table = {}
        for number, (line, body) in enumerate(blocks):
            first = body.split('\n', 1)[0]
            m = PATH.match(first)
            if not m:
                raise SystemExit(f'{doc}.md:{line}: a ts/tsx block must start with `// src/<path>`: {first[:70]}')
            target = m.group(1)
            if number == 0:
                for im in IMPORT.finditer(body):
                    module = im.group(5)
                    if module.startswith('.'):      # kept as a path from src, re-relativised for the file that needs it
                        module = '@/' + os.path.relpath(os.path.normpath(os.path.join(os.path.dirname(target), module)), 'src')
                    for name, spec in names_of(im).items():
                        table[name] = (spec, module)
            if '(excerpt)' in first and target.endswith(('routes.tsx', 'nav.config.ts')):
                entries.setdefault(target, []).append(body)
                continue
            files.setdefault(target, []).append((doc, line, body, table))
    return files, entries


EXPORTS = {}


def collect_exports(files):
    for target, parts in files.items():
        module = '@/' + os.path.relpath(re.sub(r'\.tsx?$', '', target), 'src')
        for _, _, body, _ in parts:
            for kind, name in re.findall(r'^export\s+(?:async\s+)?(const|function|class|type|interface)\s+([A-Za-z_$][\w$]*)', body, re.M):
                EXPORTS.setdefault(name, (((name, kind in ('type', 'interface'))), module))


def assemble(parts, target=''):
    have = {}
    pieces = []
    for doc, line, body, table in parts:
        def strip(m):
            names = names_of(m)
            fresh = {n: s for n, s in names.items() if n not in have}
            have.update({n: m.group(5) for n in fresh})
            if len(fresh) == len(names):
                return m.group(0)
            return ''.join(statement(n, s, m.group(5)) for n, s in fresh.items())
        pieces.append((re.sub(IMPORT, strip, body), table))
    text = ''.join(p for p, _ in pieces)
    # names this file uses and does not bind: the doc's first block shows them
    declared = set(have)
    for pat in (r'\b(?:function|class|const|let|var|type|interface|enum)\s+([A-Za-z_$][\w$]*)',):
        declared |= set(re.findall(pat, text))
    declared |= {x.strip() for group in re.findall(r'\bconst\s*\{([^}]*)\}', text) for x in re.split(r'[,:]', group)}
    used = set(re.findall(r'(?<![\w$.\"\'-])([A-Za-z_$][\w$]*)', code_only(text).replace('...', ' ')))
    added = []
    for _, table in pieces:
        for name, (spec, module) in table.items():
            if name in used and name not in declared:
                declared.add(name)
                added.append(statement(name, spec, module))
    own = '@/' + os.path.relpath(re.sub(r'\.tsx?$', '', target), 'src') if target else ''
    for name, (spec, module) in EXPORTS.items():
        if name in used and name not in declared and module != own:
            declared.add(name)
            added.append(statement(name, spec, module))
    return ''.join(sorted(added)) + text


def route_file(target, bodies):
    imports, entries = [], ''
    for body in bodies:
        rest = body.split('\n', 1)[1]
        for im in IMPORT.finditer(rest):
            imports.append(im.group(0))
        entries += IMPORT.sub('', rest)
    head = ''.join(sorted(set(imports)))
    if target.endswith('nav.config.ts'):
        return head + 'import type { NavGroup } from "@altek/ui/models/layout/nav-catalog";\n\n' + f'export const NAV: NavGroup[] = [\n{entries}];\n'
    feature = os.path.basename(os.path.dirname(target))
    return (head + 'import type { RouteObject } from "react-router";\n'
            'import type { RouteHandle } from "@/app/router";\n\n'
            f'export const {feature}Routes: RouteObject[] = [\n{entries}];\n')


def main():
    examples, lab = sys.argv[1:3]
    check = '--check' in sys.argv
    files, entries = build(examples)
    collect_exports(files)
    out = {target: assemble(parts, target) for target, parts in files.items()}
    out.update({target: route_file(target, bodies) for target, bodies in entries.items()})
    manifest = os.path.join(lab, '.extracted')
    drift = []
    if not check and os.path.exists(manifest):
        for rel in open(manifest, encoding='utf-8').read().split():
            if rel not in out and os.path.exists(os.path.join(lab, rel)):
                os.remove(os.path.join(lab, rel))
    for target, text in sorted(out.items()):
        path = os.path.join(lab, target)
        if check:
            if not os.path.exists(path) or open(path, encoding='utf-8').read() != text:
                drift.append(target)
            continue
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, 'w', encoding='utf-8') as f:
            f.write(text)
    if check:
        print('drift:' if drift else 'no drift:', ' '.join(drift) or f'{len(out)} files equal the docs')
        return 1 if drift else 0
    with open(manifest, 'w', encoding='utf-8') as f:
        f.write('\n'.join(sorted(out)) + '\n')
    print(f'{len(out)} files from {len([d for d in DOCS if os.path.exists(os.path.join(examples, d + ".md"))])} docs')
    return 0


if __name__ == '__main__':
    sys.exit(main())
