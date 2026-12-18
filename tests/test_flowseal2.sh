#!/bin/sh
# Тесты импорта Flowseal 2.0 (.bat -> стратегии Zapret2).
set -u

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
TEST_TMP="${TMPDIR:-/tmp}/drob-fs2-test.$$"
cleanup() { rm -rf "$TEST_TMP"; }
trap cleanup EXIT INT TERM
mkdir -p "$TEST_TMP/tmp" "$TEST_TMP/data" "$TEST_TMP/opt" "$TEST_TMP/fixture"
export DROB_TMP="$TEST_TMP/tmp"
export DROB_DATA_DIR="$TEST_TMP/data"
export DROB_FS2_DIR="$TEST_TMP/data/flowseal2"
export DROB_FS2_OPT_DIR="$TEST_TMP/opt"
export DROB_NO_AUTO_REFRESH=1 DROB_NO_SELF_UPDATE=1

sed '/^main "\$@"$/d' "$ROOT/drob" > "$TEST_TMP/lib.sh"

FAILS=0
assert_eq() {
	if [ "$1" != "$2" ]; then
		echo "FAIL: $3: expected [$2], got [$1]"
		FAILS=$((FAILS + 1))
	else
		echo "ok: $3"
	fi
}
assert_contains() {
	case "$1" in
		*"$2"*) echo "ok: $3" ;;
		*) echo "FAIL: $3: [$2] not found in [$1]"; FAILS=$((FAILS + 1)) ;;
	esac
}
assert_not_contains() {
	case "$1" in
		*"$2"*) echo "FAIL: $3: [$2] unexpectedly found in [$1]"; FAILS=$((FAILS + 1)) ;;
		*) echo "ok: $3" ;;
	esac
}

. "$TEST_TMP/lib.sh"
init_colors

test_helpers() {
	assert_eq "$(fs2_profile_id general)" "general" "fs2_profile_id: general"
	assert_eq "$(fs2_profile_id 'general (ALT)')" "alt" "fs2_profile_id: ALT"
	assert_eq "$(fs2_profile_id 'general (FAKE TLS AUTO ALT2)')" "fake_tls_auto_alt2" "fs2_profile_id: FAKE TLS AUTO ALT2"
	assert_eq "$(fs2_profile_id 'general (SIMPLE FAKE)')" "simple_fake" "fs2_profile_id: SIMPLE FAKE"

	fs2_decode_inline_blob 0x00000000 "$TEST_TMP/b.z4"
	assert_eq "$(wc -c < "$TEST_TMP/b.z4" | tr -d ' ')" "4" "inline blob: 0x00000000 = 4 байта"
	fs2_decode_inline_blob 'hello' "$TEST_TMP/b.txt"
	assert_eq "$(cat "$TEST_TMP/b.txt")" "hello" "inline blob: строка"
	if fs2_decode_inline_blob 0xZZ "$TEST_TMP/b.bad" >/dev/null 2>&1; then
		echo "FAIL: inline blob: битый hex должен отклоняться"; FAILS=$((FAILS + 1))
	else
		echo "ok: inline blob: битый hex отклоняется"
	fi

	printf 'a\nb\n' > "$TEST_TMP/list.t"
	printf 'b\r\n# comment\nc\na\n\n' > "$TEST_TMP/list.s"
	fs2_merge_list "$TEST_TMP/list.t" "$TEST_TMP/list.s"
	assert_eq "$(cat "$TEST_TMP/list.t")" "$(printf 'a\nb\nc')" "fs2_merge_list: дубликаты и комментарии"
	fs2_merge_list "$TEST_TMP/list.t" "$TEST_TMP/list.s"
	assert_eq "$(wc -l < "$TEST_TMP/list.t" | tr -d ' ')" "3" "fs2_merge_list: повторное слияние идемпотентно"
}

test_helpers

