# Acer Nitro Fan Monitor Plasmoid

[English version → README.md](README.md)

Виджет KDE Plasma 6, который показывает **скорость вентиляторов CPU / GPU (RPM)** и **температуры** ноутбуков Acer Nitro, рисует графики истории и — с дополнительным «продвинутым» провайдером — позволяет **переключать режимы** (Factory / Smart Autofan / Turbo) и задавать **ручную скорость** вентиляторов CPU и GPU.

Все значения берутся с реальных датчиков, ничего не симулируется.

- Компактный вид в панели (иконки + RPM) и полное окно: карточки, температуры, управление, графики
- 7 тем (Acer Nitro красная, NVIDIA зелёная, графит, серебро и др.) и 4 стиля графиков, включая *KDE System Monitor*, который берёт цвета выбранной темы
- Независимые переключатели подписей: карточки, названия вентиляторов, RPM — отдельно для панели, карточек и графиков
- Пороги Warning / Critical, меняющие цвет иконок, текста и точек графика
- Анимация вращения, свои цвета иконки и текста для каждого вентилятора

> **Статус:** разработан и проверен только на **Acer Nitro AN515-44**. См. [Поддерживаемые модели](#поддерживаемые-модели).

---

## На базе каких проектов

| Проект | Что взято |
| --- | --- |
| [limankotovic-byte/fan-monitor-plasmoid](https://github.com/limankotovic-byte/fan-monitor-plasmoid) | Исходный виджет, от которого сделан этот форк (интерфейс, анимация, темы) |
| [OrnelasD-Rogers/acer-nitro-ec](https://github.com/OrnelasD-Rogers/acer-nitro-ec) | hwmon-драйвер ядра для управления вентиляторами и температур Acer Nitro AN515/AN517; поставляемый здесь драйвер — урезанный вариант только для AN515-44 |
| [Totsamuychel/acer-nitro-control](https://github.com/Totsamuychel/acer-nitro-control) | Описание карты регистров EC, режимов (Factory / Turbo / Manual) и порогов Smart Autofan |
| Linux `ec_sys`, `hwmon`, `lm-sensors` | Источники данных только для чтения |

Здесь свои небольшой root-сервис, скрипты установки и адаптация драйвера под AN515-44. Функции RAM / процессов / нагрузки GPU / лаунчера из перечисленных проектов **не** включены.

Лицензия: GPL-3.0-or-later ([LICENSE](LICENSE)); драйвер ядра — GPL-2.0.

---

## Поддерживаемые модели

| Модель | Статус |
| --- | --- |
| **Acer Nitro AN515-44** | ✅ Проверена автором: RPM, температуры, все режимы, ручное управление |
| AN515-46, AN515-54, AN515-55, AN515-56, AN515-57, AN515-58, AN517-55 | ⚠️ **Не проверено.** Апстрим-драйвер [acer-nitro-ec](https://github.com/OrnelasD-Rogers/acer-nitro-ec) заявляет их поддержку, поэтому полный апстрим-драйвер *может* работать с виджетом. См. [Другие модели](#другие-модели-на-свой-риск) |
| Другие Acer / другие бренды | ⚠️ Только общий запасной вариант через hwmon/lm-sensors: показывается всё, что Linux и так отдаёт (вентиляторы, температуры), но **без** управления |

Почему проверена только одна модель: значения лежат во встроенном контроллере (EC), а раскладка регистров у моделей разная. Чтение или запись не тех регистров даёт неверные цифры или странное поведение, поэтому встроенный драйвер и читающий сервис намеренно привязаны к AN515-44.

Узнать модель: `cat /sys/class/dmi/id/product_name`

---

## Требования

| Для чего | Что нужно |
| --- | --- |
| Виджет | KDE Plasma 6, `kpackagetool6`, Python 3 |
| Температуры без доступа к EC | `lm-sensors` (необязательно, если их уже даёт hwmon) |
| **Провайдер 1** (RPM, только чтение) | systemd, OpenRC или runit; `/usr/bin/python3`; модуль ядра `ec_sys`; debugfs |
| **Провайдер 2** (режимы + ручное управление) | systemd, OpenRC или runit; `dkms`; заголовки ядра под `uname -r`; компилятор (GCC или LLVM/Clang для ядер, собранных LLVM); `sudo`. При Secure Boot может понадобиться подпись модуля |

Установка зависимостей (названия пакетов зависят от дистрибутива; автор использовал только семейство Debian/Ubuntu, остальное — ориентир, не проверено):

```sh
# Debian / Ubuntu / PikaOS
sudo apt install dkms linux-headers-$(uname -r) build-essential lm-sensors python3
# Arch / CachyOS / Manjaro
sudo pacman -S dkms linux-headers base-devel lm_sensors python
# Fedora
sudo dnf install dkms kernel-devel gcc make lm_sensors python3
```

---

## Установка

### Какой провайдер выбрать?

| | Провайдер 1 — только чтение | Провайдер 2 — продвинутый драйвер |
| --- | --- | --- |
| RPM вентиляторов | ✅ | ✅ |
| Температуры CPU / GPU / EC | через lm-sensors | ✅ из EC |
| Кнопки Factory / Smart / Turbo | ❌ | ✅ |
| Ручная скорость CPU/GPU (20–100%) | ❌ | ✅ |
| Сборка модуля ядра | нет | да (DKMS) |
| Риск | минимальный (читает EC, ничего не пишет) | запись регистров вентиляторов через проверяющий сервис |

Если сомневаетесь — начните с Провайдера 1, позже можно переключиться повторным запуском установщика.

### Быстрая установка (рекомендуется)

```sh
git clone --branch acer-nitro https://github.com/sexol123/acer-nitro-fan-monitor-plasmoid.git
cd acer-nitro-fan-monitor-plasmoid
./install.sh
```

Запускайте от обычного пользователя, **без** `sudo`: пароль спросят через `sudo` (или `doas`) только для системных частей. Скрипт:

1. спрашивает провайдера (или `./install.sh --service` / `./install.sh --advanced-driver`);
2. устанавливает провайдер (при сбое сборки продвинутого — откат на Провайдер 1);
3. устанавливает/обновляет виджет;
4. спрашивает, перезапустить ли Plasma сейчас (`restart-plasma.sh`).

Затем добавьте **Acer Nitro Fan Monitor Plasmoid** через «Добавить виджеты» (ПКМ по панели/рабочему столу).

> **Продвинутый провайдер, первая установка:** установщик добавляет вас в группу `acer-nitro-control`. **Один раз выйдите из сессии и войдите снова**, иначе виджет не получит доступ к сокету управления и покажет *«Fan controls unavailable»*.

Повторный запуск `./install.sh` безопасен: он обновит файлы уже установленного провайдера, дождётся появления сокета управления и проверит, что сервис отвечает.

### Только виджет (без сервисов датчиков)

```sh
kpackagetool6 -t Plasma/Applet -i acer-nitro-fan-monitor-2.5.0.plasmoid   # первая установка
kpackagetool6 -t Plasma/Applet -u acer-nitro-fan-monitor-2.5.0.plasmoid   # обновление
```

Виджет покажет то, что отдают hwmon / lm-sensors.

### Ручная установка провайдера

```sh
sudo ./system/install-readonly-ec-reader.sh        # Провайдер 1
sudo ./advanced/install-hwmon-control-driver.sh    # Провайдер 2
```

### Перезапуск Plasma

После обновления Plasma может держать старый QML в памяти. Используйте скрипт:

```sh
./restart-plasma.sh
```

Он вызывает `systemctl --user restart plasma-plasmashell.service`, а в сессиях без systemd использует `kquitapp6` + `kstart` / `setsid`.

### Дистрибутивы без systemd (OpenRC, runit, s6…)

- **OpenRC** (Gentoo, Artix OpenRC, Alpine) и **runit** (Void Linux, Artix runit, Devuan) **поддерживаются автоматически** скриптом `./install.sh` и установщиками/удалителями провайдеров (написано по стандартным путям OpenRC/runit, на реальной системе автором не проверялось):
  - Для OpenRC ставятся `/etc/init.d/acer-nitro-ec-reader` или `/etc/init.d/acer-nitro-fan-control` и добавляются в уровень запуска `default`.
  - Для runit ставятся `/etc/sv/acer-nitro-ec-reader/run` или `/etc/sv/acer-nitro-fan-control/run` и симлинк в `/var/service`, `/etc/runit/runsvdir/default` или `/etc/service`.
  - Службы сами подгружают свой модуль ядра (`ec_sys` или `acer-nitro-ec-control`) перед запуском, а сервис управления сам выставляет права группы `acer-nitro-control` на `/run/acer-nitro-fan-monitor/control.sock`.
- На **других init-системах** (s6, dinit, sysvinit) `install.sh` это определит, поставит только виджет и подскажет, что запустить вручную:

```sh
sudo python3 system/acer_nitro_ec_publisher.py          # Провайдер 1 (RPM)
# Провайдер 2: загрузите модуль, скопируйте advanced/fan_control_*.py в
# /usr/libexec/acer-nitro-fan-monitor/ и запустите от root:
sudo python3 advanced/fan_control_service.py
```

---

## Как пользоваться

- **Панель:** иконки вентиляторов с RPM, подсказка при наведении.
- **Окно:** карточки вентиляторов, температуры, панель управления, графики. Выбирается интервал (от 60 секунд до 8 часов) и какие вентиляторы показывать.
- **Режимы** (Провайдер 2): *Factory (Quiet)* — штатная кривая прошивки; *Smart Autofan* — ниже 72 °C штатная кривая, 72–82 °C линейно 20→100 %, от 82 °C Turbo; *TURBO (100%)* — максимум.
- Переключатель **Manual Fan Speed Control** включает отдельные ползунки CPU/GPU (20–100 %, колесо мыши = 5 %). В ручном режиме кнопки режимов неактивны.

### Настройки

*ПКМ по виджету → Настроить…*

| Параметр | Что делает |
| --- | --- |
| Widget theme, Graph style | Внешний вид виджета и графиков |
| Show fan graphs / thresholds | Графики и пунктирные линии Warning/Critical |
| Show fan names in graphs, Show RPM in graphs | Скрыть текст над каждым графиком |
| Show RPM next to fan icon | Скрыть число в компактном виде панели |
| Show CPU/GPU fan cards at the top | Скрыть две верхние карточки |
| Show Fan Speeds / Show Fan Names | Общие переключатели значений RPM и названий |
| Warning / Critical RPM | Пороги смены цвета и скорости анимации |
| Цвета, сторона иконки, разделитель, единица | Настройка компактного вида для каждого вентилятора |

---

## Безопасность

- Виджет работает от вашего пользователя и никогда не пишет в sysfs/EC напрямую.
- **Провайдер 1** открывает EC только на чтение, не запускается без `write_support=N` у `ec_sys` и публикует лишь два числа RPM в `/run/acer-nitro-fan-monitor/rpm.json`.
- **Провайдер 2** — root-сервис на Unix-сокете (`/run/acer-nitro-fan-monitor/control.sock`, группа `acer-nitro-control`, права 0660). Принимает только режимы `factory | smart | turbo | manual` и скорость 20–100 %. Произвольные регистры и значения передать нельзя. При остановке сервис возвращает вентиляторы в Factory.
- Правила sudoers не создаются; Plasma никогда не запускается от root.
- Модуль ядра отказывается загружаться на любой модели, кроме AN515-44 (проверка DMI). Не обходите это.

---

## Другие модели (на свой риск)

Встроенный драйвер жёстко привязан к AN515-44. Если у вас другая модель из списка апстрима (AN515-46/54/55/56/57/58, AN517-55) и вы принимаете риск, можно попробовать **апстрим-драйвер**; с этим виджетом он не проверялся:

1. Узнайте модель: `cat /sys/class/dmi/id/product_name`.
2. Соберите и установите [OrnelasD-Rogers/acer-nitro-ec](https://github.com/OrnelasD-Rogers/acer-nitro-ec) по его README (он тоже создаёт hwmon-чип `acer_nitro_ec` с `fan1/2_input`, `pwm1/2`, `pwm*_enable`, `temp1-3_input`).
3. Поставьте только виджет (`kpackagetool6 …`) и вручную файлы сервиса управления из `advanced/`; сервис ищет hwmon-чип по имени и не зависит от того, какой модуль его создал.
4. Сверяйте RPM с тем, что слышите; при странных значениях немедленно остановитесь.

Важно: **Провайдер 1** (чтение через debugfs) использует смещения регистров AN515-44 — на других моделях не применять. Встроенный DKMS-установщик **Провайдера 2** на них откажется работать. Пожалуйста, сообщайте результаты в issue — таблицу моделей обновим.

---

## Решение проблем

| Симптом | Что проверить |
| --- | --- |
| В карточках `--- RPM` | Провайдер не установлен или сервис остановлен. `./install.sh`, затем `systemctl status acer-nitro-ec-reader.service` (П1) или `acer-nitro-fan-control.service` (П2) |
| `Acer EC unavailable: Permission denied` | Установите Провайдер 1 или 2 |
| **«Fan controls unavailable … No such file or directory»** | Нет сокета управления. `ls -l /run/acer-nitro-fan-monitor/control.sock`; если нет: `sudo systemctl restart acer-nitro-fan-control.service` (один раз, подождите секунду) |
| «Fan controls unavailable … Permission denied» | В текущей сессии вы не в группе `acer-nitro-control`: проверьте `id`, выйдите и войдите заново |
| Сервис `active`, но сокета не видно | Не перезапускайте сервис дважды подряд; один раз: `sudo systemctl restart acer-nitro-fan-control.service` |
| После обновления нет кнопок режимов | Plasma держит старый QML: `./restart-plasma.sh` |
| Ошибка сборки DKMS | Заголовки/компилятор под запущенное ядро: `ls /lib/modules/$(uname -r)/build`; лог: `/var/lib/dkms/acer-nitro-ec-control/1.0.0/build/make.log` |
| Модуль не загружается | `sudo dmesg \| tail -n 80`; если `mokutil --sb-state` показывает enabled — подпишите модуль или используйте Провайдер 1 |
| Два hwmon `acer_nitro_ec` | Нормально, если загружены и читающий, и управляющий драйверы; сервис управления выбирает `acer-nitro-ec-control` |

Полезные команды:

```sh
systemctl status acer-nitro-fan-control.service --no-pager
journalctl -u acer-nitro-fan-control.service -n 40 --no-pager
python3 /usr/libexec/acer-nitro-fan-monitor/fan_control_client.py     # ожидается "ok": true
python3 package/contents/code/sensor_manager.py                        # что читает виджет
```

---

## Удаление

```sh
sudo ./advanced/remove-hwmon-control-driver.sh     # Провайдер 2
sudo ./system/remove-readonly-ec-reader.sh         # Провайдер 1
kpackagetool6 -t Plasma/Applet -r com.sexol123.acernitrofanmonitor
```

Удаление читающего сервиса не выгружает `ec_sys` (им может пользоваться другая программа); модуль остаётся до перезагрузки.

---

## Разработка

```sh
python3 tools/build_plasmoid.py                          # сборка .plasmoid (только stdlib)
python3 -m unittest discover -s tests -v                 # тесты
python3 -m json.tool package/metadata.json >/dev/null    # проверка metadata
```

Структура: `package/` (виджет), `system/` (Провайдер 1), `advanced/` (Провайдер 2: драйвер, сервис, клиент), `tools/`, `tests/`, `install.sh`, `restart-plasma.sh`.

История изменений — в [CHANGELOG.md](CHANGELOG.md).
