# raspberry-init

Проект для автоматизации первичной настройки Raspberry Pi.

`setup.sh` обновляет списки пакетов APT и устанавливает доступные обновления без удаления пакетов. Из репозиториев системы он устанавливает Git, OpenSSH (клиент и сервер), `curl`, `wget`, `htop`, `ca-certificates`, Python 3, Rust (`rustc`) и Cargo.

Docker Engine, Buildx и плагин Docker Compose устанавливаются из официального репозитория Docker. В конце скрипт запускает Dockge, Beszel Hub и локальный агент Beszel. [Инструкция Docker для Debian](https://docs.docker.com/engine/install/debian/)

## Запуск

Понадобится Raspberry Pi с Raspberry Pi OS или Debian на базе Bookworm (12) или Trixie (13), доступом в интернет и правами `sudo`. Поддерживаются `arm64` и `armhf` на процессорах ARMv7 и новее. Выполните команды в терминале на Raspberry Pi.

Если Git ещё не установлен, выполните `sudo apt-get update && sudo apt-get install git`.

```sh
git clone https://github.com/vadagama/raspberry-init.git
cd raspberry-init
sudo ./setup.sh
```

Скрипт ждёт готовности контейнеров и при повторном запуске использует существующие Compose-файлы, учётные данные и тома Docker. Если после обновления ядра нужна перезагрузка, выполните `sudo reboot` самостоятельно.

После установки проверьте версии инструментов и запустите тестовый контейнер.

```sh
rustc --version
cargo --version
docker compose version
sudo docker run --rm hello-world
```

## Что уже установлено на Raspberry Pi

На Raspberry Pi 4 Model B (ARM64) установлена Debian GNU/Linux 13.8 (Trixie). Версии ниже зафиксированы при проверке устройства.

| Инструмент | Версия |
| --- | --- |
| Git | 2.47.3 |
| OpenSSH | 10.0p2 |
| curl | 8.14.1 |
| wget | 1.25.0 |
| htop | 3.4.1 |
| Python | 3.13.5 |
| Rust и Cargo | 1.85.1 |
| Docker Engine | 29.10.2 |
| Docker Compose | 2.40.3 |

SSH-сервер активен, подключение по Wi-Fi проверено. У Docker включён автозапуск. Запуск контейнеров через `docker` и `docker compose` проверен без `sudo`.

## Dockge и Beszel

Dockge 1.5.0 управляет стеками Docker Compose. Beszel 0.21.2 собирает метрики Raspberry Pi и Docker-контейнеров через локальный агент. Compose-файлы лежат в [`services/dockge`](services/dockge) и [`services/beszel`](services/beszel). [Документация Dockge](https://github.com/louislam/dockge) · [Документация Beszel](https://beszel.dev/guide/getting-started)

На `pi.local` работают Dockge, Beszel Hub и Beszel Agent. Raspberry Pi добавлен в Beszel, получение метрик проверено.

### Подключение к панелям

Панели слушают на `127.0.0.1` на Raspberry Pi. Откройте SSH-туннель с компьютера, на котором будете пользоваться панелями.

```sh
ssh -N -L 5001:127.0.0.1:5001 -L 8090:127.0.0.1:8090 pi@pi.local
```

- [Dockge](http://localhost:5001) управляет стеками из `~/raspberry-services/stacks`.
- [Beszel](http://localhost:8090) показывает состояние Raspberry Pi и контейнеров.

### Первый вход

- При первом открытии Dockge создайте администратора в веб-интерфейсе. В меню **Scan Stacks Folder** можно обновить список стеков.
- На новой установке `setup.sh` создаёт администратора Beszel и сохраняет логин и сгенерированный пароль в `~/raspberry-services/.beszel-admin.json` с правами `0600`. После входа проверьте, что система **Raspberry Pi** получила статус **Up**.

Скрипт хранит конфигурации в `~/raspberry-services/dockge` и `~/raspberry-services/stacks/beszel`. Путь `~` относится к домашнему каталогу пользователя, который запустил `sudo`. Если Beszel Hub уже настроен, а файлов локального агента ещё нет, скрипт может запросить данные существующего администратора в терминале.
