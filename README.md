# <picture><img align="absmiddle" src="docs/okna-heading.png" width="48" height="54" alt=""></picture> Okna

**[Download for Mac / Скачать для Mac (.dmg)](https://github.com/almitner/okna/releases/download/v1.0.2/Okna-1.0.2-arm64.dmg)**

Okna is a lightweight, open-source window manager for Apple silicon Macs running macOS 13 or later. Snap a window to a half, third, or corner of your screen. Send it from your Mac’s built-in display to an external monitor with a single shortcut. It’s so convenient!

## Installation

Open the DMG, drag **Okna.app** to **Applications**, and open it. When prompted, grant Accessibility access so Okna can move and resize windows.

<details>
<summary>If Okna asks for access again after an update</summary>

Choose **Allow Window Management…** from the Okna menu. In the list that opens, select the old `Okna.app` entry and click **−**. Then click **+**, choose `Okna.app` from **Applications**, and turn on its switch.

</details>

<details>
<summary>Build from source</summary>

Install a version of Xcode that supports Icon Composer, open Xcode, and complete the initial setup. In Terminal, run `./Source/build.sh` from the project root. The script creates `Okna.app` in that folder.

</details>

---

«Окна» — лёгкая утилита с открытым исходным кодом для Mac с Apple Silicon и macOS 13 или новее. Одним сочетанием клавиш разместите окно на половине или трети экрана, поставьте его в угол или перенесите со встроенного дисплея Mac на внешний монитор и обратно. Это очень удобно!

## Установка

Откройте DMG, перетащите **Okna.app** в **«Программы»** и запустите приложение. По запросу macOS разрешите приложению управлять окнами.

<details>
<summary>Если после обновления «Окна» снова просит доступ</summary>

Нажмите в меню «Разрешить управление окнами…». В открывшемся списке выберите старую запись `Okna.app` и нажмите **−**. Затем нажмите **+**, выберите `Okna.app` из папки «Программы» и включите переключатель.

</details>

<details>
<summary>Сборка из исходников</summary>

Установите Xcode с поддержкой Icon Composer, откройте его и завершите первичную настройку. В Терминале из корня проекта выполните `./Source/build.sh`. В этой же папке появится `Okna.app`.

</details>

[MIT License](LICENSE)
