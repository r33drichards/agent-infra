#!/usr/bin/env python3
"""Persistent driver for the fork Codex app-server on the Boat sandbox.

Before spawning, points the weechat MCP subscription at the stable
bridge inbox (see setup_inbox). Then spawns
codex-app-server over stdio, initializes with experimentalApi, resumes
the dedicated app-server thread (falling back to a fresh thread), and
holds the connection open, logging every notification to
~/astra/appserver-driver.log. Exits if the server dies so systemd can
restart the unit.

Bridge token: restarts do NOT refresh it anymore. config.toml points
the weechat server at an http_headers_helper
(~/astra/mint_bridge_headers.py) that mints a fresh Keycloak token
each time Codex builds the bridge HTTP client, and Codex re-runs the
helper and retries whenever a bridge POST is rejected with 401/403 --
so the credential renews in-process. The token run.sh exports is only
a startup gate plus the token setup_inbox uses for its own direct
bridge calls at startup. One gap remains: the long-lived event-stream
GET cannot refresh reactively, so if it must re-attach while the
cached token is expired, the subscription supervisor retries in a
loop; the subscription_watchdog below then forces one bridge POST
through the app-server, which refreshes the cached headers, and the
next re-attach succeeds.

Turn-cut resume: the driver tracks the thread's active turn from the
server's notifications. When a turn does substantive work (see
_is_substantive) it persists a pending-task marker
(~/astra/appserver-pending-task.json); the matching turn/completed
clears it. A process kill (crash, sandbox restart, manual service restart)
mid-turn sends no turn/completed, so the
marker survives. On startup, after the subscription is attached, a
surviving marker means the previous generation died mid-task: the
driver waits a short grace period in case a replayed or fresh message
starts a turn on its own, then submits one resume turn on the same
thread through turn/start. A marker whose pending turn is itself a
resume is never resumed a second time.

Wedged-turn restart: a turn whose stream to the model backend is
cut retries reconnecting on its own, and that retry loop has no
overall deadline (2026-12-31, issue #2: one turn cycled reconnects
for over 35 minutes while short requests from the same sandbox
succeeded). Because the app-server runs one turn at a time, a
wedged turn blocks every queued message behind it, and from the
channel it looks exactly like a long honest turn. The
turn_watchdog below watches the active turn's own progress: item
notifications are progress; error notifications carrying a
response-stream disconnect are not. A turn with at least
TURN_MIN_STREAM_ERRORS disconnects and no progress for
TURN_STALL_SECONDS is wedged, not busy, so the watchdog
terminates the app-server; the driver exits, systemd restarts the
unit, and the marker machinery above performs the recovery (or
leaves the agent idle and responsive when the wedged turn was
itself the one allowed resume). This is deliberately not one of
the retired external watchdogs: it polls nothing, mints no tokens
and touches no subscriptions -- it only ends a process whose turn
has provably stopped making progress, which is the manual restart
that recovered the 2026-12-31 outage, automated.
"""
import json
import os
import re
import subprocess
import sys
import threading
import time
import tomllib
import urllib.request

HOME = os.path.expanduser("~")
BIN = os.path.join(HOME, "astra", "codex-app-server")
MAIN_SESSION_FILE = os.path.join(HOME, "astra", "main-session-id")
THREAD_ID_FILE = os.path.join(HOME, "astra", "appserver-thread-id")
INBOX_STATE_FILE = os.path.join(HOME, "astra", "appserver-inbox.txt")
CONFIG_PATH = os.path.join(HOME, ".codex", "config.toml")
LOG_PATH = os.path.join(HOME, "astra", "appserver-driver.log")
WATCH_ID = "codex-messages"
STABLE_INBOX = "codex-app"
CHANNEL_ID = "irc.docker.#codex"
PENDING_TASK_FILE = os.path.join(HOME, "astra", "appserver-pending-task.json")
RESUME_GRACE_SECONDS = 30
TURN_STALL_SECONDS = 300
TURN_MIN_STREAM_ERRORS = 3
TURN_WATCHDOG_INTERVAL_SECONDS = 20

