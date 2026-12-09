# Agents Documentation

This file contains information for AI agents working on the asdf-workmux plugin.

## Repository Structure

```
asdf-workmux/
├── bin/                    # Plugin callbacks (list-all, download, install, latest-stable, help.*)
├── lib/
│   └── utils.bash         # Shared helpers: list_github_tags, sort_versions, get_download_url,
│                          #   curl_opts, MIN_BINARY_VERSION=0.1.64 (first release with prebuilt binaries)
├── scripts/
│   ├── lint.bash          # shellcheck + shfmt --diff
│   └── format.bash        # shfmt --write
├── tests/                  # Local LXD testing scripts and documentation
│   ├── test-plugin.sh     # Main test script using LXD
│   └── README.md          # Testing documentation
├── .github/workflows/      # build.yml (plugin test), lint.yml (lint + actionlint)
├── .tool-versions          # shellcheck and shfmt versions for lint CI
├── LICENSE                 # MIT
└── AGENTS.md              # This file
```

`bin/list-all` uses `git ls-remote` tags (no GitHub API, so no rate limits) and
drops versions below `MIN_BINARY_VERSION`.

## Testing with LXD

**Primary testing method:** LXD containers with Ubuntu Noble (24.04)

See [tests/README.md](tests/README.md) for detailed testing information.

**Quick test:**
```bash
cd tests
bash test-plugin.sh
```

### LXD File Transfer Best Practices

**Key Findings from Testing:**
1. **Directory vs Contents:** `lxc file push -p --recursive "$REPO_ROOT" "$CONTAINER/tmp/plugin"` creates `/tmp/plugin/asdf-plugin-workmux/` (nested structure). To push contents directly, use `.` or `/.` suffix.
2. **Container Readiness:** After `lxc start`, wait for container to be ready (5+ seconds, verify with `lxc exec` test command).
3. **Trailing Slashes:** Destination trailing slash matters when pushing directory contents.
4. **Essential Directories:** `bin/` (plugin callbacks), `lib/` (sourced by the `bin/` scripts) and `tests/` (testing scripts) need to be pushed. Exclude `.git`, `.opencode`, `.tmp` directories.

**Recommended Approach (single, proven method):**

```bash
# Create target directory first
lxc exec "$CONTAINER" -- mkdir -p /tmp/plugin

# Push only essential directories individually
for dir in bin lib tests; do
    lxc file push --recursive "$REPO_ROOT/$dir" "$CONTAINER/tmp/plugin/"
done
```

**Wait for Container Readiness:**
```bash
lxc start "$CONTAINER"
# Wait for container to be fully ready
local max_attempts=30
local attempt=1
while [ $attempt -le $max_attempts ]; do
    if lxc exec "$CONTAINER" -- bash -c "echo 'ready'" >/dev/null 2>&1; then
        break
    fi
    sleep 1
    attempt=$((attempt + 1))
done
sleep 2  # Extra safety margin
```

**Common Pitfalls:**
- Missing trailing slash when pushing directory contents
- Not waiting for container readiness after `lxc start`
- Pushing directory instead of its contents (creates nested structure)

### Git Ownership Issues

**Problem:** Git complains about "dubious ownership" when running as testuser in container.

**Solution:** Add safe directory before git operations:
```bash
lxc exec "$CONTAINER" -- su - testuser -c "
    git config --global --add safe.directory /tmp/plugin
    cd /tmp/plugin
    git init
    # ... other git operations
"
```

## Bash Script Conventions

**All bash scripts use `set -euo pipefail` for safety:**

- `set -e` (errexit): Exit immediately on command failure
- `set -u` (nounset): Treat unset variables as errors
- `set -o pipefail`: Pipeline failure propagates to exit code

**Always use `${VAR:-}` syntax for optional environment variables:**

```bash
# Wrong - fails with unbound variable error when VAR not set
if [ -n "$GITHUB_API_TOKEN" ]; then

# Correct - handles unset variables gracefully
if [ -n "${GITHUB_API_TOKEN:-}" ]; then
```

