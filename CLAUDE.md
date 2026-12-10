# CLAUDE.md — Diksiyon Koçu (devir notu)

Claude mimar, Gemini (Antigravity) işçi. Kullanıcıyla Türkçe konuş; Gemini'ye giden her şey İngilizce.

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
1 iskelet → 2 Firebase/giriş → 3 içerik ve Dersler sekmesi → 4 kayıt/oynatma/TTS → 5 AI değerlendirme + geri bildirim ekranı → 6 seviye testi + onboarding → 7 kişisel plan + Bugün sekmesi → 8 İlerleme sekmesi → 9 Stüdyo (teleprompter + haber metni üretici) → 10 İfade Düzeltici → 11 Firestore kuralları + App Check + günlük AI limiti

## Son işlemler
- 2026-12-10: Depo kuruldu; ARCHITECTURE, AGENTS, GEMINI, gorev iş akışı, müfredat (11 modül, 19 ders, 36 alıştırma) ve 4 istem dosyası eklendi. 11 görev issue olarak açıldı (#1–#11, etiket gemini-task).

- 2026-12-11: #1 iskelet PR #12 incelendi, birleştirildi. Not: yeni Flutter şablonu `material_ui` paketini kullanıyor (flutter/material.dart yerine).
- 2026-12-11: #2 PR #13 birleştirildi. google-services.json'da oauth_client boştu (Google girişi açılmadan üretilmiş) → düzeltme görevi #14 açıldı.
- 2026-12-11: PR #15 (google-services.json OAuth istemcileri) ve PR #16 (#3 Dersler sekmesi) birleştirildi. #14'te adım 5–7 kaldı (başlangıçta kullanıcı belgesi, authorizationForScopes kaldırma).
- 2026-12-11: PR #17 (#14 kalanlar) birleştirildi, #14 kapandı. Google girişi gerçek cihazda henüz denenmedi.
- 2026-12-11: PR #18 (#4 kayıt/oynatma/TTS + pratik ekranı) birleştirildi. compileSdk=37 (permission_handler gereği).
- 2026-12-11: PR #19 (#5 Gemini değerlendirme + geri bildirim ekranı) birleştirildi. Model: gemini-3.8-flash (Firebase AI Logic, faturasız; doğrulandı).

## Bekleyen işler
- Sıradaki: #6. Kullanıcı telefonda Google girişi + mikrofon kaydını denemeli (henüz cihaz testi yok).
- firestore.rules canlıya alınmadan önce kullanıcıya sorulacak.
