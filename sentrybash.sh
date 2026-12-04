#!/usr/bin/env bash
set -Eeuo pipefail
export LC_ALL=C
umask 077
if (( BASH_VERSINFO[0] < 5 )); then echo 'Bash 5 or newer required' >&2; exit 2; fi
SB_ENTRY=$(realpath -e -- "${BASH_SOURCE[0]}")
BASE_DIR=$(cd -- "$(dirname -- "$SB_ENTRY")" && pwd)
# shellcheck source=lib/core.sh
source "$BASE_DIR/lib/core.sh"
# shellcheck source=lib/probes.sh
source "$BASE_DIR/lib/probes.sh"
# shellcheck source=lib/state.sh
source "$BASE_DIR/lib/state.sh"
# shellcheck source=lib/transaction.sh
source "$BASE_DIR/lib/transaction.sh"
# shellcheck source=monitor/baseline.sh
source "$BASE_DIR/monitor/baseline.sh"
# shellcheck source=lib/events.sh
source "$BASE_DIR/lib/events.sh"
# shellcheck source=monitor/notify.sh
source "$BASE_DIR/monitor/notify.sh"
# shellcheck source=monitor/resources.sh
source "$BASE_DIR/monitor/resources.sh"
# shellcheck source=monitor/digest.sh
source "$BASE_DIR/monitor/digest.sh"
# shellcheck source=monitor/watch.sh
source "$BASE_DIR/monitor/watch.sh"
# shellcheck source=lib/audit.sh
source "$BASE_DIR/lib/audit.sh"
# shellcheck source=report/render.sh
source "$BASE_DIR/report/render.sh"
# shellcheck source=lib/history.sh
source "$BASE_DIR/lib/history.sh"
# shellcheck source=lib/review.sh
source "$BASE_DIR/lib/review.sh"
# shellcheck source=lib/remote.sh
source "$BASE_DIR/lib/remote.sh"
# shellcheck source=lib/ssh_guard.sh
source "$BASE_DIR/lib/ssh_guard.sh"
# shellcheck source=lib/vm_lab.sh
source "$BASE_DIR/lib/vm_lab.sh"
# shellcheck source=lib/interactive_tools.sh
source "$BASE_DIR/lib/interactive_tools.sh"
# shellcheck source=lib/interactive.sh
source "$BASE_DIR/lib/interactive.sh"
# shellcheck source=lib/cli.sh
source "$BASE_DIR/lib/cli.sh"
main "$@"
