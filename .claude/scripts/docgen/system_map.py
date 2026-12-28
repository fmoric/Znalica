# Delivered by the agent packet and kept as shipped: a project's lint and format rules do not apply here (0.316.1).
# ruff: noqa
# fmt: off
"""The system map: read from the project's Python source and docs/system-map-notes.toml, written as Markdown, JSON and a page.

Python components, their links, tests and interfaces are read from the source with `ast`; no code of the project is run. Every
other component, and what only a person knows (purposes, the runtime view, the flows), is kept by hand in the notes file. The
script checks that each path exists there and each link names a component; whether such a link still holds, only a reader can say.
"""
import ast
import collections
import html
import json
import os
import posixpath
import re
import sys
import tomllib
import warnings as warnings_module

import core
from core import BY_SCRIPT, Problem, by_hand, guard, old_stamp, q, stale, typed

NOTES = 'docs/system-map-notes.toml'
COMMAND = 'python .claude/scripts/docgen/generate_docs.py map'
TOP = {'project': str, 'output': str, 'carried_over': str, 'read_at': str, 'read_with': list, 'roots': list, 'cannot_see': list,
       'python': list, 'component': list, 'interface': list, 'section': list}
PYTHON = {'root': str, 'tests': list}
COMPONENT = {'id': str, 'title': str, 'kind': str, 'purpose': str, 'paths': list, 'parent': str, 'tested_by': list, 'implements': list,
             'read_at': str, 'spec': list, 'depends_on': dict}
SPEC = {'path': str, 'status': str}
INTERFACE = {'id': str, 'path': str}
SECTION = {'title': str, 'text': str}
NO_PURPOSE = 'no purpose line in the notes yet'
NOT_COUNTED = 'not counted'
HOW, CANNOT, COMPONENTS, DIRECTION, INTERFACES = ('How to use this map', 'What this map cannot see', 'Components', 'Dependency direction',
                                                 'Interfaces and their implementers')
GENERATED = (HOW, CANNOT, COMPONENTS, DIRECTION, INTERFACES)      # headings the script writes; a section of the notes with one adds text under it
BOX_W, BOX_H, COLUMN, ROW, MARGIN = 160, 40, 270, 60, 10

COMMIT = re.compile('[0-9a-f]{7,40}').fullmatch
TEST_FILE = re.compile(r'(?:.*/)?(?:test_[^/]*|[^/]*_test)\.py').fullmatch

Module = collections.namedtuple('Module', 'path root name package')      # name: dotted, as an import from outside writes it
OWN_TABLES = ('component', 'components', 'process', 'processes', 'module', 'modules', 'id', 'name')      # first column of a hand-made component table


# ---- the notes

def read_notes(root, text=None):
    try:
        data = tomllib.loads(core.read(root, NOTES) if text is None else text)
    except tomllib.TOMLDecodeError as e:
        raise Problem('%s is not valid TOML: %s' % (NOTES, e))
    wrong = []
    notes = typed(data, TOP, NOTES, wrong)

    def texts(row, key, where):
        if not all(isinstance(x, str) and x for x in row.get(key, [])):
            wrong.append('%s: `%s` must be a list of texts' % (where, key))
            row[key] = []
        return row.get(key, [])
    for name, kinds, need in (('python', PYTHON, ('root',)), ('component', COMPONENT, ('id',)), ('interface', INTERFACE, ('id', 'path')),
                              ('section', SECTION, ('title', 'text'))):
        rows = []
        for n, row in enumerate(notes.get(name, []), 1):
            where = '%s [[%s]] %s' % (NOTES, name, row.get('id') or row.get('title') or row.get('root') or n if isinstance(row, dict) else n)
            row = typed(row, kinds, where, wrong)
            wrong += ['%s: `%s` is missing' % (where, k) for k in need if not row.get(k)]
            for key in [k for k, kind in kinds.items() if kind is list and k != 'spec']:
                texts(row, key, where)
            for key in ('paths', 'tests', 'tested_by'):
                if key in kinds:
                    row[key] = [inside(root, p, where, wrong) for p in row.get(key, [])]
            if row.get('read_at') and not COMMIT(row['read_at']):
                wrong.append('%s: `read_at` must be a commit, as 7 to 40 of its digits: a branch name moves' % where)
            for key in ('path', 'root'):
                if row.get(key) and not (key == 'root' and row[key] == '.'):
                    row[key] = inside(root, row[key], where, wrong)
            row['spec'] = [typed(s, SPEC, where + ' spec', wrong) for s in row.get('spec', [])]
            for s in row['spec']:
                if s.get('path'):
                    path, mark, part = s['path'].partition('#')
                    s['path'] = inside(root, path, where + ' spec', wrong) + mark + part
            wrong += ['%s: a spec needs a `path`' % where for s in row['spec'] if not s.get('path')]
            for target, refs in row.get('depends_on', {}).items():
                if isinstance(refs, dict):
                    wrong.append('%s: `depends_on` %s: put an id that holds a dot in quotes' % (where, target))
                elif not (isinstance(refs, int) and not isinstance(refs, bool) and refs >= 0 or refs == NOT_COUNTED):
                    wrong.append('%s: `depends_on` %s: give the number of references, or "%s"' % (where, target, NOT_COUNTED))
            rows.append(row)
        notes[name] = rows
    for name, rows in (('component', notes['component']), ('interface', notes['interface']), ('section', notes['section'])):
        key = 'title' if name == 'section' else 'id'
        wrong += ['%s: [[%s]] %s is there twice' % (NOTES, name, i) for i, n in collections.Counter(r.get(key) for r in rows).items() if i and n > 1]
    for key in ('read_with', 'roots', 'cannot_see'):
        notes[key] = texts(notes, key, NOTES)
    if notes.get('read_at') and not COMMIT(notes['read_at']):
        wrong.append('%s: `read_at` must be a commit, as 7 to 40 of its digits: a branch name moves' % NOTES)
    if not notes.get('project'):
        wrong.append('%s: `project` is missing' % NOTES)
    if wrong:
        raise Problem(*wrong)
    notes['output'] = core.inside(root, notes.get('output', 'docs/system-map'), NOTES + ': output')
    return notes


def inside(root, path, where, wrong):
    try:
        return core.inside(root, path, where)
    except Problem as e:
        wrong += e.lines
        return path


# ---- paths

def matcher(root, path):
    """A test for the files that a path of the notes means: a file, a folder with all in it, or a pattern (`*`, `**`, `?`, `[0-9]`)."""
    if not re.search(r'[*?\[]', path) or os.path.exists(os.path.join(root, path)):      # `src/[id]/page.tsx` is a real name
        pattern = re.escape(path)
    else:
        pattern = ''
        for piece in re.findall(r'\*\*/|\*\*|\*|\?|\[[^\]/]+\]|[^*?\[]+|\[', path):
            pattern += {'**/': '(?:.*/)?', '**': '.*', '*': '[^/]*', '?': '[^/]'}.get(piece) or ('[' + re.sub('^!', '^', piece[1:]) if len(piece) > 1 and piece[0] == '[' else re.escape(piece))
    try:
        return re.compile('(?:%s)(?:/.*)?' % pattern).fullmatch
    except re.error:
        return re.compile(re.escape(path)).fullmatch


def exists(root, path, files):
    """Is a file there that every checkout has? A folder that holds only ignored files is on one machine and gone on the next."""
    if any(map(matcher(root, path), files)):
        return True
    full = os.path.join(root, path)
    return any(path == m or path.startswith(m + '/') and (os.path.exists(full) or not os.listdir(os.path.join(root, m)))      # not fetched: nobody can say
               for m in core.submodules(root) if os.path.isdir(os.path.join(root, m)))


def pathspec(root, path):
    """The same path for git."""
    if not re.search(r'[*?\[]', path) or os.path.exists(os.path.join(root, path)):
        return [':(literal)' + path]
    return [':(glob)' + path, ':(glob)' + path + '/**']


# ---- the Python source

def under(folder, path):
    return folder == '.' or path == folder or path.startswith(folder + '/')


def stem(path):
    """The path as an import sees it: without `.py`, and a package by its folder."""
    return re.sub(r'(?:(?:^|/)__init__)?\.py$', '', path)