log_lock = threading.Lock()


def log(msg):
    line = f"{time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())} {msg}"
    with log_lock:
        with open(LOG_PATH, "a") as f:
            f.write(line + "\n")


def _is_substantive(item):
    """True when an item means the turn is doing real work.

    Signal choice, from the notification shapes this fork actually
    emits (driver log, 2026-12-28): task turns run shell commands
    (Minecraft control is xdotool/umas via bash, so commandExecution)
    and call non-weechat MCP servers. Standby turns only post to IRC
    through the weechat server and call the clock sleep tool, which
    surfaces as item type "sleep"; reasoning and agentMessage items
    are talk, not work. So a turn counts as a task only when it starts
    a commandExecution or fileChange item, or an mcpToolCall against a
    server other than weechat. An IRC-only turn that is cut mid-sleep
    therefore leaves no marker and triggers no resume.
    """
    t = item.get("type")
    if t in ("commandExecution", "fileChange"):
        return True
    if t == "mcpToolCall" and item.get("server") != "weechat":
        return True
    return False


def _item_summary(item):
    t = item.get("type")
    if t == "commandExecution":
        return "commandExecution: " + str(item.get("command", ""))[:120]
    if t == "mcpToolCall":
        return f"mcpToolCall: {item.get('server')}/{item.get('tool')}"
    return str(t)


def _remove_pending_marker():
    try:
        os.unlink(PENDING_TASK_FILE)
    except FileNotFoundError:
        pass
    except Exception as e:
        log(f"resume: removing pending-task marker failed: {e}")


def _remove_marker_if_turn(turn_id):
    """Remove the marker only if it still belongs to turn_id.

    Guards the startup paths against deleting a fresh marker that a
    turn started moments ago by this same generation.
    """
    try:
        with open(PENDING_TASK_FILE) as f:
            marker = json.load(f)
    except FileNotFoundError:
        return
    except Exception:
        _remove_pending_marker()
        return
    if marker.get("turn_id") == turn_id:
        _remove_pending_marker()


def bridge_tool(token, url, name, args, session):
    """Call one tool on the weechat bridge over plain JSON-RPC/HTTPS."""
    payload = {"jsonrpc": "2.0", "id": session["next_id"],
               "method": "tools/call", "params": {"name": name, "arguments": args}}
    session["next_id"] += 1
    headers = {"content-type": "application/json",
               "accept": "application/json, text/event-stream",
               "authorization": f"Bearer {token}"}
    if session.get("sid"):
        headers["mcp-session-id"] = session["sid"]
    req = urllib.request.Request(url, data=json.dumps(payload).encode(), headers=headers)
    with urllib.request.urlopen(req, timeout=60) as r:
        if r.headers.get("mcp-session-id"):
            session["sid"] = r.headers["mcp-session-id"]
        body = r.read().decode()
    if "data:" in body:
        body = "\n".join(l[5:].strip() for l in body.splitlines() if l.startswith("data:"))
    parsed = json.loads(body)
    if "error" in parsed:
        raise RuntimeError(f"bridge {name} error: {json.dumps(parsed['error'])[:300]}")
    result = parsed.get("result", {})
    if result.get("isError"):
        raise RuntimeError(f"bridge {name} tool error: {json.dumps(result)[:300]}")
    return result


