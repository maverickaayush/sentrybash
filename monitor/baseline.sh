# shellcheck shell=bash
# Bounded critical-file inventory. File contents and account/key data never leave
# the host. Missing files are recorded; failed reads abort instead of implying deletion.
snapshot_signature() {
    local path=$1 resolved link target_signature relative=${1#"${SB_ROOT%/}"}
    case $relative in
        /var/log/auth.log|/var/log/syslog|/var/log/kern.log)
            if [[ -f $path && ! -L $path ]]; then stat -c 'META:%u:%g:%a' -- "$path"; return; fi ;;
    esac
    if [[ ! -L $path ]]; then file_signature "$path"; return; fi
    # The live distro can use links inside /etc; offline links may escape a mounted image.
    [[ $SB_ROOT == / ]] || return 1
    resolved=$(realpath -e -- "$path") || return 1
    [[ $resolved == /etc/* || $resolved == /var/log/* ]] || return 1
    link=$(readlink -- "$path") || return 1
    target_signature=$(file_signature "$resolved") || return 1
    printf 'LINK:%s:%s' "$(printf '%s' "$link" | base64 -w0)" "$target_signature"
}
snapshot_collect() {
    local path resolved signature item relative output encoded
    local -a paths=(/etc/passwd /etc/group /etc/shadow /etc/gshadow /etc/sudoers /etc/ssh/sshd_config /etc/crontab /etc/systemd/journald.conf /etc/systemd/timesyncd.conf /etc/apt/apt.conf.d/20auto-upgrades)
    for path in /etc/sudoers.d /etc/ssh/sshd_config.d /etc/cron.d /etc/sysctl.d; do
        if ! target_file "$path"; then die "Snapshot directory escapes root: $path"; fi
        resolved=$TARGET
        if [[ -e $resolved ]]; then
            [[ -d $resolved && -r $resolved && -x $resolved ]] || die "Snapshot directory unavailable: $path"
            if ! output=$(find "$resolved" -maxdepth 1 \( -type f -o -type l \) -print0 2>/dev/null | base64 -w0); then die "Snapshot inventory failed: $path"; fi
            while IFS= read -r -d '' item; do
                relative=${item#"${SB_ROOT%/}"}
                paths+=("$relative")
            done < <(printf '%s' "$output" | base64 --decode)
        fi
    done
    # Include current and rotated local authentication and system logs.
    if target_file /var/log && [[ -d $TARGET && -r $TARGET && -x $TARGET ]]; then
        for item in "$TARGET"/auth.log "$TARGET"/auth.log.* "$TARGET"/syslog "$TARGET"/syslog.* "$TARGET"/kern.log "$TARGET"/kern.log.*; do
            [[ -e $item || -L $item ]] || continue
            relative=${item#"${SB_ROOT%/}"}
            paths+=("$relative")
        done
    fi
    # Track root and direct local-home authorized_keys without exposing key text.
    paths+=(/root/.ssh/authorized_keys)
    target_file /home || die 'Home inventory escapes selected root'
    if [[ -e $TARGET ]]; then
        resolved=$TARGET
        [[ -d $resolved && -r $resolved && -x $resolved ]] || die 'Home inventory unavailable'
        # Inspect exactly the key path, not every file three levels into each home.
        for item in "$resolved"/*; do
            [[ -e $item || -L $item ]] || continue
            if [[ -L $item && ! -d $item ]]; then die 'Home directory link is unavailable'; fi
            [[ -d $item ]] || continue
            relative=${item#"${SB_ROOT%/}"}
            paths+=("$relative/.ssh/authorized_keys")
        done
    fi
    for path in "${paths[@]}"; do
        target_file "$path" || die "Snapshot path escapes root: $path"
        signature=$(snapshot_signature "$TARGET") || die "Snapshot evidence unavailable: $path"
        encoded=$(printf '%s' "$path" | base64 -w0)
        printf 'file\t%s\t%s\n' "$encoded" "$signature"
    done
}
snapshot_render() { snapshot_collect | sort -u; }
baseline_command() {
    local action=$1 replace=$2 snapshot
    [[ $action == create ]] || die 'baseline requires create or show'
    [[ $SB_ROOT != *$'\n'* && $SB_ROOT != *$'\t'* ]] || die 'Baseline root cannot contain tabs/newlines'
    # Collect first; failed probes must not overwrite an existing baseline.
    snapshot=$(snapshot_render) || die 'Baseline collection failed'
    private_directory "$SB_STATE" yes
    lock_store "$SB_STATE"
    if [[ -e $SB_STATE/baseline.current && $replace != yes ]]; then die 'Baseline exists; use --replace to acknowledge replacement'; fi
    # A generation directory makes root+manifest one atomic pointer switch.
    local generation
    generation=$(mktemp -d -- "$SB_STATE/baseline-XXXXXXXX") || die 'Cannot stage baseline'
    atomic_text "$generation/root" "$SB_ROOT"
    atomic_text "$generation/manifest.tsv" "$snapshot"
    atomic_text "$SB_STATE/baseline.current" "${generation##*/}"
    unlock_store
    printf 'Baseline created: %s (%s)\n' "${generation##*/}" "$SB_ROOT"
}
baseline_load() {
    private_directory "$SB_STATE" || die 'No baseline store'
    private_file "$SB_STATE/baseline.current"
    local generation
    IFS= read -r generation < "$SB_STATE/baseline.current"
    [[ $generation =~ ^baseline-[A-Za-z0-9]{8}$ ]] || die 'Invalid baseline generation'
    BASELINE_DIR=$SB_STATE/$generation
    private_directory "$BASELINE_DIR"
    private_file "$BASELINE_DIR/root"; private_file "$BASELINE_DIR/manifest.tsv"
    local saved_root
    IFS= read -r saved_root < "$BASELINE_DIR/root"
    [[ $SB_ROOT == "$saved_root" ]] || die 'Baseline belongs to a different root'
}
drift_collect() {
    baseline_load
    local snapshot line kind encoded signature extra path current
    snapshot=$(snapshot_render) || die 'Drift collection unavailable; baseline preserved'
    declare -A before=() after=()
    while IFS=$'\t' read -r kind encoded signature extra; do
        [[ $kind == file && $encoded =~ ^[A-Za-z0-9+/=]+$ &&
           ( $signature == ABSENT || $signature =~ ^META:[0-9]+:[0-9]+:[0-7]+$ ||
             $signature =~ ^[a-f0-9]{64}:[0-9]+:[0-9]+:[0-7]+$ ||
             $signature =~ ^LINK:[A-Za-z0-9+/=]+:[a-f0-9]{64}:[0-9]+:[0-9]+:[0-7]+$ ) && -z $extra ]] || die 'Malformed baseline manifest'
        before[$encoded]=$signature
    done < "$BASELINE_DIR/manifest.tsv"
    while IFS=$'\t' read -r kind encoded signature; do
        after[$encoded]=$signature
    done <<< "$snapshot"
    DRIFT_COUNT=0
    for encoded in "${!before[@]}"; do
        current=${after[$encoded]:-ABSENT}
        if [[ ${before[$encoded]} != "$current" ]]; then
            path=$(printf '%s' "$encoded" | base64 --decode) || die 'Invalid baseline path encoding'
            printf 'CHANGED '; text_safe "$path"; printf '\n'; DRIFT_COUNT=$((DRIFT_COUNT+1))
        fi
        unset 'after[$encoded]'
    done
    for encoded in "${!after[@]}"; do
        [[ ${after[$encoded]} != ABSENT ]] || continue
        path=$(printf '%s' "$encoded" | base64 --decode) || die 'Invalid snapshot path encoding'
        printf 'ADDED '; text_safe "$path"; printf '\n'; DRIFT_COUNT=$((DRIFT_COUNT+1))
    done
    printf 'Drift: %d changed/added file(s). Scope: bounded critical-file inventory.\n' "$DRIFT_COUNT"
}
monitor_command() {
    local command=$1 action=${2:-} replace=no
    shift
    if [[ $command == baseline ]]; then (( $# > 0 )) || die 'baseline requires create or show'; shift; fi
    while (( $# )); do
        case $1 in
            --root|--state-dir)
                (( $# >= 2 )) && [[ -n $2 ]] || die "Missing value for $1"
                case $1 in --root) [[ -d $2 ]] || die 'Root missing'; SB_ROOT=$(realpath -e -- "$2") ;; --state-dir) SB_STATE=$2 ;; esac
                shift 2 ;;
            --replace) [[ $command == baseline && $action == create ]] || die '--replace is valid only for baseline create'; replace=yes; shift ;;
            *) die "Unknown $command option: $1" ;;
        esac
    done
    if [[ $command == baseline ]]; then
        if [[ $action == show ]]; then
            baseline_load; printf 'Baseline root: %s\n' "$SB_ROOT"; cat -- "$BASELINE_DIR/manifest.tsv"
        else baseline_command "$action" "$replace"; fi
    else drift_collect; (( DRIFT_COUNT == 0 )) || return 1; fi
}
