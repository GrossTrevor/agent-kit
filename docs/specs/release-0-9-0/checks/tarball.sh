#!/usr/bin/env bash
# release-0-9-0 T4 (R14): release-check passed 0.9.0 on the tarball that is in dist/, the tarball matches its .sha256,
# and it holds VERSION 0.9.0. Run from the repo root, after T4 saved release-check's output to
# .agent/tmp/release-check-0.9.0.log. Kept in a script so the task's verify line is one plain command.
set -uo pipefail
root=$(git rev-parse --show-toplevel) || exit 2
cd "$root" || exit 2
tgz=dist/agent-kit-core-0.9.0.tar.gz
bad=0
sum=$(cut -d' ' -f1 "$tgz.sha256") || exit 2
log=$(cat .agent/tmp/release-check-0.9.0.log) || exit 2
if grep -qF "release-check: PASS 0.9.0" <<<"$log" && grep -qF "$sum" <<<"$log"; then
  echo "ok release-check passed 0.9.0, naming sha256 $sum"
else
  echo "not ok release-check's log has no PASS 0.9.0 line naming $sum"; bad=1
fi
if (cd dist && sha256sum -c agent-kit-core-0.9.0.tar.gz.sha256 >/dev/null); then
  echo "ok the tarball matches its .sha256"
else
  echo "not ok the tarball doesn't match its .sha256"; bad=1
fi
ver=$(tar -xzOf "$tgz" agent-kit-core-0.9.0/VERSION) || { echo "not ok no VERSION in the tarball"; exit 1; }
if [[ "$ver" == 0.9.0 ]]; then
  echo "ok the tarball's VERSION is 0.9.0"
else
  echo "not ok the tarball's VERSION is '$ver'"; bad=1
fi
exit "$bad"
