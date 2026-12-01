# Stalker GAMMA Zone Coop

Кооператив для GAMMA Zone. Один файл запускает установку и потом ставит патчи.

**Полный архив на Яндекс Диске:** [https://disk.yandex.ru/d/zY9iXrgvRHAsQA](https://disk.yandex.ru/d/zY9iXrgvRHAsQA)

## Автоматическая установка

1. Скачайте [GAMMA-Zone-Setup.cmd](https://github.com/DmitriiIsupov/StalkerGammaCoop/raw/main/GAMMA-Zone-Setup.cmd). Рядом желательно положить [GAMMA-Zone-Setup.ps1](https://github.com/DmitriiIsupov/StalkerGammaCoop/raw/main/GAMMA-Zone-Setup.ps1) — если его нет, cmd сам возьмёт скрипт с GitHub.
2. Запустите `GAMMA-Zone-Setup.cmd`.
3. Укажите короткий путь латиницей без пробелов, например `C:\Games\GAMMAZone`. На диске нужно порядка **90+ ГБ** свободного места (полный архив ~29 ГБ плюс распакованная игра).
4. Установщик сам:
   - скачает `GAMMA-Zone-Full.zip` с Яндекс Диска (умеет докачивать, если оборвалось);
   - распакует комплект и запустит штатный `Install-Game.ps1`;
   - накатит свежий патч с GitHub;
   - положит в папку игры `Update-GAMMA-Zone.cmd`.

Если `GAMMA-Zone-Full.zip` уже лежит в `Downloads` и скачан целиком, повторно качаться не будет.

Игру запускайте через `Play-GAMMA-Zone.cmd` или ярлык **GAMMA Zone**.

## Обновление

Закройте игру и снова запустите `GAMMA-Zone-Setup.cmd`, указав ту же папку — полный архив качаться не будет, только патч.

Либо в папке игры запустите `Update-GAMMA-Zone.cmd`.

Если автоматика не сработала, скачайте [GAMMA-Zone-Update.zip](https://github.com/DmitriiIsupov/StalkerGammaCoop/raw/main/GAMMA-Zone-Update.zip) и распакуйте его в папку игры с заменой файлов.

## Ручная установка

1. Скачайте [GAMMA-Zone-Full.zip](https://disk.yandex.ru/d/zY9iXrgvRHAsQA).
2. Распакуйте и запустите `Установить игру.cmd` из комплекта.
3. После установки скопируйте `Update-GAMMA-Zone.cmd` и `Update-GAMMA-Zone.ps1` в папку игры.

## Для автора релиза

1. Соберите новый `GAMMA-Zone-Update.zip` с путями `Anomaly/...` и `MO2/...`.
2. Увеличьте число в `VERSION`.
3. Замените zip в репозитории и отправьте коммит.

Игроки запускают `Update-GAMMA-Zone.cmd` или снова `GAMMA-Zone-Setup.cmd`.

Текущая версия патча: см. [VERSION](VERSION).
