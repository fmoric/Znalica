# Delivered by the agent packet and kept as shipped: a project's lint and format rules do not apply here (0.316.1).
# ruff: noqa
# fmt: off
"""The memory page: one project's memory notes and facts, drawn from the answer of Recallwright's `map` tool (issue #753).

The answer is data from notes. It is checked by its own digest before anything is drawn, and every string is escaped here:
the page's script only copies words. What the fields mean: Recallwright's docs/specs/recallwright-memory-view-technical.md, section 5.
"""
import glob
import hashlib
import json
import os
import re
import time

import core

FORMAT = 1
MARK = '<meta name="generator" content="docgen memory page">'
DUE = ('no_check_date', 'interval_passed', 'source_missing')
REASONS = {
    'no_check_date': 'never checked',
    'interval_passed': 'due for a re-check',
    'source_missing': 'its source is gone',
    'no_type': 'no type, so it never comes due by age',
    'open_conflict': 'in an open conflict',
    'never_used': 'recalled, but never used',
}
DATED_BY = {'frontmatter modified': 'the modified date in its header', 'file last modified': "its file's last change", 'earliest date seen': 'the earliest date seen'}
LOG_WAIT = 5      # seconds: the session's log may be written a moment after the answer came


# ---- the answer

def digest_of(answer):
    content = {k: v for k, v in answer.items() if k != 'digest'}
    text = json.dumps(content, sort_keys=True, separators=(',', ':'), ensure_ascii=True)
    return hashlib.sha256(text.encode('ascii')).hexdigest()[:16]


def parse(text, where):
    try:
        answer = json.loads(text)
    except ValueError as e:
        raise core.Problem('%s is not JSON (%s)' % (where, e))
    if not isinstance(answer, dict):
        raise core.Problem('%s does not hold one `map` answer' % where)
    return answer


def verify(answer):
    """Refuses an answer this page would show wrongly."""
    if type(answer.get('format')) is not int or answer['format'] != FORMAT:
        raise core.Problem('unknown format: %r. This script draws format %d, so the packet or Recallwright is out of date' % (answer.get('format'), FORMAT))
    found = digest_of(answer)
    if answer.get('digest') != found:
        raise core.Problem('wrong digest: the answer says %r, its content gives %r. The copy is not exact' % (answer.get('digest'), found))
    try:
        counts = answer['counts']
        numbers = len(answer['items']), counts['total'], counts['in_use'] + counts['replaced']
    except (KeyError, TypeError) as e:
        raise core.Problem('the answer has no complete counts (%s %s)' % (type(e).__name__, e))
    if len(set(numbers)) != 1:
        raise core.Problem('the counts do not add up: %d items listed, a total of %d, in use and replaced together %d' % numbers)
    return answer


def strings(value, digest):
    """Every text or object inside a log line that could be the answer."""
    if isinstance(value, dict):
        if value.get('digest') == digest and 'items' in value:
            yield value
        else:
            for v in value.values():
                yield from strings(v, digest)
    elif isinstance(value, list):
        for v in value:
            yield from strings(v, digest)
    elif isinstance(value, str) and value.lstrip().startswith('{') and digest in value:
        try:
            inner = json.loads(value)
        except ValueError:
            return
        if isinstance(inner, dict):
            yield inner


def in_session(digest):
    """The answer with this digest from Claude Code's own record of this session: its log, or the file a large answer was saved to."""
    session = os.environ.get('CLAUDE_CODE_SESSION_ID', '')
    if not re.fullmatch(r'[\w-]+', session):
        raise core.Problem('no session id (CLAUDE_CODE_SESSION_ID), so its log cannot be found. Use --data <file>')
    home = os.environ.get('CLAUDE_CONFIG_DIR') or os.path.join(os.path.expanduser('~'), '.claude')
    base = os.path.join(glob.escape(home), 'projects', '*', session)
    seen = False
    for path in glob.glob(base + '.jsonl') + glob.glob(os.path.join(base, 'tool-results', '*')):
        try:
            with open(path, encoding='utf-8', errors='replace') as f:
                for line in f:
                    if digest not in line:
                        continue
                    seen = True
                    try:
                        value = json.loads(line)
                    except ValueError:
                        continue
                    for answer in strings(value, digest):
                        if answer.get('digest') == digest == digest_of(answer):
                            return answer
        except OSError:
            continue
    raise core.Problem('no exact answer with digest %s in the record of this session (%s). Use --data <file>'
                       % (digest, 'the digest stands there, the whole answer does not' if seen else 'the digest stands nowhere in it'))


