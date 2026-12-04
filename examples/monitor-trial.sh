#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
store=/var/lib/sentrybash/monitor-trials
(( EUID == 0 )) || { echo 'Run the monitor trial as root.' >&2; exit 2; }
action=${1:-}
case $action in
    start)
        [[ $# == 1 ]] || exit 2
        [[ -f /var/lib/sentrybash/baseline.current ]] || { echo 'Create a baseline first.' >&2; exit 2; }
        systemctl is-active --quiet sentrybash-watch.timer || { echo 'Enable the watch timer first.' >&2; exit 2; }
        mkdir -p -- "$store"
        dir=$(mktemp -d -- "$store/trial-$(date -u +%Y%m%dT%H%M%SZ)-XXXXXXXX")
        date -u +%s > "$dir/start"
        cat /proc/sys/kernel/random/boot_id > "$dir/boot-id"
        : > "$dir/events.tsv"
        printf 'Trial started: %s\n' "$dir"
        ;;
    mark)
        [[ $# == 3 && $3 =~ ^(cpu|memory|ssh)$ ]] || { echo 'Use mark TRIAL-DIR cpu|memory|ssh.' >&2; exit 2; }
        dir=$2
        [[ ${dir%/*} == "$store" && ${dir##*/} == trial-* && -d $dir && ! -L $dir && $(realpath -e -- "$dir") == "$dir" ]] || exit 2
        exec {lock_fd}>"$dir/.lock"
        flock "$lock_fd"
        printf '%s\t%s\n' "$(date -u +%s)" "$3" >> "$dir/events.tsv"
        ;;
    finalize)
        [[ $# == 2 ]] || exit 2
        dir=$2
        [[ ${dir%/*} == "$store" && ${dir##*/} == trial-* && -d $dir && ! -L $dir && $(realpath -e -- "$dir") == "$dir" ]] || exit 2
        temp=$(mktemp -- "$dir/.final-XXXXXXXX")
        "$0" report "$dir" > "$temp"
        mv -f -- "$temp" "$dir/final-report.txt"
        ;;
    report)
        [[ $# == 2 ]] || { echo 'Use report TRIAL-DIR.' >&2; exit 2; }
        dir=$2
        [[ ${dir%/*} == "$store" && ${dir##*/} == trial-* && -d $dir && ! -L $dir && $(realpath -e -- "$dir") == "$dir" ]] || exit 2
        IFS= read -r start < "$dir/start"
        [[ $start =~ ^[0-9]{10,12}$ ]] || exit 2
        end=$(date -u +%s)
        elapsed=$((end-start))
        since=$(date -u -d "@$start" '+%Y-%m-%d %H:%M:%S UTC')
        cpu_log=$(journalctl -u sentrybash-watch.service --since "$since" --no-pager -o cat) || { echo 'Cannot read systemd accounting records.' >&2; exit 2; }
        read -r cpu cpu_samples < <(printf '%s\n' "$cpu_log" |
            awk '{for(i=1;i<=NF;i++) if($i=="Consumed") {v=$(i+1); if(v~/ms$/) {sub(/ms$/,"",v); sum+=v/1000; n++} else if(v~/s$/) {sub(/s$/,"",v); sum+=v; n++}}} END {printf "%.3f %d\n",sum+0,n+0}')
        read -r runs anomalous < <(awk -F '\t' -v start="$start" '$1>=start {runs++; if($2=="high") bad++} END {print runs+0,bad+0}' /var/lib/sentrybash/watch-observations.tsv)
        printf 'Window: %d seconds; samples: %d; anomalous samples: %d\n' "$elapsed" "$runs" "$anomalous"
        if (( cpu_samples == 0 )); then printf 'systemd CPU overhead: unavailable (no accounted service run yet)\n'
        else awk -v cpu="$cpu" -v elapsed="$elapsed" -v n="$cpu_samples" 'BEGIN {printf "systemd CPU time: %.3f seconds across %d runs; average one-core overhead: %.3f%%\n", cpu, n, (elapsed>0?100*cpu/elapsed:0)}'; fi
        if [[ -s $dir/events.tsv ]]; then
            awk -F '\t' 'NR==FNR {n++; time[n]=$1; type[n]=$2; next}
                {for(i=1;i<=n;i++) if(!seen[i] && $1>=time[i] && $1<=time[i]+300 &&
                    ((type[i]=="cpu" && $3~/HIGH CPU usage/) ||
                     (type[i]=="memory" && $3~/HIGH memory usage/) ||
                     (type[i]=="ssh" && $3~/HIGH failed SSH logins/))) seen[i]=1}
                END {for(i=1;i<=n;i++) {total[type[i]]++; if(seen[i]) detected[type[i]]++}
                    for(i=1;i<=3;i++) {t=(i==1?"cpu":i==2?"memory":"ssh");
                        printf "%s events detected within five minutes: %d/%d\n",t,detected[t]+0,total[t]+0}}' \
                "$dir/events.tsv" /var/lib/sentrybash/watch-observations.tsv
        else printf 'No injected events marked.\n'; fi
        if [[ $(cat /proc/sys/kernel/random/boot_id) != "$(cat "$dir/boot-id")" ]]; then printf 'VM rebooted during the trial.\n'; fi
        if (( elapsed < 86400 )); then printf '24-hour acceptance window is still in progress.\n'; fi
        ;;
    *) echo 'Use start | mark TRIAL-DIR cpu|memory|ssh | report TRIAL-DIR | finalize TRIAL-DIR.' >&2; exit 2 ;;
esac
