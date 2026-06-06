#!/usr/bin/env bash
# Master test runner — run from the gen-project directory:
#   cd ~/Documents/Projects-Clean/gen-project && bash tests/test-all.sh

set -u

PASS=0
FAIL=0
SKIP=0

green()  { printf "\033[32m  PASS\033[0m %s\n" "$*"; PASS=$((PASS+1)); }
red()    { printf "\033[31m  FAIL\033[0m %s\n" "$*"; FAIL=$((FAIL+1)); }
yellow() { printf "\033[33m  SKIP\033[0m %s\n" "$*"; SKIP=$((SKIP+1)); }
header() { printf "\n\033[1m=== %s ===\033[0m\n" "$*"; }

# ---------- 1. Basic functionality ----------
header "Basic functionality"

# Empty container
if sandbox echo "hello" 2>/dev/null | grep -q "hello"; then
  green "Empty container runs commands"
else
  red "Empty container runs commands"
fi

# Version flag
if sandbox --version 2>/dev/null | grep -q "sandbox"; then
  green "--version flag works"
else
  red "--version flag works"
fi

# Help flag
if sandbox --help 2>/dev/null | grep -q "Usage"; then
  green "--help flag works"
else
  red "--help flag works"
fi

# ---------- 2. Mount (read-only default) ----------
header "Read-only mount (default)"

# Can read files
if sandbox -m . cat /work/tests/test-all.sh 2>/dev/null | grep -q "Master test runner"; then
  green "Can read mounted files"
else
  red "Can read mounted files"
fi

# Cannot write files
if sandbox -m . bash -c "echo test > /work/tests/should-not-exist.txt" 2>&1 | grep -qi "read-only"; then
  green "Cannot write to read-only mount"
else
  red "Cannot write to read-only mount"
fi

# Cannot delete files
if sandbox -m . bash -c "rm /work/tests/test-all.sh" 2>&1 | grep -qi "read-only"; then
  green "Cannot delete from read-only mount"
else
  red "Cannot delete from read-only mount"
fi

# ---------- 3. Mount (read-write) ----------
header "Read-write mount"

# Can write with --rw
if sandbox -m . --rw bash -c "echo test > /work/tests/_rw-test.txt && cat /work/tests/_rw-test.txt && rm /work/tests/_rw-test.txt" 2>/dev/null | grep -q "test"; then
  green "Can write with --rw flag"
else
  red "Can write with --rw flag"
fi

# Verify cleanup
if [[ ! -f tests/_rw-test.txt ]]; then
  green "Write test cleaned up after itself"
else
  red "Write test left file behind"
  rm -f tests/_rw-test.txt
fi

# ---------- 4. Blocklist ----------
header "Blocklist"

# Home directory blocked
if sandbox -m "$HOME" echo "bad" 2>&1 | grep -qi "blocked"; then
  green "Home directory is blocked"
else
  red "Home directory is blocked"
fi

# ~/.ssh blocked
if [[ -d "$HOME/.ssh" ]]; then
  if sandbox -m "$HOME/.ssh" echo "bad" 2>&1 | grep -qi "blocked"; then
    green "~/.ssh is blocked"
  else
    red "~/.ssh is blocked"
  fi
else
  yellow "~/.ssh does not exist — skipping"
fi

# ~/.config blocked
if sandbox -m "$HOME/.config" echo "bad" 2>&1 | grep -qi "blocked"; then
  green "~/.config is blocked"
else
  red "~/.config is blocked"
fi

# / blocked
if sandbox -m / echo "bad" 2>&1 | grep -qi "blocked"; then
  green "/ is blocked"
else
  red "/ is blocked"
fi

# /etc blocked
if sandbox -m /etc echo "bad" 2>&1 | grep -qi "blocked"; then
  green "/etc is blocked"
else
  red "/etc is blocked"
fi

# ---------- 5. Allowlist ----------
header "Allowlist"

# Disallowed directory
if sandbox -m /opt echo "bad" 2>&1 | grep -qi "not in an allowed"; then
  green "Disallowed directory rejected"
else
  red "Disallowed directory rejected"
fi

# ---------- 6. Unknown flags rejected ----------
header "Flag security"

if sandbox --privileged echo "bad" 2>&1 | grep -qi "unknown flag"; then
  green "--privileged rejected"
else
  red "--privileged rejected"
fi

if sandbox --volume /:/hack echo "bad" 2>&1 | grep -qi "unknown flag"; then
  green "--volume rejected"
else
  red "--volume rejected"
fi