def load(digest, data, wait=LOG_WAIT):
    if data:
        try:
            with open(data, encoding='utf-8-sig') as f:
                return verify(parse(f.read(), data))
        except (OSError, UnicodeDecodeError) as e:
            raise core.Problem('%s could not be read (%s)' % (data, type(e).__name__))
    if not re.fullmatch(r'[0-9a-f]{16}', digest):
        raise core.Problem('%r is not a digest: 16 characters, 0 to 9 and a to f' % digest)
    end = time.monotonic() + wait
    while True:
        try:
            return verify(in_session(digest))
        except core.Problem as e:
            if time.monotonic() >= end or 'no exact answer' not in str(e):
                raise
            time.sleep(0.5)


# ---- the page

def esc(value):
    return core.html.escape(str(value), quote=True)


def known(value):
    """A number, or `unknown` for null: never 0."""
    return 'unknown' if value is None else esc(value)


def many(n, one, more):
    return '%d %s' % (n, one if n == 1 else more)


def reason_text(name):
    return REASONS.get(name, name)


def place(it):
    return it['file'] if it['line'] is None else '%s:%s' % (it['file'], it['line'])


def checked(marks):
    if marks['checked_on'] is None:
        return 'never checked'
    if marks['checked_from'] == 'mark':
        return 'checked %s against %s' % (marks['checked_on'], marks['checked_source'] or 'a source it does not name')
    return 'no checked mark, dated %s by %s' % (marks['checked_on'], DATED_BY.get(marks['checked_from'], marks['checked_from']))


def used(it):
    s = it['signals']
    if s is None:
        return 'use unknown'
    text = 'used %d, not used %d' % (s['used'], s['not_used'])
    if s['opened'] is not None:
        return text + ', opened %d' % s['opened']
    return text if it['kind'] == 'fact' else text + ', opened unknown'      # opens are counted for notes only


def overdue(need):
    days = need['overdue_days']
    return '' if days is None else ' (%s over)' % many(days, 'day', 'days')


def why(need):
    return [reason_text(r) + (overdue(need) if r == 'interval_passed' else '') for r in need['reasons']]


def words(text):
    return '<div class="words"><code>%s</code><button type="button" class="copy">Copy</button></div>' % esc(text)


def needing(it, names):
    need = it['needs_person']
    out = ['<li class="need">', '<h3>%s</h3>' % esc(it['title']), '<p class="meta">%s, <code>%s</code></p>' % (esc(it['kind']), esc(place(it))),
           '<ul class="why">%s</ul>' % ''.join('<li>%s</li>' % esc(r) for r in why(need))]
    if any(r in DUE for r in need['reasons']):
        against = need['check_against']
        out.append('<p>Check it against: %s</p>' % ('<code>%s</code>' % esc(against) if against is not None else '<b>no usable source is recorded</b>'))
    if need['conflict_with']:
        out.append('<p>In conflict with: %s</p>' % '; '.join(esc(names.get(i, i)) for i in need['conflict_with']))
    ready = need['words']
    out += [words(ready[k]) for k in ('confirm', 'replace', 'ask') if ready[k] is not None]
    return '\n'.join(out + ['</li>'])


def leaf(it):
    marks, need = it['marks'], it['needs_person']
    state = 'replaced' if marks['status'] == 'replaced' else marks['status']
    tags = [it['kind'], marks['fact_type'] or 'no type'] + ([marks['importance']] if marks['importance'] else []) + [state]
    html = ['<li%s><b>%s</b> <span class="tags">%s</span>' % (' class="replaced"' if state == 'replaced' else '', esc(it['title']), esc(', '.join(tags)))]
    if need:
        html.append('<span class="flag">%s</span>' % esc('; '.join(why(need))))
    html.append('<p class="meta"><code>%s</code> &middot; %s &middot; %s</p></li>' % (esc(place(it)), esc(checked(marks)), esc(used(it))))
    return '\n'.join(html)


def rows(title, pairs, note=''):
    body = ''.join('<tr><th scope="row">%s</th><td>%s</td></tr>' % (esc(k), v) for k, v in pairs)
    return '<div><h3>%s</h3>%s<table>%s</table></div>' % (esc(title), '<p class="meta">%s</p>' % esc(note) if note else '', body)


