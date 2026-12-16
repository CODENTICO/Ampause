# Ampause

## 1.7.5

### English

- Ampause runs in the menu bar on Apple silicon MacBooks. Set a charge limit, top up to 100%, switch to battery power without unplugging, or choose an energy mode for each power source.
- Fixed switching to battery power with the cable connected on Macs that report a different adapter control value. Both the one-hour and manual options use the same check.
- Ampause waits for confirmation from the controller and macOS. If the switch cannot be confirmed, it attempts to re-enable the adapter and reports the result. The charge limit stays in place.
- Ampause.app and its PowerControl helper have ad hoc signatures. The DMG is unsigned. This release has no Apple notarization, so macOS may block the first launch. Use the accompanying SHA-256 file to check the download.

### Русский

- Ampause работает в строке меню MacBook с Apple silicon. Можно задать лимит заряда, разово зарядить аккумулятор до 100%, перейти на аккумулятор с подключённым кабелем и выбрать режим питания для каждого источника.
- Исправлен переход на аккумулятор с подключённым кабелем на моделях Mac, где контроллер иначе кодирует состояние адаптера. Исправление действует для переключения на час и до ручного возврата на сеть.
- Ampause дожидается подтверждения от контроллера и macOS. Если переход не подтверждён, приложение пытается включить адаптер и сообщает о результате. Лимит заряда сохраняется.
- Приложение Ampause.app и помощник PowerControl подписаны локально (ad hoc). Образ DMG не подписан. Сборка не прошла нотарификацию Apple, поэтому macOS может заблокировать первый запуск. Для проверки загрузки приложен файл SHA-256.
