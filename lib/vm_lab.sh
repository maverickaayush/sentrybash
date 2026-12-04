# shellcheck shell=bash
vm_lab_name() { printf 'sentrybash-vm-%02d' "$1"; }
vm_lab_running() {
    screen -ls 2>/dev/null | grep -Eq "[[:space:]][0-9]+\.$1[[:space:]]"
}
vm_lab_command() {
    local action=${1:-} image='' seed='' count=1 memory=1024 slot active=0 available port name
    local -a seed_drive=() acceleration=()
    [[ -n $action ]] || die 'Use vm-lab start|status|console|stop'
    shift
    need screen
    case $action in
        status)
            (( $# == 0 )) || die 'vm-lab status takes no arguments'
            for slot in {1..10}; do
                name=$(vm_lab_name "$slot")
                if vm_lab_running "$name"; then
                    printf '%2d  running  SSH 127.0.0.1:%d  console: screen -r %s\n' "$slot" "$((2299+slot))" "$name"
                    active=$((active+1))
                fi
            done
            printf '%d/10 managed VMs running\n' "$active" ;;
        console|stop)
            [[ $# == 1 && $1 =~ ^([1-9]|10)$ ]] || die "Use vm-lab $action INDEX (1..10)"
            slot=$1; name=$(vm_lab_name "$slot")
            vm_lab_running "$name" || die "VM $slot is not running"
            if [[ $action == console ]]; then
                [[ -t 0 && -t 1 ]] || die 'VM console requires a terminal'
                printf 'Detach with Ctrl-A then D.\n'
                screen -r "$name"
            else
                screen -S "$name" -X quit
                printf 'Stopped disposable VM %d\n' "$slot"
            fi ;;
        start)
            (( $# >= 1 )) || die 'Use vm-lab start IMAGE [--count 1..10] [--memory-mb N] [--seed ISO]'
            image=$1; shift
            while (( $# )); do
                [[ $# -ge 2 ]] || die "Missing value for $1"
                case $1 in
                    --count) count=$2 ;;
                    --memory-mb) memory=$2 ;;
                    --seed) seed=$2 ;;
                    *) die "Unknown VM option: $1" ;;
                esac
                shift 2
            done
            [[ $count =~ ^([1-9]|10)$ ]] || die 'VM count must be 1..10'
            [[ $memory =~ ^[1-9][0-9]{2,4}$ ]] && (( memory >= 512 && memory <= 8192 )) || die 'VM memory must be 512..8192 MiB'
            [[ $image == /* && -f $image && ! -L $image ]] || die 'Use an absolute regular VM image'
            [[ -z $seed || $seed == /* && -f $seed && ! -L $seed ]] || die 'Use an absolute regular cloud-init ISO'
            need qemu-system-x86_64
            [[ -e /dev/kvm ]] && acceleration=(-enable-kvm)
            if [[ -n $seed ]]; then seed_drive=(-drive "file=$seed,format=raw,if=virtio,readonly=on,force-share=on"); fi
            for slot in {1..10}; do
                if vm_lab_running "$(vm_lab_name "$slot")"; then active=$((active+1)); fi
            done
            (( active+count <= 10 )) || die 'At most ten managed VMs can run at once'
            available=$(awk '/^MemAvailable:/ {print int($2/1024)}' /proc/meminfo)
            (( available >= count*memory+512 )) || die 'Insufficient available RAM for these VMs plus 512 MiB headroom'
            printf 'Starting %d disposable VM(s); each uses %d MiB and discards disk changes on exit.\n' "$count" "$memory"
            for slot in {1..10}; do
                (( count > 0 )) || break
                name=$(vm_lab_name "$slot")
                vm_lab_running "$name" && continue
                port=$((2299+slot))
                screen -dmS "$name" qemu-system-x86_64 "${acceleration[@]}" -m "$memory" -smp 2 -snapshot -nographic \
                    -drive "file=$image,format=qcow2,if=virtio" "${seed_drive[@]}" \
                    -netdev "user,id=net0,hostfwd=tcp:127.0.0.1:$port-:22" -device virtio-net-pci,netdev=net0
                sleep 1
                vm_lab_running "$name" || die "VM $slot failed to start; check image and port $port"
                printf 'VM %d: SSH 127.0.0.1:%d; console: screen -r %s\n' "$slot" "$port" "$name"
                count=$((count-1))
            done ;;
        *) die 'Use vm-lab start|status|console|stop' ;;
    esac
}
