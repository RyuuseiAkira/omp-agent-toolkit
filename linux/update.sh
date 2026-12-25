#!/usr/bin/env bash
set -Eeuo pipefail

parent=$PPID
while ((parent > 1)) && [[ -r /proc/$parent/status ]]; do
  read -r name < "/proc/$parent/comm" || break
  if [[ $name == omp || $name == omp.exe ]]; then
    printf 'Run this from a normal terminal. It restarts the proxy OMP is using.\n' >&2
    exit 2
  fi
  parent=$(awk '$1 == "PPid:" {print $2}' "/proc/$parent/status") || break
done

root=$(cd -- "$(dirname -- "$0")/.." && pwd)
# shellcheck source=linux/setup.sh
source "$root/linux/setup.sh"
prepare_path
state=$HOME/.agent-dotfiles
mkdir -p -- "$state"
versions=$(mktemp "$state/versions-$(date +%Y-%m-%d-%H%M)-XXXXXX.txt")
trap 'printf "Failed: %s\nPrevious versions: %s\n" "$BASH_COMMAND" "$versions" >&2' ERR

get_versions() {
  local tool version
  for tool in omp codegraph semble qmd cass caveman ast-grep uv; do
    version=$("$tool" --version)
    printf '%s\t%s\n' "$tool" "${version//$'\n'/ }"
  done
  version=$("$HOME/.local/opt/ecpa/EasyCLIProxyAPI-web" --version)
  printf 'EasyCLIProxyAPI\t%s\n' "$version"
  version=$(omp plugin list --json | jq -er '.marketplace[] | select(.id == "ponytail@ponytail") | [.entries[].version] | join(", ")')
  printf 'Ponytail\t%s\n' "$version"
  version=$(git -C "$root" rev-parse --short HEAD)
  printf 'agent-dotfiles\t%s\n' "$version"
}

get_versions > "$versions"
printf 'Previous versions: %s\n' "$versions"
git -C "$root" pull --ff-only
fetch_release router-for-me/EasyCLIProxyAPI '^EasyCLIProxyAPI-web-v.*-Linux-amd64\.tar\.gz$' "$HOME/.local/opt/ecpa"
fetch_release Dicklesworthstone/coding_agent_session_search '^cass-linux-amd64\.tar\.gz$' "$HOME/.local/bin"
npm install -g --prefix "$HOME/.local" @caveman-ai/cli@latest
caveman setup --install
uv tool upgrade semble
omp plugin marketplace update ponytail
omp plugin upgrade ponytail@ponytail
node "$root/shared/apply-config.mjs"
start_services
node "$root/shared/check.mjs" --wait-for-gateway
after=$(get_versions)
awk -F '\t' 'NR == FNR { before[$1] = $2; next } { printf "%-18s %s → %s\n", $1, before[$1], $2 }' "$versions" - <<< "$after"
printf '\nIn your NixOS flake, update the Nix-managed tools:\n  nix flake update agent-dotfiles agent-dotfiles/omp agent-dotfiles/qmd nixpkgs\n  nh os switch\n'