def declared(root, files):
    """The names of the libraries the project says it needs, as an import writes them: `import redis` is then the library."""
    def plain(name):
        return re.sub('[-.]', '_', name).lower()
    out, own = set(), set()
    for f in files:
        name, found = posixpath.basename(f), []
        try:
            if name == 'pyproject.toml':
                data = tomllib.loads(core.read(root, f))
                project, poetry = data.get('project', {}), data.get('tool', {}).get('poetry', {})
                lists = [project.get('dependencies', []), *project.get('optional-dependencies', {}).values(), *data.get('dependency-groups', {}).values()]
                found = [x for some in lists for x in some if isinstance(x, str)]
                for table in [poetry, *poetry.get('group', {}).values()]:
                    found += [*table.get('dependencies', {}), *table.get('dev-dependencies', {})]
                own |= {plain(str(x)) for x in (project.get('name'), poetry.get('name')) if x}      # `shop[pay]` among its own extras
            elif re.fullmatch(r'requirements[^/]*\.(?:txt|in)', name):
                found = core.read(root, f).split('\n')
        except (Problem, tomllib.TOMLDecodeError, AttributeError, TypeError):
            continue      # another tool's file: not this script's to judge
        out |= {plain(m.group()) for m in (re.match(r'[A-Za-z][\w.-]*', x.strip()) for x in found) if m}
    return out - own


def parsed(root, path):
    try:
        with open(os.path.join(root, path), 'rb') as f:      # bytes, so that Python reads the encoding the file names
            text = f.read()
        with warnings_module.catch_warnings():
            warnings_module.simplefilter('ignore')
            return ast.parse(text, filename=path), len(text.splitlines())
    except (SyntaxError, ValueError, RecursionError, OSError) as e:
        raise Problem('%s could not be parsed: %s' % (path, e))


def dotted(node):
    """`a.b.c` for an attribute chain that starts at a plain name, else None: how `import a.b` is used."""
    parts = []
    while isinstance(node, ast.Attribute):
        parts.append(node.attr)
        node = node.value
    return '.'.join([node.id] + parts[::-1]) if parts and isinstance(node, ast.Name) else None


class Source:
    """Every module under the [[python]] roots, every test file, and what their imports say."""

    def __init__(self, root, notes, files):
        self.roots, self.modules, self.tests, self.files = [p['root'] for p in notes['python']], {}, {}, set(files)
        python = [f for f in files if f.endswith('.py')]
        found = {}
        for f in python:
            near = max((n for n, r in enumerate(self.roots) if under(r, f)), key=lambda n: (self.roots[n] != '.', len(self.roots[n])), default=None)
            folders = [t for p in notes['python'] for t in p['tests'] if under(t, f)]
            if folders or near is not None and TEST_FILE(f):
                if TEST_FILE(f):
                    owner = next(n for n, p in enumerate(notes['python']) if folders and folders[0] in p['tests'] or not folders and n == near)
                    self.tests[f] = owner
            elif near is not None and posixpath.basename(f) != 'conftest.py' and not (self.roots[near] == '.' and re.match(r'\.|docs/|(?:setup|noxfile)\.py$', f)):
                found[f] = near
        for n, p in enumerate(notes['python']):
            if n not in found.values():
                raise Problem('%s [[python]] %s: no Python file there' % (NOTES, p['root']))
            for t in p['tests']:
                if not any(under(t, f) for f in self.tests):
                    raise Problem('%s [[python]] %s: no test file (test_*.py or *_test.py) in %s' % (NOTES, p['root'], t))
        read = {f: parsed(root, f) for f in [*found, *self.tests]}
        self.trees, self.lines = {f: x[0] for f, x in read.items()}, {f: read[f][1] for f in found}
        self.libraries = declared(root, files)
        said = {(m, found.get(f, self.tests.get(f))) for f, tree in self.trees.items() for m in absolute_imports(tree) if not self.risky(m)}

        # A root is a package when it holds __init__.py, or when its own code or tests import its modules by the folder's name.
        self.top = []
        for n, r in enumerate(self.roots):
            name, own = posixpath.basename(r), {stem(f) for f, k in found.items() if k == n}
            named = any(m.startswith(name + '.') and r + '/' + m[len(name) + 1:].replace('.', '/') in own for m, by in said if by == n)
            self.top.append(name if r != '.' and (r + '/__init__.py' in found or named) else '')
        for f, n in found.items():
            inner = stem(f) if self.roots[n] == '.' else stem(f)[len(self.roots[n]) + 1:]
            self.modules[f] = Module(f, n, '.'.join(x for x in [self.top[n]] + inner.split('/') if x), f.endswith('__init__.py'))
        self.by_stem = {stem(f): f for f in sorted(found, key=lambda f: not f.endswith('__init__.py'), reverse=True)}
        self.by_name, self.by_tail = collections.defaultdict(list), collections.defaultdict(list)
        for f, m in sorted(self.modules.items(), key=lambda x: not x[1].package):      # beside `kafka.py`, Python takes the package `kafka/`
            self.by_name[m.name].append(f)
            steps = stem(f).split('/')
            for k in range(2, len(steps) + 1):
                self.by_tail['.'.join(steps[-k:])].append(f)
        self.words = {w for f in found for w in stem(f).split('/')}      # an import that starts with one of these is probably ours
        self.unresolved, self.guessed, self.left = {}, {}, {}
        # Folders that the code imports from as packages, with or without an __init__.py.
        self.used_as_package = {posixpath.dirname(f) for f, tree in self.trees.items() for node in ast.walk(tree) if isinstance(node, ast.ImportFrom) and node.level}
        self.known_packages = set()      # by an import from their own root: one from elsewhere may mean a library of that name
        for m, by in said:
            for f in self.by_name.get(m) or self.by_tail.get(m, []):
                steps = stem(f).split('/')
                folders = {'/'.join(steps[:-k]) for k in range(1, m.count('.') + 1)}
                self.used_as_package |= folders
                self.known_packages |= folders if by == found[f] else set()
        self.started = {f for f, tree in self.trees.items() if any(isinstance(n, ast.If) and '__main__' in ast.dump(n.test) for n in tree.body)}
        self.seen = {f: self.imports(f) for f in self.trees}
        self.refs = {f: self.uses(f) for f in self.trees}

    def risky(self, name):
        """Is this also the name of a module of Python's own library, or of one the project says it installs?"""
        first = name.partition('.')[0]
        return first in sys.stdlib_module_names or first in self.libraries

    def has_init(self, folder):
        return folder + '/__init__.py' in self.modules

    def in_package(self, folder):
        """Is this folder imported from as a package, or does it lie in one? Its files do not find their neighbours by a bare name."""
        if folder in self.used_as_package:
            return True
        above = posixpath.dirname(folder)
        while above:
            if above in self.used_as_package or self.has_init(above):
                return True
            above = posixpath.dirname(above)
        return False

    def find(self, name, path):
        """The module that an absolute import in the file `path` names, or None.

        Proven: the name starts with a package of the project, or a script names its neighbour. Every other match is a guess, and
        every match whose name is a library's too: `guessed` and `left` name those, so that no doubtful answer is silent."""
        root = self.modules[path].root if path in self.modules else self.tests[path]
        folder, risky, dots = posixpath.dirname(path), self.risky(name), name.count('.')
        got = [f for f in self.by_name.get(name, []) if f != path]

        def package(f):
            start = '/'.join(stem(f).split('/')[:-dots]) if dots else stem(f)      # what the first part of the name stands for
            return bool(self.top[self.modules[f].root]) or self.has_init(start) or bool(dots) and start in self.known_packages
        proven = [f for f in got if package(f)]
        mine = [f for f in proven if self.modules[f].root == root]
        if mine or len(proven) == 1:
            target = (mine or proven)[0]
            if not risky:
                return target
            if mine or name.partition('.')[0] in self.libraries:
                return self.guess(name, path, target)

        beside = self.by_stem.get(posixpath.join(folder, name.replace('.', '/')))
        if beside == path or path not in self.started and self.in_package(folder):
            beside = None
        if beside and not self.has_init(folder) and not self.in_package(folder):
            return self.guess(name, path, beside) if risky else beside      # a script's own folder comes first
        loose = [f for f in got if f not in proven]
        tested = [f for f in loose if path in self.tests and self.modules[f].root == root]
        if tested and not risky:
            return tested[0]      # the notes say these tests are of this root
        found = {f for f in loose if self.modules[f].root == root} or set(got) | ({beside} if beside else set()) or {
            f for f in self.by_tail.get(name, []) if f != path and self.outermost(f, name)}      # `src.shop.orders`, from the project's top
        if found and risky:
            if name.partition('.')[0] in self.libraries:
                self.left.setdefault((name, min(found)), path)
            return None
        return self.guess(name, path, found.pop()) if len(found) == 1 else None

    def guess(self, name, path, target):
        self.guessed.setdefault((name, target), path)
        return target

    def outermost(self, path, name):
        """May an import start where this dotted name does: is the folder above its first part no package?"""
        above = '/'.join(stem(path).split('/')[:-1 - name.count('.')])
        return not self.has_init(above) and not self.in_package(above)

    def imports(self, path):
        """[(the name it is used by or None, the module's path or None, inside a function, module as written, name taken from it)]."""
        out = []

        def walk(node, lazy):
            for child in ast.iter_child_nodes(node):
                if isinstance(child, ast.Import):
                    for a in child.names:
                        out.append((a.asname or a.name, self.known(a.name, path), lazy, a.name, None))
                elif isinstance(child, ast.ImportFrom):
                    if child.level:      # relative: by folder
                        folder = posixpath.dirname(path)
                        for _ in range(child.level - 1):
                            folder = posixpath.dirname(folder)
                        base = '/'.join(x for x in [folder] + (child.module or '').split('.') if x)

                        def at(name, base=base):
                            return self.by_stem.get('/'.join(x for x in (base, name) if x))
                    else:
                        def at(name, base=child.module):
                            return self.find(base + '.' + name if name else base, path)
                    whole = at('')
                    for a in child.names:
                        inner = None if a.name == '*' else at(a.name)
                        out.append((None if a.name == '*' else a.asname or a.name, inner or whole, lazy, '.' * child.level + (child.module or ''), None if inner else a.name))
                        if whole and not inner and whole.endswith('/__init__.py') and posixpath.dirname(whole) + '/' + a.name + '.py' in self.files:
                            self.unresolved.setdefault('.' * child.level + (child.module or '') + ('.' if child.module else '') + a.name, path)      # a file the map leaves out, such as `load_test.py`
                    if not whole and any(x[1] is None for x in out[-len(child.names):]):
                        if child.level:
                            self.unresolved.setdefault('.' * child.level + (child.module or child.names[0].name), path)
                        else:
                            self.miss(child.module, path)
                elif isinstance(child, ast.Call) and child.args and isinstance(child.args[0], ast.Constant) and isinstance(child.args[0].value, str) \
                        and (dotted(child.func) == 'importlib.import_module' or getattr(child.func, 'id', None) in ('import_module', '__import__')):
                    if child.args[0].value and not child.args[0].value.startswith('.'):
                        out.append((None, self.find(child.args[0].value, path), lazy, child.args[0].value, None))
                walk(child, lazy or isinstance(child, (ast.FunctionDef, ast.AsyncFunctionDef, ast.Lambda)))
        try:
            walk(self.trees[path], False)
        except RecursionError:
            raise Problem('%s is nested too deeply to be read' % path)
        return out

    def known(self, name, path):
        target = self.find(name, path)
        if not target:
            self.miss(name, path)
        return target

    def miss(self, name, path):
        """An import that looks like one of the project's own and names no module: said, because a link may be missing."""
        first = name.partition('.')[0]
        if first in self.words and not self.risky(name):
            self.unresolved.setdefault(name, path)

    def uses(self, path):
        """{module path: (how often its imported names are used, whether every import of it is inside a function)}."""
        counts = collections.Counter()
        for node in ast.walk(self.trees[path]):
            name = node.id if isinstance(node, ast.Name) else dotted(node)
            if name:
                counts[name] += 1
        lazy, out = {}, {}
        for used_as, target, inner, _, _ in self.seen[path]:
            if target:
                lazy[(used_as, target)] = lazy.get((used_as, target), True) and inner
        for (used_as, target), inner in lazy.items():
            refs, before = out.get(target, (0, True))
            out[target] = (refs + (counts[used_as] if used_as else 0), before and inner)
        out.pop(path, None)
        return out

    def meant(self, path, name, depth=0):
        """What a class name in a file means: (the project's file that defines it, class), or (None, `module.Class`) from outside."""
        if (path, name) in self.defined:
            return path, name
        head, _, last = name.rpartition('.')
        outside = None      # of `try: from fast import X / except ImportError: from .base import X`, the project's own counts
        for used_as, target, _, module, taken in self.seen[path]:
            if head and used_as == head:      # `orders.Payer`, `typing.Protocol`
                if target and taken is None:
                    return self.meant(target, last, depth + 1) if depth < 8 else (None, name)
                outside = outside or (module + '.' + taken if taken else module) + '.' + last
            if not head and used_as == name and taken:
                if target and depth < 8:
                    return self.meant(target, taken, depth + 1)
                outside = outside or module + '.' + taken
            if not head and used_as is None and target and (target, name) in self.defined:
                return target, name
        return None, outside or name

    def classes(self):
        """[(path, class, what each base means, is it an interface)]."""
        def name_of(node):
            node = node.value if isinstance(node, ast.Subscript) else node      # Protocol[T]
            return node.id if isinstance(node, ast.Name) else dotted(node)
        found = [(f, node) for f in self.modules for node in ast.walk(self.trees[f]) if isinstance(node, ast.ClassDef)]
        self.defined = {(f, node.name) for f, node in found}
        out = []
        for f, node in found:
            bases = [self.meant(f, b) for b in map(name_of, node.bases + [k.value for k in node.keywords if k.arg == 'metaclass']) if b]
            abstract = any(isinstance(d, (ast.FunctionDef, ast.AsyncFunctionDef)) and any((name_of(x) or '').endswith('abstractmethod') for x in d.decorator_list) for d in node.body)
            plain = {name for where, name in bases if where is None}
            out.append((f, node.name, bases, abstract or bool(plain & {'abc.ABC', 'abc.ABCMeta', 'typing.Protocol', 'typing_extensions.Protocol'})))
        return out


