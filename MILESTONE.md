# KINETIC Cine-Engine — Milestone & Yol Haritası

> Bu dosya projenin **canlı belgesi**dir. Her anlamlı adımdan sonra güncellenir.
> Amacı: insan ve AI ajanlarının projenin **niyetini, sınırlarını ve mevcut durumunu** tek bakışta anlaması.
>
> **Son güncelleme:** 2026-06-11 — M6 TAMAMLANDI: Toplu kare render dışa aktarma (PNG Sequence), video izleme monitörü ve render sırası (Render Queue) paneli.

---

## 1. Projenin Ana Amacı

**KINETIC Cine-Engine**, macOS üzerinde **Metal** API'si kullanılarak sıfırdan inşa edilen, **sinematik render odaklı**, modüler ve deterministik bir grafik motorudur.

Hedef bir oyun motoru yapmak **değildir**. Hedef:

- Grafik pipeline'ının her aşamasını **açıkça modellemek** (gizli soyutlama yok).
- **Frame-accurate**, tekrarlanabilir, offline render üretmek.
- **Kompozisyon, hareket ve renk** kararlarını birinci sınıf kontroller olarak sunmak.
- Akademik olarak savunulabilir, pedagojik olarak şeffaf bir referans implementasyonu olmak.

## 2. Projenin Kritik Kısmı — "Asla Tavizsiz" İlkeler

Bu prensipler **proje boyunca değişmez**. Yeni bir özellik bunlardan birini bozuyorsa, özellik reddedilir veya yeniden tasarlanır.

1. **Determinizm** — Aynı sahne + aynı zaman damgası → byte-için-byte aynı frame.
2. **Açık pipeline** — Her `MTLCommandBuffer` aşaması kodda izlenebilir; gizli global state yok.
3. **Modülerlik** — `Scene`, `Renderer`, `Animation`, `Output` katmanları yalnızca tanımlı arayüzlerden konuşur.
4. **Veri-odaklı sahne** — Entity'ler veridir; davranış renderer/sistem katmanındadır.
5. **macOS native** — Apple platformları dışında portability hedeflenmiyor (rapordaki Win/Linux ifadesi geçersiz).

## 3. Vaat Edilen Özellikler

### Kesin (Must)
- Metal forward render pipeline (depth + back-face culling).
- 3D mesh + temel material sistemi (base color, lighting model).
- Yapılandırılabilir kamera (position, target, FOV, near/far).
- Entity-component tarzı sahne yönetimi.
- Timeline tabanlı transform animasyonu.
- Post-processing (color grading, tone mapping).
- Frame-by-frame PNG export.
- 3 panelli SwiftUI editör (Hierarchy / Viewport / Inspector).

### Olası (Should)
- Time-based kamera parametre kontrolü (focal length, DoF).
- glTF asset import.
- Sahne JSON serialization (kaydet/yükle).
- Bezier graph editor.
- LUT desteği.

### Açıkça Kapsam Dışı
- Networking, multiplayer.
- Physics simülasyonu.
- Global illumination, ray tracing.
- Asset marketplace, plugin sistemi.
- Windows/Linux desteği.
- Real-time gameplay etkileşimi.

## 4. Sağladığı Kolaylıklar

- **Sıfır kurulum** — `swift run` ile çalışır, Xcode projesi bile gerekmez.
- **Runtime shader compilation** — `.metal` dosyası build pipeline derdi yok; iterasyon hızlı.
- **Live editor** — Inspector'daki her değişiklik viewport'a anında yansır.
- **Tek ortam** — Editör ve runtime ayrı uygulamalar değil; aynı binary.
- **Şeffaf state** — Tüm sahne durumu `KScene` içinde; debug ve serileştirme kolay.

## 5. UI Tasarım Yaklaşımı

### Felsefe
Editör, kullanıcıyı **alt seviye sistem operatörü** değil, **sinematik yönetmen** konumuna alır. Teknik karmaşıklık gizlenmez ama **yapısal, sakin ve odaklı** bir biçimde sunulur.

### Görsel Dil
- **Dark mode öncelikli** — derin gri/siyah paneller, uzun seans için göz yormaz.
- **Aksent renkler** — elektrik mavisi (seçim, aktif eleman), magenta (keyframe — Milestone 4).
- **Tipografi** — sistem fontu, monospace sadece sayısal alanlarda.
- **Yüksek bilgi yoğunluğu, düşük dekorasyon** — gradient, gölge, animasyon yok.

