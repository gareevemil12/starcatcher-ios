# Звёздный дождь (StarCatcher)

Детская игра для iPhone: пальчиком ловишь падающие звёздочки. Золотая звёздочка даёт сразу 5 очков. Раунд — 60 секунд, рекорд сохраняется на телефоне.

## Что внутри

- `StarCatcher/` — исходники на Swift (UIKit + Core Graphics, без картинок и сторонних библиотек).
  - `GameView.swift` — вся игра: небо, звёзды, частицы, счёт, время, кнопки.
  - `GameViewController.swift`, `AppDelegate.swift` — обвязка.
  - `Assets.xcassets/AppIcon.appiconset/` — иконка 1024×1024.
- `Resources/` — звуки `pop.wav` и `gold.wav`.
- `Support/Info.plist` — настройки приложения (`com.gareevemil.starcatcher`, iOS 15+, только iPhone, портрет).
- `project.yml` — описание проекта для XcodeGen.
- `tools/gen_assets.py` — заново рисует иконку и звуки.
- `.github/workflows/build.yml` — сборка неподписанного IPA на macOS-раннере GitHub Actions.

## Как получить IPA

Любой push в `main` (или ручной запуск workflow) собирает `StarCatcher-unsigned.ipa` в артефактах Actions. Его нужно подписать своим способом (Sideloadly, AltStore, Scarlet, TrollStore, свой сертификат и т.д.).

## Как пересобрать локально (на Mac)

```sh
brew install xcodegen
xcodegen generate
xcodebuild -project StarCatcher.xcodeproj -scheme StarCatcher -sdk iphoneos -configuration Release CODE_SIGNING_ALLOWED=NO build
```
