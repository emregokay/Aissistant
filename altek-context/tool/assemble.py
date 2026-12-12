#!/usr/bin/env python3
"""The mechanical half of ORCHESTRATOR.md §Assembly, as a script.

    tool/assemble.py --answers answers.json --out <repo root> [--force] [--strict]
    tool/assemble.py --self-test

Optional: an agent following ORCHESTRATOR by hand reaches the same tree. It resolves MANIFEST rows, IF blocks,
template notes, tokens, links, INDEX pruning, overlays and the stamp. What only the project knows stays as
GENERATOR and fill comments, listed at the end of a run. Answers format: tool/README.md. Python 3 standard library only.
"""
import argparse
import datetime
import importlib.util
import json
import os
import posixpath
import re
import shutil
import sys
import tempfile

HOME = os.path.dirname(os.path.abspath(__file__))
KIT = os.path.dirname(HOME)
PROFILE_KEYS = {'frontend': 'frontend.profile', 'dotnet': 'dotnet.profile', 'lowlevel': 'lowlevel.profile', 'mobile': 'mobile.profile'}
OVERLAY_ANCHOR = {'frontend': '### Development', 'backend': '### Backend layers'}
MIRROR = '<!-- Mirror of CLAUDE.md — keep both in sync -->\n'
FILL_COMMENT = re.compile(r'<!--\s*(?:GENERATOR|fill)\b.*?-->', re.S)


def read(path):
    with open(path, encoding='utf-8') as f:
        return f.read()


def write(path, text):
    os.makedirs(os.path.dirname(path) or '.', exist_ok=True)
    with open(path, 'w', encoding='utf-8') as f:
        f.write(text)


def kit_version():
    return re.search(r'^## ([0-9]+\.[0-9]+\.[0-9]+)', read(os.path.join(KIT, 'CHANGELOG.md')), re.M).group(1)


def load_sibling(filename):
    spec = importlib.util.spec_from_file_location(filename.replace('-', '_').replace('.py', ''), os.path.join(HOME, filename))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


# Conditions: the grammar of PLACEHOLDERS.md ------------------------------------------------------

def truthy(value):
    return value not in (None, False, 'none', '', 'false')


def get(keys, key):
    if key == 'modules.integrations':
        return any(k.startswith('integrations.') and truthy(v) for k, v in keys.items())
    value = keys.get(key)
    if value is None and any(k.startswith(key + '.') and truthy(v) for k, v in keys.items()):
        return True   # `modules.ops`, `lowlevel.connectivity`: any part sets the whole
    return value


def atom(text, keys):
    text = text.strip()
    if text.startswith('not '):
        return not atom(text[4:], keys)
    m = re.match(r'^([\w.-]+) in \(([^)]*)\)$', text)
    if m:
        return str(get(keys, m.group(1))) in [x.strip() for x in m.group(2).split(',')]
    m = re.match(r'^([\w.-]+)=(.+)$', text)
    if m:
        return str(get(keys, m.group(1))) == m.group(2).strip()
    m = re.match(r'^any ([\w.-]+)\.\\?\*$', text)
    if m:
        return any(k.startswith(m.group(1) + '.') and truthy(v) for k, v in keys.items())
    if re.match(r'^[\w.-]+$', text):
        return truthy(get(keys, text))
    raise ValueError('cannot parse condition: ' + text)


def cond(expr, keys):
    expr = expr.strip()
    if expr.startswith('always'):
        return True
    m = re.search(r'\s*\(([^)]*)\)\s*$', expr)   # a note in parentheses is for the agent, `in (...)` is not a note
    if m and not expr[:m.start()].endswith(' in'):
        expr = expr[:m.start()].strip()
    return any(atom(part, keys) for part in re.split(r'\s+or\s+', expr))


# Text transforms -----------------------------------------------------------------------------------

IF_INNER = re.compile(r'<!-- IF:([^>]*?) ?-->((?:(?!<!-- IF:)(?!<!-- /IF).)*?)<!-- /IF[^>]*-->', re.S)
NOTE = re.compile(r'^> ?Template note[^\n]*\n(?:>[^\n]*\n)*\n?', re.M)


def resolve_ifs(text, keys, source):
    while True:
        m = IF_INNER.search(text)
        if not m:
            break
        body = m.group(2) if cond(m.group(1), keys) else ''
        a, b = m.start(), m.end()
        if (a == 0 or text[a - 1] == '\n') and text[b:b + 1] == '\n':   # markers alone on their lines leave no line behind
            if body.startswith('\n'):
                body = body[1:]
            if not body or body.endswith('\n'):
                b += 1
        text = text[:a] + body + text[b:]
    if '<!-- IF:' in text or '<!-- /IF' in text:
        raise ValueError('unbalanced IF in ' + source)
    return text


