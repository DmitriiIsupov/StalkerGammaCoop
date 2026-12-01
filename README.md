# Stalker GAMMA Zone Coop

Кооператив для GAMMA Zone. Полную установку качаете один раз. Потом обновляется только маленький патч.

**Полный архив:** [https://disk.yandex.ru/d/zY9iXrgvRHAsQA](https://disk.yandex.ru/d/zY9iXrgvRHAsQA)

## 1. Первая установка

1. Скачайте полный архив **[GAMMA-Zone-Full.zip](https://disk.yandex.ru/d/zY9iXrgvRHAsQA)** (Яндекс Диск).
2. Распакуйте его куда удобно. В папке должен быть `Play-GAMMA-Zone.cmd`.
3. Скопируйте сюда из этого репозитория файлы:
   - `Update-GAMMA-Zone.cmd`
   - `Update-GAMMA-Zone.ps1`
4. Игру запускайте только через `Play-GAMMA-Zone.cmd`.

## 2. Обновление

Закройте игру. Дважды нажмите `Update-GAMMA-Zone.cmd`.

Скрипт сравнит ваш номер версии с GitHub. Если вышла новая — скачает `GAMMA-Zone-Update.zip` и распакует его поверх установки (как в `ПРОЧИТАЙ.txt`: замена файлов рядом с `Play-GAMMA-Zone.cmd`).

Полный архив заново качать не нужно.

Если автоматическое обновление не сработало, скачайте [GAMMA-Zone-Update.zip](https://github.com/DmitriiIsupov/StalkerGammaCoop/raw/main/GAMMA-Zone-Update.zip) и распакуйте его в папку GAMMAZone с заменой файлов.

## 3. Для автора релиза

1. Соберите новый `GAMMA-Zone-Update.zip` с теми же путями (`Anomaly/...`, `MO2/...`).
2. Увеличьте число в файле `VERSION`.
3. Замените zip в репозитории и отправьте коммит.

Текущая версия патча: см. [VERSION](VERSION).