### Layout
- **HSplitView**: Hierarchy (sol, dar) | Viewport (orta, geniş) | Inspector (sağ, dar).
- Viewport üstünde minimal toolbar (mod, FPS, render state).
- Timeline (Milestone 4) viewport'un altına `VSplitView` ile eklenecek.

### Etkileşim Kuralları
- **Açık niyet** — sistem hiçbir zaman kullanıcı verisini kendi başına değiştirmez.
- **Doğrudan numerik kontrol** — slider yanında her zaman text field bulunur.
- **Geri bildirim deterministiktir** — playback ile export aynı sonucu üretir.

## 6. Yol Haritası — Milestone'lar

### ✅ Milestone 1 — Çekirdek (TAMAMLANDI)
**Hedef:** Tek bir küpü Metal ile ekrana getir, etrafına minimal editör kabuğu kur.

- [x] SPM projesi (`Package.swift`)
- [x] `KScene` / `Entity` / `Transform` / `Camera` veri modelleri
- [x] `Renderer` (`MTKViewDelegate`) + forward pipeline + depth
- [x] Embedded MSL shader (Blinn-Phong + Reinhard tonemap + gamma)
- [x] Cube primitive (flat-shaded, 24 vertex)
- [x] 3 panelli SwiftUI editör + dark theme
- [x] Inspector ile canlı transform/material/camera düzenleme

### ✅ Milestone 2 — Sahne ve Kamera Derinleşmesi (TAMAMLANDI)
**Hedef:** Birden fazla nesneyi anlamlı bir sahnede konumlandır, kamerayı interaktif kontrol et.

- [x] Mesh primitives: sphere, plane, cylinder
- [x] Mesh registry (kind → MTLBuffer cache)
- [x] Viewport içinde **orbit / pan / zoom** kamera kontrolü (mouse drag + scroll)
- [x] Grid + world axis gizmo
- [x] **Bonus**: Sağ alt köşe Blender/Maya tarzı navigation gizmo (snap + drag orbit)
- [x] Multi-select (cmd+click) ve duplicate (cmd+D) + delete
- [x] Sahne JSON serialization (`File > Save / Open / New`)

### ✅ Milestone 2.5 — Düzenleme & UX İyileştirmeleri (TAMAMLANDI)
**Hedef:** Editör'ü bir "primitive-koyabildiğin yer"den gerçek bir **çalışılabilir DCC ortamına** dönüştür. M3'e geçmeden önce kullanıcı deneyimini sağlamlaştır.

**Önceliklendirme efsanesi:** ⭐⭐⭐ kritik · ⭐⭐ önemli · ⭐ "nice-to-have"

#### Kullanıcı talepleri
- [x] **Viewport tıklayarak seçim** ⭐⭐⭐ — Mouse pozisyonundan ray-pick: ekrandaki noktayı dünya uzayında ışına çevir, her entity'nin bounding box/sphere'iyle test et, en yakını seç. Shift+click multi-select için.
- [x] **X-Ray mode toggle** ⭐⭐ — Tüm entity'ler yarı-saydam render edilir (alpha blend + depth-write off). Toolbar'da `X-Ray` toggle'ı.
- [x] **Wireframe overlay toggle** ⭐⭐ — Normal render üstüne her entity'nin kenarları çizilir (`MTLTriangleFillMode.lines` ya da barycentric shader). `Wire` toggle.
- [ ] **Intersection highlight toggle** ⭐ — İki mesh'in kesiştiği yüzey çizgisi parlak renkte vurgulanır. *Teknik not: depth-peeling veya stencil-based — pahalı, en son yapılır.* `Intersect` toggle.
- [x] **Hierarchy gruplama** ⭐⭐⭐ — Folder/group node yapısı. Bir grupta toplanan entity'ler ağaç olarak gösterilir, gruba **tek tıkla görünürlük** açıp kapatılır. Group transform'u opsiyonel (M2.5'te sadece organizasyon, M3'te transform cascade).
- [x] **Per-entity görünürlük toggle** ⭐⭐ — Hierarchy'de her satırın yanında göz ikonu. Tek entity de gizlenebilir.