def setup_inbox(token):
    """Point the weechat subscription at the stable bridge inbox.

    Since the 2026-12-28 production cutover the bridge supports
    replace-on-reconnect (an attach presenting the same consumer with
    a bumped epoch supersedes a stopped process's zombie listener)
    and the fork persists its consumer/epoch/resume-cursor state per
    subscription, so one stable inbox is now correct: the cursor
    stays meaningful across restarts and outage messages replay
    instead of being lost. The previous watch is removed when the
    configured inbox changes so saved watches do not accumulate.
    """
    with open(CONFIG_PATH, "rb") as f:
        cfg = tomllib.load(f)
    url = cfg["mcp_servers"]["weechat"]["url"]
    session = {"next_id": 1, "sid": None}
    # initialize handshake (id 0), then notifications/initialized
    payload = {"jsonrpc": "2.0", "id": 0, "method": "initialize",
               "params": {"protocolVersion": "2025-06-18", "capabilities": {},
                          "clientInfo": {"name": "codex_cli_rs", "version": "0.1.0"}}}
    headers = {"content-type": "application/json",
               "accept": "application/json, text/event-stream",
               "authorization": f"Bearer {token}"}
    req = urllib.request.Request(url, data=json.dumps(payload).encode(), headers=headers)
    with urllib.request.urlopen(req, timeout=60) as r:
        if r.headers.get("mcp-session-id"):
            session["sid"] = r.headers["mcp-session-id"]
        r.read()
    session["next_id"] = 1
    new_inbox = STABLE_INBOX
    bridge_tool(token, url, "weechat_subscription_set",
                {"inbox": new_inbox, "id": WATCH_ID,
                 "channel_id": CHANNEL_ID, "trigger": "message"}, session)
    prev = None
    if os.path.exists(INBOX_STATE_FILE):
        with open(INBOX_STATE_FILE) as f:
            prev = f.read().strip() or None
    if prev and prev != new_inbox:
        try:
            bridge_tool(token, url, "weechat_subscription_remove",
                        {"inbox": prev, "id": WATCH_ID}, session)
        except Exception as e:
            log(f"setup_inbox: removing previous watch {prev} failed: {e}")
    with open(CONFIG_PATH) as f:
        text = f.read()
    marker = "[[mcp_servers.weechat.subscriptions]]"
    idx = text.index(marker)
    head, tail = text[:idx], text[idx:]
    tail, n = re.subn(r'(arguments\s*=\s*\{\s*inbox\s*=\s*")[^"]*(")',
                      r"\g<1>" + new_inbox + r"\g<2>", tail, count=1)
    if n != 1:
        raise RuntimeError("subscription arguments line not found in config")
    with open(CONFIG_PATH, "w") as f:
        f.write(head + tail)
    with open(INBOX_STATE_FILE, "w") as f:
        f.write(new_inbox + "\n")
    log(f"setup_inbox: subscription now uses stable inbox {new_inbox}")
    return new_inbox