def absolute_imports(tree):
    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            yield from (a.name for a in node.names)
        elif isinstance(node, ast.ImportFrom) and not node.level:
            yield node.module
            yield from (node.module + '.' + a.name for a in node.names)


# ---- the model

def default_ids(source):
    """The id a module gets when the notes give none: its import name less the package's own; a longer one where two would be the same."""
    def short(m):
        top = source.top[m.root]
        return m.name[len(top) + 1:] if top and m.name.startswith(top + '.') else m.name or stem(m.path) or 'top'

    def tail(m, k):
        return '/'.join(source.roots[m.root].split('/')[-k:]) + '/' + short(m)
    out = {f: short(m) for f, m in source.modules.items()}
    longer = [lambda m: m.name] + [lambda m, k=k: tail(m, k) for k in range(1, 1 + max((r.count('/') + 1 for r in source.roots), default=0))] + [lambda m: m.path]
    twice = collections.defaultdict(list)
    for f, i in out.items():
        twice[i].append(f)
    for i, same in twice.items():
        if len(same) > 1:
            ways = longer if len({source.modules[f].root for f in same}) == 1 else longer[1:]
            taken = {x for f, x in out.items() if f not in same}
            for way in ways:
                names = {f: way(source.modules[f]) for f in same}
                if len(set(names.values())) == len(same) and not taken & set(names.values()):
                    break
            out.update(names)
    return out


