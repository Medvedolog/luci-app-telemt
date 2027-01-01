# Changelog / История изменений

Версия пакета / package version: `X.Y.Z-rN` (`X.Y.Z` — версия LuCI-приложения, совпадает с версией ядра `telemt`, которое оно поддерживает; `rN` — ревизия упаковки).

## 3.5.18-r2 — TEST BUILD

- HAProxy на общем TCP/443 для FakeTLS и WEB с разными SNI. Перед включением сохраните UCI и haproxy.cfg. Используйте Core и LuCI r2 вместе.
- Optional shared TCP/443 with PROXY v1/v2, local HTTPS routes, preview and diagnostics. External stays the default. Keep backups before enabling management.

## 3.5.18-r1 — TEST BUILD

- Настройка MSS, сохранение отключённых каскадов, SVG для WEB QR и обработка связанных WEB-профилей. Требуется проверка на роутере.
- Optional server.client_mss_prefix. Existing configurations retain their defaults. Check HAProxy, Direct ↔ SOCKS5, WEB and user quotas on the router.

## 3.5.17-r1 — TEST BUILD

- Для [Telemt Core 3.5.17-r1 TEST](https://github.com/Medvedolog/telemt_owrt/releases/tag/telemt-3.5.17-r1). Перед обновлением сохраните /etc/config/telemt. При выключенном Enable All Cascades ядро использует Direct.
- Diagnostics сверяет TOML с опубликованной конфигурацией процесса через локальный Control API. Отдельно показаны изменения для автоматического применения, новой конфигурации runtime и перезапуска процесса. Сравнение не подтверждает маршрут отдельных пакетов.
- Egress и TG Path учитывают данные работающего Telemt. Сохранены исправления WEB Proxy (#47) и поддержка переключения каскадов (#54).
- IPK для OpenWrt 24.10, APK для 25.12.

## 3.5.16-r5 — TEST BUILD (#47)

- WEB Proxy сохраняет настройки Fixed без проверки скрытого списка Auto. При возврате в Auto сохраняется порядок ранее записанных кандидатов.
- В Auto неверные и повторяющиеся значения вызывают сообщение валидации. Исправлен конфликт переменной цикла с функцией перевода.
- LuCI only. Use with Telemt Core 3.5.16-r4. No Core or UCI changes. Thanks to geser2008 for the report and tested fix.

## 3.5.16-r4 — TEST BUILD (#44, #45)

- По предложениям geser2008 LuCI показывает «Enabled but suppressed (Loopback only)», когда автоправило включено, все активные слушатели локальные и правило отсутствует в fw4. Если правило осталось, виден конфликт.
- При отказе валидатора Core форма объясняет причину. Для адреса указывается IPv4 или IPv6, для доверенных сетей различаются ошибки префикса, адреса сети и отсутствия источника нужного семейства.
- Пара для тестирования с Core 3.5.16-r4 (исправление #46). Настройки UCI и Core не менялись.

## 3.5.16-r3 — TEST BUILD (#42, #43, #44, #45)

- Совместная стендовая сборка Core и LuCI. Бинарник Telemt 3.5.16 не менялся.
- Диагностика TCP с общим пределом ожидания, системным маршрутом и выбором WAN. TCP не подтверждает прямой доступ или MTProto.
- Адреса IPv4/IPv6 и входящий PROXY Protocol задаются по семействам. Доверенные источники обязательны. WEB и исходящий mask_proxy_protocol независимы.
- При переходе с отсутствующим auto_fw автоматическое правило WAN исчезнет. Явные значения сохраняются. При прослушивании только loopback правило не создаётся.

## 3.5.16-r2 — TEST BUILD / стенд (#44)

- Установите вместе telemt и luci-app-telemt r2. Ядро Telemt 3.5.16 без изменений.
- Если в UCI отсутствовал telemt.general.auto_fw, при обновлении исчезнет автоматическое разрешение WAN. Явные 0 и 1 сохраняются. Для открытия включите Auto-open Port (Magic) и примените настройки.
- При изменении правила возможен краткий перезапуск Telemt. Пользовательские правила остаются в силе и могут по-прежнему разрешать доступ.
- Missing auto_fw now disables the managed WAN rule on upgrade. Explicit 0/1 values are preserved. Applying a change may restart Telemt. Independent firewall rules remain effective.

## Unreleased

**RU**
- В релиз LuCI автоматически прикладываются пакеты ядра `telemt` той же базовой версии (`tools/bundle-core.sh`): без изменений, с подписями автора ядра. Релизить нужно по очереди: сначала ядро, потом LuCI. См. [RELEASING.md](RELEASING.md).

**EN**
- A LuCI release now carries the `telemt` core packages of the same base version (`tools/bundle-core.sh`), unchanged and with the core author's signatures. Release in order: core first, then LuCI. See [RELEASING.md](RELEASING.md).

## 3.5.8-r1 — 2026-09-29

**RU**
- Требуется ядро **telemt 3.5.8+** (см. [telemt_owrt](https://github.com/Medvedolog/telemt_owrt)). Для 3.4.15–3.5.7 бейдж показывает «Limited»: Classic/DD/FakeTLS работают, WEB и sideband — нет.
- Вкладка **WEB Proxy**: диагностика `[web.debug]` — «WEB diagnostics», «Diagnostic sideband», «Capture lifecycle events» (всё выключено по умолчанию; изменение перезапускает Telemt).
- Пакеты собираются через **owfeed**: IPK (24.10) и APKv3 (25.12), `noarch`, проверка установки на реальном OpenWrt (`owlab`), подписанный релиз с `manifest.txt`. nFPM больше не используется. См. [RELEASING.md](RELEASING.md).
- Раскладка репозитория: `usr/` → `root/usr/`, добавлены `Makefile`, `owfeed.yml`, `tools/`. Лицензия GPL-2.0-or-later (`LICENSE`).
- Ссылки на ядро ведут на `Medvedolog/telemt_owrt`.

**EN**
- Requires **telemt core 3.5.8+** (see [telemt_owrt](https://github.com/Medvedolog/telemt_owrt)). For 3.4.15–3.5.7 the badge reads "Limited": Classic/DD/FakeTLS keep working, WEB and sideband do not.
- **WEB Proxy** tab: `[web.debug]` diagnostics — "WEB diagnostics", "Diagnostic sideband", "Capture lifecycle events" (all off by default; changing them restarts Telemt).
- Packages are built with **owfeed**: IPK (24.10) and APKv3 (25.12), `noarch`, install verified on real OpenWrt (`owlab`), signed release with `manifest.txt`. nFPM is no longer used. See [RELEASING.md](RELEASING.md).
- Repository layout: `usr/` → `root/usr/`; added `Makefile`, `owfeed.yml`, `tools/`. Licence GPL-2.0-or-later (`LICENSE`).
- Links to the core now point to `Medvedolog/telemt_owrt`.
