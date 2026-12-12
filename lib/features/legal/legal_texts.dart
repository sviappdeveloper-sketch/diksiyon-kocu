/// Texts shown in the app and published on the web (docs/gizlilik.md,
/// docs/kosullar.md, docs/hesap-silme.md). Keep them in sync.
abstract final class LegalTexts {
  /// TODO(store): replace with the support address shown in the stores.
  static const String contactEmail = 'İLETİŞİM_E-POSTASI';

  static const String updated = '12 Aralık 2026';

  static const String privacyTitle = 'Gizlilik Politikası';

  static const String privacy =
      '''
Son güncelleme: $updated

Diksiyon Koçu ("uygulama") Svi App Developer tarafından geliştirilir. Bu metin hangi verileri neden işlediğimizi ve haklarını açıklar (6698 sayılı KVKK ve GDPR).

1. Topladığımız veriler
• Hesap bilgileri: adın, e-posta adresin, profil fotoğrafın (Google veya Apple ile girişte bu sağlayıcıdan; e-posta ile üyelikte senin girdiğin) ve kullanıcı kimliğin.
• Eğitim verileri: seviye testi cevapların, alıştırma puanların, yazıya dökülmüş kısa özetler, diksiyon raporların, ders programın, günlük çalışma süren ve serin.
• Ses kayıtları: alıştırmalarda yaptığın kayıtlar cihazında saklanır. Değerlendirme için ilgili kayıt, yapay zekâ hizmeti sağlayıcımız Google'a (Firebase AI Logic / Gemini) şifreli bağlantıyla gönderilir ve yalnızca o değerlendirme için kullanılır; kayıtları kendi sunucularımızda saklamayız.
• Teknik veriler: uygulamanın güvenliği için Firebase App Check ve hata ayıklama kayıtları.

2. Verileri neden kullanıyoruz
Hesabını oluşturmak, seviyeni ölçmek, sesini değerlendirmek, sana özel program hazırlamak ve ilerlemeni cihazlar arasında saklamak için. Reklam göstermeyiz, verilerini satmayız ve izleme (tracking) yapmayız.

3. Kimlerle paylaşıyoruz
Yalnızca hizmeti çalıştıran altyapı sağlayıcımız Google (Firebase Authentication, Cloud Firestore, Firebase AI Logic) ile. Apple ile girişte Apple yalnızca kimlik doğrulama için kullanılır.

4. Saklama süresi
Verilerin hesabın açık olduğu sürece saklanır. Hesabını sildiğinde buluttaki tüm eğitim verilerin ve hesabın kalıcı olarak silinir; cihazdaki kayıtlar da temizlenir.

5. Hakların
Verilerine erişme, düzeltme, silme ve işlemeye itiraz etme hakkın vardır. Hesabını uygulamada Profil → Hesabı sil adımıyla istediğin an silebilirsin. Diğer talepler için: $contactEmail

6. Çocuklar
Uygulama 13 yaşından küçük çocuklara yönelik değildir.

7. Değişiklikler
Bu politika değişirse uygulamada ve web sayfamızda duyururuz.''';

  static const String termsTitle = 'Kullanım Koşulları';

  static const String terms =
      '''
Son güncelleme: $updated

1. Diksiyon Koçu bir eğitim uygulamasıdır; yapay zekâ geri bildirimleri yol göstericidir, profesyonel konuşma terapisi veya tıbbi tavsiye yerine geçmez.
2. Hesabını yalnızca kendin kullanırsın; giriş bilgilerini korumak senin sorumluluğundadır.
3. Uygulamayı yasalara aykırı, başkalarını rahatsız eden ya da hizmeti bozan şekilde kullanamazsın. Yapay zekâ özelliklerinde günlük kullanım sınırı uygulanabilir.
4. Ders içerikleri, metinler ve tasarımlar Svi App Developer'a aittir; izinsiz çoğaltılamaz.
5. Hesabını istediğin an Profil → Hesabı sil ile kapatabilirsin.
6. Koşullar güncellenebilir; önemli değişiklikleri uygulamada duyururuz.
7. Apple cihazlarda Apple'ın standart son kullanıcı lisans sözleşmesi (EULA) de geçerlidir.

İletişim: $contactEmail''';
}
