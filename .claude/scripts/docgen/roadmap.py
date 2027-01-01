# Delivered by the agent packet and kept as shipped: a project's lint and format rules do not apply here (0.316.1).
# ruff: noqa
# fmt: off
"""The roadmap: read from the tracker, the specs' status lines and docs/roadmap-notes.toml, written as Markdown, JSON and a page.

The notes file holds what no other file says: themes, order, decisions, target dates, corrected states, and items that are in no
tracker. The tracker is only read. An item's id is the tracker's own, else the one the last roadmap.json gave it, else the next number.
"""
import collections
import html
import itertools
import json
import os
import posixpath
import re
import subprocess
import tomllib
import unicodedata

import core
from core import BY_SCRIPT, Problem, by_hand, guard, old_stamp, q, stale, typed

NOTES = 'docs/roadmap-notes.toml'
NO_MARK = (None, None, None)
TRACKERS = ('TODO.md', 'docs/TODO.md', 'BACKLOG.md', 'docs/BACKLOG.md', 'ROADMAP.md')
STATES = {
    'exploring': 'the problem is real; the shape is not known',
    'planned': 'agreed; not started',
    'designed': 'its spec is graded A or B; nothing built yet',
    'in progress': 'someone is working on it',
    'blocked': 'waiting on something named',
    'done': 'landed',
    'deferred': 'not now; may return',
    'rejected': 'decided against',
    'superseded': 'replaced',
    'unknown': 'no rule could classify it: listed, never guessed',
}
ENDED = ('done', 'rejected', 'superseded')
RULES = (
    ('ticked', 'The tracker item is ticked: `done`, whatever the notes say'),
    ('notes', 'The notes give the state, with its source'),
    ('spec', "The item's spec has a status line that records grade A or B: `designed`"),
    ('open', 'An open tracker item: `%s`'),
    ('none', 'None of the above: `unknown`'),
)
TOP = {'project': str, 'tracker': list, 'specs': str, 'output': str, 'id_prefix': str, 'open_state': str, 'intro': str, 'carried_over': str,
       'states': dict, 'sections': dict, 'theme': list, 'item': list, 'decided': list, 'remark': list}
THEME = {'id': str, 'title': str, 'text': str, 'parent': str, 'source': str, 'target': str, 'target_source': str, 'requires': list}
ITEM = {'id': str, 'title': str, 'was': str, 'match': str, 'state': str, 'source': str, 'spec': str, 'parent': str, 'requires': list,
        'note': str, 'started': str, 'finished': str, 'target': str, 'target_source': str}
DECIDED = {'when': str, 'decision': str, 'source': str}

BOX = re.compile(r'^(\s*)(?:[-*+]|\d+[.)])\s+\[([ xX])\]\s+(\S.*)$')
ODD_BOX = re.compile(r'^\s*(?:[-*+]|\d+[.)])\s*\[[ xX~/>?!-]?\](?!\()|^[\s>]*(?:[-*+]\s*)?\[[ xX]\](?!\()|\|\s*\[[ xX]\](?!\()')      # looks like one, but BOX does not read it
BULLET = re.compile(r'^(\s*)(?:[-*+]|\d+[.)])\s')
FENCE = re.compile(r'^\s*(`{3,}(?=[^`]*$)|~{3,})')
TAG = r'[A-Z]{1,10}(?:-\d|\d)[\d-]*'
LEADING_TAG = re.compile(r'^(\*\*)?(%s)(?:[.:]|(?<=\w)[.:]?\*\*[.:]|[.:]\*\*) +(?=\S)' % TAG)      # with its `.` or `:`, or "UTF-8 names" would be an id
PAREN_TAG = re.compile(r'\*\((%s)[.,)]' % TAG)
DAY = r'(\d{4}-\d\d-\d\d)'
GRADE = re.compile(r'\b(?i:graded?):?\s+\**([A-D])\b(?!\s+(?:few|second|third|lot|time|single)\b)')
HEDGED = re.compile(r"\b(?:not|never|cannot|target|expect\w*|should|will|would|until|before|if|when|once|pending|aims?|goal|needs?|to be|previous(?:ly)?|former(?:ly)?|earlier|aiming|hop(?:e|es|ing)|could|may|might)\b|n['\u2019]t\b", re.I)

Task = collections.namedtuple('Task', 'path section anchor line ticked tag title started finished')
Tasks = collections.namedtuple('Tasks', 'items nested odd heads')      # the last three: line numbers, texts, line numbers


# ---- the sources

def unmarked(title):
    """A title without the status symbols before it (a coloured dot, a tick): a changed symbol must not change the item's id."""
    n = 0
    while n < len(title) and (title[n].isspace() or unicodedata.category(title[n]) in ('So', 'Mn', 'Sk')):
        n += 1
    return title[n:] or title


def read_tasks(text, path):
    """The checkbox items of a tracker. A box under another box is a step of that item; one under a plain bullet is an item."""
    tasks, nested, odd, heads, section, place = [], [], [], [], '', ''
    fence, comment, owner, anchors = '', False, None, collections.Counter()
    lines = text.split('\n')
    for n, line in enumerate(lines):
        mark = FENCE.match(line)
        if fence:
            if mark and mark.group(1).startswith(fence) and not line.strip(' \t`~'):
                fence = ''
            continue
        if mark and not comment:
            fence = mark.group(1)
            continue
        if comment or line.lstrip().startswith('<!--'):
            comment = '-->' not in line
            continue
        if '<!--' in line and '-->' not in line.split('<!--')[-1]:      # opened after the text of a line, and closed in the same paragraph
            comment = any('-->' in x for x in itertools.takewhile(str.strip, lines[n + 1:]))
        if re.match(r'^(<{7}|>{7}) ', line):
            raise Problem('%s holds the marks of a merge conflict (%s): settle it first' % (path, line[:40]))
        head = re.match(r'^#{1,6}\s+(.*?)\s*#*$', line)
        if head:
            section, owner = head.group(1), None
            place = core.anchor(section)
            anchors[place] += 1
            place += '-%d' % (anchors[place] - 1) if anchors[place] > 1 else ''
            heads.append(n)
        m, bullet = BOX.match(line), BULLET.match(line)
        indent = len(bullet.group(1).expandtabs(4)) if bullet else 0
        if not m:
            if ODD_BOX.search(re.sub(r'`[^`]*`', '', line)):
                odd.append(line.strip())
            if owner is not None and not bullet and re.match(r'\S', line) and n and not lines[n - 1].strip():
                owner = None      # a new paragraph ends the list
            if bullet and owner is not None and indent <= owner + 1:
                owner = None
            continue
        if owner is not None and indent > owner + 1:
            nested.append(n)
            continue
        owner = indent
        words = [m.group(3).strip()]
        for more in lines[n + 1:]:
            if not more.strip() or BULLET.match(more) or FENCE.match(more) or re.match(r'^#|^\s*<!--|^\s*(?:-{2,}|={2,}|\*{3,}|_{3,})\s*$', more):
                break
            words.append(more.strip())
        body = re.sub(r'\s*<!--.*?(?:-->|$)', '', ' '.join(words)) if comment else re.sub(r'\s*<!--.*?-->', '', ' '.join(words))
        tag = LEADING_TAG.match(body)
        if tag:
            whole = tag.group(1) and '**' in tag.group()[2:]      # `**T7.** Title`, not `**T7. Title**`
            body = ('' if whole else tag.group(1) or '') + body[tag.end():]
        masked = re.sub(r'`[^`]*`', lambda c: '`' * len(c.group()), body)      # a `**/*.md` in code ends no bold text
        bold = re.match(r'^[^\w*`]{0,3}\*\*(.+?)\*\*', masked)
        title = body[bold.start(1):bold.end(1)] if bold else re.split(r'(?<=\w)(?<!\.\w)\. (?!\d)|(?<=\S) — ', body)[0]
        rest = body[bold.end():] if bold else body
        paren = None if tag else PAREN_TAG.search(rest)
        new, done = re.search(r'\bNew ' + DAY, rest), re.search(r'\b(?:Done|Closed)\b[^)*]{0,30}?' + DAY, rest, re.I)
        title = unmarked(core.plain(title).rstrip('.').strip())
        ticked = m.group(2) != ' '
        tasks.append(Task(path, section, place, n, ticked, tag.group(2) if tag else paren.group(1) if paren else None,
                          title if len(title) <= 160 else title[:157].rstrip() + '...',
                          new and new.group(1), done.group(1) if done and ticked else None))
    if fence or comment:
        odd.append('%s is never closed, so every line after it was left out' % ('a code block' if fence else 'a comment'))
    return Tasks(tasks, nested, odd, heads)


