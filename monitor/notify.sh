# shellcheck shell=bash
load_alert_config() {
    ALERT_ENABLED=no; ALERT_CHANNEL=webhook; ALERT_URL=''; ALERT_TOKEN=''; ALERT_CHAT=''; ALERT_EMAIL=''; ALERT_MIN=medium; ALERT_INTERVAL=300
    [[ -e $SB_CONFIG/alerts.conf || -L $SB_CONFIG/alerts.conf ]] || return 0
    private_directory "$SB_CONFIG"; private_file "$SB_CONFIG/alerts.conf"
    local key value
    while IFS='=' read -r key value || [[ -n $key ]]; do
        [[ -z $key || $key == \#* ]] && continue
        case $key in
            enabled) [[ $value == yes || $value == no ]] || die 'Invalid alert enabled value'; ALERT_ENABLED=$value ;;
            channel) [[ $value =~ ^(webhook|slack|discord|telegram|email)$ ]] || die 'Invalid alert channel'; ALERT_CHANNEL=$value ;;
            url) ALERT_URL=$value ;; telegram_token) ALERT_TOKEN=$value ;; telegram_chat_id) ALERT_CHAT=$value ;; email) ALERT_EMAIL=$value ;;
            minimum_severity) [[ $value =~ ^(low|medium|high)$ ]] || die 'Invalid minimum alert severity'; ALERT_MIN=$value ;;
            interval_seconds) [[ $value =~ ^[1-9][0-9]{0,5}$ ]] || die 'Invalid alert interval'; ALERT_INTERVAL=$value ;;
            *) die 'Unknown alert configuration key' ;;
        esac
    done < "$SB_CONFIG/alerts.conf"
}
severity_number() { case $1 in low) printf 1 ;; medium) printf 2 ;; high) printf 3 ;; *) die 'Invalid severity';; esac; }
notify_locked() {
    local severity=$1 message=$2 fingerprint timestamp last=0 payload config response
    [[ $ALERT_ENABLED == yes ]] || return 0
    (( $(severity_number "$severity") >= $(severity_number "$ALERT_MIN") )) || return 0
    fingerprint=$(printf '%s\0%s\0%s\0%s\0%s\0%s\0%s' "$ALERT_CHANNEL" "$severity" "$message" "$ALERT_URL" "$ALERT_TOKEN" "$ALERT_CHAT" "$ALERT_EMAIL" | sha256sum); fingerprint=${fingerprint%% *}
    private_directory "$SB_STATE/alerts" yes
    timestamp=$(now_epoch)
    if [[ -e $SB_STATE/alerts/$fingerprint ]]; then
        private_file "$SB_STATE/alerts/$fingerprint"
        IFS= read -r last < "$SB_STATE/alerts/$fingerprint"
        [[ $last =~ ^[0-9]{1,12}$ ]] || die 'Malformed alert deduplication state'
        if (( timestamp >= last && timestamp-last < ALERT_INTERVAL )); then return 0; fi
    fi
    # Bound all outbound content; callers use summaries, never config/file text.
    [[ ${#message} -le 2048 ]] || die 'Alert message too long'
    if [[ $ALERT_CHANNEL == email ]]; then
        need mail
        [[ $ALERT_EMAIL =~ ^[A-Za-z0-9._+%-]+@[A-Za-z0-9.-]+$ ]] || die 'Invalid configured email recipient'
        printf '%s\n' "$message" | mail -s "SentryBash $severity" -- "$ALERT_EMAIL" || die 'Email alert delivery failed'
    else
        need curl
        if [[ $ALERT_CHANNEL == telegram ]]; then
            [[ $ALERT_TOKEN =~ ^[0-9]+:[A-Za-z0-9_-]+$ && $ALERT_CHAT =~ ^-?[0-9]+$ ]] || die 'Invalid Telegram configuration'
            ALERT_URL="https://api.telegram.org/bot$ALERT_TOKEN/sendMessage"
        fi
        [[ $ALERT_URL == https://* && $ALERT_URL != *[[:space:]\"\\]* ]] || die 'Alert URL must use HTTPS without whitespace, quotes or backslashes'
        SB_NOTIFY_TMP=$(mktemp -d -- "$SB_STATE/alert-transport.XXXXXXXX") || die 'Cannot prepare alert transport'
        trap 'rm -rf -- "$SB_NOTIFY_TMP"' EXIT
        payload=$SB_NOTIFY_TMP/payload.json; config=$SB_NOTIFY_TMP/curl.conf
        case $ALERT_CHANNEL in
            telegram) { printf '{"chat_id":'; json_string "$ALERT_CHAT"; printf ',"text":'; json_string "$message"; printf '}'; } > "$payload" ;;
            discord) { printf '{"content":'; json_string "$message"; printf '}'; } > "$payload" ;;
            *) { printf '{"text":'; json_string "$message"; printf '}'; } > "$payload" ;;
        esac
        # Keep webhook/bot credentials out of process arguments and diagnostics.
        printf 'url = "%s"\n' "$ALERT_URL" > "$config"
        if response=$(curl --disable --globoff --silent --show-error --fail --proto '=https' --tlsv1.2 --connect-timeout 5 --max-time 10 --max-redirs 0 --config "$config" --header 'Content-Type: application/json' --data-binary "@$payload" --output /dev/null --write-out '%{http_code}' 2>/dev/null) && [[ $response == 2[0-9][0-9] ]]; then
            rm -rf -- "$SB_NOTIFY_TMP"; trap - EXIT
        else rm -rf -- "$SB_NOTIFY_TMP"; trap - EXIT; die 'HTTPS alert delivery failed (credentials withheld)'; fi
    fi
    atomic_text "$SB_STATE/alerts/$fingerprint" "$timestamp"
}
