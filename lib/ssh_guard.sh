# shellcheck shell=bash
ssh_guard_marker() { printf '%s/ssh-guard-pending' "$SB_STATE"; }
ssh_guard_read() {
    local extra marker
    marker=$(ssh_guard_marker)
    private_file "$marker"
    IFS=$'\t' read -r GUARD_TX GUARD_USER GUARD_SESSION GUARD_DEADLINE extra < "$marker" || die 'Cannot read SSH guard'
    [[ $GUARD_TX =~ ^tx-[0-9]{8}T[0-9]{6}Z-[A-Za-z0-9]{8}$ &&
       $GUARD_USER =~ ^[a-zA-Z_][a-zA-Z0-9_.-]{0,31}$ &&
       $GUARD_SESSION =~ ^[A-Za-z0-9+/=]+$ &&
       $GUARD_DEADLINE =~ ^[0-9]{10,12}$ && -z $extra ]] || die 'Malformed SSH guard'
}
ssh_guard_reload() {
    need sshd; need systemctl
    sshd -t || die 'Restored SSH configuration is invalid'
    if systemctl is-active --quiet ssh.service; then systemctl reload ssh.service || die 'Could not reload restored SSH service'
    elif systemctl is-active --quiet sshd.service; then systemctl reload sshd.service || die 'Could not reload restored SSH service'
    fi
}
ssh_guard_cleanup() {
    systemctl disable --now sentrybash-ssh-guard.timer >/dev/null 2>&1 || true
    if [[ -f /etc/systemd/system/sentrybash-ssh-guard.timer && ! -L /etc/systemd/system/sentrybash-ssh-guard.timer ]]; then
        unlink -- /etc/systemd/system/sentrybash-ssh-guard.timer
    fi
    systemctl disable sentrybash-ssh-guard-recover.service >/dev/null 2>&1 || true
    systemctl daemon-reload || die 'Could not reload systemd units after guard cleanup'
}
ssh_guard_expire() {
    local boot=${1:-no} marker
    (( EUID == 0 )) || die 'SSH guard expiry requires root'
    marker=$(ssh_guard_marker)
    [[ -e $marker || -L $marker ]] || return 0
    private_directory "$SB_STATE"
    lock_store "$SB_STATE"
    ssh_guard_read
    if [[ $boot != yes ]] && (( $(date -u +%s) < GUARD_DEADLINE )); then
        unlock_store; die 'SSH guard has not reached its deadline; retry later'
    fi
    resolve_transaction "$GUARD_TX"
    transaction_restore "$TX_DIR"
    ssh_guard_reload
    unlink -- "$marker"
    unlock_store
    ssh_guard_cleanup
    printf 'SSH guard reverted transaction %s\n' "$GUARD_TX"
}
ssh_guard_confirm() {
    local marker original
    (( EUID == 0 )) || die 'SSH guard confirmation requires root'
    [[ -n ${SSH_CONNECTION:-} && -n ${SUDO_USER:-} ]] || die 'Confirm from a new SSH session with SSH_CONNECTION preserved through sudo'
    marker=$(ssh_guard_marker)
    private_directory "$SB_STATE" || die 'No pending SSH guard'
    lock_store "$SB_STATE"
    ssh_guard_read
    [[ $SUDO_USER == "$GUARD_USER" ]] || die 'Confirm as the account that applied the change'
    original=$(printf '%s' "$GUARD_SESSION" | base64 --decode) || die 'Malformed original SSH session'
    [[ $SSH_CONNECTION != "$original" ]] || die 'Confirmation requires a distinct new SSH connection'
    (( $(date -u +%s) < GUARD_DEADLINE )) || die 'Confirmation deadline expired; wait for rollback'
    unlink -- "$marker"
    unlock_store
    ssh_guard_cleanup
    printf 'Confirmed SSH transaction %s from a new connection\n' "$GUARD_TX"
}
ssh_guard_apply() {
    local seconds=$1 admin=$2 connection=$3 target=/etc/ssh/sshd_config.d/00-sentrybash-password-auth.conf
    local marker deadline calendar content=$'PasswordAuthentication no\n'
    (( EUID == 0 )) || die 'SSH guard apply requires root'
    [[ $SB_ENTRY == /usr/bin/sentrybash ]] || die 'Install the SentryBash package before guarded SSH changes'
    [[ $admin =~ ^[a-zA-Z_][a-zA-Z0-9_.-]{0,31}$ && -n $connection ]] || die 'Apply from an authenticated SSH session through sudo'
    local home uid
    home=$(getent passwd "$admin" | cut -d: -f6)
    uid=$(id -u "$admin") || die 'Unknown administrator account'
    [[ $home == /* && -s $home/.ssh/authorized_keys && -r $home/.ssh/authorized_keys ]] || die 'Administrator has no readable authorized key file'
    [[ $(stat -c %u -- "$home/.ssh/authorized_keys") == "$uid" ]] || die 'Authorized keys owner mismatch'
    need sshd; need systemctl
    [[ -d /etc/ssh/sshd_config.d && ! -e $target && ! -L $target ]] || die 'SSH guard drop-in already exists or is unavailable'
    [[ -f /usr/lib/systemd/system/sentrybash-ssh-guard.service &&
       -f /usr/lib/systemd/system/sentrybash-ssh-guard-recover.service ]] || die 'SSH guard service units are not installed'
    sshd -t || die 'Existing SSH configuration is invalid'
    private_directory "$SB_STATE" yes
    marker=$(ssh_guard_marker)
    [[ ! -e $marker && ! -L $marker && ! -e /etc/systemd/system/sentrybash-ssh-guard.timer ]] || die 'Another SSH guard is pending'
    transaction_begin
    atomic_text "$TX_DIR/ssh-guard" "$admin"
    deadline=$(($(date -u +%s)+seconds))
    calendar=$(date -u -d "@$deadline" '+%Y-%m-%d %H:%M:%S UTC')
    atomic_text "$marker" "$TX_ID"$'\t'"$admin"$'\t'"$(printf '%s' "$connection" | base64 -w0)"$'\t'"$deadline"
    atomic_text /etc/systemd/system/sentrybash-ssh-guard.timer "[Unit]
Description=Revert unconfirmed SentryBash SSH change
[Timer]
OnCalendar=$calendar
Persistent=true
Unit=sentrybash-ssh-guard.service
[Install]
WantedBy=timers.target"
    systemctl daemon-reload || die 'Could not register SSH rollback timer'
    systemctl enable sentrybash-ssh-guard-recover.service >/dev/null || die 'Could not arm reboot recovery'
    systemctl enable --now sentrybash-ssh-guard.timer >/dev/null || die 'Could not arm timed rollback'
    systemctl is-active --quiet sentrybash-ssh-guard.timer || die 'SSH rollback timer did not start'
    transaction_apply_file "$target" "$content" 1
    TX_SSH_RELOAD=yes
    sshd -t || die 'Proposed SSH configuration failed sshd -t'
    local client source_port server server_port effective
    read -r client source_port server server_port <<< "$connection"
    [[ $client =~ ^[0-9a-fA-F:.]+$ && $server =~ ^[0-9a-fA-F:.]+$ &&
       $source_port =~ ^[0-9]{1,5}$ && $server_port =~ ^[0-9]{1,5}$ ]] || die 'Invalid SSH connection evidence'
    effective=$(sshd -T -C "user=$admin,addr=$client,host=$client,laddr=$server,lport=$server_port") || die 'Cannot verify effective SSH policy'
    [[ $effective == *$'passwordauthentication no'* ]] || die 'Proposed drop-in did not disable password login for this connection'
    if systemctl is-active --quiet ssh.service; then systemctl reload ssh.service || die 'SSH reload failed'
    elif systemctl is-active --quiet sshd.service; then systemctl reload sshd.service || die 'SSH reload failed'
    else die 'SSH service is not active'; fi
    transaction_commit
    printf 'Auto-revert is armed for %d seconds. Open a fresh SSH connection, then run sudo --preserve-env=SSH_CONNECTION sentrybash ssh-guard confirm.\n' "$seconds"
}
ssh_guard_command() {
    local action=${1:-} verified=no console=no seconds=120
    [[ -n $action ]] || die 'Use ssh-guard preview|apply|confirm|status'; shift
    while (( $# )); do
        case $1 in
            --key-verified) verified=yes; shift ;;
            --console-ready) console=yes; shift ;;
            --seconds) (( $# >= 2 )) && [[ $2 =~ ^[0-9]{2,3}$ ]] || die 'Invalid guard seconds'; seconds=$2; shift 2 ;;
            --boot) [[ $action == expire ]] || die '--boot is for expiry service only'; console=yes; shift ;;
            *) die "Unknown SSH guard option: $1" ;;
        esac
    done
    case $action in
        preview)
            printf 'Proposed file: /etc/ssh/sshd_config.d/00-sentrybash-password-auth.conf\n'
            diff -u --label '(absent)' --label '(proposed)' /dev/null <(printf 'PasswordAuthentication no\n') || [[ $? == 1 ]] ;;
        status)
            if [[ -e $(ssh_guard_marker) ]]; then ssh_guard_read; printf 'Pending transaction %s; deadline %s UTC\n' "$GUARD_TX" "$(date -u -d "@$GUARD_DEADLINE" +%FT%TZ)"
            else printf 'No pending SSH guard\n'; fi ;;
        apply)
            (( seconds >= 15 && seconds <= 600 )) || die 'Guard seconds must be 15..600'
            [[ $verified == yes && $console == yes ]] || die 'Verify a fresh key login and independent console recovery, then use --key-verified --console-ready'
            ssh_guard_apply "$seconds" "${SUDO_USER:-}" "${SSH_CONNECTION:-}" ;;
        confirm) ssh_guard_confirm ;;
        expire) [[ $console == yes ]] && ssh_guard_expire yes || ssh_guard_expire no ;;
        *) die 'Use ssh-guard preview|apply|confirm|status' ;;
    esac
}