def spec_grade(text):
    """(has a status line, the last grade in it that stands or None, whether it names a grade that may not stand)."""
    m = re.search(r'\*\*Status:?\*\*:?(.*(?:\n(?!\s*\n|\s*[-*#]).*)*)', '\n'.join(text.split('\n')[:60]))
    clauses = re.split(r'[.;,()\u00b7](?=\**(?:\s|$))|(?<=\s)\(', m.group(1).replace('\n', ' ')) if m else []
    found = []
    for c in clauses:
        for g in GRADE.finditer(c):
            head, tail = c[:g.start()], re.split(r'\s[\u2014\u2013/-]+\s', c[g.end():])[0]
            # `graded B` says it happened. A bare `grade B` counts only as a statement of its own: "grade B required" is a wish.
            alone = g.group().lower().startswith('graded') or not re.split(r'[:\u2014\u2013]\s', head)[-1].strip(' *_') and not re.search(r'\w', tail)
            found.append((g.group(1), not alone or bool(HEDGED.search(head + ' ' + tail))))
    stands = [g for g, hedged in found if not hedged]
    return bool(m), stands[-1] if stands else None, len(stands) < len(found)


def read_notes(root):
    text = core.read(root, NOTES)
    try:
        data = tomllib.loads(text)
    except tomllib.TOMLDecodeError as e:
        raise Problem('%s is not valid TOML: %s' % (NOTES, e))
    wrong = []
    notes = typed(data, TOP, NOTES, wrong)
    for name, kinds, need in (('theme', THEME, ('id', 'title')), ('item', ITEM, ()), ('decided', DECIDED, ('decision',))):
        rows = []
        for n, row in enumerate(notes.get(name, []), 1):
            where = '%s [[%s]] %s' % (NOTES, name, row.get('id') or row.get('match') or n if isinstance(row, dict) else n)
            row = typed(row, kinds, where, wrong)
            wrong += ['%s: `%s` is missing' % (where, k) for k in need if not row.get(k)]
            if name == 'item':
                if not row.get('match') and not (row.get('id') and row.get('title')):
                    wrong.append('%s: give `match` (the title of a tracker item, or its id), or an `id` and a `title` of its own' % where)
                if row.get('match') and row.get('was'):
                    wrong.append('%s: `was` is for an item of its own; for a tracker item give `match` and `id`' % where)
                if row.get('state') and not row.get('source'):
                    wrong.append('%s: a state set here needs a `source` that says so' % where)
            if row.get('target') and not row.get('target_source'):
                wrong.append('%s: a target date needs a `target_source`' % where)
            wrong += ['%s: `requires` must list ids in quotes' % where for r in row.get('requires', []) if not isinstance(r, str)]
            rows.append(row)
        notes[name] = rows
    for name in ('tracker', 'remark'):
        if not all(isinstance(x, str) for x in notes.get(name, [])):
            wrong.append('%s: `%s` must be a list of texts' % (NOTES, name))
    for name in ('states', 'sections'):
        if not all(isinstance(x, str) for x in notes.get(name, {}).values()):
            wrong.append('%s: every value in [%s] must be text' % (NOTES, name))
    if not notes.get('project'):
        wrong.append('%s: `project` is missing' % NOTES)
    if 'tracker' not in notes:
        wrong.append('%s: `tracker` is missing: list the tracker files, or [] when the project has none' % NOTES)
    if wrong:
        raise Problem(*wrong)
    notes['tracker'] = [core.inside(root, t, NOTES + ': tracker') for t in notes['tracker']]
    notes['output'] = core.inside(root, notes.get('output', 'docs/roadmap'), NOTES + ': output')
    notes['specs'] = core.inside(root, notes.get('specs', 'docs/specs'), NOTES + ': specs')
    return notes


