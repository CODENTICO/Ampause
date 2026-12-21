# Ampause

## v1.12.0

### Русский

- В настройках появился раздел «Статистика». На трёх графиках можно сравнить уровень заряда, потребление Mac и мощность зарядки или разряда в один и тот же момент.
- Выберите 24 часа, 7 дней, 30 дней, всю историю или произвольные даты. Сводка покажет время работы от аккумулятора и от сети, число сеансов зарядки и среднюю мощность зарядки.
- Следите за изменением максимальной ёмкости и числом циклов. Число циклов также видно в разделе «Аккумулятор».
- Ampause сохраняет историю на этом Mac с первого запуска версии 1.12.0. Запись включена по умолчанию. Её можно приостановить или удалить всю историю в разделе «Статистика».

**Если у вас 1.11.0 или 1.11.1**, выберите «Позже» и установите 1.12.0 вручную из DMG на GitHub. Эти версии могут зависнуть перед перезапуском.

### English

- Open Statistics in Settings to compare three charts at the same point in time. See the battery level, how much power your Mac uses and how fast the battery charges or discharges.
- Choose the last 24 hours, 7 days, 30 days, all recorded history or a custom date range. The summary shows time on battery and adapter power, charging sessions and average charging power.
- Track changes in maximum capacity and check the cycle count. Battery settings also show the cycle count.
- Ampause records history locally on this Mac from the first launch of 1.12.0. Recording is on by default. You can pause recording or clear all history in Statistics.

**If you use 1.11.0 or 1.11.1**, choose Later and install 1.12.0 manually from the DMG on GitHub. These versions can hang before restarting.

## v1.11.3

### Русский

- Рядом с шестерёнкой теперь видна только мощность зарядки, например «Заряжается · 25 Вт». Надпись появляется после первого замера.
- Если аккумулятор разряжается при подключённом адаптере, строка «Источник питания» показывает мощность разряда, например «Сеть · разряд 5 Вт».
- Результат команды «Обновить показания» ненадолго появляется в строке «Максимальная ёмкость».

**Если у вас 1.11.0 или 1.11.1**, выберите «Позже» и установите 1.11.3 вручную из DMG на GitHub. Эти версии могут зависнуть перед перезапуском.

### English

- The only text next to the settings gear is now the charging rate, such as “Charging · 25 W”. It appears once the first reading is available.
- If the battery drains while the adapter is connected, the Power Source row shows the rate, for example “AC · 5 W drain”.
- The Maximum Capacity row briefly shows the result of Refresh Readings.

**If you use 1.11.0 or 1.11.1**, choose Later and install 1.11.3 manually from the DMG on GitHub. These versions can hang before restarting.

## v1.11.2

### Русский

**Если у вас 1.11.0 или 1.11.1**, выберите «Позже» и установите 1.11.2 вручную из DMG на GitHub. Эти версии могут зависнуть перед перезапуском.

- Исправлено зависание Ampause после загрузки обновления. Теперь в окне видно, когда приложение готовится к перезапуску.
- Если вы закрыли окно, выберите «Ход обновления…» в настройках или в меню Ampause. Загрузка продолжится без повторного запуска.

### English

**If you use 1.11.0 or 1.11.1**, choose Later and install 1.11.2 manually from the DMG on GitHub. These versions can hang before restarting.

- Fixed a hang after downloading an update. The window now shows when Ampause is preparing to restart.
- If you close the window, choose Show Update Progress in Settings or the Ampause menu to reopen it without restarting the download.

## v1.11.1

### Русский

- Установочный образ Ampause (DMG) стал почти вдвое меньше по сравнению с версией 1.11.0.

### English

- The Ampause disk image (DMG) is now nearly half the size of the 1.11.0 download.

## v1.11.0

### Русский

- Настройки теперь открываются в отдельном окне с поиском. Нажмите **⌘,** или щёлкните по шестерёнке на панели.
- Язык Ampause можно выбрать независимо от языка macOS. В разделе **«Строка меню»** появился предпросмотр значка.
- В разделе **«Аккумулятор»** при выборе лимита сразу виден порог возобновления зарядки.
- В строке **«Источник питания»** отображается «Сеть» или «Аккумулятор». После смены источника мощность в ваттах появляется с первым новым замером.
- Правый клик по значку Ampause открывает меню с установленной версией и быстрыми командами. **«Обновить показания»** (⌘R) запрашивает свежие данные аккумулятора и показывает результат на панели.
- Справка по режимам работы и история изменений доступны без интернета. Чтобы раскрыть ответ, нажмите в любом месте строки с вопросом.
- Ampause проверяет наличие обновлений раз в сутки. В разделе **«Основное»** можно отключить автоматическую проверку или запустить её вручную.
- Следующие обновления можно установить прямо из Ampause. В окне обновления вы увидите список изменений. После подтверждения Ampause загрузит обновление, установит его и перезапустится.

