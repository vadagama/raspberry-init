#!/bin/bash
set -eu

if (( EUID != 0 )); then
    printf '%s\n' 'Запустите скрипт с правами администратора: sudo ./setup.sh' >&2
    exit 1
fi

if ! command -v apt-get >/dev/null; then
    printf '%s\n' 'Команда apt-get не найдена. Запустите скрипт на Raspberry Pi OS или Debian.' >&2
    exit 1
fi

. /etc/os-release
case "${ID:-}:${VERSION_CODENAME:-}" in
    debian:bookworm|debian:trixie|raspbian:bookworm|raspbian:trixie) ;;
    *)
        printf '%s\n' 'Требуется Debian или Raspberry Pi OS на базе Bookworm или Trixie.' >&2
        exit 1
        ;;
esac

architecture=$(dpkg --print-architecture)
case "$architecture:$(uname -m)" in
    arm64:*|armhf:armv7l|armhf:armv8l|armhf:aarch64) ;;
    *)
        printf '%s\n' 'Требуется архитектура ARM64 или ARMv7 и новее с системой armhf.' >&2
        exit 1
        ;;
esac

printf '%s\n' 'Обновление списков пакетов'
apt-get -o APT::Update::Error-Mode=any update

printf '%s\n' 'Установка обновлений'
apt-get --assume-yes --with-new-pkgs upgrade

printf '%s\n' 'Установка системных утилит, OpenSSH, Python и Rust'
apt-get --assume-yes --no-remove install \
    ca-certificates curl wget git htop openssh-client openssh-server python3 rustc cargo

docker_repo=https://download.docker.com/linux/debian
docker_packages=$(apt-cache madison docker-ce)
if [[ $docker_packages != *"$docker_repo $VERSION_CODENAME/stable $architecture Packages"* ]]; then
    printf '%s\n' 'Подключение официального репозитория Docker'
    install -d -m 0755 /etc/apt/keyrings
    docker_keyring=/etc/apt/keyrings/raspberry-init-docker.asc
    docker_key_tmp=$(mktemp /etc/apt/keyrings/.raspberry-init-docker.XXXXXX)
    trap 'rm -f -- "$docker_key_tmp"' EXIT
    curl --fail --silent --show-error --location --retry 3 \
        --proto '=https' --proto-redir '=https' \
        --output "$docker_key_tmp" "$docker_repo/gpg"
    chmod 0644 "$docker_key_tmp"
    mv -f -- "$docker_key_tmp" "$docker_keyring"

    docker_source_tmp=$(mktemp /etc/apt/sources.list.d/.raspberry-init-docker.XXXXXX)
    trap 'rm -f -- "$docker_source_tmp"' EXIT
    cat > "$docker_source_tmp" <<EOF
Types: deb
URIs: $docker_repo
Suites: $VERSION_CODENAME
Components: stable
Architectures: $architecture
Signed-By: $docker_keyring
EOF
    chmod 0644 "$docker_source_tmp"
    mv -f -- "$docker_source_tmp" /etc/apt/sources.list.d/raspberry-init-docker.sources
    trap - EXIT
    apt-get -o APT::Update::Error-Mode=any update
fi

printf '%s\n' 'Установка Docker Engine и Docker Compose'
apt-get --assume-yes --no-remove install \
    docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

printf '%s\n' 'Первичная настройка завершена.'
