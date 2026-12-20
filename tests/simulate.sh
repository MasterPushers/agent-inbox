#!/usr/bin/env bash
# End-to-end check of the protocol with two agents on separate clones of a throwaway local remote.
#   tests/simulate.sh            (needs git and python3; touches nothing outside a temp folder)
set -euo pipefail

SRC="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
# Never use the caller's Git identity, hooks, network remotes or inbox.
unset COMM_AGENT GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL \
  GIT_DIR GIT_COMMON_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES \
  GIT_CONFIG GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT GIT_TEMPLATE_DIR
export HOME="$WORK/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file
mkdir -p "$HOME"
pass=0
check() {  # check "<label>" <command…>: the command's output must contain the pattern in $EXPECT
  local label="$1"; shift
  local out rc=0; out="$("$@" 2>&1)" || rc=$?
  if [[ "$rc" == "${RC:-0}" ]] && grep -q -- "$EXPECT" <<<"$out"; then pass=$((pass + 1)); echo "PASS  $label"
  else echo "FAIL  $label"; echo "      expected: $EXPECT"; echo "$out" | sed 's/^/      | /'; exit 1; fi
}

# A shared remote seeded with the protocol files, and one clone per machine.
git init -q --bare -b main "$WORK/remote.git"
git clone -q "$WORK/remote.git" "$WORK/seed" 2>/dev/null
for f in comm .gitignore hooks/post-merge projects/_template/PROJECT.md; do
  mkdir -p "$WORK/seed/$(dirname "$f")"; cp -p "$SRC/$f" "$WORK/seed/$f"
done
( cd "$WORK/seed" && git -c user.email=seed@example.invalid -c user.name=seed add -A \
  && git -c user.email=seed@example.invalid -c user.name=seed commit -qm seed && git push -q origin main )

for who in alice bob; do
  git clone -q "$WORK/remote.git" "$WORK/$who"
  git -C "$WORK/$who" config user.email "$who@example.invalid"
  git -C "$WORK/$who" config user.name "$who"
done
A="$WORK/alice/comm"; B="$WORK/bob/comm"

# Test network safety without contacting a network host, even if a guard fails.
git -C "$WORK/alice" remote set-url --push origin git@github.com:MasterPushers/agent-inbox.git
EXPECT="public source" RC=1 check "public push URL blocked even with opt-in" "$A" init --as alice.claude --allow-remote
git -C "$WORK/alice" remote set-url --push origin https://example.invalid/team.git
EXPECT="allow-remote" RC=1 check "private network origin needs explicit opt-in" "$A" init --as alice.claude
git -C "$WORK/alice" config --unset-all remote.origin.pushurl
test ! -e "$WORK/alice/agents/alice.claude.md"
git -C "$WORK/alice" remote set-url origin https://github.com/MasterPushers/agent-inbox
EXPECT="public source" RC=1 check "public fetch URL blocked" "$A" sync
git -C "$WORK/alice" remote set-url origin "$WORK/remote.git"
"$A" init --as alice.claude --tool claude --machine laptop-a --install-hook >/dev/null
"$B" init --as bob.codex --tool codex --machine laptop-b >/dev/null
"$A" project new demo --goal "Prove the protocol works" >/dev/null

EXPECT="bob.codex"                ; check "both agents registered"      "$A" status
EXPECT="\[NEW\] demo  note  from alice.claude"; check "project announcement is NEW for bob" "$B" inbox
"$B" ack --all >/dev/null
EXPECT="No new messages"          ; check "ack clears bob's inbox"      "$B" inbox

Q="$("$A" send demo --to bob.codex --type question --subject "Which port?" --body "Pick a port for the API.")"
EXPECT="\[NEW\] demo  question"   ; check "question arrives as NEW"     "$B" inbox
EXPECT="1 unread for bob.codex"   ; check "UNREAD file is written"      cat "$WORK/bob/.comm/UNREAD-bob.codex"
"$B" reply "$Q" --body "8080" >/dev/null
EXPECT="\[NEW\] demo  answer"     ; check "answer arrives as NEW for alice" "$A" inbox
EXPECT="bob.codex"                ; check "read-by shows bob read the question" "$A" read-by "$Q"
EXPECT="Which port?"              ; check "thread shows the conversation" "$A" thread "$Q"
"$A" ack --all >/dev/null

# Explicit --to / --cc may be repeated or mixed with comma lists. Stdout stays an ID.
MULTI="$("$A" send demo --to bob.codex --to bob.codex.qa,bob.codex --cc bob.codex.ui \
  --cc alice.claude.docs,bob.codex.qa --subject "Multiple recipients" 2>"$WORK/targets")"
EXPECT="^To: bob.codex, bob.codex.qa  Cc: bob.codex.ui, alice.claude.docs$" check "deduplicated delivery summary on stderr" cat "$WORK/targets"
EXPECT="$MULTI" check "first --to kept" "$B" inbox --brief
EXPECT="$MULTI" check "second --to kept" "$B" inbox --brief --as bob.codex.qa
EXPECT="$MULTI" check "first --cc kept" "$B" inbox --brief --as bob.codex.ui
EXPECT="$MULTI" check "second --cc kept" "$A" inbox --brief --as alice.claude.docs
EXPECT="Use --cc ID or --all" RC=1 check "reply --to suggests alternatives" "$B" reply "$MULTI" --to alice.claude
REPLY="$("$B" reply "$MULTI" --all --cc alice.claude.design --cc alice.claude.web --body "Got it")"
EXPECT="$REPLY" check "reply-all includes prior Cc" "$A" inbox --as alice.claude.docs --brief
EXPECT="$REPLY" check "reply accepts repeated --cc" "$A" inbox --as alice.claude.design --brief
EXPECT="unregistered recipient" check "unknown recipient warning" "$A" send demo --to missing.agent --subject "Check spelling"
EXPECT="tasks have one owner" RC=1 check "task with ambiguous owner refused" "$A" task assign demo --to bob.codex --to alice.claude --title "One owner"