### English

- Settings now open in a separate window with search. Press **⌘,** or click the gear in the panel.
- Choose the language for Ampause independently of macOS. The **Menu Bar** section now shows a preview of the icon.
- In **Battery**, you can see when charging will resume as you choose a charge limit.
- **Power Source** shows Power Adapter or Battery. When the source changes, the panel shows wattage as soon as a new reading arrives.
- Right-click the Ampause icon to see the installed version and common commands. **Refresh Readings** (⌘R) fetches fresh battery data and shows the result in the panel.
- Help and version history are available offline. Click anywhere on a question to reveal the answer.
- Ampause checks for updates daily. In **General**, you can turn off automatic checks or check manually.
- Install future updates directly from Ampause. The update window shows what’s new before you confirm. Ampause then downloads and installs the update and restarts.

## v1.9.0

### Русский

Изменения по сравнению с 1.7.7

- Если заряд уже выше лимита, Ampause по умолчанию удерживает текущий уровень. Чтобы разрешить разряд до выбранного процента при подключённом адаптере, включите **«Разряжать до лимита»**.
- Панель теперь показывает, когда Mac получает питание одновременно от сети и аккумулятора. При разряде с подключённым адаптером видна мощность разряда в ваттах.
- Изменились цвета индикатора. Зелёный означает питание от сети, жёлтый с молнией — зарядку, оранжевый — разряд при подключённом адаптере.
- По умолчанию при выходе Ampause восстанавливает исходное состояние лимита и оба порога зарядки. При следующем запуске программа снова применяет выбранный процент. macOS может запросить права администратора.
- Чтобы оставить лимит активным, включите **«Сохранять лимит заряда после выхода»**. Выбор **«Без лимита»** удаляет сохранённый процент.
- При обновлении с 1.7.7 Ampause распознаёт активный лимит 80% с порогом возобновления зарядки 78%. Если исходные пороги неизвестны, при снятии лимита их значения остаются без изменений.
- При выходе Ampause сохраняет настройки лимита, заданные другой программой. Если восстановить исходные параметры не удалось, можно повторить попытку.

### English

Changes since 1.7.7

- If the battery is already above your limit, Ampause now holds its current charge by default. Turn on **Discharge to Charge Limit** to let the battery discharge to your chosen percentage while plugged in.
- The panel now shows when your Mac draws power from both the adapter and the battery. It also shows battery drain in watts while plugged in.
- The indicator colors have changed. Green means adapter power, yellow with a bolt means charging, and orange means battery drain while plugged in.
- By default, quitting Ampause restores the original limit state and both charge thresholds. Ampause reapplies your chosen percentage at the next launch. macOS may ask for administrator authorization.
- Enable **Keep Charge Limit on Quit** to leave the limit active. Choosing **No Limit** clears the saved percentage.
- When upgrading from 1.7.7, Ampause recognizes an active 80% limit with a 78% restart threshold. If the original thresholds are unknown, Ampause leaves the stored values unchanged when disabling the limit.
- Ampause preserves limit changes made by other apps. If restoration fails, you can retry before quitting.

## v1.7.7

### Русский

Ampause позволяет управлять зарядкой из строки меню на MacBook с Apple silicon и macOS 15 или новее.

- Установите лимит заряда от 10 до 99% или выберите «Без лимита».
- Зарядите аккумулятор до 100% перед поездкой. После полной зарядки Ampause автоматически вернёт прежний лимит.
- Перейдите на аккумулятор, не отключая адаптер. Выберите один час или вернитесь к питанию от сети вручную.
- Задайте режим питания отдельно для сети и аккумулятора. В меню видны только режимы, которые поддерживает ваш Mac.
- Посмотрите максимальную ёмкость аккумулятора, мощность зарядки и прогноз времени работы при текущей нагрузке.
- Выберите светлую, тёмную или системную тему. Настройте отображение процентов и цвет индикатора в строке меню, а также запуск при входе в систему.

### English

Ampause puts charging controls in the menu bar on MacBooks with Apple silicon and macOS 15 or later.

- Set a charge limit between 10% and 99% or choose No Limit.
- Charge to 100% before a trip. Ampause automatically restores your previous limit when the battery is full.
- Switch to battery power without unplugging the adapter, for one hour or until you switch back.
- Choose an energy mode for each power source. The menu shows only the modes your Mac supports.
- Check maximum battery capacity, charging power and estimated time remaining based on current usage.
- Choose a light, dark or system theme. Customize the menu bar percentage, indicator colors and launch at login.