def rewrite_links(gen, text, emitted):
    """Links are written relative to the ai-context root; emit them file-relative. A target this tree did not generate becomes a code span, and leaves a See also line."""
    base = posixpath.dirname(gen)
    out = []
    fence = False
    see = False
    for line in text.split('\n'):
        if line.lstrip().startswith('```'):
            fence = not fence
            out.append(line)
            see = False
            continue
        if fence:
            out.append(line)
            continue
        if line.startswith('See also'):
            see = True
        elif not line.strip():
            see = False
        spans = [m.span() for m in re.finditer(r'`[^`]*`', line)]

        def fix(m):
            if any(a <= m.start() < b for a, b in spans):
                return m.group(0)
            label, target = m.group(1), m.group(2)
            if re.match(r'^(https?:|mailto:|#)', target):
                return m.group(0)
            path, _, anchor = target.partition('#')
            if not path.endswith(('.md', '.json')) or path.startswith(('../', './')):
                return m.group(0)
            if path not in emitted:
                return '\x00DROP\x00' if see else '`' + path + '`'
            rel = posixpath.relpath(path, base or '.')
            shown = label.replace(path, rel) if label.strip('`') == path else label
            return '[' + shown + '](' + rel + ('#' + anchor if anchor else '') + ')'

        new = re.sub(r'\[([^\[\]]*)\]\(([^) ]+)\)', fix, line)
        if '\x00DROP\x00' in new:
            new = re.sub(r'\x00DROP\x00\s*(·|,)\s*', '', new)
            new = re.sub(r'\s*(·|,)\s*\x00DROP\x00', '', new)
            new = new.replace('\x00DROP\x00', '')
            new = re.sub(r'^See also:\s*(·|,)\s*', 'See also: ', new)
        out.append(new)
    text = '\n'.join(out)
    text = re.sub(r'^See also:\s*\.?\s*\n', '', text, flags=re.M)
    return re.sub(r'(^|\n)See also:\s*$', r'\1', text)


def split_cell(cell):
    """fragments of a routing cell, each with the separator before it"""
    parts = re.split(r'(\s*→\s*|,\s+|\s+or\s+)', cell)
    return [(parts[i - 1] if i else '', parts[i]) for i in range(0, len(parts), 2)]


def fragment_paths(fragment):
    found = re.findall(r'\]\(([^)#]+\.md)[^)]*\)', fragment)
    return found + re.findall(r'`([\w./-]+\.md)`', re.sub(r'\[[^\]]*\]\([^)]*\)', '', fragment))


# MANIFEST and overlays ---------------------------------------------------------------------------

def manifest_rows(path):
    rows = []
    for line in read(path).split('\n'):
        if re.match(r'^\| [^|]+\.md \|', line):
            cells = [c.strip() for c in line.split('|')]
            rows.append({'gen': cells[1], 'src': cells[2], 'pkg': cells[3], 'cond': cells[4]})
    return rows


def read_overlay(kind, slug):
    folder = os.path.join(KIT, 'catalog', kind, slug)
    text = read(os.path.join(folder, 'MANIFEST.md'))
    glosses = {}
    m = re.search(r'^## INDEX glosses\n(.*?)(?=^## |\Z)', text, re.S | re.M)
    if m:
        for path, gloss in re.findall(r'^- `([^`]+)`: (.+)$', m.group(1), re.M):
            glosses[path] = gloss
    routing = []
    m = re.search(r'^## Routing rows\n(.*?)(?=^## |\Z)', text, re.S | re.M)
    if m:
        for line in m.group(1).split('\n'):
            if line.startswith('| ') and not line.startswith('| Task') and not line.startswith('|---'):
                cells = [c.strip() for c in line.strip().strip('|').split('|')]
                routing.append({'task': cells[0], 'docs': cells[1], 'pkg': cells[2] if len(cells) > 2 else 'any'})
    return {'folder': folder, 'rows': manifest_rows(os.path.join(folder, 'MANIFEST.md')), 'glosses': glosses, 'routing': routing}


def gloss_from_doc(text):
    lines = text.split('\n')
    for line in lines[1:]:
        s = line.strip()
        if not s or s[0] in '>#|-<' or s.startswith(('HARD RULE', '```')):
            continue
        s = re.sub(r'\[([^\]]*)\]\([^)]*\)', r'\1', s)
        m = re.match(r'(.+?[.:])(\s|$)', s)
        s = (m.group(1) if m else s).rstrip('.:')
        if len(s) > 120:
            s = s[:120].rsplit(' ', 1)[0]
        return s[0].lower() + s[1:]
    return lines[0].lstrip('# ').strip().lower()


def placeholder_defaults():
    """literal defaults of PLACEHOLDERS.md: `default:` followed by a backticked value"""
    found = {}
    for line in read(os.path.join(KIT, 'PLACEHOLDERS.md')).split('\n'):
        if not line.startswith('| `{{'):
            continue
        cells = line.split(' | ')
        tokens = re.findall(r'\{\{([A-Z0-9_]+)\}\}', cells[0])
        cell = next((c for c in cells if 'default:`' in c), None)
        if not cell:
            continue
        values = re.findall(r'`([^`]+)`', cell[cell.index('default:`'):])
        if len(tokens) == 1 and values:
            found.setdefault(tokens[0], values[0])
        elif len(tokens) == len(values):
            for t, v in zip(tokens, values):
                found.setdefault(t, v)
    return found


def slugify(name):
    return re.sub(r'[^a-z0-9]+', '-', name.lower()).strip('-')


# One package ---------------------------------------------------------------------------------------

