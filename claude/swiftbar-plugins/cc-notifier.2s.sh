#!/bin/bash
# <xbar.title>Terminal CC Notifier</xbar.title>
# <xbar.version>v1.1</xbar.version>
# <xbar.desc>Per-session status board for Claude Code sessions running in a terminal. Click a row to focus that window.</xbar.desc>
# <swiftbar.runInBash>true</swiftbar.runInBash>
#
# Each Claude Code session titles its terminal window with a status glyph + the
# task (✳ = idle/ready, any other symbol glyph = a spinner frame = working;
# Claude Code has changed spinner sets between releases). This SwiftBar plugin
# enumerates the terminal app's windows (via macOS Accessibility), parses the
# glyph, and renders a menu-bar board:
#   🔴 awaiting   - flagged by hooks/awaiting-state.sh (pending AskUserQuestion/
#                   ExitPlanMode — invisible to the transcript, so a hook is the
#                   only signal; keyed by sha1 of the window title)
#   🟡 busy       - idle window whose session is still running a shell (e.g. a
#                   `run_in_background` job) — stays yellow until the shell exits
#   🔵 just done  - flipped working->ready within the last NEW_SECS
#   🟢 ready / 🟡 working
# Clicking a row raises that terminal window. Needs Accessibility permission for
# SwiftBar AND your terminal app.
#
# Configure ~/.claude/cc-notifier.conf:  TERM_APP, TICKET_REGEX, NEW_SECS.
# TERM_APP is the macOS app/process name of your terminal (Ghostty, iTerm2,
# Terminal, Alacritty, kitty, WezTerm, ...). Assumes ONE session per WINDOW —
# terminals that use tabs (iTerm2/Terminal default) need separate windows.

CONF="$HOME/.claude/cc-notifier.conf"; [ -f "$CONF" ] && . "$CONF"
TERM_APP="${TERM_APP:-Ghostty}"
TICKET_REGEX="${TICKET_REGEX:-}"
NEW_SECS="${NEW_SECS:-60}"
FOCUS="$HOME/.claude/hooks/focus-window.sh"
PY=/usr/bin/python3

# title<TAB>docURL per window. docURL (OSC-7 cwd) is used for the ticket-from-
# branch fallback; absent on some terminals -> degrades gracefully.
TITLES="${CC_BOARD_TITLES-$(TERM_APP="$TERM_APP" osascript <<'OSA' 2>/dev/null
set termApp to (system attribute "TERM_APP")
set out to ""
tell application "System Events"
    if exists (process termApp) then
        tell process termApp
            repeat with w in windows
                set d to ""
                try
                    set d to value of attribute "AXDocument" of w
                end try
                set out to out & (name of w) & tab & d & linefeed
            end repeat
        end tell
    end if
end tell
return out
OSA
)}"

TITLES="$TITLES" FOCUS="$FOCUS" TICKET_REGEX="$TICKET_REGEX" NEW_SECS="$NEW_SECS" "$PY" -c '
import os, re, json, time, glob, hashlib, subprocess, unicodedata, urllib.parse

focus = os.environ["FOCUS"]
GIT = "/usr/bin/git"
STATE = os.environ.get("CC_BOARD_STATE", os.path.expanduser("~/.claude/agent-status/.board-state.json"))
AWAIT_DIR = os.environ.get("CC_BOARD_AWAIT", os.path.expanduser("~/.claude/agent-status/awaiting"))
PROJECTS = os.path.expanduser("~/.claude/projects")
SESSIONS = os.path.expanduser("~/.claude/sessions")
NEW_SECS = int(os.environ.get("NEW_SECS") or 60)
TICKET_RE = os.environ.get("TICKET_REGEX") or ""

def is_awaiting(task):
    slug = hashlib.sha1(task.encode("utf-8")).hexdigest()[:16]
    return os.path.exists(os.path.join(AWAIT_DIR, slug + ".flag"))