def build(root, notes, files=None):
    made = {notes['output'] + end for end in ('.md', '.json', '.html')}
    files = [f for f in (core.files_of(root) if files is None else files) if f not in made]
    source = Source(root, notes, files)
    ids, wrong = default_ids(source), []
    rows = {r['id']: r for r in notes['component']}
    owned, claims = collections.defaultdict(list), collections.defaultdict(list)      # files of a component; who names a module, how closely
    for r in notes['component']:
        for p in r['paths']:
            fits = matcher(root, p)
            got = [f for f in files if fits(f)]
            if not got and not exists(root, p, files):
                wrong.append('%s [[component]] %s: nothing is at %s (a file that git ignores does not count): correct the path, or remove the component' % (NOTES, r['id'], p))
            for f in got:
                if f in source.modules:
                    claims[f].append((f == p, len(p), r['id']))
                else:
                    owned[r['id']].append(f)
    owner = {}
    for f in source.modules:
        best = sorted(set(claims[f]), reverse=True)
        if len(best) > 1 and best[0][:2] == best[1][:2]:
            wrong.append('%s: %s belongs to two components, %s and %s: name it in the `paths` of one' % (NOTES, f, best[0][2], best[1][2]))
        owner[f] = best[0][2] if best else ids[f]
        if not best and rows.get(ids[f], {}).get('paths'):
            wrong.append('%s: the module %s would get the id %s, which another component has: name the module in the `paths` of a component' % (NOTES, f, ids[f]))
        owned[owner[f]].append(f)

    parts = {}
    for i in dict.fromkeys([r['id'] for r in notes['component']] + sorted(set(owner.values()))):
        r, own = rows.get(i, {}), [f for f in source.modules if owner[f] == i]
        if not own and not r.get('paths'):
            wrong.append('%s [[component]] %s: no module has this id and it has no `paths`: correct the id, or remove the component' % (NOTES, i))
        mine = set(own)
        for f in own:      # a file that another component names more closely is not this one's
            owned[i] = [x for x in owned[i] if x not in source.modules or x in mine]
        parts[i] = {'id': i, 'title': r.get('title') or i, 'kind': r.get('kind') or 'component', 'purpose': r.get('purpose') or '', 'row': r,
                    'paths': r.get('paths') or sorted(own), 'files': len(set(owned[i])), 'python': own, 'lines': sum(source.lines[f] for f in own),
                    'links': {}, 'tested_by': [], 'implements': list(r.get('implements', [])), 'parent': r.get('parent')}
    if not parts and not wrong:
        wrong.append('%s: no component: add a [[component]] with an `id` and its `paths`, or a [[python]] with its `root`' % NOTES)

    for f, uses in source.refs.items():
        for target, (refs, lazy) in uses.items():
            i = owner[target]
            if f in source.tests:
                if f not in parts[i]['tested_by']:
                    parts[i]['tested_by'].append(f)
            elif owner[f] != i:
                before = parts[owner[f]]['links'].get(i, (0, True))
                parts[owner[f]]['links'][i] = (before[0] + refs, before[1] and lazy, True)
    twice = []
    for c in parts.values():
        for target, refs in c['row'].get('depends_on', {}).items():
            if target not in parts or target == c['id']:
                wrong.append('%s [[component]] %s: `depends_on` %s: %s' % (NOTES, c['id'], target, 'that is itself' if target == c['id'] else 'no component has this id'))
            elif target in c['links']:
                twice.append('%s to %s' % (c['id'], target))
            else:
                c['links'][target] = (None if refs == NOT_COUNTED else refs, False, False)
        for t in c['row'].get('tested_by', []):
            if not exists(root, t, files):
                wrong.append('%s [[component]] %s: `tested_by`: nothing is at %s' % (NOTES, c['id'], t))
        c['tested_by'] = sorted(set(c['tested_by']) | set(c['row'].get('tested_by', [])))
        for s in c['row'].get('spec', []):
            if not exists(root, s['path'].partition('#')[0], files):
                wrong.append('%s [[component]] %s: spec: nothing is at %s' % (NOTES, c['id'], s['path']))
        if c['parent'] and c['parent'] not in parts:
            wrong.append('%s [[component]] %s: `parent`: no component has the id %s' % (NOTES, c['id'], c['parent']))
        if not c['parent'] and c['python']:
            c['parent'] = package_of(source, owner, c)

    interfaces = read_interfaces(source, owner, parts)
    for r in notes['interface']:
        if not exists(root, r['path'], files):
            wrong.append('%s [[interface]] %s: nothing is at %s' % (NOTES, r['id'], r['path']))
        if r['id'] in interfaces:
            twice.append('interface ' + r['id'])
        interfaces.setdefault(r['id'], r['path'])
    for c in parts.values():
        wrong += ['%s [[component]] %s: `implements` %s: no interface has this id' % (NOTES, c['id'], x) for x in c['implements'] if x not in interfaces]
        c['implements'] = sorted(set(c['implements']))
        c['links'] = dict(sorted(c['links'].items(), key=lambda l: (-(l[1][0] or 0), l[0])))
    if wrong:
        raise Problem(*sorted(set(wrong)))
    for c in parts.values():
        seen, up = {c['id']}, c['parent']
        while up:
            if up in seen:
                raise Problem('%s: %s is inside itself through `parent`' % (NOTES, up))
            seen.add(up)
            up = parts[up]['parent']
    return {'notes': notes, 'parts': parts, 'interfaces': interfaces, 'files': files, 'source': source, 'twice': twice}


def package_of(source, owner, c):
    """The component of the nearest package around a module, other than the package at the root."""
    folder = posixpath.dirname(stem(min(c['python'], key=lambda f: (f.count('/'), len(f), f))))
    while folder and folder not in source.roots:
        around = source.by_stem.get(folder)
        if around and around.endswith('__init__.py') and owner[around] != c['id']:
            return owner[around]
        folder = posixpath.dirname(folder)
    return None


def read_interfaces(source, owner, parts):
    """{id: path}; each component that has a class with that base gets it in `implements`."""
    classes = source.classes()
    named = collections.Counter(name for _, name, _, is_one in classes if is_one)
    ids = {(path, name): name if named[name] == 1 else '%s.%s' % (owner[path], name) for path, name, _, is_one in classes if is_one}
    twice = collections.Counter(ids.values())
    ids = {(path, name): i if twice[i] == 1 else '%s:%s' % (path, name) for (path, name), i in ids.items()}
    for path, _, bases, _ in classes:
        parts[owner[path]]['implements'] += [ids[b] for b in bases if b in ids]
    return {i: path for (path, _), i in ids.items()}


def carried_counts(model, before):
    """Puts the last map's numbers on what the script counts itself: a moved count alone does not make a map stale. Returns how many moved."""
    old = {c['id']: c for c in before.get('components', []) if isinstance(c, dict) and isinstance(c.get('id'), str)}
    moved = 0
    for c in model['parts'].values():
        was = old.get(c['id'], {})
        for key in ('files', 'lines'):
            if isinstance(was.get(key), int) and was[key] != c[key] and c[key]:
                c[key], moved = was[key], moved + 1
        links = {l['id']: l.get('refs') for l in was.get('depends_on', []) if isinstance(l, dict) and 'id' in l}
        for target, (refs, lazy, read) in c['links'].items():
            if read and isinstance(links.get(target), int) and links[target] != refs:
                c['links'][target], moved = (links[target], lazy, read), moved + 1
        c['links'] = dict(sorted(c['links'].items(), key=lambda l: (-(l[1][0] or 0), l[0])))
    return moved


# ---- facts of the graph

def groups(edges):
    """The sets of components that reach each other, in dependency order (Tarjan, without recursion)."""
    index, low, stack, on, out = {}, {}, [], set(), []
    for start in edges:
        if start in index:
            continue
        work = [(start, iter(sorted(edges[start])))]
        index[start] = low[start] = len(index)
        stack.append(start)
        on.add(start)
        while work:
            node, targets = work[-1]
            for t in targets:
                if t not in index:
                    index[t] = low[t] = len(index)
                    stack.append(t)
                    on.add(t)
                    work.append((t, iter(sorted(edges[t]))))
                    break
                if t in on:
                    low[node] = min(low[node], index[t])
            else:
                work.pop()
                if work:
                    low[work[-1][0]] = min(low[work[-1][0]], low[node])
                if low[node] == index[node]:
                    group = []
                    while not group or group[-1] != node:
                        group.append(stack.pop())
                        on.discard(group[-1])
                    out.append(sorted(group))
    return out


def layout(parts):
    """Where the page draws each box: the column is how deep its dependencies go, the row follows the mean row of what it depends on."""
    edges = {i: set(c['links']) for i, c in parts.items()}
    depth = {}
    for group in groups(edges):      # what a group depends on comes before it
        level = max((depth[t] + 1 for i in group for t in edges[i] if t not in group), default=0)
        depth.update((i, level) for i in group)
    columns = collections.defaultdict(list)
    for i in sorted(parts):
        columns[depth[i]].append(i)
    row = {i: n for column in columns.values() for n, i in enumerate(column)}
    for _ in range(2):
        for _, column in sorted(columns.items()):
            column.sort(key=lambda i: (sum(row[t] for t in edges[i]) / len(edges[i]) if edges[i] else 0, i))
            row.update((i, n) for n, i in enumerate(column))
    return {'box': [BOX_W, BOX_H], 'width': 2 * MARGIN + max(columns) * COLUMN + BOX_W, 'height': 2 * MARGIN + (max(map(len, columns.values())) - 1) * ROW + BOX_H,
            'at': {i: [MARGIN + depth[i] * COLUMN, MARGIN + row[i] * ROW] for i in parts}}


# ---- the three files

