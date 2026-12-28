# raspberry-init

Проект для автоматизации первичной настройки Raspberry Pi.

`setup.sh` обновляет списки пакетов APT, устанавливает доступные обновления без удаления установленных пакетов и добавляет `ca-certificates`, `curl` и `git`.

## Запуск

Понадобится Raspberry Pi с Raspberry Pi OS или Debian, доступом в интернет и правами `sudo`. Выполните команды в терминале на Raspberry Pi.

Если Git ещё не установлен, выполните `sudo apt-get update && sudo apt-get install git`.

```sh
git clone https://github.com/vadagama/raspberry-init.git
cd raspberry-init
sudo ./setup.sh
```

Скрипт можно запускать повторно из той же папки командой `sudo ./setup.sh`. Если после обновления ядра нужна перезагрузка, выполните `sudo reboot` самостоятельно.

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
