# Delivered by the agent packet and kept as shipped: a project's lint and format rules do not apply here (0.316.1).
# ruff: noqa
# fmt: off
"""Writes or checks the project documents that are generated, not written by hand: the roadmap, the system map, the memory page.
It also orders a tracker by importance.

    python generate_docs.py roadmap            write roadmap.md, roadmap.json and roadmap.html
    python generate_docs.py map                write system-map.md, system-map.json and system-map.html

    python generate_docs.py memory --digest <digest> --out <file>.html      write the memory page, outside the project

    python generate_docs.py order --tracker docs/TODO.md [--marks <file>.json] [--write]      order a tracker's open items by importance

    --check    write nothing; say whether the three files are current
    --commit   with roadmap, for a git hook: exit 1 if the commit being made changes the tracker, the notes, a spec they name or the roadmap
               and leaves the roadmap stale or a part of this out; it writes nothing
    --start    write the first notes file, from the existing roadmap.json or system-map.json if there is one
    --data     with memory: read the answer of Recallwright's `map` from this file, not from this session's record
    --marks    with order: the importance marks to write, [{"line": 19, "has": "T-12", "importance": "high", "due": "2027-01-18", "blocks": "..."}]
    --write    with order: change the tracker; without it, only say what would change

Run it from the project. Exit codes: 0 written or current, 1 stale (--check and --commit), 2 a source could not be read, the notes
are wrong, or the command failed: nothing is written then. Python 3.11 or later, standard library only.
"""
import argparse
import os
import subprocess
import sys
import traceback

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))


def project_root(given):
    if given:
        return os.path.abspath(given)
    here = os.path.dirname(os.path.abspath(__file__)).replace('\\', '/')
    if here.endswith('/.claude/scripts/docgen'):      # where a delivery puts it: the project is three folders up
        return os.path.abspath(here[:-len('/.claude/scripts/docgen')] or '/')
    try:
        r = subprocess.run(['git', 'rev-parse', '--show-toplevel'], capture_output=True, text=True, encoding='utf-8')
        if r.returncode == 0 and r.stdout.strip():
            return os.path.abspath(r.stdout.strip())
    except OSError:
        pass
    return os.getcwd()


def main(argv=None):
    p = argparse.ArgumentParser(prog='generate_docs.py', description=__doc__.splitlines()[0])
    p.add_argument('document', choices=['roadmap', 'map', 'memory', 'order'])
    mode = p.add_mutually_exclusive_group()
    mode.add_argument('--check', action='store_true', help='write nothing; exit 1 if a file is stale')
    mode.add_argument('--commit', action='store_true', help='with roadmap: judge the commit being made; for a git hook')
    mode.add_argument('--start', action='store_true', help='write the first notes file')
    p.add_argument('--root', help='the project folder (default: the one this script was delivered into)')
    p.add_argument('--tracker', action='append', help='with --start: a tracker file, repeatable; `none` for no tracker (default: looked for). With order: the one to order')
    p.add_argument('--python', action='append', help='with map --start: a Python package or folder of modules, repeatable; `none` for none (default: looked for)')
    p.add_argument('--output', help='with --start: where the document is, without its ending (default: docs/roadmap or docs/system-map)')
    p.add_argument('--digest', help="with memory: the digest of the `map` answer; it is looked up in this session's own record")
    p.add_argument('--data', help='with memory: a file with the whole `map` answer')
    p.add_argument('--out', help='with memory: the page to write, outside the project')
    p.add_argument('--marks', help='with order: a JSON file with the marks to write')
    p.add_argument('--write', action='store_true', help='with order: change the tracker')
    args = p.parse_args(argv)
    if args.commit and args.document != 'roadmap':
        p.error('--commit is for the roadmap')
    if args.document == 'memory':
        if args.check or args.start or not args.out or bool(args.digest) == bool(args.data):
            p.error('memory takes --out with either --digest or --data, and no --check or --start')
    elif args.digest or args.data or args.out:
        p.error('--digest, --data and --out are for the memory page')
    if args.document == 'order':
        if args.check or args.start or args.python or args.output or len(args.tracker or []) != 1:
            p.error('order takes one --tracker, with --marks and --write if wanted, and nothing else')
    elif args.marks or args.write:
        p.error('--marks and --write are for order')
    elif (args.tracker or args.python or args.output) and not args.start:
        p.error('--tracker, --python and --output go with --start; later they are read from the notes file')
    if args.tracker and args.document not in ('roadmap', 'order') or args.python and args.document != 'map':
        p.error('--tracker is for the roadmap and --python for the map')
    if sys.version_info < (3, 11):
        print('not run: Python 3.11 or later is needed, this is %d.%d' % sys.version_info[:2], file=sys.stderr)
        return 2
    sys.dont_write_bytecode = True      # no __pycache__ folder in the project
    import core
    if args.document == 'memory':
        import memory_page as document
    elif args.document == 'order':
        import tracker_order as document
    elif args.document == 'roadmap':
        import roadmap as document
    else:
        import system_map as document
    root = project_root(args.root)
    if not os.path.isdir(root):
        print('%s is not a folder' % root, file=sys.stderr)
        return 2
    try:
        if args.document == 'memory':
            code, lines = document.build(root, args.digest, args.data, args.out)
        elif args.document == 'order':
            code, lines = document.order(root, args.tracker[0], args.marks, args.write)
        elif args.start:
            code, lines = document.start(root, args.tracker or args.python, args.output)
        elif args.commit:
            code, lines = document.commit(root)
        elif args.check:
            code, lines = document.check(root)
        else:
            code, lines = document.generate(root)
    except core.Problem as e:
        print('%s: nothing written.\n%s' % (args.document, '\n'.join('- ' + x for x in e.lines)), file=sys.stderr)
        return 2
    except Exception:      # Python's own exit code for a crash is 1, which would mean "stale"
        print('%s: the command failed, nothing written.\n%s' % (args.document, traceback.format_exc()), file=sys.stderr)
        return 2
    if lines:
        print('\n'.join(lines))
    return code


if __name__ == '__main__':
    for stream in (sys.stdout, sys.stderr):      # a Windows console or pipe may not be UTF-8
        stream.reconfigure(encoding='utf-8', errors='replace')
    sys.exit(main())
