# shellcheck shell=bash
# Remote audits transfer the installed standalone script to a private temporary
# file. The audit itself has no state writes; the temporary file is removed.
remote_options() {
    REMOTE_PORT=22 REMOTE_PROFILE=server REMOTE_ONLY='' REMOTE_OUTPUT='' REMOTE_CONTROL=''
    while (( $# )); do
        case $1 in
            --output|--port|--profile|--only|--control-path)
                (( $# >= 2 )) && [[ -n $2 ]] || die "Missing value for $1"
                case $1 in
                    --output) REMOTE_OUTPUT=$2 ;;
                    --port) REMOTE_PORT=$2 ;;
                    --profile) REMOTE_PROFILE=$2 ;;
                    --only) REMOTE_ONLY=$2 ;;
                    --control-path) REMOTE_CONTROL=$2 ;;
                esac
                shift 2 ;;
            *) die "Unknown remote option: $1" ;;
        esac
    done
    [[ $REMOTE_PORT =~ ^[1-9][0-9]{0,4}$ ]] && (( REMOTE_PORT <= 65535 )) || die 'Port must be 1..65535'
    [[ $REMOTE_PROFILE == server || $REMOTE_PROFILE == lab ]] || die 'Profile must be server or lab'
    [[ -z $REMOTE_ONLY || $REMOTE_ONLY =~ ^SB-[A-Z]+-[0-9]{3}(,SB-[A-Z]+-[0-9]{3})*$ ]] || die 'Invalid --only list'
    [[ $REMOTE_OUTPUT == /* ]] || die 'Use an absolute --output directory'
    [[ -z $REMOTE_CONTROL || $REMOTE_CONTROL == /* && -S $REMOTE_CONTROL && ! -L $REMOTE_CONTROL ]] || die 'Control path must name an existing Unix socket'
    if [[ -n $REMOTE_CONTROL ]]; then
        [[ $(stat -c %u -- "$REMOTE_CONTROL") == "$EUID" ]] || die 'Control socket must be owned by the invoking user'
        [[ $(stat -c %u -- "${REMOTE_CONTROL%/*}") == "$EUID" ]] || die 'Control socket directory must be owned by the invoking user'
        local mode
        mode=$(stat -c %a -- "${REMOTE_CONTROL%/*}")
        (( (8#$mode & 0077) == 0 )) || die 'Control socket directory must be private'
    fi
    need ssh; need jq
}
remote_target() {
    [[ $1 =~ ^[a-zA-Z_][a-zA-Z0-9_.-]{0,31}@[a-zA-Z0-9][a-zA-Z0-9.-]{0,252}$ ]] || die 'Use USER@HOST with a DNS name or IPv4 address'
    [[ ${1#*@} != -* && ${1#*@} != *..* ]] || die 'Invalid remote host'
}
remote_output_directory() {
    validate_directory_path "$1"
    mkdir -p -- "$1" || die 'Cannot create private remote report directory'
    private_directory "$1"
}
remote_execute() {
    local target=$1 port=$2 script=$3 command_line=$4 output=$5 control=${6:-}
    local -a ssh_options=(-o StrictHostKeyChecking=yes -o ConnectTimeout=10 -p "$port")
    [[ ${REMOTE_BATCH:-no} == yes ]] && ssh_options+=(-o BatchMode=yes)
    [[ -z $control ]] || ssh_options+=(-S "$control")
    ssh "${ssh_options[@]}" -- "$target" "$command_line" < "$script" > "$output"
}
remote_audit() {
    local target=$1 output=$2 port=$3 profile=$4 only=$5 script=$6 control=${7:-}
    local temp previous='' run_id command_line result=0 scope
    remote_target "$target"
    remote_output_directory "$output"
    scope=$target:$port:$profile:$only
    if [[ -e $output/scope || -L $output/scope ]]; then
        private_file "$output/scope"
        [[ $(cat -- "$output/scope") == "$scope" ]] || die 'Output directory belongs to a different host or control selection'
    fi
    if [[ -e $output/latest || -L $output/latest ]]; then
        private_file "$output/latest"
        IFS= read -r previous < "$output/latest"
        [[ $previous =~ ^audit-[0-9]{8}T[0-9]{6}Z-[A-Za-z0-9]{8}\.json$ ]] || die 'Invalid previous remote audit name'
        private_file "$output/$previous"
    fi
    temp=$(mktemp -- "$output/.remote-XXXXXXXX") || die 'Cannot stage remote audit'
    # shellcheck disable=SC2016 # Evaluated by the remote shell after SSH connects.
    command_line='tmp=$(mktemp /tmp/sentrybash.XXXXXXXX) || exit 2; trap '\''rm -f -- "$tmp"'\'' EXIT; cat > "$tmp" || exit 2; chmod 700 "$tmp" || exit 2; "$tmp" audit --json --profile '"$profile"
    if [[ -n $only ]]; then command_line+=' --only '"$only"; fi
    # Password prompts use the caller's terminal. Host keys must be trusted first.
    remote_execute "$target" "$port" "$script" "$command_line" "$temp" "$control" || result=$?
    if (( result != 0 && result != 2 )); then rm -f -- "$temp"; die "Remote audit transport failed (exit $result)"; fi
    if ! jq -e --arg profile "$profile" '.profile==$profile and .root=="/" and (.checks|type)=="array" and (.checks|length)>0' "$temp" >/dev/null 2>&1; then
        rm -f -- "$temp"; die 'Remote audit returned invalid or incomplete JSON'
    fi
    run_id=audit-$(date -u +%Y%m%dT%H%M%SZ)-$(basename -- "$temp" | cut -c9-16).json
    mv -n -- "$temp" "$output/$run_id" || { rm -f -- "$temp"; die 'Cannot publish remote audit'; }
    [[ -e $output/scope ]] || atomic_text "$output/scope" "$scope"
    atomic_text "$output/latest" "$run_id"
    printf '%s: ' "$target"
    jq -r '"score="+(.score|tostring)+" failed="+([.checks[]|select(.status=="FAIL")]|length|tostring)+" unknown="+(.unknown_count|tostring)' "$output/$run_id"
    printf 'Saved %s\n' "$output/$run_id"
    if [[ -n $previous ]]; then remote_compare "$output/$previous" "$output/$run_id"; fi
}
remote_sample() {
    local target=$1 output=$2 port=$3 script=$4 control=${5:-} temp name command_line
    remote_target "$target"
    remote_output_directory "$output"
    temp=$(mktemp -- "$output/.sample-XXXXXXXX") || die 'Cannot stage remote sample'
    # shellcheck disable=SC2016 # Evaluated by the remote shell after SSH connects.
    command_line='tmp=$(mktemp /tmp/sentrybash.XXXXXXXX) || exit 2; trap '\''rm -f -- "$tmp"'\'' EXIT; cat > "$tmp" || exit 2; chmod 700 "$tmp" || exit 2; "$tmp" watch sample'
    if ! remote_execute "$target" "$port" "$script" "$command_line" "$temp" "$control"; then
        unlink -- "$temp"; die 'Remote monitoring sample failed'
    fi
    [[ -s $temp ]] || { unlink -- "$temp"; die 'Remote monitoring sample was empty'; }
    name=sample-$(date -u +%Y%m%dT%H%M%SZ)-$(basename -- "$temp" | cut -c9-16).txt
    mv -n -- "$temp" "$output/$name" || { unlink -- "$temp"; die 'Cannot publish monitoring sample'; }
    printf 'Saved %s\n' "$output/$name"
    cat -- "$output/$name"
}
remote_compare() {
    jq -nr --slurpfile old "$1" --slurpfile new "$2" '
        ($old[0]) as $a | ($new[0]) as $b |
        if $a.version!=$b.version or $a.profile!=$b.profile or
           ([$a.checks[].id]|sort)!=([$b.checks[].id]|sort)
        then "Previous run has a different version or check selection; comparison skipped"
        else ($a.checks|map({key:.id,value:.status})|from_entries) as $prior |
             [$b.checks[]|select(.status!=$prior[.id])|
               "\(.id) \($prior[.id]) -> \(.status)"] as $changes |
             if ($changes|length)==0 then "No finding status changes since the previous run"
             else $changes[] end end'
}
remote_command() {
    [[ ( ${1:-} == audit || ${1:-} == sample || ${1:-} == trial || ${1:-} == rollback-test ) && $# -ge 2 ]] || die 'Use remote audit|sample|trial|rollback-test USER@HOST'
    local action=$1 target=$2 script
    shift 2
    if [[ $action == rollback-test ]]; then remote_rollback_test "$target" "$@"; return; fi
    if [[ $action == trial ]]; then remote_trial "$target" "$@"; return; fi
    remote_options "$@"
    remote_target "$target"
    remote_prepare_script
    script=$REMOTE_SCRIPT
    if [[ $action == sample ]]; then
        [[ $REMOTE_PROFILE == server && -z $REMOTE_ONLY ]] || die 'Sample does not accept profile or control selection'
        remote_sample "$target" "$REMOTE_OUTPUT" "$REMOTE_PORT" "$script" "$REMOTE_CONTROL"
    else
        remote_audit "$target" "$REMOTE_OUTPUT" "$REMOTE_PORT" "$REMOTE_PROFILE" "$REMOTE_ONLY" "$script" "$REMOTE_CONTROL"
    fi
}
remote_rollback_test() {
    local target=$1 port=22 package='' seconds=30 answer command_line result=0 ready=no attempt
    shift
    [[ -t 0 && -t 1 ]] || die 'Rollback test needs a terminal for the sudo password prompt'
    remote_target "$target"
    while (( $# )); do
        [[ $# -ge 2 ]] || die "Missing value for $1"
        case $1 in
            --port) port=$2 ;;
            --package) package=$2 ;;
            --seconds) seconds=$2 ;;
            *) die "Unknown rollback-test option: $1" ;;
        esac
        shift 2
    done
    [[ $port =~ ^[1-9][0-9]{0,4}$ ]] && (( port <= 65535 )) || die 'Port must be 1..65535'
    [[ $seconds =~ ^[0-9]{2,3}$ ]] && (( seconds >= 15 && seconds <= 600 )) || die 'Guard seconds must be 15..600'
    [[ -z $package || $package =~ ^/[a-zA-Z0-9/_+.-]+$ ]] || die 'Package path must be an absolute plain path on the remote host'
    need ssh
    if ! ssh -n -o BatchMode=yes -o ControlMaster=no -S none -o StrictHostKeyChecking=yes -p "$port" -- "$target" true; then
        die 'Fresh key login failed; configure a key before testing SSH rollback'
    fi
    printf 'A fresh key login to %s passed. Keep its independent physical or VM console open.\n' "$target"
    read -r -p 'Type CONSOLE if that console can recover this exact host: ' answer || return 2
    [[ $answer == CONSOLE ]] || die 'Rollback test cancelled'
    command_line=''
    if [[ -n $package ]]; then
        command_line="sudo dpkg -i -- $package && "
    fi
    command_line+="sudo --preserve-env=SSH_CONNECTION sentrybash ssh-guard apply --key-verified --console-ready --seconds $seconds"
    printf 'SSH opens a terminal for sudo. Type the password only at its prompt.\n'
    ssh -tt -o ControlMaster=no -S none -o StrictHostKeyChecking=yes -p "$port" -- "$target" "$command_line" || result=$?
    (( result == 0 )) || die "Guard apply failed (exit $result); inspect the remote console"
    if ssh -n -o BatchMode=yes -o ControlMaster=no -S none -o StrictHostKeyChecking=yes -p "$port" -- "$target" true; then
        printf 'Fresh key login passed while the guarded change was active.\n'
    else
        printf 'Fresh key login failed; waiting for automatic rollback. Use the console if needed.\n'
    fi
    printf 'Waiting %d seconds for the rollback timer; do not confirm the change.\n' "$((seconds+3))"
    sleep "$((seconds+3))"
    for attempt in {1..10}; do
        if ssh -n -o BatchMode=yes -o ControlMaster=no -S none -o StrictHostKeyChecking=yes -p "$port" -- "$target" \
            'test ! -e /etc/ssh/sshd_config.d/00-sentrybash-password-auth.conf && ! systemctl is-active --quiet sentrybash-ssh-guard.timer'; then
            ready=yes; break
        fi
        sleep 2
    done
    [[ $ready == yes ]] || die 'Automatic rollback could not be verified; use the console to inspect SSH and the guard service'
    printf 'PASS: new SSH login works, guard drop-in is gone, and rollback timer is inactive.\n'
}
remote_trial() {
    local target=$1 duration=86400 interval=300 start next now sample_count=0 high_count=0 trial_dir
    local -a ordinary=()
    shift
    while (( $# )); do
        case $1 in
            --duration-seconds|--interval-seconds)
                (( $# >= 2 )) && [[ $2 =~ ^[1-9][0-9]{0,5}$ ]] || die "Invalid value for $1"
                if [[ $1 == --duration-seconds ]]; then duration=$2; else interval=$2; fi
                shift 2 ;;
            *) ordinary+=("$1"); shift ;;
        esac
    done
    (( duration <= 86400 && interval <= 300 )) || die 'Trial duration must be at most 24 hours and interval at most five minutes'
    (( interval >= 60 || duration <= 60 )) || die 'Long trials require an interval of at least one minute'
    remote_options "${ordinary[@]}"
    [[ $REMOTE_PROFILE == server && -z $REMOTE_ONLY ]] || die 'Trial does not accept profile or control selection'
    remote_target "$target"
    remote_output_directory "$REMOTE_OUTPUT"
    trial_dir=$(mktemp -d -- "$REMOTE_OUTPUT/trial-$(date -u +%Y%m%dT%H%M%SZ)-XXXXXXXX") || die 'Cannot create trial directory'
    private_directory "$trial_dir"
    local script
    remote_prepare_script
    script=$REMOTE_SCRIPT
    REMOTE_BATCH=yes
    printf 'Read-only monitor trial for %s: %d seconds, one sample every %d seconds.\n' "$target" "$duration" "$interval"
    start=$(date -u +%s)
    while :; do
        next=$((start+sample_count*interval))
        now=$(date -u +%s)
        (( now >= next )) || sleep "$((next-now))"
        remote_sample "$target" "$trial_dir" "$REMOTE_PORT" "$script" "$REMOTE_CONTROL"
        sample_count=$((sample_count+1))
        now=$(date -u +%s)
        (( now < start+duration )) || break
    done
    high_count=$(grep -h -c '^HIGH ' "$trial_dir"/sample-*.txt | awk '{n+=$1} END {print n+0}')
    atomic_text "$trial_dir/trial-summary.txt" "target=$target start_epoch=$start duration_seconds=$((now-start)) samples=$sample_count high_lines=$high_count"
    printf 'Trial: %s\n' "$trial_dir"
    cat -- "$trial_dir/trial-summary.txt"
}
remote_cleanup_script() {
    [[ -n ${REMOTE_SCRIPT_DIR:-} ]] || return 0
    [[ ! -e $REMOTE_SCRIPT_DIR/sentrybash ]] || unlink -- "$REMOTE_SCRIPT_DIR/sentrybash"
    [[ ! -e $REMOTE_SCRIPT_DIR/SHA256SUMS ]] || unlink -- "$REMOTE_SCRIPT_DIR/SHA256SUMS"
    rmdir -- "$REMOTE_SCRIPT_DIR"
}
remote_prepare_script() {
    if [[ -f $BASE_DIR/checks.d/ssh/SB-SSH-001.sh ]]; then
        need python3
        REMOTE_SCRIPT_DIR=$(mktemp -d) || die 'Cannot stage standalone script'
        trap remote_cleanup_script EXIT
        python3 "$BASE_DIR/packaging/build.py" "$REMOTE_SCRIPT_DIR" >/dev/null || die 'Cannot build standalone script'
        REMOTE_SCRIPT=$REMOTE_SCRIPT_DIR/sentrybash
    else
        REMOTE_SCRIPT=$SB_ENTRY
    fi
}
fleet_command() {
    [[ ${1:-} == audit && $# -ge 2 ]] || die 'Use fleet audit INVENTORY --output DIRECTORY'
    local inventory=$2 label target host_port trailing script count=0 i summary parallel=1 failed=0 done_index=0
    local -A seen=()
    local -a labels=() targets=() ports=() options=() pids=() logs=()
    shift 2
    while (( $# )); do
        if [[ $1 == --parallel ]]; then
            (( $# >= 2 )) && [[ $2 =~ ^([1-9]|10)$ ]] || die 'Parallel audits must be 1..10'
            parallel=$2; shift 2
        else options+=("$1"); shift; fi
    done
    remote_options "${options[@]}"
    [[ -f $inventory && -r $inventory ]] || die 'Inventory must be a readable file'
    remote_prepare_script
    script=$REMOTE_SCRIPT
    remote_output_directory "$REMOTE_OUTPUT"
    while read -r label target host_port trailing || [[ -n ${label:-} ]]; do
        [[ -z ${label:-} || $label == \#* ]] && continue
        [[ -z ${trailing:-} && $label =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,63}$ ]] || die 'Inventory lines must contain LABEL USER@HOST [PORT]'
        [[ ! -v seen[$label] ]] || die "Duplicate host label: $label"
        seen[$label]=1
        remote_target "$target"
        host_port=${host_port:-$REMOTE_PORT}
        [[ $host_port =~ ^[1-9][0-9]{0,4}$ ]] && (( host_port <= 65535 )) || die "Invalid port for $label"
        labels+=("$label"); targets+=("$target"); ports+=("$host_port")
    done < "$inventory"
    for i in "${!labels[@]}"; do
        if (( parallel == 1 )); then
            remote_audit "${targets[i]}" "$REMOTE_OUTPUT/${labels[i]}" "${ports[i]}" "$REMOTE_PROFILE" "$REMOTE_ONLY" "$script" "$REMOTE_CONTROL"
        else
            logs[i]=$(mktemp -- "$REMOTE_OUTPUT/.fleet-XXXXXXXX") || die 'Cannot stage fleet output'
            ( REMOTE_BATCH=yes; remote_audit "${targets[i]}" "$REMOTE_OUTPUT/${labels[i]}" "${ports[i]}" "$REMOTE_PROFILE" "$REMOTE_ONLY" "$script" "$REMOTE_CONTROL" ) > "${logs[i]}" 2>&1 &
            pids[i]=$!
            if (( i-done_index+1 >= parallel )); then
                wait "${pids[done_index]}" || failed=1
                cat -- "${logs[done_index]}"
                unlink -- "${logs[done_index]}"
                done_index=$((done_index+1))
            fi
        fi
        count=$((count+1))
    done
    while (( done_index < count && parallel > 1 )); do
        wait "${pids[done_index]}" || failed=1
        cat -- "${logs[done_index]}"
        unlink -- "${logs[done_index]}"
        done_index=$((done_index+1))
    done
    (( count > 0 )) || die 'Inventory is empty'
    (( failed == 0 )) || die 'One or more fleet audits failed; inspect the host output above'
    summary=$(mktemp -- "$REMOTE_OUTPUT/.summary-XXXXXXXX") || die 'Cannot stage fleet summary'
    for i in "${!labels[@]}"; do
        target=$REMOTE_OUTPUT/${labels[i]}
        jq -c --arg host "${labels[i]}" --arg target "${targets[i]}" --argjson port "${ports[i]}" \
            '{host:$host,target:$target,port:$port,score,coverage:.coverage.percent,
              failed:([.checks[]|select(.status=="FAIL")]|length),unknown:.unknown_count}' \
            "$target/$(cat -- "$target/latest")" >> "$summary" || die 'Cannot summarize fleet audit'
    done
    jq -s '{hosts:.,host_count:length}' "$summary" > "$summary.json" || die 'Cannot assemble fleet summary'
    mv -f -- "$summary.json" "$REMOTE_OUTPUT/summary.json"
    unlink -- "$summary"
    printf 'Audited %d host(s). Reports: %s\n' "$count" "$REMOTE_OUTPUT"
}
