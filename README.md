# Stalker GAMMA Zone Coop

Кооператив для GAMMA Zone. Установщик и лаунчер лежат здесь. **Ссылку на полный архив автор даёт отдельно** — в репозитории её нет.

## Установка

1. Скачайте [GAMMA-Zone-Setup.exe](https://github.com/DmitriiIsupov/StalkerGammaCoop/raw/main/GAMMA-Zone-Setup.exe) (лучше вместе с [GAMMA-Zone-Setup.ps1](https://github.com/DmitriiIsupov/StalkerGammaCoop/raw/main/GAMMA-Zone-Setup.ps1)).
2. Запустите `GAMMA-Zone-Setup.exe`.
3. Вставьте **публичную ссылку Яндекс Диска**, которую вам прислали (папка, где лежит `GAMMA-Zone-Full.zip`).
4. Выберите папку латиницей без пробелов, например `C:\Games\GAMMAZone`.
5. Нажмите **Установить**.

На диске желательно **90+ ГБ**. Установщик скачает полный архив по вашей ссылке (умеет докачивать), поставит игру и накатит патч с GitHub. Ссылка запоминается только на этом компьютере, в GitHub не уходит.

Если `GAMMA-Zone-Full.zip` уже целиком лежит в `Downloads`, установщик может взять его оттуда.

Игру запускайте через [GAMMA-Zone-Launcher.exe](https://github.com/DmitriiIsupov/StalkerGammaCoop/raw/main/GAMMA-Zone-Launcher.exe) или ярлык **GAMMA Zone**. Лаунчеру ссылка на Диск не нужна — он качает только маленькие патчи с GitHub.

Если `.exe` не открывается: [GAMMA-Zone-Setup.cmd](https://github.com/DmitriiIsupov/StalkerGammaCoop/raw/main/GAMMA-Zone-Setup.cmd). Консоль: `GAMMA-Zone-Setup.cmd /console`.

## Обновление

Лаунчер → **Играть**. Либо Setup → **Обновить**, либо `Update-GAMMA-Zone.cmd` в папке игры.

Запасной патч: [GAMMA-Zone-Update.zip](https://github.com/DmitriiIsupov/StalkerGammaCoop/raw/main/GAMMA-Zone-Update.zip).

## Ручная установка

Распакуйте `GAMMA-Zone-Full.zip` с вашей ссылки Диска и запустите `Установить игру.cmd`. Потом скопируйте лаунчер из этого репозитория в папку игры.

## Для автора релиза

Ссылку на Диск не коммитьте. Друзьям её шлите лично (чат, Discord).

1. Соберите новый `GAMMA-Zone-Update.zip` с путями `Anomaly/...` и `MO2/...`.
2. Увеличьте число в `VERSION`.
3. Замените zip в репозитории и отправьте коммит.

Текущая версия патча: см. [VERSION](VERSION).
