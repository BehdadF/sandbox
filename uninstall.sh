#!/usr/bin/env bash
set -euo pipefail

red()   { printf "\033[31m%s\033[0m\n" "$*"; }
green() { printf "\033[32m%s\033[0m\n" "$*"; }
dim()   { printf "\033[2m%s\033[0m\n" "$*"; }
bold()  { printf "\033[1m%s\033[0m\n" "$*"; }

INSTALL_DIR="${HOME}/.local/bin"
SANDBOX_CONFIG_DIR="${HOME}/.config/sandbox"

bold "Uninstalling sandbox..."
echo ""

# ---------- remove scripts ----------
for script in sandbox sandbox-claude; do
  if [[ -f "${INSTALL_DIR}/${script}" ]]; then
    rm "${INSTALL_DIR}/${script}"
    green "Removed ${INSTALL_DIR}/${script}"
  else
    dim "${INSTALL_DIR}/${script} not found — skipping."
  fi
done

# ---------- remove orphaned networks ----------
orphaned=$(docker network ls --filter "name=sandbox-" -q 2>/dev/null | wc -l | tr -d ' ')
if [[ "$orphaned" -gt 0 ]]; then
  echo ""
  docker network ls --filter "name=sandbox-" -q | xargs -r docker network rm >/dev/null 2>&1 || true
  green "Removed $orphaned orphaned sandbox network(s)"
fi

# ---------- remove config ----------
if [[ -d "$SANDBOX_CONFIG_DIR" ]]; then
  echo ""
  read -rp "Remove config at ${SANDBOX_CONFIG_DIR}? [y/N] " answer
  if [[ "$answer" =~ ^[Yy]$ ]]; then
    rm -rf "$SANDBOX_CONFIG_DIR"
    green "Removed ${SANDBOX_CONFIG_DIR}"
  else
    dim "Kept ${SANDBOX_CONFIG_DIR}"
  fi
fi

# ---------- remove Docker image + cleanup ----------
if docker images -q sandbox:latest 2>/dev/null | grep -q .; then
  echo ""
  read -rp "Remove Docker image sandbox:latest? [y/N] " answer
  if [[ "$answer" =~ ^[Yy]$ ]]; then
    docker rmi sandbox:latest 2>/dev/null || true
    green "Removed image sandbox:latest"

    # Clean dangling images from previous builds
    dangling=$(docker images -f "dangling=true" -q 2>/dev/null | wc -l | tr -d ' ')
    if [[ "$dangling" -gt 0 ]]; then
      docker image prune -f >/dev/null 2>&1
      green "Removed $dangling dangling image(s)"
    fi

    # Clean build cache
    cache_size=$(docker system df --format '{{.Size}}' 2>/dev/null | tail -1)
    read -rp "Remove Docker build cache ($cache_size)? [y/N] " answer
    if [[ "$answer" =~ ^[Yy]$ ]]; then
      docker builder prune -f >/dev/null 2>&1
      green "Removed build cache"
    else
      dim "Kept build cache"
    fi
  else
    dim "Kept image sandbox:latest"
  fi
fi

echo ""
green "Uninstall complete."
