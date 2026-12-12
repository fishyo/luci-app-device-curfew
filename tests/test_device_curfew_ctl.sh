#!/bin/sh
# Regression tests for root/usr/bin/device_curfew_ctl

set -eu

REPO_ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
CTL_SCRIPT="$REPO_ROOT/root/usr/bin/device_curfew_ctl"

PASS=0
FAIL=0

assert_eq() {
	desc="$1"
	expected="$2"
	actual="$3"
	if [ "$expected" = "$actual" ]; then
		PASS=$((PASS + 1))
	else
		printf 'FAIL: %s (expected=%s actual=%s)\n' "$desc" "$expected" "$actual" >&2
		FAIL=$((FAIL + 1))
	fi
}

assert_ok() {
	desc="$1"
	shift
	if "$@"; then
		PASS=$((PASS + 1))
	else
		printf 'FAIL: %s (expected exit 0)\n' "$desc" >&2
		FAIL=$((FAIL + 1))
	fi
}

assert_fail() {
	desc="$1"
	shift
	if "$@"; then
		printf 'FAIL: %s (expected non-zero exit)\n' "$desc" >&2
		FAIL=$((FAIL + 1))
	else
		PASS=$((PASS + 1))
	fi
}

# Source device_curfew_ctl in library mode for pure function tests
# shellcheck disable=SC2034
DEVICE_CURFEW_CTL_LIB_ONLY=1
# shellcheck disable=SC1090
. "$CTL_SCRIPT"

# 1. to_lower & to_int
assert_eq "to_lower converts uppercase MAC" "aa:bb:cc:dd:ee:ff" "$(to_lower "AA:BB:CC:DD:EE:FF")"
assert_eq "to_int accepts positive integer" "45" "$(to_int "45")"
assert_eq "to_int rejects negative/non-numeric" "0" "$(to_int "-5")"
assert_eq "to_int rejects injection string" "0" "$(to_int "10;rm -rf /")"
assert_eq "to_int handles empty" "0" "$(to_int "")"

# 2. valid_mac whitelist
assert_ok "valid_mac accepts lowercase MAC" valid_mac "aa:bb:cc:dd:ee:ff"
assert_ok "valid_mac accepts uppercase MAC" valid_mac "01:23:45:67:89:AB"
assert_fail "valid_mac rejects short MAC" valid_mac "aa:bb:cc:dd:ee"
assert_fail "valid_mac rejects invalid hex" valid_mac "gg:bb:cc:dd:ee:ff"
assert_fail "valid_mac rejects shell metachars" valid_mac "aa:bb:cc:dd:ee:ff;id"

# 3. hhmm_to_mins
assert_eq "hhmm_to_mins 00:00" "0" "$(hhmm_to_mins "00:00")"
assert_eq "hhmm_to_mins 08:05" "485" "$(hhmm_to_mins "08:05")"
assert_eq "hhmm_to_mins 23:59" "1439" "$(hhmm_to_mins "23:59")"
assert_fail "hhmm_to_mins rejects 24:00" hhmm_to_mins "24:00"
assert_fail "hhmm_to_mins rejects 12:60" hhmm_to_mins "12:60"
assert_fail "hhmm_to_mins rejects text" hhmm_to_mins "noon"

# 4. Weekday & cron conversion
assert_ok "is_in_weekday_list matches exact day" is_in_weekday_list 3 1 2 3 4 5
assert_ok "is_in_weekday_list treats Sunday 0 as 7" is_in_weekday_list 7 0 6
assert_ok "is_in_weekday_list treats Sunday 7 as 0" is_in_weekday_list 0 6 7
assert_fail "is_in_weekday_list rejects absent day" is_in_weekday_list 2 6 7
assert_eq "cron_wday Sunday 7 -> 0" "0" "$(cron_wday 7)"
assert_eq "cron_wday Monday 1 -> 1" "1" "$(cron_wday 1)"

# 5. rule_matches_client
assert_ok "rule_matches_client by MAC case-insensitive" rule_matches_client "AA:BB:CC:DD:EE:FF" "cfg01" "aa:bb:cc:dd:ee:ff"
assert_ok "rule_matches_client by legacy section name" rule_matches_client "cfg01" "cfg01" "aa:bb:cc:dd:ee:ff"
assert_fail "rule_matches_client rejects empty ref" rule_matches_client "" "cfg01" "aa:bb:cc:dd:ee:ff"
assert_fail "rule_matches_client rejects mismatch" rule_matches_client "11:22:33:44:55:66" "cfg01" "aa:bb:cc:dd:ee:ff"

# 6. json_escape
assert_eq "json_escape escapes quotes and backslash" 'a\"b\\c' "$(json_escape 'a"b\c')"

# 7. rule_active_now with mocked uci (same-day and cross-midnight)
uci() {
	case "$*" in
		*"rule_day.block_time") echo "14:00" ;;
		*"rule_day.resume_time") echo "18:00" ;;
		*"rule_day.week_day") echo "1 2 3 4 5" ;;
		*"rule_night.block_time") echo "22:00" ;;
		*"rule_night.resume_time") echo "06:00" ;;
		*"rule_night.week_day") echo "5" ;;
		*) return 1 ;;
	esac
}

# Same-day: Wed (3) 15:00 -> active; 18:00 -> inactive (end exclusive)
export CUR_DOW=3 PREV_DOW=2 CUR_MINS=900
assert_ok "same-day rule active at 15:00" rule_active_now "rule_day"
CUR_MINS=1080
assert_fail "same-day rule inactive at 18:00" rule_active_now "rule_day"

# Cross-midnight: Fri (5) 22:30 -> active; Sat (6) 05:30 -> active (PREV_DOW=5); Sat (6) 06:00 -> inactive
CUR_DOW=5; PREV_DOW=4; CUR_MINS=1350
assert_ok "cross-midnight rule active Friday 22:30" rule_active_now "rule_night"
CUR_DOW=6; PREV_DOW=5; CUR_MINS=330
assert_ok "cross-midnight rule active Saturday 05:30 (prev=Fri)" rule_active_now "rule_night"
CUR_DOW=6; PREV_DOW=5; CUR_MINS=360
assert_fail "cross-midnight rule inactive Saturday 06:00" rule_active_now "rule_night"

# 8. CLI invalid MAC rejection end-to-end
TMPBIN=$(mktemp -d)
trap 'rm -rf "$TMPBIN"' EXIT
cat <<'EOF' > "$TMPBIN/flock"
#!/bin/sh
exit 0
EOF
chmod +x "$TMPBIN/flock"
assert_fail "CLI block rejects invalid MAC" env PATH="$TMPBIN:$PATH" LOCK_FILE="$TMPBIN/test.lock" sh "$CTL_SCRIPT" block "invalid-mac"

printf 'device_curfew_ctl tests: %d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