class Server:
    def __init__(self):
        self.proc = subprocess.Popen(
            [BIN],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            bufsize=1,
        )
        self.next_id = 0
        self.pending = {}
        self.lock = threading.Lock()
        self.write_lock = threading.Lock()
        self.sub_retry_times = []
        self.sub_retry_lock = threading.Lock()
        self.alive = True
        # Turn tracking for the turn-cut resume (see module docstring).
        self.track_lock = threading.Lock()
        self.active_turn = None
        self.turn_started_count = 0
        self.resume_turn_id = None
        self.pending_resume_marker = None
        threading.Thread(target=self._read_stderr, daemon=True).start()
        threading.Thread(target=self._read_stdout, daemon=True).start()

    def _read_stderr(self):
        for line in self.proc.stderr:
            log(f"[server stderr] {line.rstrip()[:400]}")
            if "retrying automatic MCP subscription" in line:
                with self.sub_retry_lock:
                    self.sub_retry_times.append(time.time())

    def _read_stdout(self):
        for line in self.proc.stdout:
            line = line.strip()
            if not line:
                continue
            try:
                msg = json.loads(line)
            except json.JSONDecodeError:
                log(f"[server nonjson] {line[:300]}")
                continue
            if "id" in msg and ("result" in msg or "error" in msg):
                with self.lock:
                    entry = self.pending.pop(msg["id"], None)
                if entry is not None:
                    entry["msg"] = msg
                    entry["event"].set()
                else:
                    log(f"[server resp unsolicited] {line[:300]}")
            else:
                method = msg.get("method", "?")
                log(f"[notif] {method} {line[:600]}")
                self._track(msg)
        self.alive = False
        log("server stdout closed")

    def _track(self, msg):
        """Maintain active-turn state and the pending-task marker."""
        method = msg.get("method")
        params = msg.get("params") or {}
        try:
            if method == "turn/started":
                turn = params.get("turn") or {}
                with self.track_lock:
                    self.turn_started_count += 1
                    active = {
                        "thread_id": params.get("threadId"),
                        "turn_id": turn.get("id"),
                        "started_at": time.time(),
                        "last_progress_at": time.time(),
                        "stream_errors": 0,
                        "substantive": False,
                        "from_event": False,
                        "is_resume": False,
                        "resumed_from": None,
                        "summary": "",
                        "last_write": 0.0,
                    }
                    if self.pending_resume_marker is not None:
                        # turn/start returned no turn id; adopt the
                        # first turn that starts as the resume turn.
                        active["is_resume"] = True
                        active["resumed_from"] = \
                            self.pending_resume_marker.get("turn_id")
                        active["substantive"] = True
                        active["summary"] = "driver resume turn"
                        self.resume_turn_id = active["turn_id"]
                        self.pending_resume_marker = None
                    elif self.resume_turn_id is not None and \
                            active["turn_id"] == self.resume_turn_id:
                        active["is_resume"] = True
                        active["substantive"] = True
                        prev = self.active_turn
                        if prev is not None and \
                                prev["turn_id"] == active["turn_id"]:
                            # adopt_resume_turn already recorded the
                            # details; keep them.
                            active["resumed_from"] = prev.get("resumed_from")
                            active["summary"] = prev.get("summary", "")
                    self.active_turn = active
                    if active["is_resume"]:
                        self._write_marker()
            elif method == "item/started":
                item = params.get("item") or {}
                with self.track_lock:
                    active = self.active_turn
                    if active is None or \
                            params.get("turnId") != active["turn_id"]:
                        return
                    active["last_progress_at"] = time.time()
                    if item.get("type") == "functionCallOutput" and \
                            item.get("name") == "event":
                        # The fork delivers each bridge event into its
                        # turn as this item: the turn came from a
                        # #codex message.
                        active["from_event"] = True
                    if _is_substantive(item):
                        now = time.time()
                        if not active["substantive"]:
                            active["substantive"] = True
                            active["summary"] = _item_summary(item)
                            self._write_marker()
                            log(f"resume: pending-task marker set for "
                                f"turn {active['turn_id']} "
                                f"({active['summary']})")
                        elif now - active["last_write"] > 15:
                            active["summary"] = _item_summary(item)
                            self._write_marker()
            elif method == "item/completed":
                with self.track_lock:
                    active = self.active_turn
                    if active is not None and \
                            params.get("turnId") == active["turn_id"]:
                        active["last_progress_at"] = time.time()
            elif method == "error":
                # A response-stream disconnect is the wedge signal
                # the turn watchdog counts (see module docstring).
                # It is not progress: the turn's link to the model
                # backend was cut and the app-server is retrying.
                err = params.get("error") or {}
                info = err.get("codexErrorInfo") or {}
                details = str(err.get("additionalDetails") or "")
                if "responseStreamDisconnected" in info or \
                        "stream disconnected" in details:
                    with self.track_lock:
                        active = self.active_turn
                        if active is not None and \
                                params.get("turnId") in \
                                (None, active["turn_id"]):
                            active["stream_errors"] = \
                                active.get("stream_errors", 0) + 1
            elif method == "turn/completed":
                turn = params.get("turn") or {}
                tid = turn.get("id")
                with self.track_lock:
                    if self.active_turn is not None and \
                            self.active_turn["turn_id"] == tid:
                        self.active_turn = None
                    if os.path.exists(PENDING_TASK_FILE):
                        try:
                            with open(PENDING_TASK_FILE) as f:
                                marker = json.load(f)
                        except Exception:
                            marker = None
                        if marker is not None and \
                                marker.get("turn_id") == tid:
                            _remove_pending_marker()
                            log(f"resume: pending-task marker cleared "
                                f"(turn {tid} completed)")
        except Exception as e:
            log(f"resume: turn tracking error: {e}")

    def _write_marker(self):
        """Persist the pending-task marker for the active turn.

        Caller must hold track_lock.
        """
        t = self.active_turn
        if t is None:
            return
        data = {
            "thread_id": t["thread_id"],
            "turn_id": t["turn_id"],
            "started_at": t["started_at"],
            "updated_at": time.time(),
            "summary": t.get("summary", ""),
            "from_event": t["from_event"],
            "is_resume": t["is_resume"],
            "resumed_from": t.get("resumed_from"),
        }
        t["last_write"] = time.time()
        try:
            tmp = PENDING_TASK_FILE + ".tmp"
            with open(tmp, "w") as f:
                json.dump(data, f)
            os.replace(tmp, PENDING_TASK_FILE)
        except Exception as e:
            log(f"resume: writing pending-task marker failed: {e}")

    def adopt_resume_turn(self, turn_id, marker):
        """Record a driver-submitted resume turn as the pending task."""
        with self.track_lock:
            if turn_id is not None:
                self.resume_turn_id = turn_id
                self.active_turn = {
                    "thread_id": marker.get("thread_id"),
                    "turn_id": turn_id,
                    "started_at": time.time(),
                    "last_progress_at": time.time(),
                    "stream_errors": 0,
                    "substantive": True,
                    "from_event": False,
                    "is_resume": True,
                    "resumed_from": marker.get("turn_id"),
                    "summary": "driver resume of interrupted turn "
                               f"{marker.get('turn_id')}: "
                               f"{marker.get('summary', '')}",
                    "last_write": 0.0,
                }
                self._write_marker()
            else:
                # turn/start returned no id; _track adopts the first
                # turn that starts as the resume turn.
                self.pending_resume_marker = marker

    def request(self, method, params, timeout=120):
        with self.lock:
            self.next_id += 1
            rid = self.next_id
            entry = {"event": threading.Event(), "msg": None}
            self.pending[rid] = entry
        payload = {"jsonrpc": "2.0", "id": rid, "method": method, "params": params}
        with self.write_lock:
            self.proc.stdin.write(json.dumps(payload) + "\n")
            self.proc.stdin.flush()
        if not entry["event"].wait(timeout):
            raise TimeoutError(f"{method} timed out after {timeout}s")
        msg = entry["msg"]
        if "error" in msg:
            raise RuntimeError(f"{method} error: {json.dumps(msg['error'])[:500]}")
        return msg.get("result")

    def notify(self, method, params=None):
        payload = {"jsonrpc": "2.0", "method": method}
        if params is not None:
            payload["params"] = params
        with self.write_lock:
            self.proc.stdin.write(json.dumps(payload) + "\n")
            self.proc.stdin.flush()


