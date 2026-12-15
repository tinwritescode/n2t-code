#!/usr/bin/env bash
# Rebuilds this fork as "n2t Code.app" and swaps it into /Applications.
#
#   scripts/fork/update.sh                  build the current checkout, install, relaunch
#   scripts/fork/update.sh --sync           merge origin + upstream/main first (auto-resolves conflicts)
#   scripts/fork/update.sh --no-auto-resolve abort immediately on merge conflicts instead of invoking an agent
#   scripts/fork/update.sh --no-install     build only and print the .app path
#   scripts/fork/update.sh --install-only   install the last build without rebuilding
#
# --sync merges origin's copy of this branch, then upstream/main, and pushes the result to origin
# after a build. When a merge conflicts, it resolves upstream-identical files deterministically and
# invokes a headless coding CLI (claude or codex) to resolve any remaining conflicts, then runs
# `vp run check` before committing. If auto-resolution is disabled or fails verification, it aborts
# the merge and exits 3 so the app offers its interactive merge fallback.
# Installing writes ~/.t3/fork.json, which tells the app to update itself from this checkout.
#
# Each install keeps the replaced app and a copy of the database in ~/.t3/fork-backup.
set -euo pipefail

repo=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
cd "$repo"
export PATH="$repo/node_modules/.bin:$HOME/.local/bin:$HOME/.vite-plus/bin:$PATH"

sync=false
build=true
install=true
auto_resolve=true
if [ "${FORK_AUTO_RESOLVE:-1}" = "0" ]; then
  auto_resolve=false
fi
for arg in "$@"; do
  case $arg in
    --sync) sync=true ;;
    --no-auto-resolve) auto_resolve=false ;;
    --no-install) install=false ;;
    --install-only) build=false ;;
    *) echo "unknown flag: $arg" >&2; exit 2 ;;
  esac
done

branch=$(git branch --show-current)

# The app reads these lines to show update progress.
progress() { echo "==> [$1%] $2"; }

# Files that the fork intentionally keeps identical to upstream (customizations live in separate
# Vite/test modules). Always taking upstream avoids pointless merge conflicts.
UPSTREAM_IDENTICAL_FILES=(
  "apps/web/index.html"
  "apps/server/src/provider/agentContextBudget.json"
)

resolve_deterministic_conflicts() {
  local file
  for file in "${UPSTREAM_IDENTICAL_FILES[@]}"; do
    if git diff --name-only --diff-filter=U -- "$file" | grep -qx "$file"; then
      echo "Auto-resolving upstream-identical file: $file"
      git checkout --theirs -- "$file"
      git add -- "$file"
    fi
  done
}

select_resolve_agent() {
  local preferred="${FORK_RESOLVE_AGENT:-auto}"
  case "$preferred" in
    claude) command -v claude >/dev/null 2>&1 && echo claude || true ;;
    codex) command -v codex >/dev/null 2>&1 && echo codex || true ;;
    auto)
      if command -v claude >/dev/null 2>&1; then
        echo claude
      elif command -v codex >/dev/null 2>&1; then
        echo codex
      fi
      ;;
    *) echo "unknown FORK_RESOLVE_AGENT: $preferred" >&2 ;;
  esac
}

has_conflict_markers() {
  local file
  for file in "$@"; do
    [ -f "$file" ] || continue
    if grep -Eq '^(<<<<<<< |=======$|>>>>>>> )' "$file"; then
      echo "Conflict markers remain in: $file" >&2
      return 0
    fi
  done
  return 1
}

