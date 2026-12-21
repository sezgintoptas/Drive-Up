# Drive Up — Yapılacaklar & Notlar

> Son güncelleme: 23 Mart 2026

---

## 🧹 Temizlik (Tamamlandı)

- [x] `TransferLogger 2.swift` silindi (duplicate dosya)
- [x] `TransferLogger 2.swift` referansı `project.pbxproj`'dan kaldırıldı, orijinal `TransferLogger.swift` eklendi

---

## ✅ Tamamlanan İyileştirmeler

### Ayarlar Ekranı Yeniden Tasarımı (23 Mart 2026)
- **Dosyalar:** `SettingsView.swift`, `AppDelegate.swift`
- **Yapılan:** macOS System Settings tarzında `NavigationSplitView` sidebar + detail panel yapısına geçildi
- **Kategoriler:**
  - 🔧 **Genel** — Giriş yaparken aç toggle
  - 📁 **Hedef Klasörler** — Klasör yönetimi (ekleme/silme/sıralama/geri alma) + detay düzenleme paneli
  - 🔒 **İzinler** — Tüm izinlerin anlık durumu + düzeltme butonları
  - 🕐 **Transfer Geçmişi** — Son transferlerin listesi + temizle
  - ℹ️ **Hakkında** — Uygulama versiyonu + güncelleme kontrolü
- **Not:** Gelecek özellikler yeni kategori/satır olarak kolayca eklenebilir

### İzin Yönetimi (23 Mart 2026)
- **Dosyalar:** `PermissionManager.swift` (yeni), `SettingsView.swift`, `AppDelegate.swift`
- **Yapılan:**
  - Ayarlar → İzinler sekmesi eklendi: Erişilebilirlik, Bildirimler, Otomasyon (Finder)
  - Her izin satırında yeşil ✓ veya kırmızı ✗ durum göstergesi
  - Eksik izinlere tıklayınca ilgili macOS Sistem Ayarları sayfası açılır
  - Açılışta tüm izinler kontrol edilir; eksik varsa uyarı dialogu gösterilir
  - "Yenile" butonu ile anlık durum kontrolü

---

## 🐛 Bilinen Sorunlar / Düzeltmeler

> Şu an bilinen aktif sorun yok. ✅

### ~~1. Sessiz Hata Bildirimleri~~ ✅ (Çözüldü — 23 Mart 2026)
- **Dosya:** `NotificationManager.swift` → `undoTransfer()`
- **Sorun:** Geri alma işlemi başarısız olduğunda sadece `print()` yapılıyordu.
- **Çözüm:** `sendUndoResultNotification()` yardımcı fonksiyonu eklendi. Hem başarılı hem başarısız geri alma durumlarında macOS bildirimi gönderiliyor. Başarısız durumlarda `defaultCritical` sesi kullanılıyor.

---

### Zone'lara Klavye Kısayolu Atama ⭐ (23 Mart 2026)
- **Dosyalar:** `HotkeyManager.swift` (yeni), `AppDelegate.swift`, `SettingsView.swift`, `DropZoneModel.swift`, `Drive Up.entitlements`
- **Yapılan:**
  - Global kısayollar: ⌃⌥1–⌃⌥9 ile Finder'da seçili dosyaları ilgili zone'a taşıma (⌘ ekleyerek kopyalama)
  - AppleScript ile Finder'dan seçili dosya yollarını alma
  - Transfer sonrası `activateFileViewerSelecting` ile dosyayı Finder'da seçili gösterme
  - `NSEvent.addGlobalMonitorForEvents` + `addLocalMonitorForEvents` ile uygulama dışı/içi çalışma
  - `AXIsProcessTrustedWithOptions` ile otomatik Erişilebilirlik izni isteme
  - Zone detay düzenleme paneli: isim değiştirme, klasör değiştirme, Finder'da açma
  - Ayarlar → Hedef Klasörler'de her zone yanında ⌃⌥ kısayol badge'i
- **Gereksinimler:** Sistem Ayarları → Gizlilik → Erişilebilirlik + Otomasyon → Finder erişim izni

---

## ✨ Planlanan Özellikler

> Şu an planlanan aktif özellik yok.

---

## 📝 Açıklamalar / Notlar

### TransferLogger Hakkında
- Uygulama her dosya transferini `UserDefaults`'a kaydediyor (maks. 100 kayıt).
- Transfer geçmişi artık Ayarlar → Transfer Geçmişi sekmesinde görüntülenebilir ve temizlenebilir.

### Updater Modülü Hakkında
- Otomatik güncelleme özelliği şu an aktif. Sadece tek kullanıcı olduğundan kaldırılabilir.
- **Karar:** `Updater.swift` kaldırılsın mı? `AppDelegate` ve `SettingsView`'dan bağımlılıklar da temizlenmeli.

### UserDefaults ile Veri Saklama
- Drop zone'lar (hedef klasörler) `UserDefaults`'ta JSON olarak tutuluyor — bu mantıklı ve yeterli.
- Transfer geçmişi de `UserDefaults`'ta tutuluyor.

---

## 🔮 Uzun Vadeli Fikirler (Belirsiz)

- Kural tabanlı yönlendirme: "`.pdf` → Belgeler klasörü" gibi otomatik kurallar
- Zone'lara özel ikon / renk etiketi
- Global bir "son zone'a gönder" kısayolu