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
init_colors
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

assert_line_has() { # output needle message
	case "$1" in
		*"$2"*) echo "ok: $3" ;;
		*) echo "FAIL: $3: [$2] not found in output"; FAILS=$((FAILS + 1)) ;;
	esac
}
assert_line_lacks() {
	case "$1" in
		*"$2"*) echo "FAIL: $3: [$2] unexpectedly present"; FAILS=$((FAILS + 1)) ;;
		*) echo "ok: $3" ;;
	esac
}

test_desired_sections() {
	local orig="Discord_fixed discord_media_fixed Yt discord_udp Youtube_UDP V_circular games_tcp games_udp"
	local out
	out="$(z2_desired_sections "$orig" v7 KEEP Discord_MAIN_v1)"
	assert_line_has "$out" "v7" "desired: новый general_tls v7"
	assert_line_has "$out" "Yt" "desired: KEEP youtube_tls Yt"
	assert_line_has "$out" "Discord_MAIN_v1" "desired: новый discord_main"
	assert_line_lacks "$out" "V_circular" "desired: старый general_tls заменён на v7"
	assert_line_lacks "$out" "Discord_fixed" "desired: старый discord_main не должен попасть при замене"
	assert_line_has "$out" "discord_media_fixed" "desired: discord_media сохранён"
	assert_line_has "$out" "discord_udp" "desired: discord_voice сохранён"
	assert_line_has "$out" "Youtube_UDP" "desired: youtube_quic сохранён"
	assert_line_has "$out" "games_tcp" "desired: games_tcp сохранён"
	assert_line_has "$out" "games_udp" "desired: games_udp сохранён"

	out="$(z2_desired_sections "v7" KEEP KEEP KEEP)"
	assert_line_has "$out" "v7" "desired KEEP: исходный v7 сохранён"
	assert_line_has "$out" "Youtube_UDP" "desired fallback: youtube_quic"
	assert_line_has "$out" "discord_media_fixed" "desired fallback: discord_media"
	assert_line_has "$out" "discord_udp" "desired fallback: discord_voice"
	assert_line_has "$out" "games_tcp" "desired fallback: games_tcp"
	assert_line_has "$out" "games_udp" "desired fallback: games_udp"
}

test_smart_eval_profile() {
	# Заглушки: кандидаты v1/v2/v3 из встроенного конфига — general_tls.
	z2_sections() { printf 'v1\nv2\nv3\n'; }
	engine_strategy_set() { printf '%s\n' "$2" > "$TEST_TMP/current"; return 0; }
	sleep() { :; }
	probe_urls() {
		local list="$1" log="$2" cur sc
		cur="$(cat "$TEST_TMP/current" 2>/dev/null)"
		case "$cur" in
			v1) sc="10/12" ;;
			v2) sc="11/12" ;;
			v3) sc="12/12" ;;
			*) sc="0/12" ;;
		esac
		printf '[ OK ] a\n[FAIL] b (%s)\n' "$cur" > "$log"
		printf '%s' "$sc"
	}
	printf 'a|https://a/\nb|https://b/\nc|https://c/\nd|https://d/\ne|https://e/\nf|https://f/\ng|https://g/\nh|https://h/\ni|https://i/\nj|https://j/\nk|https://k/\nl|https://l/\n' > "$TEST_TMP/urls12.txt"
	: > "$TEST_TMP/eval.log"
	: > "$TEST_TMP/eval.res"
	smart_eval_profile general_tls "$TEST_TMP/urls12.txt" 8 8 "$TEST_TMP/eval.log" "$TEST_TMP/eval.res"
	local res; res="$(cat "$TEST_TMP/eval.res")"
	assert_eq "$res" "v3 12 12 12/12 1" "smart_eval выбирает v3 при улучшении >= порога"

	: > "$TEST_TMP/eval.log"; : > "$TEST_TMP/eval.res"
	smart_eval_profile general_tls "$TEST_TMP/urls12.txt" 11 8 "$TEST_TMP/eval.log" "$TEST_TMP/eval.res"
	res="$(cat "$TEST_TMP/eval.res")"
	assert_eq "$res" "v3 12 12 12/12 0" "smart_eval не меняет при выигрыше меньше порога"

	# Вернуть настоящие функции не нужно: следующие тесты используют свои заглушки.
}