class Package:
    def __init__(self, answers, spec, base):
        self.spec = spec
        self.base = base
        self.template = spec['template']
        self.profile = spec.get('profile')
        self.family = spec.get('family')
        self.lane = spec.get('lane')
        self.style = spec.get('style')
        self.look = spec.get('look')
        self.dir = spec.get('dir', '.')
        self.date = answers.get('date') or datetime.date.today().isoformat()
        self.keys = self.normalize_keys()
        self.tokens = self.build_tokens(answers)
        self.files = {}
        self.sources = {}
        self.skipped = []
        self.problems = []

    def normalize_keys(self):
        keys = dict(self.spec.get('keys') or {})
        if self.family:
            keys['product.family'] = self.family
        if self.template in PROFILE_KEYS and self.profile:
            keys[PROFILE_KEYS[self.template]] = self.profile
        if self.lane:
            keys['frontend.lane'] = self.lane
        if self.lane == 'altek-ui':
            keys.setdefault('frontend.ui_kit', '@altek/ui')
        if self.look:
            keys['frontend.look'] = self.look
        if self.template == 'backend':
            keys.setdefault('backend.framework', 'nestjs')
            keys.setdefault('backend.arch_style', (self.spec.get('tokens') or {}).get('ARCH_STYLE', 'layered-monolith'))
            if truthy(keys.get('auth.enabled')):
                keys.setdefault('auth.session_model', 'jwt')
        return keys

    def build_tokens(self, answers):
        tokens = placeholder_defaults()
        tokens.update(answers.get('tokens') or {})
        tokens.update(self.spec.get('tokens') or {})
        keys = self.keys
        tokens['KIT_VERSION'] = kit_version()
        tokens['GENERATED_DATE'] = self.date
        if self.dir != '.':
            tokens.setdefault('REPO_ROOT', self.dir)
            if tokens.get('REPO_ROOT') == '.':
                tokens['REPO_ROOT'] = self.dir
        if 'PROJECT_NAME' in tokens:
            tokens.setdefault('PROJECT_SLUG', slugify(tokens['PROJECT_NAME']))
        if 'PRIMARY_LOCALE' in tokens:
            tokens.setdefault('ZOD_LOCALE', tokens['PRIMARY_LOCALE'].split('-')[0].lower())
        else:
            tokens.setdefault('ZOD_LOCALE', 'en')
            tokens.setdefault('PRIMARY_LOCALE', 'en-US')
        if 'RESOURCE' in tokens:
            noun = tokens['RESOURCE']
            tokens.setdefault('RESOURCES', noun + 's')
            tokens.setdefault('RESOURCE_UPPER', noun.upper())
            tokens.setdefault('RESOURCE_CLASS', noun[0].upper() + noun[1:])
        if self.template == 'backend':
            tokens['ARCH_STYLE'] = keys['backend.arch_style']
            if keys['backend.framework'] == 'express' and 'ENTRY_FILE' not in (self.spec.get('tokens') or {}) and 'ENTRY_FILE' not in (answers.get('tokens') or {}):
                tokens['ENTRY_FILE'] = 'src/server.ts'
        for key, token in (('auth.transport', 'AUTH_TRANSPORT'), ('frontend.ui_kit', 'UI_KIT_PACKAGE')):
            if truthy(keys.get(key)):
                tokens[token] = str(keys[key])
        if truthy(keys.get('i18n.multi')):
            tokens['I18N_MODE'] = 'multi-language'
        token_of_profile = {'frontend': 'FRONTEND_PROFILE', 'dotnet': 'DOTNET_PROFILE', 'lowlevel': 'LOWLEVEL_PROFILE', 'mobile': 'MOBILE_PROFILE'}
        if self.template in token_of_profile and self.profile:
            tokens[token_of_profile[self.template]] = self.profile
        tokens.setdefault('DESIGN_STYLE', self.style or tokens.get('UI_KIT_PACKAGE', ''))
        return tokens

    # assembly ---------------------------------------------------------------------------------------
    def add(self, gen, source):
        text = resolve_ifs(read(source), self.keys, source)
        self.files[gen] = NOTE.sub('', text)
        self.sources[gen] = os.path.relpath(source, KIT)

    def assemble_template(self, lane_paths):
        root = os.path.join(KIT, 'templates', self.template)
        for row in manifest_rows(os.path.join(root, 'MANIFEST.md')):
            if '&lt;' in row['gen']:      # one per provider: written by the agent from the skeleton
                continue
            if row['pkg'] not in ('—', '') and row['pkg'] != self.profile:
                continue
            if not cond(row['cond'], self.keys):
                self.skipped.append((row['gen'], row['cond']))
                continue
            if '*' in row['gen']:
                gen_dir, src_dir = posixpath.dirname(row['gen']), posixpath.dirname(row['src'])
                for name in sorted(os.listdir(os.path.join(root, src_dir))):
                    if name.endswith('.md'):
                        self.add(gen_dir + '/' + name, os.path.join(root, src_dir, name))
                continue
            if '&lt;chosen&gt;' in row['src']:
                if row['gen'] in lane_paths:
                    continue
                if not self.style:
                    self.problems.append(f"{row['gen']}: needs `style`, a slug of templates/{self.template}/design-styles/")
                    continue
                self.add(row['gen'], os.path.join(root, 'design-styles', self.style + '.md'))
                self.files[row['gen']] = re.sub(r'^# [^\n]*', '# Design Language: {{PROJECT_NAME}}', self.files[row['gen']], count=1)
                continue
            self.add(row['gen'], os.path.join(root, row['src']))
        def emitted(gen):
            return gen in self.files or ('*' in gen and any(f.startswith(posixpath.dirname(gen) + '/') for f in self.files))
        self.skipped = [s for i, s in enumerate(self.skipped) if not emitted(s[0]) and s[0] not in [x[0] for x in self.skipped[:i]]]

    def assemble_overlay(self, overlay):
        entries = []
        for row in overlay['rows']:
            if row['pkg'] in ('any', self.template) and cond(row['cond'], self.keys):
                self.add(row['gen'], os.path.join(overlay['folder'], row['src']))
                entries.append(row['gen'])
        return entries

    def instantiate_arch_style(self):
        doc = self.files.get('architecture/architecture.md')
        if self.template != 'backend' or not doc:
            return
        comment = re.search(r"<!-- GENERATOR: insert the chosen style's summary.*?-->", doc, re.S)
        if not comment:
            return
        variant = 'express/' if self.keys['backend.framework'] == 'express' else ''
        source = os.path.join(KIT, 'templates/backend', variant + 'architecture/architecture-styles.md')
        style = self.keys['backend.arch_style']
        m = re.search(r'^## \d+\. ' + re.escape(style) + r'\b[^\n]*\n(.*?)(?=^## )', read(source), re.S | re.M)
        if not m:
            self.problems.append(f'architecture style not in {source}: {style}')
            return
        body = resolve_ifs(m.group(1), self.keys, source).strip()
        section = f"## The chosen style: {style.replace('-', ' ')}\n\n{body}"
        self.files['architecture/architecture.md'] = doc[:comment.start()] + section + doc[comment.end():]

    def apply_hand_docs(self):
        hand = self.spec.get('hand')
        if not hand:
            return
        root = os.path.join(self.base, hand)
        for folder, _, names in os.walk(root):
            for name in names:
                path = os.path.join(folder, name)
                rel = os.path.relpath(path, root)
                self.files[rel] = read(path)
                self.sources[rel] = 'hand'

    def apply_fills(self):
        for doc, fills in (self.spec.get('fills') or {}).items():
            for needle, text in fills.items():
                hit = next((c for c in FILL_COMMENT.findall(self.files.get(doc, '')) if needle in c), None)
                if not hit:
                    self.problems.append(f'fill with no comment: {doc}: {needle}')
                    continue
                self.files[doc] = re.sub(re.escape(hit) + r'\n+' if not text else re.escape(hit), lambda _: text, self.files[doc], count=1)

    def apply_patches(self):
        for doc, old, new in self.spec.get('patches') or []:
            if old not in self.files.get(doc, ''):
                self.problems.append(f'patch with no match: {doc}: {old[:70]}')
                continue
            self.files[doc] = self.files[doc].replace(old, new)

    def fill_skipped_table(self):
        doc = self.files.get('MAINTENANCE_NOTES.md')
        if doc is None:
            return
        add_when = self.spec.get('addWhen') or {}
        table = '| Template row | Reason | Add when |\n|---|---|---|\n' + ''.join(
            f"| `{gen}` | `{condition}` is false | {add_when.get(gen, 'this tree moves framework' if 'backend.framework' in condition else 'the module lands')} |\n" for gen, condition in self.skipped)
        doc, n = re.subn(r'<!-- GENERATOR: one row per MANIFEST row skipped[^>]*-->\n+(?:\|[^\n]*\n)+', lambda m: table, doc, count=1)
        if not n:
            doc = doc.replace('<!-- SKIPPED -->\n', table)
        self.files['MAINTENANCE_NOTES.md'] = doc

    def fill_look(self):
        """a chosen look's sentence and decisions go into the design language (catalog/looks.md)"""
        doc = self.files.get('standards/design-language.md')
        if not self.look or doc is None:
            return
        m = re.search(r'^## ' + re.escape(self.look) + r'\n\n(.*?)\n\n(\|.*?\n)\n', read(os.path.join(KIT, 'catalog', 'looks.md')), re.S | re.M)
        if not m:
            self.problems.append(f'look not in catalog/looks.md: {self.look}')
            return
        for needle, text in (('sentence on the feel', f'Look `{self.look}`: {m.group(1)[0].lower()}{m.group(1)[1:]}'), ('3 to 5 decisions', m.group(2).rstrip('\n'))):
            hit = next((c for c in FILL_COMMENT.findall(doc) if needle in c), None)
            if hit:
                doc = doc.replace(hit, text, 1)
        self.files['standards/design-language.md'] = doc

    def fill_contrast(self):
        css = self.spec.get('tokensCss')
        doc = self.files.get('standards/design-language.md')
        if not css or doc is None:
            return
        measure = load_sibling('measure-contrast.py')
        theme = measure.read_tokens(os.path.join(self.base, css))
        for needle, text in (('brand members', measure.members_table(theme)), ('measured contrast', measure.contrast_table(theme, self.tokens.get('BRAND_COLOR')))):
            hit = next((c for c in FILL_COMMENT.findall(doc) if needle in c), None)
            if hit:
                doc = doc.replace(hit, text.rstrip('\n'), 1)
        self.files['standards/design-language.md'] = doc

    # INDEX ------------------------------------------------------------------------------------------
    def marker_false(self, mark):
        pm = re.search(r'\b([a-z-]+) profile', mark)
        if pm and self.profile and pm.group(1) != self.profile:
            return True
        cm = re.search(r'conditional: (.*)$', mark)
        return bool(cm and not cond(cm.group(1).replace('\\*', '*'), self.keys))

    def prune_bullet(self, match):
        """a bullet, with its continuation lines, ending in a marker: gone when false, unmarked when true"""
        bullet = match.group(0)
        m = re.search(r'\s*\*\(((?:[^()]|\([^)]*\))*)\)\*\s*$', bullet)
        if not m or not re.search(r'profile|conditional:', m.group(1)):
            return bullet
        return '\x00GONE\x00' if self.marker_false(m.group(1)) else bullet[:m.start()]

    def overlay_routing(self, overlays):
        rows = []
        for overlay, entries in overlays:
            own = [f"| {r['task']} | {r['docs']} |" for r in overlay['routing'] if r['pkg'] in ('any', self.template)]
            if not overlay['routing'] and entries and entries[0].startswith('domain/'):
                own = ['| Any feature of this product | ' + ', '.join('`' + e + '`' for e in entries) + ' |']
            rows += own
        rows += self.spec.get('routing') or []
        if self.template == 'frontend':    # this template's table links its paths, with arrows
            def as_links(row):
                head, _, rest = row[2:].rstrip(' |').partition(' | ')
                paths = re.findall(r'`([\w./-]+\.md)`', rest)
                return '| ' + head + ' | ' + ' → '.join(f'[{p}]({p})' for p in paths) + ' |' if paths else row
            rows = [as_links(r) for r in rows]
        return rows

    def build_index(self, overlay_groups, overlays):
        text = self.files['INDEX.md']
        generated = set(self.files)
        marker = re.compile(r'\s*\*\(((?:[^()]|\([^)]*\))*)\)\*')
        out = []
        for line in text.split('\n'):
            m = re.match(r'^\d+\. \[[^\]]+\]\(([^)]+)\)', line)
            if m:
                if m.group(1) not in generated:
                    continue
                last = marker.search(line)
                if last and line.rstrip().endswith(')*') and re.search(r'profile|conditional:', last.group(1)):
                    line = line[:last.start()]
                out.append(line)
                continue
            out.append(line)
        text = re.sub(r'^- [^\n]*(?:\n  +[^\n]*)*', self.prune_bullet, '\n'.join(out), flags=re.M)
        text = text.replace('\x00GONE\x00\n', '').replace('\x00GONE\x00', '')
        # overlay groups go after the template's standards groups
        groups = ''
        for title, entries in overlay_groups:
            if entries:
                groups += f'### {title}\n' + ''.join(f'0. [{path}]({path}) — {gloss}\n' for path, gloss in entries) + '\n'
        anchor = OVERLAY_ANCHOR.get(self.template)
        if groups and anchor:
            if anchor not in text:
                self.problems.append(f'INDEX has no {anchor} heading for the overlay groups')
            text = text.replace(anchor, groups + anchor, 1)
        # routing: overlay rows first; a false marker or a path this tree did not generate leaves its row
        rows = self.overlay_routing(overlays)
        m = re.search(r'(\| Task \| [^\n]*\n\|[-| ]+\|\n)', text)
        if m:
            text = text[:m.end()] + ''.join(r + '\n' for r in rows) + text[m.end():]
        head, sep, tail = text.partition('## Task routing') if '## Task routing' in text else (text, '', '')
        if not sep:
            m = re.search(r'^## [^\n]*[Rr]outing[^\n]*$', text, re.M)
            if m:
                head, sep, tail = text[:m.start()], m.group(0), text[m.end():]
        kept = []
        for line in tail.split('\n'):
            if not line.startswith('| ') or line.startswith('| Task') or line.startswith('|---') or ' | ' not in line:
                kept.append(line)
                continue
            task, _, cell = line[2:].rstrip(' |').partition(' | ')
            mm = marker.search(task)
            if mm and re.search(r'profile|conditional:', mm.group(1)):
                if self.marker_false(mm.group(1)):
                    continue
                task = marker.sub('', task)
            fragments = []
            drop_row = False
            had_path = False
            for i, (separator, fragment) in enumerate(split_cell(cell)):
                mm = marker.search(fragment)
                if mm and re.search(r'profile|conditional:', mm.group(1)):
                    if self.marker_false(mm.group(1)):
                        if i == 0:
                            drop_row = True
                        continue
                    fragment = marker.sub('', fragment)
                paths = fragment_paths(fragment)
                had_path = had_path or bool(paths)
                if paths and not all(p in generated for p in paths):
                    continue
                fragments.append((separator, fragment))
            if drop_row or (had_path and not any(fragment_paths(f) for _, f in fragments)):
                continue
            kept.append('| ' + task + ' | ' + ''.join(s + f if n else f for n, (s, f) in enumerate(fragments)) + ' |')
        text = head + sep + '\n'.join(kept)
        # empty groups, numbering
        lines = text.split('\n')
        final = []
        for n, line in enumerate(lines):
            if line.startswith('### '):
                j = n + 1
                while j < len(lines) and not lines[j].strip():
                    j += 1
                if j >= len(lines) or not re.match(r'^\d+\. ', lines[j]):
                    continue
            final.append(line)
        count = 0
        for i, line in enumerate(final):
            if re.match(r'^\d+\. ', line):
                count += 1
                final[i] = re.sub(r'^\d+\. ', f'{count}. ', line)
        self.files['INDEX.md'] = '\n'.join(final)

    # the whole package ------------------------------------------------------------------------------
    def generate(self, fill_missing=False):
        lane = read_overlay('lanes', self.lane) if self.lane and self.template == 'frontend' else None
        family = read_overlay('families', self.family) if self.family and self.family != 'none' and self.template in OVERLAY_ANCHOR else None
        lane_paths = {r['gen'] for r in lane['rows'] if r['pkg'] in ('any', self.template)} if lane else set()
        self.assemble_template(lane_paths)
        groups = []
        overlays = []
        given = self.spec.get('glosses') or {}
        if lane:
            listed = set(re.findall(r'\]\(([^)]+)\)', self.files.get('INDEX.md', '')))   # a doc replaced in place keeps the template's row
            emitted = self.assemble_overlay(lane)
            shown = [p for p in emitted if p != 'standards/design-language.md' and p not in listed]
            groups.append(('UI kit lane', [(p, given.get(p) or lane['glosses'].get(p) or gloss_from_doc(self.files[p])) for p in shown]))
            overlays.append((lane, shown))
        if family:
            emitted = self.assemble_overlay(family)
            if 'domain/product-family.md' in self.files:
                self.files['domain/product-family.md'] = re.sub(r'^## When to pick this family\n.*?(?=^## )', '', self.files['domain/product-family.md'], flags=re.S | re.M)
            groups.insert(0, ('Product family', [(p, given.get(p) or family['glosses'].get(p) or gloss_from_doc(self.files[p])) for p in emitted]))
            overlays.insert(0, (family, emitted))
        self.instantiate_arch_style()
        self.apply_hand_docs()
        self.apply_fills()
        self.fill_look()
        self.apply_patches()
        self.fill_skipped_table()
        self.fill_contrast()
        self.build_index(groups, overlays)
        emitted = set(self.files)
        output = {}
        missing = {}
        for gen, text in self.files.items():
            for token, value in self.tokens.items():
                text = text.replace('{{' + token + '}}', str(value))
            for token in re.findall(r'\{\{([A-Z0-9_]+)\}\}', text):
                missing.setdefault(token, set()).add(gen)
            if fill_missing:
                text = re.sub(r'\{\{[A-Z0-9_]+\}\}', 'x', text)
            output[gen] = rewrite_links(gen, text, emitted) if gen.endswith('.md') else text
        self.files = output
        if not fill_missing:
            for token, docs in sorted(missing.items()):
                self.problems.append(f'token without a value: {{{{{token}}}}} ({len(docs)} docs, first {sorted(docs)[0]})')

    def stamp(self):
        hidden = ('product.family', 'frontend.lane', 'frontend.look', PROFILE_KEYS.get(self.template))
        return {
            'schemaVersion': 1, 'kit': 'altek-context', 'kitVersion': kit_version(), 'generatedAt': self.date, 'upgradedAt': None, 'adaptedFrom': None,
            'template': self.template, 'profile': self.profile, 'family': self.family, 'lane': self.lane,
            'uiKit': self.tokens.get('UI_KIT_VERSION') if self.lane == 'altek-ui' else None, 'style': self.style, 'look': self.look, 'docLanguage': 'en',
            'conditions': {k: v for k, v in self.keys.items() if k not in hidden},
        }

    def agent_body(self):
        agent = self.spec.get('agent') or {}
        t = self.tokens
        slug = posixpath.basename(self.dir) if self.dir != '.' else t.get('PROJECT_SLUG', 'project')
        line = {
            'frontend': f"Visual language: {t.get('DESIGN_STYLE')} — see ai-context/standards/design-language.md",
            'lowlevel': f"Language: {self.keys.get('lowlevel.language')} {t.get('CPP_STD') or t.get('C_STD')} · profile {self.profile}",
            'dotnet': f".NET {t.get('DOTNET_TFM')} · profile {self.profile} · layout {t.get('DOTNET_LAYOUT')}",
            'unity-game': f"Unity {t.get('UNITY_VERSION')} · {t.get('RENDER_PIPELINE')} · {t.get('PLATFORMS')}",
            'mobile': f"Flutter {t.get('FLUTTER_VERSION')} · profile {self.profile} · state {t.get('STATE_MGMT')} · style {t.get('DESIGN_STYLE')}",
            'agent': f"Bash · runner {self.keys.get('agent.runner')} · gateway {'yes' if truthy(self.keys.get('agent.gateway')) else 'no'} · read path only",
        }.get(self.template)
        head = agent.get('head') or (f'# {slug}: agent instructions\n\nRead `ai-context/INDEX.md` before generating code: it routes every task to the docs that govern it.' + (f'\n{line}' if line else ''))
        m = re.search(r'^## [^\n]*Rules[^\n]*\n(.*?)^## ', self.files['INDEX.md'], re.S | re.M)
        rules = [l for l in m.group(1).split('\n') if l.startswith('- ')] if m else []
        picks = agent.get('digest')
        digest = [next((r for r in rules if p in r), None) for p in picks] if picks else rules[:8]
        if None in digest:
            self.problems.append('agent digest names a rule the INDEX Rules summary does not have: ' + picks[digest.index(None)])
            digest = [r for r in digest if r]
        digest = [re.sub(r'\]\(([^)]+)\)', r'](ai-context/\1)', r) for r in digest]
        tail = agent.get('tail') or '## Maintenance\n\nArchitecture or contract changed → update the relevant ai-context doc in the same task (triggers: `ai-context/MAINTENANCE_NOTES.md`).\n'
        return head + '\n\n## Rules digest (subset of the INDEX Rules summary)\n\n' + '\n'.join(digest) + '\n\n' + tail

    def write_to(self, out):
        root = os.path.normpath(os.path.join(out, self.dir))
        target = os.path.join(root, 'ai-context')
        shutil.rmtree(target, ignore_errors=True)
        for gen, text in self.files.items():
            write(os.path.join(target, gen), text)
        write(os.path.join(target, 'context.stamp.json'), json.dumps(self.stamp(), indent=2, ensure_ascii=False) + '\n')
        body = self.agent_body()
        write(os.path.join(root, 'CLAUDE.md'), body)
        write(os.path.join(root, 'AGENTS.md'), MIRROR + body)
        return root

    def todo(self):
        found = []
        for gen, text in sorted(self.files.items()):
            for comment in FILL_COMMENT.findall(text):
                found.append((gen, ' '.join(comment.split())[:110]))
        return found


