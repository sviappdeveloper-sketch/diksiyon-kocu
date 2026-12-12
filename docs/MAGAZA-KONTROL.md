# Mağaza kontrol listesi (App Store + Google Play)

Kodda kapatılanlar (PR: giriş, seviye testi, hesaplar):

| Kural | Ne yapıldı |
|---|---|
| App Store 4.8 Sign in with Apple | Google girişi olan iOS sürümünde "Apple ile giriş yap" var; `Runner.entitlements` eklendi |
| App Store 5.1.1(v) / Play hesap silme | Profil → Hesabı sil: yeniden kimlik doğrulama, Firestore'daki tüm veriler, cihazdaki kayıtlar ve hesap silinir; Apple jetonu iptal edilir |
| App Store 5.1.1 zorunsuz kayıt | "Gezinmek istiyorum" ile üye olmadan program turu |
| App Store 5.1.2(i) yapay zekâya veri | Onboarding'de Gemini'ye ses gönderimi için açık onay kutusu (`aiConsentAt`) |
| Gizlilik politikası uygulama içinde | Ana menü, e-posta formu ve profilde Gizlilik Politikası / Kullanım Koşulları |
| iOS mikrofon izni | `NSMicrophoneUsageDescription` (Türkçe) |
| iOS gizlilik manifesti | `ios/Runner/PrivacyInfo.xcprivacy` (UserDefaults CA92.1, dosya zamanı C617.1, toplanan veriler) |
| İhracat uyumu | `ITSAppUsesNonExemptEncryption = false` |
| Android release internet | `INTERNET` izni ana manifestte (yalnızca debug'da vardı) |
| Çıkış | Profil ve onboarding ekranında |

Senin yapman gerekenler:

1. ✅ (2026-12-12) Firebase: E-posta/Şifre, Google ve Apple sağlayıcıları açık.
2. ✅ (2026-12-12) Firebase iOS uygulaması `com.sviapp.diksiyonKocu` eklendi; `firebase_options.dart` iOS ayarı, `GIDClientID` ve Google URL şeması Info.plist'te.
3. ✅ (2026-12-12) Apple Developer: App ID `com.sviapp.diksiyonKocu` + Sign in with Apple. iOS derlemesi Mac/Xcode'da Team GS55JS3WKJ ile imzalanır.
4. `lib/features/legal/legal_texts.dart` ve `docs/*.md` içindeki `İLETİŞİM_E-POSTASI` yerine destek e-postanı yaz.
5. Gizlilik politikası ve hesap silme sayfalarını herkese açık bir adreste yayınla (ör. bu deponun GitHub Pages'i: `docs/gizlilik.md`, `docs/hesap-silme.md`); adresleri App Store Connect ve Play Console'a gir.
6. Play Console → Veri güvenliği: ad, e-posta, kullanıcı kimliği, ses kaydı (işleme için Google'a gönderiliyor), uygulama etkinliği; hesap silme URL'si.
7. App Store Connect → App Privacy: aynı veri türleri, izleme yok.
8. App Review notları: inceleme için bir demo e-posta hesabı ver.
9. Seviye testinin 3 dinleme kaydı: `assets/audio/seviye/OKU-BENI.txt`.
