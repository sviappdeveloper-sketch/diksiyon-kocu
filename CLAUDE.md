# CLAUDE.md — Diksiyon Koçu (devir notu)

2026-12-11'den itibaren kodu Claude kendisi yazıyor (kullanıcı: "Antigravity'yi boşver, sen hallet"). Akış: claude/<konu> dalı → PR → Check iş akışı (analyze/test/build sonucunu PR yorumuna yazar) → squash merge → test-N APK'yı indirip kullanıcıya gönder. Kullanıcıyla Türkçe konuş.

## Uygulama
- Ad: Diksiyon Koçu — paket `com.sviapp.diksiyonkocu`
- Flutter + Riverpod + go_router, Firebase (Auth Google, Firestore, App Check, AI Logic / Gemini Developer API)
- Firebase projesi: `diksiyon-kocu` (proje no 130992761200, Gemini CLI ile oluşturdu; başka uygulamanın projesi kullanılmaz)
- Mimari: docs/ARCHITECTURE.md — içerik: assets/content/curriculum.json — istemler: assets/prompts/

## Kararlar
- 2026-12-10: Kullanıcı Play Store uygulaması istedi (web değil), Gemini ile değerlendirme, Google girişi + bulut.
- Ses kayıtları buluta yüklenmez, cihazda kalır.
- Ders içeriği ve istemleri mimar yazar; Gemini sadece yükler.

## Görev sırası (issue)
Güncel sıra (2026-12-11 cihaz testinden sonra): #21 mikrofon+Firestore kuralları → #22 marka/logo/giriş → #23 Diksiyon Analizi (3 metin) + rapor + Bugün ana menü → #7 rapordan ders programı → #9 Stüdyo → #8 İlerleme → #10 İfade Düzeltici → #11 App Check + kural doğrulama.
Eski plan: 1 iskelet → 2 Firebase/giriş → 3 içerik ve Dersler sekmesi → 4 kayıt/oynatma/TTS → 5 AI değerlendirme + geri bildirim ekranı → 6 seviye testi + onboarding → 7 kişisel plan + Bugün sekmesi → 8 İlerleme sekmesi → 9 Stüdyo (teleprompter + haber metni üretici) → 10 İfade Düzeltici → 11 Firestore kuralları + App Check + günlük AI limiti