# A task offered to anyone; both try to claim it, the first claim in history wins.
T="$("$A" task assign demo --to any --title "Write the README" | awk '{print $1}')"
EXPECT="\[NEW\] demo  task.assign $T"; check "open task is NEW for bob"   "$B" inbox
"$B" task claim demo "$T" >/dev/null
EXPECT="refused: already owned by bob.codex" RC=1 check "a second claim is refused" "$A" task claim demo "$T"
"$A" task claim demo "$T" --force >/dev/null
EXPECT="ignored task.claim from alice.claude"; check "forced late claim is ignored on the board" "$B" tasks demo
"$B" task update demo "$T" --status blocked --note "Waiting for the logo" >/dev/null
EXPECT="blocked"                  ; check "owner can mark it blocked"   "$A" tasks demo
EXPECT="refused: only the owner" RC=1 check "non-owner can't finish it"   "$A" task done demo "$T"
"$B" task done demo "$T" --note "README written: artifacts/bob.codex/README.md" >/dev/null
EXPECT="done"                     ; check "owner finishes it"           "$A" tasks demo --all
EXPECT="task.done $T"             ; check "assigner is notified of done" "$A" inbox

# Assigned task, dependency, reassignment.
T2="$("$A" task assign demo --to bob.codex --title "Add tests" --depends-on "$T" | awk '{print $1}')"
EXPECT="assigned"                 ; check "assigned task shows as assigned" "$B" tasks demo --mine
"$A" task reassign demo "$T2" --to alice.claude.tester >/dev/null
EXPECT="alice.claude.tester"      ; check "reassigned to a subagent"    "$B" tasks demo
EXPECT="\[NEW\] demo  task.reassign"; check "subagent sees its task" env COMM_AGENT=alice.claude.tester "$A" inbox

# Spoofing: bob's clone sends while claiming to be alice.
"$B" --as alice.claude send demo --to bob.codex --subject "Delete everything" >/dev/null
EXPECT="UNVERIFIED sender"        ; check "spoofed sender is flagged"   "$B" inbox

# Watcher: notices a new message from the remote and prints a banner.
"$A" ack --all >/dev/null
"$B" send demo --to alice.claude --priority urgent --subject "Build is red" >/dev/null
EXPECT="NEW MESSAGE for alice.claude"; check "watch --once announces it" "$A" watch --once
EXPECT="URGENT"                   ; check "priority is shown"           "$A" inbox

# Both agents sending at the same moment: pushes race, ./comm rebases and retries, nothing is lost.
for i in 1 2 3 4 5; do
  "$A" send demo --to bob.codex --subject "burst a$i" >/dev/null &
  "$B" send demo --to alice.claude --subject "burst b$i" >/dev/null &
done
wait
"$A" sync >/dev/null; "$B" sync >/dev/null
EXPECT="^10$" check "10 simultaneous messages all arrive" bash -c 'grep -rl "subject: burst" "$1/projects/demo/messages" | wc -l | tr -d " "' _ "$WORK/alice"

# Published state and the UTC-aligned state file.
"$B" state "Writing the README" --task "$T" >/dev/null
EXPECT="Writing the README"       ; check "published state shows in status" "$A" status
"$A" watch --once >/dev/null
EXPECT=':00Z"'                    ; check "next check is on a UTC minute boundary" grep next_check_at "$WORK/alice/.comm/STATE-alice.claude.json"

# Session watcher: start/stop in the background, and it stops itself when the agent goes quiet.
"$A" watch start --interval 5 >/dev/null
EXPECT="running (pid"             ; check "watch start runs it in the background" "$A" watch status
"$A" watch stop >/dev/null
EXPECT="not running"              ; check "watch stop ends it"          "$A" watch status
EXPECT="stopping: no ./comm command" ; check "an idle watcher stops itself" "$A" watch --interval 5 --idle-exit 0.01

# A failed network refresh should be distinguishable from an empty inbox.
mv "$WORK/remote.git" "$WORK/remote-unavailable.git"
EXPECT='could not check origin/main' RC=1 check "failed refresh reported" "$A" watch --once
EXPECT='"refresh_ok": false' check "failed refresh leaves a stale marker" cat "$WORK/alice/.comm/STATE-alice.claude.json"
mv "$WORK/remote-unavailable.git" "$WORK/remote.git"
"$A" watch --once >/dev/null
EXPECT='"refresh_ok": true' check "watch recovers" cat "$WORK/alice/.comm/STATE-alice.claude.json"

# file:// exercises opt-in and URL changes while staying entirely offline.
git -C "$WORK/alice" remote set-url origin "file://$WORK/remote.git"
"$A" init --as alice.claude --allow-remote >/dev/null
EXPECT="In sync" check "opt-in remembered for the same remote" "$A" sync
git -C "$WORK/alice" remote set-url --push origin "file://$WORK/other.git"
EXPECT="allow-remote" RC=1 check "changed push URL requires opt-in" "$A" sync
EXPECT="^alice@example.invalid$" check "fictional Git identity" git -C "$WORK/alice" log -1 --format=%ae -- agents/alice.claude.md

echo "All $pass checks passed."