**Scripts requiring specific environment variables should validate them:**

```bash
[ -n "${ASDF_INSTALL_VERSION:-}" ] || (>&2 echo 'Missing ASDF_INSTALL_VERSION' && exit 1)
```

**Applied to all plugin scripts:**
- `bin/download`
- `bin/install`
- `bin/latest-stable`
- `bin/list-all`
- `tests/test-plugin.sh`
- `tests/run-test.sh`

## Installing ASDF for Testing

The test script installs asdf v0.18.0 automatically. For manual testing:

```bash
# Install asdf binary
mkdir -p ~/.local/bin
curl -sL https://github.com/asdf-vm/asdf/releases/download/v0.18.0/asdf-v0.18.0-linux-amd64.tar.gz -o .tmp/asdf.tar.gz
tar -xzf .tmp/asdf.tar.gz -C ~/.local/bin asdf
rm .tmp/asdf.tar.gz

# Setup PATH
export PATH="$HOME/.local/bin:$PATH"
export PATH="${ASDF_DATA_DIR:-$HOME/.asdf}/shims:$PATH"

# Verify
asdf version
```

## Adding Plugin Locally

```bash
# Add plugin from local path
asdf plugin add workmux /path/to/asdf-plugin-workmux

# List available versions
asdf list-all workmux

# Install a version
asdf install workmux <version>

# Set version globally
asdf set -u workmux <version>
```

## Testing Scope

### Local: LXD

LXD containers (Ubuntu 24.04, restored from a snapshot in seconds) are for fast
local testing on Linux. Run them before committing.

### CI: GitHub Actions

- `build.yml`: runs `asdf-vm/actions/plugin-test@v4` (`workmux --version`) on
  `ubuntu-latest` and `macos-latest`. Triggers: push to master, pull_request,
  workflow_dispatch.
- `lint.yml`: runs `scripts/lint.bash` and actionlint, same triggers.

The official asdf-vm/asdf-plugins registry requires CI to be green. To test a
branch in CI, open a PR into master or run the workflow manually
(workflow_dispatch).

## Lint

```bash
scripts/lint.bash     # shellcheck + shfmt --diff
scripts/format.bash   # shfmt --write
```

`shellcheck` and `shfmt` are installed via `.tool-versions` (`asdf install`).

## Important Notes

- **Always test in LXD container** before committing changes
- **asdf v0.18.0** uses binary-based installation (not git clone)
- Plugin scripts must be executable (`chmod +x bin/*`)

## Makefile Commands

The repository includes a Makefile for convenient test management:

```bash
make test           # Run LXD tests for the plugin
make test-verbose   # Run LXD tests with bash -x debug output
make reset-test     # Reset test base container (force recreation)
make clean          # Clean up all LXD test containers
make help           # Show help message
```

**Implementation notes:**
- `make clean` uses `lxc list --format csv` for reliable container name extraction
- Container names are filtered with `grep test-workmux` to target test containers only
- Base container `asdf-workmux-base` is deleted separately
- `-` prefix on commands prevents failures if containers don't exist
- `|| true` ensures cleanup continues even if commands fail

## Publishing to the official registry

1. CI green on master.
2. Fork `asdf-vm/asdf-plugins`.
3. Add file `plugins/workmux` containing `repository = https://github.com/CoolCold/asdf-workmux.git`.
4. Add the README table row `| workmux | [CoolCold/asdf-workmux](https://github.com/CoolCold/asdf-workmux) |` between woodpecker-cli and Wren CLI.
5. In that repo run `scripts/format.bash` and `scripts/test_plugin.bash --file plugins/workmux`.
6. Open a PR with a Conventional Commits title, e.g. `feat(plugin): add workmux`.

## References

- [asdf Documentation](https://asdf-vm.com/)
- [asdf Plugin Authoring Guide](https://asdf-vm.com/plugins/create.html)
- [LXD Documentation](https://documentation.ubuntu.com/lxd/en/latest/)
