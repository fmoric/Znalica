# Delivered by the agent packet and kept as shipped: a project's lint and format rules do not apply here (0.316.1).
# ruff: noqa
# fmt: off
"""Writes the importance marks of a tracker's items and orders the open items by them. Used by `/housekeeping triage`.

A mark is a line of its own under the item:      - importance: high \u00b7 due: 2027-01-18 \u00b7 blocks: the first installation
An item without one takes the importance that a heading above it names (`## High Priority`).

Whole items are moved; only their mark line changes. An item is its line and every line under it that is indented by two or more. Any other
line ends the list, and unless it is a heading, the item before it keeps its place: the line may belong to it, and nobody can tell. So does an
item right under an anchor or a comment. A finished
item keeps its place too, and a numbered list keeps its order. Nothing is written unless the new text holds the same items, with the marks
asked for, between the same other lines.
"""
import collections
import datetime
import itertools
import json
import os
import re

import core
import roadmap
from core import Problem

RANK = {'high': 0, 'medium': 1, None: 2, 'low': 3}      # one without a mark may still matter; a low one was judged
MARK = re.compile(r'^(\s+)[-*+]\s+importance:\s*(.*?)\s*$', re.I)
DUE = re.compile(r'(?:^|[\s\u00b7;,])due:\s*(\S+?)[;,.]?(?=\s|$)', re.I)
BLOCKS = re.compile(r'(?:^|[\s\u00b7;,])blocks:\s*(.*)$', re.I)
WORDS = r'(high|medium|low)'
HEADING = re.compile(r'\b%s[\s-]+(?:priority|importance)\b|\b(?:priority|importance)\b\s*[:\u2013\u2014-]?\s*%s\b' % (WORDS, WORDS), re.I)
MARKER = re.compile(r'^\s*([-*+]|\d+[.)])\s')
HEAD = re.compile(r'^(#{1,6})\s+(.*?)\s*#*$')

Mark = collections.namedtuple('Mark', 'importance due blocks')


class Item:
    def __init__(self, task, start, end):
        self.task, self.start, self.end = task, start, end      # the lines start..end-1, without the blank lines after them
        self.mark_at = self.mark = self.heading = None
        self.held = self.unsure = None      # the line next to it that holds it in place; the line that may be a part of its own text

    @property
    def importance(self):
        return self.mark.importance if self.mark else self.heading

    def key(self):
        m = self.mark or Mark(None, None, None)
        return RANK[self.importance], m.due or '9999-12-31', 0 if m.blocks else 1, self.start


def a_day(text, where):
    try:
        if re.fullmatch(r'\d{4}-\d\d-\d\d', text):
            return datetime.date.fromisoformat(text).isoformat()
    except ValueError:
        pass
    raise Problem('%s: `due: %s` is not a day written as 2027-01-18' % (where, text))


def read_mark(text, where):
    """What stands after `importance:`."""
    blocks = BLOCKS.search(text)
    head = text[:blocks.start()] if blocks else text
    due = DUE.search(head)
    word = (head[:due.start()] + ' ' + head[due.end():] if due else head).strip(' \u00b7;,.').lower()
    if word not in ('high', 'medium', 'low'):
        raise Problem('%s: `importance: %s` is not high, medium or low, then `due:` and `blocks:` where wanted, and nothing else' % (where, text))
    if blocks and re.search(r'\bdue:\s*\d{4}-', blocks.group(1), re.I):
        raise Problem('%s: `due:` goes before `blocks:`, which takes the rest of the line' % where)
    return Mark(word, a_day(due.group(1), where) if due else None, blocks.group(1).strip() or None if blocks else None)


def mark_text(m):
    return ' \u00b7 '.join(['importance: ' + m.importance] + (['due: ' + m.due] if m.due else []) + (['blocks: ' + m.blocks] if m.blocks else []))


def width(line):
    return len(line[:len(line) - len(line.lstrip())].expandtabs(4))


def hidden(lines):
    """The lines in a code block or a comment, by the rules of roadmap.read_tasks: no bullet in them is a point of an item."""
    inside, fence, comment = set(), '', False
    for n, line in enumerate(lines):
        m = roadmap.FENCE.match(line)
        if fence:
            inside.add(n)
            if m and m.group(1).startswith(fence) and not line.strip(' \t`~'):
                fence = ''
        elif m and not comment:
            fence = m.group(1)
            inside.add(n)
        elif comment or line.lstrip().startswith('<!--'):
            inside.add(n)
            comment = '-->' not in line
        elif '<!--' in line and '-->' not in line.split('<!--')[-1]:      # opened after the text of a line
            comment = any('-->' in x for x in itertools.takewhile(str.strip, lines[n + 1:]))
    return inside


