![Heicvert: снимки ждут конвертации, настройки слева](docs/screenshots/photos.png)

<img src="docs/icon.png" width="128" alt="">

# Heicvert

[![CI](https://github.com/4yvi/heicvert/actions/workflows/ci.yml/badge.svg)](https://github.com/4yvi/heicvert/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Бесплатный нативный конвертер HEIC для macOS: превращает снимки с iPhone в PNG, JPEG или HEIC поменьше. Написан на SwiftUI с Liquid Glass, внутри есть команда для терминала. [English](README.md) | Русский

## Возможности

- **Снимки и папки** можно бросить в любое место окна или открыть из Finder. Они ждут в списке, пока вы не нажмёте Convert.
- **PNG, JPEG или HEIC**, для двух последних настраивается качество.
- **До и после**: клик по снимку показывает сравнение с результатом и будущий размер.
- **Оригиналы не меняются никогда**, при любых настройках.
- **Дата и камера остаются** в готовом снимке. Место съёмки тоже, если не выключить *Keep photo location*.
- **Если файл уже есть**: спросить по каждому, заменить или сохранить оба.
- **Повторная конвертация** в другой формат без добавления снимков заново.
- **Карточки или список**: для нескольких снимков или папки на сотни.
- Всё происходит на вашем Mac: без аккаунтов, аналитики и сети.

| До и после | Нужен ответ |
| --- | --- |
| ![Сравнение](docs/screenshots/preview.png) | ![Проблемы на карточках](docs/screenshots/problems.png) |

| Много снимков | Пустой список |
| --- | --- |
| ![Список](docs/screenshots/many.png) | ![Пустое окно](docs/screenshots/empty.png) |

Снимки экрана сделаны на выдуманных данных (`--demo`). Интерфейс на английском.

## Форматы

| Формат | Настройка качества | HDR |
| --- | --- | --- |
| PNG | нет, ничего не теряется | не сохраняется |
| JPEG | есть; прозрачность становится белой | сохраняется |
| HEIC | есть | сохраняется |

PNG и JPEG высокого качества часто больше исходного HEIC. Размер виден в окне до конвертации.

Карты глубины и движущаяся часть Live Photos не переносятся.

## Установка

Нужны macOS 26 или новее и Apple silicon. Скачайте `.dmg` из [релизов](https://github.com/4yvi/heicvert/releases/latest) и перетащите приложение в «Программы» или соберите из исходников.

Приложение подписано ad-hoc (без платного Apple Developer ID). Если macOS блокирует скачанную сборку:

```sh
xattr -dr com.apple.quarantine /Applications/Heicvert.app
```

## Команда в терминале

Команда `heic2png` лежит внутри приложения. Чтобы вызывать её по имени:

```sh
sudo mkdir -p /usr/local/bin
sudo ln -s /Applications/Heicvert.app/Contents/Helpers/heic2png /usr/local/bin/heic2png
```

```sh
heic2png IMG_4021.HEIC                    # PNG рядом со снимком
heic2png ~/Photos -r -f jpeg -q 80 -o out # папка с вложенными
heic2png IMG_4021.HEIC -f jpeg --no-location
```

Все параметры: `heic2png --help`.

## Сборка

Нужен Xcode 26 или новее. Сторонних зависимостей нет.

```sh
swift build
swift test
scripts/package.sh      # dist/Heicvert.app, .dmg, .zip
```

## Автор

<img src="docs/author.gif" width="113" align="left" alt="">

Heicvert делает **Alexey Trofimov**.

[4yvi.ru](https://4yvi.ru) · [Другие проекты](https://github.com/4yvi?tab=repositories) · [Сообщить об ошибке](https://github.com/4yvi/heicvert/issues)

<br clear="left">

## Лицензия

[MIT](LICENSE).
