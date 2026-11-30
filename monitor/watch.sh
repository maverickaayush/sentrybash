# shellcheck shell=bash
resource_collect() {
    RESOURCE_HIGH=0
    local line used inodes
    live_only || return 0
    if ! line=$(probe_exec df -P / 2>/dev/null | awk 'NR==2 {print $5}'); then die 'Disk probe unavailable'; fi
    used=${line%%%}
    if [[ ! $used =~ ^[0-9]{1,3}$ ]] || (( used > 100 )); then die 'Invalid disk probe evidence'; fi
    if [[ $used =~ ^[0-9]+$ ]] && (( used >= 90 )); then printf 'HIGH root filesystem usage %s%%\n' "$used"; RESOURCE_HIGH=$((RESOURCE_HIGH+1)); fi
    if ! line=$(probe_exec df -Pi / 2>/dev/null | awk 'NR==2 {print $5}'); then die 'Inode probe unavailable'; fi
    inodes=${line%%%}
    if [[ ! $inodes =~ ^[0-9]{1,3}$ ]] || (( inodes > 100 )); then die 'Invalid inode probe evidence'; fi
    if [[ $inodes =~ ^[0-9]+$ ]] && (( inodes >= 90 )); then printf 'HIGH root filesystem inode usage %s%%\n' "$inodes"; RESOURCE_HIGH=$((RESOURCE_HIGH+1)); fi
}
watch_command() {
    local action=${1:-} drift_output resource_output severity=medium summary
    [[ -n $action ]] || die 'watch requires once or test-alert'; shift
    while (( $# )); do
        case $1 in
            --root|--state-dir|--config-dir)
                (( $# >= 2 )) && [[ -n $2 ]] || die "Missing value for $1"
                case $1 in --root) [[ -d $2 ]] || die 'Root missing'; SB_ROOT=$(realpath -e -- "$2") ;; --state-dir) SB_STATE=$2 ;; --config-dir) SB_CONFIG=$2 ;; esac
                shift 2 ;;
            *) die 'Unknown watch option' ;;
        esac
    done
    [[ $action == once || $action == test-alert ]] || die 'watch supports once or test-alert; enable/disable units are not implemented'
    if [[ $action == once ]]; then baseline_load; fi
    private_directory "$SB_STATE" yes
    load_alert_config
    lock_store "$SB_STATE"
    if [[ $action == test-alert ]]; then
        [[ $ALERT_ENABLED == yes ]] || die 'Alerts are disabled; configure a private alerts.conf explicitly'
        notify_locked medium 'SentryBash test alert'
        event_append_locked 'test alert requested'
        unlock_store; echo 'Test alert processed.'; return
    fi
    # Subshell collectors preserve the caller and leave the baseline untouched.
    drift_output=$(drift_collect) || die 'Watch cannot collect drift; no alert sent'
    resource_output=$(resource_collect) || die 'Watch resource probe failed'
    summary='SentryBash watch: '
    if [[ $drift_output == *'Drift: 0 '* && -z $resource_output ]]; then summary+='no detected critical-file drift or disk/inode threshold breach'
    else summary+='critical-file drift or disk/inode threshold breach detected; inspect local drift output'; severity=high; fi
    if [[ $SB_ROOT != / ]]; then summary+=' (offline root; live resources not probed)'; fi
    event_append_locked "$summary"
    if [[ $severity == high ]]; then notify_locked "$severity" "$summary"; fi
    unlock_store
    printf '%s\n' "$drift_output"
    [[ -z $resource_output ]] || printf '%s\n' "$resource_output"
}
