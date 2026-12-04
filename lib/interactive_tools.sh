# shellcheck shell=bash
interactive_sudo_run() {
    local result=0
    sudo "$SB_ENTRY" "$@" || result=$?
    printf '\nCommand exit: %d\n' "$result"
}
interactive_state_choice() {
    local answer suggested='system default'
    [[ -d $HOME/.local/state/sentrybash ]] && suggested=$HOME/.local/state/sentrybash
    read -r -p "State directory [$suggested]: " answer || return 1
    INTERACTIVE_STATE_ARGS=()
    if [[ -n $answer ]]; then INTERACTIVE_STATE_ARGS=(--state-dir "$answer")
    elif [[ $suggested != 'system default' ]]; then INTERACTIVE_STATE_ARGS=(--state-dir "$suggested"); fi
}
interactive_state_run() {
    if (( ${#INTERACTIVE_STATE_ARGS[@]} )); then interactive_run "$@" "${INTERACTIVE_STATE_ARGS[@]}"
    else interactive_sudo_run "$@"; fi
}
interactive_checks() {
    local choice value
    read -r -p '1) Categories  2) Search checks  3) Explain check ID  4) Doctor  5) Help  0) Back: ' choice || return
    case $choice in
        1) interactive_run list --categories ;;
        2) read -r -p 'Search text: ' value || return; [[ -n $value ]] && interactive_run list --search "$value" ;;
        3) read -r -p 'Check ID: ' value || return; [[ -n $value ]] && interactive_run explain "$value" ;;
        4) interactive_run doctor ;;
        5) interactive_run help ;;
        0) return ;;
        *) printf 'Choose 0 through 5.\n' ;;
    esac
}
interactive_monitor_tools() {
    local choice value answer
    read -r -p '1) Create baseline  2) Show baseline  3) Check drift  4) Watch once  5) Daily digest  6) Verify events  7) Show events  8) Append event  9) Test alert  0) Back: ' choice || return
    case $choice in
        1)
            read -r -p 'Replace an existing baseline? [y/N]: ' answer || return
            if [[ $answer == y || $answer == Y ]]; then interactive_sudo_run baseline create --replace
            else interactive_sudo_run baseline create; fi ;;
        2) interactive_sudo_run baseline show ;;
        3) interactive_sudo_run drift ;;
        4) interactive_sudo_run watch once ;;
        5) interactive_sudo_run digest ;;
        6) interactive_sudo_run events verify ;;
        7) interactive_sudo_run events show ;;
        8) read -r -p 'Event text: ' value || return; [[ -n $value ]] && interactive_sudo_run events append "$value" ;;
        9)
            read -r -p 'Send a test through configured alert channels? Type SEND: ' answer || return
            [[ $answer == SEND ]] && interactive_sudo_run watch test-alert ;;
        0) return ;;
        *) printf 'Choose 0 through 9.\n' ;;
    esac
}
interactive_record_tools() {
    local choice before after directory output answer sign_key signers identity
    local -a options=()
    read -r -p '1) Recorded audits  2) Compare audits  3) Open recorded HTML  4) Export evidence  5) Verify evidence  6) Review packets  0) Back: ' choice || return
    [[ $choice == 0 ]] && return
    case $choice in
        1|2|3|4) interactive_state_choice || return ;;
    esac
    case $choice in
        1) interactive_state_run history --audits ;;
        2)
            read -r -p 'Before audit ID: ' before || return
            read -r -p 'After audit ID [latest]: ' after || return
            [[ -n $before ]] || return
            interactive_state_run compare "$before" "${after:-latest}" ;;
        3)
            output=$HOME/sentrybash-recorded-$(date -u +%Y%m%dT%H%M%SZ).html
            read -r -p "HTML report path [$output]: " answer || return
            output=${answer:-$output}
            [[ $output == /* ]] || { printf 'Use an absolute path.\n'; return; }
            [[ ${#INTERACTIVE_STATE_ARGS[@]} -gt 0 ]] || { printf 'Choose your personal state directory to open this report in a browser.\n'; return; }
            interactive_state_run report --html "$output"
            [[ -f $output ]] && interactive_open_html "$output" ;;
        4)
            read -r -p 'New evidence directory (absolute path): ' directory || return
            [[ -n $directory ]] || return
            read -r -p 'Before audit ID [none]: ' before || return
            read -r -p 'Signing key path [unsigned]: ' sign_key || return
            options=(evidence "$directory")
            [[ -z $before ]] || options+=(--before "$before")
            [[ -z $sign_key ]] || options+=(--sign-key "$sign_key")
            interactive_state_run "${options[@]}" ;;
        5)
            read -r -p 'Evidence directory to verify: ' directory || return
            [[ -n $directory ]] || return
            read -r -p 'Trusted allowed-signers file [checksum only]: ' signers || return
            options=(verify-evidence "$directory")
            if [[ -n $signers ]]; then
                read -r -p 'Signer identity: ' identity || return
                [[ -n $identity ]] || return
                options+=(--allowed-signers "$signers" --identity "$identity")
            fi
            interactive_run "${options[@]}" ;;
        6)
            read -r -p 'Host inventory file: ' directory || return
            read -r -p 'Packet directory: ' output || return
            [[ -n $directory && -n $output ]] || return
            read -r -p 'Trusted allowed-signers file [none]: ' signers || return
            options=(review --inventory "$directory" --packets "$output" --markdown)
            [[ -z $signers ]] || options+=(--allowed-signers "$signers" --host-identities)
            interactive_run "${options[@]}" ;;
        *) printf 'Choose 0 through 6.\n' ;;
    esac
}
interactive_waiver_tools() {
    local choice id reason date config
    local -a options=()
    read -r -p '1) List waivers  2) Add waiver  3) Remove waiver  0) Back: ' choice || return
    [[ $choice == 0 ]] && return
    read -r -p 'Private config directory [system default]: ' config || return
    [[ -z $config ]] || options=(--config-dir "$config")
    case $choice in
        1) if [[ -z $config ]]; then interactive_sudo_run waive list; else interactive_run waive list "${options[@]}"; fi ;;
        2)
            read -r -p 'Check ID: ' id || return
            read -r -p 'Reason: ' reason || return
            read -r -p 'Expiry date (YYYY-MM-DD): ' date || return
            [[ -n $id && -n $reason && -n $date ]] || return
            if [[ -z $config ]]; then interactive_sudo_run waive "$id" --reason "$reason" --until "$date"
            else interactive_run waive "$id" --reason "$reason" --until "$date" "${options[@]}"; fi ;;
        3)
            read -r -p 'Check ID: ' id || return
            [[ -n $id ]] || return
            if [[ -z $config ]]; then interactive_sudo_run waive "$id" --remove
            else interactive_run waive "$id" --remove "${options[@]}"; fi ;;
        *) printf 'Choose 0 through 3.\n' ;;
    esac
}
interactive_settings_tools() {
    local choice answer
    read -r -p '1) Preview/apply file fixes  2) Transaction history  3) Undo last change  4) SSH guard status  0) Back: ' choice || return
    case $choice in
        1) interactive_fix_settings || true ;;
        2) interactive_sudo_run history ;;
        3)
            read -r -p 'Undo the last recorded change? Type UNDO: ' answer || return
            [[ $answer == UNDO ]] && interactive_sudo_run undo --last ;;
        4) interactive_sudo_run ssh-guard status ;;
        0) return ;;
        *) printf 'Choose 0 through 4.\n' ;;
    esac
}
interactive_tools() {
    local choice
    read -r -p '1) Browse checks  2) Local monitoring  3) Audit records and evidence  4) Waivers  5) Settings and undo  0) Back: ' choice || return
    case $choice in
        1) interactive_checks ;;
        2) interactive_monitor_tools ;;
        3) interactive_record_tools ;;
        4) interactive_waiver_tools ;;
        5) interactive_settings_tools ;;
        0) return ;;
        *) printf 'Choose 0 through 5.\n' ;;
    esac
}
