# shellcheck shell=bash
resource_collect() {
    RESOURCE_HIGH=0
    local line used inodes total idle next_total next_idle delta busy available memory
    live_only || return 0
    line=$(probe_exec df -P / | awk 'NR==2 {print $5}') || die 'Disk probe unavailable'
    used=${line%%%}
    if [[ ! $used =~ ^[0-9]{1,3}$ ]] || (( used > 100 )); then die 'Invalid disk probe evidence'; fi
    if (( used >= 90 )); then printf 'HIGH root filesystem usage %s%%\n' "$used"; RESOURCE_HIGH=$((RESOURCE_HIGH+1)); fi
    line=$(probe_exec df -Pi / | awk 'NR==2 {print $5}') || die 'Inode probe unavailable'
    inodes=${line%%%}
    if [[ ! $inodes =~ ^[0-9]{1,3}$ ]] || (( inodes > 100 )); then die 'Invalid inode probe evidence'; fi
    if (( inodes >= 90 )); then printf 'HIGH root filesystem inode usage %s%%\n' "$inodes"; RESOURCE_HIGH=$((RESOURCE_HIGH+1)); fi
    if [[ -r /proc/meminfo ]]; then
        read -r total available < <(awk '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2} END {print t+0, a+0}' /proc/meminfo)
        if (( total > 0 && available <= total )); then
            memory=$((100*(total-available)/total))
            if (( memory >= 90 )); then printf 'HIGH memory usage %s%%\n' "$memory"; RESOURCE_HIGH=$((RESOURCE_HIGH+1)); fi
        fi
    fi
    if [[ -r /proc/stat ]]; then
        read -r total idle < <(awk '$1=="cpu" {idle=$5+$6; for(i=2;i<=NF;i++) total+=$i; print total,idle; exit}' /proc/stat)
        sleep 1
        read -r next_total next_idle < <(awk '$1=="cpu" {idle=$5+$6; for(i=2;i<=NF;i++) total+=$i; print total,idle; exit}' /proc/stat)
        delta=$((next_total-total))
        if (( delta > 0 )); then
            busy=$((100*(delta-(next_idle-idle))/delta))
            if (( busy >= 90 )); then printf 'HIGH CPU usage %s%%\n' "$busy"; RESOURCE_HIGH=$((RESOURCE_HIGH+1)); fi
        fi
    fi
}
ssh_failure_collect() {
    local lines='' stamp pattern='' i count
    live_only || return 0
    if command -v journalctl >/dev/null && lines=$(probe_exec journalctl --no-pager -q --since '-5 minutes' -u ssh.service -u sshd.service -o cat 2>/dev/null); then :
    elif [[ -f /var/log/auth.log && -r /var/log/auth.log ]]; then
        for ((i=0;i<6;i++)); do
            stamp=$(date -d "-$i minutes" '+%b %e %H:%M')
            pattern+="|$stamp"
        done
        lines=$(tail -n 2000 /var/log/auth.log | awk -v list="${pattern#|}" 'BEGIN {n=split(list,a,"|")} {for(i=1;i<=n;i++) if(index($0,a[i])==1) {print; break}}')
    else
        printf 'UNKNOWN failed SSH login evidence unavailable\n'
        return
    fi
    count=$(printf '%s\n' "$lines" | grep -Eic 'Failed password|Invalid user|authentication failure' || true)
    if (( count >= 5 )); then printf 'HIGH failed SSH logins %d in five minutes\n' "$count"; fi
}
