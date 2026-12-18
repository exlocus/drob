# drob

**drob** — консольный менеджер DPI-обхода для OpenWrt на базе **Zapret** и **Zapret2**.
Один POSIX-shell скрипт, без собственного веб-сервера, демонов и телеметрии.

## Возможности

- установка, обновление и удаление **Zapret** и **Zapret2** вместе с их LuCI-пакетами
  (`luci-app-zapret`, `luci-app-zapret2`);
- определение OpenWrt 24.10 (`opkg`) и 25.12 (`apk`), архитектуры роутера и формата пакетов;
- единый интерфейс для обоих движков:
  - статус, версия, наличие обновления;
  - запуск, остановка, перезапуск, автозапуск;
  - выбор готовой стратегии и **ручная сборка** стратегии из встроенных/загруженных;
  - **импорт профилей Flowseal 2.0** (`.bat`) в родные strategy-секции Zapret2;
  - **раздельные проверка и автоподбор** для групп `general`, `youtube`, `discord` или всех сразу;
  - **списки РКН** (`zapret4rocket`, ~125 тыс. доменов) с включением/выключением режима;
  - **обновляемые каталоги стратегий и тестовые списки** с GitHub без обновления скрипта;
  - **самообновление `drob`** из ветки `dev` (последний коммит) или `main` (последний релиз);
  - списки доменов, исключений и IP-исключений;
  - fake-файлы и blobs (у Zapret2 — с подсчётом включённых blob-секций);
  - основные настройки: порты TCP/UDP, IPv6, редактирование UCI-конфига;
  - резервные копии и восстановление конфигурации;
  - диагностика: процессы, nftables, LuCI-пакеты, журналы;
- интерактивное меню при запуске без аргументов и команды для автоматизации.

## Установка

Одной командой прямо на роутере (по SSH):

```sh
wget -q -O /usr/bin/drob https://raw.githubusercontent.com/exlocus/drob/main/drob && chmod +x /usr/bin/drob && drob
```

Или одной командой с компьютера по SSH, без `scp`:

```sh
ssh root@192.168.1.1 'wget -q -O /usr/bin/drob https://raw.githubusercontent.com/exlocus/drob/main/drob && chmod +x /usr/bin/drob && drob'
```

Запуск без установки (если скрипт уже скачан):

```sh
sh drob
```

## Ветки и самообновление

- `main` — стабильные релизы.
- `dev` — последние изменения до релиза.

Установка из `dev`:

```sh
wget -q -O /usr/bin/drob https://raw.githubusercontent.com/exlocus/drob/dev/drob && chmod +x /usr/bin/drob && drob
```

Ветка самообновления выбирается в меню **«Настройки и обновление drob»** или командой:

```sh
drob settings branch dev      # обновляться до последнего коммита ветки dev
drob settings branch main     # обновляться до последнего GitHub-релиза (тега)
drob self-update              # проверить и обновить сейчас
```

Автообновление `drob` включено по умолчанию и проверяется не чаще раза в сутки
(`DROB_SELF_TTL`, по умолчанию `86400` с). Скачанный файл проверяется на `#!/bin/sh`,
наличие `DROB_VERSION=`, синтаксис `sh -n` и отсутствие HTML; старая версия
сохраняется в `/root/drob-backups/`, замена выполняется атомарно. Отключить
автообновление можно командой `drob settings auto-update off` или переменной
`DROB_NO_SELF_UPDATE=1` на один запуск.

## Обновляемые каталоги, тесты и РКН

Данные кэшируются в `/root/drob-data` (можно изменить через `DROB_DATA_DIR`),
настройки — в `/root/drob-data/settings`. Команда `drob refresh [strategies|flowseal|tests|rkn|all]`
обновляет всё вручную; по умолчанию раз в сутки (`DROB_DATA_TTL=86400`) каталоги
и тестовые списки обновляются автоматически. Автообновление данных отключается
через `drob settings auto-data off` или `DROB_NO_AUTO_REFRESH=1` / `DROB_NO_DATA_REFRESH=1`.

Источники:

