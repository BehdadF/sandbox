#!/usr/bin/env bash
set -euo pipefail

# ---------- colors ----------
red()   { printf "\033[31m%s\033[0m\n" "$*"; }
green() { printf "\033[32m%s\033[0m\n" "$*"; }
dim()   { printf "\033[2m%s\033[0m\n" "$*"; }
bold()  { printf "\033[1m%s\033[0m\n" "$*"; }

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SANDBOX_CONFIG="${HOME}/.config/sandbox/allowed-dirs"

# ---------- check Docker ----------
bold "Checking prerequisites..."

if ! command -v docker &>/dev/null; then
  red "Docker CLI not found."
  echo ""
  echo "Install one of:"
  echo "  OrbStack (macOS, recommended): https://orbstack.dev"
  echo "  Docker Desktop:                https://docker.com/products/docker-desktop"
  echo "  Podman:                        https://podman.io"
  exit 1
fi

if ! docker info &>/dev/null; then
  red "Docker daemon is not running."
  echo ""
  echo "Start it:"
  echo "  OrbStack:       open -a OrbStack"
  echo "  Docker Desktop: open -a Docker"
  exit 1
fi

green "Docker is available."

# ---------- build image ----------
echo ""
bold "Building sandbox image..."
dim "This takes ~5 minutes on first build. Subsequent builds are cached."
echo ""

docker build -t sandbox:latest "${SCRIPT_DIR}"

echo ""
green "Image built: sandbox:latest"

# ---------- create config ----------
echo ""
bold "Setting up config..."

mkdir -p "$(dirname "$SANDBOX_CONFIG")"

if [[ -f "$SANDBOX_CONFIG" ]]; then
  chmod 600 "$SANDBOX_CONFIG"
  dim "Allowlist already exists at $SANDBOX_CONFIG — permissions verified."
else
  echo ""
  echo "  The sandbox only allows mounting directories you explicitly approve."
  echo "  Enter the directories where you keep your projects (one per line)."
  echo "  Press Enter on an empty line when done."
  echo ""

  allowed_dirs=()
  while true; do
    read -rp "  Directory (or Enter to finish): " dir
    [[ -z "$dir" ]] && break
    # expand ~ for validation
    expanded="${dir/#\~/$HOME}"
    if [[ ! -d "$expanded" ]]; then
      red "  Directory not found: $dir — skipping."
      continue
    fi
    allowed_dirs+=("$dir")
    green "  Added: $dir"
  done

  if [[ ${#allowed_dirs[@]} -eq 0 ]]; then
    echo ""
    dim "  No directories added. You can edit the allowlist later at:"
    dim "  $SANDBOX_CONFIG"
    echo ""
  fi

  {
    echo "# Directories (and their subdirectories) where sandbox is allowed to mount."
    echo "# One path per line. ~ is expanded to \$HOME. Lines starting with # are ignored."
    for d in "${allowed_dirs[@]}"; do
      echo "$d"
    done
  } > "$SANDBOX_CONFIG"

  chmod 600 "$SANDBOX_CONFIG"
  green "Created allowlist at $SANDBOX_CONFIG"
fi

# ---------- install scripts ----------
echo ""
bold "Installing scripts..."

INSTALL_DIR="${HOME}/.local/bin"
mkdir -p "$INSTALL_DIR"

# get version from source script
SOURCE_VERSION=$(grep '^SANDBOX_VERSION=' "${SCRIPT_DIR}/sandbox" | cut -d'"' -f2)

for script in sandbox sandbox-claude; do
  if [[ -f "${INSTALL_DIR}/${script}" ]]; then
    installed_ver=$("${INSTALL_DIR}/${script}" --version 2>/dev/null | awk '{print $2}' || echo "unknown")
    if [[ "$installed_ver" == "$SOURCE_VERSION" ]]; then
      dim "${script} v${installed_ver} already installed — reinstalling."
    else
      dim "${script} ${installed_ver} → ${SOURCE_VERSION}"
    fi
  fi
  cp "${SCRIPT_DIR}/${script}" "${INSTALL_DIR}/${script}"
  chmod +x "${INSTALL_DIR}/${script}"
done

green "Installed v${SOURCE_VERSION} to ${INSTALL_DIR}/"

# ---------- check PATH ----------
if [[ ":$PATH:" != *":${INSTALL_DIR}:"* ]]; then
  echo ""
  red "${INSTALL_DIR} is not in your PATH."
  echo ""
  echo "Add it by appending this line to your shell config:"
  echo ""
  if [[ "$SHELL" == */zsh ]]; then
    echo "  echo 'export PATH=\"\$HOME/.local/bin:\$PATH\"' >> ~/.zshrc"
    echo "  source ~/.zshrc"
  elif [[ "$SHELL" == */bash ]]; then
    echo "  echo 'export PATH=\"\$HOME/.local/bin:\$PATH\"' >> ~/.bashrc"
    echo "  source ~/.bashrc"
  else
    echo "  export PATH=\"\$HOME/.local/bin:\$PATH\""
  fi
else
  green "${INSTALL_DIR} is already in PATH."
fi

# ---------- show available tools ----------
echo ""
bold "Available tools in sandbox:"
echo ""
docker run --rm sandbox:latest bash -c '
  row() { printf "  %-14s %s\n" "$1" "$2"; }
  ver() { "$@" 2>/dev/null | head -1 | sed "s/\x1b\[[0-9;]*m//g"; }
  row "Python"    "$(ver python3 --version)"
  row "Node.js"   "$(ver node --version)"
  row "Go"        "$(ver go version | sed "s/go version //")"
  row "Rust"      "$(ver rustc --version)"
  row "Java"      "$(ver javac --version)"
  row "Maven"     "$(ver mvn --version)"
  row "Gradle"    "$(ver gradle --version | grep Gradle)"
  row "C/C++"     "$(ver gcc --version)"
  row "Ruby"      "$(ver ruby --version)"
  row "Lua"       "$(ver lua5.4 -v)"
  row "Dart"      "$(ver dart --version)"
  row "Prolog"    "$(ver swipl --version)"
  row "Claude"    "$(ver claude --version)"
' 2>/dev/null || dim "  (could not detect tools — image may still be building)"

# ---------- done ----------
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
green "Setup complete!"
echo ""
echo "Quick start:"
echo "  sandbox                          # empty container, no host files"
echo "  sandbox -m . python3 script.py   # mount current dir, run script"
echo "  sandbox-claude                   # Claude Code in isolation"
echo "  sandbox --help                   # all options"
echo ""
echo "Configure allowed directories:"
echo "  $SANDBOX_CONFIG"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