def paragraph_end(lines, start, end):
    """Where the item's own text ends: the rule of roadmap.read_tasks, so that a mark never becomes part of a title. One exception: a wrapped
    line such as `2027. After that` is text, since in Markdown only a list that starts at 1 can follow a text without a blank line."""
    for n in range(start + 1, end):
        if re.match(r'^\s*(?!0*1[.)])\d+[.)]\s', lines[n]) and not roadmap.BOX.match(lines[n]):
            continue
        if not lines[n].strip() or roadmap.BULLET.match(lines[n]) or roadmap.FENCE.match(lines[n]) or re.match(r'^#|^\s*<!--|^\s*(?:-{2,}|={2,}|\*{3,}|_{3,})\s*$', lines[n]):
            return n
    return end


def read(lines, path, doubts=None):
    """(items, lists, what read_tasks found): every checkbox item, and the top-level ones in groups that may change places.

    A mark that cannot be read, or a second one, is refused; with a list `doubts`, for a reader that writes no tracker, it is named there and left out."""
    found = roadmap.read_tasks('\n'.join(lines), path)
    unclosed = [x for x in found.odd if x.endswith('so every line after it was left out')]
    if unclosed:
        raise Problem(*('%s: %s' % (path, x) for x in unclosed))
    at, heads, apart = {t.line: t for t in found.items}, set(found.heads), hidden(lines)
    items, lists, group, levels, n = [], [], [], [], 0

    def close(by=None):      # by: the line that ends the list, when it could belong to the item before it
        nonlocal group
        if group:
            if by is not None:
                group[-1].held = by
            lists.append(group)
        group = []

    while n < len(lines):
        if n in at:
            own, end = width(lines[n]), n + 1
            while end < len(lines) and end not in at and end not in heads and (not lines[end].strip() or width(lines[end]) >= own + 2):
                end += 1
            after = end
            while not lines[end - 1].strip():
                end -= 1
            item = Item(at[n], n, end)
            named = [x for _, x in levels if x]
            item.heading = named[-1] if named else None
            if paragraph_end(lines, n, len(lines)) > end or end < len(lines) and lines[end].startswith('#') and end not in heads:
                item.unsure = end
            find_mark(lines, item, apart, path, doubts)
            items.append(item)
            marker = MARKER.match(lines[n]).group(1)
            if own:
                close(n)
            elif marker[0].isdigit():
                close()
                item.held = n
            else:
                if group and MARKER.match(lines[group[-1].start]).group(1) != marker:
                    close()
                if not group and n and re.match(r'<(?!/)', lines[n - 1]):
                    item.held = n - 1      # an anchor or a comment right above it may be its own
                group.append(item)
            n = after
            continue
        if n in heads:
            m = HEAD.match(lines[n])
            word = HEADING.search(m.group(2))
            levels = [x for x in levels if x[0] < len(m.group(1))] + [(len(m.group(1)), (word.group(1) or word.group(2)).lower() if word else None)]
            close()
        elif lines[n].strip():
            close(n)
        n += 1
    close()
    return items, lists, found


def find_mark(lines, item, apart, path, doubts=None):
    first = None
    for n in range(paragraph_end(lines, item.start, item.end), item.end):
        if n in apart or not roadmap.BULLET.match(lines[n]):
            continue
        first = width(lines[n]) if first is None else first
        m = MARK.match(lines[n])
        if m and width(lines[n]) == first:
            where = '%s, line %d' % (path, n + 1)
            try:
                if item.mark_at is not None:
                    raise Problem('%s: a second importance mark for the item in line %d' % (where, item.start + 1))
                if n + 1 < paragraph_end(lines, n, item.end):
                    raise Problem('%s: the importance mark goes on in the next line; it must be one line' % where)
                item.mark = read_mark(m.group(2), where)
                item.mark_at = n
            except Problem as e:
                if doubts is None:
                    raise
                doubts += e.lines


