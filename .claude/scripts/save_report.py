"""Save a helper agent's report to a file, word for word (0.342.0).

    python -I .claude/scripts/save_report.py <agent id> <new file> [--round N]

A reviewer cannot write files, and a report typed again by hand costs time and can change. Claude Code keeps each helper
agent's messages in <its folder>/projects/<project>/<session>/subagents/agent-<id>.jsonl. This copies the newest report
from there: the last SubagentHandback call that was delivered, or, where it made no such call, the text it ended with; the
output then says so.
--round N takes the Nth report instead, counted from 1. It never looks for a heading, since reports differ.

It prints where it wrote, which report of how many, when that was sent and its length, never the text. Exit 0: written.
Exit 1: nothing written, and one line says why; the file must be new, and its folder must exist. It hides nothing: a
personal value or a secret in the report is in the file too, so replace it there. Claude Code only: Copilot CLI keeps
other files, which this does not read. Python 3.8 or later, no packages.
"""
import argparse
import glob
import json
import os
import re
import sys


def not_delivered(block):
    """Whether this answer to a hand-back says the caller did not get it: an error, or {"success": false, ...}."""
    if block.get("is_error"):
        return True
    content = block.get("content")
    for part in content if isinstance(content, list) else [content]:
        try:
            answer = json.loads(part.get("text") if isinstance(part, dict) else part)
        except (TypeError, ValueError):
            continue
        if isinstance(answer, dict) and answer.get("success") is False:
            return True
    return False


def reports(path):
    """-> ([(text, time)] in the order they were sent, whether they were handed back). Hand-backs that were not delivered are left out."""
    sent, lost, last = {}, set(), None
    with open(path, encoding="utf-8", newline="\n") as f:
        for line in f:
            try:
                entry = json.loads(line)
                message = entry.get("message") or {}
                blocks, role = message.get("content"), message.get("role")
            except (ValueError, AttributeError):      # a line still being written, or not a message
                continue
            # A copy of an earlier message, and an error of the service: neither is something the agent sent.
            if entry.get("type") == "api-request-blob" or entry.get("isApiErrorMessage"):
                continue
            if isinstance(blocks, str):
                blocks = [{"type": "text", "text": blocks}]
            for b in blocks if isinstance(blocks, list) else []:
                if not isinstance(b, dict):
                    continue
                if role == "assistant" and b.get("type") == "tool_use":
                    last = None      # what it said before a tool call was said on the way
                    text = (b.get("input") or {}).get("message") if b.get("name") == "SubagentHandback" else None
                    if isinstance(text, str) and text.strip():
                        sent.setdefault(b.get("id"), (text, entry.get("timestamp")))
                elif role == "assistant" and b.get("type") == "text" and str(b.get("text") or "").strip():
                    last = None if message.get("stop_reason") == "tool_use" else (b["text"], entry.get("timestamp"))
                elif b.get("type") == "tool_result" and not_delivered(b):
                    lost.add(b.get("tool_use_id"))
    if sent:
        return [report for i, report in sent.items() if i not in lost], True
    return ([last] if last else []), False


def main(argv=None):
    p = argparse.ArgumentParser(description="Save a helper agent's report to a new file, word for word.")
    p.add_argument("agent", help="the agent's id, as Claude Code gave it when the agent started")
    p.add_argument("file", help="the file to write; it must not exist")
    p.add_argument("--round", type=int, metavar="N", help="the Nth report, from 1, instead of the newest")
    a = p.parse_args(argv)

    def stop(why):
        print("NOT SAVED: " + why)
        return 1
    agent = a.agent[6:] if a.agent.startswith("agent-") else a.agent
    if not re.fullmatch(r"[A-Za-z0-9_-]+", agent):
        return stop("an agent id holds only letters, digits, - and _")
    root = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.join(os.path.expanduser("~"), ".claude")
    found = glob.glob(os.path.join(glob.escape(root), "projects", "*", "*", "subagents", "agent-%s.jsonl" % agent))
    if len(found) != 1:
        return stop("%s with the id %s in Claude Code's projects folder" % ("no agent" if not found else "%d agents" % len(found), agent))
    try:
        all_, handed = reports(found[0])
    except (OSError, UnicodeDecodeError) as e:
        return stop("the agent's messages could not be read (%s)" % type(e).__name__)
    if not all_:
        return stop("agent %s has sent no report yet" % agent)
    n = len(all_) if a.round is None else a.round
    if not 1 <= n <= len(all_):
        return stop("agent %s has sent %d report(s); there is no number %d" % (agent, len(all_), n))
    text, when = all_[n - 1]
    data = text.encode("utf-8", "replace")
    try:
        f = open(a.file, "xb")
        try:
            with f:
                f.write(data)
        except OSError:      # half a report is worse than none
            os.remove(a.file)
            raise
    except FileExistsError:
        return stop("%s exists already; give a new file" % a.file)
    except FileNotFoundError:
        return stop("the folder of %s does not exist" % a.file)
    except (OSError, ValueError) as e:
        return stop("%s could not be written (%s)" % (a.file, type(e).__name__))
    print("SAVED %s: report %d of %d from agent %s, sent %s, %d characters" % (a.file, n, len(all_), agent, when or "at an unknown time", len(text))
          + ("" if handed else "; not a hand-back but its last text, so check that it is the report"))
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="backslashreplace")      # a path the console cannot show
    sys.exit(main())
