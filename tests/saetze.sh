#!/bin/bash
# Real app and language model against a simulated set: eight sentences at a time, each on a fresh set.
# Usage: saetze.sh NEW_FOLDER [FILE]   Lines: sentence => text && !text  ("!text" must not appear in the answer)
set -u
export GROOVEPILOT_LANG=${GROOVEPILOT_LANG:-de}  # en: for sentences.txt
export PLUGSHELF_URL=${PLUGSHELF_URL:-http://127.0.0.1:9}  # never the running PlugShelf
F=$(cd "$(dirname "${2:-$0}")" && pwd)/$(basename "${2:-saetze.txt}")
W=$1; mkdir "$W" || exit 1; W=$(cd "$W" && pwd); cd "$(dirname "$0")/.."
i=100; while IFS= read -r l; do printf '%s' "$l" >"$W/$i.q"; i=$((i+1)); done <"$F"
one(){ b=${1%.q}; l=$(cat "$1"); q=${l%% => *}
 python3 tests/testset.py "$b.json" 2>"$b.err" & P=$!; for _ in $(seq 60); do [ -f "$b.json" ] && break; sleep .1; done
 r=$(GROOVEPILOT_INFO="$b.json" GroovePilot.app/Contents/MacOS/GroovePilot --ask "$q" 2>&1); kill $P; wait $P 2>/dev/null
 printf '%s\n' "$r" >"$b.out"; }
export -f one; ls "$W"/*.q | tr '\n' '\0' | xargs -0 -P 8 -I{} bash -c 'one "{}"'
python3 - "$W" <<'P'
import glob, sys
good = files = 0
for q in sorted(glob.glob(sys.argv[1] + "/*.q")):
    want = open(q).read().split(" => ")[1].split(" && "); text = open(q[:-2] + ".out").read()
    answer = text.split("\n", 1)[1]
    ok = all((w[1:] not in answer) if w[0] == "!" else (w.lower() in answer.lower()) for w in want)
    files += 1; good += ok
    if not ok or "-v" in sys.argv: print("FALSCH, erwartet:", want, "\n", text)
    err = open(q[:-2] + ".err").read()
    if err: print(err[-400:])
print("ok: %d von %d" % (good, files))
P