- **стратегии Zapret v1**: `StrV`, `StrYoutube`, `StrDiscord`, `StrGVideo` из
  [StressOzz/Zapret-Manager](https://github.com/StressOzz/Zapret-Manager) и
  `general*.bat` из [Flowseal/zapret-discord-youtube](https://github.com/Flowseal/zapret-discord-youtube)
  (конвертируются в формат Zapret v1, fake-файлы подставляются из `bin/`);
- **Flowseal 2.0 (Zapret2)**: архив `Flowseal/zapret-discord-youtube` (`main.zip`):
  профили `general*.bat` (general, ALT, ALT2…ALT14, EXP, FAKE TLS AUTO, SIMPLE FAKE)
  как композитные стратегии `flowseal:<id>`, `lua/*.lua`, `bin/*.bin`,
  `lists/*.txt` и карта `blobs.lua`; кэш — `/root/drob-data/flowseal2`;
- **конфигурация Zapret2**: `files/Zapret2/zapret2` из Zapret Manager; при обновлении
  новые стратегии, blob- и list-секции добавляются с `enabled '0'`, одноимённые
  стратегии обновляются, а локальные `main`, `enabled`, пользовательские и
  `drob_auto_*` секции сохраняются; перед заменой делается копия
  `/root/drob-data/zapret2.local.bak`;
- **fake-файлы**: из архива Flowseal и репозиториев `bol-van/zapret`,
  `bol-van/zapret2`, Zapret Manager; кэш — `/root/drob-data/fakes`;
- **тестовые списки**: `data/test-*.txt` из ветки `main` этого репозитория плюс
  динамический `dpi-checkers` для общих доменов (если доступен);
- **список РКН**: `IndeecFOX/zapret4rocket` (`extra_strats/TCP/RKN/List.txt`);
  при обновлении проверяется, что список не обрезан, и он копируется в
  `/opt/zapret/ipset/zapret-hosts-rkn.txt` и `/opt/zapret2/ipset/zapret_hosts_rkn.txt`.

## Команды

```text
drob                                интерактивное меню
drob status                         состояние Zapret и Zapret2
drob install <zapret|zapret2>       установить движок + LuCI-пакет
drob remove <zapret|zapret2>        удалить движок + LuCI-пакет
drob update [zapret|zapret2|all|drob] обновить движок или сам drob
drob self-update                    обновить drob из выбранной ветки
drob refresh [strategies|flowseal|tests|rkn|all] обновить каталоги, тесты и РКН
drob flowseal list                  список профилей Flowseal 2.0
drob flowseal apply <профиль>       импорт профиля Flowseal 2.0 в Zapret2
drob flowseal refresh               обновить каталог Flowseal 2.0
drob start|stop|restart <engine>    управление службой
drob enable|disable <engine>        автозапуск
drob strategy list <engine>         список стратегий
drob strategy current <engine>      текущая стратегия
drob strategy set <engine> <name>   применить стратегию
drob compose <engine> [names...]    собрать стратегию вручную
drob test <engine> [general|youtube|discord|all] проверить текущую стратегию
drob autopick <engine> [general|youtube|discord|all] [--synth] умный подбор
drob lists show <engine>            списки доменов и IP
drob lists add <engine> <user|exclude|ip|rkn> <value>
drob lists clear <engine> <user|exclude|ip|rkn>
drob lists update-rkn               обновить список РКН
drob lists rkn <zapret|zapret2> <on|off> включить/выключить режим РКН
drob blobs <engine>                 fake-файлы и blobs
drob settings                       настройки drob (ветка, автообновление)
drob settings branch [dev|main]     ветка самообновления drob
drob settings auto-update [on|off]  автообновление drob
drob settings auto-data [on|off]    автообновление каталогов и списков
drob settings show <engine>         основные параметры движка
drob settings ports <engine> <tcp> <udp>
drob settings ipv6 <engine> <on|off>
drob backup <engine>                резервная копия
drob restore <engine> <file>        восстановление
drob backups [engine]               список копий
drob doctor                         диагностика
drob version | help
```

Общие опции: `--yes`, `--quiet`, `--no-color`, `--no-pause`.

## Ручная сборка стратегии

- **Zapret2**: `drob compose zapret2 <секция> [секция...]` включает выбранные
  strategy-секции (удобно указывать по одной на профиль: общие TLS, YouTube TLS,
  YouTube QUIC, Discord main/media/voice, игры TCP/UDP, общие HTTP/QUIC, DNS).
  Без аргументов открывается меню выбора по профилям. При изменении композита
  режим РКН переприменяется автоматически.
- **Zapret v1**: `drob compose zapret <основная> [Yv..] [Dv..] [gVideo..]`.
  Основная — `v1`–`v10` (или из обновлённого `StrV`) либо `Flowseal_*`; YouTube —
  `Yv*`; Discord — `Dv*` (автоматически добавляется voice-блок); googlevideo —
  `gVideo*`. Части разделяются `--new` и маркерами `#имя`, порты Discord
  выставляются автоматически. Без аргументов открывается пошаговое меню.

## Flowseal 2.0 в Zapret2

`drob` разбирает `.bat`-профили [Flowseal/zapret-discord-youtube](https://github.com/Flowseal/zapret-discord-youtube)
(формат Zapret2 / `winws2.exe`) и представляет каждый профиль как **целостную
композитную стратегию** `flowseal:<id>` (`flowseal:general`, `flowseal:alt`,
`flowseal:exp`, …). Она видна в общем списке и меню стратегий Zapret2, а при
применении импортируется в родные секции `/etc/config/zapret2`; остальные
стратегии отключаются, поскольку профиль Flowseal уже объединяет все свои блоки
(Domain TLS, YouTube, GooglevideoWS, Discord Voice/Media, Domain Quic).

```sh
drob strategy list zapret2      # обычные секции + профили flowseal:<id>
drob strategy set zapret2 flowseal:general   # применить профиль целиком
drob strategy current zapret2   # покажет flowseal:general
drob flowseal apply exp         # алиас: то же, что strategy set ... flowseal:exp
drob flowseal list              # профили и число блоков в .bat
drob flowseal refresh           # обновить каталог Flowseal 2.0 с GitHub
```

Внутренние секции `fs2_*` скрыты из общего списка стратегий; активный профиль
определяется по ним и отображается как `flowseal:<id>`. Если выбрать обычную
стратегию Zapret2, она отключает блоки Flowseal; вернуться к профилю можно
командой `strategy set zapret2 flowseal:<id>` или `flowseal apply <id>`.

Что делает импорт:

- разбирает строку запуска `winws2.exe`, шаблоны/импорты `--template`/`--import`,
  блоки `--name`, `--filter-*`, `--hostlist*`, `--blob`, `--lua-init`, `--lua-desync`;
- создаёт strategy-секции `fs2_*` (например `fs2_Domain_TLS`, `fs2_Youtube`,
  `fs2_Discord_Voice`, `fs2_Discord_Media`, `fs2_Domain_Quic`,
  `fs2_GooglevideoWS`), отключает остальные стратегии Zapret2 и перезапускает службу;
- копирует нужные fake-файлы в `/opt/zapret2/files/fake/fs2_*.bin`, Lua-скрипты —
  в `/opt/zapret2/lua/flowseal/`, добавляет секции `blob_fs2_*` и `lua_fs2_*`;
- дополняет стандартные списки (`list_hosts_user`, `list_hosts_user_exclude`,
  `list_hosts_google`, `list_zapret_ip_exclude`, `list_hosts_discord`) данными
  Flowseal (`lists/list-general.txt`, `list-exclude.txt`, `list-google.txt`,
  `ipset-exclude.txt`), не удаляя уже добавленные пользователем записи;
- сохраняет доменные условия `--hostlist-domains` / `--hostlist-exclude-domains`
  прямо в `script` (их поддерживает `nfqws2`);
- при активном режиме РКН повторно применяет `list_hosts_rkn` к общим стратегиям;
- при ошибке разбора, проверки `sh -n` или запуска службы возвращает прежний
  `/etc/config/zapret2` из резервной копии (`/root/drob-data/zapret2.fs2.bak`).

Настройки Flowseal по умолчанию: игровой фильтр `GameFilter` выключен (его блоки
пропускаются), YouTube WS включён в режиме `ws-disorder` (блок
`fs2_GooglevideoWS`, Lua `wssize-retry.lua`). Режим можно переопределить переменной
`DROB_FS2_YTWS=ws-disorder|ws-disorder2|ws-fake|disabled` перед `flowseal apply`.
IP-only блоки (`IP TLS`/`IP Quic` из `ipset-all.txt`) на роутер не переносятся,
как и в Zapret Manager. Каталог Flowseal 2.0 обновляется вместе с
`drob refresh strategies` / `drob refresh all` и автоматическим обновлением данных.

**Участие в автоподборе.** `drob autopick zapret2 <группа|all>` после перебора
секций Zapret Manager проверяет целые профили `flowseal:<id>` на выбранных
проблемных группах. Профиль побеждает, если на каждой проверяемой группе
открывает не меньше доменов, чем лучший собранный композит/текущая стратегия, и
суммарно строго больше. Тогда применяется профиль целиком, а остальные стратегии
отключаются. Если профиль не лучше — остаётся обычный композит. Проверку
профилей можно отключить на один запуск переменной `DROB_FS2_AUTOPICK=0`
(ускоряет подбор) или ограничить список `DROB_FS2_AUTOPICK_IDS="general alt"`.

## Проверка и автоподбор стратегий

Домены для тестов:

- **основные** (`general`) — список заблокированных сайтов (18 базовых адресов из
  `data/test-general-base.txt` + динамический список `dpi-checkers`, если доступен);
- **YouTube** (`youtube`) — 32 домена YouTube/Google Video (`data/test-youtube.txt`);
- **Discord** (`discord`) — 12 доменов Discord (`data/test-discord.txt`).

Группу можно выбрать, чтобы не гонять все проверки сразу:

```sh
drob test zapret2 discord
drob autopick zapret2 youtube
drob autopick zapret2 general
drob autopick zapret2 all --synth  # + собственные стратегии
```

`drob test <engine> [group]` проверяет текущую конфигурацию по выбранной группе
(по умолчанию `all`). Перед запуском показывается список доменов, по каждому пишется
`[ OK ]` / `[FAIL]` в `/tmp/drob/...` (для `autopick` — `/tmp/drob/autopick-<engine>.log`).

### Умный подбор Zapret2

`drob autopick zapret2 [general|youtube|discord|all] [--synth]` собирает **композит**:

1. Для выбранных групп выполняется контрольный тест без Zapret2; полностью открытые
   группы не трогаются, а невыбранные профили сохраняют текущее состояние.
2. Стратегии делятся на профили: общие TLS (`general_tls`), YouTube TLS
   (`youtube_tls`), Discord основной (`discord_main`), а также QUIC, Discord
   media/voice, игры, HTTP и DNS, которые HTTP-тестом не проверяются.
3. В каждом проблемном профиле перебираются кандидаты на его доменах; профиль
   заменяется только при выигрыше не меньше порога `max(2, 5% доменов)` над
   текущим результатом и контролем. При равном числе открытых доменов выбирается
   стратегия с меньшей средней задержкой ответа.
4. Включаются лучшие стратегии каждого профиля одновременно; пустые профили
   `youtube_quic`, `discord_media`, `discord_voice`, `games_tcp`, `games_udp`
   дополняются базовыми секциями (`Youtube_UDP`, `discord_media_fixed`,
   `discord_udp`, `games_tcp`, `games_udp`). При ошибке или прерывании
   восстанавливается исходный конфиг.

С `--synth` (или `all` + `--synth`) включается генерация собственных стратегий:
если после лучших готовых вариантов остались падавшие в контроле домены, `drob`
создаёт до `DROB_SYNTH_MAX` (по умолчанию 8, `0` — выключить) производных
вариантов из лучшего шаблона (меняет `repeats`/`seqovl`, клонирует удачные
`script` других профилей). Вариант получает секцию `drob_auto_<профиль>_<n>`,
проверяется и сохраняется только если он лучше готового и проходит порог.

### Автоподбор Zapret v1

`drob autopick zapret [general|youtube|discord|all]` перебирает загруженные
стратегии соответствующего профиля (основные `v*`/`Flowseal_*`, YouTube `Yv*` и
`gVideo*`, Discord `Dv*`), тестирует каждую на доменах группы и оставляет лучшую
часть композита; при отсутствии подходящей возвращает прежнюю конфигурацию.
Если каталоги ещё не загружены, выполните `drob refresh strategies`.

Переменные для отладки:
- `DROB_TEST_DOMAINS="example.com cloudflare.com"` — заменить все наборы доменов своим списком;
- `DROB_TEST_NO_FETCH=1` — не скачивать динамический список `dpi-checkers`;
- `DROB_TEST_PARALLEL=8` — число параллельных проверок;
- `DROB_SYNTH_MAX=8` — лимит собственных вариантов на профиль (`0` отключает синтез).

## Списки РКН

```sh
drob refresh rkn                 # скачать/обновить список РКН
drob lists rkn zapret2 on        # включить для Zapret2
drob lists rkn zapret2 off       # выключить
drob lists rkn zapret on         # включить для Zapret v1
drob lists rkn zapret off
```

- **Zapret2**: в включённые общие стратегии (`general_tls`, `general_http`,
  `general_quic`) добавляется `list_hosts_rkn`
  (`/opt/zapret2/ipset/zapret_hosts_rkn.txt`); при последующей смене стратегии
  или композита режим РКН переприменяется автоматически.
- **Zapret v1**: в `NFQWS_OPT` строка
  `--hostlist-exclude=/opt/zapret/ipset/zapret-hosts-user-exclude.txt` заменяется
  на `--hostlist=/opt/zapret/ipset/zapret-hosts-user.txt` и
  `--hostlist=/opt/zapret/ipset/zapret-hosts-rkn.txt`; при выключении возвращается
  исходный вариант.

## Источники пакетов

- **Zapret**: [remittor/zapret-openwrt](https://github.com/remittor/zapret-openwrt) — OpenWrt-сборка Zapret v1 с `luci-app-zapret`.
- **Zapret2**: [alex0310/zapret2-openwrt](https://github.com/alex0310/zapret2-openwrt) — OpenWrt-пакеты Zapret2 с `luci-app-zapret2` для OpenWrt 24.10 (ipk) и 25.12 (apk).
- **Стратегии и формат конфигурации**: [Zapret Manager](https://github.com/StressOzz/Zapret-Manager) (Apache-2.0), [Flowseal/zapret-discord-youtube](https://github.com/Flowseal/zapret-discord-youtube).

Zapret и Zapret2 взаимоисключающие: `drob` не даст установить второй движок, пока установлен первый.
Используются только официальные репозитории и релизы проектов; сторонние сборки и AUR не применяются.

## Ограничения

- В QEMU с user-mode NAT невозможно проверить реальное прохождение DPI-обхода; в VM проверяются установка, запуск `nfqws`/`nfqws2`, nftables-правила, применение стратегий, списки, бэкапы и удаление.
- HTTP-проверка не выявляет эффект UDP/QUIC- и игровых стратегий; их включённость сохраняется, а собственные стратегии — производные от встроенных шаблонов, не синтез нового Lua-кода.
- Гарантии 100% обхода нет: умный подбор максимизирует число открытых доменов относительно контроля среди доступных шаблонов и производных от них вариантов.
- Импорт Flowseal 2.0 переносит блоки `general*.bat` для Zapret2 без игрового фильтра (`GameFilter`) и без IP-only блоков `ipset-all.txt`; это соответствует настройкам Flowseal по умолчанию и поведению Zapret Manager. Windows-бинарники `.bat` не используются — только их аргументы и Lua/fake-ресурсы.
- Настройки Zapret/Zapret2 хранятся в штатных UCI-конфигах `/etc/config/zapret` и `/etc/config/zapret2`, поэтому изменения из `drob` и LuCI-страниц совместимы.

## Лицензия и благодарности

Код `drob` распространяется по лицензии MIT (см. `LICENSE`).
Используются идеи и форматы конфигурации проектов:
- [Zapret Manager](https://github.com/StressOzz/Zapret-Manager) (Apache-2.0);
- [zapret](https://github.com/bol-van/zapret) и [zapret2](https://github.com/bol-van/zapret2) (bol-van, MIT);
- [remittor/zapret-openwrt](https://github.com/remittor/zapret-openwrt);
- [alex0310/zapret2-openwrt](https://github.com/alex0310/zapret2-openwrt) (MIT).
