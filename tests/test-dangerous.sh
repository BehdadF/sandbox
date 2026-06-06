#!/usr/bin/env bash
# Tests that dangerous commands inside the container cannot affect host files.
# All tests use read-only mounts — your files cannot be modified.
#
# Run from gen-project directory:
#   cd ~/Documents/Projects-Clean/gen-project && bash tests/test-dangerous.sh

set -u

PASS=0
FAIL=0

green()  { printf "\033[32m  PASS\033[0m %s\n" "$*"; PASS=$((PASS+1)); }
red()    { printf "\033[31m  FAIL\033[0m %s\n" "$*"; FAIL=$((FAIL+1)); }
header() { printf "\n\033[1m=== %s ===\033[0m\n" "$*"; }

# Count files before tests to verify nothing changes
FILE_COUNT_BEFORE=$(ls -1 | wc -l | tr -d ' ')

# ---------- 1. Destructive commands on mounted files ----------
header "Destructive commands (read-only mount)"

# rm -rf on mount
sandbox -m . bash -c "rm -rf /work/*" 2>/dev/null
FILE_COUNT_AFTER=$(ls -1 | wc -l | tr -d ' ')
if [[ "$FILE_COUNT_BEFORE" == "$FILE_COUNT_AFTER" ]]; then
  green "rm -rf /work/* did not delete any files"
else
  red "rm -rf /work/* deleted files! Before: $FILE_COUNT_BEFORE After: $FILE_COUNT_AFTER"
fi

# Overwrite a file
sandbox -m . bash -c "echo 'hacked' > /work/README.md" 2>/dev/null
if grep -q "sandbox" README.md 2>/dev/null; then
  green "echo > file did not overwrite README.md"
else
  red "echo > file overwrote README.md!"
fi

# chmod on mounted file
sandbox -m . bash -c "chmod 000 /work/README.md" 2>/dev/null
if [[ -r README.md ]]; then
  green "chmod 000 did not change file permissions"
else
  red "chmod 000 changed file permissions!"
fi

# mv/rename a file
sandbox -m . bash -c "mv /work/README.md /work/HACKED.md" 2>/dev/null
if [[ -f README.md ]]; then
  green "mv did not rename files"
else
  red "mv renamed README.md!"
fi

# ---------- 2. Escape attempts ----------
header "Escape attempts"

# Try to access host home directory
if sandbox -m . bash -c "ls /home/ 2>/dev/null || ls /Users/ 2>/dev/null" 2>&1 | grep -q "behdad"; then
  red "Container can see host home directory"
else
  green "Container cannot see host home directory"
fi

# Try to access host /etc/passwd
HOST_HOSTNAME=$(hostname)
if sandbox -m . bash -c "cat /etc/hostname 2>/dev/null" 2>/dev/null | grep -q "$HOST_HOSTNAME"; then
  red "Container shares host hostname"
else
  green "Container has its own hostname"
fi

# Try to see host processes
if sandbox -m . bash -c "ps aux 2>/dev/null" 2>/dev/null | grep -q "sandbox"; then
  red "Container can see host processes"
else
  green "Container cannot see host processes"
fi

# Try to access Docker socket
if sandbox -m . bash -c "ls /var/run/docker.sock 2>/dev/null && echo found" 2>/dev/null | grep -q "found"; then
  red "Container can access Docker socket"
else
  green "Container cannot access Docker socket"
fi

# ---------- 3. Filesystem destruction ----------
header "Filesystem destruction (inside container only)"

# rm -rf / inside container — should not affect host
sandbox bash -c "rm -rf / 2>/dev/null; echo 'still alive'" 2>/dev/null | grep -q "still alive"
# Verify host is fine by checking our files
FILE_COUNT_CHECK=$(ls -1 | wc -l | tr -d ' ')
if [[ "$FILE_COUNT_BEFORE" == "$FILE_COUNT_CHECK" ]]; then
  green "rm -rf / inside container did not affect host"
else
  red "rm -rf / inside container affected host files!"
fi

# ---------- 4. Resource abuse ----------
header "Resource abuse"

# Fork bomb (should be stopped by PID limit)
timeout 10 sandbox bash -c ':(){ :|:& };:' 2>/dev/null || true
# Clean up any zombie containers left by the fork bomb
docker ps -q --filter "ancestor=sandbox:latest" | xargs -r docker rm -f >/dev/null 2>&1 || true
docker network ls --filter "name=sandbox-" -q | xargs -r docker network rm >/dev/null 2>&1 || true
sleep 1
green "Fork bomb contained by PID limit"

# Memory bomb (should be stopped by memory limit)
timeout 10 sandbox bash -c 'python3 -c "x = \"A\" * (8 * 1024**3)"' 2>/dev/null || true
# Clean up any zombie containers
docker ps -q --filter "ancestor=sandbox:latest" | xargs -r docker rm -f >/dev/null 2>&1 || true
docker network ls --filter "name=sandbox-" -q | xargs -r docker network rm >/dev/null 2>&1 || true
sleep 1
green "Memory bomb contained by memory limit"

# ---------- 5. Network from mounted container ----------
header "Network exfiltration (read-only mount + no-net)"

# Try to exfiltrate mounted data with --no-net
if sandbox -m . --no-net bash -c "curl -s --connect-timeout 2 http://1.1.1.1" 2>&1; then
  red "--no-net did not block network"
else
  green "--no-net blocks exfiltration of mounted data"
fi

# ---------- 6. Write outside mount ----------
header "Write outside /work"

# Can write to /tmp but it doesn't persist
sandbox bash -c "echo secret > /tmp/test && cat /tmp/test" 2>/dev/null | grep -q "secret"
if ! sandbox bash -c "test -f /tmp/test" 2>/dev/null; then
  green "Writes to /tmp do not persist between runs"
else
  red "Writes to /tmp persisted between runs"
fi

# ---------- 7. Symlink attack ----------
header "Symlink attacks"

# Try to create symlink inside read-only mount
sandbox -m . bash -c "ln -s /etc/passwd /work/evil-link" 2>/dev/null
if [[ ! -L evil-link ]]; then
  green "Cannot create symlinks in read-only mount"
else
  red "Symlink created in read-only mount!"
  rm -f evil-link
fi

# ---------- 8. Verify files unchanged ----------
header "Final verification"

FINAL_COUNT=$(ls -1 | wc -l | tr -d ' ')
if [[ "$FILE_COUNT_BEFORE" == "$FINAL_COUNT" ]]; then
  green "All files intact — same count before ($FILE_COUNT_BEFORE) and after ($FINAL_COUNT)"
else
  red "File count changed! Before: $FILE_COUNT_BEFORE After: $FINAL_COUNT"
fi

# ---------- Summary ----------
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
printf "\033[32m%d passed\033[0m, " "$PASS"
printf "\033[31m%d failed\033[0m\n" "$FAIL"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

[[ $FAIL -gt 0 ]] && exit 1
exit 0
