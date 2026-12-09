#!/usr/bin/env python3
"""Minimal MCP stdio client: start a server, list tools, run calls, report sizes/latency.

usage: scripts/ai/mcp-probe.py CALLS_JSON -- server-cmd args...
CALLS_JSON: [{"tool": "...", "args": {...}}, ...]  ("-" = only list tools)
"""
import json, subprocess, sys, time, os

def main():
    sep = sys.argv.index("--")
    calls = [] if sys.argv[1] == "-" else json.load(open(sys.argv[1]))
    cmd = sys.argv[sep + 1:]
    env = dict(os.environ, SERENA_USAGE_REPORTING="false")
    t0 = time.monotonic()
    p = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                         stderr=subprocess.DEVNULL, text=True, env=env)
    nid = 0

    def rpc(method, params=None, notify=False):
        nonlocal nid
        msg = {"jsonrpc": "2.0", "method": method}
        if params is not None:
            msg["params"] = params
        if not notify:
            nid += 1
            msg["id"] = nid
        p.stdin.write(json.dumps(msg) + "\n"); p.stdin.flush()
        if notify:
            return None
        while True:
            line = p.stdout.readline()
            if not line:
                raise SystemExit("server closed stdout")
            try:
                r = json.loads(line)
            except json.JSONDecodeError:
                continue
            if r.get("id") == nid:
                return r

    rpc("initialize", {"protocolVersion": "2025-06-18", "capabilities": {},
                       "clientInfo": {"name": "probe", "version": "0"}})
    rpc("notifications/initialized", notify=True)
    t_init = time.monotonic() - t0
    tl = rpc("tools/list")["result"]["tools"]
    schema = json.dumps(tl, separators=(",", ":"))
    print(f"init_s={t_init:.2f} tools={len(tl)} schema_bytes={len(schema)}")
    print("tool_names=" + ",".join(t["name"] for t in tl))
    with open(os.environ.get("PROBE_SCHEMA_OUT", "/dev/null"), "w") as f:
        f.write(schema)
    for c in calls:
        t = time.monotonic()
        r = rpc("tools/call", {"name": c["tool"], "arguments": c["args"]})
        dt = time.monotonic() - t
        res = r.get("result") or r.get("error")
        text = "".join(x.get("text", "") for x in (res.get("content") or [])) if isinstance(res, dict) else str(res)
        print(f"\n### {c['tool']} {json.dumps(c['args'])}  [{dt:.2f}s, {len(text)} chars, isError={res.get('isError') if isinstance(res, dict) else '?'}]")
        lim = c.get("show", 1500)
        print(text[:lim] + ("\n…(truncated)" if len(text) > lim else ""))
    p.stdin.close()
    try:
        p.wait(timeout=15)
    except subprocess.TimeoutExpired:
        p.kill()

if __name__ == "__main__":
    main()
