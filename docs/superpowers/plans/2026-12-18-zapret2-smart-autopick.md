# Zapret2 Smart Autopick Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Реализовать умный композитный подбор стратегий Zapret2 по профилям трафика с контрольным тестом, порогом улучшения и генерацией собственных стратегий при остатке заблокированных доменов.

**Architecture:** В `drob` добавляются чистые функции профилирования strategy-секций и оценки/сборки композита, отдельный `z2_smart_autopick`, генератор вариантов `script` и UCI-хелперы для `drob_auto_*` секций. Существующие `probe_urls`, доменные наборы и `engine_strategy_*` переиспользуются. Старое поведение для Zapret v1 сохраняется, для Zapret2 `autopick [all]` переключается на умный композит.

**Tech Stack:** POSIX shell / BusyBox ash, UCI (`/etc/config/zapret2`), nftables/nfqws2, curl, awk/sed.

**Spec:** `docs/superpowers/specs/2026-12-18-zapret2-smart-autopick-design.md`

## Global Constraints

- Только POSIX-shell/BusyBox ash; без bash-массивов, AUR и глобальных установок.
- Все изменения только в ветке `dev`; `main` не трогать; временные файлы в `/tmp/drob` и `.tmp/`.
- Поддерживать OpenWrt 24.10 (opkg) и 25.12 (apk), Zapret и Zapret2.
- Порог замены: `need = max(2, total*5/100)`; `DROB_SYNTH_MAX` по умолчанию 8, `0` отключает синтез.
- Сохранять текущие включённые секции нетestируемых профилей; fallback для пустых: `Youtube_UDP`, `discord_media_fixed`, `discord_udp`, `games_tcp`, `games_udp`.
- Все новые длинные строки выводить через `wrap_chain`/`wrap_text`/`kv_chain`, чтобы не ломать вёрстку.
- При прерывании/ошибке восстанавливать исходный `/etc/config/zapret2`.

## Review Focus

- Пустой/отсутствующий конфиг или отсутствие стратегий: команда должна завершиться с понятной ошибкой и не оставить Zapret2 сломанным.
- Все домены открыты без Zapret2 (контроль `N/N`): конфиг не меняется, ложного выбора нет.
- Секция с несколькими enabled-профилями (штатный композит из 8): умный подбор не должен выключать нетestируемые профили.
- Синтезированный вариант с синтаксической ошибкой `script`: nfqws2 не стартует, вариант удаляется, сервис возвращается на рабочий кандидат.
- Ctrl-C/ошибка посреди перебора: конфиг восстанавливается из бэкапа, сервис возвращается в рабочее состояние.
- Секции `drob_auto_*` от прошлых запусков: не должны накапливаться; невыбранные удаляются.

---

### Task 1: Профили стратегий и чистые хелперы

**Files:**
- Modify: `drob` (секция `# ── Тестирование и автоподбор`)
- Test: `tests/test_smart_autopick.sh` (новый)

**Interfaces:**
- `strategy_profile <engine> <section>` → `general_tls|youtube_tls|discord_main|youtube_quic|discord_media|discord_voice|games_tcp|games_udp|general_http|general_quic|dns`
- `profile_test_group <profile>` → `general|youtube|discord` или `1`
- `profile_label <profile>` → человекочитаемое имя
- `profile_fallback <profile>` → имя базовой секции или пусто
- `smart_need <total>` → `max(2, total*5/100)`
- `strategy_category <engine> <section>` сохраняет прежний контракт, реализуется через `strategy_profile`.
- `DROB_Z2_CONFIG` (по умолчанию `/etc/config/zapret2`) для чтения секций в `z2_strategy_block`.

- [ ] **Step 1: Написать падающий тест классификации** в `tests/test_smart_autopick.sh`: извлечь 57 секций из heredoc `DROB_Z2_CONF` во временный конфиг, проверить счётчики профилей `general_tls=17, youtube_tls=19, discord_main=3, discord_media=3, discord_voice=2, youtube_quic=3, games_tcp=2, games_udp=3, general_http=1, general_quic=2, dns=2`, `smart_need 54=2`, `smart_need 32=2`, `smart_need 12=2`.
- [ ] **Step 2: Запустить тест** — ожидается FAIL (функций нет).
- [ ] **Step 3: Реализовать** `strategy_profile`, `strategy_category` через профиль, `profile_test_group`, `profile_label`, `profile_fallback`, `smart_need`; заменить путь в `z2_strategy_block` на `$DROB_Z2_CONFIG`.
- [ ] **Step 4: Запустить тест** — PASS; проверить `sh -n drob`.
- [ ] **Step 5: Commit** `Add Zapret2 strategy profiles and helpers`.

### Task 2: Композитный подбор готовых стратегий

**Files:**
- Modify: `drob` (новые `z2_smart_autopick`, `z2_desired_sections`, `z2_apply_desired`, `smart_eval_profile`; `autopick_engine` делегирует zapret2)
- Test: `tests/test_smart_autopick.sh`