make_fixture() {
	mkdir -p "$TEST_TMP/fixture/lua" "$TEST_TMP/fixture/bin" "$TEST_TMP/fixture/lists"
	cat > "$TEST_TMP/fixture/general.bat" <<'EOF'
@echo off
start "zapret: test" /min "%BIN%winws2.exe" --wf-tcp-out=80,443,%GameFilterTCP% --wf-udp-out=443,%GameFilterUDP% %YoutubeWSOptions% ^
--blob=z4:0x00000000 ^
--lua-init=@"%LUA%blobs.lua" ^
--lua-init=@"%LUA%wssize-retry.lua" ^
--template=i ^
--ipset-exclude="%LISTS%ipset-exclude.txt" ^
--new ^
--template=h ^
--hostlist-exclude="%LISTS%list-exclude.txt" ^
--import=i ^
--new ^
%YoutubeWSProfile% ^
--name="Domain Quic" ^
--filter-udp=443 ^
--hostlist="%LISTS%list-general.txt" ^
--import=h ^
--payload=quic_initial ^
--lua-desync=fake:blob=quic_google:repeats=6 ^
--new ^
--name="Discord Media" ^
--filter-tcp=2053,2083,2087,2096,8443 ^
--hostlist-domains=discord.media ^
--payload=tls_client_hello ^
--lua-desync=multisplit:pos=1:seqovl=681:seqovl_pattern=tls_google ^
--new ^
--name="Youtube" ^
--filter-tcp=443 ^
--hostlist="%LISTS%list-google.txt" ^
--payload=tls_client_hello ^
--lua-desync=multisplit:pos=1:seqovl=681:seqovl_pattern=tls_google:ip_id=zero ^
--new ^
--name="Domain TLS" ^
--filter-tcp=80,443 ^
--hostlist="%LISTS%list-general.txt" ^
--import=h ^
--payload=tls_client_hello,http_req ^
--lua-desync=fake:blob=z4:repeats=4 ^
--new ^
--name="IP Quic" ^
--filter-udp=443 ^
--ipset="%LISTS%ipset-all.txt" ^
--lua-desync=fake:blob=stun ^
--new ^
--name="GameFilter TCP" ^
--filter-tcp=%GameFilterTCP% ^
--ipset="%LISTS%ipset-all.txt" ^
--lua-desync=fake:blob=stun
EOF
	cp "$TEST_TMP/fixture/general.bat" "$TEST_TMP/fixture/general (ALT).bat"
	cat > "$TEST_TMP/fixture/lua/blobs.lua" <<'EOF'
local blobs = {
	quic_google = "quic_initial_www_google_com.bin",
	tls_google = "tls_clienthello_www_google_com.bin",
	stun = "stun.bin",
}
EOF
	printf 'function wssize_first_retry() end\n' > "$TEST_TMP/fixture/lua/wssize-retry.lua"
	printf 'function quic_upgrade() end\n' > "$TEST_TMP/fixture/lua/quic-upgrade.lua"
	printf 'quicbin' > "$TEST_TMP/fixture/bin/quic_initial_www_google_com.bin"
	printf 'tlsbin' > "$TEST_TMP/fixture/bin/tls_clienthello_www_google_com.bin"
	printf 'stunbin' > "$TEST_TMP/fixture/bin/stun.bin"
	printf 'example.com\n' > "$TEST_TMP/fixture/lists/list-general.txt"
	printf 'excluded.example\n' > "$TEST_TMP/fixture/lists/list-exclude.txt"
	printf 'youtube.com\ngooglevideo.com\n' > "$TEST_TMP/fixture/lists/list-google.txt"
	printf '10.0.0.0/8\n' > "$TEST_TMP/fixture/lists/ipset-exclude.txt"
}

