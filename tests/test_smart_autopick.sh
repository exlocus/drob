#!/bin/sh
# Тесты для умного подбора стратегий Zapret2 (POSIX sh / BusyBox ash).
set -u

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
TEST_TMP="${TMPDIR:-/tmp}/drob-smart-test.$$"
cleanup() { rm -rf "$TEST_TMP"; }
trap cleanup EXIT INT TERM
mkdir -p "$TEST_TMP/tmp" "$TEST_TMP/bin"

# Загружаем функции drob без запуска main.
sed '/^main "\$@"$/d' "$ROOT/drob" > "$TEST_TMP/lib.sh"
# Встроенный конфиг Zapret2.
awk "/<<'DROB_Z2_CONF'/{f=1;next} /^DROB_Z2_CONF\$/{f=0} f" "$ROOT/drob" > "$TEST_TMP/zapret2.conf"

FAILS=0
assert_eq() { # actual expected message
	if [ "$1" != "$2" ]; then
		echo "FAIL: $3: expected [$2], got [$1]"
		FAILS=$((FAILS + 1))
	else
		echo "ok: $3"
	fi
}
assert_contains() { # haystack needle message
	case "$1" in
		*"$2"*) echo "ok: $3" ;;
		*) echo "FAIL: $3: [$2] not found in [$1]"; FAILS=$((FAILS + 1)) ;;
	esac
}

. "$TEST_TMP/lib.sh"
DROB_TMP="$TEST_TMP/tmp"
DROB_Z2_CONFIG="$TEST_TMP/zapret2.conf"
export DROB_TMP DROB_Z2_CONFIG

test_profiles() {
	local s p n
	local general_tls=0 youtube_tls=0 discord_main=0 youtube_quic=0 discord_media=0 discord_voice=0
	local games_tcp=0 games_udp=0 general_http=0 general_quic=0 dns=0 total=0 other=0
	for s in $(awk '/^config strategy /{split($0,a,sprintf("%c",39)); print a[2]}' "$DROB_Z2_CONFIG"); do
		total=$((total + 1))
		p="$(strategy_profile zapret2 "$s")"
		case "$p" in
			general_tls) general_tls=$((general_tls + 1)) ;;
			youtube_tls) youtube_tls=$((youtube_tls + 1)) ;;
			discord_main) discord_main=$((discord_main + 1)) ;;
			youtube_quic) youtube_quic=$((youtube_quic + 1)) ;;
			discord_media) discord_media=$((discord_media + 1)) ;;
			discord_voice) discord_voice=$((discord_voice + 1)) ;;
			games_tcp) games_tcp=$((games_tcp + 1)) ;;
			games_udp) games_udp=$((games_udp + 1)) ;;
			general_http) general_http=$((general_http + 1)) ;;
			general_quic) general_quic=$((general_quic + 1)) ;;
			dns) dns=$((dns + 1)) ;;
			*) other=$((other + 1)); echo "unknown profile for $s: $p" ;;
		esac
	done
	assert_eq "$total" "57" "всего strategy-секций"
	assert_eq "$general_tls" "17" "general_tls"
	assert_eq "$youtube_tls" "19" "youtube_tls"
	assert_eq "$discord_main" "3" "discord_main"
	assert_eq "$youtube_quic" "3" "youtube_quic"
	assert_eq "$discord_media" "3" "discord_media"
	assert_eq "$discord_voice" "2" "discord_voice"
	assert_eq "$games_tcp" "2" "games_tcp"
	assert_eq "$games_udp" "3" "games_udp"
	assert_eq "$general_http" "1" "general_http"
	assert_eq "$general_quic" "2" "general_quic"
	assert_eq "$dns" "2" "dns"
	assert_eq "$other" "0" "нет неизвестных профилей"
	assert_eq "$(strategy_profile zapret v7)" "general_tls" "Zapret v1 → general_tls"
	assert_eq "$(strategy_profile zapret2 Discord_fixed)" "discord_main" "Discord_fixed"
	assert_eq "$(strategy_profile zapret2 discord_media_fixed)" "discord_media" "discord_media_fixed"
	assert_eq "$(strategy_profile zapret2 discord_udp)" "discord_voice" "discord_udp"
	assert_eq "$(strategy_profile zapret2 Youtube_UDP)" "youtube_quic" "Youtube_UDP"
	assert_eq "$(strategy_profile zapret2 Yv05)" "youtube_tls" "Yv05"
	assert_eq "$(strategy_profile zapret2 Routerich_v1_google)" "youtube_tls" "Routerich_v1_google"
	assert_eq "$(strategy_profile zapret2 V_circular)" "general_tls" "V_circular"
	assert_eq "$(strategy_profile zapret2 Default_http)" "general_http" "Default_http"
	assert_eq "$(strategy_profile zapret2 Default_quic)" "general_quic" "Default_quic"
	assert_eq "$(strategy_profile zapret2 DoH_TLS)" "dns" "DoH_TLS"
	assert_eq "$(strategy_profile zapret2 Games_TCP_v1)" "games_tcp" "Games_TCP_v1"
	assert_eq "$(strategy_profile zapret2 Games_UDP_v1)" "games_udp" "Games_UDP_v1"
	assert_eq "$(profile_test_group general_tls)" "general" "group general_tls"
	assert_eq "$(profile_test_group youtube_tls)" "youtube" "group youtube_tls"
	assert_eq "$(profile_test_group discord_main)" "discord" "group discord_main"
	assert_eq "$(strategy_category zapret2 Discord_MAIN_v1)" "discord" "category Discord_MAIN_v1"
	assert_eq "$(strategy_category zapret2 Youtube_UDP)" "youtube" "category Youtube_UDP"
	assert_eq "$(profile_fallback youtube_quic)" "Youtube_UDP" "fallback youtube_quic"
	assert_eq "$(profile_fallback discord_media)" "discord_media_fixed" "fallback discord_media"
	assert_eq "$(profile_fallback discord_voice)" "discord_udp" "fallback discord_voice"
	assert_eq "$(profile_fallback games_tcp)" "games_tcp" "fallback games_tcp"
	assert_eq "$(profile_fallback games_udp)" "games_udp" "fallback games_udp"
	assert_eq "$(profile_fallback discord_main)" "" "fallback discord_main пуст"
	assert_eq "$(smart_need 54)" "2" "smart_need 54"
	assert_eq "$(smart_need 32)" "2" "smart_need 32"
	assert_eq "$(smart_need 12)" "2" "smart_need 12"
	assert_eq "$(smart_need 100)" "5" "smart_need 100"
}

test_profiles

if [ "$FAILS" -ne 0 ]; then
	echo "FAILURES: $FAILS"
	exit 1
fi
echo "ALL TESTS PASSED"