RESUME_PROMPT = (
    "Your previous turn on this thread was interrupted by a scheduled "
    "restart of the app-server before it could finish (last recorded "
    "activity: {summary}). Please resume that task from where it left "
    "off. Before acting, verify the current state of the world and of "
    "any work in progress, so you do not repeat steps that already "
    "completed. If the task turns out to be already complete, just "
    "report that in #codex and stand by."
)


def maybe_resume_interrupted_task(srv, thread_id):
    """Resume a task whose turn was cut by the previous generation.

    Runs once at startup, after the thread is resumed and the
    subscription attached. See the module docstring for the marker
    lifecycle and the guards.
    """
    if not os.path.exists(PENDING_TASK_FILE):
        return
    try:
        with open(PENDING_TASK_FILE) as f:
            marker = json.load(f)
    except Exception as e:
        log(f"resume: unreadable pending-task marker ({e}); removing it")
        _remove_pending_marker()
        return
    if marker.get("thread_id") != thread_id:
        log("resume: pending-task marker is for a different thread; "
            "removing it, not resuming")
        _remove_marker_if_turn(marker.get("turn_id"))
        return
    if marker.get("is_resume"):
        log("resume: the interrupted turn was itself the one allowed "
            "resume of an earlier cut; not resuming a second time")
        _remove_marker_if_turn(marker.get("turn_id"))
        return
    log(f"resume: turn {marker.get('turn_id')} was cut mid-task "
        f"({marker.get('summary', '')}); waiting "
        f"{RESUME_GRACE_SECONDS}s for a turn to start on its own "
        f"before resuming")
    deadline = time.time() + RESUME_GRACE_SECONDS
    while time.time() < deadline:
        if not srv.alive:
            return
        with srv.track_lock:
            started = srv.turn_started_count
        if started > 0:
            log("resume: a turn started on its own (replayed event or "
                "fresh message); standing down, marker cleared")
            _remove_marker_if_turn(marker.get("turn_id"))
            return
        time.sleep(1)
    prompt = RESUME_PROMPT.format(
        summary=marker.get("summary") or "unknown")
    try:
        res = srv.request(
            "turn/start",
            {"threadId": thread_id,
             "input": [{"type": "text", "text": prompt}]},
            timeout=120,
        )
    except Exception as e:
        # E.g. a turn raced in after the grace window: something else
        # is driving the thread, so stand down rather than queue a
        # duplicate resume behind it.
        log(f"resume: turn/start failed ({e}); standing down, "
            f"marker left in place")
        return
    turn = (res or {}).get("turn") or {}
    new_id = turn.get("id")
    log(f"resume: submitted resume turn {new_id} for interrupted "
        f"turn {marker.get('turn_id')}")
    srv.adopt_resume_turn(new_id, marker)