def codes(ids):
    return ', '.join('`%s`' % i for i in ids)


def many(n, word):
    return '%d %s%s' % (n, word, '' if n == 1 else 's')


def heading_of(title):
    """The generated heading that a section of the notes belongs under, or None."""
    said = re.sub(r'^\d+[.)]?\s+(?:[\u2014\u2013-]\s+)?', '', core.plain(title)).lower()
    said = {'processes': COMPONENTS.lower(), 'interfaces': INTERFACES.lower()}.get(said, said)
    return next((h for h in GENERATED if said == h.lower()), None)


def limits(notes, parts):
    """What the way of reading cannot see, before what the notes add."""
    out = []
    if notes['python']:
        out += ['**Python links are read from `import` statements, not from running code.** A number is how often the imported names are used in the '
                'file; 0 means imported and not used by name. A class or function that a package passes on from its `__init__.py` counts for the package. '
                'Imports by a computed name, attributes reached through an object and names in text are not seen.',
                '**`tested by` means that a test file imports the component**, not that the test was run or covers it.']
    kept = [c for c in parts.values() if not c['python'] or any(not l[2] for l in c['links'].values())]
    if kept:
        out.append('**%s kept by hand** in `%s`%s. The script checks that the paths and names exist, not that a link still holds; its `--check` '
                   'names the ones whose files changed since they were read.' % (
                       'All components and links are' if len(kept) == len(parts) and not notes['python'] else 'The links of %s are' % many(len(kept), 'component'),
                       NOTES, ', read at `%s`' % notes['read_at'] if notes.get('read_at') else ''))
    return out + notes['cannot_see']


def read_with(notes):
    return (['Python `ast`, by the documentation script'] if notes['python'] else []) + notes['read_with']


def roots(notes):
    return notes['roots'] or list(dict.fromkeys([p['root'] for p in notes['python']] + [p for c in notes['component'] for p in c['paths']]))


def render(model, stamp):
    notes, parts, interfaces = model['notes'], model['parts'], model['interfaces']
    stem = posixpath.basename(notes['output'])
    used = {i: sorted(((c['id'], c['links'][i][0]) for c in parts.values() if i in c['links']), key=lambda u: (-(u[1] or 0), u[0])) for i in parts}
    under = collections.defaultdict(list)
    for s in notes['section']:
        under[heading_of(s['title'])].append(s)
    links = sum(len(c['links']) for c in parts.values())

    def counted(pairs):
        return ', '.join('`%s`%s' % (i, '' if n is None else ' [%d]' % n) for i, n in pairs) or 'none'

    def text_under(name):
        return [x for s in under[name] for x in (s['text'].strip('\n'), '')]
    title = '# System map: ' + notes['project']
    top = ['**Built at `%s` (%s)%s.** The same map as data and as a page: [%s.json](%s.json), [%s.html](%s.html).' % (
               stamp['commit'], stamp['generated'], ' plus uncommitted changes' if stamp['uncommitted_changes'] else '', stem, stem, stem, stem),
           'The commit is the last one that had changed what the map is read from. `%s --check` says whether the map still fits the source.' % COMMAND, '',
           '- **Mapped:** ' + ', '.join('`%s`' % r for r in roots(notes)),
           '- **Counts:** %s, %s, %s between components' % (many(len(parts), 'component'), many(sum(c['files'] for c in parts.values()), 'file'), many(links, 'link')),
           '- **Read with:** ' + ('; '.join(read_with(notes)) or 'not recorded'), '']
    how = text_under(HOW) or ['1. Find the component in the table, or select it on the page.', '2. Open what it depends on before you change it, and check what uses it.',
                              '3. Run the tests it names.', '']
    cannot = ['- ' + re.sub(r'\n(?=.)', '\n  ', x.strip()) for x in limits(notes, parts)] + [''] + text_under(CANNOT)
    rows = []
    for c in parts.values():
        where = c['paths'] if len(c['paths']) <= 4 else c['paths'][:3] + ['%d more in the JSON' % (len(c['paths']) - 3)]
        size = many(c['lines'], 'line') if c['python'] and len(c['python']) == c['files'] else many(c['files'], 'file')
        name = '`%s`' % c['id'] + ('' if c['title'] == c['id'] else '<br>' + core.shown(c['title'])) + ('<br>in `%s`' % c['parent'] if c['parent'] else '')
        rows.append([name, c['purpose'] or NO_PURPOSE, '<br>'.join('`%s`' % w if w in c['paths'] else w for w in where), size,
                     counted((t, l[0]) for t, l in c['links'].items()), counted(used[c['id']]),
                     codes(posixpath.basename(t) for t in c['tested_by']) or 'none'])
    specs = any(c['row'].get('spec') for c in parts.values())
    if specs:
        for r, c in zip(rows, parts.values()):
            r.append('<br>'.join('[%s](%s)%s' % (posixpath.basename(s['path']), core.url(posixpath.relpath(s['path'], posixpath.dirname(notes['output']) or '.')),
                                               ': ' + s['status'] if s.get('status') else '') for s in c['row'].get('spec', [])) or 'none')
    table = core.table(['Component', 'What it is for', 'Where', 'Size', 'Depends on', 'Used by', 'Tested by'] + (['Spec'] if specs else []), rows)
    leaves = [i for i, c in parts.items() if not c['links']]
    cycles = [g for g in groups({i: set(c['links']) for i, c in parts.items()}) if len(g) > 1]
    lazy = ['`%s` to `%s`' % (i, t) for i, c in parts.items() for t, l in c['links'].items() if l[1]]
    direction = ['- Components that depend on no other: %s.' % (codes(leaves) or 'none'),
                 '- Cycles: %s.' % ('; '.join(' and '.join('`%s`' % i for i in g) for g in cycles) or 'none')]
    direction += ['- Links only through an import inside a function: %s.' % ('; '.join(lazy) or 'none')] if notes['python'] else []
    out = [title, '', '<!-- ' + BY_SCRIPT + '. Do not edit: change the source or %s, then run it again. -->' % NOTES, ''] + top
    out += ['## ' + HOW, ''] + how + ['## ' + CANNOT, ''] + cannot
    out += ['## ' + COMPONENTS, '', 'The number after a component is how many references the link has.', ''] + table + [''] + text_under(COMPONENTS)
    out += ['## ' + DIRECTION, ''] + direction + [''] + text_under(DIRECTION)
    if interfaces or under[INTERFACES]:
        out += ['## ' + INTERFACES, '']
        if interfaces:
            out += core.table(['Interface', 'File', 'Implemented in'], [('`%s`' % i, '`%s`' % p, codes(c['id'] for c in parts.values() if i in c['implements'])
                                                                         or '**none found**') for i, p in sorted(interfaces.items())]) + ['']
        out += text_under(INTERFACES)
    for s in under[None]:
        out += ['## ' + s['title'], '', s['text'].strip('\n'), '']

    entries = []
    for c in parts.values():
        e = {'id': c['id'], 'title': c['title'], 'kind': c['kind'], 'purpose': core.plain(c['purpose'] or NO_PURPOSE), 'paths': c['paths'], 'files': c['files']}
        if c['python']:
            e['lines'] = c['lines']
        e['depends_on'] = [dict({'id': t, 'refs': n}, **({'lazy': True} if late else {}), **({} if read else {'by_hand': True})) for t, (n, late, read) in c['links'].items()]
        e['tested_by'] = c['tested_by']
        for key, value in (('parent', c['parent']), ('specs', [{'path': s['path'], 'status': core.plain(s.get('status', ''))} for s in c['row'].get('spec', [])]),
                           ('implements', c['implements'])):
            if value:
                e[key] = value
        entries.append(e)
    data = {'schema': 1, 'generated_by': BY_SCRIPT, 'project': notes['project'], **stamp, 'roots': roots(notes), 'read_with': [core.plain(x) for x in read_with(notes)],
            'cannot_see': [core.plain(x) for x in limits(notes, parts)], 'components': entries,
            'interfaces': [{'id': i, 'path': p} for i, p in sorted(interfaces.items())]}

    def block(lines):
        return core.markdown_html('\n'.join(lines), 0)
    fill = {'title': html.escape(core.plain(title[2:])), 'built': block(top), 'cannot': block(cannot), 'how': block(how),
            'components': block(text_under(COMPONENTS)), 'table': block(table), 'direction': block(direction + [''] + text_under(DIRECTION)),
            'sections': block(out[out.index('## ' + INTERFACES) if '## ' + INTERFACES in out else len(out) - sum(4 for _ in under[None]):])}
    body = re.sub(r'\{(\w+)\}', lambda m: fill[m.group(1)], core.asset('system_map.body.html'))
    page = core.page(core.plain(title[2:]), 'system_map.css', 'system_map.js', body, {'components': entries, 'layout': layout(parts)})
    return {notes['output'] + '.md': '\n'.join(out).rstrip('\n') + '\n', notes['output'] + '.json': core.json_text(data), notes['output'] + '.html': page}