run_headless_resolver() {
  local ref=$1 agent=$2
  shift 2
  local files_list
  files_list=$(printf '  - %s\n' "$@")
  local prompt
  prompt=$(printf 'You are resolving an automated git merge of %s into branch %s in %s.\n\nRead .fork/FEATURES.md first so you preserve BOTH all upstream changes and every fork feature.\n\nConflicted files to resolve:\n%s\nInstructions:\n1. Inspect each conflicted file (and git diff --cc if needed) and resolve every conflict cleanly.\n2. Keep upstream changes AND all fork features described in .fork/FEATURES.md.\n3. Do NOT leave any conflict markers (<<<<<<<, =======, >>>>>>>).\n4. Stage every resolved file with git add.\n5. Do NOT run git commit, git push, or scripts/fork/update.sh — the caller verifies and commits.\n' \
    "$ref" "$branch" "$repo" "$files_list")

  echo "Running headless conflict resolver ($agent) for $# file(s)..."
  case "$agent" in
    claude)
      env -u CLAUDECODE claude -p \
        --permission-mode dontAsk \
        --allowedTools "Read,Edit,Write,Glob,Grep,Bash(git status:*),Bash(git diff:*),Bash(git show:*),Bash(git log:*),Bash(git add:*),Bash(vp:*)" \
        --no-session-persistence \
        "$prompt"
      ;;
    codex)
      codex exec \
        --ephemeral \
        --sandbox workspace-write \
        -C "$repo" \
        "$prompt"
      ;;
    *)
      return 1
      ;;
  esac
}

verify_and_commit_merge() {
  local -a touched=("$@")

  if [ -n "$(git diff --name-only --diff-filter=U)" ]; then
    echo "Unmerged files remain after auto-resolve:" >&2
    git diff --name-only --diff-filter=U >&2
    return 1
  fi

  if has_conflict_markers "${touched[@]}"; then
    return 1
  fi

  if git diff --name-only HEAD | grep -qx "pnpm-lock.yaml"; then
    pnpm install --frozen-lockfile --yes
  fi

  local -a checkable=()
  local file
  for file in "${touched[@]}"; do
    [ -f "$file" ] && checkable+=("$file")
  done

  if [ "${#checkable[@]}" -gt 0 ]; then
    if command -v vp >/dev/null 2>&1; then
      progress 22 "Verifying resolved conflicts"
      if ! vp run check "${checkable[@]}"; then
        echo "Formatting check failed or lint/typecheck found issues; trying vp fmt once..."
        vp fmt "${checkable[@]}" >/dev/null 2>&1 || true
        git add -- "${checkable[@]}"
        vp run check "${checkable[@]}"
      fi
    fi
    git add -- "${checkable[@]}"
  fi

  git commit --no-edit
}

