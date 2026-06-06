# sandbox

Run anything in an isolated container. One command, no setup, no host pollution.

```bash
sandbox                              # empty Linux shell, nothing mounted
sandbox -m . python3 script.py       # mount project, run script
sandbox -m . --ro --no-net node x.js # read-only, no internet
sandbox-claude                       # Claude Code in full isolation
```

Your files stay safe. The container is throwaway. Everything inside is deleted when you exit.

## What it does

- Runs code in a Docker container with **no access to your host** by default
- Optionally mounts your current directory with `--mount .` (only from allowed directories)
- Includes 15+ languages and tools out of the box
- `sandbox-claude` runs Claude Code inside the container so it can only touch the mounted project

## Install

Requires Docker ([OrbStack](https://orbstack.dev), [Docker Desktop](https://www.docker.com/products/docker-desktop/), or [Podman](https://podman.io)).

```bash
git clone https://github.com/BehdadF/sandbox.git
cd sandbox
bash install.sh
```

The installer:
1. Checks that Docker is available and running
2. Builds the `sandbox:latest` image (~5 min first time)
3. Copies `sandbox` and `sandbox-claude` to `~/.local/bin/`
4. Asks you which directories to allow for mounting (your project directories)
5. Creates `~/.config/sandbox/allowed-dirs` with your choices

If `~/.local/bin` isn't in your PATH, the installer will tell you how to add it.

### Configure allowed directories

During install, you'll be prompted to enter your project directories. Only these directories (and their subdirectories) can be mounted into the container. You can edit the list later at `~/.config/sandbox/allowed-dirs`:

```
# One path per line. ~ expands to $HOME.
~/projects
~/Documents/code
```

This prevents accidentally mounting `~` or `/` into a container.

## Usage

### No mount (default)

Empty container with all tools available. No host files exposed. Safe to run from anywhere.

```bash
sandbox                        # interactive bash shell
sandbox gcc --version          # run a command and exit
sandbox python3 -c "print(1)"  # one-liner
```

### Mount current directory

```bash
sandbox -m . python3 script.py                # run a script (read-only)
sandbox -m .                                   # bash with files (read-only)
sandbox -m . bash -c "gcc main.c && ./a.out"   # won't work (read-only, can't write output)
sandbox -m . --rw bash -c "gcc main.c && ./a.out"  # read-write, output written
sandbox -m . --rw npm install                  # install deps (needs write access)
sandbox -m . cargo run                         # Rust
sandbox -m . go run main.go                    # Go
```

### Flags

| Flag | Description |
|---|---|
| `--mount .` / `-m .` | Mount current directory read-only (must be in allowlist) |
| `--rw` | Mount as read-write instead of read-only. **Warning:** code inside the container can modify and delete your files. |
| `--no-net` | Block all network access |
| `-p HOST:CONT` | Forward an additional port |
| `--help` / `-h` | Show help |

Flags go before the command:

```bash
sandbox -m . --no-net python3 untrusted.py      # read-only + no internet
sandbox -m . --rw -p 4000:4000 npm run dev       # read-write + extra port
```

### Claude Code in isolation

`sandbox-claude` mounts the current directory and launches Claude Code inside the container. Claude can read/write project files but has zero access to anything else on your machine.

```bash
cd ~/projects/my-app
sandbox-claude
```

Before launching, it creates a git repo with an initial commit (if one doesn't exist) so you can always revert:

```bash
git diff                # see what Claude changed
git reset --hard HEAD   # revert everything
```

Requires `ANTHROPIC_API_KEY` environment variable to be set.

## What's in the image

| Category | Included |
|---|---|
| C / C++ | gcc, g++, gdb, valgrind, clang, clang-format, cmake, make |
| Python | python3, pip, venv |
| Node.js | node 22, npm, pnpm, yarn |
| Java | OpenJDK 21 |
| Go | 1.23 |
| Rust | stable (rustup), rustfmt, clippy |
| Ruby | ruby |
| Lua | lua 5.4, luarocks |
| Prolog | swi-prolog |
| Dart | 3.8 |
| Databases | sqlite3, redis-cli, psql |
| Network | netcat, dig, ip |
| CLI | ripgrep, fd, jq, tree, htop, curl, wget, git |
| AI | Claude Code |

**Not included by default** (add manually to reduce image size):

| Language | Add to Dockerfile |
|---|---|
| Haskell | `RUN curl --proto '=https' --tlsv1.2 -sSf https://get-ghcup.haskell.org \| BOOTSTRAP_HASKELL_NONINTERACTIVE=1 BOOTSTRAP_HASKELL_INSTALL_HLS=1 sh` + `ENV PATH="/root/.ghcup/bin:${PATH}"` |
| Erlang / Elixir | `RUN apt-get update && apt-get install -y erlang elixir` |

These add ~4 GB and ~2 GB respectively. See [Adding tools](#adding-tools) for how to add them.

## Security model

**Without `--mount`:** The container has zero access to any host files.

**With `--mount .`:** The container sees only the mounted directory. It cannot access your home directory, SSH keys, other projects, or anything outside the mount.

**Allowlist:** Even with `--mount .`, the current directory must be under a path listed in `~/.config/sandbox/allowed-dirs`. Running from `~` or `/` is blocked.

**What the container cannot do:**
- Access host files outside the mount
- See host processes, LaunchAgents, cron jobs
- Modify system files
- Persist anything outside the mount after exit

**Limitations:**
- Not a VM. Container escapes are theoretically possible (rare). For truly adversarial code, use a VM.
- Outbound network is open by default. Use `--no-net` to block it.
- Compiled binaries are Linux ARM64/AMD64, not macOS native.
- Files created by the container may be owned by root. Fix with `sudo chown -R $(whoami) .`

## Adding tools

Edit `Dockerfile`, add before the `# ---------- Cleanup ----------` line:

```dockerfile
# ---------- Zig ----------
RUN curl -fsSL "https://ziglang.org/..." | tar -C /usr/local -xz
ENV PATH="/usr/local/zig:${PATH}"
```

Then rebuild:

```bash
docker build -t sandbox:latest .
```

Docker caches previous layers, so only the new section rebuilds.

For one-off use without rebuilding:

```bash
sandbox bash -c "apt-get update && apt-get install -y <pkg> && <command>"
```

## Uninstall

```bash
bash uninstall.sh
```

Prompts before removing config and Docker image.

## How it works

Each `sandbox` call runs `docker run --rm -it` with the sandbox image. The container is created fresh and destroyed on exit. No state carries between runs.

The `--mount` flag adds a bind mount (`-v`) of the current directory to `/work` inside the container. Without it, no host directories are exposed.

Port forwarding (3000, 5173, 8000, 8080) is enabled by default for common dev server ports.

`sandbox-claude` passes `ANTHROPIC_API_KEY` as an environment variable into the container. The key exists only in the container's memory, not written to disk.
