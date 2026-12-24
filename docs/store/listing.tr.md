# Microsoft Store listing in Turkish

The Turkish text of the [Store page](https://apps.microsoft.com/detail/9PNDTLNTJ82T), to paste into Partner Center (*Store listings > Manage languages > Turkish*). It says the same as the English one in [listing.md](listing.md), which is written first and also says from which release on the text applies.

**Before the submission**

1. The app has to be in Turkish in that release, so that the page does not promise more than it does ([ADR-017](../architecture/decisions/ADR-017-language-support.md)).
2. Partner Center wants the pictures for each language separately. [listing.md](listing.md) says how to render them; the Turkish ones are in the folder `tr`.
3. *What's new in this version* is translated from `docs/releases/v<version>.md` in plain words. It has room for 1500 characters.

## Short description

> Windows'un gerçekte ne yaptığını ve bir sorun çıktığında neler olduğunu görün. Pulse yalnızca izler ve her şey bilgisayarınızda kalır.

## Description

```text
Pulse Diagnostics, Windows'un ne yaptığını okuyabileceğiniz bir dille gösterir. Bir uygulama çöktüğünde veya bilgisayar yavaşladığında, Windows'un ne bildirdiğini ve o anda bilgisayarı hangi uygulamaların kullandığını görürsünüz.

• Zaman çizelgesi: sade bir dille Windows olayları, yanında bilgisayarın ne yaptığını gösteren bir grafik
• Sistem sağlığı: işlemci, bellek, disk, ağ ve ekran kartı ile onları en çok kullanan uygulamalar
• Geçmiş: son yedi gün, her gün için bir satır
• Çökmeler: hangi uygulama çöktü, neden, ne sıklıkta ve ne yapabilirsiniz
• Envanter: bu bilgisayarın donanımı, sürücüleri, hizmetleri ve uygulamaları
• Raporlar: kişisel bilgiler gizlenmiş olarak PDF, web sayfası, CSV veya JSON
• Asistan (isteğe bağlı): Ollama veya LM Studio ile bu bilgisayarda çalışan bir yapay zekâya sorun

YALNIZCA İZLER
Pulse Windows'ta hiçbir şeyi değiştirmez, program kapatmaz ve temizlik yapmaz.

PULSE BİLGİSAYARINIZDA NEYİ SAKLAR
Pulse, bir sorun çıktığında neler olduğunu gösterebilmek için bilgisayarın ne kadar meşgul olduğunu ve onu en çok hangi uygulamaların kullandığını dakikada bir kaydeder. Bunu penceresi kapalıyken de yapar. Son 7 günü bu bilgisayarda saklar ve hiçbir yere göndermez. Pencere başlıkları, dosyalar, web siteleri ve yazdıklarınız asla kaydedilmez. Bilgisayarın diğer kullanıcıları uygulamalarınızın adlarını görmez. Geçmişi Ayarlar'da, Gizlilik ve geçmiş bölümünde kapatabilir ve silebilirsiniz. Pulse'ı kaldırmadan önce lütfen oradan silin: Store onu silmez.

HESAP YOK, BULUT YOK, İZLEME YOK
Pulse ücretsiz ve açık kaynaklıdır.
```

## Product features

One line each in Partner Center:

- Sade bir dille Windows olayları
- Bir sorun çıktığında bilgisayarın ne yaptığı
- Yalnızca bilgisayarınızda saklanan yedi günlük geçmiş
- Bir bakışta işlemci, bellek, disk, ağ ve ekran kartı
- Nedenleri ve yapabileceklerinizle birlikte çökmeler
- Donanım, sürücüler, hizmetler ve uygulamalar tek yerde
- PDF, web sayfası, CSV veya JSON olarak raporlar
- İsterseniz kendi bilgisayarınızdaki bir yapay zekâyla çalışır
