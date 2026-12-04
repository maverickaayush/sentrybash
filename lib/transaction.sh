# shellcheck shell=bash
file_signature() {
    local path=$1 digest attrs parent
    parent=${path%/*}
    while [[ -n $parent && $parent != / ]]; do
        if [[ -d $parent && ! -x $parent ]]; then return 1; fi
        parent=${parent%/*}
    done
    [[ ! -L $path ]] || return 1
    if [[ ! -e $path ]]; then printf 'ABSENT'; return; fi
    [[ -f $path ]] || return 1
    digest=$(sha256sum < "$path") || return 1; digest=${digest%% *}
    attrs=$(stat -c '%u:%g:%a' -- "$path") || return 1
    printf '%s:%s' "$digest" "$attrs"
}
validate_target() {
    local path=$1 validation=${2:-write} resolved logical uid mode parent
    [[ $path == /* && $path != *$'\n'* && $path != *$'\t'* ]] || die 'Invalid transaction path'
    logical=$(realpath -ms -- "$path"); resolved=$(realpath -m -- "$path")
    [[ $path == "$logical" && $path == "$resolved" && ! -L $path ]] || die 'Refusing symlink or non-normalized transaction target'
    [[ $SB_ROOT == / || $path == "$SB_ROOT/"* ]] || die 'Transaction target escapes selected root'
    parent=${path%/*}
    [[ -d $parent ]] || die 'Transaction target parent does not exist'
    validate_directory_path "$parent"
    read -r uid mode < <(stat -c '%u %a' -- "$parent")
    [[ $uid == "$EUID" || ( $validation == preview && $uid == 0 ) ]] || die 'Transaction target parent must belong to current user (root on live hosts)'
    (( (8#$mode & 0022) == 0 )) || die 'Transaction target parent is writable by other users'
    if [[ -e $path ]]; then
        [[ -f $path && $(stat -c %h -- "$path") == 1 ]] || die 'Refusing non-regular or hard-linked target'
    fi
}
atomic_copy() {
    local source=$1 target=$2 temp
    temp=$(mktemp -- "${target}.sentrybash.XXXXXXXX") || return 1
    if cp -a -- "$source" "$temp" && sync -- "$temp" && mv -f -- "$temp" "$target" && sync -- "${target%/*}"; then return; fi
    rm -f -- "$temp"; return 1
}
transaction_begin() {
    private_directory "$SB_STATE" yes
    lock_store "$SB_STATE"
    private_directory "$SB_STATE/transactions" yes
    TX_DIR=$(mktemp -d -- "$SB_STATE/transactions/tx-$(date -u +%Y%m%dT%H%M%SZ)-XXXXXXXX") || die 'Cannot begin transaction'
    TX_ID=${TX_DIR##*/}
    mkdir -m 700 -- "$TX_DIR/entries"
    atomic_text "$TX_DIR/root" "$SB_ROOT"
    atomic_text "$TX_DIR/state" prepared
    atomic_text "$SB_STATE/last" "$TX_ID"
    atomic_text "$TX_DIR/created" "$(date -u +%FT%TZ)"
    TX_ACTIVE=yes
    # EXIT also catches validation failures; committed transactions are excluded.
    trap transaction_exit EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
}
transaction_exit() {
    local code=$?
    trap - EXIT INT TERM
    if [[ ${TX_ACTIVE:-no} == yes ]]; then
        (( code != 0 )) || code=2
        printf 'Transaction interrupted; attempting rollback: %s\n' "$TX_ID" >&2
        if (transaction_restore "$TX_DIR"); then
            if [[ ${TX_SSH_RELOAD:-no} == yes ]]; then ssh_guard_reload || printf 'SSH service reload needs attention after rollback\n' >&2; fi
        else printf 'Rollback needs attention: sentrybash undo %s --state-dir %s\n' "$TX_ID" "$SB_STATE" >&2; fi
    fi
    exit "$code"
}
transaction_apply_file() {
    local path=$1 content=$2 index=$3 mode=${4:-} entry before after current existing saved_path
    # This release plans one write per target; reject duplicates before mutation.
    for existing in "$TX_DIR"/entries/*; do
        [[ -f $existing/path ]] || continue
        private_file "$existing/path"; IFS= read -r saved_path < "$existing/path"
        [[ $saved_path != "$path" ]] || die 'Duplicate target in one transaction is not supported'
    done
    validate_target "$path"
    before=$(file_signature "$path") || die 'Cannot fingerprint original file'
    printf -v index '%06d' "$index"
    entry=$TX_DIR/entries/$index
    mkdir -m 700 -- "$entry"
    if [[ $before != ABSENT ]]; then
        cp -a -- "$path" "$entry/backup" || die 'Backup failed'
        [[ $(file_signature "$entry/backup") == "$before" ]] || die 'Original backup checksum or metadata mismatch'
    fi
    if [[ $before != ABSENT ]]; then
        cp -a -- "$entry/backup" "$entry/staged" || die 'Staging failed'
        if [[ -n $mode ]]; then chmod "$mode" -- "$entry/staged"; else
            chmod u+w -- "$entry/staged"
            printf '%s' "$content" > "$entry/staged"
            chmod --reference="$entry/backup" -- "$entry/staged"
        fi
    else printf '%s' "$content" > "$entry/staged"; chmod 644 -- "$entry/staged"; fi
    after=$(file_signature "$entry/staged") || die 'Cannot fingerprint staged file'
    atomic_text "$entry/path" "$path"
    atomic_text "$entry/before" "$before"
    atomic_text "$entry/after" "$after"
    # Flush backup data and directory entries before making the inverse ready.
    if [[ $before != ABSENT ]]; then sync -- "$entry/backup" || die 'Cannot persist original backup'; fi
    sync -- "$entry/staged" "$entry" "$TX_DIR/entries" "$SB_STATE/transactions" || die 'Cannot persist transaction preparation'
    atomic_text "$entry/ready" yes
    atomic_text "$TX_DIR/state" applying
    read_entry "$entry"
    current=$(file_signature "$path") || die 'Target changed type during apply'
    [[ $current == "$before" ]] || die 'Target changed while preparing transaction'
    atomic_copy "$entry/staged" "$path" || die 'File apply failed'
    [[ $(file_signature "$path") == "$after" ]] || die 'Post-apply checksum or metadata mismatch'
}
transaction_commit() {
    atomic_text "$TX_DIR/state" committed
    TX_ACTIVE=no
    trap - EXIT INT TERM
    unlock_store
    printf 'Committed transaction %s\n' "$TX_ID"
}
read_transaction() {
    local dir=$1
    private_directory "$dir"
    private_file "$dir/root"; private_file "$dir/state"
    IFS= read -r SB_ROOT < "$dir/root" || die 'Missing transaction root'
    [[ $SB_ROOT == /* && -d $SB_ROOT && $(realpath -e -- "$SB_ROOT") == "$SB_ROOT" ]] || die 'Transaction root moved or became a symlink'
    if [[ $SB_ROOT == / && $EUID != 0 ]]; then die 'Live host undo requires root'; fi
    private_directory "$dir/entries"
}
read_entry() {
    local entry=$1 field
    private_directory "$entry"
    for field in path before after ready; do private_file "$entry/$field"; done
    IFS= read -r ENTRY_PATH < "$entry/path" || die 'Missing transaction path'
    IFS= read -r ENTRY_BEFORE < "$entry/before" || die 'Missing before fingerprint'
    IFS= read -r ENTRY_AFTER < "$entry/after" || die 'Missing after fingerprint'
    [[ $ENTRY_BEFORE == ABSENT || $ENTRY_BEFORE =~ ^[a-f0-9]{64}:[0-9]+:[0-9]+:[0-7]+$ ]] || die 'Invalid before fingerprint'
    [[ $ENTRY_AFTER =~ ^[a-f0-9]{64}:[0-9]+:[0-9]+:[0-7]+$ ]] || die 'Invalid after fingerprint'
    validate_target "$ENTRY_PATH"
    if [[ $ENTRY_BEFORE != ABSENT ]]; then
        [[ ! -L $entry/backup && -f $entry/backup && $(file_signature "$entry/backup") == "$ENTRY_BEFORE" ]] || die 'Backup integrity check failed'
    fi
}
transaction_restore() {
    local dir=$1 entry current
    read_transaction "$dir"
    # Preflight every entry before undoing any; external edits remain untouched.
    for entry in "$dir"/entries/*; do
        [[ -d $entry ]] || continue
        if [[ ! -e $entry/ready ]]; then continue; fi
        read_entry "$entry"
        current=$(file_signature "$ENTRY_PATH") || die 'Cannot inspect undo target'
        if [[ $current != "$ENTRY_BEFORE" && $current != "$ENTRY_AFTER" ]]; then
            atomic_text "$dir/state" conflict
            die "Undo conflict; target changed outside this transaction: $ENTRY_PATH"
        fi
    done
    atomic_text "$dir/state" rolling-back
    local -a entries=("$dir"/entries/*)
    local i
    for ((i=${#entries[@]}-1;i>=0;i--)); do
        entry=${entries[i]}
        [[ -d $entry && -e $entry/ready ]] || continue
        read_entry "$entry"
        current=$(file_signature "$ENTRY_PATH") || die 'Cannot inspect undo target'
        if [[ $current == "$ENTRY_BEFORE" ]]; then sync -- "${ENTRY_PATH%/*}" || die 'Cannot persist restored directory'; continue; fi
        [[ $current == "$ENTRY_AFTER" ]] || die 'Concurrent edit detected during undo'
        if [[ $ENTRY_BEFORE == ABSENT ]]; then rm -- "$ENTRY_PATH"; sync -- "${ENTRY_PATH%/*}" || die 'Cannot persist file removal'; else atomic_copy "$entry/backup" "$ENTRY_PATH" || die 'Restore failed'; fi
        [[ $(file_signature "$ENTRY_PATH") == "$ENTRY_BEFORE" ]] || die 'Restored checksum or metadata mismatch'
    done
    atomic_text "$dir/state" reverted
}
resolve_transaction() {
    local wanted=$1 entry
    if [[ $wanted == --last ]]; then
        private_file "$SB_STATE/last"
        IFS= read -r wanted < "$SB_STATE/last" || die 'Missing last transaction ID'
    fi
    [[ $wanted =~ ^tx-[0-9]{8}T[0-9]{6}Z-[A-Za-z0-9]{8}$ ]] || die 'Invalid transaction ID'
    TX_DIR=$SB_STATE/transactions/$wanted
}
history_command() {
    if [[ ! -e $SB_STATE ]]; then echo 'No transactions.'; return; fi
    private_directory "$SB_STATE"
    [[ -d $SB_STATE/transactions ]] || { echo 'No transactions.'; return; }
    private_directory "$SB_STATE/transactions"
    local entry state created
    for entry in "$SB_STATE"/transactions/tx-*; do
        [[ -d $entry ]] || continue
        private_directory "$entry"; private_file "$entry/state"; private_file "$entry/created"
        IFS= read -r state < "$entry/state"; IFS= read -r created < "$entry/created"
        printf '%s ' "${entry##*/}"; text_safe "$state $created"; printf '\n'
    done
}
undo_command() {
    local wanted=$1 guarded=no
    private_directory "$SB_STATE" || die 'State directory missing'
    lock_store "$SB_STATE"
    private_directory "$SB_STATE/transactions" || die 'No transactions'
    resolve_transaction "$wanted"
    if [[ -e $TX_DIR/ssh-guard || -L $TX_DIR/ssh-guard ]]; then private_file "$TX_DIR/ssh-guard"; guarded=yes; fi
    transaction_restore "$TX_DIR"
    if [[ $guarded == yes ]]; then ssh_guard_reload; fi
    if [[ -e $(ssh_guard_marker) ]]; then
        ssh_guard_read
        if [[ $GUARD_TX == "${TX_DIR##*/}" ]]; then
            [[ $guarded == yes ]] || ssh_guard_reload
            unlink -- "$(ssh_guard_marker)"
            unlock_store
            ssh_guard_cleanup
            printf 'Reverted guarded SSH configuration and cancelled its timer\n'
            return
        fi
    fi
    printf 'Reverted transaction %s\n' "${TX_DIR##*/}"
    unlock_store
}
harden_command() {
    local profile=server only='' dry_run=no yes=no file answer path before temp index=0
    local id title category severity expected why remediation breaks reference risk fix_kind fix_path fix_content fix_mode status observed
    while (( $# )); do
        case $1 in
            --profile|--only|--root|--state-dir)
                (( $# >= 2 )) && [[ -n $2 ]] || die "Missing value for $1"
                case $1 in --profile) profile=$2 ;; --only) only=$2 ;; --root) [[ -d $2 ]] || die 'Root directory missing'; SB_ROOT=$(realpath -e -- "$2") ;; --state-dir) SB_STATE=$2 ;; esac
                shift 2 ;;
            --dry-run) dry_run=yes; shift ;;
            --yes) yes=yes; shift ;;
            *) die "Unknown harden option: $1" ;;
        esac
    done
    [[ $profile == server || $profile == lab ]] || die 'Profile must be server or lab'
    [[ -z $only || $only =~ ^SB-[A-Z]+-[0-9]{3}(,SB-[A-Z]+-[0-9]{3})*$ ]] || die 'Invalid --only list'
    if [[ -n $only ]]; then
        local wanted
        local -a selected
        IFS=, read -r -a selected <<< "$only"
        for wanted in "${selected[@]}"; do known_check "$wanted" || die "Unknown check: $wanted"; done
    fi
    [[ $dry_run == yes || $SB_ROOT != / || $EUID == 0 ]] || die 'Live host hardening requires root; use --dry-run to preview'
    local input_fd
    exec {input_fd}<&0
    local -a paths=() contents=() ids=() signatures=() modes=()
    while IFS= read -r file; do
        load_check "$file"
        [[ -z $only || ,$only, == *,$id,* ]] || continue
        if [[ $fix_kind != file && $fix_kind != mode ]]; then
            if [[ -n $only ]]; then printf 'MANUAL %s: %s\n' "$id" "$remediation"; fi
            continue
        fi
        status=UNKNOWN; observed='no evidence'; audit
        [[ $status == FAIL ]] || { printf 'SKIP %s: %s\n' "$id" "$status"; continue; }
        target_file "$fix_path" || die 'Fix path escapes selected root'
        # Keep the lexical path so validate_target can reject links inside the root too.
        path="${SB_ROOT%/}$fix_path"
        validate_target "$path" preview
        before=$(file_signature "$path") || die 'Cannot inspect proposed target'
        if [[ $fix_kind == mode ]]; then
            [[ -f $path && $(stat -c %u -- "$path") == 0 ]] || { printf 'SKIP %s: target missing or not root-owned\n' "$id"; continue; }
            [[ $fix_mode =~ ^(600|640|644)$ ]] || die 'Invalid bundled mode fix'
            local current_mode
            current_mode=$(stat -c %a -- "$path")
            printf -v fix_mode '%03o' "$((8#$current_mode & 8#$fix_mode))"
            if [[ $current_mode == "$fix_mode" ]]; then printf 'SKIP %s: mode already restricted\n' "$id"; continue; fi
            printf '%s mode %s -> %s\n' "$path" "$current_mode" "$fix_mode"
        else
        temp=$(mktemp) || die 'Cannot prepare diff'
        printf '%s' "$fix_content" > "$temp"
        if [[ -e $path ]]; then
            diff -u --label "$path (before)" --label "$path (proposed)" -- "$path" "$temp" || [[ $? == 1 ]] || { rm -f -- "$temp"; die 'Diff failed'; }
        else
            diff -u --label "$path (absent)" --label "$path (proposed)" -- /dev/null "$temp" || [[ $? == 1 ]] || { rm -f -- "$temp"; die 'Diff failed'; }
        fi
        rm -f -- "$temp"
        if [[ -e $path ]] && [[ $(cat -- "$path") == "${fix_content%$'\n'}" ]]; then printf 'SKIP %s: persistent content already configured\n' "$id"; continue; fi
        fi
        if [[ $dry_run == no ]]; then
            if [[ $risk != safe || $yes != yes ]]; then
                [[ -t $input_fd ]] || die 'Interactive confirmation required (safe fixes may use --yes)'
                printf 'Apply %s (%s)? [y/N] ' "$id" "$risk" >&2
                IFS= read -r -u "$input_fd" answer
                [[ $answer == y || $answer == Y ]] || continue
            fi
        fi
        paths+=("$path"); contents+=("$fix_content"); ids+=("$id"); signatures+=("$before"); modes+=("$fix_mode")
    done < <(check_files)
    exec {input_fd}<&-
    if (( ${#paths[@]} == 0 )); then echo 'No automatic file changes selected.'; return; fi
    if [[ $dry_run == yes ]]; then printf 'Dry-run: %d proposed file change(s); no settings or transaction state changed.\n' "${#paths[@]}"; return; fi
    transaction_begin
    for ((index=0;index<${#paths[@]};index++)); do
        [[ $(file_signature "${paths[index]}") == "${signatures[index]}" ]] || die 'Target changed since preview'
        transaction_apply_file "${paths[index]}" "${contents[index]}" "$((index+1))" "${modes[index]}"
    done
    transaction_commit
    echo 'Planned file changes committed. Use undo --last to restore their prior contents and permissions.'
}