# ---- what only gets printed

def warnings(root, model):
    """Printed at every run and never written into the files, because they change with files that move no link."""
    notes, parts, files = model['notes'], model['parts'], model['files']
    out = core.ignored(root, [NOTES] + [notes['output'] + end for end in ('.md', '.json', '.html')])
    without = [i for i, c in parts.items() if not c['purpose']]
    if without:
        out.append('no purpose line in the notes: ' + listed(without))
    if model['twice']:
        out.append('links in the notes that the script also reads, so the notes are not used; remove them there: ' + listed(model['twice']))

    # The hand-kept links: which were read before their files last changed?
    changed, lost, never = {}, [], []
    skip = {NOTES} | {notes['output'] + end for end in ('.md', '.json', '.html')}
    inside_git = core.git(root, 'rev-parse', '--git-dir') is not None
    late = []
    for i, c in parts.items():
        if c['python'] and all(l[2] for l in c['links'].values()):
            continue
        at = c['row'].get('read_at') or notes.get('read_at')
        if not at:
            never.append(i)
            continue
        if at not in changed:
            named = None if core.git(root, 'rev-parse', '--verify', '--quiet', at + '^{commit}') is None else core.git(root, 'diff', '--name-only', '-z', '--no-renames', '--relative', at, '--')
            new = core.git(root, 'ls-files', '-z', '--others', '--exclude-standard') or ''
            changed[at] = None if named is None else [f for f in (named + new).split('\0') if f and f not in skip]
        if changed[at] is None:
            lost.append(at)
        elif any(fits(f) for fits in (matcher(root, p) for p in c['paths']) for f in changed[at]):
            late.append(i)
    if late:
        out.append('files changed since their links were read, so read these again and then set `read_at`: ' + listed(late))
    if lost and not inside_git:
        out.append('there is no git here, so nobody can say whether the links kept by hand are old')
    elif lost:
        out.append('`read_at` names a commit this repository does not have (%s), so what changed since cannot be said: after a squash merge give the '
                   'commit on the main branch' % ', '.join(dict.fromkeys(lost)))
    if never:
        out.append('kept by hand with no `read_at`, so nobody can say whether they are old: ' + listed(never))

    source = model['source']
    if source.unresolved:
        out.append('imports that look like the project\'s own and name no module the script knows, so a link may be missing: '
                   + ', '.join('`%s` (%s)' % x for x in source.unresolved.items()))
    if source.guessed:
        out.append('imports read as a module of the project, which the source does not prove; if one is an installed library, name it in pyproject.toml or requirements.txt: '
                   + ', '.join('`%s` as %s (%s)' % (n, target, path) for (n, target), path in source.guessed.items()))
    if source.left:
        out.append('imports read as an installed library, though the project has a file of that name: '
                   + ', '.join('`%s`, not %s (%s)' % (n, target, path) for (n, target), path in source.left.items()))
    if notes['python']:
        held = [matcher(root, p) for c in parts.values() for p in c['paths']]
        apart = [f for f in files if f.endswith('.py') and f not in source.modules and not TEST_FILE(f) and not re.search(r'(?:^|/)(?:tests?/|conftest\.py$|setup\.py$|noxfile\.py$)', f)
                 and (not f.startswith(('.', 'docs/')) or any(h(f) for h in held))]
        if apart:
            out.append('Python files under no [[python]], so their imports are not read (%d): %s' % (len(apart), listed(apart)))
    if notes['roots']:
        inside_roots = [matcher(root, r) for r in notes['roots']]
        taken = [matcher(root, p) for c in parts.values() for p in c['paths'] + c['tested_by']] + [
            matcher(root, x) for x in [t for p in notes['python'] for t in p['tests']] + [i['path'] for i in notes['interface']]]
        loose = [f for f in files if f not in skip and any(r(f) for r in inside_roots) and not any(t(f) for t in taken)]
        if loose:
            out.append('files under `roots` that no component holds (%d): %s' % (len(loose), listed(loose)))
    if not any(re.match(r'[\d.) ]*runtime', core.plain(s['title']), re.I) for s in notes['section']):
        out.append('the notes have no section that starts with "Runtime": say what runs where, or that it is one process')
    names = collections.defaultdict(list)
    for s in notes['section']:
        for span in re.findall(r'(?<!`)`([^`\n]+)`(?!`)', s['text']):
            if re.fullmatch(r'\.?[\w-][\w./-]*/[\w.-]+\.[a-z]\w{0,5}', span) and not re.match(r'\.\.?/', span):
                names[span].append(s['title'])
    known = '\n' + '\n'.join(files) + '\n'
    missing = [n for n in names if '/' + n + '\n' not in known and '\n' + n + '\n' not in known and not os.path.exists(os.path.join(root, n))]
    if missing:
        out.append('paths in the sections of the notes that no file has: ' + listed('`%s` (%s)' % (n, names[n][0]) for n in missing))
    return out


def listed(names, most=12):
    names = list(names)
    return ', '.join(names[:most]) + (' and %d more' % (len(names) - most) if len(names) > most else '')


# ---- the commands

def last(root, notes):
    try:
        data = json.loads(core.on_disk(root, notes['output'] + '.json') or '{}')
        return data if isinstance(data, dict) and 'generated_by' in data and isinstance(data.get('components'), list) else {}
    except ValueError:
        return {}


def prepared(root):
    notes = read_notes(root)
    model = build(root, notes)
    read = [p for c in notes['component'] for p in c['paths']] + [p['root'] for p in notes['python']] + [t for p in notes['python'] for t in p['tests']]
    guard(root, notes['output'], [NOTES] + list(model['source'].modules) + [p for p in read if os.path.isfile(os.path.join(root, p))], NOTES)
    by_hand(root, notes, NOTES, 'System map: ', 'components')
    return notes, model, last(root, notes), [s for p in read for s in pathspec(root, p)] + [NOTES]


def summary(model):
    parts = model['parts']
    links = [l for c in parts.values() for l in c['links'].values()]
    return '%d components, %d links: %d read from the source, %d kept by hand' % (len(parts), len(links), sum(l[2] for l in links), sum(not l[2] for l in links))


def generate(root):
    notes, model, before, inputs = prepared(root)
    lines = [summary(model)] + ['warning: ' + w for w in warnings(root, model)]
    if before and not stale(root, render(model, old_stamp(before))):
        return 0, ['already current, nothing written'] + lines
    files = render(model, core.stamp(root, list(dict.fromkeys(inputs))))
    core.write_all(root, files)
    return 0, ['written: ' + ', '.join(files)] + lines


def check(root):
    """Judged by content, with the stamp and the counts the files carry: a map is stale when a component, a link, a test or a text changed."""
    notes, model, before, _ = prepared(root)
    said = warnings(root, model)
    moved = carried_counts(model, before)
    if moved:
        said.append('%d counts (lines, files, references) moved since the last run; the next run writes them' % moved)
    bad = stale(root, render(model, old_stamp(before)))
    if bad:
        return 1, ['stale: ' + b for b in bad] + changes(model, before) + ['to fix: ' + COMMAND] + ['warning: ' + w for w in said]
    return 0, ['current: %s.md, .json and .html' % notes['output'], summary(model)] + ['warning: ' + w for w in said]


def changes(model, before):
    """What moved between the last map and the source, in a few lines."""
    old = {c['id']: c for c in before.get('components', []) if isinstance(c, dict) and 'id' in c}
    if not old:
        return []
    now, out = model['parts'], []
    links = [{(i, t) for i, c in now.items() for t in c['links']}, {(i, l['id']) for i, c in old.items() for l in c.get('depends_on', [])}]
    for said, names in (('new components', now.keys() - old.keys()), ('components gone', old.keys() - now.keys()),
                        ('new links', {'%s to %s' % x for x in links[0] - links[1]}), ('links gone', {'%s to %s' % x for x in links[1] - links[0]})):
        if names:
            out.append('%s: %s' % (said, listed(sorted(names))))
    return out