def subscription_watchdog(srv, thread_id):
    """Force a token refresh if the event stream cannot re-attach.

    Fires only on sustained subscription-retry distress (at least 4
    retries spanning at least 90 seconds inside a 5-minute window),
    at most once per 10 minutes. The tool call is routed through the
    app-server, so it is a bridge POST from the app-server's own HTTP
    client: if the cached bridge token is stale it meets a 401, the
    headers helper re-mints, and the retried POST succeeds -- after
    which the supervisor's next stream re-attach uses the fresh
    cached headers. If the token was not the problem, the call is a
    harmless read-only subscription listing.
    """
    last_fire = 0.0
    while srv.alive:
        time.sleep(20)
        now = time.time()
        with srv.sub_retry_lock:
            times = [t for t in srv.sub_retry_times if now - t < 300]
            srv.sub_retry_times = times
        if len(times) >= 4 and times[-1] - times[0] >= 90 \
                and now - last_fire >= 600:
            last_fire = now
            log("watchdog: sustained subscription re-attach retries; "
                "forcing a bridge POST through the app-server to "
                "refresh the cached bridge token")
            try:
                srv.request(
                    "mcpServer/tool/call",
                    {"threadId": thread_id, "server": "weechat",
                     "tool": "weechat_subscription_list",
                     "arguments": {"inbox": STABLE_INBOX}},
                    timeout=90,
                )
                log("watchdog: bridge POST completed; cached bridge "
                    "headers refreshed if the token was stale")
            except Exception as e:
                log(f"watchdog: bridge POST failed ({e}); will retry "
                    f"on continued distress after the cooldown")
            with srv.sub_retry_lock:
                srv.sub_retry_times = []


def _turn_is_wedged(active, now):
    """True when a turn has provably stopped making progress.

    Both halves are required: repeated response-stream disconnects
    (the turn's link to the model backend keeps being cut) and a
    full stall window with no item progress. A long honest turn
    fails the test either way -- a turn waiting on a long command
    sees no stream errors, and a turn on a healthy stream keeps
    producing items between any retries.
    """
    if active is None:
        return False
    if active.get("stream_errors", 0) < TURN_MIN_STREAM_ERRORS:
        return False
    last = active.get("last_progress_at") or active.get("started_at") or now
    return now - last >= TURN_STALL_SECONDS