# Runs ----------------------------------------------------------------------------------------------

def packages_of(answers):
    return answers.get('packages') or [{k: v for k, v in answers.items() if k not in ('date', 'tokens', 'router')} | {'tokens': answers.get('tokens') or {}}]


def run(answers_path, out, force, strict):
    answers = json.loads(read(answers_path))
    base = os.path.dirname(os.path.abspath(answers_path))
    built = []
    failed = False
    for spec in packages_of(answers):
        pkg = Package(answers, spec, base)
        pkg.generate()
        built.append(pkg)
        for problem in pkg.problems:
            print(f'{pkg.dir}: {problem}')
            failed = True
    if failed:
        print('nothing written: answer the above, then run again')
        return 2
    for pkg in built:
        target = os.path.join(out, pkg.dir, 'ai-context')
        if os.path.exists(target) and not force:
            print(f'{target} exists: a generated tree is extended by hand, or replaced with --force')
            return 2
    router = answers.get('router')
    if router:
        text = read(os.path.join(base, router)) if router.endswith('.md') else router
        write(os.path.join(out, 'CLAUDE.md'), text)
        write(os.path.join(out, 'AGENTS.md'), MIRROR + text)
    pending = 0
    for pkg in built:
        pkg.write_to(out)
        todo = pkg.todo()
        pending += len(todo)
        print(f'{pkg.dir}: {len(pkg.files)} docs, {sum(1 for v in pkg.sources.values() if v == "hand")} by hand, {len(pkg.skipped)} rows skipped, {len(todo)} comments to fill')
        if pkg.keys.get('backend.framework') == 'express':
            print(f'  still by hand: the per-doc deltas of architecture/express-mapping.md, on every doc without an Express twin')
        for gen, comment in todo:
            print(f'  {gen}: {comment}')
    return 1 if strict and pending else 0