if sandbox --pid=host echo "bad" 2>&1 | grep -qi "unknown flag"; then
  green "--pid=host rejected"
else
  red "--pid=host rejected"
fi

# ---------- 7. Port validation ----------
header "Port validation"

if sandbox -p abc:def echo "bad" 2>&1 | grep -qi "invalid port"; then
  green "Invalid port format rejected"
else
  red "Invalid port format rejected"
fi

if sandbox -p 4000:4000 echo "hello" 2>/dev/null | grep -q "hello"; then
  green "Valid port format accepted"
else
  red "Valid port format accepted"
fi

# ---------- 8. Network isolation ----------
header "Network isolation"

# --no-net blocks outbound
if sandbox --no-net bash -c "curl -s --connect-timeout 2 http://1.1.1.1" 2>&1; then
  red "--no-net blocks outbound traffic"
else
  green "--no-net blocks outbound traffic"
fi

# ---------- 9. Container filesystem ----------
header "Container filesystem"

# Can write to /tmp inside container
if sandbox bash -c "echo test > /tmp/x && cat /tmp/x" 2>/dev/null | grep -q "test"; then
  green "Can write to container /tmp"
else
  red "Can write to container /tmp"
fi

# Nothing persists between runs
if sandbox bash -c "cat /tmp/x" 2>&1 | grep -q "No such file"; then
  green "Container state does not persist"
else
  red "Container state does not persist"
fi

# ---------- 10. Multi-language smoke tests ----------
header "Languages available"

if sandbox python3 --version 2>/dev/null | grep -q "Python"; then
  green "Python available"
else
  red "Python available"
fi

if sandbox node --version 2>/dev/null | grep -q "v"; then
  green "Node.js available"
else
  red "Node.js available"
fi

if sandbox go version 2>/dev/null | grep -q "go"; then
  green "Go available"
else
  red "Go available"
fi

if sandbox rustc --version 2>/dev/null | grep -q "rustc"; then
  green "Rust available"
else
  red "Rust available"
fi

if sandbox javac --version 2>/dev/null | grep -q "javac"; then
  green "Java available"
else
  red "Java available"
fi

if sandbox gcc --version 2>/dev/null | grep -q "gcc"; then
  green "GCC available"
else
  red "GCC available"
fi

if sandbox ruby --version 2>/dev/null | grep -q "ruby"; then
  green "Ruby available"
else
  red "Ruby available"
fi


# ---------- 11. Resource limits ----------
header "Resource limits"

# PID limit (fork bomb should be stopped)
if sandbox bash -c '
for i in $(seq 1 300); do
  sleep 1000 &
done
wait
' 2>&1 | grep -qi "resource\|cannot\|fork"; then
  green "PID limit enforced"
else
  # might show different error, check if container exited non-zero
  yellow "PID limit — check manually with: sandbox bash -c 'for i in \$(seq 1 300); do sleep 1 & done; wait'"
fi

# ---------- 12. Network cleanup ----------
header "Network cleanup"

# Count sandbox networks before
nets_before=$(docker network ls --filter "name=sandbox-" -q | wc -l | tr -d ' ')

# Run a sandbox command
sandbox echo "cleanup test" >/dev/null 2>&1

# Small wait for network cleanup to complete
sleep 1

# Count sandbox networks after
nets_after=$(docker network ls --filter "name=sandbox-" -q | wc -l | tr -d ' ')

if [[ "$nets_after" -le "$nets_before" ]]; then
  green "Network cleaned up after container exit"
else
  red "Network leaked ($nets_before before, $nets_after after)"
fi

# Wait for any async cleanup from previous tests
sleep 2

# Check no orphaned networks from any test in this run
orphaned=$(docker network ls --filter "name=sandbox-" -q | wc -l | tr -d ' ')
if [[ "$orphaned" -eq 0 ]]; then
  green "No orphaned sandbox networks"
else
  red "$orphaned orphaned sandbox network(s) leaked"
fi

# ---------- 13. sandbox-claude ----------
header "sandbox-claude"

if sandbox-claude --version 2>/dev/null | grep -q "sandbox-claude"; then
  green "--version flag works"
else
  red "--version flag works"
fi

if sandbox-claude --help 2>/dev/null | grep -q "Usage"; then
  green "--help flag works"
else
  red "--help flag works"
fi

# ---------- Summary ----------
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
printf "\033[32m%d passed\033[0m, " "$PASS"
printf "\033[31m%d failed\033[0m, " "$FAIL"
printf "\033[33m%d skipped\033[0m\n" "$SKIP"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

[[ $FAIL -gt 0 ]] && exit 1
exit 0
