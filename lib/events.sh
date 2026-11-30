# shellcheck shell=bash
# A separate local anchor detects tail removal. Neither log nor local anchor can
# resist an attacker who can rewrite both; export anchors for stronger evidence.
events_verify() {
    local line prefix digest expected last='' seq=0 previous
    printf -v previous '%064d' 0
    EVENT_HASH=$previous; EVENT_SEQ=0
    if [[ ! -e $SB_STATE/events.jsonl ]]; then
        [[ ! -e $SB_STATE/events.anchor ]] || die 'Event anchor exists but event log is missing'
        return
    fi
    private_file "$SB_STATE/events.jsonl"
    local hash_re='^(.*),"hash":"([a-f0-9]{64})"\}$'
    local prefix_re='^\{"seq":([1-9][0-9]*),"time":([0-9]+),"prev":"([a-f0-9]{64})","message":".*"$'
    while IFS= read -r line || [[ -n $line ]]; do
        [[ $line =~ $hash_re ]] || die 'Malformed event log entry'
        prefix=${BASH_REMATCH[1]}; digest=${BASH_REMATCH[2]}
        [[ $prefix =~ $prefix_re ]] || die 'Malformed event fields'
        seq=$((seq+1))
        [[ ${BASH_REMATCH[1]} == "$seq" && ${BASH_REMATCH[3]} == "$previous" ]] || die 'Event sequence/hash link mismatch'
        expected=$(printf '%s' "$prefix" | sha256sum); expected=${expected%% *}
        [[ $digest == "$expected" ]] || die 'Event content hash mismatch'
        previous=$digest
    done < "$SB_STATE/events.jsonl"
    private_file "$SB_STATE/events.anchor"
    IFS= read -r last < "$SB_STATE/events.anchor" || die 'Empty event anchor'
    [[ $last == "$seq $previous" ]] || die 'Event anchor mismatch (tail removal or interrupted append)'
    EVENT_HASH=$previous; EVENT_SEQ=$seq
}
# shortcut: full verification is O(n) on each append; add verified checkpoints/rotation before long-running deployments.
event_append_locked() {
    local message=$1 prefix digest timestamp
    [[ ${#message} -le 4096 ]] || die 'Event message exceeds 4096 bytes'
    events_verify
    timestamp=$(now_epoch)
    prefix=$(printf '{"seq":%d,"time":%d,"prev":"%s","message":' "$((EVENT_SEQ+1))" "$timestamp" "$EVENT_HASH"; json_string "$message")
    digest=$(printf '%s' "$prefix" | sha256sum); digest=${digest%% *}
    [[ ! -L $SB_STATE/events.jsonl ]] || die 'Refusing symlink event log'
    printf '%s,"hash":"%s"}\n' "$prefix" "$digest" >> "$SB_STATE/events.jsonl"
    chmod 600 -- "$SB_STATE/events.jsonl"
    sync -- "$SB_STATE/events.jsonl" || die 'Cannot persist event entry'
    atomic_text "$SB_STATE/events.anchor" "$((EVENT_SEQ+1)) $digest"
}
events_command() {
    local action=${1:-} message=''
    [[ -n $action ]] || die 'events requires append, verify or show'; shift
    if [[ $action == append ]]; then (( $# > 0 )) || die 'events append requires a message'; message=$1; shift; fi
    while (( $# )); do
        [[ $1 == --state-dir && $# -ge 2 && -n $2 ]] || die 'Unknown events option'
        SB_STATE=$2; shift 2
    done
    case $action in
        append)
            private_directory "$SB_STATE" yes; lock_store "$SB_STATE"
            event_append_locked "$message"; unlock_store
            echo 'Event appended.' ;;
        verify|show)
            private_directory "$SB_STATE" || die 'No event store'
            # Readers lock the same existing lock inode without truncating it.
            if [[ -e $SB_STATE/.lock ]]; then private_file "$SB_STATE/.lock"; exec {SB_LOCK_FD}<"$SB_STATE/.lock"; flock -s -w 10 "$SB_LOCK_FD" || die 'Event store busy'; fi
            events_verify
            if [[ $action == show && -e $SB_STATE/events.jsonl ]]; then cat -- "$SB_STATE/events.jsonl"; else printf 'Verified %d event(s); anchor %s\n' "$EVENT_SEQ" "$EVENT_HASH"; fi ;;
        *) die 'Unknown events command' ;;
    esac
}