# Merges a ref; attempts automated conflict resolution when enabled, or aborts and exits 3.
merge() {
  local ref=$1
  if git merge --no-edit "$ref"; then
    return 0
  fi

  local -a initial_conflicts=()
  while IFS= read -r file; do
    [ -n "$file" ] && initial_conflicts+=("$file")
  done < <(git diff --name-only --diff-filter=U)

  if [ "${#initial_conflicts[@]}" -eq 0 ]; then
    exit 1
  fi

  if ! $auto_resolve; then
    git merge --abort
    echo "$ref conflicts with $branch; merge it by hand, then rerun without --sync" >&2
    exit 3
  fi

  progress 18 "Resolving merge conflicts automatically"
  case "$ref" in
    upstream/*) resolve_deterministic_conflicts ;;
  esac

  local -a remaining_conflicts=()
  while IFS= read -r file; do
    [ -n "$file" ] && remaining_conflicts+=("$file")
  done < <(git diff --name-only --diff-filter=U)

  if [ "${#remaining_conflicts[@]}" -gt 0 ]; then
    local agent
    agent=$(select_resolve_agent)
    if [ -z "$agent" ]; then
      git merge --abort
      echo "$ref conflicts with $branch and no headless CLI (claude/codex) was found" >&2
      exit 3
    fi
    if ! run_headless_resolver "$ref" "$agent" "${remaining_conflicts[@]}"; then
      git merge --abort
      echo "Headless resolver ($agent) failed on $ref; aborted merge" >&2
      exit 3
    fi
  fi

  if ! verify_and_commit_merge "${initial_conflicts[@]}"; then
    git merge --abort
    echo "Auto-resolved merge of $ref failed verification; aborted merge" >&2
    exit 3
  fi
}

run_headless_fix() {
  local agent=$1 error_output=$2
  local prompt
  prompt=$(printf 'After merging upstream/main into branch %s in %s, typecheck/lint failed on fork-modified files:\n\n%s\n\nRead .fork/FEATURES.md first. Fix the type/lint/import errors in the affected fork files so vp run check passes, keeping both upstream changes and every fork feature.\nDo NOT run git commit, git push, or scripts/fork/update.sh — the caller verifies and commits.\n' \
    "$branch" "$repo" "$error_output")

  echo "Running headless semantic fix ($agent)..."
  case "$agent" in
    claude)
      env -u CLAUDECODE claude -p \
        --permission-mode dontAsk \
        --allowedTools "Read,Edit,Write,Glob,Grep,Bash(git status:*),Bash(git diff:*),Bash(git show:*),Bash(git log:*),Bash(vp:*)" \
        --no-session-persistence \
        "$prompt"
      ;;
    codex)
      codex exec \
        --ephemeral \
        --sandbox workspace-write \
        -C "$repo" \
        "$prompt"
      ;;
    *)
      return 1
      ;;
  esac
}

verify_fork_after_sync() {
  local before_head=$1
  [ "$(git rev-parse HEAD)" != "$before_head" ] || return 0
  command -v vp >/dev/null 2>&1 || return 0

  if git diff --name-only "$before_head"..HEAD | grep -qx "pnpm-lock.yaml"; then
    pnpm install --frozen-lockfile --yes
  fi

  local -a fork_ts=()
  local file
  while IFS= read -r file; do
    [ -f "$file" ] && fork_ts+=("$file")
  done < <(git diff --name-only --diff-filter=AM upstream/main -- '*.ts' '*.tsx')

  [ "${#fork_ts[@]}" -gt 0 ] || return 0

  progress 23 "Checking fork compatibility with upstream"
  local check_output
  if check_output=$(vp run check "${fork_ts[@]}" 2>&1); then
    return 0
  fi

  echo "$check_output" >&2
  if ! $auto_resolve; then
    git reset --hard "$before_head"
    echo "Fork files failed checks after merging upstream/main; rolled back." >&2
    exit 3
  fi

  local agent
  agent=$(select_resolve_agent)
  if [ -z "$agent" ] || ! run_headless_fix "$agent" "$check_output"; then
    git reset --hard "$before_head"
    echo "Could not auto-fix fork compatibility after merging upstream/main; rolled back." >&2
    exit 3
  fi

  if ! vp run check "${fork_ts[@]}"; then
    vp fmt "${fork_ts[@]}" >/dev/null 2>&1 || true
    if ! vp run check "${fork_ts[@]}"; then
      git reset --hard "$before_head"
      echo "Auto-fix for fork compatibility failed verification; rolled back." >&2
      exit 3
    fi
  fi

  if [ -n "$(git status --porcelain)" ]; then
    git add -u
    git commit -m "chore(fork): adapt fork files after upstream merge"
  fi
}

# Signs the app with a self-signed certificate kept in its own keychain. An ad hoc signature
# changes with every build, so macOS forgets privacy grants such as App Management; a stable
# certificate keeps them. The keychain and its password stay local, so nothing ever prompts.
sign_app() {
  local keychain="$HOME/Library/Keychains/n2t-fork-signing.keychain-db"
  local password=n2t-fork-signing cert_name="n2t Code Local Signing"
  if ! security find-certificate -c "$cert_name" "$keychain" >/dev/null 2>&1; then
    local tmp
    tmp=$(mktemp -d)
    # LibreSSL writes a .p12 that `security import` reads; OpenSSL 3's default does not.
    /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 36500 -subj "/CN=$cert_name" \
      -addext "keyUsage=critical,digitalSignature" -addext "extendedKeyUsage=critical,codeSigning" \
      -addext "basicConstraints=critical,CA:false" \
      -keyout "$tmp/key.pem" -out "$tmp/cert.pem" 2>/dev/null
    /usr/bin/openssl pkcs12 -export -inkey "$tmp/key.pem" -in "$tmp/cert.pem" -out "$tmp/id.p12" -passout "pass:$password"
    security delete-keychain "$keychain" 2>/dev/null || true
    security create-keychain -p "$password" "$keychain"
    security set-keychain-settings "$keychain"
    security import "$tmp/id.p12" -k "$keychain" -P "$password" -T /usr/bin/codesign >/dev/null
    security set-key-partition-list -S apple-tool:,apple: -k "$password" "$keychain" >/dev/null
    rm -rf "$tmp"
  fi
  security unlock-keychain -p "$password" "$keychain"
  local hash
  hash=$(security find-certificate -c "$cert_name" -Z "$keychain" | awk '/SHA-1/ { print $NF }')
  codesign --force --deep --keychain "$keychain" --sign "$hash" "$1"
}

if $sync; then
  pre_sync_head=$(git rev-parse HEAD)
  # The fork's commits pushed from elsewhere first, then upstream's. No access to origin skips it.
  progress 5 "Merging origin/$branch"
  if git fetch origin "$branch"; then merge "origin/$branch"; fi
  progress 15 "Merging upstream/main"
  git fetch upstream main
  merge upstream/main
  verify_fork_after_sync "$pre_sync_head"
fi

out="$repo/release/fork"
if $build; then
  progress 25 "Installing dependencies"
  pnpm install --frozen-lockfile --yes

  # A -nightly.<date>.<n> version names the app "n2t Code". Local builds carry no update feed,
  # so the app never updates itself away.
  base=$(node -p 'const [a, b, c] = require("./apps/desktop/package.json").version.split(/[.-]/); `${a}.${b}.${Number(c) + 1}`')
  version="$base-nightly.$(date +%Y%m%d).$(git rev-list --count HEAD)"
  arch=$([ "$(uname -m)" = arm64 ] && echo arm64 || echo x64)
  rm -rf "$out"
  progress 45 "Building T3 Code"
  # `dir` skips the DMG and zip, the slowest packaging steps.
  node scripts/build-desktop-artifact.ts --platform mac --target dir --arch "$arch" \
    --build-version "$version" --output-dir "$out"
fi

app=$(find "$out" -maxdepth 3 -name '*.app' -type d | head -1)
name="n2t Code"
if [ "$(basename "$app")" != "$name.app" ]; then
  echo "expected $name.app, built: ${app:-nothing}" >&2
  exit 1
fi
echo "Built: $app"
progress 90 "Signing $name"
sign_app "$app"

if $sync && $build; then
  progress 95 "Pushing $branch to origin"
  git push origin "HEAD:$branch" || echo "could not push $branch to origin; push it by hand" >&2
fi
$install || exit 0

node -e 'require("fs").writeFileSync(process.argv[1], JSON.stringify({ repo: process.argv[2], branch: process.argv[3] }) + "\n")' \
  "$HOME/.t3/fork.json" "$repo" "$branch"

log="$HOME/.t3/fork-install.log"
# Own session: quitting T3 Code closes its terminals, which would kill a child install. The
# parent waits until the child has left this process group, because the app kills the group
# as soon as this script exits.
perl -MPOSIX -e 'pipe(my $r, my $w); if (fork) { close $w; <$r>; exit } close $r; POSIX::setsid(); close $w; exec @ARGV' /bin/bash -c '
  set -eu
  app=$1 name=$2
  # Builds before the rename installed as "T3 Code (Nightly)"; both apps share ~/.t3, so it quits too.
  legacy="T3 Code (Nightly)"
  dest="/Applications/$name.app"
  backup="$HOME/.t3/fork-backup"
  running() { [ "$(osascript -e "application \"$1\" is running")" = true ]; }
  for target in "$name" "$legacy"; do
    if running "$target"; then osascript -e "quit app \"$target\""; fi
    # Waits through any quit confirmation the app shows.
    while running "$target"; do sleep 1; done
  done
  stamp=$(date +%Y%m%d-%H%M%S)
  mkdir -p "$backup/db-$stamp"
  cp -f "$HOME"/.t3/userdata/statev2.sqlite* "$backup/db-$stamp"/ 2>/dev/null || true
  if [ -d "$dest" ]; then mv "$dest" "$backup/previous-$stamp.app"; fi
  ditto "$app" "$dest"
  open "$dest"
  echo "installed $(date)"
' _ "$app" "$name" >"$log" 2>&1 </dev/null
echo "Installing: $name will quit and reopen. Log: $log"
