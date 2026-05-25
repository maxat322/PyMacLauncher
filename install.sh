#!/bin/bash

# Скрипт сборки и установки PyMacLauncher для macOS.
# Выход при любой ошибке.
set -e

echo "=== Сборка и установка PyMacLauncher ==="

# 1. Проверка наличия swiftc
if ! command -v swiftc &> /dev/null; then
    echo "Ошибка: swiftc не найден. Пожалуйста, установите Xcode Command Line Tools."
    echo "Для установки запустите: xcode-select --install"
    exit 1
fi

# 2. Определение путей сборки
APP_NAME="PyMacLauncher"
BUILD_DIR="./build"
APP_BUNDLE="${BUILD_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

# 3. Очистка предыдущей сборки
echo "Очистка временных папок сборки..."
rm -rf "$BUILD_DIR"

# 4. Создание структуры бандла .app
echo "Создание структуры бандла macOS приложения..."
mkdir -p "$MACOS_DIR"
mkdir -p "$RESOURCES_DIR"

# 5. Компиляция Swift-кода в оптимизированный исполняемый файл
echo "Компиляция Main.swift..."
SDK_PATH=$(xcrun --show-sdk-path --sdk macosx)
swiftc -O src/Main.swift \
    -parse-as-library \
    -o "${MACOS_DIR}/${APP_NAME}" \
    -sdk "$SDK_PATH" \
    -target $(uname -m)-apple-macosx$(sw_vers -productVersion)

# 6. Копирование Info.plist в бандл
echo "Копирование конфигурационного файла Info.plist..."
cp src/Info.plist "${CONTENTS_DIR}/Info.plist"

# 7. Определение директории установки
# По умолчанию ставим в локальную папку приложений пользователя, чтобы не требовать sudo.
INSTALL_DIR="${HOME}/Applications"
mkdir -p "$INSTALL_DIR"

echo "Установка приложения в ${INSTALL_DIR}/${APP_NAME}.app..."
rm -rf "${INSTALL_DIR}/${APP_NAME}.app"
cp -R "$APP_BUNDLE" "$INSTALL_DIR/"

# 8. Регистрация приложения в Launch Services для обновления ассоциаций файлов
echo "Регистрация приложения в macOS Launch Services..."
LS_REGISTER="/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister"

if [ -f "$LS_REGISTER" ]; then
    "$LS_REGISTER" -f "${INSTALL_DIR}/${APP_NAME}.app"
    echo "База Launch Services успешно обновлена!"
else
    echo "Предупреждение: утилита lsregister не найдена по стандартному пути."
    echo "Возможно, потребуется перезагрузить Finder или запустить приложение вручную один раз."
fi

echo "=================================================="
echo "PyMacLauncher успешно установлен!"
echo "Путь установки: ${INSTALL_DIR}/${APP_NAME}.app"
echo "=================================================="
echo ""
echo "Для завершения настройки ассоциаций:"
echo "1. Найдите любой .py файл в Finder."
echo "2. Нажмите Cmd+I (или выберите «Свойства» в контекстном меню)."
echo "3. В разделе «Открыть в приложении» выберите PyMacLauncher."
echo "4. Нажмите кнопку «Настроить все...» (Change All) под выбором программы."
echo "5. Повторите то же самое для файлов с расширением .pyw."
echo ""
echo "Теперь ваши Python-скрипты будут тихо запускаться по двойному клику!"