## Son işlemler
- 2026-12-10: Depo kuruldu; ARCHITECTURE, AGENTS, GEMINI, gorev iş akışı, müfredat (11 modül, 19 ders, 36 alıştırma) ve 4 istem dosyası eklendi. 11 görev issue olarak açıldı (#1–#11, etiket gemini-task).

- 2026-12-11: #1 iskelet PR #12 incelendi, birleştirildi. Not: yeni Flutter şablonu `material_ui` paketini kullanıyor (flutter/material.dart yerine).
- 2026-12-11: #2 PR #13 birleştirildi. google-services.json'da oauth_client boştu (Google girişi açılmadan üretilmiş) → düzeltme görevi #14 açıldı.
- 2026-12-11: PR #15 (google-services.json OAuth istemcileri) ve PR #16 (#3 Dersler sekmesi) birleştirildi. #14'te adım 5–7 kaldı (başlangıçta kullanıcı belgesi, authorizationForScopes kaldırma).
- 2026-12-11: PR #17 (#14 kalanlar) birleştirildi, #14 kapandı. Google girişi gerçek cihazda henüz denenmedi.
- 2026-12-11: PR #18 (#4 kayıt/oynatma/TTS + pratik ekranı) birleştirildi. compileSdk=37 (permission_handler gereği).
- 2026-12-11: PR #19 (#5 Gemini değerlendirme + geri bildirim ekranı) birleştirildi. Model: gemini-3.8-flash (Firebase AI Logic, faturasız; doğrulandı).
- 2026-12-11: Kullanıcının isteğiyle CI eklendi: main'e her push'ta `.github/workflows/test-apk.yml` debug APK derleyip `test-N` ön sürümü olarak yayınlar. Ortak test anahtarı `android/app/test-debug.keystore` (SHA-1 A0:28:E2:BE:…:CB:5A) depoda; Firebase'e kaydı #6'ya adım 0 olarak eklendi. Test-1 APK kullanıcıya gönderildi. APK indirme: releases/assets REST API (gh release download GraphQL'e takılıyor).
- 2026-12-11: PR #20 (#6 onboarding + seviye testi + LevelCalculator; test anahtarı SHA'ları Firebase'e kaydedildi) birleştirildi. test-2 APK kullanıcıya gönderildi.
- 2026-12-11: İlk cihaz testi (test-2): mikrofon çalışmadı (autoDispose provider sadece read ediliyor), Firestore production modunda kuralsız → onboarding görünmedi. Kullanıcı: uygulama kof; logo/giriş ekranı, ana menü, 3 metinle seviye analizi + kusur raporu + rapora göre ders programı istedi. Logo (assets/brand), 3 metinli placementTest, diagnosis.md, yeni plan.md, ARCHITECTURE 5b–5d eklendi; #21–#23 açıldı, #7 yeniden yazıldı.
- 2026-12-11: PR #24 (#21 mikrofon: autoDispose servisler singleton yapıldı; firestore.rules eklendi) ve PR #26 birleştirildi: logo/ikon/splash/giriş ekranı, cihaz TTS'i kaldırıldı → Gemini TTS (gemini-3.8-flash-tts, Kadın=Kore, Erkek=Charon, cihazda önbellek), 3 metinli Diksiyon Analizi + AI kusur raporu (diagnosis.md), Bugün ana menü, rapordan 4 haftalık AI ders programı (plans/current, done.<tarih> işaretleri), Stüdyo (AI haber metni + akan teleprompter). test-5 gönderildi.
- 2026-12-11: test-5 cihazda: kayıt çalışıyor, kota kontrolü geçiyor (kurallar yayında) ama 3 analizde de FirebaseAIException. PR #27: debug'da teknik ayrıntı + model yedekleri (3.8→3.6→2.5 flash). test-6 gönderildi; kullanıcının hata ayrıntısını iletmesi bekleniyor.
- 2026-12-12: claude/ifade-duzeltici: hafta detayı sayfası kaydırılabilir yapıldı (küçük ekranda 37 px taşma), #10 İfade Düzeltici (/ifade; yazılı+sesli, diff, spiker hali + TTS + Şimdi sen oku, cihazda son 20 geçmiş). Kullanıcı Antigravity işçisinin kullanılabileceğini söyledi.

- 2026-12-12: Açılış (SVI App efektli splash), Ana menü (Gezinmek istiyorum turu, Apple [yalnız iOS]/Google/e-posta üyelik), Seviye Belirleme (10 soru + 3 tek seferlik dinleme; skor sesli analizle %25 harmanlanır, tüm metinler atlanırsa tek başına belirler), hesabı sil, gizlilik/koşullar, AI onayı, mağaza düzeltmeleri. Mağaza yapılacakları: docs/MAGAZA-KONTROL.md. Dinleme kayıtları gelene kadar Gemini TTS okur.
- 2026-12-13: Profil artık tam sayfa (/profil): son analiz kartı program başlayınca Bugün'den profile taşınır; koç sesi, günlük hedef, bildirim ayarları, hesap. Süreli alıştırmalarda ileri+geri sayaç birlikte (dokunulan büyür, tercih cihazda), bitince "Sonraki alıştırma"/"Dersi tamamla" (users.completedLessons). Ders sayfasında "Dersi tamamla". İlerleme sekmesi (seri, ortalama, 7 gün, puan grafiği, beceriler, zorlanılan kelimeler). Motivasyon bildirimleri: flutter_local_notifications, yerel, isteğe bağlı (izin yalnız "Aç"a basınca), günde 1–3, 14 gün ileri planlanır ve her açılışta yenilenir, kesin alarm izni yok. iOS'ta ön planda gösterim için AppDelegate'e UNUserNotificationCenter delegesi henüz eklenmedi.

- 2026-12-13: Kota tasarrufu (claude/project-thread-jqlnju): Diksiyon Analizi 3 kayıt + rapor tek AI çağrısı (placement_analysis.md; önce 4 çağrı); kayıtlar cihazda ölçülür (lib/core/audio/speech_metrics.dart: süre, durak, hız; baş/son sessizlik kırpılır, uzun duraklar 1,2 sn'ye kısalır; sessiz kayıt AI'ya gitmez). Gemini TTS ücretsiz katmanı PROJE başına günde 10 istek (tüm kullanıcılar) → sabit metinlerin sesi tool/generate_speech.py ile assets/audio/tts/'e gömülür; uygulama önce paketi dener.
- 2026-12-13: Taşma düzeltmeleri: İlerleme özet kartları sabit childAspectRatio yerine içeriğe göre yükseklik (IntrinsicHeight satırlar), Son 7 gün grafiği yazı boyutuyla büyüyen yükseklik + esnek çubuklar; Bugün hızlı erişim kartları aynı yapıya geçti; ikon+metin satırlarında metin Flexible; sayaç düğmeleri Wrap. test/progress_layout_test.dart (320–412 px, 1x–2x yazı). Tüm ekran taraması: `SWEEP_SCALE=1.3 SWEEP_WIDTH=360 SWEEP_TALL=5 flutter test` ve çıktıda "overflowed by" ara (test/flutter_test_config.dart). Yeni ekranlarda sabit yükseklik/en-boy oranına metin koyma.
- 2026-12-15: Kullanıcı ses değerlendirmesinin AI'sız, kendi mekanizmamızla yapılmasını istedi (seçim: önce cihazda anında puan, sonra çevrimdışı kelime kontrolü). lib/core/audio/local_scorer.dart: hız, durak, tonlama (perde sapması, yarım ton), netlik (ses gücü, cümle sonu düşüşü), akıcılık telefonda ~0,1 sn'de; telaffuz/vurgu `unmeasured` (gösterilmez, kaydedilmez). Alıştırma ve Diksiyon Analizi artık AI çağırmaz; geri bildirimde isteğe bağlı "Koçtan telaffuz ve vurgu yorumu al" (AI). Eşikler Gemini TTS spiker kayıtlarıyla ayarlandı.

## Bekleyen işler
- Sıradaki: #11 App Check. Kamera önizlemesi Stüdyo'da henüz yok.
