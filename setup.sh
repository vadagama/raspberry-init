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

printf '%s\n' 'Обновление списков пакетов'
apt-get -o APT::Update::Error-Mode=any update

printf '%s\n' 'Установка обновлений'
apt-get --assume-yes --with-new-pkgs upgrade

printf '%s\n' 'Установка базовых пакетов'
apt-get --assume-yes --no-remove install ca-certificates curl git

printf '%s\n' 'Первичная настройка завершена.'