def given_marks(path, items, lines):
    """{line of the item: Mark} from the file the session wrote."""
    try:
        with open(path, encoding='utf-8-sig') as f:
            rows = json.load(f)
    except (OSError, ValueError) as e:
        raise Problem('%s could not be read (%s: %s)' % (path, type(e).__name__, e))
    at, out, wrong = {i.start: i for i in items}, {}, []
    if not isinstance(rows, list):
        raise Problem('%s: a list of marks is expected: [{"line": 19, "has": "T-12", "importance": "high"}]' % path)
    for k, row in enumerate(rows, 1):
        where = 'mark %d' % k
        try:
            if not isinstance(row, dict) or set(row) - {'line', 'has', 'importance', 'due', 'blocks'}:
                raise Problem('%s: only line, has, importance, due and blocks are read' % where)
            line, has = row.get('line'), row.get('has')
            if type(line) is not int or not isinstance(has, str) or len(has.strip()) < 2:
                raise Problem('%s: give `line`, a number, and `has`, 2 or more characters of that line, such as its ID' % where)
            item = at.get(line - 1)
            if item is None or has.strip() not in lines[line - 1]:
                raise Problem('%s: line %d is no item with "%s": list the items again, the file has changed' % (where, line, has))
            if item.task.ticked:
                raise Problem('%s: the item in line %d is finished' % (where, line))
            if line - 1 in out:
                raise Problem('%s: line %d has two marks' % (where, line))
            word, due, blocks = row.get('importance'), row.get('due'), row.get('blocks')
            if word not in ('high', 'medium', 'low'):
                raise Problem('%s: importance must be high, medium or low' % where)
            if due is not None and not isinstance(due, str) or blocks is not None and not isinstance(blocks, str):
                raise Problem('%s: due and blocks are texts' % where)
            out[line - 1] = Mark(word, a_day(due, where) if due else None, ' '.join(blocks.split()) or None if blocks else None)
        except Problem as e:
            wrong += e.lines
    if wrong:
        raise Problem(*wrong)
    for line in out:
        item = at[line]
        if item.unsure is not None:
            wrong.append('line %d stands directly under the item in line %d without being indented: put a blank line before it, or indent it if it belongs to the item' % (item.unsure + 1, line + 1))
        if any('<!--' in x and '-->' not in x.split('<!--')[-1] for x in lines[line:paragraph_end(lines, line, item.end)]):
            wrong.append('a comment opens in the text of the item in line %d and closes further down: the mark would stand in it' % (line + 1))
    if wrong:
        raise Problem(*wrong)
    return out


def with_mark(lines, item, mark, apart):
    """The item's lines with this mark in place of the one it had."""
    block = lines[item.start:item.end]
    if item.mark_at is not None:
        old = item.mark_at - item.start
        lead = re.match(r'^\s+[-*+]\s+', block[old]).group()
        return block[:old] + [lead + mark_text(mark)] + block[old + 1:]
    at = paragraph_end(lines, item.start, item.end)
    points = [lines[n] for n in range(at, item.end) if n not in apart and re.match(r'^\s+[-*+]\s', lines[n])]
    if points:
        lead = re.match(r'^\s+[-*+]\s+', points[0]).group()
    else:
        first = lines[item.start]
        lead = re.sub(r'\S', ' ', re.match(r'^\s*(?:[-*+]|\d+[.)])\s', first).group()) + '- '
    return block[:at - item.start] + [lead + mark_text(mark)] + block[at - item.start:]


def same_content(old, new, path, new_marks):
    """Raises unless the new lines hold the old items, each with the mark it should have, between the same other lines."""
    def parts(lines, change):
        items, _, found = read(lines, path)
        starts, n, frame, blocks = {i.start: i for i in items}, 0, [], collections.Counter()
        while n < len(lines):
            i = starts.get(n)
            if i is None:
                frame.append(lines[n])
                n += 1
                continue
            own = '\n'.join(lines[k] for k in range(i.start, i.end) if k != i.mark_at)
            fixed = i.held is not None or i.task.ticked      # what must not move is compared in its place
            blocks[own, change.get(i.start, i.mark), i.task.section, i.task.ticked, i.task.tag, i.task.title] += 1
            frame.append(('item', own if fixed else None))
            n = i.end
        return blocks, frame, len(found.nested)

    def plain_lines(lines):      # without read(): a wrong reading would be wrong on both sides
        return collections.Counter(x for x in lines if not MARK.match(x))
    if parts(old, new_marks) != parts(new, {}) or plain_lines(old) != plain_lines(new):
        raise Problem('%s: the new text would not hold the same items and lines as the old one' % path)