# ---- the first notes file

def long_text(text):
    text = text.strip('\n')
    return q(text) if "'''" in text or re.search(r'[\x00-\x08\x0b-\x1f\x7f]', text) else "'''\n%s\n'''" % text


def sections_of(text):
    """[(title, text)] of every `## ` section, and what stands before the first."""
    out, fence = [('', [])], ''
    for line in text.split('\n'):
        mark = re.match(r'^\s*(`{3,}|~{3,})', line)
        if mark:
            fence = '' if fence and line.strip().startswith(fence) else fence or mark.group(1)
        head = None if fence else re.match(r'^##\s+(.*?)\s*#*$', line)
        if head:
            out.append((head.group(1), []))
        else:
            out[-1][1].append(line)
    return [(t, '\n'.join(x).strip('\n')) for t, x in out]


def without_tables(text, firsts, dropped):
    """The text without the tables that the script writes itself: those whose first column has one of these headings. `dropped` gets their columns."""
    out, lines, fence, n = [], text.split('\n'), '', 0
    while n < len(lines):
        line = lines[n]
        mark = re.match(r'^\s*(`{3,}|~{3,})', line)
        if mark:
            fence = '' if fence and line.strip().startswith(fence) else fence or mark.group(1)
        if not fence and '|' in line and n + 1 < len(lines) and '|' in lines[n + 1] and core.CELL_LINE.match(lines[n + 1]) \
                and core.plain(core.cells(line)[0]).lower() in firsts:
            dropped.append(' | '.join(core.plain(c) for c in core.cells(line)))
            while n < len(lines) and '|' in lines[n]:
                n += 1
            while out and not out[-1].strip():
                out.pop()
            if out and re.match(r'#{3,6}\s', out[-1]):      # a heading that stood over that table alone
                rest = next((x for x in lines[n:] if x.strip()), '#')
                if rest.startswith('#'):
                    out.pop()
            out.append('')
            continue
        out.append(line)
        n += 1
    return re.sub(r'\n{3,}', '\n\n', '\n'.join(out)).strip('\n')


def as_markdown(text):
    """The JSON holds plain text. As Markdown, the `*` of a file pattern and the `_` before a name would be read as emphasis."""
    if not isinstance(text, str) or '`' in text:
        return text
    return re.sub(r'(?<!\S)([("\']*)((?=[^\s*]*\*|_|[^\s]*_[.,;:)"\']*(?!\S))[^\s]*?)([.,;:)"\']*)(?!\S)', r'\1`\2`\3', text)


def python_roots(files, named):
    """[(root, its tests)] for the Python that the old map names, or for every Python file when there is no map."""
    is_test = re.compile(r'(?:^|/)tests?/|(?:^|/)(?:test_[^/]*|[^/]*_test|conftest)\.py$')
    code = [f for f in files if f.endswith('.py') and not is_test.search(f) and f not in ('setup.py', 'noxfile.py')
            and (not f.startswith(('.', 'docs/')) if named is None else f in named or not f.startswith('.') and any(under(p, f) for p in named))]
    have, out = set(files), {}
    for f in code:
        folder = posixpath.dirname(f)
        while folder and posixpath.dirname(folder) + '/__init__.py' in have:
            folder = posixpath.dirname(folder)
        out.setdefault(folder or '.', [])
    out = {r: [] for r in out if r == '.' or not any(r != o and r.startswith(o + '/') for o in out)}
    tests = sorted({m.group(1) for m in (re.match(r'((?:.*?/)?tests?)/', f) for f in files if TEST_FILE(f)) if m})
    for t in tests:      # the tests go with the root that shares most of the path
        near = max(out, key=lambda r: (len(posixpath.commonpath([r + '/x', t + '/x'])), r != '.', r), default=None)
        if near and (posixpath.commonpath([near + '/x', t + '/x']) or len(out) == 1 or t in ('test', 'tests')):
            out[near].append(t)
    return sorted(out.items())


