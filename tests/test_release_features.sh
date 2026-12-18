#!/bin/sh
# Тесты новых возможностей релиза 1.0.0: настройки, самообновление, каталоги, композер, RKN.
set -u

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
TEST_TMP="${TMPDIR:-/tmp}/drob-release-test.$$"
cleanup() { rm -rf "$TEST_TMP"; }
trap cleanup EXIT INT TERM
mkdir -p "$TEST_TMP/data" "$TEST_TMP/tmp" "$TEST_TMP/bin"

sed '/^main "\$@"$/d' "$ROOT/drob" > "$TEST_TMP/lib.sh"
awk "/<<'DROB_Z2_CONF'/{f=1;next} /^DROB_Z2_CONF\$/{f=0} f" "$ROOT/drob" > "$TEST_TMP/zapret2.conf"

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
DROB_TMP="$TEST_TMP/tmp"
DROB_DATA_DIR="$TEST_TMP/data"
DROB_SETTINGS_FILE="$DROB_DATA_DIR/settings"
DROB_BACKUP_DIR="$TEST_TMP/backups"
DROB_Z2_CONFIG="$TEST_TMP/zapret2.conf"
export DROB_TMP DROB_DATA_DIR DROB_SETTINGS_FILE DROB_BACKUP_DIR DROB_Z2_CONFIG
export DROB_NO_AUTO_REFRESH=1 DROB_NO_SELF_UPDATE=1

