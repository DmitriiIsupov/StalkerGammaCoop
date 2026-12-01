# Stalker GAMMA Zone Coop

Кооператив для GAMMA Zone. Графический установщик сам качает полный архив и ставит патчи.

**Полный архив на Яндекс Диске:** [https://disk.yandex.ru/d/zY9iXrgvRHAsQA](https://disk.yandex.ru/d/zY9iXrgvRHAsQA)

## Установка

1. Скачайте [GAMMA-Zone-Setup.exe](https://github.com/DmitriiIsupov/StalkerGammaCoop/raw/main/GAMMA-Zone-Setup.exe) (можно вместе с [GAMMA-Zone-Setup.ps1](https://github.com/DmitriiIsupov/StalkerGammaCoop/raw/main/GAMMA-Zone-Setup.ps1) в ту же папку).
2. Запустите `GAMMA-Zone-Setup.exe`.
3. Выберите папку латиницей без пробелов, например `C:\Games\GAMMAZone`.
4. Нажмите **Установить**.

На диске желательно **90+ ГБ**. Установщик:

- скачает `GAMMA-Zone-Full.zip` с Яндекс Диска и умеет докачивать после обрыва;
- распакует комплект и запустит штатную установку игры;
- накатит патч с GitHub;
- покажет прогресс в окне.

Если полный zip уже лежит в `Downloads`, повторно он не качается.

Игру запускайте через **лаунчер** [GAMMA-Zone-Launcher.exe](https://github.com/DmitriiIsupov/StalkerGammaCoop/raw/main/GAMMA-Zone-Launcher.exe) или ярлык **GAMMA Zone** на рабочем столе. Он сам проверит патч на GitHub и затем откроет игру через `Play-GAMMA-Zone.cmd`.

Если `.exe` установщика не открывается, запустите [GAMMA-Zone-Setup.cmd](https://github.com/DmitriiIsupov/StalkerGammaCoop/raw/main/GAMMA-Zone-Setup.cmd). Консольный режим: `GAMMA-Zone-Setup.cmd /console`.

## Обновление

Обычный путь: открыть лаунчер и нажать **Играть** — патч ставится сам, если на GitHub номер в `VERSION` новее.

Можно также снова запустить `GAMMA-Zone-Setup.exe` (кнопка **Обновить**) или `Update-GAMMA-Zone.cmd` в папке игры.

Если автоматика не сработала, скачайте [GAMMA-Zone-Update.zip](https://github.com/DmitriiIsupov/StalkerGammaCoop/raw/main/GAMMA-Zone-Update.zip) и распакуйте в папку игры с заменой файлов.

## Ручная установка

1. Скачайте [GAMMA-Zone-Full.zip](https://disk.yandex.ru/d/zY9iXrgvRHAsQA).
2. Распакуйте и запустите `Установить игру.cmd` из комплекта.
3. После установки скопируйте `Update-GAMMA-Zone.cmd` и `Update-GAMMA-Zone.ps1` в папку игры.

## Для автора релиза

1. Соберите новый `GAMMA-Zone-Update.zip` с путями `Anomaly/...` и `MO2/...`.
2. Увеличьте число в `VERSION`.
3. Замените zip в репозитории и отправьте коммит.

Текущая версия патча: см. [VERSION](VERSION).