def busy_titles():
    """Window titles (== transcript aiTitle) of sessions still running a shell —
    the Claude Code bash tool, including run_in_background jobs — so an idle
    window stays yellow until the shell exits. A running shell is a
    `shell-snapshots/snapshot-*` process whose ppid is a Claude session PID;
    ~/.claude/sessions/<pid>.json maps that to sessionId + cwd, and the
    transcript ai-title record equals the window title (precise per-session,
    so only the session running the shell turns yellow). Set
    CC_BOARD_BUSY (newline-separated titles) to override for testing. Fails safe
    to empty if Claude Code internals differ."""
    env = os.environ.get("CC_BOARD_BUSY")
    if env is not None:
        return set(t for t in env.split("\n") if t.strip())
    titles = set()
    try:
        ps = subprocess.run(["ps", "-eo", "ppid=,command="], capture_output=True, text=True, timeout=3).stdout
    except Exception:
        return titles
    ppids = set()
    for ln in ps.splitlines():
        if "shell-snapshots/snapshot-" in ln:
            p = ln.split(None, 1)
            if p:
                ppids.add(p[0].strip())
    if not ppids:
        return titles
    for f in glob.glob(os.path.join(SESSIONS, "*.json")):
        try:
            s = json.load(open(f))
        except Exception:
            continue
        if str(s.get("pid")) not in ppids:
            continue
        sid, cwd = s.get("sessionId"), s.get("cwd", "")
        if not sid:
            continue
        tf = os.path.join(PROJECTS, re.sub(r"[^A-Za-z0-9]", "-", cwd), sid + ".jsonl")
        if not os.path.exists(tf):
            continue
        ai = None
        try:
            for l in open(tf):
                if "\"type\":\"ai-title\"" in l:
                    try:
                        ai = json.loads(l).get("aiTitle")
                    except Exception:
                        pass
        except Exception:
            pass
        if ai:
            titles.add(ai)
    return titles

def ticket(s):
    if not TICKET_RE:
        return None
    m = re.search(TICKET_RE, s, re.I)
    return m.group(0).upper() if m else None

def trunc(s, n):
    return s if len(s) <= n else s[:n - 1] + "…"

try:
    state = json.load(open(STATE))
except Exception:
    state = {}
now = time.time()
BUSY = busy_titles()

windows = []
for line in os.environ.get("TITLES", "").split("\n"):
    if not line.strip():
        continue
    parts = line.split("\t")
    title = parts[0]
    doc = parts[1] if len(parts) > 1 else ""
    g = title[0]
    if unicodedata.category(g) != "So":
        continue                       # not a Claude session window
    live = "ready" if g == "✳" else "working"
    task = title[1:].strip() or "Claude Code"
    cwd = urllib.parse.unquote(doc[7:]).rstrip("/") if doc.startswith("file://") else ""
    windows.append((task, live, cwd))

newstate = {}
rows = []
c_await = c_new = c_ready = c_working = 0
for task, live, cwd in windows:
    prev = state.get(task)
    ready_since = None
    if live == "ready":
        if prev and prev.get("state") == "working":
            ready_since = now
        elif prev and prev.get("state") == "ready":
            ready_since = prev.get("ready_since")
    newstate[task] = {"state": live, "ready_since": ready_since}

    # precedence: working > awaiting > busy-shell > just-finished > ready
    if live == "working":
        emoji = "\U0001F7E1"; c_working += 1; color = ""
    elif is_awaiting(task):
        emoji = "\U0001F534"; c_await += 1; color = " color=#e5484d"
    elif task in BUSY:
        emoji = "\U0001F7E1"; c_working += 1; color = ""              # 🟡 background shell still running
    elif ready_since is not None and (now - ready_since) < NEW_SECS:
        emoji = "\U0001F535"; c_new += 1; color = " color=#3b9dff"
    else:
        emoji = "\U0001F7E2"; c_ready += 1; color = ""

    tk = ticket(task)
    if not tk and cwd:
        try:
            br = subprocess.run([GIT, "-C", cwd, "rev-parse", "--abbrev-ref", "HEAD"],
                                capture_output=True, text=True, timeout=2).stdout.strip()
            tk = ticket(br)
        except Exception:
            pass
    label = ("[%s] %s" % (tk, trunc(task, 28))) if tk else trunc(task, 40)
    label = label.replace("|", "¦")

    key = task
    for bad in ("|", "\""):
        i = key.find(bad)
        if i != -1:
            key = key[:i]
    key = key.strip()[:40]

    rows.append("%s %s | bash=\"%s\" param1=\"%s\" terminal=false%s" % (emoji, label, focus, key, color))

try:
    json.dump(newstate, open(STATE, "w"))
except Exception:
    pass

bar = ""
if c_await:   bar += "\U0001F534%d " % c_await
if c_new:     bar += "\U0001F535%d " % c_new
if c_working: bar += "\U0001F7E1%d " % c_working
if c_ready:   bar += "\U0001F7E2%d " % c_ready
print((bar or "⚪") + "| font=Menlo size=13")
print("---")
if not rows:
    print("No Claude sessions")
for r in rows:
    print(r)
print("---")
print("Refresh | refresh=true")
'