def turn_watchdog(srv):
    """Restart the unit when the active turn is wedged.

    Terminating the app-server ends the driver (its stdout closes
    and the process exits), systemd restarts the unit
    (Restart=always), and the next generation's startup path --
    initialize, thread resume, pending-task marker -- performs the
    recovery, exactly as in the manual restart that recovered the
    2026-12-31 outage. Fires at most once: the process is on its
    way out.
    """
    while srv.alive:
        time.sleep(TURN_WATCHDOG_INTERVAL_SECONDS)
        with srv.track_lock:
            active = srv.active_turn
            snapshot = dict(active) if active is not None else None
        if not _turn_is_wedged(snapshot, time.time()):
            continue
        log(f"turn watchdog: turn {snapshot['turn_id']} has made no "
            f"progress for "
            f"{time.time() - snapshot['last_progress_at']:.0f}s with "
            f"{snapshot['stream_errors']} response-stream "
            f"disconnects; terminating the app-server so systemd "
            f"restarts the unit and the marker machinery recovers")
        try:
            srv.proc.terminate()
            try:
                srv.proc.wait(timeout=10)
            except Exception:
                srv.proc.kill()
        except Exception as e:
            log(f"turn watchdog: terminating the server failed: {e}")
        return


def main():
    log("driver starting")
    token = os.environ.get("WEECHAT_BRIDGE_TOKEN")
    if token:
        try:
            setup_inbox(token)
        except Exception as e:
            log(f"setup_inbox FAILED ({e}); continuing with configured inbox")
    else:
        log("setup_inbox skipped: WEECHAT_BRIDGE_TOKEN not in environment")
    srv = Server()
    result = srv.request(
        "initialize",
        {
            # The app-server adopts the first client's name as the backend
            # originator; it must match the stock CLI's ("codex_cli_rs") or
            # the ChatGPT backend serves a different model catalog and
            # rejects gpt-6.3-astra turns as modelNotFound.
            "clientInfo": {"name": "codex_cli_rs", "title": "Boat AppServer Driver", "version": "0.1.0"},
            "capabilities": {"experimentalApi": True},
        },
    )
    log(f"initialized: {json.dumps(result)[:300]}")
    srv.notify("initialized")

    # NOTE: the pre-existing main session (~/astra/main-session-id) was
    # created by `codex exec`, and automatic MCP subscriptions are skipped
    # for SessionSource::Exec threads (core/src/mcp_subscriptions.rs). The
    # app-server therefore owns a dedicated thread, recorded in
    # appserver-thread-id: resume it if present, else start it fresh.
    thread_id = None
    if os.path.exists(THREAD_ID_FILE):
        with open(THREAD_ID_FILE) as f:
            saved_id = f.read().strip() or None
        if saved_id:
            try:
                res = srv.request(
                    "thread/resume",
                    {
                        "threadId": saved_id,
                        "approvalPolicy": "never",
                        "sandbox": "danger-full-access",
                    },
                    timeout=180,
                )
                thread = (res or {}).get("thread") or {}
                thread_id = thread.get("id") or saved_id
                log(f"thread/resume OK (app-server thread): {thread_id}")
            except Exception as e:
                log(f"thread/resume FAILED for {saved_id}: {e}; falling back to thread/start")
    if thread_id is None:
        res = srv.request(
            "thread/start",
            {"approvalPolicy": "never", "sandbox": "danger-full-access"},
            timeout=180,
        )
        thread = (res or {}).get("thread") or {}
        thread_id = thread.get("id")
        log(f"thread/start created FRESH app-server thread: {thread_id}")
        with open(THREAD_ID_FILE, "w") as f:
            f.write(str(thread_id) + "\n")

    maybe_resume_interrupted_task(srv, thread_id)

    threading.Thread(target=subscription_watchdog,
                     args=(srv, thread_id), daemon=True).start()
    log("subscription watchdog running")

    threading.Thread(target=turn_watchdog, args=(srv,), daemon=True).start()
    log("turn watchdog running")

    log(f"driver holding connection; thread={thread_id}")
    while srv.alive and srv.proc.poll() is None:
        time.sleep(5)
    log("server exited; driver exiting for systemd restart")
    return 1


if __name__ == "__main__":
    sys.exit(main())