def start(root, python, output):
    if os.path.exists(os.path.join(root, NOTES)):
        raise Problem('%s is already there: edit it, or move it away first' % NOTES)
    output = core.inside(root, output or 'docs/system-map', '--output')
    files, said = core.files_of(root), []
    text = core.on_disk(root, output + '.json')
    before = {}
    if text is not None:
        try:
            before = json.loads(text)
            assert isinstance(before['components'], list) and all(isinstance(c['id'], str) for c in before['components'])
        except (ValueError, KeyError, TypeError, AssertionError):
            raise Problem('%s.json could not be read as a system map: correct it, or move it away to start without it' % output)
    page = core.on_disk(root, output + '.md') or ''
    if page and not before:
        said.append('read this: %s.md has no JSON beside it, so its component table was not carried over; its other sections were. Write its '
                    'components into the notes, then delete %s.md (and .html): the script does not replace them' % (output, output))
    old = before.get('components', [])

    def there(path):
        return exists(root, path, files)

    def texts(value):
        return [x for x in value if isinstance(x, str) and x] if isinstance(value, list) else [value] if isinstance(value, str) and value else []

    def cleaned(paths):
        out = []
        for p in texts(paths):
            try:
                out.append(core.inside(root, p, 'path'))
            except Problem:
                out.append(p)
        return list(dict.fromkeys(out))
    gone, left_out, rows = [], [], []
    for c in old:
        paths = cleaned(c.get('paths'))
        gone += ['%s (%s)' % (p, c['id']) for p in paths if not there(p)]
        paths = [p for p in paths if there(p)]
        if not paths:
            left_out.append(c['id'])
            continue
        links = {}
        for l in c.get('depends_on') or []:
            if isinstance(l, str) or isinstance(l, dict) and isinstance(l.get('id'), str):
                links[l if isinstance(l, str) else l['id']] = None if isinstance(l, str) else l.get('refs')
        specs = [{'path': s} if isinstance(s, str) else s for s in c.get('specs') or [] if isinstance(s, str) or isinstance(s, dict) and isinstance(s.get('path'), str)]
        gone += ['%s (spec of %s)' % (s['path'], c['id']) for s in specs if not there(s['path'].partition('#')[0])]
        rows.append({'id': c['id'], 'title': c.get('title'), 'kind': c.get('kind'), 'purpose': as_markdown(c.get('purpose')), 'paths': paths, 'parent': c.get('parent'),
                     'tested_by': [t for t in cleaned(c.get('tested_by')) if there(t)], 'implements': texts(c.get('implements')), 'links': links,
                     'spec': [s for s in specs if there(s['path'].partition('#')[0])]})
        gone += ['%s (tests of %s)' % (t, c['id']) for t in cleaned(c.get('tested_by')) if not there(t)]
    ids = {r['id'] for r in rows}
    for r in rows:
        gone += ['the link %s to %s' % (r['id'], t) for t in r['links'] if t not in ids and t not in left_out]
        gone += ['the parent %s of %s' % (r['parent'], r['id'])] if r['parent'] and r['parent'] not in ids else []
        r['links'] = {t: n if isinstance(n, int) and not isinstance(n, bool) and n >= 0 else NOT_COUNTED for t, n in r['links'].items() if t in ids and t != r['id']}
        r['parent'] = r['parent'] if r['parent'] in ids else None
    if python is None:
        roots_of = python_roots(files, {p for r in rows for p in r['paths']} if old else None)
    else:
        roots_of = [('.' if p in ('.', './') else core.inside(root, p, '--python'), []) for p in python if p.lower() != 'none']
        near = dict(python_roots(files, None))
        roots_of = [(r, near.get(r, [])) for r, _ in roots_of]
    interfaces = [{'id': i['id'], 'path': i['path']} for i in before.get('interfaces') or []
                  if isinstance(i, dict) and isinstance(i.get('id'), str) and isinstance(i.get('path'), str) and there(i['path'])]
    known = {i['id'] for i in interfaces}
    gone += ['the interface %s' % (i.get('id') if isinstance(i, dict) else i) for i in before.get('interfaces') or [] if not isinstance(i, dict) or i.get('id') not in known]
    for i in before.get('interfaces') or []:      # some maps name the implementer beside the interface
        if isinstance(i, dict) and i.get('id') in known:
            for r in rows:
                if r['id'] in re.findall(r'[\w./-]+', ' '.join(texts(i.get('implemented_by')))):
                    r['implements'].append(i['id'])
    for r in rows:
        gone += ['%s implements %s' % (r['id'], x) for x in r['implements'] if x not in known]
        r['implements'] = list(dict.fromkeys(x for x in r['implements'] if x in known))

    sections, carried = [], []
    dropped, kept = [], []
    for title, body in sections_of(page):
        if not title:
            continue
        place = heading_of(title)
        if place == CANNOT and texts(before.get('cannot_see')):
            continue      # its list is in the JSON
        if place == COMPONENTS:
            body = without_tables(body, OWN_TABLES, dropped)
        elif place == INTERFACES and before.get('interfaces'):
            body = without_tables(body, ('interface', 'interfaces', 'contract', 'contracts', 'id', 'name'), dropped)
            if '\n|' in '\n' + body:
                kept.append(title)
        if body.strip():
            sections.append({'title': place or title, 'text': body})
            carried.append(title)
    listed_ids = collections.Counter(s['title'] for s in sections)
    for title in [t for t, n in listed_ids.items() if n > 1]:
        same = [s for s in sections if s['title'] == title]
        same[0]['text'] = '\n\n'.join(s['text'] for s in same)
        sections = [s for s in sections if s not in same[1:]]
    head = (core.git(root, 'rev-parse', '--short', 'HEAD') or '').strip()
    read_at = before.get('commit') if isinstance(before.get('commit'), str) and re.fullmatch('[0-9a-f]{7,40}', before['commit']) else '' if old else head

    def written(rows, interfaces):
        out = ['# What the system map needs and the source does not say. The map files are generated: edit this file, then run',
               '#   ' + COMMAND, '# The fields are explained in the `system-map` skill.', '',
               'project = ' + q(str(before.get('project') or os.path.basename(root))), 'output = ' + q(output)]
        if before:
            out.append('carried_over = %s      # so the first run may replace that map' % q(output + '.json'))
        if read_at:
            out.append('read_at = %s      # the commit at which the links below were last read' % q(read_at))
        for key in ('read_with', 'roots', 'cannot_see'):
            values = [x if key == 'roots' else as_markdown(x) for x in texts(before.get(key))]
            if key == 'read_with' and roots_of and not any(r['links'] for r in rows):
                values = []      # it told how links were read that the script now reads itself
            if key == 'roots':
                values = [p for p in cleaned(values) if there(p)]
            if values:
                out += ['%s = [' % key] + ['  %s,' % q(v) for v in values] + [']']
        for r, tests in roots_of:
            out += ['', '# The script reads the imports of every module under this folder.', '[[python]]', 'root = ' + q(r), 'tests = [%s]' % ', '.join(map(q, tests))]
        for r in rows:
            out += ['', '[[component]]', 'id = ' + q(r['id'])]
            out += ['%s = %s' % (k, q(r[k])) for k, usual in (('title', r['id']), ('kind', 'component'), ('purpose', ''), ('parent', None))
                    if isinstance(r[k], str) and r[k] and r[k] != usual]
            for k in ('paths', 'tested_by', 'implements'):
                if r[k]:
                    out += ['%s = [%s]' % (k, q(r[k][0]))] if len(r[k]) == 1 else ['%s = [' % k] + ['  %s,' % q(p) for p in r[k]] + [']']
            if r['spec']:
                out += ['spec = ['] + ['  { path = %s, status = %s },' % (q(s['path']), q(str(s.get('status') or ''))) for s in r['spec']] + [']']
            if r['links']:
                out += ['[component.depends_on]'] + ['%s = %s' % (q(t), n if isinstance(n, int) else q(n)) for t, n in r['links'].items()]
        for i in interfaces:
            out += ['', '[[interface]]', 'id = ' + q(i['id']), 'path = ' + q(i['path'])]
        for s in sections:
            out += ['', '[[section]]', 'title = ' + q(s['title']), 'text = ' + long_text(s['text'])]
        if not rows and not roots_of:
            out += ['', '# The folders the map covers: a file there that no component holds is reported.', '# roots = ["src"]', '', '# One entry for each part of the project. A number is how many references the link has.', '# [[component]]', '# id = "orders"',
                    '# purpose = "Takes an order and checks it."', '# paths = ["src/orders"]', '# [component.depends_on]', '# "stock" = 4']
        return '\n'.join(out) + '\n'

    text, by_hand_links, new_links, unsettled = written(rows, interfaces), [], [], []
    try:
        model = build(root, read_notes(root, text), files) if roots_of else None
    except Problem as e:      # written all the same: that file is where it is put right
        model, unsettled = None, e.lines
    if model:      # take out what the script reads itself, and say where it differs from the old map
        bare = default_ids(model['source'])
        for r in rows:
            c = model['parts'][r['id']]
            read = {t for t, l in c['links'].items() if l[2]}
            if c['python']:
                by_hand_links += ['%s to %s' % (r['id'], t) for t in r['links'] if t not in read and model['parts'][t]['python']]
                new_links += ['%s to %s' % (r['id'], t) for t in read if t not in r['links']] if old else []
            r['links'] = {t: n for t, n in r['links'].items() if t not in read}
            seen = {t for f, uses in model['source'].refs.items() if f in model['source'].tests for t in [f] if any(x in c['python'] for x in uses)}
            r['tested_by'] = [t for t in r['tested_by'] if t not in seen]
            if [bare.get(p) for p in r['paths']] == [r['id']]:
                r['paths'] = []
            up = package_of(model['source'], {f: i for i, x in model['parts'].items() for f in x['python']}, c) if c['python'] else None
            r['parent'] = None if r['parent'] == up else r['parent']
        found = read_interfaces(model['source'], {f: i for i, x in model['parts'].items() for f in x['python']}, model['parts'])
        interfaces = [i for i in interfaces if i['id'] not in found]
        for r in rows:
            r['implements'] = [i for i in r['implements'] if i not in found]
        added = sorted(set(model['parts']) - ids)
        text = written(rows, interfaces)
    core.write_all(root, {NOTES: text})

    said = ['written: ' + NOTES, 'earlier map: ' + ('%d components, %d carried over; %d sections of text' % (len(old), len(rows), len(carried)) if old or page else 'none')] + said
    said.append('Python read from: ' + (', '.join('%s (tests: %s)' % (r, ', '.join(t) or 'none') for r, t in roots_of) or 'nowhere; every link is kept by hand'))
    if model and old:
        said += ['links of the earlier map between Python components that no import shows, now kept by hand; remove each that is wrong: ' + listed(by_hand_links, 40)] if by_hand_links else []
        said += ['links that the source has and the earlier map did not: ' + listed(sorted(new_links), 40)] if new_links else []
        said += ['components that the earlier map did not have: ' + listed(added, 40)] if added else []
    if dropped:
        said.append('tables left out, because the script writes its own; what another column said is not carried over: %s' % '; '.join(dropped))
    if kept:
        said.append('read this: a table was kept in %s; remove it if it repeats what the script writes' % ', '.join(kept))
    if unsettled:
        said += ['read this: the notes need a correction before the map can be written:'] + ['  ' + x for x in unsettled]
        if roots_of and any(r['links'] for r in rows):
            said.append('  the links of the earlier map were not compared with the source for that reason, so all of them are in the notes: once corrected, '
                        'remove the links between Python components that no import shows')
    if left_out:
        said.append('read this: components with no path that still exists, left out with the links to them: ' + ', '.join(left_out))
    if gone:
        said.append('read this: named by the earlier map and not there (any more), left out: ' + listed(gone, 40))
    other = sorted({k for c in old for k in c} - {'id', 'title', 'kind', 'purpose', 'paths', 'depends_on', 'tested_by', 'specs', 'implements', 'parent', 'used_by', 'lines', 'files'})
    other += sorted({'interfaces: ' + k for i in before.get('interfaces') or [] if isinstance(i, dict) for k in i} - {'interfaces: id', 'interfaces: path', 'interfaces: implemented_by'})
    other += sorted(set(before) - {'schema', 'project', 'commit', 'generated', 'uncommitted_changes', 'roots', 'read_with', 'cannot_see', 'components', 'interfaces', 'generated_by'})
    if other:
        said.append('fields of the earlier system-map.json that the notes have no place for, not carried over: ' + ', '.join(other))
    if page and before:
        said.append('not carried over from the earlier %s.md: what stands above its first section, and its component table and the section on what the map '
                    'cannot see where they say more than the JSON' % output)
    if before:
        said.append('the first run replaces %s' % ', '.join(output + end for end in ('.md', '.json', '.html') if os.path.exists(os.path.join(root, output + end))))
    said.append('next: read %s once, then run the command without --start' % NOTES)
    return 0, said