def previous(root, output):
    """The last roadmap.json, which holds the ids already given: from disk, else the last commit that had it, else from where the
    last committed notes put it."""
    def at(path):
        if os.path.exists(os.path.join(root, path)):
            return core.read(root, path)
        last = (core.git(root, 'log', '-1', '--format=%H', '--diff-filter=AMR', '--', path) or '').strip()
        return core.git(root, 'show', '%s:./%s' % (last, path)) if last else None
    path = output + '.json'
    text = at(path)
    if text is None:      # `output` was changed: look where each earlier version of the notes put it
        tried = {output}
        for commit in (core.git(root, 'log', '--format=%H', '--', NOTES) or '').split():
            try:
                was = tomllib.loads(core.git(root, 'show', '%s:./%s' % (commit, NOTES)) or '').get('output', 'docs/roadmap')
                if not isinstance(was, str) or was in tried:
                    continue
                tried.add(was)
                path = core.inside(root, was, NOTES + ': output') + '.json'
                text = at(path)
            except (tomllib.TOMLDecodeError, Problem):
                continue
            if text is not None:
                break
    if text is not None and not os.path.exists(os.path.join(root, path)):
        page, last = path[:-5] + '.md', (core.git(root, 'log', '-1', '--format=%H', '--diff-filter=AMR', '--', path) or '').strip()
        now = core.on_disk(root, page)
        if now is not None and BY_SCRIPT in now and now != core.git(root, 'show', '%s:./%s' % (last, page)):
            raise Problem('%s is gone, and %s is newer than the last commit of it: ids given since would be lost. Put the JSON back, or '
                          'delete %s to go on from that commit' % (path, page, page))
    if text is None:
        for folder, inner, files in os.walk(root):
            # Not in tool folders, nor in a folder with a roadmap of its own.
            inner[:] = [d for d in inner if not d.startswith('.') and d != 'node_modules' and not os.path.exists(os.path.join(folder, d, NOTES))]
            for f in files:
                page = os.path.relpath(os.path.join(folder, f), root).replace('\\', '/')
                if not f.endswith('.md') or page == output + '.md' or not (f[:-3] + '.json' in files or page.startswith('docs/')):
                    continue
                text = core.on_disk(root, page) or ''
                if re.search('^<!-- ' + re.escape(BY_SCRIPT), text, re.M) and re.search('^# Roadmap: ', text, re.M):     # the system map has the same line
                    raise Problem('%s was generated, and %s.json is not there: if `output` was changed, move the three files to the new '
                                  'place first, because the JSON holds the ids already given' % (page, output))
        if BY_SCRIPT in (core.on_disk(root, output + '.md') or ''):
            raise Problem('%s.json is gone, and no commit has it, but %s.md was generated: the ids already given would be lost. '
                          'Put the JSON back, or delete %s.md to number every item anew' % (output, output, output))
        return {}
    try:
        data = json.loads(text)
        assert isinstance(data['items'], list) and all(isinstance(i['id'], str) and isinstance(i['title'], str) for i in data['items'])
    except (ValueError, KeyError, TypeError, AssertionError):
        raise Problem('%s could not be read, and it holds the ids already given. After a merge conflict take either side of it '
                      'whole, then run this again' % path)
    seen = {}
    for i in data['items']:
        if i['id'] in seen:
            raise Problem('%s holds the id %s twice, for "%s" and "%s": two branches gave it, and git put both in. Take one side of the file '
                          'whole (git checkout <branch> -- %s), then correct each `match`, `parent` and `requires` in %s that meant the other '
                          'one (the `roadmap` skill, section 2, has the steps). In a file written by hand, give one of them another id' % (
                              path, i['id'], seen[i['id']], i['title'], path, NOTES))
        seen[i['id']] = i['title']
    return data


# ---- the model

def derived(states):
    """A theme's state, from its items."""
    if not states:
        return 'unknown'
    if len(set(states)) == 1:
        return states[0]
    live = [s for s in states if s not in ENDED]
    if not live:
        return 'done' if 'done' in states else 'rejected'
    if 'in progress' in live:
        return 'in progress'
    wanted = [s for s in live if s != 'deferred']
    if not wanted:
        return 'deferred'
    if len(set(wanted)) == 1 and (wanted[0] in ('blocked', 'unknown') or 'done' not in states):
        return wanted[0]
    if 'done' in states:
        return 'in progress'
    return 'planned' if any(s in ('planned', 'designed') for s in wanted) else wanted[0]