test_settings_and_self_update() {
	local out rc target selfp
	assert_eq "$(drob_setting_get branch main)" "main" "setting default branch=main"
	drob_setting_set branch dev
	assert_eq "$(drob_setting_get branch main)" "dev" "setting branch=dev"
	drob_setting_set branch badbranch
	assert_eq "$(self_branch)" "main" "некорректная ветка → main"
	drob_setting_set branch dev
	assert_eq "$(self_branch)" "dev" "self_branch=dev"

	# Подготовка временного "установленного" drob.
	selfp="$TEST_TMP/bin/drob"
	cp "$ROOT/drob" "$selfp"; chmod +x "$selfp"
	DROB_SELF_PATH="$selfp"; export DROB_SELF_PATH

	# dev: имитируем API коммита и raw dev/drob.
	: > "$TEST_TMP/urls.log"
	http_get() {
		printf '%s\n' "$1" >> "$TEST_TMP/urls.log"
		case "$1" in
			*api.github.com/repos/*/commits/dev*)
				printf '{\n  "sha": "0123456789abcdef0123456789abcdef01234567"\n}\n' > "$2"; return 0 ;;
			*raw.githubusercontent.com/*/0123456789abcdef0123456789abcdef01234567/drob)
				printf '#!/bin/sh\nDROB_VERSION="1.0.1-dev"\necho test\n' > "$2"; return 0 ;;
			*) return 1 ;;
		esac
	}
	self_update_apply 1 >/dev/null 2>&1; rc=$?
	assert_eq "$rc" "0" "self-update dev: успешное обновление"
	assert_contains "$(cat "$selfp")" 'DROB_VERSION="1.0.1-dev"' "self-update dev: скрипт заменён на dev"
	assert_eq "$(drob_setting_get self_id "")" "0123456789abcdef0123456789abcdef01234567" "self-update dev: сохранён sha коммита"
	assert_eq "$(drob_setting_get branch main)" "dev" "self-update: ветка не изменилась"
	assert_contains "$(cat "$TEST_TMP/urls.log")" "raw.githubusercontent.com/exlocus/drob/0123456789abcdef0123456789abcdef01234567/drob" "self-update dev: raw по неизменяемому sha"
	assert_eq "$([ -n "$(drob_setting_get self_sum '')" ] && echo set || echo empty)" "set" "self-update: сохранена контрольная сумма файла"

	# Повторно с тем же sha — не перезаписываем и сообщаем, что актуально.
	out="$(self_update_apply 1 2>&1)"; rc=$?
	assert_eq "$rc" "0" "self-update dev повторно: rc=0"
	assert_contains "$out" "последн" "self-update dev повторно: сообщение об актуальности"

	# Повреждённый локальный файл при совпадающем self_id должен быть восстановлен.
	printf 'broken\n' > "$selfp"
	self_update_apply 1 >/dev/null 2>&1; rc=$?
	assert_eq "$rc" "0" "self-update: повреждённый файл переустановлен"
	assert_contains "$(cat "$selfp")" 'DROB_VERSION="1.0.1-dev"' "self-update: содержимое восстановлено"

	# dev с SHA-256 (64 hex) — как в репозитории exlocus/drob.
	drob_setting_set branch dev
	printf '#!/bin/sh\nDROB_VERSION="1.0.0"\necho old\n' > "$selfp"
	printf '# old %s\n' "$(date +%s)" >> "$selfp"
	http_get() {
		case "$1" in
			*api.github.com/repos/*/commits/dev*)
				printf '{\n  "sha": "c3b0eec49ff6b98b62c9cb97716b5958aada3af3762a2a19349e4b2a76d8044d"\n}\n' > "$2"; return 0 ;;
			*raw.githubusercontent.com/*/c3b0eec49ff6b98b62c9cb97716b5958aada3af3762a2a19349e4b2a76d8044d/drob)
				printf '#!/bin/sh\nDROB_VERSION="2.0.0-dev"\necho new\n' > "$2"; return 0 ;;
			*) return 1 ;;
		esac
	}
	self_update_apply 1 >/dev/null 2>&1; rc=$?
	assert_eq "$rc" "0" "self-update dev SHA-256: успешное обновление"
	assert_contains "$(cat "$selfp")" 'DROB_VERSION="2.0.0-dev"' "self-update dev SHA-256: скрипт заменён"
	assert_eq "$(drob_setting_get self_id "")" "c3b0eec49ff6b98b62c9cb97716b5958aada3af3762a2a19349e4b2a76d8044d" "self-update dev SHA-256: сохранён 64-символьный sha"

	# main: берём последний релиз (tag_name) и raw по тегу.
	drob_setting_set branch main
	http_get() {
		case "$1" in
			*api.github.com/repos/*/releases/latest*)
				printf '{"tag_name":"v1.2.3"}\n' > "$2"; return 0 ;;
			*raw.githubusercontent.com/*/v1.2.3/drob*)
				printf '#!/bin/sh\nDROB_VERSION="1.2.3"\necho release\n' > "$2"; return 0 ;;
			*) return 1 ;;
		esac
	}
	self_update_apply 1 >/dev/null 2>&1; rc=$?
	assert_eq "$rc" "0" "self-update main: успешное обновление"
	assert_contains "$(cat "$selfp")" 'DROB_VERSION="1.2.3"' "self-update main: взят релиз v1.2.3"
	assert_eq "$(drob_setting_get self_id "")" "v1.2.3" "self-update main: сохранён тег релиза"

	# main без GitHub Release: тег из /tags и raw по commit sha.
	http_get() {
		case "$1" in
			*api.github.com/repos/*/releases/latest*) return 22 ;;
			*api.github.com/repos/*/tags)
				printf '[\n  {\n    "name": "v1.3.0",\n    "commit": {\n      "sha": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"\n    }\n  }\n]\n' > "$2"; return 0 ;;
			*raw.githubusercontent.com/*/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/drob)
				printf '#!/bin/sh\nDROB_VERSION="1.3.0"\necho tag\n' > "$2"; return 0 ;;
			*) return 1 ;;
		esac
	}
	self_update_apply 1 >/dev/null 2>&1; rc=$?
	assert_eq "$rc" "0" "self-update main tags fallback: успешное обновление"
	assert_contains "$(cat "$selfp")" 'DROB_VERSION="1.3.0"' "self-update main tags fallback: raw по sha тега"
	assert_eq "$(drob_setting_get self_id "")" "v1.3.0" "self-update main tags fallback: сохранён тег"

	# Битый/HTML файл не должен заменить рабочий скрипт.
	before="$(cat "$selfp")"
	http_get() {
		case "$1" in
			*api.github.com/repos/*/releases/latest*)
				printf '{"tag_name":"v9.9.9"}\n' > "$2"; return 0 ;;
			*) printf '<!DOCTYPE html><html>err</html>\n' > "$2"; return 0 ;;
		esac
	}
	self_update_apply 1 >/dev/null 2>&1; rc=$?
	assert_eq "$([ "$rc" -ne 0 ] && echo fail || echo ok)" "fail" "self-update: битый скрипт отклонён"
	assert_eq "$(cat "$selfp")" "$before" "self-update: рабочий скрипт не повреждён"

	# Автопроверка не должна запускаться при DROB_NO_SELF_UPDATE=1.
	http_get() { echo CALLED > "$TEST_TMP/self_called"; return 1; }
	maybe_self_update >/dev/null 2>&1
	assert_eq "$([ -f "$TEST_TMP/self_called" ] && echo called || echo notcalled)" "notcalled" "maybe_self_update: уважает DROB_NO_SELF_UPDATE"
}

test_settings_and_self_update

