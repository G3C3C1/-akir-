# Tekir Reis (-akir-) — Mimari

Godot 4.8 stable, Android. Ekran 1080x1920, ana sahne `scripts/main.tscn`.

## Dosyalar

| Yol | Görevi |
|---|---|
| `project.godot` | Proje ayarları, ana sahne, mikrofon izni (`audio/driver/enable_input`) |
| `default_bus_layout.tres` | Ses kanalları (`Record`, `Voice`) |
| `scripts/main.tscn` | Ana sahne: arka plan, kedi, UI ve denetleyici düğümleri |
| `scenes/cat_rig.tscn` | Kedinin boş kök düğümü |
| `scripts/cat_builder.gd` | Kedi parçalarını kurar (Tail, Body, Eyes, Mouth, CatAnim, TouchArea) |
| `scripts/cat_anim.gd` | Yüz ifadeleri, nefes, kuyruk, tepki animasyonları |
| `scripts/cat_touch.gd` | Kediye dokunma (baş, karın, kuyruk) |
| `scripts/room_switcher.gd` | Odalar arası geçiş ve kaydırma |
| `scripts/room_ui.gd` | Üst sekmeler, oda panelleri, uyku, ses menüsü, "Duş Al", oyun menüsü |
| `scripts/stat_manager.gd` | **Tek durum kaynağı**: açlık, sıkılma, kir, enerji; kayıt |
| `scripts/stat_hud.gd` | Üç üst bar ve kedinin şikayet tepkileri |
| `scripts/drag_base.gd` | Ortak sürükleme: dünya kilidi, isabet testi, parçacıklar |
| `scripts/food_drag.gd` | Yemek şeridi, sürükle-bırak, yeme |
| `scripts/bath_controller.gd` | Sabun, duş başlığı, köpük, kir lekeleri |
| `scripts/voice_repeater.gd` | Mikrofonu dinler, ince sesle tekrarlar |
| `assets/bg/` | Oda arka planları (`beds/` boş) |
| `assets/cat/` | Gövde, kuyruk, yüz sayfası, aksesuarlar |
| `assets/foods/` | Yiyecek/içecek görselleri (klasör adı küçük harf) |
| `assets/ui/` | Simgeler ve cam tema `ui_theme.tres` |
| `assets/sfx/`, `data/` | Şimdilik boş |

## Düğüm yolları

```
Main
├─ Stats            stat_manager.gd (ilk çocuk olmalı)
├─ BgCurrent, BgNext
├─ CatRig           cat_builder.gd
│  ├─ Tail
│  ├─ Body/{Eyes, Mouth, BathOverlay}
│  ├─ CatAnim
│  └─ TouchArea
├─ UI (CanvasLayer)
│  ├─ RoomLabel, SleepShade, TopBarBg
│  ├─ TopBar/{SalonIcon, MutfakIcon, BanyoIcon, ParkIcon}
│  ├─ Badges/Energy        (Food ve Clean gizlenir)
│  ├─ StatBars/{Hunger, Boredom, Dirt}, MoodBubble   (çalışırken oluşur)
│  ├─ SalonPanel/{TalkButton, SleepButton, SoundButton, ...}
│  ├─ MutfakPanel/{PrevButton, FoodButton, NextButton, EatButton, FoodStrip}
│  ├─ BanyoPanel/BathButton
│  ├─ ParkPanel/PlayButton
│  ├─ FoodMenu (kullanılmıyor), GameMenu, SoundMenu
│  └─ RoomController       room_ui.gd
├─ RoomSwitcher
├─ VoiceRepeater/{MicPlayer, VoicePlayer}
├─ FoodDrag
├─ BathController
└─ StatHud
```

## Durum değerleri

| Değer | Zamanla (dk) | Yemek | Oyun | Duş / sabun |
|---|---|---|---|---|
| Açlık (`hunger`) | +3 | -20 | +5 | |
| Sıkılma (`boredom`) | +4 | -8 | -25 | |
| Kirlenme (`dirt`) | +2 | +3 | +8 | Duş Al: -25; duş başlığı: sürekli azaltır |
| Enerji (`energy`) | -1.8 (uykuda +120) | | -5 | |

- Bar doluluğu ve yazısı aynı tam sayıdan gelir: `Stats.percent(key)`.
- 70 ve üstünde kedi şikayet eder (balon + yüz ifadesi).
- Oyun kapalıyken açlık, sıkılma ve kir dörtte bir hızla artar.
- Kayıt: `user://stats.cfg` (durum), `user://bath.cfg` (köpük), `user://tekir.cfg` (ses).

## Sinyal akışları

**Yeme**
1. Kart yukarı çekilir (veya basılı tutulur); `FoodDrag` RoomSwitcher ve TouchArea'yı kilitler.
2. Ağza bırakılır (veya "Ye") → `FoodDrag.food_eaten(food_id)`.
3. `Stats.apply_food()` → `Stats.changed(key, value)`.
4. `StatHud` barı, `BathController` lekeleri aynı karede günceller.

**Sabun / durulama**
1. Araç `button_down` → sürükleme ve kilit.
2. Sabun kedide hareket ettikçe `foam` artar.
3. Duş kedinin üstündeyken `foam` ve `Stats.dirt` azalır (köpüksüz 4 kat yavaş); pasif kir durur.
4. `Stats.changed("dirt")` → bar ve lekeler; `BathController.bath_state_changed(dirt, foam)`.
5. Kir 0 olunca `BathController.became_clean` ve silkinme.

**Oda geçişi**
1. `TopBar/*Icon.pressed` → `RoomSwitcher.go_to_room(i)`, ya da ekranda yatay kaydırma.
2. `RoomSwitcher.room_changed(index, name)` → `room_ui.gd` paneli değiştirir, menüleri kapatır, sesi durdurur.
3. Panelin `visibility_changed` sinyali sürüklemeyi iptal eder.

**Ses tekrarı**
1. `SalonPanel/TalkButton.toggled` → `VoiceRepeater.set_enabled()`.
2. Dinle → yakala → `VoicePlayer` ince sesle çalar, ağız oynar.
3. `VoiceRepeater.state_changed(state)` → buton yazısı ve halkalar; `mic_failed` → "Mikrofon yok".
4. Bekleme süresinden sonra yeniden dinler.

**Oyun**
`res://scenes/minigames/` içinde sahne varsa listelenir, kapatınca `Stats.apply_play()`. Sahne yoksa "Top oyna" düğmesi aynı etkiyi yapar.

## Yeni yemek ekleme

Görseli `assets/foods/` içine koy (küçük harf, örn. `ayran.png`). Şeritte otomatik çıkar; Türkçe ad için `food_drag.gd` içindeki `NAMES` sözlüğüne ekle.