def build(root, notes, before):
    meanings = dict(STATES, **notes.get('states', {}))
    open_state = notes.get('open_state', 'planned')
    wrong, warnings, counts = [], [], []
    if open_state not in meanings:
        wrong.append('%s: `open_state` %r has no meaning: add it to [states]' % (NOTES, open_state))

    import tracker_order      # here, because it reads a tracker with this file's read_tasks
    tasks, marks = [], {}
    for path in notes['tracker']:
        text, doubts = core.read(root, path), []
        found, nested, odd, _ = read_tasks(text, path)
        try:
            for i in tracker_order.read(text.split('\n'), path, doubts)[0]:
                marks[path, i.start] = (i.importance, i.mark and i.mark.due, i.mark and i.mark.blocks)
        except Problem as e:
            warnings.append('No importance mark of `%s` was read: %s.' % (path, e.lines[0].rstrip('.')))      # such as a code block that is never closed
        warnings += ['An importance mark was not read: %s.' % d for d in doubts]
        tasks += found
        counts.append(('Tracker: ' + link(path, notes), 'items: %d; open: %d; done: %d%s' % (
            len(found), sum(not t.ticked for t in found), sum(t.ticked for t in found),
            '; nested boxes, which are steps of an item and not counted: %d' % len(nested) if nested else '')))
        if not found:
            warnings.append('`%s` holds no checkbox item (`- [ ]`) that could be read.' % path)
        if odd:
            warnings.append('Lines of `%s` that look like a checkbox item and could not be read as one (%d): %s.' % (
                path, len(odd), '; '.join('"%s"' % core.plain(o)[:80] for o in odd)))

    old = before.get('items', [])
    gone = {r['id']: r['title'] for r in before.get('retired', []) if isinstance(r, dict) and 'id' in r and 'title' in r}
    # A `match` names a tracker item by its title or its id, also an id of the last roadmap. Two items with one title: in file order.
    titles = dict(gone, **{i['id']: i.get('tracker_title') or i['title'] for i in old})
    matches, unmatched = {}, []
    for row in (r for r in notes['item'] if r.get('match')):
        wanted = unmarked(core.plain(row['match']).rstrip('.').strip())
        hit = next((n for n, t in enumerate(tasks) if n not in matches and (row['match'] in (t.tag, t.title) or wanted == t.title)), None)
        if hit is None and row['match'] in titles:
            hit = next((n for n, t in enumerate(tasks) if n not in matches and t.title == unmarked(titles[row['match']])), None)
        if hit is None:
            unmatched.append(row['match'])
        else:
            matches[hit] = row
    if unmatched:
        warnings.append('Notes entries that match no tracker item, so they are not used: ' + '; '.join('"%s"' % u for u in unmatched) + '.')

    own = [r for r in notes['item'] if not r.get('match')]
    fixed = [t['id'] for t in notes['theme']] + [r['id'] for r in own] + [r['id'] for r in matches.values() if r.get('id')]
    wrong += ['%s: the id %s is used twice' % (NOTES, i) for i, n in collections.Counter(fixed).items() if n > 1]
    used = set(fixed)
    ids = {n: r['id'] for n, r in matches.items() if r.get('id')}
    doubled = []
    for n, t in enumerate(tasks):
        if n not in ids and t.tag:
            if t.tag in used:
                doubled.append(t.tag)
            else:
                ids[n] = t.tag
                used.add(t.tag)
    if doubled:
        warnings.append('Tracker ids used by more than one item; the later ones were given a number: ' + ', '.join(sorted(set(doubled))) + '.')
    by_title = collections.defaultdict(list)
    for i in old + [{'id': k, 'title': v} for k, v in gone.items()]:
        if not i.get('container'):
            for title in {unmarked(i['title']), i.get('tracker_title') or unmarked(i['title'])}:
                by_title[title].append(i)
    reworded = set()      # found again by the tracker's title, while the title shown changed in the notes
    shown = {n: unmarked(core.plain(matches.get(n, {}).get('title') or t.title)) for n, t in enumerate(tasks)}
    # Of two old items with one title, first the one in the same place and equally done, then the equally done one, then any.
    for close in (lambda i, t: (i.get('state') == 'done') == t.ticked and i.get('source') == place(t),
                  lambda i, t: (i.get('state') == 'done') == t.ticked, lambda i, t: True):
        for n, t in enumerate(tasks):
            if n not in ids:
                known = next((i['id'] for i in by_title[t.title] + by_title[shown[n]] if i['id'] not in used and close(i, t)), None)
                if known:
                    ids[n] = known
                    used.add(known)
                    reworded.add(known)
    twice = [k for k, c in collections.Counter(t.title for n, t in enumerate(tasks) if not t.tag and not matches.get(n, {}).get('id')).items() if c > 1]
    if twice:
        warnings.append('Tracker items with the same title, so their ids could change places. Reword one, or give each an id in the tracker: '
                        + '; '.join('"%s"' % x for x in twice) + '.')
    prefix = notes.get('id_prefix', 'R')
    numbers = [int(m.group(1)) for m in (re.fullmatch(re.escape(prefix) + r'-(\d+)', i) for i in used | {i['id'] for i in old} | set(gone)) if m]
    free, width = max(numbers, default=0) + 1, 2
    for n, t in enumerate(tasks):
        if n not in ids:
            ids[n] = '%s-%0*d' % (prefix, width, free)
            used.add(ids[n])
            free += 1

    # An id this script gave is quoted elsewhere, so it never passes to another item; only the notes may move one, with `match` and
    # `id`. An id the tracker wrote is the tracker's, whatever its title becomes.
    names = {ids[n]: shown[n] for n in ids}
    names.update({r['id']: unmarked(core.plain(r['title'])) for r in own + notes['theme']})
    given = {r['id'] for r in matches.values() if r.get('id')}
    confirmed, themed = {r['id']: r.get('was', '') for r in own}, {t['id'] for t in notes['theme']}
    numbered = {i['id']: unmarked(i['title']) for i in before.get('retired', []) + old if isinstance(i, dict) and i.get('numbered') and i.get('title')}
    news = []
    for i, title in names.items():
        was = numbered.get(i)
        if was is None or was == title or i in given or i in reworded or i in confirmed and unmarked(core.plain(confirmed[i])) == was:
            continue
        way = 'add an [[item]] to %s with its title as `match` and id = "%s"' % (NOTES, i)
        if i in confirmed:
            way = 'add was = %s to its [[item]] in %s' % (q(was), NOTES)
        wrong.append('The id %s was given to "%s" and would now name "%s". Give the new one another id%s' % (
            i, was, title, '' if i in themed else '; or, if it is the same item, ' + way))

    items = collections.OrderedDict()
    for t in notes['theme']:
        items[t['id']] = {'id': t['id'], 'title': core.plain(t['title']), 'container': True, 'source': t.get('source', NOTES), 'row': t}
    sections = notes.get('sections', {})
    heads = {core.plain(k): v for k, v in sections.items()}
    grades = {}

    def add(item_id, title, row, task):
        spec, state, rule = row.get('spec'), 'unknown', 'none'
        if spec:
            spec = core.inside(root, spec, '%s: %s' % (NOTES, item_id))
            if spec not in grades:
                try:
                    grades[spec] = spec_grade(core.read(root, spec))
                except Problem as e:
                    grades[spec] = (True, None, False)
                    wrong.append('%s: %s: its spec %s. Correct the path' % (NOTES, item_id, e.lines[0]))
        if task and task.ticked:
            state, rule = 'done', 'ticked'
        elif row.get('state'):
            state, rule = row['state'], 'notes'
        elif spec and grades[spec][1] in ('A', 'B'):
            state, rule = 'designed', 'spec'
        elif task:
            state, rule = open_state, 'open'
        if state not in meanings:
            wrong.append('%s: %s: the state %r has no meaning: add it to [states]' % (NOTES, item_id, state))
        where = place(task) if task else None
        items[item_id] = {
            'id': item_id, 'title': title, 'state': state, 'rule': rule, 'row': row, 'spec': spec, 'task': task, 'numbered': item_id != task.tag if task else item_id in numbered,
            'source': (row.get('source') if rule == 'notes' or not task else None) or where or spec or 'no source',
            'mark': marks.get((task.path, task.line), NO_MARK) if task and state not in ENDED else NO_MARK,
            'tracker': where, 'parent': row.get('parent') or (heads.get(core.plain(task.section)) if task else None),
            'started': row.get('started') or (task and task.started), 'finished': row.get('finished') or (task and task.finished)}

    for n, t in enumerate(tasks):
        row = matches.get(n, {})
        add(ids[n], core.plain(row['title']) if row.get('title') else t.title, row, t)
        if t.ticked and row.get('state') and row['state'] != 'done':
            warnings.append('%s is ticked in the tracker, so the state `%s` in the notes is not used.' % (ids[n], row['state']))
    for row in own:
        add(row['id'], core.plain(row['title']), row, None)

    for t in notes['theme']:
        items[t['id']]['parent'] = t.get('parent')
    for i in items.values():
        if i['parent'] and i['parent'] not in items:
            wrong.append('%s: %s: no theme or item has the id %r' % (NOTES, i['id'], i['parent']))
        for r in i['row'].get('requires', []):
            if r not in items:
                was = next((o['title'] for o in old if o['id'] == r), None)
                wrong.append('%s: %s requires %r, which no item has%s' % (NOTES, i['id'], r, '' if was is None else
                             '. It was "%s": if the tracker gave it a new title, add an [[item]] with that title as `match` and id = "%s"; '
                             'if it was removed, take it out of `requires`' % (was, r)))
    wrong += ['%s [sections]: "%s": no theme has the id %r' % (NOTES, k, v) for k, v in sections.items() if v not in items]
    if wrong:
        raise Problem(*sorted(set(wrong)))
    for i in items.values():      # a theme inside itself would never end
        seen, up = set(), i
        while up['parent']:
            if up['id'] in seen:
                raise Problem('%s: %s is inside itself through `parent`' % (NOTES, i['id']))
            seen.add(up['id'])
            up = items[up['parent']]

    children = collections.defaultdict(list)
    for i in items.values():
        children[i['parent']].append(i)

    def settle(theme):
        states = [settle(c) if c.get('container') else c['state'] for c in children[theme['id']]]
        theme['state'] = derived(states)
        return theme['state']
    for i in items.values():
        if i.get('container'):
            settle(i)

    headings = {core.plain(t.section) for t in tasks}
    lost = [k for k in sections if core.plain(k) not in headings]
    if lost:
        warnings.append('Tracker headings named in [sections] with no item under them: ' + '; '.join('"%s"' % k for k in lost) + '.')
    counted = [i for i in items.values() if not i.get('container')]
    for i in counted:
        due, target = i['mark'][1], i['row'].get('target')
        if due and target and re.fullmatch(DAY, target) and target > due:
            warnings.append('%s is due %s in the tracker and its target in the notes is later, %s.' % (i['id'], due, target))
    unknown = [i['id'] for i in counted if i['state'] == 'unknown']
    if unknown:
        warnings.append('Items that no rule gave a state (%d): %s.' % (len(unknown), ', '.join(unknown)))
    silent = sorted(s for s, g in grades.items() if not g[0])
    if silent:
        warnings.append('Specs with no **Status:** line, so no grade could be read: ' + ', '.join('`%s`' % s for s in silent) + '.')
    hedged = sorted(s for s, g in grades.items() if g[2] and not g[1])
    if hedged:
        warnings.append('Specs whose status line names a grade that may not stand, so it was not used; give the item a `state` with its source: '
                        + ', '.join('`%s`' % s for s in hedged) + '.')
    empty = [i['id'] for i in items.values() if i.get('container') and not children[i['id']]]
    if empty:
        warnings.append('Themes with no item: ' + ', '.join(empty) + '.')
    left = [i for i in old if i['id'] not in items]
    gone.update({i['id']: i['title'] for i in left})
    retired = [dict({'id': k, 'title': v}, **({'numbered': True} if k in numbered else {})) for k, v in sorted(gone.items()) if k not in items]
    if left:      # printed by the run that sees it; the files list every retired id
        news.append('Items of the last roadmap that no source holds now (removed, or given a new title); their ids are not used again: '
                    + ', '.join('%s "%s"' % (i['id'], i['title']) for i in left) + '.')
    counts.append(('Specs named by items: `%s/`' % notes['specs'], '%d read, %d with a grade' % (
        len(grades), sum(bool(g[1]) for g in grades.values()))))
    counts.append(('Notes: ' + link(NOTES, notes), 'items of its own: %d; tracker items with an entry: %d; themes: %d; decisions: %d' % (
        len(own), len(matches), len(notes['theme']), len(notes['decided']))))
    return {'notes': notes, 'items': items, 'children': children, 'counted': counted, 'warnings': warnings, 'counts': counts,
            'retired': retired, 'news': news, 'specs': list(grades), 'open_state': open_state, 'meanings': meanings,
            'states': [s for s in meanings if any(i['state'] == s for i in items.values())]}