test_refresh_and_parse() {
	local out blocks blobs luas work="$TEST_TMP/work"
	make_fixture
	# Мок http_get: отдаёт заранее собранный архив.
	python3 - "$TEST_TMP/fixture" "$TEST_TMP/fixture.zip" general.bat "general (ALT).bat" <<'PY' 2>/dev/null || {
import sys, zipfile, os
src, zpath = sys.argv[1], sys.argv[2]
files = sys.argv[3:]
with zipfile.ZipFile(zpath, 'w', zipfile.ZIP_DEFLATED) as z:
    for f in files:
        z.write(os.path.join(src, f), 'zapret-discord-youtube-main/' + f)
    for sub in ('lua', 'bin', 'lists'):
        d = os.path.join(src, sub)
        if os.path.isdir(d):
            for f in sorted(os.listdir(d)):
                p = os.path.join(d, f)
                if os.path.isfile(p):
                    z.write(p, 'zapret-discord-youtube-main/' + sub + '/' + f)
PY
		echo "SKIP: python3 недоступен — тест data_refresh_flowseal2 пропущен"
		return 0
	}
	http_get() { cp -f "$TEST_TMP/fixture.zip" "$2"; }
	data_refresh_flowseal2
	assert_eq "$(grep -c . "$DROB_FS2_DIR/profiles.txt")" "2" "refresh: два профиля в каталоге"
	assert_eq "$(sed -n '1s/	.*//p' "$DROB_FS2_DIR/profiles.txt")" "general" "refresh: general первым"
	assert_contains "$(cat "$DROB_FS2_DIR/blobs.map")" "quic_google	quic_initial_www_google_com.bin" "refresh: карта блобов из blobs.lua"
	assert_eq "$(cat "$DROB_FS2_DIR/bat/alt.bat")" "$(cat "$TEST_TMP/fixture/general (ALT).bat")" "refresh: .bat профиля сохранён"

	# Битый архив не должен затирать кэш.
	printf 'not a zip' > "$TEST_TMP/bad.zip"
	http_get() { cp -f "$TEST_TMP/bad.zip" "$2"; }
	if data_refresh_flowseal2 >/dev/null 2>&1; then
		echo "FAIL: refresh: битый архив должен отклоняться"; FAILS=$((FAILS + 1))
	else
		echo "ok: refresh: битый архив отклонён"
	fi
	assert_eq "$(grep -c . "$DROB_FS2_DIR/profiles.txt")" "2" "refresh: прежний каталог сохранён"

	# Парсинг и генерация секций.
	mkdir -p "$work"
	fs2_parse_bat "$DROB_FS2_DIR/bat/general.bat" "$work/parse.tsv" "$DROB_FS2_DIR"
	assert_eq "$?" "0" "parse: general.bat разобран"
	fs2_generate "$work/parse.tsv" "$work"
	assert_eq "$?" "0" "generate: секции собраны"
	blocks="$(cat "$work/blocks.tsv")"
	blobs="$(sort -u "$work/blocks.blobs")"
	luas="$(sort -u "$work/blocks.luas")"
	assert_contains "$blocks" "fs2_Domain_Quic|443|udp||list_hosts_user|list_hosts_user_exclude|list_zapret_ip_exclude|" "generate: Domain Quic + списки"
	assert_contains "$blocks" "fs2_Youtube|443|tcp|tls|list_hosts_google|||" "generate: Youtube использует list_hosts_google"
	assert_contains "$blocks" "fs2_Domain_TLS|80,443|tcp|tls,http|list_hosts_user|list_hosts_user_exclude|" "generate: Domain TLS tls,http"
	assert_contains "$blocks" "fs2_GooglevideoWS|443|tcp|tls||||" "generate: GooglevideoWS из Flowseal YTWS"
	assert_not_contains "$blocks" "IP_Quic" "generate: IP-only блок пропущен"
	assert_not_contains "$blocks" "GameFilter" "generate: GameFilter отклонён"
	assert_not_contains "$blocks" "--name=" "generate: --name не попал в script"
	assert_contains "$blocks" "fs2_Discord_Media" "generate: Discord Media"
	assert_contains "$(cat "$work/scripts/fs2_Discord_Media.txt")" "--hostlist-domains=discord.media" "generate: hostlist-domains сохранён в script"
	assert_contains "$(cat "$work/scripts/fs2_GooglevideoWS.txt")" "--lua-desync=wssize_fixer" "generate: YouTube WS script"
	assert_contains "$(cat "$work/scripts/fs2_GooglevideoWS.txt")" "--lua-desync=wssize_first_retry" "generate: YouTube WS lua-desync"
	assert_contains "$(cat "$work/scripts/fs2_Domain_Quic.txt")" "blob=blob_fs2_quic_initial_www_google_com" "generate: blob->blob_fs2_*"
	assert_contains "$(cat "$work/scripts/fs2_Domain_TLS.txt")" "blob=blob_fs2_z4" "generate: inline blob->blob_fs2_*"
	assert_contains "$blobs" "quic_initial_www_google_com.bin" "generate: blob из карты"
	assert_contains "$blobs" "tls_clienthello_www_google_com.bin" "generate: tls blob из карты"
	assert_contains "$blobs" "z4.bin" "generate: inline blob в списке"
	assert_eq "$(wc -c < "$work/inline/fs2_z4.bin" | tr -d ' ')" "4" "generate: inline blob 4 байта"
	assert_contains "$luas" "wssize-retry.lua" "generate: lua wssize-retry"
	assert_not_contains "$luas" "blobs.lua" "generate: blobs.lua не подключается"

	# Отключённый Youtube WS.
	DROB_FS2_YTWS=disabled
	export DROB_FS2_YTWS
	fs2_parse_bat "$DROB_FS2_DIR/bat/general.bat" "$work/parse-noytws.tsv" "$DROB_FS2_DIR"
	mkdir -p "$work/noytws"
	fs2_generate "$work/parse-noytws.tsv" "$work/noytws"
	assert_not_contains "$(cat "$work/noytws/blocks.tsv")" "GooglevideoWS" "generate: YTWS отключается"
	unset DROB_FS2_YTWS
}