# Self-test: every template, a spread of answers, the generation checks in draft mode ---------------

BE = {'auth.enabled': True, 'auth.transport': 'cookie', 'auth.rbac': True, 'auth.admin_surface': True, 'ops.ci': 'gitlab'}
FE = {'auth.enabled': True, 'auth.transport': 'cookie', 'auth.rbac': True, 'auth.admin_surface': True, 'frontend.rendering': 'spa'}
ALL_UI = {'lane': 'altek-ui', 'profile': 'admin'}
SCENARIOS = [
    dict(name='crm-backend', template='backend', family='crm', keys=dict(BE, **{'auth.transport': 'dual', 'auth.scoped_roles': True, 'modules.multi_tenancy': True, 'modules.jobs': True, 'modules.queues': True, 'modules.email': True, 'modules.push': True, 'modules.uploads': True, 'modules.search': True, 'modules.notifications': True, 'modules.realtime': 'sse', 'integrations.webhooks_inbound': True, 'frontend.lead_capture': True, 'backend.multi_process': True, 'backend.arch_style': 'modular-monolith'})),
    dict(name='crm-admin', template='frontend', family='crm', look='quiet-enterprise', keys=dict(FE, **{'frontend.boards': True, 'frontend.field_screens': True, 'modules.realtime': 'sse', 'modules.uploads': True, 'modules.notifications': True, 'modules.push': True}), **ALL_UI),
    dict(name='erp-backend', template='backend', family='erp', keys=dict(BE, **{'modules.multi_tenancy': True, 'auth.scoped_roles': True, 'auth.step_up_levels': True, 'backend.approvals': True, 'backend.module_manifest': True, 'backend.ledgers': True, 'backend.multi_process': True, 'backend.runtime_db_config': True, 'modules.jobs': True, 'modules.email': True, 'modules.uploads': True, 'modules.notifications': True, 'modules.data_classification': True, 'modules.secrets_ref': True, 'modules.realtime': 'sse', 'integrations.webhooks_outbound': True})),
    dict(name='erp-admin', template='frontend', family='erp', keys=dict(FE, **{'auth.scoped_roles': True, 'auth.step_up_levels': True, 'frontend.scope_selector': True, 'frontend.field_screens': True, 'frontend.document_editor': True, 'frontend.boards': True, 'backend.approvals': True, 'modules.realtime': 'sse', 'modules.uploads': True, 'frontend.generic_resources': True}), **ALL_UI),
    dict(name='ops-backend', template='backend', family='ops-platform', keys=dict(BE, **{'auth.session_model': 'server_session', 'auth.step_up_levels': True, 'auth.scoped_roles': True, 'auth.two_factor': True, 'backend.multi_process': True, 'modules.jobs': True, 'modules.realtime': 'sse', 'modules.secrets_ref': True, 'modules.data_classification': True, 'modules.ops.registry': True, 'modules.ops.monitor': True, 'modules.ops.ssh': True, 'integrations.gitlab': True, 'integrations.healthchecks': True, 'backend.arch_style': 'hexagonal'})),
    dict(name='ops-panel', template='frontend', family='ops-platform', keys=dict(FE, **{'auth.step_up_levels': True, 'modules.realtime': 'sse'}), **ALL_UI),
    dict(name='store-backend', template='backend', family='ecommerce', keys=dict(BE, **{'backend.framework': 'express', 'ops.ci': 'github', 'modules.payments': True, 'modules.email': True, 'modules.jobs': True, 'modules.uploads': True, 'integrations.webhooks_inbound': True})),
    dict(name='store-front', template='frontend', family='ecommerce', lane='hand-built', profile='ui', style='minimalism', keys={'auth.enabled': True, 'auth.transport': 'cookie', 'frontend.rendering': 'next'}),
    dict(name='site-public', template='frontend', family='corporate-site', lane='hand-built', profile='ui', style='editorial-big-type', keys={'frontend.rendering': 'next', 'frontend.lead_capture': True, 'theme.dark': True}),
    dict(name='clinic-site', template='frontend', family='health-tourism', lane='hand-built', profile='ui', style='editorial-soft', keys={'frontend.rendering': 'next', 'frontend.lead_capture': True, 'frontend.cms': True, 'i18n.multi': True}),
    dict(name='clinic-panel', template='frontend', family='health-tourism', keys=dict(FE, **{'frontend.cms': True, 'frontend.generic_resources': True, 'modules.uploads': True, 'i18n.multi': True}), **ALL_UI),
    dict(name='clinic-backend', template='backend', family='health-tourism', keys=dict(BE, **{'backend.generic_crud': True, 'frontend.lead_capture': True, 'integrations.site_revalidation': True, 'modules.jobs': True, 'modules.email': True, 'modules.uploads': True, 'i18n.multi': True, 'modules.realtime': 'ws', 'backend.arch_style': 'cqrs-lite', 'backend.device_identity': True})),
    dict(name='tour-admin', template='frontend', family='travel-agency', keys=dict(FE, **{'frontend.boards': True, 'frontend.field_screens': True, 'frontend.cms': True, 'modules.uploads': True}), **ALL_UI),
    dict(name='recruit-panel', template='frontend', family='recruiting', lane='hand-built', profile='admin', style='enterprise-clean', keys=dict(FE, **{'modules.uploads': True})),
    dict(name='minimal-express', template='backend', keys={'backend.framework': 'express'}),
    dict(name='minimal-nest', template='backend', keys={}),
    dict(name='dotnet-engine', template='dotnet', profile='engine', keys={'dotnet.layout': 'clean', 'dotnet.grpc': 'server', 'dotnet.logging': 'mel', 'dotnet.test_framework': 'xunit3', 'dotnet.trading': True, 'dotnet.simd': True}),
    dict(name='dotnet-service', template='dotnet', profile='service', keys={'dotnet.layout': 'vertical-slice', 'dotnet.http': 'minimal-api', 'dotnet.data': 'efcore', 'dotnet.logging': 'serilog', 'dotnet.jobs': 'quartz', 'auth.enabled': True}),
    dict(name='low-embedded', template='lowlevel', profile='embedded', keys={'lowlevel.language': 'c', 'lowlevel.target': 'mcu-rtos', 'lowlevel.rtos': 'zephyr', 'lowlevel.safety_standard': 'misra-c', 'lowlevel.ota': True, 'lowlevel.connectivity.mqtt': True}),
    dict(name='low-trading', template='lowlevel', profile='trading', keys={'lowlevel.language': 'cpp', 'lowlevel.target': 'linux-server', 'lowlevel.latency_class': 'low', 'lowlevel.safety_standard': 'core-guidelines', 'lowlevel.kernel_bypass': 'none', 'lowlevel.rust': True}),
    dict(name='mobile-consumer', template='mobile', profile='consumer', style='material-you', keys={'mobile.state': 'riverpod', 'mobile.backend': 'rest', 'mobile.offline': 'cache', 'mobile.local_db': 'drift', 'mobile.crash_reporter': 'sentry', 'mobile.ci': 'github-actions', 'auth.enabled': True, 'mobile.push': True, 'mobile.iap': True}),
    dict(name='mobile-enterprise', template='mobile', profile='enterprise', style='enterprise-clean', keys={'mobile.state': 'bloc', 'mobile.backend': 'rest', 'mobile.offline': 'offline-first', 'mobile.local_db': 'drift', 'mobile.crash_reporter': 'sentry', 'mobile.ci': 'codemagic', 'auth.enabled': True, 'auth.sso': True, 'mobile.mdm': True}),
    dict(name='unity-single', template='unity-game', keys={'unity.render_pipeline': 'urp', 'unity.ui': 'uitk', 'unity.platform.pc': True, 'unity.input_system': True, 'unity.ci': 'gameci'}),
    dict(name='unity-multi', template='unity-game', keys={'unity.render_pipeline': 'urp', 'unity.ui': 'mixed', 'unity.platform.steam': True, 'unity.platform.mobile': True, 'unity.steam': True, 'unity.multiplayer': True, 'unity.netcode': 'ngo', 'unity.dedicated_server': True, 'unity.ugs.relay': True}),
    dict(name='agent', template='agent', keys={'agent.gateway': True, 'agent.manifest': True, 'agent.runner': 'rootless', 'agent.systemd': True, 'agent.deploy_gates': True, 'ops.ci': 'gitlab'}),
]