# ---- the three files

def place(task):
    return '%s#%s' % (task.path, task.anchor) if task.anchor else task.path


def link(path, notes, label=None):
    file, _, part = path.partition('#')
    return '[%s](%s%s)' % (label or file, core.url(posixpath.relpath(file, posixpath.dirname(notes['output']) or '.')), '#' + core.url(part) if part else '')


def shown_source(root, text, notes):
    """A source in the notes that is a file of the project becomes a link; anything else stays as written."""
    file = text.partition('#')[0]
    if re.fullmatch(r'[\w./ -]+', file) and ('/' in file or '.' in file) and os.path.exists(os.path.join(root, file)):
        return link(text, notes)
    return text


def dates(model, item):
    row, kids = item['row'], [c for c in below(model, item)]
    begun = sorted(c['started'] or c['finished'] for c in kids if c['started'] or c['finished'])
    ended = [c['finished'] for c in kids]
    over = bool(kids) and all(c['state'] in ENDED for c in kids)
    return '%s %s %s' % (
        'First dated item %s.' % begun[0] if begun else 'No start date recorded.',
        ('Finished %s.' % max(ended) if all(ended) else 'Finished; no date recorded for every item.') if over else 'Not finished.',
        'Target %s (%s).' % (row['target'], row['target_source']) if row.get('target') else 'No target date yet.')


def below(model, item):
    for c in model['children'][item['id']]:
        if not c.get('container'):
            yield c
        yield from below(model, c)


def ordered(rows):
    """Open work first, by its marks in the order of tracker_order.py, ended work after it; what is equal stays in the order it came in.

    The page's script does the same; there, an item under another item does not follow that item among equals."""
    rank = {'high': 0, 'medium': 1, None: 2, 'low': 3}
    return sorted(rows, key=lambda i: (i['state'] in ENDED, rank[i['mark'][0]], i['mark'][1] or '9999', not i['mark'][2]))


def groups(model):
    """[(theme or None, its items)]: every theme, then what is in none. An item under another item stays in that one's theme."""
    def plain_items(parent):
        for c in model['children'][parent]:
            if not c.get('container'):
                yield c
                yield from plain_items(c['id'])
    out = [(t, ordered(plain_items(t['id']))) for t in model['items'].values() if t.get('container')]
    loose = ordered(plain_items(None))
    return out + ([(None, loose)] if loose else [])


def render(root, model, stamp):
    notes, counted = model['notes'], model['counted']
    stem = posixpath.basename(notes['output'])
    rules = [(k, v % model['open_state'] if '%s' in v else v, sum(i['rule'] == k for i in counted)) for k, v in RULES]
    out = ['# Roadmap: ' + notes['project'], '',
           '<!-- ' + BY_SCRIPT + '. Do not edit: change the tracker or %s, then run it again. -->' % NOTES, '',
           '**Built at `%s` (%s)%s.** The same roadmap as data and as a page: [%s.json](%s.json), [%s.html](%s.html).' % (
               stamp['commit'], stamp['generated'], ' plus uncommitted changes' if stamp['uncommitted_changes'] else '', stem, stem, stem, stem), '']
    if notes.get('intro'):
        out += [notes['intro'].strip('\n'), '']
    out += ['## Summary', '', '%d items in %d themes.%s' % (
        len(counted), len(notes['theme']), ' Warnings, at the end: %d.' % len(model['warnings']) if model['warnings'] else ''), '']
    out += core.table(['State', 'Means', 'Items'], [('`%s`' % s, model['meanings'][s], sum(i['state'] == s for i in counted)) for s in used(model)])
    for theme, rows in groups(model):
        out += ['', '## ' + (theme['title'] if theme else 'In no theme'), '']
        if theme:
            inside = theme['parent'] and 'Part of %s. ' % theme['parent'] or ''
            needs = theme['row'].get('requires') and ' Needs %s.' % ', '.join(theme['row']['requires']) or ''
            out += ['`%s`: `%s`, from its items. %s%s%s' % (theme['id'], theme['state'], inside, dates(model, theme), needs), '']
            if theme['row'].get('text'):
                out += [theme['row']['text'].strip('\n'), '']
        cells = []
        for i in rows:
            row, extra = i['row'], ''
            if i['parent'] and not model['items'][i['parent']].get('container'):
                extra += ' (part of %s)' % i['parent']
            if row.get('requires'):
                extra += '. Needs ' + ', '.join(row['requires'])
            if row.get('note'):
                extra += '. ' + row['note'].strip()
            importance, due, blocks = i['mark']
            if importance:
                extra += '. Importance ' + importance
            if due:
                extra += '. Due ' + due
            if blocks:
                extra += '. Blocks: ' + core.shown(core.plain(blocks)).rstrip('.')
            if row.get('target'):
                extra += '. Target %s (%s)' % (row['target'], row['target_source'])
            source = link(i['tracker'], notes) if i['source'] == i['tracker'] else shown_source(root, i['source'], notes)
            if i['tracker'] and i['source'] != i['tracker']:
                source += '; ' + link(i['tracker'], notes)
            if i['spec'] and i['source'] != i['spec']:
                source += '; ' + link(i['spec'], notes, 'spec')
            cells.append((i['id'], core.shown(i['title']) + extra, '`%s`' % i['state'], source))
        out += core.table(['ID', 'Item', 'State', 'Source'], cells) if cells else ['No item of its own.']
    out += ['', '## Decided', '']
    out += core.table(['When', 'Decision', 'Source'], [(d.get('when', 'not recorded'), d['decision'], shown_source(root, d.get('source', 'not recorded'), notes))
                                                    for d in notes['decided']]) if notes['decided'] else ['No decision is recorded in the notes.']
    out += ['', '## Rules', '', 'How each state was decided; the first rule that fits wins.', '']
    out += core.table(['Rule', 'Meaning', 'Items'], rules)
    out += ['', '## Sources read', ''] + core.table(['Source', 'What it gave'], model['counts'])
    if model['retired']:
        out += ['', '## Retired ids', '', 'Of items no source holds now. They are not used again.', '']
        out += core.table(['ID', 'Item'], [(r['id'], core.shown(core.plain(r['title']))) for r in model['retired']])
    out += ['', '## Warnings', ''] + (['- ' + w for w in model['warnings'] + notes.get('remark', [])] or ['None.'])

    entries = []
    for i in model['items'].values():
        e = {'id': i['id'], 'title': i['title'], 'state': i['state'], 'source': core.plain(i['source'])}
        for key, value in (('parent', i['parent']), ('container', i.get('container')), ('requires', i['row'].get('requires')), ('spec', i.get('spec')),
                           ('note', core.plain(i['row'].get('note') or i['row'].get('text') or '')), ('target', i['row'].get('target')),
                           ('importance', i.get('mark', NO_MARK)[0]), ('due', i.get('mark', NO_MARK)[1]), ('blocks', core.plain(i.get('mark', NO_MARK)[2] or '')),
                           ('dates', dates(model, i) if i.get('container') else None), ('numbered', i.get('numbered')),
                           ('tracker_title', i['task'].title if i.get('task') and i['task'].title != i['title'] else None)):
            if value:
                e[key] = value
        entries.append(e)
    data = {'schema': 1, 'generated_by': BY_SCRIPT, 'project': notes['project'], **stamp, 'states': model['states'], 'items': entries,
            'decided': [{'when': d.get('when', ''), 'decision': core.plain(d['decision']), 'source': core.plain(d.get('source', ''))} for d in notes['decided']],
            'rules': [{'id': k, 'meaning': core.plain(v), 'items': n} for k, v, n in rules],
            'warnings': [core.plain(w) for w in model['warnings'] + notes.get('remark', [])], 'retired': model['retired']}
    title = html.escape('Roadmap: ' + notes['project'])
    up = posixpath.relpath('.', posixpath.dirname(notes['output']) or '.')
    body = core.asset('roadmap.body.html').replace('{title}', title).replace('{base}', html.escape(up + '/'))
    return {notes['output'] + '.md': '\n'.join(out) + '\n', notes['output'] + '.json': core.json_text(data),
            notes['output'] + '.html': core.page('Roadmap: ' + notes['project'], 'roadmap.css', 'roadmap.js', body, data)}