test_desired_sections
test_smart_eval_profile

test_synthesis() {
	local out n
	# z2_get_script
	out="$(z2_get_script v7)"
	assert_line_has "$out" "--payload=tls_client_hello" "get_script v7: payload"
	assert_line_has "$out" "repeats=8" "get_script v7: repeats=8"
	assert_line_lacks "$out" "config strategy" "get_script v7: без заголовка секции"
	assert_eq "$(z2_get_script no_such_section_xyz)" "" "get_script: несуществующая секция пуста"

	# z2_new_auto_name
	z2_sections() { printf 'v7\ndrob_auto_general_tls_1\n'; }
	assert_eq "$(z2_new_auto_name general_tls)" "drob_auto_general_tls_2" "new_auto_name уникальный"

	# smart_residual_blocked: DNS-ошибки не считаем остаточными (стратегия их не лечит)
	printf '[ OK ] x\n[FAIL] a (timeout)\n[FAIL] b (dns)\n[FAIL] c (dns)\n' > "$TEST_TMP/ctrl.log"
	printf '[ OK ] x\n[FAIL] a (timeout)\n[FAIL] b (dns)\n[ OK ] c\n' > "$TEST_TMP/best.log"
	assert_eq "$(smart_residual_blocked "$TEST_TMP/ctrl.log" "$TEST_TMP/best.log")" "1" "residual_blocked считает только не-DNS остаточные сбои"

	# smart_generate_variants: лимит и мутации
	local vdir="$TEST_TMP/variants"
	rm -rf "$vdir"
	n="$(smart_generate_variants general_tls v7 "" "$vdir" 3)"
	assert_eq "$n" "3" "generate_variants уважает лимит 3"
	assert_eq "$(ls "$vdir"/*.script 2>/dev/null | wc -l | tr -d ' ')" "3" "generate_variants создал 3 script-файла"
	local first; first="$(cat "$vdir/01.script" 2>/dev/null)"
	assert_line_has "$first" "repeats=" "generate_variants: вариант содержит repeats"
	if [ "$first" = "$(z2_get_script v7)" ]; then
		echo "FAIL: generate_variants: вариант совпадает с исходным"
		FAILS=$((FAILS + 1))
	else
		echo "ok: generate_variants: вариант отличается от исходного"
	fi

	# smart_synthesize_profile: выбирает вариант, превысивший лучший готовый
	printf v7 > "$TEST_TMP/v7_section_name"
	: > "$TEST_TMP/created_sections"
	z2_sections() { cat "$TEST_TMP/all_sections" 2>/dev/null; }
	printf 'v7\n' > "$TEST_TMP/all_sections"
	z2_add_auto_section() {
		printf '%s\n' "$1" >> "$TEST_TMP/created_sections"
		printf '%s\n' "$1" >> "$TEST_TMP/all_sections"
		return 0
	}
	engine_strategy_set() { printf '%s' "$2" > "$TEST_TMP/synth_state"; return 0; }
	probe_urls() {
		local list="$1" log="$2" st s i
		st="$(cat "$TEST_TMP/synth_state" 2>/dev/null)"
		case "$st" in
			*_1) s=10 ;;
			*_2) s=9 ;;
			*) s=9 ;;
		esac
		: > "$log"
		i=1
		while [ "$i" -le 12 ]; do
			if [ "$i" -le "$s" ]; then printf '[ OK ] h%s\n' "$i" >> "$log"; else printf '[FAIL] h%s (timeout)\n' "$i" >> "$log"; fi
			i=$((i + 1))
		done
		printf '%s/12' "$s"
	}
	printf '[ OK ] h1\n' > "$TEST_TMP/ctrl_synth.log"
	printf '[FAIL] h9 (timeout)\n' > "$TEST_TMP/ctrl_synth.log"
	printf '[ OK ] h1\n' > "$TEST_TMP/best_synth.log"
	printf 'h1|https://h1/\n' > "$TEST_TMP/synth_urls.txt"
	DROB_SYNTH_MAX=2
	export DROB_SYNTH_MAX
	: > "$TEST_TMP/synth.log"
	: > "$TEST_TMP/synth.res"
	smart_synthesize_profile general_tls "$TEST_TMP/synth_urls.txt" 7 5 v2 9 9/12 "$TEST_TMP/best_synth.log" "$TEST_TMP/ctrl_synth.log" "$TEST_TMP/synth.log" "$TEST_TMP/synth.res" "" 12
	assert_eq "$(cat "$TEST_TMP/synth.res")" "drob_auto_general_tls_1 10 10/12" "synthesize выбирает лучшую drob_auto-стратегию"

	# z2_apply_desired: удаляет невыбранные drob_auto_* и выставляет enabled
	: > "$TEST_TMP/uci.log"
	uci() { echo "$*" >> "$TEST_TMP/uci.log"; return 0; }
	uci_sync_engine() { :; }
	engine_restart() { return 0; }
	z2_apply_desired "$(printf 'v7\ndrob_auto_general_tls_1\n')"
	out="$(cat "$TEST_TMP/uci.log")"
	assert_line_has "$out" "delete zapret2.drob_auto_general_tls_2" "apply_desired: удаляет невыбранный drob_auto"
	assert_line_lacks "$out" "delete zapret2.drob_auto_general_tls_1" "apply_desired: сохраняет выбранный drob_auto"
	assert_line_has "$out" "zapret2.v7.enabled=1" "apply_desired: включает v7"
	assert_line_has "$out" "zapret2.drob_auto_general_tls_2.enabled=0" "apply_desired: выключает прочие"
	assert_line_has "$out" "commit zapret2" "apply_desired: commit"
}

