#!/usr/bin/env python3
"""Print the `## Measured contrast` table of a `standards/design-language.md`, from a tokens CSS file.

    tool/measure-contrast.py <tokens.css> [--seed '#026F87'] [--members] [--check]

sRGB relative luminance, WCAG ratios, the worst ground of each row deciding its verdict. Light is `:root`, dark is
`[data-theme="dark"]`; `var()` is followed. A value the browser computes (`color-mix()`, `color()`, `oklch()`) is left
out and named. `--members` prints the brand and neutral values instead; `--check` exits 1 on a failing row.
Python 3 standard library only.
"""
import argparse
import re
import sys

GROUND_NAMES = ['--bg-app', '--bg', '--surface', '--surface-1', '--surface-2', '--surface-3']
RING_NAMES = ['--brand-ring', '--focus-ring', '--ring']
LABEL_NAMES = ['--brand-fg', '--on-brand']
BRAND_MEMBERS = [
    ('--brand', 'primary fill, selected tab underline'),
    ('--brand-fg', 'text ON the brand fill: whichever passes on that fill'),
    ('--brand-ink', 'words in the brand colour: links, ghost buttons'),
    ('--brand-hover', 'pressed state of the primary fill'),
    ('--brand-soft', 'selected row, applied chip'),
    ('--brand-tint', 'icon tile'),
    ('--brand-ring', '2 px focus ring'),
    ('--brand-on-dark', 'brand on the dark shell: the active nav bar'),
    ('--bg-app', 'app ground'),
    ('--surface', 'card and panel'),
    ('--surface-2', 'inset, table head'),
    ('--fg', 'body text'),
    ('--shell-bg', 'the shell'),
]


def read_tokens(path):
    with open(path, encoding='utf-8') as f:
        css = re.sub(r'/\*.*?\*/', '', f.read(), flags=re.S)
    light = {}
    dark = {}
    for selector, body in re.findall(r'([^{}]+)\{([^{}]*)\}', css):
        target = dark if 'data-theme="dark"' in selector else light if ':root' in selector else None
        if target is None:
            continue
        for name, value in re.findall(r'(--[\w-]+)\s*:\s*([^;]+);', body):
            target[name] = value.strip()
    merged = dict(light)
    merged.update(dark)
    return {'light': light, 'dark': merged}


def resolve(tokens, name, depth=0):
    value = tokens.get(name)
    while value and depth < 12:
        m = re.fullmatch(r'var\(\s*(--[\w-]+)\s*(?:,\s*(.+))?\)', value)
        if not m:
            return value
        value = tokens.get(m.group(1)) or m.group(2)
        depth += 1
    return value


def to_rgb(value):
    if not value:
        return None
    value = value.strip()
    m = re.fullmatch(r'#([0-9a-fA-F]{3,8})', value)
    if m:
        h = m.group(1)
        if len(h) in (3, 4):
            if len(h) == 4 and h[3].lower() != 'f':
                return None
            return tuple(int(c * 2, 16) for c in h[:3])
        if len(h) == 8 and h[6:].lower() != 'ff':
            return None
        return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) if len(h) in (6, 8) else None
    m = re.fullmatch(r'rgba?\(\s*(\d+)[ ,]+(\d+)[ ,]+(\d+)\s*(?:[,/]\s*([\d.]+%?))?\s*\)', value)
    if m:
        alpha = m.group(4)
        if alpha and alpha not in ('1', '1.0', '100%'):
            return None
        return tuple(int(m.group(i)) for i in (1, 2, 3))
    return None


def luminance(rgb):
    def channel(c):
        c /= 255
        return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = (channel(c) for c in rgb)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def ratio(a, b):
    la, lb = luminance(a), luminance(b)
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)


def color(theme, name):
    return to_rgb(resolve(theme, name))


def first_present(theme, names):
    return next((n for n in names if color(theme, n)), None)


def measure_row(theme, fg, grounds):
    front = color(theme, fg) if fg.startswith('--') else to_rgb(fg)
    if not front:
        return None
    values = [ratio(front, color(theme, g)) for g in grounds if color(theme, g)]
    return values or None