def used(model):
    """The states that an item has; `states` in the JSON also holds one that only a theme has."""
    return [s for s in model['states'] if any(i['state'] == s for i in model['counted'])]


def rendered(root):
    """(the notes, the last roadmap.json, a function from a stamp to the three files, the model)."""
    notes = read_notes(root)
    before = previous(root, notes['output'])
    model = build(root, notes, before)
    guard(root, notes['output'], notes['tracker'] + [NOTES] + model['specs'], NOTES)
    by_hand(root, notes, NOTES, 'Roadmap: ', 'items')
    return notes, before, lambda stamp: render(root, model, stamp), model


def generate(root):
    notes, before, files_at, model = rendered(root)
    lines = ['%d items: %s' % (len(model['counted']), ', '.join('%d %s' % (sum(i['state'] == s for i in model['counted']), s) for s in used(model)))]
    lines += ['warning: ' + w for w in model['news'] + model['warnings'] + core.ignored(root, [NOTES] + [notes['output'] + end for end in ('.md', '.json', '.html')])]
    if before and not stale(root, files_at(old_stamp(before))):
        return 0, ['already current, nothing written'] + lines
    files = files_at(core.stamp(root, notes['tracker'] + [notes['specs'], NOTES]))
    core.write_all(root, files)
    return 0, ['written: ' + ', '.join(files)] + lines


def check(root):
    """Judged by content, with the stamp the files carry: a rebase or a squash merge changes the commit, not the roadmap."""
    notes, before, files_at, model = rendered(root)
    bad = stale(root, files_at(old_stamp(before)))
    if bad:
        return 1, ['stale: ' + b for b in bad] + ['to fix: python .claude/scripts/docgen/generate_docs.py roadmap']
    return 0, ['current: %s.md, .json and .html' % notes['output']] + ['warning: ' + w for w in model['warnings']]


def commit(root):
    """For a git hook: 0 when the commit being made leaves the roadmap current, or has nothing to do with it; 1 when it must be stopped."""
    env = {k: v for k, v in os.environ.items() if k not in ('GIT_DIR', 'GIT_WORK_TREE', 'GIT_PREFIX')}      # git sets them for a hook, and they would win over `cwd`
    fold = os.path.normcase('A') == 'a'      # Windows: the notes may name TODO.md as todo.md

    def ask(*args):
        """git's answer; GIT_INDEX_FILE stays as git gave it, since `git commit <file>` and `-a` use an index of their own."""
        try:
            r = subprocess.run(['git', *(['--icase-pathspecs'] if fold else []), *args], cwd=root, env=env, capture_output=True)
        except OSError as e:
            raise Problem('git could not be started (%s)' % type(e).__name__)
        if r.returncode:
            raise Problem('git %s failed: %s' % (args[0], (r.stderr.decode('utf-8', 'replace').strip().split('\n') or [''])[0]))
        return r.stdout.decode('utf-8', 'replace')

    def names(*args):
        return {x for x in ask(*args).split('\0') if x}

    def same(paths):
        return {os.path.normcase(p) for p in paths}

    def in_commit(path):
        """The text of a file as the commit will hold it, or None."""
        try:
            return ask('show', ':./' + path).replace('\r\n', '\n')
        except Problem:
            return None

    def add(paths):
        gone = (core.git(root, 'check-ignore', '--', *paths) or '').split('\n')      # `git add` refuses a file git ignores
        kept = ['"%s"' % p if ' ' in p else p for p in paths if p not in gone]
        return 'git add ' + ' '.join(kept) if kept else 'nothing to add, git ignores these files: correct .gitignore'

    diff = ('diff', '--name-only', '--no-renames', '--relative', '-z')
    try:
        staged = names(*diff, '--cached')
        folder = ask('rev-parse', '--show-prefix').strip()
    except Problem as e:
        return 0, ['pre-commit: NOT RUN: the roadmap check, ' + e.lines[0]]
    on_disk = os.path.isfile(os.path.join(root, NOTES))
    if not staged or not on_disk and in_commit(NOTES) is None:
        return 0, []      # the last: no roadmap by this script, or this commit removes it
    where = ['Run these in the folder %s' % folder] if folder else []
    try:
        notes = read_notes(root)
        specs = [core.inside(root, i['spec'], NOTES) for i in notes['item'] if i.get('spec')]
    except Problem as e:
        # Which files matter is not known, so a staged file counts when a line of the notes names it as such, on disk or in the commit, or when it has a usual name.
        text = in_commit(NOTES) or ''
        if on_disk:
            with open(os.path.join(root, NOTES), encoding='utf-8', errors='replace') as f:
                text += f.read()
        named = {os.path.normcase(a or b) for line in re.findall(r'^\s*(?:tracker|output|spec)\s*=\s*(\[[^\]]*\]?|.*)', text, re.M) for a, b in re.findall(r'"([^"\n]*)"|\'([^\'\n]*)\'', line)}
        usual = same(TRACKERS + (NOTES, 'docs/roadmap.md', 'docs/roadmap.json', 'docs/roadmap.html'))
        if any(p in usual or p in named or re.search(r'\.(?:md|json|html)$', p) and p.rsplit('.', 1)[0] in named for p in same(staged)):
            raise Problem(*e.lines, 'So nothing can say whether the roadmap fits this commit.')
        return 0, []
    pages = [notes['output'] + end for end in ('.md', '.json', '.html')]
    own = notes['tracker'] + [NOTES] + pages
    if not same(staged) & same(own + specs):
        return 0, []
    code, said = check(root)
    if code:
        return code, said + ['then: ' + add(pages)] + where
    def not_in_commit(paths):      # changed since `git add`, or never added
        return names(*diff, '--', *paths) | names('ls-files', '--others', '--exclude-standard', '-z', '--', *paths) if paths else set()

    left = not_in_commit(own)
    for path in not_in_commit(specs):      # of a spec only its grade counts, so other work on it may wait
        text = in_commit(path)
        if text is None or spec_grade(text) != spec_grade(core.read(root, path)):
            left.add(path)
    if left:
        return 1, ['The to-do list and its roadmap are committed together, and these are not in this commit as they are on disk: ' + ', '.join(sorted(left)),
                   'to fix: ' + add(sorted(left))] + where
    return 0, []


