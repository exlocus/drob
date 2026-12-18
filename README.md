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
  - выбор стратегии, текущая стратегия, сброс/применение;
  - проверка доступности и автоподбор стратегии;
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

## Ветки

- `main` — стабильные версии.
- `dev` — нестабильные и ещё не выпущенные изменения.

Установка из `dev`:

```sh
wget -q -O /usr/bin/drob https://raw.githubusercontent.com/exlocus/drob/dev/drob && chmod +x /usr/bin/drob && drob
```

## Команды

```text
drob                                интерактивное меню
drob status                         состояние Zapret и Zapret2
drob install <zapret|zapret2>       установить движок + LuCI-пакет
drob remove <zapret|zapret2>        удалить движок + LuCI-пакет
drob update [zapret|zapret2|all]    обновить до последнего релиза
drob start|stop|restart <engine>    управление службой
drob enable|disable <engine>        автозапуск
drob strategy list <engine>         список стратегий
drob strategy current <engine>      текущая стратегия
drob strategy set <engine> <name>   применить стратегию
drob test <engine>                  проверить доступность сайтов
drob autopick <engine> [all]        подобрать лучшую стратегию
drob lists show <engine>            списки доменов и IP
drob lists add <engine> <user|exclude|ip> <value>
drob lists clear <engine> <user|exclude|ip>
drob blobs <engine>                 fake-файлы и blobs
drob settings show <engine>         основные параметры
drob settings ports <engine> <tcp> <udp>
drob settings ipv6 <engine> <on|off>
drob backup <engine>                резервная копия
drob restore <engine> <file>        восстановление
drob backups [engine]               список копий
drob doctor                         диагностика
```

Общие опции: `--yes`, `--quiet`, `--no-color`, `--no-pause`.

## Проверка стратегий

Домены для тестов взяты из Zapret Manager:

- **основные** — список заблокированных сайтов (18 базовых адресов + динамический
  список `dpi-checkers`, если он доступен);
- **YouTube** — 32 домена YouTube/Google Video;
- **Discord** — 12 доменов Discord.

`drob` определяет назначение стратегии по её UCI-секции (hostlist, filter_l7, имя):
YouTube-стратегии проверяются на YouTube-доменах, Discord-стратегии — на Discord-доменах,
остальные — на общих. Игровые и DNS-стратегии пропускаются в HTTP-тесте с пометкой.
Перед запуском показывается полный список проверяемых доменов, а по каждому домену
пишется `[ OK ]` / `[FAIL]` в `/tmp/drob/...` (для `autopick` — `/tmp/drob/autopick-<engine>.log`).

Переменные для отладки:
- `DROB_TEST_DOMAINS="example.com cloudflare.com"` — заменить все наборы доменов своим списком;
- `DROB_TEST_NO_FETCH=1` — не скачивать динамический список `dpi-checkers`;
- `DROB_TEST_PARALLEL=8` — число параллельных проверок.

## Источники пакетов

- **Zapret**: [remittor/zapret-openwrt](https://github.com/remittor/zapret-openwrt) — официальная OpenWrt-сборка Zapret v1 с `luci-app-zapret`.
- **Zapret2**: [alex0310/zapret2-openwrt](https://github.com/alex0310/zapret2-openwrt) — OpenWrt-пакеты Zapret2 с `luci-app-zapret2` для OpenWrt 24.10 (ipk) и 25.12 (apk).
- **Стратегии Zapret2**: расширенный набор на основе конфигурации [Zapret Manager](https://github.com/StressOzz/Zapret-Manager) (Apache-2.0).

Zapret и Zapret2 взаимоисключающие: `drob` не даст установить второй движок, пока установлен первый.

## Ограничения

- В QEMU с user-mode NAT невозможно проверить реальное прохождение DPI-обхода; в VM проверяются установка, запуск `nfqws`/`nfqws2`, nftables-правила, применение стратегий, списки, бэкапы и удаление.
- HTTP-проверка не выявляет эффект UDP/QUIC- и игровых стратегий; игровые и DNS-стратегии в выводе помечаются как пропущенные.
- Настройки Zapret/Zapret2 хранятся в штатных UCI-конфигах `/etc/config/zapret` и `/etc/config/zapret2`, поэтому изменения из `drob` и LuCI-страниц совместимы.

## Лицензия и благодарности

Код `drob` распространяется по лицензии MIT (см. `LICENSE`).
Используются идеи и форматы конфигурации проектов:
- [Zapret Manager](https://github.com/StressOzz/Zapret-Manager) (Apache-2.0);
- [zapret](https://github.com/bol-van/zapret) и [zapret2](https://github.com/bol-van/zapret2) (bol-van, MIT);
- [remittor/zapret-openwrt](https://github.com/remittor/zapret-openwrt);
- [alex0310/zapret2-openwrt](https://github.com/alex0310/zapret2-openwrt) (MIT).
