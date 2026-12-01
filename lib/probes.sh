# shellcheck shell=bash
ssh_setting() {
    local key=$1 wanted=$2 mode=${3:-exact} value
    live_only || return 0
    if ! command -v sshd >/dev/null; then unknown 'sshd not installed or not on PATH'; return; fi
    if [[ ${SSH_PROBED:-no} != yes ]]; then
        SSH_PROBED=yes; SSH_PROBE_OK=no
        if SSH_EFFECTIVE=$(probe_exec sshd -T 2>/dev/null); then SSH_PROBE_OK=yes; fi
    fi
    [[ $SSH_PROBE_OK == yes ]] || { unknown 'sshd -T unavailable or timed out; inspect permissions/configuration'; return; }
    value=$(awk -v k="$key" '$1==k {print $2; exit}' <<< "$SSH_EFFECTIVE")
    [[ -n $value ]] || { unknown "$key not returned by sshd -T"; return; }
    if [[ $mode == maximum ]]; then
        if [[ $value =~ ^[0-9]{1,9}$ ]] && (( 10#$value > 0 && 10#$value <= wanted )); then pass "$key=$value (global configuration)"; else fail "$key=$value"; fi
    elif [[ $value == "$wanted" ]]; then pass "$key=$value (global configuration)"; else fail "$key=$value"; fi
}
account_check() {
    local kind=$1 result
    local path=/etc/passwd
    [[ $kind != empty_hash && $kind != ageing ]] || path=/etc/shadow
    if ! target_file "$path" || [[ ! -f $TARGET || ! -r $TARGET ]]; then unknown 'account database unavailable'; return; fi
    if [[ $path == /etc/passwd ]]; then
        if ! awk -F: 'NF!=7 || $1=="" || $3!~/^[0-9]+$/ || $4!~/^[0-9]+$/ || $3+0>4294967294 || $4+0>4294967294 {bad=1} END {exit (NR==0 || bad)}' "$TARGET"; then unknown 'malformed or empty local passwd database'; return; fi
    else
        if ! awk -F: 'NF!=9 || $1=="" {bad=1} END {exit (NR==0 || bad)}' "$TARGET"; then unknown 'malformed or empty local shadow database'; return; fi
    fi
    case $kind in
        uid0) result=$(awk -F: '$3+0==0 {n++; if ($1=="root") r++} END {print (n==1 && r==1)?0:1}' "$TARGET") ;;
        empty_hash) result=$(awk -F: '$2=="" {n++} END {print n+0}' "$TARGET") ;;
        duplicate_uid) result=$(awk -F: 'seen[$3+0]++ {n++} END {print n+0}' "$TARGET") ;;
        ageing) result=$(awk -F: '$2 !~ /^[!*]/ {if ($5 !~ /^[0-9]+$/ || $5<1 || $5>365) n++} END {print n+0}' "$TARGET") ;;
        *) die 'Invalid account probe' ;;
    esac
    if [[ $result == 0 ]]; then pass 'no violations in local account database'; else fail "$result local account policy violation(s); account names and hashes withheld"; fi
}
service_absent() {
    local unit=$1 output
    live_only || return 0
    if ! command -v systemctl >/dev/null || ! output=$(probe_exec systemctl show "$unit" --property=LoadState --property=ActiveState --property=UnitFileState 2>/dev/null); then unknown 'service manager unavailable'; return; fi
    local load active enabled
    load=$(awk -F= '$1=="LoadState" {print $2}' <<< "$output")
    active=$(awk -F= '$1=="ActiveState" {print $2}' <<< "$output")
    enabled=$(awk -F= '$1=="UnitFileState" {print $2}' <<< "$output")
    if [[ $load == not-found ]]; then pass "$unit not installed"; return; fi
    if [[ $load != loaded || -z $active || -z $enabled ]]; then unknown 'incomplete service manager evidence'; return; fi
    if [[ $active == active || $active == activating || $active == reloading || $enabled == enabled* || $enabled == static ]]; then
        fail "$unit active, enabled or activatable; inspect socket activation"
    elif [[ ( $active == inactive || $active == failed ) && ( $enabled == disabled || $enabled == masked ) ]]; then
        pass "$unit inactive and not enabled"
    else unknown "$unit activation/alias policy requires review"; fi
}
firewall_probe() {
    local kind=$1 rules backend='' ufw_state
    live_only || return 0
    if command -v ufw >/dev/null && ufw_state=$(probe_exec ufw status verbose 2>/dev/null) && [[ $ufw_state == *'Status: active'* ]]; then
        backend=ufw; rules=$ufw_state
    elif command -v nft >/dev/null && rules=$(probe_exec nft list ruleset 2>/dev/null) && grep -Eq 'type[[:space:]]+filter[[:space:]]+hook[[:space:]]+input' <<< "$rules"; then
        backend=nft
    elif command -v iptables >/dev/null && rules=$(probe_exec iptables -S INPUT 2>/dev/null) && [[ -n $rules ]]; then
        backend=iptables
    fi
    [[ -n $backend ]] || { unknown 'No readable active ufw, nftables or iptables input policy'; return; }
    case $kind in
        active) pass "$backend inbound filtering is active; verify rule efficacy" ;;
        policy)
            case $backend in
                ufw) if grep -Eq '^Default: (deny|reject) \(incoming\)' <<< "$rules"; then pass 'ufw denies incoming traffic by default'; else fail 'ufw default incoming policy is not deny/reject'; fi ;;
                nft) if grep -Eq 'hook input[^;]*;[^}]*policy (drop|reject)' <<< "$rules"; then unknown 'nftables drop policy found; inspect other chains and ordering'; else fail 'no default-drop input declaration found'; fi ;;
                iptables) if grep -Eq '^-P INPUT (DROP|REJECT)$' <<< "$rules"; then unknown 'iptables input default drop found; inspect other tables and IPv6'; else fail 'iptables input default policy allows traffic'; fi ;;
            esac ;;
        ipv6) unknown "$backend IPv6 coverage requires rule and interface review" ;;
        ssh) unknown "$backend SSH reconnect safety requires a guarded integration test" ;;
    esac
}
cron_policy() {
    local kind=$1 path attrs bad=0 found=0
    case $kind in
        crontab) check_file_policy /etc/crontab 644 ;;
        directories)
            for path in /etc/cron.d /etc/cron.hourly /etc/cron.daily /etc/cron.weekly /etc/cron.monthly; do
                check_file_policy "$path" 755 directory
                [[ $status != UNKNOWN ]] || return 0
                [[ $status == PASS ]] || bad=$((bad+1))
            done
            if (( bad == 0 )); then pass 'cron directories root-owned and not group/world writable'; else fail "$bad cron directories violate policy"; fi ;;
        allow)
            if ! target_file /etc/cron.allow || [[ ! -e $TARGET ]]; then unknown 'cron.allow absent; inspect distribution access policy and cron.deny'; return; fi
            file_policy "$TARGET" 640 ;;
        jobs)
            if ! target_file /etc/cron.d || [[ ! -d $TARGET || ! -r $TARGET || ! -x $TARGET ]]; then unknown 'cron.d unavailable'; return; fi
            while IFS= read -r -d '' path; do
                found=$((found+1))
                file_policy "$path" 644
                if [[ $status == UNKNOWN ]]; then return 0; fi
                [[ $status == PASS ]] || bad=$((bad+1))
            done < <(find "$TARGET" -maxdepth 1 -type f -print0 2>/dev/null)
            if (( bad == 0 )); then pass "$found cron.d files inspected; referenced executables need manual review"; else fail "$bad cron.d files violate ownership/permission policy"; fi ;;
    esac
}
config_value() {
    # Conservative for unparsed includes: only inspect simple key=value files.
    local path=$1 key=$2
    target_file "$path" && [[ -f $TARGET && -r $TARGET ]] || return 1
    awk -F= -v k="$key" '/^[[:space:]]*[#;]/ {next} {a=$1; gsub(/^[[:space:]]+|[[:space:]]+$/, "", a); if(a==k){v=$2; gsub(/^[[:space:]]+|[[:space:]]+$/, "", v)}} END {if(v!="") print v; else exit 1}' "$TARGET"
}
log_probe() {
    local kind=$1 value
    case $kind in
        available)
            live_only || return 0
            if command -v journalctl >/dev/null && probe_exec journalctl --no-pager -n 1 -q 2>/dev/null | grep -q .; then pass 'at least one journal event is readable'; else unknown 'journal has no readable events'; fi ;;
        persistent)
            if target_file /var/log/journal && [[ -d $TARGET ]]; then pass 'persistent journal directory exists; storage limits still require review'; else fail 'persistent journal directory absent'; fi ;;
        permissions) check_file_policy /var/log 755 directory ;;
        append)
            if ! target_file /var/log/auth.log || [[ ! -f $TARGET ]]; then unknown 'auth.log unavailable; inspect the active log backend'; return; fi
            if ! command -v lsattr >/dev/null || ! value=$(probe_exec lsattr -d -- "$TARGET" 2>/dev/null); then unknown 'append-only attribute unavailable'; return; fi
            value=${value%% *}
            if [[ $value == *a* ]]; then pass 'auth.log has append-only attribute'; else fail 'auth.log lacks append-only attribute'; fi ;;
        retention)
            if value=$(config_value /etc/systemd/journald.conf MaxRetentionSec); then unknown "configured MaxRetentionSec=$value; drop-ins, size limits and actual retention need review"; else unknown 'no verified 180-day retention policy; inspect journald/rsyslog/rotation and storage'; fi ;;
    esac
}
time_probe() {
    local kind=$1 value
    live_only || return 0
    case $kind in
        enabled|sync)
            command -v timedatectl >/dev/null || { unknown 'timedatectl unavailable'; return; }
            local property=NTP
            [[ $kind != sync ]] || property=NTPSynchronized
            if ! value=$(probe_exec timedatectl show --property="$property" --value 2>/dev/null); then unknown 'time service manager unavailable'; return; fi
            if [[ $value == yes ]]; then pass "$property=yes"; elif [[ $value == no ]]; then fail "$property=no"; else unknown "$property unavailable"; fi ;;
        source) unknown 'verify effective chrony/ntpd/timesyncd source and reachability manually' ;;
        provenance) unknown 'NIC/NPL traceability cannot be established from a configured hostname alone' ;;
    esac
}
patch_probe() {
    local kind=$1 value age newest now
    case $kind in
        automatic)
            if ! target_file /etc/apt/apt.conf.d/20auto-upgrades || [[ ! -f $TARGET || ! -r $TARGET ]]; then unknown 'APT automatic update policy unavailable'; return; fi
            if grep -Eq '^[[:space:]]*APT::Periodic::Unattended-Upgrade[[:space:]]+"1"[[:space:]]*;' "$TARGET"; then unknown 'unattended upgrades configured here; effective APT policy and security origins require review'; else fail 'unattended upgrades not enabled in 20auto-upgrades'; fi ;;
        timer)
            live_only || return 0
            if ! command -v systemctl >/dev/null || ! value=$(probe_exec systemctl show apt-daily-upgrade.timer --property=ActiveState --value 2>/dev/null); then unknown 'APT upgrade timer unavailable'; return; fi
            if [[ $value == active ]]; then pass 'apt-daily-upgrade.timer active'; elif [[ -n $value ]]; then fail 'apt-daily-upgrade.timer inactive'; else unknown 'APT upgrade timer state unavailable'; fi ;;
        freshness)
            if ! target_file /var/lib/apt/lists || [[ ! -r $TARGET || ! -x $TARGET ]]; then unknown 'APT package lists unavailable'; return; fi
            newest=$(find "$TARGET" -maxdepth 1 -type f -name '*InRelease' -printf '%T@\n' 2>/dev/null | sort -nr | head -n 1)
            newest=${newest%%.*}
            if [[ ! $newest =~ ^[0-9]+$ ]]; then unknown 'no InRelease metadata timestamp found'; return; fi
            now=$(now_epoch); age=$((now-newest))
            if (( age < 0 )); then unknown 'metadata timestamp is in the future'; elif (( age <= 604800 )); then pass 'repository metadata updated within 7 days; not proof patches are installed'; else fail 'repository metadata older than 7 days'; fi ;;
        reboot)
            if ! target_file /var/run/reboot-required; then unknown 'reboot marker escapes selected root'; return; fi
            if [[ -e $TARGET ]]; then fail 'distribution reboot-required marker exists'; else pass 'no distribution reboot-required marker'; fi ;;
    esac
}

mount_option() {
    local path=$1 option=$2 flags
    live_only || return 0
    if [[ ${MOUNT_PATH:-} != "$path" ]]; then
        MOUNT_PATH=$path
        MOUNT_FLAGS=''
        if [[ -d $path ]]; then
            MOUNT_FLAGS=$(probe_exec findmnt --noheadings --output VFS-OPTIONS --target "$path" 2>/dev/null) || MOUNT_FLAGS=''
        fi
    fi
    flags=$MOUNT_FLAGS
    if [[ -z $flags ]]; then unknown "Cannot read the active mount options for $path"; return; fi
    # Require one comma-delimited mount record with an explicit access mode.
    if [[ ! $flags =~ ^[a-zA-Z0-9_=.-]+(,[a-zA-Z0-9_=.-]+)*$ || ! ,$flags, =~ ,(ro|rw), ]]; then
        unknown "Incomplete mount evidence for $path"; return
    fi
    if [[ ,$flags, == *",$option,"* ]]; then
        pass "Active mount covering $path has $option"
    else
        fail "Active mount covering $path lacks $option"
    fi
}