def draw(a):
    """The page's content. Claude's publishing puts the document around it, so there is no doctype, head or body here."""
    counts, items = a['counts'], a['items']
    names = {it['id']: '%s (%s)' % (it['title'], place(it)) for it in items}
    listed = [it for it in items if it['needs_person']]
    unused = [it for it in listed if it['needs_person']['reasons'] == ['never_used']]
    first = [it for it in listed if it['needs_person']['reasons'] != ['never_used']]
    incomplete = counts['needs_person']['total'] is None
    no_mark = sum(n for k, n in counts['notes_checked_from'].items() if k != 'mark')

    skipped = len(a['skipped'])
    unread = many(skipped, 'file or entry', 'files or entries') + ' could not be read'
    sub = []
    if not items:
        head = 'No note or fact could be read' if skipped else 'No notes and no facts'
    elif first:
        head = '%s%s a person' % ('At least ' if incomplete else '', many(len(first), 'item needs', 'items need'))
        if unused:
            sub.append('%s recalled but never used.' % many(len(unused), 'more item was', 'more items were'))
    elif unused:
        head = '%s never used' % many(len(unused), 'item was', 'items were')
        sub.append('Nothing else %s a person.' % ('is known to need' if incomplete else 'needs'))
    else:
        head = 'Nothing known needs a person' if incomplete else 'Nothing that was read needs a person' if skipped else 'Nothing needs a person'
    if skipped:
        sub.append('<b>%s.</b> They are listed under <a href="#skipped">Skipped files</a>.' % unread)
    if incomplete:
        sub.append('<b>This list is incomplete.</b> The warnings below say why.')

    facts = ', '.join('<code>%s</code>%s' % (esc(f['file']), '' if f['exists'] else ' (not there)') for f in a['facts_files']) or 'none looked for'
    folder = '<code>%s</code>' % esc(a['memory_folder']) if a['memory_folder'] is not None else 'none found'
    sub += ['Memory of <b>%s</b>, read %s.' % (esc(a['project']), esc(a['read_at'].replace('T', ' ').replace('+00:00', ' UTC'))),
            'Memory folder: %s (found by: %s). Facts lists: %s.' % (folder, esc(a['memory_folder_found_by']), facts)]
    due_total = known(counts['due']['total'])
    out = ['<header class="band"><h1>%s</h1>%s</header>' % (esc(head), ''.join('<p>%s</p>' % s for s in sub)), '<main>']
    if a['message']:
        out.append('<p class="warn">%s</p>' % esc(a['message']))
    out += ['<p class="warn">%s</p>' % esc(w) for w in a['warnings']]
    out.append('<dl class="figures">%s</dl>' % ''.join('<div><dt>%s</dt><dd>%s</dd></div>' % (k, v) for k, v in (
        ('Items', known(counts['total'])), ('In use', known(counts['in_use'])), ('Replaced', known(counts['replaced'])),
        ('Need a person', known(counts['needs_person']['total'])), ('Due', 'at least ' + due_total if incomplete else due_total), ('Open conflicts', known(counts['open_conflicts'])), ('Notes without a checked mark', known(no_mark)))))

    out.append('<h2 id="needs">Needs a person</h2>')
    if incomplete:
        out.append('<p class="warn"><b>This list is incomplete.</b> It holds what is known.</p>')
    if first:
        out += ['<p class="meta">To act on an item, type <code>/memory-page</code> in a Claude Code session of this project and paste the line after it, or comment here and tell the session. The page itself changes nothing.</p>',
                '<ul class="needs">'] + [needing(it, names) for it in first] + ['</ul>']
    elif not unused:
        out.append('<p>%s</p>' % ('No item is known to need one.' if incomplete else 'No item needs one.'))
    if unused:
        out += ['<details class="group"><summary>Only because nobody used them <b>%d</b></summary><ul class="needs">' % len(unused)]
        out += [needing(it, names) for it in unused] + ['</ul></details>']

    out.append('<h2 id="tree">All items by topic</h2>')
    if items:
        out.append('<p class="meta">An item with several topics stands under each of them, so these numbers can add up to more than the total.</p>')
    for t in a['topics']:
        under = [it for it in items if (t['topic'] in it['marks']['topics'] if t['topic'] is not None else not it['marks']['topics'])]
        extra = ['%d due' % t['due']] if t['due'] else []
        extra += ['%d replaced' % t['replaced']] if t['replaced'] else []
        out.append('<details class="group"><summary>%s <b>%s</b>%s</summary><ul class="leaves">' % (
            esc(t['topic']) if t['topic'] is not None else '<i>no topic</i>', known(t['items']), ' <span class="tags">%s</span>' % ', '.join(extra) if extra else ''))
        out += [leaf(it) for it in under] + ['</ul></details>']

    due, need = counts['due'], counts['needs_person']
    out += ['<h2 id="counts">Counts</h2>', '<div class="tables">',
            rows('Why items are due', [(reason_text(k), known(v)) for k, v in due['by_reason'].items()], 'Due items, each under its first reason.' + (' These numbers can be too low.' if incomplete else '')),
            rows('Why items need a person', [(reason_text(k), known(v)) for k, v in need['by_reason'].items()], 'An item with several reasons counts under each.'),
            rows('Due items by type', [('no type' if k == 'none' else k, known(v)) for k, v in due['by_fact_type'].items()]),
            rows('Where items stand', [(k.replace('_', ' '), known(v)) for k, v in counts['items'].items()]), '</div>',
            '<h2 id="skipped">Skipped files</h2>']
    if a['skipped']:
        out.append('<ul>%s</ul>' % ''.join('<li><code>%s</code>: %s</li>' % (esc(place(s)), esc(s['reason'])) for s in a['skipped']))
    else:
        out.append('<p>None: Recallwright read every file it found.</p>')
    out += ['</main>', '<footer>Built from Recallwright\'s <code>map</code>, digest <code>%s</code>. It shows titles, marks and counts, never a note\'s text.</footer>' % esc(a['digest'])]
    return '\n'.join(out)


