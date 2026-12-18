#!/bin/sh
# Регрессионные тесты интерактивных меню drob.
set -u

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
TEST_TMP="${TMPDIR:-/tmp}/drob-menu-test.$$"
cleanup() { rm -rf "$TEST_TMP"; }
trap cleanup EXIT INT TERM
mkdir -p "$TEST_TMP/tmp"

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
		*) echo "FAIL: $3: [$2] not found"; FAILS=$((FAILS + 1)) ;;
	esac
}
count_of() {
	printf '%s' "$1" | grep -o "$2" | wc -l | tr -d ' '
}

. "$TEST_TMP/lib.sh"
init_colors
DROB_TMP="$TEST_TMP/tmp"

# Заглушки, чтобы проверять только навигацию/очистку экрана.
screen_clear() { printf '<<CLEAR>>\n'; }
cmd_status() { echo '<<STATUS>>'; }
set_engine() { E="$1"; E_LABEL="$1"; E_UCI_CONFIG=/dev/null; E_SERVICE=zapret; }
engine_installed() { return 0; }
engine_running() { return 0; }
engine_autostart_on() { return 1; }
engine_installed_version() { echo 1.0.0; }
engine_strategy_display() { echo v7; }
engine_strategy_list() { printf 'v1\nv2\n'; }
pkg_installed() { return 1; }
show_lists() { echo 'список'; }
settings_show() { echo 'настройки'; }
list_backups() { echo '/backup.tar.gz'; }
doctor() { echo DOCTOR; }
update_all() { echo UPDATE; }
backup_engine() { :; }
restore_engine() { :; }

test_main_back_once() {
	local out rc
	out="$(printf '1\nb\nq\n' | menu_main 2>&1)"; rc=$?
	assert_eq "$rc" "0" "menu_main: один b из меню движка возвращает в главное и q выходит"
	assert_eq "$(count_of "$out" '<<CLEAR>>')" "3" "menu_main: очистка при входе, в подменю и при возврате"
	assert_eq "$(count_of "$out" '<<STATUS>>')" "2" "menu_main: главный экран перерисован после возврата"
}

test_menu_clear_calls() {
	local out
	out="$(printf 'b\n' | menu_engine zapret 2>&1)"
	assert_eq "$(count_of "$out" '<<CLEAR>>')" "1" "menu_engine: очищает экран"
	out="$(printf 'b\n' | menu_test zapret 2>&1)"
	assert_eq "$(count_of "$out" '<<CLEAR>>')" "1" "menu_test: очищает экран"
	out="$(printf 'b\n' | menu_strategy zapret 2>&1)"
	assert_eq "$(count_of "$out" '<<CLEAR>>')" "1" "menu_strategy: очищает экран"
	out="$(printf 'b\n' | menu_backups zapret 2>&1)"
	assert_eq "$(count_of "$out" '<<CLEAR>>')" "1" "menu_backups: очищает экран"
	out="$(printf 'b\n' | lists_menu zapret 2>&1)"
	assert_eq "$(count_of "$out" '<<CLEAR>>')" "1" "lists_menu: очищает экран"
	out="$(printf 'b\n' | settings_menu zapret 2>&1)"
	assert_eq "$(count_of "$out" '<<CLEAR>>')" "1" "settings_menu: очищает экран"
}

test_russian_back() {
	local out rc
	out="$(printf '1\nи\nq\n' | menu_main 2>&1)"; rc=$?
	assert_eq "$rc" "0" "назад по-русски (и) из меню движка"
	assert_eq "$(count_of "$out" '<<CLEAR>>')" "3" "русское и: возврат одним нажатием (3 очистки)"
	out="$(printf 'и\n' | menu_test zapret 2>&1)"; rc=$?
	assert_eq "$rc" "0" "назад по-русски (и) в подменю"
	assert_eq "$(count_of "$out" '<<CLEAR>>')" "1" "русское и: подменю очищено и закрыто"
}

test_main_back_once
test_menu_clear_calls
test_russian_back

if [ "$FAILS" -ne 0 ]; then
	echo "FAILURES: $FAILS"
	exit 1
fi
echo "ALL MENU TESTS PASSED"
