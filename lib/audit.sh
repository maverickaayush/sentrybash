# shellcheck shell=bash
load_profile() {
    local key value
    W_high='' W_medium='' W_low=''
    while IFS='=' read -r key value || [[ -n $key ]]; do
        [[ -z $key || $key == \#* ]] && continue
        [[ $key == high || $key == medium || $key == low ]] || die 'Invalid bundled profile key'
        [[ $value =~ ^[1-9][0-9]?$ ]] || die 'Invalid profile weight'
        printf -v "W_$key" '%s' "$value"
    done < "$BASE_DIR/profiles/$profile.conf"
    [[ -n $W_high && -n $W_medium && -n $W_low ]] || die 'Incomplete bundled profile'
}
run_audit() {
    local file id title category severity expected why remediation breaks reference risk fix_kind fix_path fix_content
    local status observed key weight SSH_PROBED=no SSH_PROBE_OK=no SSH_EFFECTIVE=''
    local MOUNT_PATH='' MOUNT_FLAGS=''
    count=0; total=0; passed=0; unknowns=0; waived=0; score=null; grade='?'
    declare -g -a R_id=() R_title=() R_category=() R_severity=() R_status=() R_observed=() R_expected=() R_reference=() R_remediation=() R_risk=()
    declare -g -A CAT_TOTAL=() CAT_PASS=()
    load_profile
    while IFS= read -r file; do
        load_check "$file"
        [[ -z $category_filter || $category == "$category_filter" ]] || continue
        if [[ -n $selected ]]; then
            [[ -v requested[$id] ]] || continue
            unset 'requested[$id]'
        fi
        status=UNKNOWN; observed='check returned no evidence'
        audit
        [[ $status == PASS || $status == FAIL || $status == UNKNOWN ]] || die "Invalid result: $id"
        if declare -F apply_waiver >/dev/null; then apply_waiver; fi
        local weight_key="W_$severity"
        [[ $severity == high || $severity == medium || $severity == low ]] || die 'Invalid check severity'
        weight=${!weight_key}
        CAT_TOTAL[$category]=${CAT_TOTAL[$category]:-0}; CAT_PASS[$category]=${CAT_PASS[$category]:-0}
        if [[ $status == WAIVED ]]; then waived=$((waived+1)); else
            total=$((total+weight)); CAT_TOTAL[$category]=$((CAT_TOTAL[$category]+weight))
            if [[ $status == PASS ]]; then passed=$((passed+weight)); CAT_PASS[$category]=$((CAT_PASS[$category]+weight)); fi
            if [[ $status == UNKNOWN ]]; then unknowns=$((unknowns+1)); fi
        fi
        for key in id title category severity status observed expected reference remediation risk; do
            local -n values="R_$key"
            values[count]=${!key}
        done
        count=$((count+1))
    done < <(check_files)
    if (( ${#requested[@]} )); then die "Unknown check ID(s): ${!requested[*]}"; fi
    (( count > 0 )) || die 'No checks selected'
    applicable_checks=$((count-waived))
    observed_checks=$((applicable_checks-unknowns))
    coverage=null
    if (( applicable_checks > 0 )); then coverage=$((100*observed_checks/applicable_checks)); fi
    if (( total > 0 )); then
        score=$((100*passed/total))
        if (( score >= 90 )); then grade=A; elif (( score >= 80 )); then grade=B; elif (( score >= 70 )); then grade=C; elif (( score >= 60 )); then grade=D; else grade=F; fi
    fi
}
audit_exit() {
    (( unknowns == 0 )) || return 2
    if [[ -n $threshold ]] && { [[ $score == null ]] || (( score < threshold )); }; then return 1; fi
    return 0
}