test_synthesis

test_regressions() {
	local out n rc
	# Finding 4: полный набор документированных значений мутаций.
	rm -rf "$TEST_TMP/var_v3" "$TEST_TMP/var_v1"
	smart_generate_variants general_tls v3 "" "$TEST_TMP/var_v3" 50 >/dev/null
	out="$(grep -Rh 'repeats=' "$TEST_TMP/var_v3"/*.script 2>/dev/null)"
	assert_line_has "$out" "repeats=8" "mutations: для v3 пробуется repeats=8"
	smart_generate_variants general_tls v1 "" "$TEST_TMP/var_v1" 50 >/dev/null
	out="$(cat "$TEST_TMP/var_v1"/*.script 2>/dev/null)"
	assert_line_has "$out" "seqovl=654" "mutations: для v1 пробуется seqovl=654"

	# Finding 1: ошибка uci/engine_restart должна возвращать nonzero.
	z2_sections() { printf 'v7\n'; }
	uci_sync_engine() { :; }
	engine_restart() { return 0; }
	uci() { return 0; }
	z2_apply_desired "v7" >/dev/null 2>&1; rc=$?
	assert_eq "$rc" "0" "apply_desired: успешный путь rc=0"
	uci() { return 1; }
	z2_apply_desired "v7" >/dev/null 2>&1; rc=$?
	assert_eq "$([ "$rc" -ne 0 ] && echo fail || echo ok)" "fail" "apply_desired: ошибка uci → nonzero"
	uci() { return 0; }
	engine_restart() { return 1; }
	z2_apply_desired "v7" >/dev/null 2>&1; rc=$?
	assert_eq "$([ "$rc" -ne 0 ] && echo fail || echo ok)" "fail" "apply_desired: ошибка restart → nonzero"
	engine_restart() { return 0; }

	# Finding 6: даже при 0/12 у готовых кандидатов шаблон сохраняется для синтеза.
	printf 'a|https://a/\n' > "$TEST_TMP/zero_urls.txt"
	z2_sections() { printf 'v1\nv2\n'; }
	engine_strategy_set() { return 0; }
	probe_urls() { printf '[FAIL] a (timeout)\n' > "$2"; printf '0/1'; }
	: > "$TEST_TMP/zero.res"
	smart_eval_profile general_tls "$TEST_TMP/zero_urls.txt" 0 0 "$TEST_TMP/zero.log" "$TEST_TMP/zero.res" >/dev/null 2>&1
	assert_eq "$(cat "$TEST_TMP/zero.res")" "v1 0 1 0/1 0" "eval_profile: при нулевых результатах сохраняет шаблон v1"
}