def title_of(root, answer):
    """The page's title, by which a later session finds it again. A linked worktree is named after its repository's main folder."""
    common = (core.git(root, 'rev-parse', '--path-format=absolute', '--git-common-dir') or '').strip()
    name = os.path.basename(os.path.dirname(common)) if os.path.basename(common) == '.git' else ''
    return '%s memory' % (name or answer['project'])


def page(answer, title=None):
    try:
        body = draw(answer)
    except (KeyError, TypeError, AttributeError) as e:
        raise core.Problem('the answer lacks something this page needs (%s %s), although its format and digest are right' % (type(e).__name__, e))
    return '\n'.join([
        '<title>%s</title>' % esc(title or '%s memory' % answer['project']), '<meta name="claude:viewport-fit-sides" content="cover">',
        '<meta name="claude:search" content="The memory notes and facts of one project: which need a person and why, all items by topic, counts and skipped files. '
        'A person reads it, copies a ready line into a Claude session or leaves a comment. Also called memory page, memory map or note status.">',
        MARK, '<style>', core.asset('common.css'), core.asset('memory_page.css'), '</style>', body,
        '<script>', core.asset('memory_page.js'), '</script>', ''])


def target(root, out):
    """Where the page goes: a file outside the project, since titles and sources of notes stay out of git."""
    path = os.path.realpath(out)
    if not path.lower().endswith('.html'):
        raise core.Problem('--out %s: the page is an .html file' % out)
    base = os.path.realpath(root)
    folder, within = os.path.dirname(path), False
    while folder and not within:      # by the folder itself, not its spelling: one folder has several names on Windows
        within = os.path.isdir(folder) and os.path.samefile(folder, base)
        folder = os.path.dirname(folder) if os.path.dirname(folder) != folder else ''
    if within:
        raise core.Problem('--out %s is inside the project. The page is never kept there: name a temporary folder' % out)
    if os.path.exists(path):
        try:
            with open(path, encoding='utf-8') as f:
                own = MARK in f.read(4000)
        except (OSError, UnicodeDecodeError):
            own = False
        if not own:
            raise core.Problem('--out %s exists and is not a memory page: nothing is overwritten' % out)
    return path


def build(root, digest, data, out):
    path = target(root, out)
    answer = load(digest, data)
    title = title_of(root, answer)
    text = page(answer, title).encode('utf-8', 'replace')      # half a surrogate pair in a title becomes a question mark
    try:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path + '.tmp', 'wb') as f:
            f.write(text)
        os.replace(path + '.tmp', path)
    except OSError as e:
        raise core.Problem('%s could not be written (%s)' % (path, e))
    need = answer['counts']['needs_person']['total']
    return 0, ['written: %s' % path, 'title: %s' % title, 'memory folder: %s' % answer['memory_folder'],
               '%d items, %s need a person, %d warnings, %d skipped' % (len(answer['items']), 'an unknown number' if need is None else need, len(answer['warnings']), len(answer['skipped'])),
               'Delete this file once the page is published.']
