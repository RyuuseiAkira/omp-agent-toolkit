#!/usr/bin/env bash
set -euo pipefail
# Run from the repository root on Linux, with Bash, jq, tar and sha256sum.
source linux/setup.sh
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/release" "$work/dest"
printf 'new binary\n' > "$work/release/cass"
tar -czf "$work/cass-linux-amd64.tar.gz" -C "$work/release" cass
export TOOLKIT_FIXTURE=$work
export TOOLKIT_DIGEST
TOOLKIT_DIGEST=$(sha256sum "$work/cass-linux-amd64.tar.gz")
TOOLKIT_DIGEST=${TOOLKIT_DIGEST%% *}
# Substitute only the two network reads; run the real digest and installation logic.
curl() {
  case ${*: -1} in
    */releases/latest) printf '{"assets":[{"name":"cass-linux-amd64.tar.gz","browser_download_url":"https://github.com/example/releases/download/cass-linux-amd64.tar.gz","digest":"sha256:%s"}]}' "$TOOLKIT_DIGEST" ;;
    */cass-linux-amd64.tar.gz)
      while [[ $1 != -o ]]; do shift; done
      cp "$TOOLKIT_FIXTURE/cass-linux-amd64.tar.gz" "$2" ;;
    *) return 1 ;;
  esac
}
export -f curl
printf 'old binary\n' > "$work/dest/cass"
if (TOOLKIT_DIGEST=0000000000000000000000000000000000000000000000000000000000000000; fetch_release example/cass cass-linux-amd64.tar.gz "$work/dest"); then
  printf 'accepted a bad digest\n' >&2; exit 1
fi
[[ $(<"$work/dest/cass") == 'old binary' ]]
fetch_release example/cass cass-linux-amd64.tar.gz "$work/dest"
[[ $(<"$work/dest/cass") == 'new binary' ]]
printf 'verified download and rejected bad digest without modifying destination\n'
