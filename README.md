# MARC Denetim — v0.1 yerel pilot

## Başlangıç
`index.html` tek başına çalışacak şekilde hazırlanmıştır. Tarayıcı dosya erişimini kısıtlarsa klasörde `python -m http.server 8000` çalıştırın ve http://localhost:8000 adresini açın. Örnek kayıt oluşturup Uzman 1 ve Uzman 2 ile farklı incelemeler yapabilir, Baş denetçi seçerek karşılaştırma ve nihai onay ekranını deneyebilirsiniz. Tüm alanları değerlendirmeden gönderim yapılamaz. Veriler IndexedDB'de tutulur; silinmeye karşı düzenli JSON yedeği alın.

**Bu bir yerel pilot, üretim uygulaması değildir.** Kimlik doğrulama, gerçek çok kullanıcılı eşitleme, bulut depolama, görev atama, rol tabanlı sunucu denetimi, tam RDA/MARC kural motoru, sürüm karşılaştırması ve geliştirme talebi takip arayüzü henüz uygulanmadı. Uzman değiştirici simülasyon içindir. Gerçek kurum verisi kullanmayın.

## Uygulanan işlevler
- Manuel tek kayıt içe aktarma: MRK/TXT, MARCXML, yaygın MARC JSON yapısı, UTF-8 ISO 2709 (MARC-8 yok).
- Kaynak görselleri, model/prompt/uygulama sürümü, notlar; tarayıcıda görsel büyütme/döndürme.
- Her alan örneği ayrı kimlikle tutulur; tekrarlanan alanlar, gösterge, alt alan ve sabit alan değerleri düzenlenebilir. Eksik alan önerilebilir. Bileşen işaretleme ve gerekçe alanı vardır; her bileşen için ayrı karar satırı henüz yok.
- Bağımsız uzman taslakları; gönderilen incelemeler uygulama arayüzünde kilitlenir; uzlaştırma ve onay. Nihai kayıtta uzman önerisini seçme veya orijinali koruma.
- MRK ve MARCXML çıktısı; onaylı JSONL, hata CSV, tam JSON yedek.
- Sınırlı otomatik kontroller (LDR/008 uzunluğu, ISBN, 245/264 göstergeleri, bazı tekrarlar); bu tam doğrulama değildir.
- Seçili MARC alanlarında Türkçe açıklamalar; diğer alanlar için Library of Congress rehberi. RDA kuralları lisans ve kurumsal politika çerçevesinde eklenmelidir.

## GitHub / Vercel / Supabase
1. Yeni **özel** GitHub deposu oluşturun (öneri: `marc-denetim-paneli`); kaynakları yükleyin. Mevcut projeler değiştirilmemiştir.
2. Vercel'de depoyu içe aktarın, framework `Other` olarak ayarlayın ve statik `index.html` pilotunu yayınlayın. Bu yayın çok kullanıcılı üretim servisi değildir.
3. Ayrı Supabase projesi oluşturun. `supabase-schema.sql` başlangıç şemasıdır, çalıştırılmadı ve RLS testleri henüz yapılmadı. Üretim öncesi yetki ve veri bütünlüğü testleri gereklidir. Mevcut projelere kurmayın. Veritabanı, Auth ve özel Storage bağlantıları sonraki geliştirme aşamasıdır. Service role/secret anahtarını istemciye koymayın.
4. Gerçek uygulama için Auth, üyelik ve kayıt ataması, sunucu tarafı inceleme/doğrulama/onay, özel kaynak depolama, denetim günlükleri ve veri yaşam döngüsü uygulanmalıdır. Güvenli aktarım ve izinler doğrulanmadan gerçek kitap görselleri yüklenmemelidir.

## Test durumu
`node test_core.cjs`: çekirdek MRK roundtrip, MARC JSON, XML çıktı, ISBN, UTF-8 ISO 2709 ve orijinal kaydın korunması testleri geçti. Tarayıcı uçtan uca testi ortamın URL engellemesi nedeniyle çalıştırılamadı. `test_pilot.py` örnek otomasyon senaryosudur; normal test ortamında URL erişimine izin verilmesi gerekir. Test senaryosu için yerel HTTP URL'si veya izinli test alan adı kullanın. MARCXML içe alma tarayıcı DOMParser kullanır; bu test çalıştırılmadı. Gerçek kataloglama çıktıları henüz temin edilmedi.

## Kaynaklar
- MARC 21 bibliyografik veri formatı: https://www.loc.gov/marc/bibliographic/
- Supabase RLS: https://supabase.com/docs/guides/database/postgres/row-level-security
- Supabase Storage: https://supabase.com/docs/guides/storage/security/access-control

## v0.2 – Bulut pilotu (10.12.2026)
- Yerel prototip: https://marc-denetim-paneli.vercel.app/
- Bulut pilotu: https://marc-denetim-paneli.vercel.app/cloud
- Supabase projesinde şema ve özel marc-source bucket kuruldu. Sekiz uygulama tablosunda RLS etkin.
- Bulut ekranı e-posta/şifre ile Supabase Auth kullanır; hesaplar yönetici tarafından oluşturulmalıdır. Kullanıcı oluşturmak otomatik olarak erişim vermez. Yönetici SQL Editor üzerinden ilgili auth.users UUID değerini marc_members tablosuna eklemelidir. Roller: admin, uploader, expert, adjudicator, developer.
- Başlangıç: Authentication > Users > Add user ile test yöneticisi ve en az iki ayrı uzman hesabı oluşturun. SQL Editor'da her kullanıcıya marc_members üyeliği atayın; uzman ataması bulut ekranında uzman UUID ile yapılır.
- Bulut pilotunda kayıt ve kaynak yükleme, bağımsız inceleme, taslak kaydetme, gönderim sonrası kilitleme ve gönderilen incelemeleri JSON olarak dışa aktarma kodu vardır. Nihai Gold onayı henüz devre dışıdır. Tam RDA motoru ve çok hesaplı gerçek tarayıcı testi tamamlanmadı; gerçek kurum verisi kullanmayın.
- Yayımlanabilir Supabase anahtarı kullanılır; service_role anahtarı istemciye veya repoya koyulmaz. Bu repo şu an public olduğundan yalnızca kaynak kodu barındırmalıdır.
