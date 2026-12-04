# shellcheck shell=bash
interactive_run() {
    local result=0
    "$SB_ENTRY" "$@" || result=$?
    INTERACTIVE_LAST_STATUS=$result
    printf '\nCommand exit: %d\n' "$result"
}
interactive_fix_settings() (
    local work before after file selected_id title choice answer result=0
    local -a failures=()
    local -A automatic=()
    need jq
    work=$(mktemp -d) || return 1
    trap 'rm -f -- "$work/before.json" "$work/after.json"; rmdir -- "$work"' EXIT
    before=$work/before.json; after=$work/after.json
    printf 'Checking failed controls with root-level evidence. Sudo may ask for your password.\n'
    # shellcheck disable=SC2024 # The controller owns the temporary report; sudo runs only the audit.
    sudo "$SB_ENTRY" audit --json > "$before" || result=$?
    if (( result > 2 )) || ! jq -e '(.checks|type)=="array"' "$before" >/dev/null 2>&1; then
        printf 'Could not read a complete root audit.\n'; return 1
    fi
    while IFS= read -r file; do
        load_check "$file"
        [[ $fix_kind == file || $fix_kind == mode ]] && automatic[$id]=yes
    done < <(check_files)
    mapfile -t failures < <(jq -r '.checks[]|select(.status=="FAIL")|.id' "$before")
    printf 'Root audit: score %s, %d failed checks.\n' "$(jq -r .score "$before")" "${#failures[@]}"
    (( ${#failures[@]} > 0 )) || { printf 'No failed checks to fix.\n'; return 0; }
    for choice in "${!failures[@]}"; do
        selected_id=${failures[choice]}
        title=$(jq -r --arg id "$selected_id" '.checks[]|select(.id==$id)|.title' "$before")
        if [[ -v automatic[$selected_id] ]]; then
            printf '%2d  %-14s AUTO    %s\n' "$((choice+1))" "$selected_id" "$title"
        else
            printf '%2d  %-14s MANUAL  %s\n' "$((choice+1))" "$selected_id" "$title"
        fi
    done
    while :; do
        read -r -p 'Choose a failed check number for its fix or guidance [0 to return]: ' choice || return 0
        [[ $choice != 0 && -n $choice ]] || return 0
        [[ $choice =~ ^[1-9][0-9]*$ ]] && (( choice <= ${#failures[@]} )) || {
            printf 'Choose 1 through %d, or 0.\n' "${#failures[@]}"; continue;
        }
        selected_id=${failures[choice-1]}
        printf '\n%s\n' "$selected_id"
        jq -r --arg id "$selected_id" '.checks[]|select(.id==$id)|"Observed: \(.observed)\nExpected: \(.expected)\nRemediation: \(.remediation)"' "$before"
        if [[ ! -v automatic[$selected_id] ]]; then
            printf 'This control needs a manual change or review. Re-audit after you make it.\n'
            continue
        fi
        printf '\nSupported automatic fix preview:\n'
        sudo "$SB_ENTRY" harden --dry-run --only "$selected_id" || return 1
        read -r -p 'Type APPLY to make this change with sudo [anything else cancels]: ' answer || return 0
        [[ $answer == APPLY ]] || return 0
        sudo "$SB_ENTRY" harden --yes --only "$selected_id" || { printf 'Apply failed. See the error above.\n'; return 1; }
        result=0
        # shellcheck disable=SC2024 # Keep the follow-up report in the controller's private temp directory.
        sudo "$SB_ENTRY" audit --json > "$after" || result=$?
        if (( result <= 2 )) && jq -e '(.checks|type)=="array"' "$after" >/dev/null 2>&1; then
            printf '\nBefore score %s → after score %s\n' "$(jq -r .score "$before")" "$(jq -r .score "$after")"
            remote_compare "$before" "$after"
            printf 'Use sudo sentrybash undo --last to restore the previous file state.\n'
            read -r -p 'Save and open an HTML report of the new audit? [Y/n]: ' answer || return 0
            [[ $answer == n || $answer == N ]] || interactive_render_remote_html \
                "$after" "$HOME/sentrybash-audit-after-$(date -u +%Y%m%dT%H%M%SZ).html" audit 'this machine'
        else printf 'Fix applied, but the follow-up audit could not be read.\n'; fi
        return 0
    done
)
interactive_local_audit() {
    local choice report answer result=0 temp
    read -r -p '1) Brief  2) Full  3) Save HTML  4) Save JSON  5) Review failures / fix  6) Record for history  0) Back: ' choice || return
    case $choice in
        1) interactive_run audit --brief ;;
        2) interactive_run audit ;;
        3|4)
            if [[ $choice == 3 ]]; then
                report=$HOME/sentrybash-audit-$(date -u +%Y%m%dT%H%M%SZ).html
            else
                report=$HOME/sentrybash-audit-$(date -u +%Y%m%dT%H%M%SZ).json
            fi
            read -r -p "Save report as [$report]: " answer || return
            report=${answer:-$report}
            [[ $report == /* ]] || { printf 'Use an absolute report path.\n'; return; }
            if [[ $choice == 3 ]]; then
                "$SB_ENTRY" audit --html "$report" || result=$?
                printf 'Audit exit: %d (2 can mean UNKNOWN checks).\n' "$result"
                if (( result <= 2 )) && [[ -f $report ]]; then
                    printf 'To review failed checks and fixes, choose 1 then 5 from the menu.\n'
                    read -r -p 'Open the HTML report in your browser? [Y/n]: ' answer || return
                    if [[ $answer != n && $answer != N ]]; then
                        if command -v xdg-open >/dev/null && [[ -n ${DISPLAY:-}${WAYLAND_DISPLAY:-} ]]; then
                            xdg-open "$report" >/dev/null 2>&1 &
                            printf 'Opening %s\n' "$report"
                        else printf 'No graphical browser detected. Open %s on your desktop.\n' "$report"; fi
                    fi
                fi
            else
                temp=$(mktemp -- "${report}.tmp.XXXXXXXX") || { printf 'Cannot create the report in that directory.\n'; return; }
                "$SB_ENTRY" audit --json > "$temp" || result=$?
                if (( result <= 2 )) && [[ -s $temp && ! -L $report && ! -d $report ]]; then
                    mv -fT -- "$temp" "$report"
                    printf 'Saved %s (audit exit %d; 2 can mean UNKNOWN checks).\n' "$report" "$result"
                else
                    unlink -- "$temp"
                    printf 'Audit failed; JSON report was not saved.\n'
                fi
            fi ;;
        5) interactive_fix_settings || true ;;
        6)
            mkdir -p -- "$HOME/.local/state"
            interactive_run audit --brief --record --state-dir "$HOME/.local/state/sentrybash" ;;
        0) return ;;
        *) printf 'Choose 0 through 6.\n' ;;
    esac
}
interactive_destination() {
    local answer destination default_port=22
    read -r -p 'SSH destination (user@host or ssh user@host): ' answer || return 1
    if [[ $answer =~ ^ssh[[:space:]]+-p[[:space:]]+([0-9]+)[[:space:]]+(.+)$ ]]; then
        default_port=${BASH_REMATCH[1]}
        destination=${BASH_REMATCH[2]}
    else
        destination=${answer#ssh }
    fi
    [[ $destination =~ ^([a-zA-Z_][a-zA-Z0-9_.-]{0,31})@([a-zA-Z0-9][a-zA-Z0-9.-]{0,252})$ && $destination != *..* ]] || {
        printf 'Use user@host, ssh user@host, or ssh -p PORT user@host.\n'; return 1;
    }
    INTERACTIVE_USER=${BASH_REMATCH[1]}
    INTERACTIVE_HOST=${BASH_REMATCH[2]}
    read -r -p "SSH port [$default_port]: " answer || return 1
    INTERACTIVE_PORT=${answer:-$default_port}
    [[ $INTERACTIVE_PORT =~ ^[1-9][0-9]{0,4}$ ]] && (( INTERACTIVE_PORT <= 65535 )) || { printf 'Invalid port.\n'; return 1; }
}
interactive_output() {
    local suggested=$1 answer
    printf 'Report directory [%s]: ' "$suggested"
    read -r answer || return 1
    INTERACTIVE_OUTPUT=${answer:-$suggested}
    [[ $INTERACTIVE_OUTPUT == /* ]] || { printf 'Use an absolute directory.\n'; return 1; }
}
interactive_open_html() {
    local report=$1 answer
    read -r -p 'Open the HTML report in your browser? [Y/n]: ' answer || return
    [[ $answer != n && $answer != N ]] || return 0
    if command -v xdg-open >/dev/null && [[ -n ${DISPLAY:-}${WAYLAND_DISPLAY:-} ]]; then
        xdg-open "$report" >/dev/null 2>&1 &
        printf 'Opening %s\n' "$report"
    else
        printf 'No graphical browser detected. Open %s on your desktop.\n' "$report"
    fi
}
interactive_render_remote_html() {
    local input=$1 output=$2 kind=$3 target=$4 temp
    [[ -f $input && ! -L $input && ! -L $output && ! -d $output ]] || { printf 'Report path is unavailable.\n'; return 1; }
    temp=$(mktemp -- "${output}.tmp.XXXXXXXX") || return 1
    if [[ $kind == audit ]]; then
        jq -r --arg target "$target" '
            "<!doctype html><html lang=\"en\"><meta charset=\"utf-8\"><title>SentryBash audit</title>" +
            "<style>body{font:16px system-ui;max-width:1100px;margin:2rem auto;padding:0 1rem;color:#1d2530}table{border-collapse:collapse;width:100%}th,td{padding:.6rem;border-bottom:1px solid #ccd3dc;text-align:left;vertical-align:top}tr:has(td:nth-child(3)){overflow-wrap:anywhere}b{color:#a32}small{color:#536171}</style>" +
            "<h1>SentryBash audit</h1><p><strong>\($target|@html)</strong> · score \(.score|tostring|@html) · \(.checks|length) checks · \(.unknown_count|tostring|@html) unknown</p>" +
            "<table><thead><tr><th>ID</th><th>Check</th><th>Status</th><th>Observed</th></tr></thead><tbody>" +
            ([.checks[] | "<tr><td>\(.id|@html)</td><td>\(.title|@html)<br><small>\(.severity|@html)</small></td><td><b>\(.status|@html)</b></td><td>\(.observed|@html)</td></tr>"]|join("")) +
            "</tbody></table></html>"' "$input" > "$temp" || { unlink -- "$temp"; return 1; }
    else
        jq -r '
            "<!doctype html><html lang=\"en\"><meta charset=\"utf-8\"><title>SentryBash fleet</title>" +
            "<style>body{font:16px system-ui;max-width:1000px;margin:2rem auto;padding:0 1rem;color:#1d2530}table{border-collapse:collapse;width:100%}th,td{padding:.8rem;border-bottom:1px solid #ccd3dc;text-align:left}</style>" +
            "<h1>SentryBash fleet</h1><p>\(.host_count|tostring|@html) machines audited</p>" +
            "<table><thead><tr><th>Machine</th><th>SSH target</th><th>Score</th><th>Coverage</th><th>Failed</th><th>Unknown</th></tr></thead><tbody>" +
            ([.hosts[] | "<tr><td>\(.host|@html)</td><td>\(.target|@html)</td><td>\(.score|tostring|@html)</td><td>\(.coverage|tostring|@html)%</td><td>\(.failed|tostring|@html)</td><td>\(.unknown|tostring|@html)</td></tr>"]|join("")) +
            "</tbody></table></html>"' "$input" > "$temp" || { unlink -- "$temp"; return 1; }
    fi
    if [[ -s $temp ]]; then mv -fT -- "$temp" "$output"; printf 'HTML report: %s\n' "$output"; interactive_open_html "$output"
    else unlink -- "$temp"; printf 'Could not render the HTML report.\n'; return 1; fi
}
interactive_render_fleet_comparison() {
    local before=$1 after=$2 output=$3 temp
    temp=$(mktemp -- "${output}.tmp.XXXXXXXX") || return 1
    jq -nr --slurpfile old "$before" --slurpfile new "$after" '
        ($old[0].hosts|map({key:.host,value:.})|from_entries) as $prior |
        "<!doctype html><html lang=\"en\"><meta charset=\"utf-8\"><title>SentryBash before and after</title>" +
        "<style>body{font:16px system-ui;max-width:1000px;margin:2rem auto;padding:0 1rem;color:#1d2530}table{border-collapse:collapse;width:100%}th,td{padding:.8rem;border-bottom:1px solid #ccd3dc;text-align:left}</style>" +
        "<h1>Fleet before and after</h1><p>\($new[0].host_count|tostring|@html) machines</p>" +
        "<table><thead><tr><th>Machine</th><th>Score before → after</th><th>Failures before → after</th><th>Unknown before → after</th></tr></thead><tbody>" +
        ([$new[0].hosts[] | . as $host | $prior[$host.host] as $before |
            "<tr><td>\($host.host|@html)</td><td>\($before.score|tostring|@html) → \($host.score|tostring|@html)</td><td>\($before.failed|tostring|@html) → \($host.failed|tostring|@html)</td><td>\($before.unknown|tostring|@html) → \($host.unknown|tostring|@html)</td></tr>"]|join("")) +
        "</tbody></table></html>"' > "$temp" || { unlink -- "$temp"; return 1; }
    mv -fT -- "$temp" "$output"
    printf 'Before/after HTML report: %s\n' "$output"
    interactive_open_html "$output"
}
interactive_fleet() {
    local count i inventory parallel answer selected output
    local -a targets=() ports=()
    read -r -p 'How many machines (1..10): ' count || return
    [[ $count =~ ^([1-9]|10)$ ]] || { printf 'Choose 1 through 10.\n'; return; }
    inventory=$(mktemp) || { printf 'Cannot stage the host list.\n'; return; }
    for (( i=1; i<=count; i++ )); do
        printf '\nMachine %d of %d\n' "$i" "$count"
        if ! interactive_destination; then unlink -- "$inventory"; return; fi
        printf 'host%d %s@%s %s\n' "$i" "$INTERACTIVE_USER" "$INTERACTIVE_HOST" "$INTERACTIVE_PORT" >> "$inventory"
        targets[i]=$INTERACTIVE_USER@$INTERACTIVE_HOST
        ports[i]=$INTERACTIVE_PORT
    done
    printf 'SSH prompts for passwords during sequential audits. Parallel audits require key login on every machine.\n'
    read -r -p 'How many audits at once [1]: ' parallel || { unlink -- "$inventory"; return; }
    parallel=${parallel:-1}
    if ! [[ $parallel =~ ^([1-9]|10)$ ]] || (( parallel > count )); then
        printf 'Choose a number from 1 through %d.\n' "$count"
        unlink -- "$inventory"; return
    fi
    interactive_output "$HOME/sentrybash-fleet" || { unlink -- "$inventory"; return; }
    output=$INTERACTIVE_OUTPUT
    interactive_run fleet audit "$inventory" --output "$output" --parallel "$parallel"
    if (( INTERACTIVE_LAST_STATUS != 0 )); then unlink -- "$inventory"; return; fi
    cp -f -- "$output/summary.json" "$output/summary-before.json"
    if [[ -f $output/summary.json ]]; then
        read -r -p 'Make a fleet HTML report for your browser? [Y/n]: ' answer || return
        [[ $answer == n || $answer == N ]] || interactive_render_remote_html \
            "$output/summary.json" "$output/summary.html" fleet ''
    fi
    INTERACTIVE_CHANGED=no
    while :; do
        read -r -p 'Choose a machine number to preview/apply a fix [0 to finish]: ' selected || break
        [[ $selected != 0 && -n $selected ]] || break
        if [[ $selected =~ ^([1-9]|10)$ ]] && (( selected <= count )); then
            interactive_after_remote "${targets[selected]}" "${ports[selected]}" "$output/host$selected" fleet || true
        else printf 'Choose 1 through %d, or 0.\n' "$count"; fi
    done
    if [[ $INTERACTIVE_CHANGED == yes ]]; then
        printf 'Re-auditing all %d machines after the selected fixes...\n' "$count"
        interactive_run fleet audit "$inventory" --output "$output" --parallel "$parallel"
        if (( INTERACTIVE_LAST_STATUS == 0 )); then
            interactive_render_fleet_comparison "$output/summary-before.json" "$output/summary.json" "$output/comparison.html"
        fi
    fi
    unlink -- "$inventory"
}
interactive_choose_remote_fix() {
    local output=$1 latest report file id title choice value
    local -a failures=()
    local -A automatic=()
    INTERACTIVE_FIX_ID=''
    [[ -f $output/latest && ! -L $output/latest ]] || { printf 'No saved audit for this machine.\n'; return 1; }
    IFS= read -r latest < "$output/latest"
    [[ $latest =~ ^audit-[0-9]{8}T[0-9]{6}Z-[A-Za-z0-9]{8}\.json$ ]] || { printf 'Saved audit name is invalid.\n'; return 1; }
    report=$output/$latest
    [[ -f $report && ! -L $report ]] && jq -e '(.checks|type)=="array"' "$report" >/dev/null 2>&1 || {
        printf 'Saved audit is unavailable.\n'; return 1;
    }
    while IFS= read -r file; do
        load_check "$file"
        [[ $fix_kind == file || $fix_kind == mode ]] && automatic[$id]=yes
    done < <(check_files)
    mapfile -t failures < <(jq -r '.checks[]|select(.status=="FAIL")|.id' "$report")
    if (( ${#failures[@]} == 0 )); then printf 'No failed checks in the saved audit.\n'; return 1; fi
    printf 'Failed checks from the saved audit (AUTO can be previewed and applied):\n'
    for choice in "${!failures[@]}"; do
        id=${failures[choice]}
        [[ $id =~ ^SB-[A-Z]+-[0-9]{3}$ ]] || { printf 'Saved audit has an invalid check ID.\n'; return 1; }
        title=$(jq -r --arg id "$id" '.checks[]|select(.id==$id)|.title' "$report")
        if [[ -v automatic[$id] ]]; then
            printf '%2d  %-14s AUTO    %s\n' "$((choice+1))" "$id" "$title"
        else
            printf '%2d  %-14s MANUAL  %s\n' "$((choice+1))" "$id" "$title"
        fi
    done
    while :; do
        read -r -p 'Choose a failed check number for its fix or guidance [0 to return]: ' choice || return 1
        [[ $choice != 0 && -n $choice ]] || return 1
        [[ $choice =~ ^[1-9][0-9]*$ ]] && (( choice <= ${#failures[@]} )) || {
            printf 'Choose 1 through %d, or 0.\n' "${#failures[@]}"; continue;
        }
        id=${failures[choice-1]}
        printf '\n%s\n' "$id"
        for file in observed expected remediation; do
            value=$(jq -r --arg id "$id" --arg field "$file" '.checks[]|select(.id==$id)|.[$field]' "$report")
            printf '%s: ' "${file^}"
            text_safe "$value"
            printf '\n'
        done
        if [[ ! -v automatic[$id] ]]; then
            printf 'This finding needs manual review or a separate guarded workflow.\n'
            continue
        fi
        INTERACTIVE_FIX_ID=$id
        return 0
    done
}
interactive_after_remote() {
    local target=$1 port=$2 output=$3 mode=${4:-single} choice ids answer package transaction
    printf '\nMachine: %s (SSH port %s)\n' "$target" "$port"
    read -r -p '1) Preview/apply a supported file fix  2) Guard SSH  3) Test timed SSH rollback  4) Undo a recorded fix  0) Back: ' choice || return
    case $choice in
        1)
            if ! ssh -n -o StrictHostKeyChecking=yes -p "$port" "$target" 'test -x /usr/bin/sentrybash'; then
                read -r -p 'SentryBash is not installed there. Remote .deb path to install [cancel]: ' package || return
                [[ $package =~ ^/[a-zA-Z0-9/_+.-]+$ ]] || { printf 'Use an absolute plain package path.\n'; return; }
                ssh -tt -o StrictHostKeyChecking=yes -p "$port" "$target" "sudo dpkg -i -- $package" || return
            fi
            interactive_choose_remote_fix "$output" || return
            ids=$INTERACTIVE_FIX_ID
            ssh -tt -o StrictHostKeyChecking=yes -p "$port" "$target" "sudo sentrybash harden --dry-run --only $ids" || return
            read -r -p 'Type APPLY to make that change on this machine: ' answer || return
            [[ $answer == APPLY ]] || return
            ssh -tt -o StrictHostKeyChecking=yes -p "$port" "$target" "sudo sentrybash harden --yes --only $ids" || return
            if [[ $mode == fleet ]]; then
                INTERACTIVE_CHANGED=yes
                printf 'Change applied. Choose another machine or finish to re-audit the fleet.\n'
                return
            fi
            interactive_reaudit_remote "$target" "$port" "$output" ;;
        2)
            interactive_ssh_guard "$target" "$port"
            if [[ $INTERACTIVE_GUARD_CONFIRMED == yes ]]; then
                if [[ $mode == fleet ]]; then INTERACTIVE_CHANGED=yes
                else interactive_reaudit_remote "$target" "$port" "$output"; fi
            fi ;;
        3)
            read -r -p 'Remote .deb path to install first [already installed]: ' package || return
            local -a options=(--port "$port")
            [[ -z $package ]] || options+=(--package "$package")
            interactive_run remote rollback-test "$target" "${options[@]}" ;;
        4)
            ssh -tt -o StrictHostKeyChecking=yes -p "$port" "$target" 'sudo sentrybash history' || return
            read -r -p 'Transaction ID to undo (blank cancels): ' transaction || return
            [[ -n $transaction ]] || return 0
            [[ $transaction =~ ^tx-[0-9]{8}T[0-9]{6}Z-[A-Za-z0-9]{8}$ ]] || { printf 'Invalid transaction ID.\n'; return; }
            read -r -p "Type UNDO to restore transaction $transaction on $target: " answer || return
            [[ $answer == UNDO ]] || return 0
            ssh -tt -o StrictHostKeyChecking=yes -p "$port" "$target" "sudo sentrybash undo $transaction" || return
            if [[ $mode == fleet ]]; then
                INTERACTIVE_CHANGED=yes
                printf 'Undo completed. Finish selecting machines to re-audit the fleet.\n'
            else interactive_reaudit_remote "$target" "$port" "$output"; fi ;;
        0) return ;;
        *) printf 'Choose 0 through 4.\n' ;;
    esac
}
interactive_reaudit_remote() {
    local target=$1 port=$2 output=$3 latest answer
    printf 'Re-auditing %s to show changed findings...\n' "$target"
    interactive_run remote audit "$target" --port "$port" --output "$output"
    if (( INTERACTIVE_LAST_STATUS == 0 )) && [[ -f $output/latest ]]; then
        IFS= read -r latest < "$output/latest"
        if [[ $latest =~ ^audit-[0-9]{8}T[0-9]{6}Z-[A-Za-z0-9]{8}\.json$ ]]; then
            read -r -p 'Make an updated HTML report? [Y/n]: ' answer || return
            [[ $answer == n || $answer == N ]] || interactive_render_remote_html \
                "$output/$latest" "$output/${latest%.json}.html" audit "$target"
        fi
    fi
}
interactive_vm() {
    printf '\nDisposable VM lab\n'
    local location count image seed memory slot
    read -r -p '1) Start local VMs  2) List local VMs  3) Open local console  4) Stop local VM  5) Open demo VM on SSH host  0) Back: ' location || return
    if [[ $location == 5 ]]; then
        interactive_destination || return
        printf 'Opening the remote screen session named sentrybash-lab. Detach with Ctrl-A then D.\n'
        ssh -tt -o StrictHostKeyChecking=yes -p "$INTERACTIVE_PORT" \
            "$INTERACTIVE_USER@$INTERACTIVE_HOST" 'screen -r sentrybash-lab' || printf 'Could not open that VM console.\n'
        return
    fi
    case $location in
        2) interactive_run vm-lab status; return ;;
        3|4)
            read -r -p 'VM number (1..10): ' slot || return
            if [[ $location == 3 ]]; then interactive_run vm-lab console "$slot"
            else interactive_run vm-lab stop "$slot"; fi
            return ;;
        1) ;;
        *) return ;;
    esac
    read -r -p 'Prepared qcow2 image (absolute path; blank to cancel): ' image || return
    [[ -n $image ]] || return
    read -r -p 'Number of VMs [1]: ' count || return
    read -r -p 'Memory per VM in MiB [1024]: ' memory || return
    read -r -p 'Cloud-init seed ISO [none]: ' seed || return
    local -a args=(start "$image" --count "${count:-1}" --memory-mb "${memory:-1024}")
    [[ -z $seed ]] || args+=(--seed "$seed")
    interactive_run vm-lab "${args[@]}"
}
interactive_ssh_guard() {
    local target=${1:-} answer result=0
    INTERACTIVE_GUARD_CONFIRMED=no
    printf '\nGuarded SSH password-authentication change\n'
    printf 'Use this only on a disposable VM with an independent console. The change rolls back after 120 seconds unless confirmed from a new SSH connection.\n'
    if [[ -z $target ]]; then
        interactive_destination || return
        target=$INTERACTIVE_USER@$INTERACTIVE_HOST
    else INTERACTIVE_PORT=$2; fi
    printf 'Checking a fresh key login without connection sharing...\n'
    if ! ssh -n -o BatchMode=yes -o ControlMaster=no -S none -o StrictHostKeyChecking=yes \
        -p "$INTERACTIVE_PORT" "$target" true; then
        printf 'Fresh key login failed. Configure and test a key before changing password authentication.\n'
        return
    fi
    read -r -p 'Type CONSOLE if you can recover this VM through an independent console: ' answer || return
    [[ $answer == CONSOLE ]] || { printf 'Guarded change cancelled.\n'; return; }
    ssh -tt -o StrictHostKeyChecking=yes -p "$INTERACTIVE_PORT" "$target" \
        'sudo --preserve-env=SSH_CONNECTION sentrybash ssh-guard preview' || return
    read -r -p 'Apply this change with a 120-second auto-revert? Type APPLY: ' answer || return
    [[ $answer == APPLY ]] || return
    ssh -tt -o StrictHostKeyChecking=yes -p "$INTERACTIVE_PORT" "$target" \
        'sudo --preserve-env=SSH_CONNECTION sentrybash ssh-guard apply --key-verified --console-ready' || result=$?
    if (( result != 0 )); then printf 'Apply failed (exit %d); inspect the VM console and guard status.\n' "$result"; return; fi
    printf 'A new SSH connection must succeed before keeping the change.\n'
    read -r -p 'Type KEEP to confirm from a fresh connection; anything else lets the timer revert: ' answer || return
    [[ $answer == KEEP ]] || return
    if ssh -tt -o ControlMaster=no -S none -o StrictHostKeyChecking=yes -p "$INTERACTIVE_PORT" "$target" \
        'sudo --preserve-env=SSH_CONNECTION sentrybash ssh-guard confirm'; then
        INTERACTIVE_GUARD_CONFIRMED=yes
    else
        printf 'Confirmation failed. Leave the VM console open and wait for auto-revert.\n'
    fi
}
interactive_command() {
    [[ -t 0 && -t 1 ]] || die 'Interactive menu requires a terminal'
    local choice target answer
    local -a args=()
    while :; do
        printf '\n\033[1;36m┌─ SentryBash %s ──────────────────────────┐\033[0m\n' "$VERSION"
        printf '│ 1  Audit this machine                    │\n'
        printf '│ 2  Audit a machine over SSH              │\n'
        printf '│ 3  Sample or trial remote monitoring     │\n'
        printf '│ 4  Audit 1 to 10 SSH machines            │\n'
        printf '│ 5  Inspect local audit history           │\n'
        printf '│ 6  Disposable VM safety lab              │\n'
        printf '│ 7  Checks, monitoring and evidence       │\n'
        printf '│ 0  Exit                                  │\n'
        printf '└──────────────────────────────────────────┘\n'
        read -r -p 'Choose an option: ' choice || return
        case $choice in
            0) return ;;
            1) interactive_local_audit ;;
            2|3)
                printf 'SSH will ask for the password in the terminal if key login is unavailable. Never type it into SentryBash.\n'
                interactive_destination || continue
                target=$INTERACTIVE_USER@$INTERACTIVE_HOST
                interactive_output "$HOME/sentrybash-remote/$INTERACTIVE_HOST" || continue
                args=(--output "$INTERACTIVE_OUTPUT" --port "$INTERACTIVE_PORT")
                if [[ $choice == 2 ]]; then
                    interactive_run remote audit "$target" "${args[@]}"
                    if (( INTERACTIVE_LAST_STATUS == 0 )) && [[ -f $INTERACTIVE_OUTPUT/latest ]]; then
                        local latest
                        IFS= read -r latest < "$INTERACTIVE_OUTPUT/latest"
                        if [[ $latest =~ ^audit-[0-9]{8}T[0-9]{6}Z-[A-Za-z0-9]{8}\.json$ ]]; then
                            read -r -p 'Make an HTML report for your browser? [Y/n]: ' answer || continue
                            [[ $answer == n || $answer == N ]] || interactive_render_remote_html \
                                "$INTERACTIVE_OUTPUT/$latest" "$INTERACTIVE_OUTPUT/${latest%.json}.html" audit "$target"
                        fi
                    fi
                    if (( INTERACTIVE_LAST_STATUS == 0 )); then
                        interactive_after_remote "$target" "$INTERACTIVE_PORT" "$INTERACTIVE_OUTPUT" || true
                    fi
                else
                    read -r -p '1) One sample  2) 24-hour trial [1]: ' answer || continue
                    if [[ $answer == 2 ]]; then
                        printf 'This foreground trial runs for 24 hours. Key login or a preauthenticated SSH socket is required.\n'
                        interactive_run remote trial "$target" "${args[@]}"
                    else interactive_run remote sample "$target" "${args[@]}"; fi
                fi ;;
            4) interactive_fleet ;;
            5)
                if [[ -d $HOME/.local/state/sentrybash ]]; then
                    interactive_run history --audits --state-dir "$HOME/.local/state/sentrybash"
                else
                    printf 'No personal audit history yet. Choose 1 then 6 to record an audit.\n'
                fi ;;
            6) interactive_vm ;;
            7) interactive_tools ;;
            *) printf 'Choose 0 through 7.\n' ;;
        esac
    done
}