**Interfaces:**
- `z2_smart_autopick <mode>` (`""` — готовые, `all` — + синтез), пишет `/tmp/drob/autopick-zapret2.log`.
- `z2_desired_sections <orig_enabled> <dec_general> <dec_youtube> <dec_discord> <extra_generated...>` → строки итоговых секций (KEEP сохраняет исходные секции профиля, winner заменяет; fallback для пустых нетestируемых профилей).
- `z2_apply_desired <desired_list>` → удаляет невыбранные `drob_auto_*`, выставляет `enabled` всем секциям, `uci commit`, `uci_sync_engine`, `engine_restart`.
- `smart_eval_profile <profile> <urls> <cur_ok> <ctrl_ok> <log> <result_file>` → тестирует кандидатов профиля, пишет `best best_ok total best_frac selected`.

- [ ] **Step 1: Тесты** для `z2_desired_sections` (KEEP сохраняет исходные; winner заменяет только свой профиль; нетestируемые профили сохраняются; пустые fallback-профили получают базовую секцию) и `smart_eval_profile` с подменёнными `probe_urls`/`engine_strategy_set` (кандидат +2 проходит порог, +1 не проходит).
- [ ] **Step 2: Запустить тесты** — FAIL.
- [ ] **Step 3: Реализовать:**
  - `z2_smart_autopick`: бэкап конфига, наборы доменов, контрольный тест (`engine_stop`, `probe_urls`, `engine_start`), текущая оценка, пропуск полностью открытых групп, вызов `smart_eval_profile` для `general_tls/youtube_tls/discord_main`, сборка и применение композита, итоговый вывод и лог.
  - Порог замены: `best_ok >= max(cur_ok, ctrl_ok) + smart_need(total)`.
  - Ошибки/прерывание: восстановление из бэкапа (`trap` на INT/TERM + явный restore при ошибке), возврат сервиса.
  - В `autopick_engine`: для `zapret2` вызывать `z2_smart_autopick` с `mode` (`all` → синтез), для `zapret` оставить прежний цикл v1–v10.
- [ ] **Step 4: Запустить тесты** — PASS; `sh -n drob`; проверить вывод на фикстурах (композит из 3 профилей + сохранённые нетestируемые).
- [ ] **Step 5: Commit** `Implement composite smart autopick for Zapret2`.

### Task 3: Генерация собственных стратегий

**Files:**
- Modify: `drob` (`z2_get_script`, `z2_add_auto_section`, `z2_new_auto_name`, `smart_synthesize_profile`, мутации)
- Test: `tests/test_smart_autopick.sh`

**Interfaces:**
- `z2_get_script <section>` → содержимое `option script` из `$DROB_Z2_CONFIG`.
- `z2_new_auto_name <profile>` → уникальное `drob_auto_<profile>_<n>`.
- `z2_add_auto_section <name> <profile> <script_file>` → создаёт strategy-секцию с фильтрами профиля и `option script`.
- `smart_synthesize_profile <profile> <urls> <cur_ok> <ctrl_ok> <best_name> <best_ok> <best_log> <ctrl_log> <log> <result_file> <external_templates>` → генерирует до `DROB_SYNTH_MAX` вариантов (repeats/seqovl/клоны), тестирует, возвращает победителя или пусто.

- [ ] **Step 1: Тесты:** генерация вариантов из шаблона (лимит, отсутствие дубля исходного, замена `repeats=`/`seqovl=`), выбор синтетики только при `> best_ok` и пороге над `cur/ctrl`, удаление невыбранных `drob_auto_*` в `z2_apply_desired`, устойчивость к падению `engine_strategy_set`.
- [ ] **Step 2: Запустить тесты** — FAIL.
- [ ] **Step 3: Реализовать** `z2_get_script`, `z2_new_auto_name`, `z2_add_auto_section`, генератор файлов вариантов (`repeats`: `2 4 6 8 10 12 16`; `seqovl`: `1 284 336 582 620 654 681 2108`; клоны `script` других профилей), `smart_synthesize_profile`; встроить вызов в `z2_smart_autopick` только при `mode=all`, `DROB_SYNTH_MAX>0` и наличии остаточных заблокированных доменов (сравнение `[FAIL]` контроля и `[ OK ]` лучшего кандидата).
- [ ] **Step 4: Запустить тесты** — PASS; проверить, что при `DROB_SYNTH_MAX=0` синтез не запускается.
- [ ] **Step 5: Commit** `Generate and test custom Zapret2 strategies in smart autopick`.

### Task 4: Интерфейс, документация и проверка

**Files:**
- Modify: `drob` (usage, `menu_test`, подсказки), `README.md`
- Test: весь `tests/test_smart_autopick.sh`, `sh -n drob`, `busybox ash -n drob`

- [ ] **Step 1:** Обновить usage/help: `drob autopick zapret2 [all]` — композит / + свои стратегии; меню Zapret2: «Умный подбор (композит)» и «Умный подбор + свои стратегии»; для Zapret v1 оставить v1–v10.
- [ ] **Step 2:** Обновить README (алгоритм, профили, порог, синтез, `DROB_SYNTH_MAX`, сохранение нетestируемых профилей).
- [ ] **Step 3:** Прогнать тесты; проверить `sh -n`, BusyBox ash синтаксис; проверить на реальном OpenWrt VM установку Zapret2, `autopick zapret2` с `DROB_TEST_DOMAINS` override и (если возможно) `all`, применение композита и перезапуск nfqws2.
- [ ] **Step 4:** Проверить `git status`, отсутствие временных файлов, коммит и push только в `dev`, `main` не изменён.