def self_test():
    validate = load_sibling('validate-generated.py')
    failed = 0
    with tempfile.TemporaryDirectory() as tmp:
        for scenario in SCENARIOS:
            spec = {k: v for k, v in scenario.items() if k != 'name'}
            spec['dir'] = scenario['name']
            answers = {'date': '2026-01-01', 'tokens': {'PROJECT_NAME': 'Self Test', 'ONE_LINE_DESCRIPTION': 'kit self-test', 'RESOURCE': 'item', 'DOMAIN_A': 'orders', 'DOMAIN_B': 'customers', 'PROVIDER': 'stripe', 'BRAND_COLOR': '#026F87'}}
            pkg = Package(answers, spec, tmp)
            try:
                pkg.generate(fill_missing=True)
                root = pkg.write_to(tmp)
                rows = validate.validate(root, draft=True)
            except Exception as error:     # a kit defect, reported per scenario
                failed += 1
                print(f"{scenario['name']:18} ERROR {error}")
                continue
            bad = [r for r in rows if r[2] == 'FAIL']
            problems = pkg.problems
            failed += 1 if bad or problems else 0
            lines = pkg.files['INDEX.md'].count('\n')
            print(f"{scenario['name']:18} {'FAIL' if bad or problems else 'ok  '} {len(pkg.files):3} docs · INDEX {lines:3} lines · {len(pkg.skipped):3} skipped")
            for problem in problems:
                print(f'   ! {problem}')
            for row in bad:
                print(f'   ! check {row[0]} {row[1]}')
                for detail in row[3][:6]:
                    print(f'       {detail}')
    print(f'self-test: {len(SCENARIOS)} scenarios, {failed} failed')
    return 1 if failed else 0


def main():
    parser = argparse.ArgumentParser(description='Assemble a generated ai-context tree from the kit.')
    parser.add_argument('--answers')
    parser.add_argument('--out', default='.')
    parser.add_argument('--force', action='store_true', help='replace an existing ai-context/')
    parser.add_argument('--strict', action='store_true', help='exit 1 while a GENERATOR or fill comment remains')
    parser.add_argument('--self-test', action='store_true')
    args = parser.parse_args()
    if args.self_test:
        return self_test()
    if not args.answers:
        parser.error('--answers or --self-test')
    return run(args.answers, args.out, args.force, args.strict)


if __name__ == '__main__':
    sys.exit(main())