test_regressions

test_latency_selection() {
	local out sc
	# Перезагружаем библиотеку, чтобы вернуть настоящие функции после заглушек.
	. "$TEST_TMP/lib.sh"
	init_colors
	DROB_TMP="$TEST_TMP/tmp"
	DROB_Z2_CONFIG="$TEST_TMP/zapret2.conf"
	export DROB_TMP DROB_Z2_CONFIG
	# probe_urls: средняя задержка по успешным доменам в мс
	cat > "$TEST_TMP/probe2.txt" <<'EOF'
a|https://a/
b|https://b/
EOF
	probe_entry() {
		local entry="$1" out="$2" label="${1%%|*}"
		printf '[ OK ] %s\n' "$label" > "$out.line"
		: > "$out.ok"
		case "$label" in
			a) printf '0.100' > "$out.time" ;;
			*) printf '0.300' > "$out.time" ;;
		esac
		return 0
	}
	: > "$TEST_TMP/probe2.log"
	sc="$(probe_urls "$TEST_TMP/probe2.txt" "$TEST_TMP/probe2.log")"
	assert_eq "$sc" "2/2" "probe_urls: счётчик ok/total"
	assert_eq "$(cat "$TEST_TMP/probe2.log.avg" 2>/dev/null)" "200" "probe_urls: средняя задержка 200 мс"

	# smart_eval_profile: при равном числе ok выбирает более быструю стратегию
	z2_sections() { printf 'v1\nv2\n'; }
	engine_strategy_set() { printf '%s' "$2" > "$TEST_TMP/lat_state"; return 0; }
	probe_urls() {
		local st avg
		st="$(cat "$TEST_TMP/lat_state" 2>/dev/null)"
		case "$st" in
			v1) avg=500 ;;
			*) avg=120 ;;
		esac
		printf '[ OK ] a\n[ OK ] b\n[ OK ] c\n[ OK ] d\n' > "$2"
		printf '%s' "$avg" > "$2.avg"
		printf '4/4'
	}
	printf 'a|https://a/\nb|https://b/\nc|https://c/\nd|https://d/\n' > "$TEST_TMP/lat_urls.txt"
	: > "$TEST_TMP/lat.log"; : > "$TEST_TMP/lat.res"
	smart_eval_profile general_tls "$TEST_TMP/lat_urls.txt" 2 2 "$TEST_TMP/lat.log" "$TEST_TMP/lat.res" >/dev/null 2>&1
	assert_eq "$(cat "$TEST_TMP/lat.res")" "v2 4 4 4/4 1" "smart_eval: при равных ok выбирает быструю v2"
	out="$(init_colors; test_print_score "v2" "4/4" 120)"
	assert_line_has "$out" "0.12" "test_print_score показывает среднюю задержку"
}

test_latency_selection