test_refresh_and_parse

test_strategy_integration() {
	local out
	out="$(
		set_engine() { :; }
		z2_sections() { printf 'Youtube_UDP\nfs2_Domain_TLS\n'; }
		engine_strategy_list zapret2
	)"
	assert_contains "$out" "Youtube_UDP" "strategy list: обычные секции видны"
	assert_contains "$out" "flowseal:general" "strategy list: профиль flowseal:general"
	assert_contains "$out" "flowseal:alt" "strategy list: профиль flowseal:alt"
	assert_not_contains "$out" "fs2_Domain_TLS" "strategy list: внутренние fs2_* скрыты"

	printf 'general\n' > "$DROB_DATA_DIR/flowseal2.current"
	out="$( z2_current_strategy() { printf 'fs2_Domain_TLS,fs2_Youtube'; }; z2_active_flowseal_id )"
	assert_eq "$out" "general" "active flowseal: определён профиль general"
	out="$( z2_current_strategy() { printf 'Youtube_UDP,fs2_Domain_TLS'; }; z2_active_flowseal_id || true )"
	assert_eq "$out" "" "active flowseal: смесь с обычной секцией не считается профилем"
	out="$( z2_current_strategy() { printf 'Youtube_UDP'; }; z2_active_flowseal_id || true )"
	assert_eq "$out" "" "active flowseal: обычная стратегия не профиль"
	out="$( z2_current_strategy() { printf 'fs2_Domain_TLS,fs2_Youtube'; }; engine_strategy_display zapret2 )"
	assert_eq "$out" "flowseal:general" "strategy display: активный профиль показывается как flowseal:<id>"
	out="$( set_engine() { :; }; fs2_apply_profile() { printf 'APPLY:%s' "$1"; }; engine_strategy_set zapret2 flowseal:alt )"
	assert_eq "$out" "APPLY:alt" "strategy set: flowseal:alt вызывает импорт профиля"
}

test_strategy_integration