# ---- the first notes file

def old_decisions(text):
    """The rows or bullets under a `## Decided` heading of a hand-written roadmap."""
    part = re.search(r'^## Decided[^\n]*\n(.*?)(?=^## |\Z)', text, re.S | re.M)
    rows, head = [], None
    for line in (part.group(1).split('\n') if part else []):
        if line.startswith('|'):
            cells = [c.strip().replace('\\|', '|') for c in re.split(r'(?<!\\)\|', line.strip().strip('|'))]
            if head is None:
                head = [c.lower() for c in cells]
            elif not all(re.fullmatch(r':?-+:?', c) for c in cells):
                named = dict(zip(head, cells))
                when = next((v for k, v in named.items() if k in ('when', 'date', 'decided')), '')
                source = next((v for k, v in named.items() if k.startswith('source')), '')
                rest = [v for v in cells if v and v not in (when, source)]
                rows.append((when, ' '.join(rest), source))
        elif re.match(r'^[-*] ', line):
            rows.append(['', line[2:].strip(), ''])
        elif line.strip() and rows and isinstance(rows[-1], list):
            rows[-1][1] += ' ' + line.strip()
    return [r for r in rows if r[1]]


def start(root, trackers, output):
    if os.path.exists(os.path.join(root, NOTES)):
        raise Problem('%s is already there: edit it, or move it away first' % NOTES)
    output = core.inside(root, output or 'docs/roadmap', '--output')
    if trackers is None:
        found = [t for t in TRACKERS if os.path.isfile(os.path.join(root, t)) and t != output + '.md']
        if len(found) > 1:
            raise Problem('more than one tracker: %s. Name the right one with --tracker' % ', '.join(found))
        trackers = found
        for t in found:
            archive = t[:-3] + '_ARCHIVE.md'
            trackers = [t] + ([archive] if os.path.isfile(os.path.join(root, archive)) else [])
    trackers = [core.inside(root, t, '--tracker') for t in trackers if t and t.lower() != 'none']
    guard(root, output, trackers + [NOTES], NOTES)
    before = previous(root, output)
    old = [dict(i, source=str(i.get('source') or 'not recorded'), state=str(i.get('state') or 'unknown')) for i in before.get('items', [])]
    tasks = [t for p in trackers for t in read_tasks(core.read(root, p), p).items]

    # Which tracker item is an old one? By id, by title, by the title or the line its source names (the line at the commit of
    # that source, or of the old roadmap). An item whose source is a nested box stays an item of the notes: it is listed once.
    lines_at, nested = {}, set()

    def named(item):
        src = item['source']
        said = re.search(r'\.md\s*§\s*(.+)$', src)
        if said:
            return core.plain(said.group(1)).rstrip('.').strip()
        m = re.search(r'/blob/([0-9a-f]{7,40})/([^?#\s]+\.md)\S*?#L(\d+)', src) or re.search(r'()((?:[\w.-]+/)*[\w.-]+\.md)(?:#L|:)(\d+)', src)
        if not m:
            return None
        key = (m.group(1) or before.get('commit', ''), m.group(2))
        if key not in lines_at:
            lines_at[key] = read_tasks(core.git(root, 'show', '%s:./%s' % key) or '', key[1])
        there, at = lines_at[key], int(m.group(3)) - 1      # the last box or heading at or above that line
        kind, line = max([('item', t.line) for t in there.items] + [('nested', n) for n in there.nested] + [('head', n) for n in there.heads],
                         key=lambda x: x[1] if x[1] <= at else -1, default=('head', -1))
        if line > at or kind == 'head':
            return None
        if kind == 'nested':
            nested.add(item['id'])
            return None
        return next(t.title for t in there.items if t.line == line)

    def same(one, other):
        one, other = one.lower(), other.lower()
        return one == other or min(len(one), len(other)) >= 25 and (one.startswith(other) or other.startswith(one))
    pairs, taken = {}, set()

    def take(item, test):
        fits = [n for n, t in enumerate(tasks) if n not in taken and test(t)]
        if fits:      # of two with one title, the one that is as done as the old item
            n = next((n for n in fits if tasks[n].ticked == (item['state'] == 'done')), fits[0])
            pairs[item['id']] = n
            taken.add(n)
    real = [i for i in old if not i.get('container')]
    for i in real:
        take(i, lambda t: t.tag and re.search(r'(?<![\w-])%s(?![\w-])' % re.escape(t.tag), i['id'] + ' ' + i['source'].partition('#')[2]))
    for i in (i for i in real if i['id'] not in pairs):
        take(i, lambda t: t.title.lower() == core.plain(i['title']).rstrip('.').lower())
    for i in (i for i in real if i['id'] not in pairs):
        title = named(i)
        if title:
            take(i, lambda t: t.title.lower() == title.lower())
            if i['id'] not in pairs:
                take(i, lambda t: same(t.title, title))

    themes = [dict(i) for i in old if i.get('container')]
    names = {}
    for i in real:
        if isinstance(i.get('theme'), str) and i['theme'] not in names:
            names[i['theme']] = core.anchor(i['theme']) or 'theme-%d' % (len(names) + 1)
            themes.append({'id': names[i['theme']], 'title': i['theme']})
    parent = {i['id']: i.get('parent') or names.get(i.get('theme')) for i in real}
    votes = collections.defaultdict(collections.Counter)
    for item_id, n in pairs.items():
        if parent[item_id]:
            votes[tasks[n].section][parent[item_id]] += 1
    sections = {s: v.most_common(1)[0][0] for s, v in votes.items() if s}
    unticked = collections.Counter(i['state'] for i in real if i['id'] in pairs and not tasks[pairs[i['id']]].ticked)
    open_state = 'open' if unticked and unticked.most_common(1)[0][0] == 'open' else 'planned'
    prefixes = collections.Counter(m.group(1) for m in (re.fullmatch(r'([A-Za-z][\w-]*?)-\d+', i['id']) for i in real) if m)

    out = ['# What the roadmap needs and no other file says. The roadmap files are generated: edit this file or the tracker, then run',
           '#   python .claude/scripts/docgen/generate_docs.py roadmap', '# The fields are explained in the `roadmap` skill.', '',
           'project = ' + q(str(before.get('project') or os.path.basename(root))),
           'tracker = [%s]' % ', '.join(q(t) for t in trackers), 'output = ' + q(output),
           'id_prefix = ' + q(prefixes.most_common(1)[0][0] if prefixes else 'R'), 'open_state = ' + q(open_state)]
    if before:
        out.append('carried_over = %s      # so the first run may replace that roadmap' % q(output + '.json'))

    def target(i):
        return ['target = ' + q(i['target']), 'target_source = ' + q(str(i.get('target_source') or 'the earlier roadmap'))] if isinstance(i.get('target'), str) and i['target'] else []
    extra = sorted({i['state'] for i in real} - set(STATES))
    if extra or open_state not in STATES:
        out += ['', '[states]'] + ['%s = %s' % (q(s), q('open in the tracker' if s == 'open' else 'say here what this state means')) for s in sorted(set(extra) | {open_state} - set(STATES))]
    if sections:
        out += ['', '# A tracker heading and the theme its items belong to.', '[sections]'] + ['%s = %s' % (q(k), q(v)) for k, v in sections.items()]
    for t in themes:
        out += ['', '[[theme]]', 'id = ' + q(t['id']), 'title = ' + q(t['title'])]
        out += ['%s = %s' % (k, q(t[k])) for k in ('parent', 'source') if isinstance(t.get(k), str)]
        if isinstance(t.get('note'), str) and t['note']:
            out.append('text = ' + q(t['note']))
        out += target(t)
        if t.get('requires'):
            out.append('requires = [%s]' % ', '.join(q(r) for r in t['requires']))
    ticked, double = [], []
    same_title = {k for k, c in collections.Counter(t.title for t in tasks).items() if c > 1}
    by_task = {n: i for i in real for n in [pairs.get(i['id'])] if n is not None}
    # In tracker order, each of two items with one title named, because the script takes such entries in that order.
    for i in [by_task.get(n) or t for n, t in enumerate(tasks) if n in by_task or t.title in same_title] + [i for i in real if i['id'] not in pairs]:
        if isinstance(i, Task):
            out += ['', '[[item]]', 'match = ' + q(i.tag or i.title)]
            continue
        rows, n = [], pairs.get(i['id'])
        task = tasks[n] if n is not None else None
        if task:
            if task.ticked and i['state'] != 'done':
                ticked.append('%s (%s)' % (i['id'], i['state']))
            if i['title'] != task.title or i['id'] != (task.tag or i['id']) or task.title in same_title:
                rows += ['id = ' + q(i['id']), 'title = ' + q(i['title'])]
            if not task.ticked and i['state'] != open_state:
                rows += ['state = ' + q(i['state']), 'source = ' + q(i['source'])]
            if parent[i['id']] != sections.get(task.section) and parent[i['id']]:
                rows.append('parent = ' + q(parent[i['id']]))
        else:
            rows = ['id = ' + q(i['id']), 'title = ' + q(i['title']), 'state = ' + q(i['state']), 'source = ' + q(i['source'])]
            if parent[i['id']]:
                rows.append('parent = ' + q(parent[i['id']]))
            if i['id'] not in nested and any(posixpath.basename(t) in i['source'] for t in trackers):
                double.append(i['id'])
        for key in ('note', 'spec', 'started', 'finished'):
            if isinstance(i.get(key), str) and i[key]:
                rows.append('%s = %s' % (key, q(i[key])))
        rows += target(i)
        if i.get('requires'):
            rows.append('requires = [%s]' % ', '.join(q(r) for r in i['requires']))
        if rows:
            out += ['', '[[item]]'] + (['match = ' + q(task.tag or task.title)] if task else []) + rows
    text = core.on_disk(root, output + '.md') or ''
    decided = [(d.get('when', ''), d['decision'], d.get('source', '')) for d in before.get('decided', []) if isinstance(d, dict) and d.get('decision')] \
        or old_decisions(text)
    for when, decision, source in decided:
        out += ['', '[[decided]]'] + ['%s = %s' % (k, q(v)) for k, v in (('when', when), ('decision', decision), ('source', source)) if v]
    core.write_all(root, {NOTES: '\n'.join(out) + '\n'})

    said = ['written: ' + NOTES, 'tracker: %s, %d items' % (', '.join(trackers) or 'none', len(tasks)),
            'earlier roadmap: %d items, %d found in the tracker, %d kept as items of the notes; %d themes; %d decisions' % (
                len(real), len(pairs), len(real) - len(pairs), len(themes), len(decided))]
    if ticked:
        said.append('ticked in the tracker, so they become done: ' + ', '.join(ticked))
    known = {'id', 'title', 'state', 'source', 'parent', 'container', 'requires', 'note', 'spec', 'theme', 'started', 'finished', 'target',
             'target_source', 'dates', 'numbered', 'tracker_title', 'importance', 'due', 'blocks'}
    other = sorted({k for i in old for k, v in i.items() if v not in (None, '', [], False)} - known)
    if other:
        said.append('fields of the earlier roadmap.json that the notes have no place for, not carried over (put what matters in `note`): ' + ', '.join(other))
    if double:
        said.append('read this: their source names the tracker, but no tracker item was found for them, so one may now be listed twice: ' + ', '.join(double))
    if real and len(taken) < len(tasks):
        said.append('tracker items that the earlier roadmap did not hold: %d; they are added' % (len(tasks) - len(taken)))
    prose = [h for h, body in re.findall(r'^## ([^\n]+)\n(.*?)(?=^## |\Z)', text, re.S | re.M)
             if any(x.strip() and not re.match(r'^\s*([|#>]|[-*] )', x) for x in body.split('\n')) and h.strip() not in ('Rules', 'Warnings', 'Summary') and not (decided and h.startswith('Decided'))]
    if prose:
        said.append('sections of the earlier %s.md with text that was not carried over (move what matters to `intro` or a theme\'s `text`): %s' % (output, '; '.join(prose)))
    said.append('next: read %s once, then run the command without --start' % NOTES)
    return 0, said
