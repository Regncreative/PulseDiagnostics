<p align="center">
  <img src="apps/pulse_app/assets/branding/app_icon_128.png" alt="Pulse Diagnostics logosu" width="96" height="96" />
</p>

<h1 align="center">Pulse Diagnostics</h1>

<p align="center">
  <a href="README.md">English</a> · <strong>Türkçe</strong>
</p>

<p align="center">
  <strong>Windows'un gerçekte ne yaptığını görün.</strong><br />
  Windows olay günlüğünü herkesin anlayacağı bir dille anlatan, bilgisayarınızda hiçbir şeyi değiştirmeyen bir uygulama.<br />
  İnternet olmadan çalışır. İzleme yok, hesap yok: Bilgisayarınızdan hiçbir şey çıkmaz.
</p>

<p align="center">
  <a href="https://github.com/Regncreative/PulseDiagnostics/releases/latest"><img alt="Son sürüm" src="https://img.shields.io/github/v/release/Regncreative/PulseDiagnostics?style=flat-square&color=C8F04A&labelColor=111114&label=s%C3%BCr%C3%BCm" /></a>
  <a href="https://github.com/Regncreative/PulseDiagnostics/actions/workflows/ci.yml"><img alt="Otomatik testler" src="https://img.shields.io/github/actions/workflow/status/Regncreative/PulseDiagnostics/ci.yml?branch=master&style=flat-square&label=CI&labelColor=111114" /></a>
  <img alt="Windows 10 ve 11" src="https://img.shields.io/badge/Windows-10%20%7C%2011-0078D4?style=flat-square&logo=windows&logoColor=white&labelColor=111114" />
  <a href="LICENSE"><img alt="MIT lisansı" src="https://img.shields.io/badge/lisans-MIT-22C55E?style=flat-square&labelColor=111114" /></a>
  <img alt="İzleme yok" src="https://img.shields.io/badge/izleme-yok-22C55E?style=flat-square&labelColor=111114" />
</p>

<p align="center">
  <a href="https://trendshift.io/repositories/102083"><img src="https://trendshift.io/api/badge/repositories/102083" alt="Regncreative/PulseDiagnostics, GitHub Trending listesinde (Dart) | Trendshift" width="250" height="55" /></a>
  <a href="https://trendshift.io/repositories/102083"><img src="https://trendshift.io/api/badge/trendshift/repositories/102083/weekly?language=Dart" alt="Regncreative/PulseDiagnostics, Trendshift haftalık Dart listesinde" width="250" height="55" /></a>
  <br />
  <a href="https://upstar.dev/r/Regncreative/Pulse"><img src="https://upstar.dev/badge/Regncreative/Pulse.svg" alt="Regncreative/Pulse, Upstar'da" height="20" /></a>
  <br />
  <sub>GitHub Trending (Dart), Trendshift ve Upstar'da öne çıktı</sub>
</p>

<p align="center">
  <a href="https://github.com/Regncreative/PulseDiagnostics/releases/latest"><strong>Windows için indir</strong></a>
  ·
  <a href="https://apps.microsoft.com/detail/9PNDTLNTJ82T"><strong>Microsoft Store</strong></a>
  ·
  <a href="https://pulsediagnostics.regncreative.com"><strong>Web sitesi</strong></a>
</p>

<p align="center">
  <img src="docs/readme/tr/timeline.png" alt="Pulse Zaman çizelgesi: Windows olayları sade bir dille" width="900" />
</p>

---

## İçindekiler

