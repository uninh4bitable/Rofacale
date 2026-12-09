#!/usr/bin/env bash
# On-demand Qt documentation lookup through the official Qt docs MCP server, without registering it
# as an MCP server (registered, it costs ~2k prompt tokens in every Claude session). Works for any agent.
#   scripts/ai/qt-docs.sh search "<query>" [version] [max_results]   e.g. search "Behavior retarget" 6.12
#   scripts/ai/qt-docs.sh read <file.html> [symbol] [version]         file names come from search results
# Sends only the query text to qt-docs-mcp.qt.io (no auth, no project data).
set -euo pipefail
URL=${QT_DOCS_MCP_URL:-https://qt-docs-mcp.qt.io/mcp}
H=(-H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream')
hdr=$(mktemp); trap 'rm -f "$hdr"' EXIT

rpc() {  # json-body -> result text (handles JSON or SSE replies)
  curl -fsS --max-time 30 "${H[@]}" ${SID:+-H "Mcp-Session-Id: $SID"} -X POST "$URL" --data "$1" |
    sed -n 's/^data: //p; t; /^{/p' | jq -r 'select(.id != null) | (.result.content // [] | map(.text) | join("\n")), (.error.message // empty)'
}

SID=
curl -fsS --max-time 30 -D "$hdr" "${H[@]}" -X POST "$URL" -o /dev/null \
  --data '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"qt-docs.sh","version":"1"}}}'
SID=$(sed -nE 's/^[Mm]cp-[Ss]ession-[Ii]d: *([^[:space:]]+).*/\1/p' "$hdr")
curl -fsS --max-time 30 "${H[@]}" ${SID:+-H "Mcp-Session-Id: $SID"} -X POST "$URL" -o /dev/null \
  --data '{"jsonrpc":"2.0","method":"notifications/initialized"}' || true

case "${1:-}" in
  search)
    args=$(jq -nc --arg q "${2:?query}" --arg v "${3:-}" --argjson n "${4:-5}" \
      '{query:$q, max_results:$n} + (if $v=="" then {} else {version:$v} end)')
    rpc "$(jq -nc --argjson a "$args" '{jsonrpc:"2.0",id:2,method:"tools/call",params:{name:"qt_documentation_search",arguments:$a}}')" ;;
  read)
    args=$(jq -nc --arg f "${2:?file}" --arg s "${3:-}" --arg v "${4:-}" \
      '{file:$f} + (if $s=="" then {} else {symbol:$s} end) + (if $v=="" then {} else {version:$v} end)')
    rpc "$(jq -nc --argjson a "$args" '{jsonrpc:"2.0",id:2,method:"tools/call",params:{name:"qt_documentation_read",arguments:$a}}')" ;;
  *) sed -n '2,7p' "$0"; exit 2 ;;
esac
