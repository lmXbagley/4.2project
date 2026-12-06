# FOUNDATION: DESCENT PROTOCOL

Скоростной first-person arena action на Godot 4.2 (Forward+).
Ближний бой, вертикальность, агрессивные волчьи противники и гигантская
бруталистская бетонная мегаструктура.

## Запуск

```bash
godot --path .          # из корня проекта
```
или откройте папку в Godot 4.2+ и нажмите F5.

## Управление

| Клавиша      | Действие                                   |
|--------------|--------------------------------------------|
| WASD         | Движение                                    |
| Мышь         | Камера                                      |
| Space        | Прыжок при отпускании: тап — обычный, удержание 0.3–1 c — зарядка высоты |
| Shift        | Рывок (dash), работает и в воздухе          |
| Ctrl         | На земле — скольжение (slide), в воздухе — слем (вертикальное падение 120) |
| Space у стены| Walljump (wallrun запускается автоматически) |
| E (удерж.)   | Grappling hook                              |
| ЛКМ          | Быстрая атака (комбо из 3 ударов)           |
| ЛКМ (удерж.) | Заряженная тяжёлая атака                    |
| ЛКМ в воздухе| Удар в полёте (slam)                        |
| ЛКМ в слайде | Атака в скольжении                          |
| ПКМ          | Таран (ram)                                 |
| R            | Рестарт после смерти                        |
| Esc          | Пауза / меню                                |

## Структура

```
scenes/            main.tscn (всё строится кодом из Main.gd)
scripts/autoload/  Settings, Game, VFX, AudioManager
scripts/player/    Player, PlayerCamera, GrappleHook
scripts/movement/  PlayerMovementConfig (resource)
scripts/combat/    AttackData, ClawsWeapon, StyleRank
scripts/enemies/   WolfBase FSM + Hunter/Brute/Stalker + WolfModel
scripts/level/     LevelBuilder, ConcreteMaterials
scripts/ui/        Main, HUD, Menus
shaders/           concrete.gdshader (процедурный PBR-бетон)
```

## Технические заметки

- Движение: quake-подобное ускорение, инерция, coyote time, jump buffer,
  переменная высота прыжка, wallrun/walljump, slide с сохранением импульса,
  grapple с раскачиванием (скорость сохраняется после отпускания).
- Музыка и все звуки синтезируются процедурно при запуске
  (AudioStreamWAV, шины Music/SFX/Ambient/UI).
- Бетон: процедурный трипланарный шейдер (опалубка, швы, трещины, влага).
- Все модели, анимации и уровень генерируются кодом — проекту не нужны
  внешние ассеты.
