# shellcheck shell=bash
VERSION=0.8.0
# State/config paths are data; configuration is never executed as shell code.
SB_ROOT=/
SB_STATE=/var/lib/sentrybash
SB_CONFIG=/etc/sentrybash
SB_NOW=''
die() { printf 'sentrybash: %s\n' "$*" >&2; exit 2; }
need() { command -v "$1" >/dev/null 2>&1 || die "Required utility missing: $1"; }
json_string() {
    # Emit ASCII JSON, retaining valid Unicode and escaping arbitrary input bytes.
    local LC_ALL=C.UTF-8
    local s=$1 c i code high low
    printf '"'
    for ((i=0; i<${#s}; i++)); do
        c=${s:i:1}
        printf -v code '%d' "'$c"
        case $c in
            '"') printf '\\"' ;; "\\") printf '\134\134' ;;
            *)
                if (( code < 32 || code >= 127 )); then
                    if (( code > 65535 )); then
                        high=$((0xd800 + ((code-0x10000)>>10))); low=$((0xdc00 + ((code-0x10000)&0x3ff)))
                        printf '\\u%04x\\u%04x' "$high" "$low"
                    else printf '\\u%04x' "$code"; fi
                else printf '%s' "$c"; fi ;;
        esac
    done
    printf '"'
}
text_safe() { printf '%s' "$1" | tr '\000-\037\177' '?'; }
xml_string() {
    local LC_ALL=C.UTF-8
    local s=$1 c i code
    for ((i=0;i<${#s};i++)); do
        c=${s:i:1}; printf -v code '%d' "'$c"
        case $c in
            '&') printf '&amp;' ;; '<') printf '&lt;' ;; '>') printf '&gt;' ;;
            '"') printf '&quot;' ;; "'") printf '&apos;' ;;
            *) if (( code < 32 || code == 127 )); then printf '?'
               elif (( code >= 0xd800 && code <= 0xdfff || code == 0xfffe || code == 0xffff || code > 0x10ffff )); then printf '&#65533;'
               elif (( code > 126 )); then printf '&#%d;' "$code"
               else printf '%s' "$c"; fi ;;
        esac
    done
}
markdown_string() {
    local s
    s=$(xml_string "$1")
    s=${s//\\/\\\\}; s=${s//\*/\\*}; s=${s//_/\\_}
    s=${s//\[/\\[}; s=${s//\]/\\]}; s=${s//\(/\\(}; s=${s//\)/\\)}
    s=${s//\`/\\\`}; s=${s//\!/\\!}; s=${s//\|/\\|}; s=${s//\#/\\#}
    printf '%s' "$s"
}
pass() { status=PASS; observed=$1; }
fail() { status=FAIL; observed=$1; }
unknown() { status=UNKNOWN; observed=$1; }
# Resolve offline paths and reject links escaping the selected root.
target_file() {
    local path=$1 resolved
    TARGET="${SB_ROOT%/}$path"
    if [[ $SB_ROOT != / ]]; then
        resolved=$(realpath -m -- "$TARGET") || return 1
        [[ $resolved == "$SB_ROOT/"* ]] || return 1
        TARGET=$resolved
    fi
}
file_policy() {
    local path=$1 allowed=$2 kind=${3:-file} attrs uid mode
    if ! attrs=$(stat -Lc '%u %a' -- "$path" 2>/dev/null); then unknown 'unavailable or permission denied'; return; fi
    if [[ ( $kind == file && ! -f $path ) || ( $kind == directory && ! -d $path ) ]]; then fail "unexpected path type; expected $kind"; return; fi
    read -r uid mode <<< "$attrs"
    observed="uid=$uid mode=$mode"
    if [[ $uid == 0 ]] && (( (8#$mode & ~8#$allowed) == 0 )); then pass "$observed"; else fail "$observed"; fi
}
check_file_policy() {
    if target_file "$1"; then file_policy "$TARGET" "$2" "${3:-file}"; else unknown 'path escapes selected root'; fi
}
secret_file_policy() {
    check_file_policy "$1" "$2"
    [[ $status == PASS ]] || return 0
    local secret_path=$TARGET gid shadow_gid
    gid=$(stat -Lc %g -- "$secret_path") || { unknown 'group metadata unavailable'; return; }
    if [[ $gid == 0 ]]; then observed+=" gid=0"; return; fi
    if ! target_file /etc/group || [[ ! -f $TARGET || ! -r $TARGET ]]; then unknown 'cannot verify shadow group'; return; fi
    shadow_gid=$(awk -F: '$1=="shadow" && $3~/^[0-9]+$/ {print $3; exit}' "$TARGET")
    if [[ $shadow_gid =~ ^[0-9]{1,10}$ ]] && (( 10#$gid == 10#$shadow_gid )); then observed+=" gid=$gid (shadow)"
    else fail "unexpected password database group gid=$gid; expected root or shadow"; fi
}
read_setting() {
    local path=$1 value
    if ! target_file "$path" || [[ ! -f $TARGET ]] || ! { IFS= read -r value < "$TARGET"; } 2>/dev/null; then unknown 'setting unavailable'; return; fi
    if [[ ${3:-exact} == minimum ]]; then
        [[ $value =~ ^[0-9]{1,9}$ ]] || { unknown 'invalid numeric setting'; return; }
        if (( 10#$value >= $2 )); then pass "$path=$value"; else fail "$path=$value"; fi
    elif [[ $value == "$2" ]]; then pass "$path=$value"; else fail "$path=$value"; fi
}
probe_exec() {
    # Stock GNU timeout bounds external evidence probes, including blocked FIFOs.
    timeout --kill-after=1 5 "$@"
}
live_only() {
    if [[ $SB_ROOT != / ]]; then unknown 'live probe unavailable for an offline root'; return 1; fi
}
load_check() {
    unset -f audit fix 2>/dev/null || true
    id='' title='' category='' severity='' expected='' why='' remediation='' breaks='' fix_kind='' fix_path='' fix_content='' fix_mode=''
    reference='CIS Linux hardening guidance; exact benchmark mapping not verified'
    risk=manual
    # shellcheck disable=SC1090
    source "$1"
    [[ -n $id && -n $title && -n $category && -n $severity && -n $expected ]] || die "Invalid bundled check: $1"
    declare -F audit >/dev/null || die "Missing audit function: $id"
}
check_files() { printf '%s\n' "$BASE_DIR"/checks.d/*/*.sh; }
now_epoch() { if [[ -n $SB_NOW ]]; then printf '%s\n' "$SB_NOW"; else date -u +%s; fi; }

read_policy() {
    local path=$1 line number=0
    local -n controls=$2
    [[ -f $path && -r $path ]] || die 'Policy must be a readable regular file'
    while IFS= read -r line || [[ -n $line ]]; do
        number=$((number+1))
        line=${line%%#*}
        [[ $line =~ ^[[:space:]]*$ ]] && continue
        [[ $line =~ ^[[:space:]]*(SB-[A-Z]+-[0-9]{3})[[:space:]]*$ ]] || die "Invalid check ID on policy line $number"
        # The nameref points to the caller's associative array.
        # shellcheck disable=SC2004
        controls[${BASH_REMATCH[1]}]=1
    done < "$path"
    (( ${#controls[@]} > 0 )) || die 'Policy has no check IDs'
}
