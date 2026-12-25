# Drive Up

<p align="center">
  <img src="https://developer.apple.com/design/human-interface-guidelines/images/intro/platforms/platform-macOS-intro_2x.png" width="80" alt="macOS Icon">
</p>

**macOS menü çubuğu dosya yöneticisi** — Dosyalarınızı sürükle-bırak ile hedef klasörlere taşıyın veya kopyalayın.

---

## ✨ Özellikler

- 📂 **Hedef Klasörler** — Sık kullandığınız klasörleri drop-zone olarak kaydedin
- 🖱️ **Sürükle-Bırak** — Dosyaları menü çubuğundan açılan popover'a bırakın
- 📋 **Kopyalama Modu** — `Option` tuşunu basılı tutarak bırakın → kopyalar
- 🔔 **Bildirimler** — İşlem sonuçları macOS bildirimi olarak gösterilir
- ↩️ **Geri Al** — Bildirim aksiyonlarından veya ayarlardan geri alın
- 🔄 **Otomatik Güncelleme** — GitHub Releases üzerinden güncelleme kontrolü
- 🚀 **Giriş Yaparken Aç** — Sistem başlangıcında otomatik çalıştırma

## 📦 Kurulum

### GitHub Release'ten (Önerilen)

1. [Releases](https://github.com/sezgintoptas/Drive-Up/releases/latest) sayfasından `DriveUp-Installer.pkg` dosyasını indirin
2. Pakete çift tıklayın; imzasız kişisel sürüm olduğu için macOS uyarı verirse **Sağ Tık → Aç** (veya **Sistem Ayarları → Gizlilik ve Güvenlik → Yine de Aç**) ile onaylayın
3. Kurulum sihirbazı `Drive Up.app` dosyasını otomatik olarak **Uygulamalar** klasörüne yükler (`DriveUp.app.zip` uygulama içi otomatik güncelleme için sürümle birlikte yayınlanmaya devam eder)

### Kaynak Koddan Derleme

```bash
git clone https://github.com/sezgintoptas/Drive-Up.git
cd Drive-Up
open "Drive Up.xcodeproj"
# Xcode'da ⌘R ile çalıştırın
```

## 🎯 Kullanım

1. Menü çubuğundaki ☁️ ikonuna **sol tıklayın** → Popover açılır
2. Dosyaları popover'daki hedef klasörlere **sürükleyip bırakın**
3. **Sağ tıklayın** → Ayarlar menüsü açılır
4. Ayarlar'dan hedef klasörlerinizi yönetin

### Kısayollar

| Eylem | Kısayol |
|-------|---------|
| Ayarlar | `Cmd + ,` |
| Çıkış | `Cmd + Q` |
| Kopyalama modu | `Option + sürükle-bırak` |

## 🛠️ Geliştirme

- **Platform:** macOS 14.0+
- **Dil:** Swift 5.9+
- **Framework:** SwiftUI + AppKit
- **CI/CD:** GitHub Actions

### Proje Yapısı

```
Drive Up/
├── DriveUpApp.swift             # App entry point
├── AppDelegate.swift            # Menu bar + popover + settings window
├── PopoverContentView.swift     # Drop zone grid + drag-drop işlemleri
├── FileTransferService.swift    # Ortak taşıma/kopyalama ve çakışma önleme servisi
├── SettingsView.swift           # Ayarlar kabuğu + Genel + Hakkında
├── FoldersSettingsView.swift    # Hedef klasör yönetimi ve detay paneli
├── ShortcutRecorderView.swift   # Güvenli kısayol kaydedici
├── PermissionsSettingsView.swift # Sistem izinleri ekranı
├── TransferHistoryView.swift    # Transfer geçmişi ekranı
├── DropZoneModel.swift          # DropZone modeli + DropZoneManager singleton
├── BookmarkHelper.swift         # Sandbox security-scoped bookmark
├── HotkeyManager.swift          # Global kısayol ve Finder entegrasyonu
├── ConflictChecker.swift        # Kısayol çakışma kontrolü
├── PermissionManager.swift      # İzin denetimi ve yönlendirme
├── NotificationManager.swift    # macOS bildirimleri + undo
├── TransferLogger.swift         # Thread-safe dosya transfer geçmişi
├── Updater.swift                # GitHub Releases otomatik güncelleme
├── Info.plist                   # App yapılandırması
└── Drive Up.entitlements        # Sandbox izinleri
```

## 📄 Lisans

MIT License — detaylar için [LICENSE](LICENSE) dosyasına bakın.