def fmt(values):
    return 'n/a' if not values else ' / '.join(f'{v:.2f}' for v in values)


def contrast_rows(themes, seed=None):
    light, dark = themes['light'], themes['dark']
    grounds = [g for g in GROUND_NAMES if color(light, g)][:3]
    shown = ' / '.join(f'`{g}`' for g in grounds)
    rows = []
    unmeasured = []

    def add(label, fg_light, fg_dark, on, floor, word):
        lv = measure_row(light, fg_light, on)
        dv = measure_row(dark, fg_dark, on) if fg_dark else None
        if lv is None and dv is None:
            unmeasured.append(label)
            return
        worst = min((lv or []) + (dv or []))
        rows.append((label, fmt(lv), fmt(dv), f'{word} ✓' if worst >= floor else 'FAIL'))

    first = True
    for name, floor, word in (('--fg', 4.5, 'body'), ('--fg-muted', 4.5, 'body'), ('--fg-subtle', 4.5, 'body')):
        if color(light, name):
            add(f'`{name}` on {shown if first else "the same grounds"}', name, name, grounds, floor, word)
            first = False
    if '--brand-ink' in light:
        add('`--brand-ink` on the same grounds (links, ghost buttons)', '--brand-ink', '--brand-ink', grounds, 4.5, 'text')
        add('`--brand` on `--surface` (the fill)', '--brand', '--brand', ['--surface'] if color(light, '--surface') else grounds, 3, 'non-text')
    else:
        add('`--brand` on the same grounds (links, actions)', '--brand', '--brand', grounds, 4.5, 'text')
    label = first_present(light, LABEL_NAMES)
    if label:
        add('primary-action label on `--brand`', label, label, ['--brand'], 4.5, 'text')
    ring = first_present(light, RING_NAMES)
    if ring:
        add('focus ring on the same grounds', ring, ring, grounds, 3, 'non-text')
        if color(light, '--shell-bg'):
            add('focus ring on the shell (`--shell-bg`)', ring, ring, ['--shell-bg'], 3, 'non-text')
    if seed and to_rgb(seed):
        add(f'raw `{seed}` on `{grounds[0]}`', seed, None, grounds[:1], 4.5, 'text')
    for name in ('--warning', '--danger', '--success'):
        if color(light, name):
            add(f'`{name}` on the same grounds', name, name, grounds, 4.5, 'text')
    return rows, unmeasured


def contrast_table(themes, seed=None):
    rows, unmeasured = contrast_rows(themes, seed)
    lines = ['| Pair | Light | Dark | Verdict |', '|---|---:|---:|---|']
    lines += [f'| {a} | {b} | {c} | {d} |' for a, b, c, d in rows]
    if unmeasured:
        lines += ['', 'Not measured, the browser computes them: ' + ', '.join(unmeasured) + '.']
    return '\n'.join(lines) + '\n'


def members_table(themes):
    light, dark = themes['light'], themes['dark']
    lines = ['| Member | Light | Dark | Role |', '|---|---|---|---|']
    for name, role in BRAND_MEMBERS:
        if name in light or name in dark:
            lv, dv = resolve(light, name), resolve(dark, name)
            lines.append(f"| `{name}` | `{lv if to_rgb(lv) else 'computed'}` | `{dv if to_rgb(dv) else 'computed'}` | {role} |")
    return '\n'.join(lines) + '\n'


def main():
    parser = argparse.ArgumentParser(description='Print the measured contrast table of a tokens CSS file.')
    parser.add_argument('tokens')
    parser.add_argument('--seed', help='the raw brand seed, as hex')
    parser.add_argument('--members', action='store_true', help='print the brand and neutral values instead')
    parser.add_argument('--check', action='store_true', help='exit 1 on a failing row')
    args = parser.parse_args()
    themes = read_tokens(args.tokens)
    print(members_table(themes) if args.members else contrast_table(themes, args.seed), end='')
    return 1 if args.check and any(r[3] == 'FAIL' for r in contrast_rows(themes, args.seed)[0]) else 0


if __name__ == '__main__':
    sys.exit(main())