#### Cascade'in önerileri
- [x] **Seçim outline'ı** ⭐⭐⭐ — Seçili entity viewport'ta belirgin bir kenarlıkla çizilir (stencil-based outline veya basit bounding-box gösterimi). Tıklayarak seçim yapınca geri bildirim olarak kritik.
- [x] **Sağ-tık context menüsü** ⭐⭐ — Hem hierarchy'de hem viewport'ta entity'ye sağ tık → Rename / Duplicate / Delete / Group / Hide / Focus.
- [x] **Inline rename** ⭐⭐ — Hierarchy'de entity adına çift-tıkla → text field açılır, enter ile kaydeder. Inspector'a inmeden yeniden adlandırma.
- [x] **Focus on selected (`F` tuşu)** ⭐⭐ — Blender tarzı: seçili entity'yi viewport'un ortasına alacak şekilde kamera target ve mesafesini ayarla.
- [ ] **Hierarchy'de drag-to-reorder** ⭐ — Entity sırasını sürükle-bırak ile değiştir.
- [x] **Snap to grid** (transform editing için) ⭐ — Inspector'da bir `Snap` toggle: position değişimleri 0.5/1.0 birime yuvarlanır.
- [ ] **FPS + draw call overlay** ⭐⭐ — Viewport sol-üstte küçük monospace metin: `60 fps · N draws · M tris`. Performans regresyonlarını anında görmek için.
- [ ] **Bounding box görselleştirme** ⭐ — Seçili entity etrafında ince kutu çizimi (görünürlük toggle'ı ile).
- [ ] **Status bar** ⭐ — En altta tek satır: seçim sayısı, primary entity adı, fare dünya pozisyonu (ground plane'e ışın atıp).
- [ ] **Background rengi inspector** ⭐ — `KScene.clearColor` zaten var ama UI'dan editlenmiyor. Inspector'a "SCENE" sekmesi ekle.

#### Bölünmüş Implementasyon Sırası (önerim)
1. **Selection outline** + **viewport click-to-select** (ikisi birlikte mantıklı, biri olmadan diğeri eksik kalır)
2. **Per-entity visibility** (kolay, hemen değer katar)
3. **X-Ray** + **Wireframe** toggle'ları (shader/pipeline değişiklikleri)
4. **Hierarchy gruplama** (tree data structure)
5. **Inline rename** + **right-click context menu**
6. **Focus (F)** + **FPS overlay**
7. **Intersection highlight** (kompleks, en sona)
8. **Snap to grid**, **bounding box**, **status bar**, **background renk** (kalan polish'ler)

**Kapsam dışı (M3'e bırakılır):** Group transforms cascade, parent-child relationship.

### ✅ Milestone 3 — Asset Sistemi ve Lighting (TAMAMLANDI)
- [x] glTF 2.0 import (TinyGLTF eşdeğeri saf Swift parser ile manuel JSON ve binary çözümleme)
- [x] Mesh/texture asset cache (MeshRegistry ve Scene.assets ile önbellekleme ve serileştirme)
- [x] Light entity (directional + point), shader içinde çoklu ışık desteği (8 adede kadar aydınlatma kaynağı)
- [x] PBR-lite material (metallic/roughness parametreleri ile GGX mikrofacet aydınlatma)

### Milestone 4 — Timeline ve Animasyon (TAMAMLANDI)
- [x] `Track<T>` + `Keyframe<T>` veri yapıları
- [x] Bezier interpolasyon (in/out tangent)
- [x] Timeline panel (alt panel, scrubber + playhead)
- [x] Graph editor (her track için curve)
- [x] Deterministik time evaluation (`evaluate(at: TimeInterval)`)
- [x] Transform + camera + color animasyonu

### ✅ Milestone 5 — Post-processing ve Sinematik Look (TAMAMLANDI)
- [x] Offscreen render target (`MTLTexture`)
- [x] Post FX zinciri: tonemap → bloom → vignette → color grading (lift/gamma/gain)
- [x] LUT desteği (.cube)
- [x] Safe-frame ve aspect ratio overlay'leri

### ✅ Milestone 6 — Frame Export & Render Queue (TAMAMLANDI)
- [x] PNG sequence export (deterministik offscreen ardışık kare render)
- [x] Render queue + progress UI (canlı önizleme monitörü ve en-boy oranlı çözünürlük şablonları)
- [ ] Opsiyonel: ffmpeg ile mp4 birleştirme

### Milestone 7 — Cilalama ve Akademik Teslim
- [ ] Determinizm testi (pixel-hash karşılaştırma)
- [ ] Performance profili (60 FPS demo sahne)
- [ ] Rapordaki çelişkilerin (OpenGL/Win-Linux) Metal/macOS olarak güncellenmesi
- [ ] Class diagram + sequence diagram revizyonu
- [ ] Demo sahne + örnek render output

## 7. Tutarlılığı Koruma Yöntemi (Anti-Drift Protokolü)

Yeni bir özellik veya değişiklik eklenirken **şu sıra** takip edilir:

1. **Niyet kontrolü** — Bu değişiklik Bölüm 1 ile uyumlu mu? Hayırsa reddet.
2. **İlke kontrolü** — Bölüm 2'deki 5 prensipten birini bozuyor mu? Bozuyorsa yeniden tasarla.
3. **Kapsam kontrolü** — Bölüm 3 "Açıkça Kapsam Dışı" listesine giriyor mu? Giriyorsa reddet.
4. **Milestone uyumu** — Aktif milestone'a mı, sonraya mı ait? Sonraysa erteler ve buraya not düşülür.
5. **Mimari yerleşim** — `App / Editor / Renderer / Scene / Math` katmanlarından hangisine ait? Yanlış katmana sızıyorsa düzelt.
6. **Test edilebilirlik** — Determinizm bozuluyor mu? Bozuluyorsa neden kabul edildiği MILESTONE.md'ye not edilir.

### Kod İçi Konvansiyonlar
- Yeni sahne verisi → `Scene/` altında, `ObservableObject`.
- Yeni render aşaması → `Renderer/` altında ayrı dosya, `Renderer.swift` orkestrasyonu yapar.
- Shader değişiklikleri → `Shaders.swift` inside, sürüm notu olarak yorum bırakılır.
- UI paneli → `Editor/` altında, `@EnvironmentObject var scene: KScene` üzerinden bağlanır.
- `Scene` ismi `KScene` olarak kalmaya devam eder (SwiftUI çakışması).

## 8. AI Ajan Notları

Bu projeyle çalışan başka bir AI'ya hızlı brief:

- Dil: **Swift 5.9+**, platform: **macOS 13+**, grafik: **Metal**.
- UI: **SwiftUI** + `MTKView` (`NSViewRepresentable`).
- Build: `swift build` / `swift run` (Xcode projesi yok).
- Sahne kökü: `KScene` (NOT `Scene` — SwiftUI ile çakışır).
- Shader: Swift string literal olarak `Shaders.source` içinde, runtime compile.
- `Uniforms` struct'ı MSL ile **birebir layout uyumlu** olmalı (padding'lere dikkat).
- SPM executable `.app` bundle olmadığı için `KineticAppDelegate` içinde `NSApp.setActivationPolicy(.regular)` zorunlu — yoksa pencere açılmaz.
- Yeni özellik eklerken **Bölüm 7'deki protokolü** uygula ve bu dosyayı güncelle.

## 9. Değişiklik Günlüğü

| Tarih       | Milestone | Özet                                                              |
|-------------|-----------|-------------------------------------------------------------------|
| 2026-05-10  | M1        | İlk iskelet: SPM, KScene, Renderer, MSL shader, 3 panelli editör. |
| 2026-05-10  | M2        | İnteraktif kamera: orbit/pan/dolly + InteractiveMTKView + Reset.  |
| 2026-05-10  | M2        | Mesh çeşitliliği: sphere/plane/cylinder generators + MeshRegistry.|
| 2026-05-10  | M2        | Grid + XYZ axis gizmo: line pipeline + GridMesh + toolbar toggle.  |
| 2026-05-10  | M2        | Navigation gizmo: 2D SwiftUI Canvas, axis snap + drag orbit.       |
| 2026-05-10  | M2 ✅     | Multi-select + duplicate (⌘D) + delete + JSON kaydet/yükle.       |
| 2026-06-11  | M2.5 ✅   | DCC UX: X-Ray/Wireframe, focus (F), grid snap, context menus, inline rename, folder grouping. |
| 2026-06-11  | M3 ✅     | Asset & Light: glTF parser, asset cache, directional/point light entities, PBR-lite shader.   |
| 2026-06-11  | M4 ✅     | Timeline & Animasyon: Oynatma kontrolleri, keyframe kanalları, interaktif Bezier teğet kollu eğri grafiği, auto-key kayıt modu. |
| 2026-06-11  | M5 ✅     | Post-processing & Sinematik Look: HDR render hedefleri, ayrılabilir Gaussian Bloom, vinyet, CDL (Lift/Gamma/Gain) ve temel renk derecelendirme, 3D LUT (.cube) yükleme, safe frame / en-boy oran kılavuzları, ve "Render Export" PNG dışa aktarım desteği. |
| 2026-06-11  | M6 ✅     | Kare Dışa Aktarma & Render Sırası: Yan yana iki sütunlu premium modal render sırası paneli, asenkron toplu render döngüsü, canlı çerçeve önizleme monitörü, render hızı/zamanı istatistikleri ve diske PNG dizisi yazma. |