def order(root, tracker, marks=None, write=False):
    path = core.inside(root, tracker, '--tracker')
    full = os.path.join(root, path)
    try:
        with open(full, 'rb') as f:
            raw = f.read()
        text = raw.decode('utf-8')
    except (OSError, UnicodeDecodeError) as e:
        raise Problem('%s could not be read (%s)' % (path, type(e).__name__))
    bom, text = ('\ufeff', text[1:]) if text.startswith('\ufeff') else ('', text)
    ends = text.count('\r\n')
    if ends and ends != text.count('\n'):
        raise Problem('%s has two kinds of line ends (%d CRLF, %d LF): settle that first' % (path, ends, text.count('\n') - ends))
    lines = text.replace('\r\n', '\n').split('\n')

    items, lists, found = read(lines, path)
    new_marks = given_marks(marks, items, lines) if marks else {}
    blocks, apart = {}, hidden(lines)
    for item in items:
        blocks[item.start] = lines[item.start:item.end]
        if item.start in new_marks:
            blocks[item.start] = with_mark(lines, item, new_marks[item.start], apart)
            item.mark = new_marks[item.start]

    place, moved = {}, []      # the first line of a place in the file: the item that stands there now
    for group in lists:
        still = [i for i in group if not i.task.ticked and i.held is None]
        for spot, item in zip(still, sorted(still, key=Item.key)):
            place[spot.start] = item
            if item is not spot:
                moved.append((item, spot))
    out, n, by_start = [], 0, {i.start: i for i in items}
    while n < len(lines):
        if n in by_start:
            out += blocks[place.get(n, by_start[n]).start]
            n = by_start[n].end
        else:
            out.append(lines[n])
            n += 1

    said = report(path, items, lists, found, new_marks, moved)
    if out == lines:
        return 0, said + ['Nothing to change.']
    same_content(lines, out, path, new_marks)
    if not write:
        return 0, said + ['Nothing written: this is what --write would do.']
    data = (bom + ('\r\n' if ends else '\n').join(out)).encode('utf-8')
    tmp = '%s.docgen-%d.tmp' % (full, os.getpid())
    try:
        with open(full, 'rb') as f:
            if f.read() != raw:
                raise Problem('%s changed while it was read: run it again' % path)
        with open(tmp, 'wb') as f:
            f.write(data)
        os.replace(tmp, full)
    except OSError as e:
        raise Problem('%s could not be written (%s): is it open in another program?' % (path, type(e).__name__))
    finally:
        if os.path.exists(tmp):
            os.remove(tmp)
    return 0, said + ['Written: %s.' % path]


def report(path, items, lists, found, new_marks, moved):
    still = [i for i in items if not i.task.ticked]
    named = lambda i: 'line %d: %s%s' % (i.start + 1, i.task.tag + ' ' if i.task.tag else '', i.task.title)
    count = collections.Counter(i.importance for i in still)
    out = ['%s: %d open items (high %d, medium %d, low %d, no importance %d), %d finished, %d steps under an item, %d lists.' % (
        path, len(still), count['high'], count['medium'], count['low'], count[None], len(items) - len(still), len(found.nested), len(lists))]
    none = [i for i in still if i.importance is None]
    if none:
        out += ['', 'Open items with no importance:'] + ['- ' + named(i) for i in none]
    high = [i for i in still if i.importance == 'high']
    if high:
        out += ['', 'High:'] + ['- ' + named(i) for i in high]
    today = datetime.date.today().isoformat()
    month = (datetime.date.today() + datetime.timedelta(days=30)).isoformat()
    late = [i for i in still if i.mark and i.mark.due and i.mark.due < today]
    if late:
        out += ['', 'Due date passed:'] + ['- %s (%s)' % (named(i), i.mark.due) for i in late]
    soon = [i for i in still if i.mark and i.mark.due and today <= i.mark.due <= month and i.importance != 'high']
    if soon:
        out += ['', 'Due within 30 days and not high:'] + ['- %s (%s)' % (named(i), i.mark.due) for i in soon]
    waits = [i for i in still if i.mark and i.mark.blocks]
    if waits:
        out += ['', 'Said to block other work:'] + ['- %s (%s)' % (named(i), i.mark.blocks) for i in waits]
    held = [i for i in still if i.held is not None and i.held != i.start]
    if held:
        out += ['', 'Kept in their place, because the line next to them may belong to them:'] + ['- %s (line %d)' % (named(i), i.held + 1) for i in held]
    deep = [i for i in still if i.held != i.start and not any(i in g for g in lists)]
    if deep:
        out += ['', 'Not ordered, because they stand under a plain bullet: %d open items.' % len(deep)]
    numbered = [i for i in still if i.held == i.start]
    if numbered:
        out += ['', 'Not ordered, because their list is numbered: %d open items.' % len(numbered)]
    if found.odd:
        out += ['', 'Lines that look like an item and are not read as one:'] + ['- ' + x[:120] for x in found.odd]
    return out + ['', 'Marks written: %d. Items that change place: %d.' % (len(new_marks), len(moved))]
