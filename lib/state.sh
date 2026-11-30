# shellcheck shell=bash
# Private stores may be owned by root or the invoking user. Never follow links.
validate_directory_path() {
    local path=$1 logical resolved parent uid mode
    [[ $path == /* && $path != / && $path != *$'\n'* && $path != *$'\t'* ]] || die 'State/config directory must be an absolute non-root path without tabs/newlines'
    logical=$(realpath -ms -- "$path"); resolved=$(realpath -m -- "$path")
    [[ $logical == "$path" && $resolved == "$path" ]] || die 'State/config path must be normalized and contain no symlinks'
    parent=$path
    while [[ $parent != / ]]; do
        if [[ -e $parent ]]; then
            [[ -d $parent && ! -L $parent ]] || die 'State/config ancestor is not a real directory'
            read -r uid mode < <(stat -c '%u %a' -- "$parent")
            [[ $uid == 0 || $uid == "$EUID" ]] || die 'State/config ancestor has an untrusted owner'
            # Root-owned sticky directories permit private stores used by tests.
            if (( (8#$mode & 0022) != 0 )); then
                if [[ $uid != 0 ]] || (( (8#$mode & 01000) == 0 )); then die 'State/config ancestor is writable by other users'; fi
            fi
        fi
        parent=${parent%/*}; [[ -n $parent ]] || parent=/
    done
}
private_directory() {
    local path=$1 create=${2:-no} uid mode created=no
    validate_directory_path "$path"
    if [[ ! -e $path ]]; then
        [[ $create == yes ]] || return 1
        [[ -d ${path%/*} ]] || die 'Create the parent of the state/config directory first'
        if mkdir -m 700 -- "$path" 2>/dev/null; then created=yes; else [[ -d $path && ! -L $path ]] || die 'Cannot create private store'; fi
    fi
    read -r uid mode < <(stat -c '%u %a' -- "$path")
    if [[ $uid != "$EUID" && $uid != 0 ]] || (( (8#$mode & 0077) != 0 )); then die 'Private store must be owned by root/current user and mode 0700'; fi
    [[ -r $path && -x $path ]] || die 'Private store is not readable/searchable by current user'
    if [[ $created == yes ]]; then sync -- "$path" "${path%/*}" || die 'Cannot persist private directory'; fi
}
private_file() {
    local path=$1 uid mode
    [[ -f $path && ! -L $path ]] || die 'Private state entry is not a regular file'
    read -r uid mode < <(stat -c '%u %a' -- "$path")
    if [[ $uid != "$EUID" && $uid != 0 ]] || (( (8#$mode & 0077) != 0 )); then die 'Private state file has unsafe owner/permissions'; fi
    [[ $(stat -c %h -- "$path") == 1 ]] || die 'Refusing hard-linked private state file'
}
lock_store() {
    local path=$1
    need flock
    [[ ! -L $path/.lock ]] || die 'Refusing symlink lock'
    if [[ -e $path/.lock ]]; then private_file "$path/.lock"; fi
    exec {SB_LOCK_FD}>"$path/.lock"
    flock -w 10 "$SB_LOCK_FD" || die 'Another mutation holds the state lock'
}
unlock_store() { flock -u "$SB_LOCK_FD"; exec {SB_LOCK_FD}>&-; }
atomic_text() {
    local path=$1 content=$2 temp
    [[ ! -L $path && ! -d $path ]] || die 'Refusing non-regular state destination'
    temp=$(mktemp -- "${path}.tmp.XXXXXXXX") || die 'Cannot prepare state write'
    if printf '%s\n' "$content" > "$temp" && chmod 600 -- "$temp" && sync -- "$temp" && mv -f -- "$temp" "$path" && sync -- "${path%/*}"; then return 0; fi
    rm -f -- "$temp"; die 'Atomic state write failed'
}
known_check() {
    local file
    while IFS= read -r file; do
        load_check "$file"
        [[ $id != "$1" ]] || return 0
    done < <(check_files)
    return 1
}
waiver_read() {
    local entry=$1 extra
    private_file "$entry"
    IFS=$'\t' read -r WAIVER_UNTIL WAIVER_EXPIRY WAIVER_REASON extra < "$entry" || die 'Unreadable waiver'
    [[ $WAIVER_UNTIL =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ && $WAIVER_EXPIRY =~ ^[0-9]{1,12}$ && -n $WAIVER_REASON && -z $extra ]] || die 'Malformed waiver'
    [[ $(date -u -d "$WAIVER_UNTIL" +%F 2>/dev/null) == "$WAIVER_UNTIL" ]] || die 'Invalid waiver date'
    [[ $(date -u -d "$WAIVER_UNTIL 23:59:59" +%s) == "$WAIVER_EXPIRY" ]] || die 'Waiver date/expiry mismatch'
    WAIVER_REASON=$(printf '%s' "$WAIVER_REASON" | base64 --decode) || die 'Malformed waiver reason'
}
apply_waiver() {
    [[ $status != PASS ]] || return 0
    [[ -e $SB_CONFIG/waivers/$id || -L $SB_CONFIG/waivers/$id ]] || return 0
    private_directory "$SB_CONFIG" || return 0
    private_directory "$SB_CONFIG/waivers" || return 0
    waiver_read "$SB_CONFIG/waivers/$id"
    if (( $(now_epoch) <= WAIVER_EXPIRY )); then status=WAIVED; observed="waived until $WAIVER_UNTIL: $WAIVER_REASON"; fi
}
waive_command() {
    local wanted=${1:-} reason='' until='' remove=no
    [[ -n $wanted ]] || die 'waive requires a check ID or list'
    shift
    while (( $# )); do
        case $1 in
            --reason|--until|--config-dir)
                (( $# >= 2 )) && [[ -n $2 ]] || die "Missing value for $1"
                case $1 in --reason) reason=$2 ;; --until) until=$2 ;; --config-dir) SB_CONFIG=$2 ;; esac
                shift 2 ;;
            --remove) remove=yes; shift ;;
            *) die "Unknown waiver option: $1" ;;
        esac
    done
    if [[ $wanted == list ]]; then
        [[ ! -e $SB_CONFIG ]] || private_directory "$SB_CONFIG"
        [[ -d $SB_CONFIG/waivers ]] || { echo 'No waivers.'; return; }
        private_directory "$SB_CONFIG/waivers"
        local entry state
        for entry in "$SB_CONFIG"/waivers/SB-*; do
            [[ -e $entry || -L $entry ]] || continue
            waiver_read "$entry"; state=expired
            if (( $(now_epoch) <= WAIVER_EXPIRY )); then state=active; fi
            printf '%s %s until %s: ' "${entry##*/}" "$state" "$WAIVER_UNTIL"; text_safe "$WAIVER_REASON"; printf '\n'
        done
        return
    fi
    [[ $wanted =~ ^SB-[A-Z]+-[0-9]{3}$ ]] || die 'Invalid check ID'
    known_check "$wanted" || die "Unknown check ID: $wanted"
    if [[ $remove == no ]]; then
        [[ -n $reason && ${#reason} -le 2000 ]] || die 'Waiver requires a reason of 1..2000 bytes'
        [[ $until =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && [[ $(date -u -d "$until" +%F 2>/dev/null) == "$until" ]] || die 'Waiver requires a valid YYYY-MM-DD date'
        local expiry encoded
        expiry=$(date -u -d "$until 23:59:59" +%s)
        (( expiry >= $(now_epoch) )) || die 'Waiver expiry is in the past'
        encoded=$(printf '%s' "$reason" | base64 -w0)
    fi
    private_directory "$SB_CONFIG" yes
    private_directory "$SB_CONFIG/waivers" yes
    lock_store "$SB_CONFIG"
    if [[ $remove == yes ]]; then
        [[ ! -L $SB_CONFIG/waivers/$wanted ]] || die 'Refusing symlink waiver'
        rm -f -- "$SB_CONFIG/waivers/$wanted"
        printf 'Removed waiver: %s\n' "$wanted"
    else
        atomic_text "$SB_CONFIG/waivers/$wanted" "$until"$'\t'"$expiry"$'\t'"$encoded"
        printf 'Waived %s until %s (UTC end of day)\n' "$wanted" "$until"
    fi
    unlock_store
}
