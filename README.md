# KINETIC Cine-Engine 🎬

macOS üzerinde **Metal API** ve **Swift** kullanılarak sıfırdan geliştirilen, **sinematik render odaklı**, modüler, hafif ve deterministik bir 3D grafik motoru.

KINETIC, geleneksel oyun motorlarının (Unity, Unreal) getirdiği aşırı soyutlama katmanlarını ve "black box" yapısını ortadan kaldırarak; grafik pipeline'ının her aşamasını şeffaf, pedagojik ve okunabilir bir şekilde sunmayı amaçlayan akademik/araştırma odaklı bir referans motorudur.

---

## 🌟 Öne Çıkan Özellikler

### 1. Metal Render & Işık Pipeline'ı
- **Natif Metal Pipeline**: macOS üzerinde sıfır harici bağımlılıkla doğrudan Metal API ve Metal Shading Language (MSL) ile çalışır.
- **GGX Microfacet Shading**: Metal shaderlarında metallik/pürüzlülük (metallic/roughness) parametreleriyle fiziksel tabanlı GGX specular modeli.
- **Çoklu Işık Desteği**: Shader seviyesinde 8 adet aktif ışık kaynağına (Directional ve Point light) kadar aydınlatma desteği.
- **Mesh Registry**: Aynı mesh tiplerinin (cube, sphere, plane, cylinder) tek bir GPU buffer'ı (`MTLBuffer`) paylaşmasını sağlayan akıllı bellek önbelleği.

### 2. Sinematik Efektler
- **Shadow Mapping**: Birincil yönlü ışığa (directional light) bağlı çalışan derinlik tabanlı gerçek zamanlı gölge haritalama (Shadow Map).
- **Depth of Field (DoF)**: Derinlik dokusu (`hdrDepthTexture`) kullanılarak odak uzaklığı (`focusDistance`) ve diyafram açıklığına (`aperture`) göre fiziksel mercek bulanıklığı (Ring-Disk Poisson Bokeh).
- **Emissive & Bump Materials**: Nesnelerin kendi kendine parlamasını sağlayan Emissive malzeme kanalı ve yüzey pürüzlülüğünü simüle eden prosedürel Bump/Groove shader'ı.

### 3. Post-Processing Chain (Renk & Kompozisyon)
- **HDR Rendering**: Offscreen HDR renk ve derinlik hedef dokuları (`rgba16Float`).
- **Bloom**: Parlaklık eşiğine bağlı çalışan ayrılabilir (separable) Gaussian blur efekt filtresi.
- **CDL Color Wheels**: Lift, Gamma, Gain bazlı profesyonel renk derecelendirme kontrolleri.
- **3D LUT Desteği**: Standart `.cube` uzantılı Look-Up Table dosyalarını doğrudan GPU texture'a yükleyerek renk dönüşümü uygulama desteği.
- **Cinematic Overlays**: Viewport üzerinde 2.39:1 (CinemaScope), 1.85:1 (Flat), 1:1 en-boy oranlı crop maskeleri ve Safe Frame (Action/Title safe) rehber çizgileri.

### 4. Animasyon & Timeline
- **Timeline & Playhead**: Kare tabanlı animasyon oynatma, durdurma, döngü (loop) kontrolleri ve scrubbing.
- **Bezier Eğrileri**: Keyframe verilerini yumuşatmak için kullanıcı tarafından düzenlenebilir Bezier teğet kollu (tangent handles) grafik editörü (Graph Editor).
- **Property Animasyonu**: Nesnelerin Transform (position, rotation, scale), kamera özellikleri ve malzeme renklerinin zamana bağlı animasyonu.

### 5. Dışa Aktarım (Render Queue)
- **PNG Sequence**: offscreen render hedeflerinden ardışık kareler alıp diske sıralı PNG olarak yazma.
- **Natif MP4 Export**: Apple'ın `AVAssetWriter` kütüphanesini kullanarak, kareleri arabelleğe alıp doğrudan yüksek kaliteli `.mp4` formatında sıkıştırıp kaydetme.
- **Canlı İzleme Monitörü**: Dışa aktarım esnasında kalan zaman, geçen zaman, kare hızı (FPS) istatistikleri ve en-boy oranına uygun canlı frame önizleme penceresi.

---

## 🛠️ Editör Kullanımı & UX

- **Hierarchy Panel (Sol)**: Sahnede bulunan geometrileri, ışıkları ve grup klasörlerini ağaç yapısında listeler. Görünürlük (eye icon) tek tıkla açılıp kapanabilir, inline isimlendirme yapılabilir.
- **Metal Viewport (Orta)**: 3D sahnenin canlı Metal renderını gösterir. Orbit, Pan ve Zoom hareketleri fare ile yapılabilir. Seçili entity'ler belirgin bir outline (bounding box) ile çizilir.
- **Navigation Gizmo**: Viewport sağ alt köşesinde Blender tarzı yönlendirme gizmosu ile kamerayı standart açılara ($+X, -Y, +Z$ vb.) anlık hizalayabilir.
- **Inspector Panel (Sağ)**: Seçilen nesnenin veya sahnenin özelliklerini barındırır. Sayısal sliderlar ve renk seçiciler üzerinden canlı güncellemeler viewport'a anında yansır.

---

## 📂 Proje Dizin Yapısı

```
Sources/KineticEngine/
├── App/                  # Uygulama giriş noktası, delegeler ve menü komutları
├── Editor/               # SwiftUI editör panelleri (Timeline, Inspector, Hierarchy, Queue)
├── Math/                 # SIMD matris ve vektör matematik kütüphanesi
├── Renderer/             # Metal render döngüsü, Shaders, Mesh Registry, Grid/Line pipeline
└── Scene/                # KScene, Entity, Transform, Camera, DTO Serialization
tools/                    # Yardımcı betikler ve eklentiler
```

---

## ⚙️ Gereksinimler

- **İşletim Sistemi**: macOS 13.0+ (Ventura veya üstü)
- **Geliştirme**: Swift 5.9+ / Xcode 15+
- **Donanım**: Metal-uyumlu grafik kartına sahip Mac (Apple Silicon önerilir)

## 🚀 Hızlı Başlangıç

Uygulamayı derlemek ve çalıştırmak için terminal üzerinden projenin kök dizininde şu komutu çalıştırmanız yeterlidir:

```bash
swift run
```

> **Not**: KINETIC harici hiçbir üçüncü parti kütüphaneye bağımlı değildir; SPM (Swift Package Manager) üzerinden ek paket indirmeden saniyeler içinde derlenir.

---

## 📝 Lisans ve Akademik Kullanım

Bu proje CENG490 Mezuniyet Projesi kapsamında geliştirilmiştir. Kaynak kodlar eğitim, akademik araştırma ve geliştirme amaçları için açık lisans ile sunulmaktadır.