test_smart_autopick_flow() {
	local out logf
	rm -f "$TEST_TMP/desired" "$TEST_TMP/state" "$TEST_TMP/mode"
	DROB_TEST_DOMAINS="a.test b.test c.test d.test"
	DROB_TEST_NO_FETCH=1
	DROB_TEST_PARALLEL=2
	export DROB_TEST_DOMAINS DROB_TEST_NO_FETCH DROB_TEST_PARALLEL
	z2_sections() {
		printf '%s\n' V_circular v1 v2 Yt Yv05 Yv06 Discord_fixed Discord_MAIN_v1 discord_media_fixed discord_udp Youtube_UDP games_tcp games_udp
	}
	engine_installed() { return 0; }
	engine_strategy_current() {
		if [ -f "$TEST_TMP/desired" ]; then
			tr '\n' ',' < "$TEST_TMP/desired" | sed 's/,$//'
		else
			printf 'Discord_fixed,discord_media_fixed,Yt,discord_udp,Youtube_UDP,V_circular,games_tcp,games_udp\n'
		fi
	}
	engine_strategy_display() { engine_strategy_current "$1" | tr ',' '+'; }
	engine_strategy_set() { printf '%s' "$2" > "$TEST_TMP/state"; return 0; }
	engine_running() { return 0; }
	engine_stop() { printf 'stopped' > "$TEST_TMP/state"; return 0; }
	engine_start() { printf 'current' > "$TEST_TMP/state"; return 0; }
	engine_restart() { return 0; }
	sleep() { :; }
	uci_sync_engine() { :; }
	z2_apply_desired() { printf '%s\n' "$1" > "$TEST_TMP/desired"; printf 'applied' > "$TEST_TMP/state"; return 0; }
	probe_urls() {
		local list="$1" log="$2" st grp s i
		st="$(cat "$TEST_TMP/state" 2>/dev/null)"
		case "$list" in
			*test-urls-general*) grp=general ;;
			*test-urls-youtube*) grp=youtube ;;
			*test-urls-discord*) grp=discord ;;
			*) grp=general ;;
		esac
		if [ -f "$TEST_TMP/mode" ] && [ "$(cat "$TEST_TMP/mode")" = allopen ]; then
			case "$st" in stopped|current) s=4 ;; *) s=1 ;; esac
		else
			case "$st" in
				stopped) s=1 ;;
				current) case "$grp" in general) s=2 ;; youtube) s=1 ;; discord) s=1 ;; esac ;;
				v1) s=2 ;;
				v2) s=4 ;;
				Yv05) s=3 ;;
				Yv06) s=2 ;;
				Discord_MAIN_v1) s=3 ;;
				Discord_fixed) s=2 ;;
				*) s=1 ;;
			esac
		fi
		: > "$log"
		i=1
		while [ "$i" -le 4 ]; do
			if [ "$i" -le "$s" ]; then printf '[ OK ] h%s\n' "$i" >> "$log"; else printf '[FAIL] h%s (dns)\n' "$i" >> "$log"; fi
			i=$((i + 1))
		done
		printf '%s/4' "$s"
	}
	printf 'current' > "$TEST_TMP/state"
	: > "$TEST_TMP/flow.out"
	z2_smart_autopick "" >> "$TEST_TMP/flow.out" 2>&1
	out="$(cat "$TEST_TMP/desired" 2>/dev/null)"
	assert_line_has "$out" "v2" "smart flow: выбран общий v2"
	assert_line_has "$out" "Yv05" "smart flow: выбран YouTube Yv05"
	assert_line_has "$out" "Discord_MAIN_v1" "smart flow: выбран Discord_MAIN_v1"
	assert_line_has "$out" "discord_media_fixed" "smart flow: discord_media сохранён"
	assert_line_has "$out" "discord_udp" "smart flow: discord_voice сохранён"
	assert_line_has "$out" "Youtube_UDP" "smart flow: youtube_quic сохранён"
	assert_line_has "$out" "games_tcp" "smart flow: games_tcp сохранён"
	assert_line_has "$out" "games_udp" "smart flow: games_udp сохранён"
	assert_line_lacks "$out" "V_circular" "smart flow: старый general заменён"
	assert_line_lacks "$out" "Discord_fixed" "smart flow: старый discord заменён"
	assert_line_lacks "$out" "Yt" "smart flow: старый youtube заменён"

	# mode=all вызывает синтез и учитывает выбранную drob_auto-секцию.
	rm -f "$TEST_TMP/desired" "$TEST_TMP/synth_args"
	printf current > "$TEST_TMP/state"
	smart_synthesize_profile() {
		printf '%s\n' "$1" >> "$TEST_TMP/synth_args"
		if [ "$1" = general_tls ]; then
			printf 'drob_auto_general_tls_1 4 4/4\n' > "${11}"
		else
			printf '%s 0 0/0\n' "-" > "${11}"
		fi
		return 0
	}
	z2_smart_autopick all 1 >> "$TEST_TMP/flow.out" 2>&1
	out="$(cat "$TEST_TMP/desired" 2>/dev/null)"
	assert_line_has "$out" "drob_auto_general_tls_1" "smart flow all: выбранная своя стратегия в композите"
	assert_line_has "$(cat "$TEST_TMP/synth_args" 2>/dev/null)" "general_tls" "smart flow all: синтез вызван для general_tls"
	assert_line_has "$(cat "$TEST_TMP/synth_args" 2>/dev/null)" "youtube_tls" "smart flow all: синтез вызван для youtube_tls"

	# Finding 1: ошибка применения приводит к restore и возврату ошибки.
	rm -f "$TEST_TMP/desired" "$TEST_TMP/restore_called" "$TEST_TMP/mode"
	printf current > "$TEST_TMP/state"
	z2_apply_desired() { return 1; }
	smart_restore_backup() { echo yes > "$TEST_TMP/restore_called"; return 0; }
	z2_smart_autopick "" >/dev/null 2>&1; rc=$?
	assert_eq "$([ "$rc" -ne 0 ] && echo fail || echo ok)" "fail" "smart flow: ошибка apply → nonzero"
	assert_eq "$(cat "$TEST_TMP/restore_called" 2>/dev/null)" "yes" "smart flow: при ошибке apply вызывается restore"

	# Finding 2: пустой конфиг / нет тестируемых стратегий — ошибка до сети и изменений.
	rm -f "$TEST_TMP/desired" "$TEST_TMP/stopped_marker"
	z2_sections() { :; }
	engine_stop() { echo stopped > "$TEST_TMP/stopped_marker"; return 0; }
	z2_smart_autopick "" >/dev/null 2>&1; rc=$?
	assert_eq "$([ "$rc" -ne 0 ] && echo fail || echo ok)" "fail" "smart flow: пустой конфиг → ошибка"
	assert_eq "$([ -f "$TEST_TMP/stopped_marker" ] && echo yes || echo no)" "no" "smart flow: при пустом конфиге сервис не останавливается"
	z2_sections() { printf 'games_tcp\n'; }
	z2_smart_autopick "" >/dev/null 2>&1; rc=$?
	assert_eq "$([ "$rc" -ne 0 ] && echo fail || echo ok)" "fail" "smart flow: нет тестируемых профилей → ошибка"

	# Восстанавливаем заглушки для сценария allopen.
	z2_sections() {
		printf '%s\n' V_circular v1 v2 Yt Yv05 Yv06 Discord_fixed Discord_MAIN_v1 discord_media_fixed discord_udp Youtube_UDP games_tcp games_udp
	}
	engine_stop() { printf 'stopped' > "$TEST_TMP/state"; return 0; }
	z2_apply_desired() { printf '%s\n' "$1" > "$TEST_TMP/desired"; printf 'applied' > "$TEST_TMP/state"; return 0; }
	smart_restore_backup() {
		trap - INT TERM HUP 2>/dev/null || true
		uci_sync_engine 2>/dev/null || true
		return 0
	}

	# Если всё открывается без Zapret2 — конфиг не применяем.
	rm -f "$TEST_TMP/desired"
	printf allopen > "$TEST_TMP/mode"
	printf current > "$TEST_TMP/state"
	z2_smart_autopick "" >> "$TEST_TMP/flow.out" 2>&1
	assert_eq "$([ -f "$TEST_TMP/desired" ] && echo exists || echo absent)" "absent" "smart flow: контроль 100% — без изменений"
	logf="$TEST_TMP/tmp/autopick-zapret2.log"
	assert_eq "$([ -s "$logf" ] && echo yes || echo no)" "yes" "smart flow: журнал записан"
}

test_smart_autopick_flow

if [ "$FAILS" -ne 0 ]; then
	echo "FAILURES: $FAILS"
	exit 1
fi
echo "ALL TESTS PASSED"