test_show_drob_settings() {
	local out
	drob_setting_set self_checked 1797628102
	drob_setting_set data_checked 1797628103
	out="$(show_drob_settings 2>&1)"
	assert_contains "$out" "Последняя проверка" "show_drob_settings: последняя проверка"
	assert_not_contains "$out" "1797628102" "show_drob_settings: дата без дубля epoch"
	assert_contains "$out" "Данные обновлены" "show_drob_settings: дата обновления данных"
}

test_show_drob_settings

test_data_parsers() {
	local out body dir="$TEST_TMP/fs" up="$TEST_TMP/up.conf" loc="$TEST_TMP/loc.conf" merged="$TEST_TMP/merged.conf"
	# Извлечение тела стратегии из каталога формата Zapret Manager.
	cat > "$TEST_TMP/cat.txt" <<'EOF'
#v1
--filter-tcp=443
--dpi-desync=split2
#v2
--filter-tcp=443
--dpi-desync=fake
EOF
	body="$(data_catalog_body "$TEST_TMP/cat.txt" v1)"
	assert_contains "$body" "--dpi-desync=split2" "catalog_body: тело v1"
	assert_not_contains "$body" "--dpi-desync=fake" "catalog_body: не захватывает следующую стратегию"
	assert_eq "$(data_catalog_body "$TEST_TMP/cat.txt" nope)" "" "catalog_body: отсутствующая пуста"

	# Парсер Flowseal .bat.
	mkdir -p "$dir"
	cat > "$dir/general (ALT).bat" <<'EOF'
@echo off
--filter-tcp=443 --hostlist="%LISTS%list-google.txt" --dpi-desync=fake,multisplit --dpi-desync-fake-tls="%BIN%tls_test.bin" --dpi-desync-split-seqovl-pattern="%BIN%tls_clienthello_www_google_com.bin" --new ^
EOF
	parse_flowseal_dir "$dir" "$TEST_TMP/flow.txt"
	out="$(cat "$TEST_TMP/flow.txt")"
	assert_contains "$out" "#Flowseal_ALT" "flowseal: имя стратегии"
	assert_contains "$out" "--dpi-desync=fake,multisplit" "flowseal: desync строки"
	assert_contains "$out" "/opt/zapret/files/fake/tls_test.bin" "flowseal: путь fake из %BIN%"
	assert_contains "$out" "/opt/zapret/ipset/zapret-hosts-google.txt" "flowseal: путь hostlist google"
	assert_not_contains "$out" "%BIN%" "flowseal: не осталось %BIN%"
	assert_not_contains "$out" "%LISTS%" "flowseal: не осталось %LISTS%"

	# Слияние конфига Zapret2 с upstream.
	cat > "$up" <<'EOF'
config zapret2 'main'
	option nfqws_ports_tcp '990'

config strategy 'OldS'
	option enabled '0'
	option port '443'
	list hostlist 'list_hosts_youtube'
	option script '--payload=tls_client_hello
--lua-desync=new_upstream'

config strategy 'NewS'
	option enabled '1'
	option port '443'
	option script '--payload=tls_client_hello
--lua-desync=bnew'

config blob 'blob_new'
	option path '/opt/zapret2/files/fake/new.bin'
	option enabled '1'

config list 'list_new'
	option path '/opt/zapret2/ipset/new.txt'

config finder 'finder'
	option enabled '1'
EOF
	cat > "$loc" <<'EOF'
config zapret2 'main'
	option nfqws_ports_tcp '80,443'

config strategy 'OldS'
	option enabled '1'
	option port '443'
	option script '--old'

config strategy 'drob_auto_test'
	option enabled '1'
	option script '--custom_auto'

config blob 'blob_old'
	option path '/opt/zapret2/files/fake/old.bin'
	option enabled '1'
EOF
	z2_merge_configs "$up" "$loc" "$merged"
	out="$(cat "$merged")"
	assert_contains "$out" "option nfqws_ports_tcp '80,443'" "merge: main из local сохранён"
	assert_not_contains "$out" "option nfqws_ports_tcp '990'" "merge: main upstream не перезаписал"
	assert_contains "$out" "--lua-desync=new_upstream" "merge: существующая стратегия обновлена"
	assert_not_contains "$out" "option script '--old'" "merge: старый script заменён"
	assert_contains "$out" "config strategy 'NewS'" "merge: новая стратегия добавлена"
	assert_contains "$out" "config strategy 'drob_auto_test'" "merge: локальная auto-секция сохранена"
	assert_contains "$out" "blob_new" "merge: новый blob добавлен"
	assert_contains "$out" "list_new" "merge: новый list добавлен"
	assert_contains "$out" "blob_old" "merge: старый blob сохранён"
	# enabled у OldS должен остаться локальным '1' (не '0' из upstream).
	old_block="$(awk "/^config strategy 'OldS'/{f=1} f{print} f&&/^config /&&!/OldS/{exit}" "$merged")"
	assert_contains "$old_block" "option enabled '1'" "merge: enabled существующей секции сохранён"
}

