# shellcheck shell=bash
watch_command() {
    local action=${1:-} drift_output resource_output ssh_output severity=medium summary
    [[ -n $action ]] || die 'watch requires once, sample or test-alert'; shift
    while (( $# )); do
        case $1 in
            --root|--state-dir|--config-dir)
                (( $# >= 2 )) && [[ -n $2 ]] || die "Missing value for $1"
                case $1 in --root) [[ -d $2 ]] || die 'Root missing'; SB_ROOT=$(realpath -e -- "$2") ;; --state-dir) SB_STATE=$2 ;; --config-dir) SB_CONFIG=$2 ;; esac
                shift 2 ;;
            *) die 'Unknown watch option' ;;
        esac
    done
    [[ $action == once || $action == sample || $action == test-alert ]] || die 'watch supports once, sample or test-alert; enable/disable units are not implemented'
    if [[ $action == sample ]]; then
        [[ $SB_ROOT == / ]] || die 'Live monitoring sample requires the running host'
        resource_output=$(resource_collect) || die 'Resource sample failed'
        ssh_output=$(ssh_failure_collect) || die 'SSH login sample failed'
        [[ -z $resource_output ]] || printf '%s\n' "$resource_output"
        [[ -z $ssh_output ]] || printf '%s\n' "$ssh_output"
        [[ -n $resource_output || -n $ssh_output ]] || printf 'No resource or login anomaly observed\n'
        return
    fi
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
    ssh_output=$(ssh_failure_collect) || die 'Watch SSH login probe failed'
    [[ $ssh_output != UNKNOWN* ]] || ssh_output=''
    if [[ -n $ssh_output ]]; then resource_output+="${resource_output:+$'\n'}$ssh_output"; fi
    summary='SentryBash watch: '
    if [[ $drift_output == *'Drift: 0 '* && -z $resource_output ]]; then summary+='no detected critical-file drift or resource or login anomaly'
    else summary+='critical-file drift or resource or login anomaly detected; inspect local drift output'; severity=high; fi
    if [[ $SB_ROOT != / ]]; then summary+=' (offline root; live resources not probed)'; fi
    event_append_locked "$summary"
    printf '%s\t%s\t%s\n' "$(date -u +%s)" "$severity" "${resource_output//$'\n'/, }" >> "$SB_STATE/watch-observations.tsv"
    chmod 600 "$SB_STATE/watch-observations.tsv"
    if [[ $severity == high ]]; then notify_locked "$severity" "$summary"; fi
    unlock_store
    printf '%s\n' "$drift_output"
    [[ -z $resource_output ]] || printf '%s\n' "$resource_output"
}
