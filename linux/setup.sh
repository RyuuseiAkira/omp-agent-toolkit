#!/usr/bin/env bash

fetch_release() (
  set -euo pipefail
  local repo=$1 pattern=$2 dest=$3 asset url digest work actual
  local -a api_headers=()
  if [[ -n ${GH_TOKEN:-} ]]; then api_headers=(-H "Authorization: Bearer $GH_TOKEN"); fi
  asset=$(curl -fsSL --retry 2 "${api_headers[@]}" "https://api.github.com/repos/$repo/releases/latest" |
    jq -er --arg pattern "$pattern" '.assets | map(select(.name | test($pattern))) | if length == 1 then .[0] | [.browser_download_url, .digest] | @tsv else error("expected one matching asset") end') || return 1
  IFS=$'\t' read -r url digest <<< "$asset"
  if [[ ! $digest =~ ^sha256:[a-f0-9]{64}$ || $url != https://github.com/* ]]; then
    printf 'Missing GitHub SHA-256 or invalid download URL: %s\n' "$repo" >&2
    return 1
  fi
  work=$(mktemp -d) || return 1
  trap 'rm -rf -- "$work"' EXIT
  curl -fsSL --retry 2 -o "$work/archive" "$url" || return 1
  actual=$(sha256sum "$work/archive") || return 1
  if [[ sha256:${actual%% *} != "$digest" ]]; then
    printf 'SHA-256 mismatch: %s\n' "$repo" >&2
    return 1
  fi
  mkdir "$work/unpacked" || return 1
  tar -xzf "$work/archive" -C "$work/unpacked" --no-same-owner || return 1
  if [[ $repo == router-for-me/EasyCLIProxyAPI ]]; then
    local -a roots=("$work"/unpacked/EasyCLIProxyAPI-web-*)
    [[ ${#roots[@]} == 1 && -x ${roots[0]}/EasyCLIProxyAPI-web ]] || { printf 'Unexpected EasyCLIProxyAPI archive layout\n' >&2; return 1; }
    mkdir -p -- "$dest" && cp -a --remove-destination -- "${roots[0]}/." "$dest/"
  else
    local binary
    binary=$(find "$work/unpacked" -type f -name cass -print -quit)
    [[ -n $binary ]] || { printf 'CASS archive is missing its executable\n' >&2; return 1; }
    mkdir -p -- "$dest" && install -m 755 -- "$binary" "$dest/.cass.new" && mv -f -- "$dest/.cass.new" "$dest/cass"
  fi
)

prepare_path() {
  export PATH="$HOME/.local/bin:$PATH"
  # User services have these variables explicitly; the setup shell may predate nixos-rebuild.
  if [[ -e /run/current-system/sw/share/nix-ld/lib/ld.so ]]; then
    export NIX_LD=/run/current-system/sw/share/nix-ld/lib/ld.so
    export NIX_LD_LIBRARY_PATH=/run/current-system/sw/share/nix-ld/lib
  fi
}

install_ponytail() {
  local marketplaces plugins
  marketplaces=$(omp plugin marketplace list --json)
  if ! grep -qw ponytail <<< "$marketplaces"; then omp plugin marketplace add DietrichGebert/ponytail; fi
  plugins=$(omp plugin list --json)
  if ! jq -e '[.marketplace[]? | select(.name == "ponytail" or .id == "ponytail@ponytail")] | length > 0' <<< "$plugins" >/dev/null; then
    omp plugin install ponytail@ponytail
  fi
}

start_services() {
  systemctl --user restart ecpa-web.service caveman-proxy.service
  local i
  for ((i=0; i<30; i++)); do
    if curl -fsS --max-time 1 http://127.0.0.1:9317/ -o /dev/null 2>/dev/null &&
       curl -fsS --max-time 1 http://127.0.0.1:8788/health/live -o /dev/null 2>/dev/null; then return; fi
    sleep 0.25
  done
  printf 'Services did not start. Run journalctl --user -u ecpa-web -u caveman-proxy -n 30.\n' >&2
  return 1
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  set -Eeuo pipefail
  trap 'printf "Failed: %s\n" "$BASH_COMMAND" >&2' ERR
  [[ $# -eq 0 || ( $# -eq 1 && $1 == --tools-only ) ]] || { printf 'Usage: bash linux/setup.sh [--tools-only]\n' >&2; exit 2; }
  [[ $(uname -sm) == 'Linux x86_64' ]] || { printf 'Use an x86_64 Linux machine.\n' >&2; exit 1; }
  for tool in curl jq tar sha256sum node npm uv; do
    command -v "$tool" >/dev/null || { printf 'Missing %s; activate the NixOS module or install the listed prerequisites.\n' "$tool" >&2; exit 1; }
  done
  prepare_path
  if [[ ! -x $HOME/.local/opt/ecpa/EasyCLIProxyAPI-web ]]; then fetch_release router-for-me/EasyCLIProxyAPI '^EasyCLIProxyAPI-web-v.*-Linux-amd64\.tar\.gz$' "$HOME/.local/opt/ecpa"; fi
  if ! command -v cass >/dev/null; then fetch_release Dicklesworthstone/coding_agent_session_search '^cass-linux-amd64\.tar\.gz$' "$HOME/.local/bin"; fi
  if ! command -v semble >/dev/null; then uv tool install semble; fi
  if ! command -v caveman >/dev/null; then npm install -g --prefix "$HOME/.local" @caveman-ai/cli; fi
  if [[ ! -x $HOME/.caveman/bin/caveman-proxy || ! -x $HOME/.caveman/bin/caveman-engine ]]; then caveman setup --install; fi
  if [[ ${1-} == --tools-only ]]; then exit 0; fi
  shared=$(cd -- "$(dirname -- "$0")/../shared" && pwd)
  install_ponytail
  settings=$(omp config get astGrep.enabled --json)
  if ! jq -e '.value == true' <<< "$settings" >/dev/null; then
    config=$(omp config path)/config.yml
    if [[ -f $config && ! -e $config.agent-dotfiles.bak ]]; then cp -p -- "$config" "$config.agent-dotfiles.bak"; fi
    omp config set astGrep.enabled true
  fi
  cass sources agents exclude antigravity --keep-indexed-data
  node "$shared/apply-config.mjs"
  start_services
  omp_dir=${PI_CODING_AGENT_DIR:-$HOME/.omp/agent}
  if [[ ! -f $omp_dir/ecpa.key ]]; then
    printf 'Open http://127.0.0.1:9317 and sign in. Under API Keys, replace the default with a generated sk- client key, then copy it. Leave LAN access off.\n'
    if [[ -t 0 ]]; then
      while read -rsp 'Client key (blank to finish later): ' key; do
        printf '\n'
        [[ -n $key ]] || break
        if printf '%s\n' "$key" | node "$shared/save-key.mjs"; then break; fi
      done
      unset key
    fi
  fi
  node "$shared/check.mjs" --wait-for-gateway
fi