test_autopick_flowseal() {
	local out calls
	DROB_Z2_CONFIG="$TEST_TMP/zapret2-auto.conf"
	DROB_FS2_DIR="$TEST_TMP/fs2-auto"
	DROB_FS2_AUTOPICK_IDS="fsgood fsbad"
	export DROB_Z2_CONFIG DROB_FS2_DIR
	mkdir -p "$DROB_FS2_DIR/bat" "$TEST_TMP/tmp"
	printf 'fsgood\tgeneral\nfsbad\tgeneral (ALT)\n' > "$DROB_FS2_DIR/profiles.txt"
	printf 'config zapret2 "main"\n' > "$DROB_Z2_CONFIG"

	DROB_TEST_DOMAINS="a.test b.test c.test d.test"
	DROB_TEST_NO_FETCH=1
	DROB_TEST_PARALLEL=2
	export DROB_TEST_DOMAINS DROB_TEST_NO_FETCH DROB_TEST_PARALLEL
	rm -f "$TEST_TMP/fs_apply_calls" "$TEST_TMP/z2_desired" "$TEST_TMP/state"
	printf current > "$TEST_TMP/state"
	: > "$TEST_TMP/fs_apply_calls"

	set_engine() { :; }
	z2_sections() { printf 'V_circular\nv1\n'; }
	strategy_profile() { echo general_tls; }
	engine_installed() { return 0; }
	engine_strategy_current() { printf 'V_circular'; }
	engine_strategy_display() { printf 'V_circular'; }
	engine_strategy_set() { printf '%s' "$2" > "$TEST_TMP/state"; return 0; }
	engine_running() { return 0; }
	engine_stop() { printf stopped > "$TEST_TMP/state"; return 0; }
	engine_start() { printf current > "$TEST_TMP/state"; return 0; }
	engine_restart() { return 0; }
	sleep() { :; }
	uci_sync_engine() { :; }
	z2_apply_desired() { printf '%s\n' "$1" > "$TEST_TMP/z2_desired"; return 0; }
	fs2_apply_profile() {
		printf '%s:%s:%s\n' "$1" "${DROB_NO_RESTART:-0}" "${DROB_QUIET:-0}" >> "$TEST_TMP/fs_apply_calls"
		if [ "$1" = fsgood ]; then printf 'flowseal_fsgood' > "$TEST_TMP/state"; else printf 'flowseal_fsbad' > "$TEST_TMP/state"; fi
		return 0
	}
	smart_eval_profile() { printf -- '- 0 4 0/0 0\n' > "$6"; return 0; }
	sleep() { :; }
	probe_urls() {
		local log="$2" st s i
		st="$(cat "$TEST_TMP/state" 2>/dev/null)"
		case "$st" in
			stopped) s=1 ;;
			current) s=2 ;;
			flowseal_fsgood) s=4 ;;
			flowseal_fsbad) s=3 ;;
			*) s=0 ;;
		esac
		: > "$log"
		i=1
		while [ "$i" -le 4 ]; do
			if [ "$i" -le "$s" ]; then printf '[ OK ] h%s\n' "$i" >> "$log"; else printf '[FAIL] h%s (dns)\n' "$i" >> "$log"; fi
			i=$((i + 1))
		done
		printf '0' > "$log.avg"
		printf '%s/4' "$s"
	}

	out="$(z2_smart_autopick general 2>&1)"
	assert_contains "$out" "flowseal:fsgood" "autopick flowseal: лучший профиль выбран"
	assert_contains "$out" "лучше композита" "autopick flowseal: зафиксировано преимущество"
	assert_eq "$([ -f "$TEST_TMP/z2_desired" ] && echo called || echo absent)" "absent" "autopick flowseal: ZM-композит не применяется при победе профиля"
	calls="$(cat "$TEST_TMP/fs_apply_calls")"
	assert_contains "$calls" "fsgood:1:1" "autopick flowseal: кандидат тестируется без перезапуска и молча"
	assert_eq "$(tail -n 1 "$TEST_TMP/fs_apply_calls")" "fsgood:0:0" "autopick flowseal: победитель применяется с перезапуском"
	assert_eq "$(wc -l < "$TEST_TMP/fs_apply_calls" | tr -d ' ')" "3" "autopick flowseal: 2 кандидата + применение"

	# Если профиль не лучше композита — применяется обычный композит.
	rm -f "$TEST_TMP/fs_apply_calls" "$TEST_TMP/z2_desired"
	: > "$TEST_TMP/fs_apply_calls"
	printf current > "$TEST_TMP/state"
	smart_eval_profile() { printf 'v1 4 4 4/4 1\n' > "$6"; return 0; }
	out="$(z2_smart_autopick general 2>&1)"
	assert_contains "$out" "ни один профиль не оказался лучше" "autopick flowseal: без победы профиля"
	assert_eq "$([ -f "$TEST_TMP/z2_desired" ] && grep -qxF v1 "$TEST_TMP/z2_desired" && echo yes || echo no)" "yes" "autopick flowseal: применён обычный композит"
	assert_eq "$(grep -c ':0:0' "$TEST_TMP/fs_apply_calls")" "0" "autopick flowseal: проигравшие профили не применяются с перезапуском"
}

test_autopick_flowseal

if [ "$FAILS" -ne 0 ]; then
	echo "FAILURES: $FAILS"
	exit 1
fi
echo "ALL FLOWSEAL2 TESTS PASSED"