test_data_parsers

test_z1_composer() {
	local out ports
	mkdir -p "$DROB_DATA_DIR"
	cat > "$DROB_DATA_DIR/str-v.txt" <<'EOF'
#v7
--filter-tcp=443
--hostlist-exclude=/opt/zapret/ipset/zapret-hosts-user-exclude.txt
--dpi-desync=fake,multisplit
EOF
	cat > "$DROB_DATA_DIR/str-youtube.txt" <<'EOF'
#Yv05
--filter-tcp=443
--hostlist=/opt/zapret/ipset/zapret-hosts-google.txt
--dpi-desync=multisplit
EOF
	cat > "$DROB_DATA_DIR/str-discord.txt" <<'EOF'
#Dv3
--filter-tcp=2053,2083,2087,2096,8443
--hostlist-domains=discord.media
--dpi-desync=fake
EOF
	cat > "$DROB_DATA_DIR/str-gvideo.txt" <<'EOF'
#gVideo2
--filter-tcp=443
--hostlist-domains=googlevideo.com
--dpi-desync=multidisorder
EOF
	cat > "$DROB_DATA_DIR/flowseal.txt" <<'EOF'
#Flowseal_ALT
--filter-tcp=443
--dpi-desync=fake
EOF
	assert_contains "$(z1_get_body v7)" "--hostlist-exclude" "z1_get_body v7 из кэша"
	assert_contains "$(z1_get_body Flowseal_ALT)" "--dpi-desync=fake" "z1_get_body Flowseal"
	z1_build_block "$TEST_TMP/z1blk" v7 Yv05 Dv3 gVideo2
	out="$(cat "$TEST_TMP/z1blk")"
	assert_contains "$out" "#v7" "z1 block: маркер v7"
	assert_contains "$out" "#Yv05" "z1 block: маркер Yv05"
	assert_contains "$out" "#Dv3" "z1 block: маркер Dv3"
	assert_contains "$out" "#gVideo2" "z1 block: маркер gVideo2"
	assert_contains "$out" "--filter-l7=discord,stun" "z1 block: Discord voice блок"
	assert_contains "$out" "--new" "z1 block: разделитель --new"
	ports="$(z1_ports_for_block "$TEST_TMP/z1blk")"
	assert_contains "${ports%%|*}" "2053,2083,2087,2096,8443" "z1 ports: Discord TCP порты"
	assert_contains "${ports#*|}" "19294-19344,50000-50100" "z1 ports: Discord UDP порты"
	# Нельзя две основные стратегии.
	if z1_build_block "$TEST_TMP/z1bad" v1 v2 >/dev/null 2>&1; then
		echo "FAIL: z1 block: две основные стратегии должны отклоняться"; FAILS=$((FAILS + 1))
	else
		echo "ok: z1 block: две основные стратегии отклоняются"
	fi
	# z1_current_parts на тестовом конфиге.
	cat > "$TEST_TMP/zapret.conf" <<'EOF'
config zapret 'config'
	option NFQWS_OPT '
#v7
--filter-tcp=443
--new
#Yv05
--filter-tcp=443
'
EOF
	assert_eq "$(z1_current_parts "$TEST_TMP/zapret.conf")" "v7,Yv05" "z1_current_parts: разбор маркеров"
	# Реальный UCI-формат zapret-openwrt: значение начинается в строке option.
	cat > "$TEST_TMP/zapret-inline.conf" <<'EOF'
config main 'config'
	option NFQWS_OPT '#v7
--filter-tcp=443
--hostlist-exclude=/opt/zapret/ipset/zapret-hosts-user-exclude.txt
--dpi-desync=fake,multisplit
--new
#Yv05
--filter-tcp=443
--dpi-desync=multisplit'
EOF
	assert_eq "$(z1_current_parts "$TEST_TMP/zapret-inline.conf")" "v7,Yv05" "z1_current_parts: значение в строке option"
	assert_contains "$(z1_opt_body_from_file "$TEST_TMP/zapret-inline.conf")" "--dpi-desync=fake,multisplit" "z1_opt_body_from_file: inline-формат"
	# Однострочное значение в кавычках.
	cat > "$TEST_TMP/zapret-one.conf" <<'EOF'
config main 'config'
	option NFQWS_OPT '--comment=Strategy__v4 --filter-tcp=443'
EOF
	assert_eq "$(z1_current_parts "$TEST_TMP/zapret-one.conf")" "v4" "z1_current_parts: однострочный старый формат"
}

