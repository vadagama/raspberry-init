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

project_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
service_user=${SUDO_USER:-$(id -un)}
service_home=$(getent passwd "$service_user" | cut -d: -f6)
if [[ $service_home != /* || ! -d $service_home ]]; then
    printf '%s\n' 'Не удалось найти домашний каталог пользователя для развёртывания.' >&2
    exit 1
fi

exec 9>/run/lock/raspberry-init.lock
flock 9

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

services_dir=$service_home/raspberry-services
dockge_dir=$services_dir/dockge
beszel_dir=$services_dir/stacks/beszel
docker_config=$(getent passwd root | cut -d: -f6)/.docker

runuser -u "$service_user" -- bash -eu -c '
    umask 027
    mkdir -p -- "$2" "$3"
    if [[ ! -e $2/compose.yaml ]]; then
        install -m 0644 -- "$1/services/dockge/compose.yaml" "$2/compose.yaml"
    fi
    if [[ ! -e $3/compose.yaml ]]; then
        install -m 0644 -- "$1/services/beszel/compose.yaml" "$3/compose.yaml"
    fi
' bash "$project_dir" "$dockge_dir" "$beszel_dir"

deploy_compose() {
    local directory=$1
    shift
    HOME="$service_home" docker --config "$docker_config" --host unix:///var/run/docker.sock \
        compose --project-directory "$directory" "$@"
}

printf '%s\n' 'Развёртывание Dockge и Beszel Hub'
deploy_compose "$dockge_dir" up -d --wait --wait-timeout 180
deploy_compose "$beszel_dir" up -d --wait --wait-timeout 180 beszel

printf '%s\n' 'Подключение локального агента Beszel'
runuser -u "$service_user" -- python3 "$project_dir/services/beszel/register-agent.py" "$services_dir"
deploy_compose "$beszel_dir" --profile agent up -d --wait --wait-timeout 180

printf '%s\n' 'Первичная настройка завершена.'