- [Neden Pulse](#neden-pulse)
- [1.6 sürümündeki yenilikler](#16-sürümündeki-yenilikler)
- [Özellikler](#özellikler)
- [Kurulum](#kurulum)
- [Gizlilik ve güvenlik](#gizlilik-ve-güvenlik)
- [Nasıl çalışır](#nasıl-çalışır)
- [Kaynak koddan derleme](#kaynak-koddan-derleme)
- [Yol haritası](#yol-haritası)
- [Basında](#basında)
- [Belgeler](#belgeler)
- [Pulse nasıl geliştiriliyor](#pulse-nasıl-geliştiriliyor)
- [Kod imzalama politikası](#kod-imzalama-politikası)
- [Katkıda bulunma](#katkıda-bulunma) · [Teşekkürler](#teşekkürler) · [Lisans](#lisans)

---

## Neden Pulse

Windows olup biten hemen her şeyi zaten kaydeder: çökmeleri, başlamayan hizmetleri, sürücü sorunlarını, beklenmedik yeniden başlatmaları. Ama bunları olay numaraları ve XML olarak yazar.

| Olay Görüntüleyicisi'nde yazan | Pulse'ın söylediği |
|---|---|
| Application Error · Olay Kimliği 1000 | Windows Gezgini beklenmedik şekilde kapandı. Windows onu yeniden başlattı. |
| Kernel-Power · Olay Kimliği 41, BugcheckCode 159 | Windows mavi ekranın ardından yeniden başladı. Durdurma kodu: DRIVER_POWER_STATE_FAILURE. |
| Kernel-Power · Olay Kimliği 41, tüm değerler 0 | Bilgisayarın gücü kesildi veya bilgisayar aniden durdu. Güç kaynağını, sıcaklıkları ve hız aşırtmayı denetleyin. |
| Service Control Manager · Olay Kimliği 7031 | Bir Windows hizmeti çöktü. Windows onu kurtarmak için bir işlem planladı. |

Pulse **izler, açıklar ve gösterir**. Windows'ta hiçbir şeyi değiştirmez: Başka programların içine girmez, Windows dosyalarına dokunmaz, temizlik veya hızlandırma yapmaz.

### Pulse, Olay Görüntüleyicisi ve Güvenilirlik İzleyicisi

Windows'ta bunun için iki araç var. Pulse onların yerini almaz, ikisinin arasında durur.

| | Olay Görüntüleyicisi | Güvenilirlik İzleyicisi | Pulse |
|---|---|---|---|
| Dil | Olay numaraları ve XML | Kısa sorun başlıkları | Önce sade cümleler, isterseniz teknik ayrıntı ve ham XML |
| Kapsam | Tüm günlükler | Çökmeler, başarısız güncellemeler, kurulumlar | Seçilmiş Windows olayları ve sizin eklediğiniz en fazla 16 günlük, canlı |
| Canlı izleme | Elle yenilenir | Günlük geçmiş | Canlı Zaman çizelgesi ve Sistem sağlığı |
| Donanım ve uygulamalar | — | — | İşlemci, bellek, ekran kartı, disk ve ağ, uygulama uygulama |
| Birbiriyle ilgili olaylar | Ayrı satırlar | Güne göre gruplu | Tek sorun altında birleştirilmiş |
| Kimin için | Yöneticiler | Çökmelere kısaca bakmak isteyenler | Meraklı kullanıcılar ve teknik destek verenler |

---

## 1.7 sürümündeki yenilikler

- **Sorun çıktığında bilgisayar ne yapıyordu?** Zaman çizelgesi, olayların yanında işlemci, bellek, disk, ağ ve ekran kartının grafiğini ve o anda en çok kullanan uygulamaları gösterir.
- **Bir haftalık geçmiş.** Yeni Geçmiş sayfasında son yedi gün var, her gün bir satır. PulseService dakikada bir kaydeder, kayıtlar yalnızca bu bilgisayarda kalır. Ayarlar'dan kapatabilir ve silebilirsiniz.
- **Yeni arayüz.** Her sayfa, önemli olanı söyleyen bir cümleyle başlar. Sistem sağlığı, Çökmeler, Envanter, Raporlar, Tanılama, Asistan ve Ayarlar yeniden tasarlandı.
- **Türkçe Pulse:** sayfalardan olay açıklamalarına ve Kurulum'a kadar.
- **Yeni logo** ve ekran okuyucuların kullanabildiği adlar ve başlıklar.

Tüm notlar (İngilizce): [v1.7.0](docs/releases/v1.7.0.md) · [CHANGELOG](CHANGELOG.md)

## 1.6 sürümündeki yenilikler

- **Çökmeler sayfası.** Son 7, 30 veya 90 gündeki mavi ekranlar, uygulama çökmeleri ve donmaları, beklenmedik yeniden başlatmalar, ekran kartı sürücüsü sıfırlamaları, hizmet çökmeleri ve donanım hataları tek sayfada, nedenlerine göre gruplanmış olarak ve her gün için bir çubukla.
- **Neden çöktüğü, sade bir dille.** Her grup ne olduğunu, ne sıklıkta olduğunu, uygulamanın hangi dosyada çöktüğünü ve bu dosyanın uygulamaya mı, Windows'a mı, bir sürücüye mi yoksa başka bir programa mı ait olduğunu, hangi sürümlerde yaşandığını ve ne deneyebileceğinizi söyler.
- **Zaman çizelgesinde adıyla çökmeler.** "Uygulama çöktü" yerine "Discord çöktü", hata ve dosya bilgisiyle.
- **Çökme geçmişi raporu** ve yerel Asistan için çökme geçmişi aracı.
- **1.6.1:** Uygulamanın adı artık Pulse Diagnostics. PulseService, Kablosuz LAN Hizmeti özelliği olmayan Windows Server'da da başlar. İki ekran kartı olan bilgisayarlarda Sistem sağlığı, harici olanı gösterir.
- **1.6.2:** En fazla 16 olay günlüğünü daha izleyin, sık kullandıklarınızı sabitleyin ve Zaman çizelgesini tek bir günlüğe göre süzün. Pulse boştayken işlemciyi çok daha az kullanır, Başlat menüsünde iki yerine tek kayıt görünür ve canlı Zaman çizelgesi hiçbir pencerede açık değilken PulseService olay okumayı bırakır.
- **1.6.3:** Zaman çizelgesi, başka bir sayfa açıkken veya Pulse başlarken Windows'un kaydettiği olayları da gösterir. Kritik olay bildirimleri her sayfada ve Pulse'tan yalnızca saatin yanındaki simge kalmışken de gelir. Dışa aktarılan dosyalar seçtiğiniz klasöre kaydedilir, açtığınız `.evtx` dosyasındaki olayları içerir ve başka hesapların ve bilgisayarların adlarını gizler.

Tüm notlar (İngilizce): [v1.6.3](docs/releases/v1.6.3.md) · [v1.6.2](docs/releases/v1.6.2.md) · [v1.6.1](docs/releases/v1.6.1.md) · [v1.6.0](docs/releases/v1.6.0.md) · [CHANGELOG](CHANGELOG.md)

## 1.5 sürümündeki yenilikler

- **Tüm ekran kartları.** Hem tümleşik hem harici ekran kartı olan bilgisayarlarda Sistem sağlığı ikisini de, yükü ve belleğiyle gösterir. Ekran kartı yükü artık Görev Yöneticisi'nin yaptığı gibi hesaplanıyor.
- **Beklediğiniz olayları gizleyin.** "Bunun gibi olayları gizle", bir olay türünü Zaman çizelgesinden ve sayılardan çıkarır. Kaç olayın gizlendiği görünür, Ayarlar'dan geri getirebilirsiniz. Raporlar ve dışa aktarılan dosyalar yine her olayı içerir.
- **Aynı anda tek Pulse.** Pulse zaten açıksa yeniden başlatmak onun penceresini öne getirir, yalnızca saatin yanındaki simgesi kalmış olsa bile.

Tüm notlar (İngilizce): [v1.5.0](docs/releases/v1.5.0.md) · [CHANGELOG](CHANGELOG.md)

## 1.4 sürümündeki yenilikler

**1.4.3**: Çıkarken çökme giderildi, Asistan biçimli metin gösteriyor ve Enter ile gönderiyor, Zaman çizelgesinde kendi tarih aralığınızı seçebiliyorsunuz ve Pulse sorunsuz kaldırılıyor.

**1.4.2**: Disk bölümü tüm sürücülerin toplamını verir ve sistem diskinin ayrıntılarını yeniden gösterir.

**1.4.1**

- **Her diskin sağlığı**: Her disk için sıcaklık ve SMART bilgisi. NVMe sürücülerde aşınma, yedek kapasite, çalışma süresi, güvensiz kapanmalar ve ortam hataları da var.
- **Bilgisayarı ne uyandırdı**: Uyku modundan uyanmanın arkasındaki aygıt veya zamanlanmış görev.
- **Secure Boot olayları açıklanıyor**, başarısız SBAT güncellemesi de dahil.
- **Daha çok şey bilen bir Asistan**: Komut satırları, işlemci süresi, özel bellek ve Windows hizmetleri. Bağlantı noktası ve API anahtarı ayarlanabilir. Yine yalnızca bu bilgisayardaki yapay zekâyla konuşur.

**1.4.0**

- **Mavi ekranlar ve ani yeniden başlatmalar açıklanıyor.** Kernel-Power 41 ve bug check 1001 olaylarının verisi okunur: durdurma kodunun adı, çoğunlukla neden olduğu ve sırada neye bakmanız gerektiği. Pulse; güç düğmesiyle kapatmayı, güç kesintisini ve WHEA donanım hatalarını da birbirinden ayırır, mavi ekranı ardından gelen yeniden başlatmayla birleştirir.
- **Başka bir bilgisayarın `.evtx` dosyasını açın.** Yardım ettiğiniz bilgisayarda olay günlüğünü dışa aktarın ve Pulse'ta aynı şekilde okuyun, PulseService bağlı değilken bile.
- **Paylaşabileceğiniz raporlar.** Dışa aktarılan dosyalarda kullanıcı ve bilgisayar adları, profil yolları, hesap SID'leri, IP ve MAC adresleri ve seri numaraları siz değiştirmedikçe gizlenir.
- **Güncelleme bildirimi**, GitHub sürümü için (elle veya haftalık, baştan kapalı).

Tüm notlar (İngilizce): [v1.4.3](docs/releases/v1.4.3.md) · [v1.4.2](docs/releases/v1.4.2.md) · [v1.4.1](docs/releases/v1.4.1.md) · [v1.4.0](docs/releases/v1.4.0.md) · [CHANGELOG](CHANGELOG.md)

---

## Özellikler

**Zaman çizelgesi**
- Windows olay günlüğü canlı olarak, sade bir dille ve en yenisi en üstte. Yanında bilgisayarın o sırada ne yaptığını gösteren grafik ve onu en çok kullanan uygulamalar
- Bir olaya, grafiğe veya son 24 saati gösteren zaman çubuğuna tıklayın, o anı görün
- Her olay için Açıklama · Teknik · Ham veri görünümleri
- Birbiriyle ilgili olaylar bir arada (uygulama çökmesi ve hata raporu, mavi ekran ve yeniden başlatma, hizmet çökmesi ve kurtarma)
- Arama; önem düzeyi, kaynak, kategori, sağlayıcı, olay kimliği, işlem ve zamana göre süzme; kayıtlı aramalar, yer imleri ve sabitleme
- *Olay günlüklerini yönet* ile en fazla 16 Windows günlüğünü daha izleme, sık kullanılanları sabitleme ve tek günlüğe göre süzme
- Dışa aktarılmış `.evtx` dosyalarını açma, görünümü JSON veya CSV olarak dışa aktarma

**Çökmeler**
- Son 7, 30 veya 90 gündeki mavi ekranlar, uygulama çökmeleri ve donmaları, beklenmedik yeniden başlatmalar, ekran kartı sürücüsü sıfırlamaları, hizmet çökmeleri ve donanım hataları, nedenlerine göre gruplanmış
- Ne olduğu ve ne deneyebileceğiniz, ne sıklıkta ve hangi sürümlerde yaşandığı, uygulamanın çöktüğü dosya ve onu kimin hazırladığı
- Her Windows olayı, Zaman çizelgesindeki Açıklama · Teknik · Ham veri görünümleriyle açılır

**Sistem sağlığı**
- Bilgisayarın ne yaptığını ve bunun arkasında hangi uygulamanın olduğunu söyleyen bir cümle
- İşlemci (meşgul geçen sürenin payı, güncel Windows 11'deki Görev Yöneticisi gibi), bellek, disk, ağ ve ekran kartı için birer satır: son dakika ve en çok kullanan uygulamalar
- Tüm uygulamalar ve hizmetler, beşini de ne kadar kullandıklarıyla, şu an veya son 24 saatin herhangi bir anı için
- İşlemci veya bellek uzun süre yüksek kaldığında, isterseniz saatin yanından uyarı

**Geçmiş**
- Son yedi gün, her biri bir satır: bir cümle, günün grafiği ve sorunları. Her olay ve her gün Zaman çizelgesinde açılır
- PulseService dakikada bir kaydeder. Kayıt bu bilgisayarda kalır, Ayarlar'dan kapatılıp silinebilir

**Envanter**
- Sistem: anakart, BIOS, işlemci, bellek modülleri, depolama, ağ bağdaştırıcıları, pil
- Aygıtlar: USB, PCI, ekranlar, ses, Bluetooth, yazıcılar
- Yazılım: yüklü programlar, sürücüler ve Windows hizmetleri

**Raporlar ve Tanılama**
- Çökme geçmişi, Zaman çizelgesi, Sistem sağlığı, Tanılama ve Envanter raporları PDF, HTML, CSV veya JSON olarak. Dosyayı kaydetmeden önce görürsünüz
- Pulse'ın hizmetinin ve bağlantısının durumu, bir hata bildirimine ekleyebileceğiniz destek paketiyle

**Asistan (isteğe bağlı)**
- Bu bilgisayar hakkında istediğiniz gibi sorun; yanıtı burada kendi çalıştırdığınız bir model verir: **Ollama**, **LM Studio** veya llama.cpp gibi OpenAI uyumlu başka bir sunucu
- Yalnızca bu bilgisayarda çalışır, yalnızca okur. Komut çalıştıramaz, ayar değiştiremez

**Uygulama**
- Türkçe ve İngilizce, Windows'un dilinde veya sizin seçtiğiniz dilde
- Koyu renkli Midnight tasarımı, Ctrl+K ile komut araması, her ekran ölçeğine uyum
- Görünümü anında örnek üzerinde gösteren Ayarlar ve Pulse'ın bu bilgisayarda neyi ne kadar sakladığını listeleyen bir sayfa

<p align="center">
  <img src="docs/readme/tr/history.png" alt="Geçmiş: son yedi gün" width="99%" />
</p>
<p align="center">
  <img src="docs/readme/tr/crashes.png" alt="Çökmeler" width="49%" />
  <img src="docs/readme/tr/system-health.png" alt="Sistem sağlığı" width="49%" />
</p>
<p align="center">
  <img src="docs/readme/tr/assistant.png" alt="Asistan" width="49%" />
  <img src="docs/readme/tr/inventory.png" alt="Envanter" width="49%" />
</p>
<p align="center">
  <img src="docs/readme/tr/reports.png" alt="Raporlar" width="49%" />
  <img src="docs/readme/tr/diagnostics.png" alt="Tanılama" width="49%" />
</p>

<p align="center"><sub>Ekran görüntüleri uygulamanın kendisinden, örnek verilerle oluşturuldu (<code>apps/pulse_app/test/screenshots</code>).</sub></p>

---

## Kurulum

**Gerekenler:** 64 bit (x64) Windows 10 veya 11. Microsoft Store sürümü için Windows 10 sürüm 2004 veya sonrası gerekir. Arka plandaki hizmeti kurmak için yönetici onayı istenir (bir kez).

### GitHub sürümü

1. [Son sürümden](https://github.com/Regncreative/PulseDiagnostics/releases/latest) `PulseDiagnostics-Setup-<sürüm>-windows-x64.exe` dosyasını indirin.
2. Çalıştırın ve yönetici onayını verin. Kurulum, gerekiyorsa Visual C++ dosyalarını yükler, PulseService'i kaydeder ve başlatır.
3. Başlat menüsünden Pulse Diagnostics'i açın.

Sürümde bir de ZIP dosyası bulunur. O da PulseService'e gerek duyar, yani kurulum gerektirmeyen bir sürüm değildir ([ayrıntılar](docs/architecture/40-portable-vs-service.md), İngilizce).

### Microsoft Store

[Microsoft Store'da Pulse Diagnostics](https://apps.microsoft.com/detail/9PNDTLNTJ82T): Hizmet uygulamayla birlikte gelir, güncellemeler Store üzerinden yüklenir.

### İndirdiğiniz dosyayı doğrulayın

Her sürümün SHA-256 özetleri `SHA256SUMS.txt` dosyasındadır:

```powershell
Get-FileHash .\PulseDiagnostics-Setup-1.7.0-windows-x64.exe -Algorithm SHA256
```

Sürümler henüz dijital olarak imzalı değil (bkz. [Kod imzalama politikası](#kod-imzalama-politikası)). Bu yüzden SmartScreen veya bazı virüsten koruma programları yeni dosya için uyarı gösterebilir. Daha fazla yardım (İngilizce): [kurulum kılavuzu](docs/guides/installation.md) · [sorun giderme](docs/guides/troubleshooting.md) · [yükseltme notları](docs/guides/upgrade-notes.md)

---

## Gizlilik ve güvenlik

- **Yalnızca okur.** Pulse, Windows verilerini resmi yollardan okur ve sistemde hiçbir şeyi değiştirmez.
- **Bilgisayarınızdan hiçbir şey çıkmaz.** İzleme, kullanım istatistiği, çökme bildirimi, hesap veya bulut yok.
- **Ağı yalnızca siz isterseniz kullanır:** Asistan yalnızca `localhost` ile, yani bu bilgisayarla konuşur. Güncelleme denetimi (GitHub sürümü) yalnızca siz istediğinizde veya haftalık denetimi açtığınızda GitHub'a bağlanır.
- **Bir haftalık geçmiş, yalnızca bu bilgisayarda.** PulseService dakikada bir bilgisayarın ne kadar meşgul olduğunu ve onu en çok hangi uygulamaların kullandığını kaydeder. Pencere başlıklarını, dosyaları ve web sitelerini asla kaydetmez. Bilgisayarın diğer kullanıcıları sizin uygulamalarınızın adlarını görmez. Ayarlar'dan kapatabilir ve silebilirsiniz.
- **Sınırlı yetki.** PulseService, SYSTEM olarak değil `LocalService` olarak çalışır. Uygulamayla, ağdan erişilemeyen yerel bir kanal üzerinden konuşur.
- **Paylaşılabilir dosyalar.** Raporlarda ve dışa aktarılan dosyalarda kişisel bilgiler siz değiştirmedikçe gizlenir.

Ayrıntılar (İngilizce): [güvenlik kılavuzu](docs/guides/security.md) · [SECURITY.md](SECURITY.md) (güvenlik açığı bildirme) · [gizlilik politikası](https://pulsediagnostics.regncreative.com/privacy)

---

## Nasıl çalışır

```
┌──────────────────────────────────────────────────────────────┐
│                           Windows                            │
│   Olay günlüğü · PDH · DXGI · IP Helper · ETW (ağ) · SetupAPI│
└──────────────────────────────┬───────────────────────────────┘
                               │ yalnızca okuma
┌──────────────────────────────▼───────────────────────────────┐
│               PulseService (C++20, LocalService)             │
│     Toplayıcılar · çökme açıklayıcı · sade dile çeviri ·     │
│     sağlık · envanter · IPC sunucusu                         │
└──────────────────────────────┬───────────────────────────────┘
                               │ yerel kanal (ikili protokol)
┌──────────────────────────────▼───────────────────────────────┐
│                  Pulse uygulaması (Flutter)                  │
│ Zaman çizelgesi · Sistem sağlığı · Geçmiş · Çökmeler · …     │
└──────────────────────────────────────────────────────────────┘
```

- **PulseService** olayları toplar ve açıklar. Olay günlüğü kayıtları `EvtQuery` / `EvtSubscribe` ile okunur. Uygulama başına ağ kullanımı, Pulse'ın kendi ETW oturumundan gelir ([ADR-009](docs/architecture/decisions/ADR-009-health-network-etw.md)).
- **Pulse uygulaması** arayüzü gösterir. Dışa aktarılmış `.evtx` dosyalarını, oturumu açık kullanıcı olarak çalışan `PulseService.exe --read-evtx` okur ([ADR-014](docs/architecture/decisions/ADR-014-open-exported-evtx.md)).
- Çekirdek düzeyindeki etkinliklerin Zaman çizelgesine ETW ile gelmesi planlanıyor, sürücüyle asla ([ADR-015](docs/architecture/decisions/ADR-015-kernel-activity-via-etw.md), öneri aşamasında).

Mimari ve kararlar (İngilizce): [docs/architecture](docs/architecture/README.md)

---

## Kaynak koddan derleme

Gerekenler: C++ içeren Visual Studio 2022+ Build Tools (CMake ve Ninja), Flutter (stable) ve kurulum programı için [Inno Setup 6](https://jrsoftware.org/isinfo.php).

```powershell
# Hizmet, konsol kipinde (kurulum gerekmez)
.\tools\scripts\run_service_console.ps1

# Uygulama, ikinci bir terminalde
.\tools\scripts\run_app.ps1

# Testler
ctest --test-dir build/service
cd apps\pulse_app; flutter analyze; flutter test

# Kurulum programı ve ZIP, dist\ klasörüne
.\tools\scripts\package_beta.ps1
```

Sürümleri [`.github/workflows/release.yml`](.github/workflows/release.yml) derler. `vX.Y.Z` etiketi, özetleriyle birlikte bir taslak sürüm oluşturur. Ayrıntılar (İngilizce): [BUILD.md](BUILD.md) · [DEVELOPMENT.md](DEVELOPMENT.md)

**Klasörler**

| Yol | İçindekiler |
|---|---|
| `apps/pulse_app/` | Flutter masaüstü uygulaması ve testleri (`test/`) |
| `service/pulse_service/` | Windows hizmeti ve testleri (`test/`) |
| `shared/` | İletişim protokolü (C++ ve Dart) ve ortak sabitler |
| `tools/` | Kurulum programı, paketleme ve geliştirme betikleri, IPC sınama araçları, görsel üreticileri |
| `docs/` | Mimari, kararlar (ADR), kılavuzlar ve sürüm notları |

---

## Yol haritası

- [x] Olay günlüğünden sade dilli Zaman çizelgesine, canlı izleme
- [x] Sistem sağlığı, Envanter, Raporlar, Tanılama
- [x] Yerel Asistan (Ollama / LM Studio), Microsoft Store sürümü — 1.1
- [x] Midnight tasarımı — 1.2
- [x] Kararlılık sürümü, yaklaşık 100 MB daha küçük — 1.3
- [x] Çökme açıklamaları, `.evtx` açma, kişisel bilgileri gizleyen dosyalar, güncelleme bildirimi — 1.4
- [x] Tüm ekran kartları, beklenen olayları gizleme, aynı anda tek Pulse — 1.5
- [x] Çökmeler sayfası: nedenlerine göre gruplanmış çökme geçmişi — 1.6
- [x] Olayların yanında bir haftalık geçmiş, yeni arayüz, Türkçe — 1.7
- [ ] Dijital olarak imzalı sürümler (SignPath Foundation, inceleniyor)
- [ ] Zaman çizelgesinde ETW ile uygulamaların başlaması ve kapanması ([ADR-015](docs/architecture/decisions/ADR-015-kernel-activity-via-etw.md))
- [ ] Mavi ekranlar için minidump çözümlemesi
- [ ] Kurulum gerektirmeyen sürüm (ertelendi, bkz. [40](docs/architecture/40-portable-vs-service.md))
- [ ] Eklenti sistemi, oturum kaydı ve zaman çizelgesini yeniden oynatma

Her özellik tek bir soruyu yanıtlamalı: **"Windows şu anda ne yapıyor?"**

---

## Basında

- **IT-Connect** (Fransa, 24 Ekim 2026) — [*Pulse : les journaux d’événements de Windows facilement lisibles, avec de l’IA locale*](https://www.it-connect.fr/pulse-journaux-evenements-de-windows-facilement-lisibles-avec-ia-locale/), yazan: Florian Burnel. Pulse 1.5'i anlatıyor ([İngilizcesi](https://www.it-connect.tech/pulse-makes-windows-event-logs-readable-with-local-ai/)). Asistan yalnızca bu bilgisayardaki yapay zekâya bağlanır (127.0.0.1). Başka bir bilgisayardaki Ollama veya LM Studio bilerek desteklenmez.
- **TecnoAndroid** (İtalya, 18 Ekim 2026) — [*Pulse per Windows 11: il Visualizzatore eventi diventa leggibile*](https://www.tecnoandroid.it/news/pulse-per-windows-11-il-visualizzatore-eventi-diventa-leggibile-1994644/), yazan: Manuel De Pandis. Yazıda geçen PulseMCP 1.3'te kaldırıldı. Asistan yalnızca bu bilgisayardaki yapay zekâyla konuşur.
- **IlSoftware.it** (İtalya, 13 Ekim 2026) — [*Visualizzatore eventi Windows 11 più comprensibile con un tool open source*](https://www.ilsoftware.it/focus/visualizzatore-eventi-windows-11-migliorato-pulse/), yazan: Michele Nasi. Yazı Pulse 1.2'yi anlatıyor. Orada geçen AI Integration (MCP) yerini 1.3'te yerel Asistan'a bıraktı.

---

## Belgeler

Belgeler İngilizcedir.

| Belge | Konusu |
|---|---|
| [AGENTS.md](AGENTS.md) | Ürünün ilkeleri ve geliştirme kuralları |
| [docs/architecture](docs/architecture/README.md) | Mimari ve kararlar |
| [docs/guides](docs/guides/installation.md) | Kurulum, sorun giderme, yükseltme notları, güvenlik |
| [docs/releases](docs/releases/v1.7.0.md) | Sürüm notları |
| [CHANGELOG.md](CHANGELOG.md) | Sürüm geçmişi |
| [BUILD.md](BUILD.md) · [DEVELOPMENT.md](DEVELOPMENT.md) | Derleme ve yerel çalışma |
| [CONTRIBUTING.md](CONTRIBUTING.md) · [SECURITY.md](SECURITY.md) | Katkıda bulunma ve güvenlik açığı bildirme |

---

## Pulse nasıl geliştiriliyor

Pulse'ı tek bir geliştirici, yapay zekâ kodlama asistanlarının yardımıyla hazırlıyor. Bu asistanların uyduğu yönergeler [AGENTS.md](AGENTS.md) dosyasındadır. Aynı dosya ürünün kural kitabıdır (yalnızca okuma, her şey yerelde, yalnızca resmi Windows arabirimleri).

- Pulse'ın ne yapacağına, nasıl görüneceğine ve neyin yayımlanacağına ben karar veririm.
- Her değişiklik testlerden ve otomatik denetimlerden geçer. Her sürüm yayımlanmadan önce gerçek bilgisayarlara kurulup denenir.
- Kaynak kodun tamamı MIT lisansıyla burada. Pulse'ın tam olarak ne çalıştırdığını herkes inceleyebilir.

Hata bildirimleri ve kod incelemeleri çok işe yarar: Bir issue açın.

---

## Kod imzalama politikası

Pulse Diagnostics'in Windows sürümleri, SignPath Foundation'ın açık kaynak projelere sunduğu ücretsiz programla imzalanmaya geçiyor (onaylandı, sürüm sertifikası hazırlanıyor):

Free code signing provided by [SignPath.io](https://about.signpath.io/), certificate by [SignPath Foundation](https://signpath.org/).

- **Kodu yazan ve inceleyen:** [Regncreative](https://github.com/Regncreative) (projenin sahibi)
- **Onaylayan:** [Regncreative](https://github.com/Regncreative)
- Yalnızca bu deponun GitHub Actions iş akışında derlenen sürümler imzalanır. Her imza isteği elle onaylanır.
- Microsoft Store sürümünü Microsoft imzalar.

**Gizlilik:** Bu program, onu kuran veya kullanan kişi özellikle istemedikçe başka ağ sistemlerine hiçbir bilgi aktarmaz. İsteğe bağlı Asistan yalnızca `localhost` üzerindeki bir yapay zekâyla konuşur. İsteğe bağlı güncelleme denetimi yalnızca siz istediğinizde GitHub'a bağlanır. Bkz. [gizlilik politikası](https://pulsediagnostics.regncreative.com/privacy) (İngilizce).

---

## Katkıda bulunma

Hata bildirimlerine ve değişiklik önerilerine açığız. Önce lütfen [AGENTS.md](AGENTS.md) ve [CONTRIBUTING.md](CONTRIBUTING.md) dosyalarını okuyun:

1. Değişiklikler yalnızca izlemeyle sınırlı kalsın: temizleyici, hızlandırıcı veya virüsten koruma özelliği yok.
2. Pull request açmadan önce `ctest` ve `flutter analyze` / `flutter test` çalıştırın.
3. Mimariyi değiştiren işler için `docs/architecture/decisions/` altında bir ADR gerekir.

## Teşekkürler

Bu kişiler sorun bildirerek veya kod göndererek Pulse'ı daha iyi yaptı. Teşekkür ederiz.

| | Ne yaptılar | Sürüm |
|---|---|---|
| <a href="https://github.com/FadeMind"><img src="https://github.com/FadeMind.png?size=80" width="40" height="40" alt=""><br>FadeMind</a> | Pulse kapanırken çöküyordu, gönderdikleri çökme dökümleri nedenini gösterdi ([#32](https://github.com/Regncreative/PulseDiagnostics/issues/32)). SMART ve sıcaklık bilgisi Sistem sağlığına hiç ulaşmıyordu ([#20](https://github.com/Regncreative/PulseDiagnostics/issues/20)). Toplam kapasite tek diski sayıyordu ([#29](https://github.com/Regncreative/PulseDiagnostics/issues/29)). Resizable BAR, destekleyen bir ekran kartında "Desteklenmiyor" görünüyordu ([#31](https://github.com/Regncreative/PulseDiagnostics/issues/31)). | 1.4.1 – 1.4.3 |
| <a href="https://github.com/clb92"><img src="https://github.com/clb92.png?size=80" width="40" height="40" alt=""><br>clb92</a> | Asistan, sunucusu çalıştığı hâlde LM Studio'yu bulamıyordu ([#21](https://github.com/Regncreative/PulseDiagnostics/issues/21)). | 1.4.1 |
| <a href="https://github.com/arut16"><img src="https://github.com/arut16.png?size=80" width="40" height="40" alt=""><br>arut16</a> | PulseService, Windows Server'da başlamıyordu ([#50](https://github.com/Regncreative/PulseDiagnostics/issues/50)). | 1.6.1 |
| <a href="https://github.com/calladion"><img src="https://github.com/calladion.png?size=80" width="40" height="40" alt=""><br>calladion</a> | Sistem sağlığı, iki ekran kartı olan bilgisayarlarda tümleşik olanı gösteriyordu ([#54](https://github.com/Regncreative/PulseDiagnostics/issues/54)). | 1.6.1 |
| <a href="https://github.com/Xlanders"><img src="https://github.com/Xlanders.png?size=80" width="40" height="40" alt=""><br>Xlanders</a> | *Olay günlüklerini yönet* özelliğini önerdi ve yazdı: daha fazla günlük izleme, sık kullanılanlar ve günlüğe göre süzme ([#61](https://github.com/Regncreative/PulseDiagnostics/issues/61), [#62](https://github.com/Regncreative/PulseDiagnostics/pull/62)). | 1.6.2 |
| <a href="https://github.com/johnlongmire"><img src="https://github.com/johnlongmire.png?size=80" width="40" height="40" alt=""><br>johnlongmire</a> | Başlat menüsünde Pulse Diagnostics iki kez görünüyordu ([#60](https://github.com/Regncreative/PulseDiagnostics/issues/60)). | 1.6.2 |

Bir hata mı buldunuz? [Bize bildirin](https://github.com/Regncreative/PulseDiagnostics/issues/new/choose).

## Lisans

[MIT](LICENSE) © [Regncreative](https://github.com/Regncreative)