test_z1_composer

test_rkn_and_refresh() {
	local f="$TEST_TMP/z1opt.txt" n i out
	cat > "$f" <<'EOF'
#v7
--filter-tcp=443
--hostlist-exclude=/opt/zapret/ipset/zapret-hosts-user-exclude.txt
--dpi-desync=fake
EOF
	rkn_patch_body_file on "$f"
	out="$(cat "$f")"
	assert_contains "$out" "--hostlist=/opt/zapret/ipset/zapret-hosts-user.txt" "rkn patch on: hostlist user"
	assert_contains "$out" "--hostlist=/opt/zapret/ipset/zapret-hosts-rkn.txt" "rkn patch on: hostlist rkn"
	assert_not_contains "$out" "hostlist-exclude" "rkn patch on: exclude заменён"
	if rkn_patch_body_file on "$f"; then
		echo "ok: rkn patch on повторно: идемпотентно"
	else
		echo "FAIL: rkn patch on повторно должен быть идемпотентным"; FAILS=$((FAILS + 1))
	fi
	rkn_patch_body_file off "$f"
	out="$(cat "$f")"
	assert_contains "$out" "--hostlist-exclude=/opt/zapret/ipset/zapret-hosts-user-exclude.txt" "rkn patch off: exclude восстановлен"
	assert_not_contains "$out" "zapret-hosts-rkn" "rkn patch off: rkn убран"
	if rkn_patch_body_file off "$f"; then
		echo "ok: rkn patch off повторно: идемпотентно"
	else
		echo "FAIL: rkn patch off повторно должен быть идемпотентным"; FAILS=$((FAILS + 1))
	fi
	# Файл без подходящих строк не должен включать режим РКН.
	printf '%s\n' '--filter-tcp=443' '--dpi-desync=fake' > "$f.bad"
	if rkn_patch_body_file on "$f.bad"; then
		echo "FAIL: rkn patch on без exclude должен отклоняться"; FAILS=$((FAILS + 1))
	else
		echo "ok: rkn patch on без exclude отклоняется"
	fi
	rm -f "$f.bad"

	# refresh_tests с имитацией GitHub data/
	http_get() {
		case "$1" in
			*/test-general-base.txt) printf 'a.example|https://a.example/\n' > "$2"; return 0 ;;
			*/test-youtube.txt) printf 'y.example|https://y.example/\n' > "$2"; return 0 ;;
			*/test-discord.txt) printf 'd.example|https://d.example/\n' > "$2"; return 0 ;;
			*) return 1 ;;
		esac
	}
	refresh_tests >/dev/null 2>&1
	assert_eq "$(cat "$DROB_DATA_DIR/test-youtube.txt" 2>/dev/null)" "y.example|https://y.example/" "refresh_tests: YouTube-список обновлён"
	DROB_TEST_NO_FETCH=1
	export DROB_TEST_NO_FETCH
	test_write_urls youtube "$TEST_TMP/yt.out"
	assert_eq "$(cat "$TEST_TMP/yt.out")" "y.example|https://y.example/" "test_write_urls: использует обновлённый кэш"

	# refresh_rkn: принимает полный список, отклоняет неполный
	http_get() {
		i=0
		: > "$2"
		while [ "$i" -lt 120 ]; do printf 'd%s.example\n' "$i" >> "$2"; i=$((i + 1)); done
		return 0
	}
	refresh_rkn >/dev/null 2>&1
	assert_eq "$(wc -l < "$DROB_DATA_DIR/rkn.txt" | tr -d ' ')" "120" "refresh_rkn: список сохранён"
	http_get() { printf 'one.example\n' > "$2"; return 0; }
	if refresh_rkn >/dev/null 2>&1; then
		echo "FAIL: refresh_rkn: неполный список должен отклоняться"; FAILS=$((FAILS + 1))
	else
		echo "ok: refresh_rkn: неполный список отклонён"
	fi
	assert_eq "$(wc -l < "$DROB_DATA_DIR/rkn.txt" | tr -d ' ')" "120" "refresh_rkn: прежний список сохранён"
}

test_rkn_and_refresh

if [ "$FAILS" -ne 0 ]; then
	echo "FAILURES: $FAILS"
	exit 1
fi
echo "ALL RELEASE TESTS PASSED"
