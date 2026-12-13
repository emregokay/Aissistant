# Planlayıcı: uygulama özeti (sayfa planlaması için)

Son güncelleme: 2026-12-13. Kaynaklar: Google Sheets planlayıcı (`docs/reference/Haftalik_Planlayici.xlsx`), API sözleşmesi (`ai-context/contracts.md`) ve şu anki kod.

---

## 1. Ne bu uygulama, kimin için?

Tek kişilik, kişisel bir **haftalık hayat planlayıcısı**. Kullanıcının hayatında dört alan var:

- **İş:** Kendi şirketi ve ortaklarıyla yürüttüğü projeler.
- **Ders:** Bitirmesi gereken tek bir üniversite dersi. Devam zorunluluğu yok, kendi kendine çalışıyor. Sınav ve ödev tarihlerini, notları ve konu planını takip ediyor.
- **Spor:** Haftada 3 gün, günler her hafta değişebiliyor. A/B/C full-body programı uyguluyor; hareket, set, tekrar ve kilo takibi yapıyor, ilerlemeyi görmek istiyor.
- **Beslenme ve vücut:** Öğünler, protein ve kalori, kilo, bel ölçüsü.

Bunlara ek olarak **notlar** var: toplantılar, ders notları, fikirler.

İlk hali, birlikte hazırladığımız bir Google Sheets dosyasıydı. Uygulama bu dosyanın mobil karşılığı. Hedef kullanımı kolay ama eksiksiz olması, "hayatımı kolaylaştırsın".

---

## 2. Orijinal Google Sheets planlayıcı (uygulamanın referansı)

| Sekme | Ne yapar | Ne sıklıkla |
|---|---|---|
| **Panel** | Sabah bakılan özet: bu haftaki spor günü sayısı, açık / geciken / bu hafta teslim / bu hafta biten görevler, sıradaki ders tarihi, ders ortalaması, bugünkü protein ve kalori, son kilo (başlangıca göre fark). Yanında proje tablosu: proje, durum, açık görev, ilerleme, sonraki adım. | Her gün |
| **Hafta** | Haftanın planı. Pazartesi başlangıçlı 7 gün. Üstte haftanın odağı ve her gün için 3 öncelik. Altta 07:00'den itibaren 1 saatlik zaman çizelgesi; her günün iki sütunu var: **Plan** ve **Yapılan**. Altında uyku, su, enerji ve ruh hali satırları ve otomatik "Spor" satırı (o gün kayıt varsa ✅, planlandıysa 📅). En altta haftanın değerlendirmesi ve proje başına saat tablosu. | Her gün |
| **Görevler** | Tek liste: görev, alan, proje, öncelik, son tarih, durum, kalan gün (otomatik), bitirme tarihi, not. Geciken görevler kırmızı. | Her gün |
| **Projeler** | Şirket projeleri: açıklama, kimlerle, durum, başlangıç ve hedef tarih. Açık ve biten görev sayısı, ilerleme yüzdesi ve ilerleme çubuğu otomatik. | Haftada 1 |
| **Ders** | Ders bilgisi (ad, hoca, hedef harf notu, link). Önemli tarihler: tür, açıklama, tarih, kalan gün, ağırlık %, durum, puan. Ağırlıklı ortalama ve sıradaki sınav otomatik. Konu çalışma planı: konu, kaynak, planlanan tarih, durum, anlama 1–5, çalışma saati. | Haftada 1–2 |
| **Antrenman Kartı** | Salona gitmeden A, B veya C seçilir. Her hareket için hedef (set × tekrar), son tarih, son ağırlık, son tekrar, rekor (PR), **"Bugün ne yapmalıyım?"** ve bugünkü hedef ağırlık gösterilir. | Spor günü |
| **Spor Programı** | A, B ve C günlerinin hareketleri: set, tekrar min–maks, başlangıç ağırlığı, dinlenme (sn), teknik notu. | Ayda 1 |
| **Spor Günlüğü** | Her hareket bir satır: tarih, gün, antrenman (A/B/C/Kardiyo/Diğer), egzersiz, set, tekrar, kg, süre, hacim (otomatik), RPE 1–10, not. | Spor günü |
| **İlerleme** | Hareket başına ilk, son ve rekor ağırlık, artış kg ve %, kayıt sayısı, toplam hacim. Son 8 haftanın spor günü grafiği. Hepsi otomatik. | Haftada 1 |
| **Beslenme** | Öğün günlüğü: tarih, öğün, ne yedim, protein, kalori, not. Son 14 günün özeti (öğün sayısı, protein, kalori ve hedefe göre %). Kilo, bel ve yağ % takibi, grafik. | Her gün |
| **Notlar** | Tarih, alan, proje/konu, başlık, not, aksiyon (gerekli / görev açıldı / gerek yok), etiketler. | Gerektikçe |
| **Hafta Şablonu** | Boş hafta. Sabit bloklar (ders saatleri, ekip toplantısı) bir kere yazılır, her hafta kopyalanır. | Haftada 1 |
| **Ayarlar** | Hedefler ve açılır liste değerleri, egzersiz listesi. | Nadiren |

### Önemli kullanım alışkanlıkları

- **Etiketler:** Plan slotlarına `#iş #ders #spor #kişisel #dinlenme` yazılır; hücre renklenir ve saatler sayılır. Proje adı da yazılırsa o projenin saatine eklenir.
- **"ok" kısayolu:** Plana uyulduysa Yapılan sütununa sadece `ok` yazılır. Başka bir şey yapıldıysa o yazılır. Böylece planlanan ve gerçekleşen saatler karşılaştırılır.
- **Önerilen rutin:**
  - **Pazar akşamı (15 dk):** Geçen haftayı değerlendir, yeni haftayı aç, 3 spor gününü, ders bloklarını ve iş bloklarını yerleştir, haftanın hedeflerini yaz.
  - **Her sabah (3 dk):** Panel'e bak, günün 3 önceliğini yaz.
  - **Gün içinde veya akşam (3 dk):** Yapılan sütununu doldur; uyku, su ve enerjiyi gir; öğünleri yaz.
  - **Spor günü:** Antrenman Kartı'na bak, salonda günlüğe yaz (telefondan).

### Otomatik hesaplanan değerler (uygulamada da beklenir)

- **Kalan gün:** son tarih − bugün. Görev bitince boş görünür.
- **Geciken:** son tarih geçmiş ve durum "bitti" değil.
- **Proje ilerlemesi:** biten görev / (açık + biten görev).
- **Ders ağırlıklı ortalaması:** puanı girilmiş kalemlerin ağırlıklı ortalaması, yanında notu girilen toplam ağırlık. **Sıradaki sınav:** en yakın, tamamlanmamış tarih. **Konu ilerlemesi:** "X / Y konu bitti".
- **Çift progresyon kuralı (Antrenman Kartı):**
  - Hareket hiç yapılmadıysa: "🆕 İlk sefer, hafif başla, tekniğe odaklan". Hedef ağırlık = programdaki başlangıç ağırlığı.
  - Son tekrar sayısı tekrar aralığının üst sınırına ulaştıysa veya geçtiyse: "⬆️ Ağırlığı artır". Hedef = son ağırlık + artış adımı (varsayılan 2,5 kg).
  - Aksi halde: "➡️ Aynı ağırlık, 1–2 tekrar daha zorla". Hedef = son ağırlık.
- **Rekor (PR):** hareketin en yüksek ağırlığı. **Hacim:** set × tekrar × kg. **Artış %:** (son − ilk) / ilk.
- **Haftalık spor günü sayısı:** o hafta en az bir kaydı olan farklı tarihler. Hedef 3.
- **Beslenme:** günlük protein ve kalori toplamı, hedefe göre %.
- **Kilo:** son kilo ve başlangıca göre fark.

### Varsayılan hedefler (Ayarlar)

| Hedef | Değer |
|---|---|
| Haftalık spor günü | 3 |
| Protein | 140 g/gün |
| Kalori | 2400 kcal/gün |
| Su | 2,5 L/gün |
| Uyku | 7,5 saat |
| Ağırlık artış adımı | 2,5 kg |

---

## 3. Teknik yapı (kısaca)

- **Mobil:** Flutter (iOS + Android). iOS görünümlü (cupertino) tasarım, marka rengi **#2E7D7A** (petrol yeşili), açık ve koyu tema, arayüz Türkçe.
- **Çevrimdışı öncelikli:** Her şey önce telefondaki veritabanına yazılır, internet gelince sunucuyla senkronlanır. Çakışmada sunucu kazanır ve yerel değişiklik not olarak saklanır.
- **Backend:** Kendi sunucumuz (NestJS, PostgreSQL, Redis). Şimdilik yalnızca yerelde çalışıyor; deploy hedefi ve domain henüz seçilmedi.
- **Giriş:** Tek kullanıcı, kullanıcı adı ve şifre. Kayıt ekranı yok. Geliştirme sürümünde gizli anahtarla otomatik giriş.
- **Veri erişimi:** Bütün veri iki uçtan geçiyor: "değişiklikleri çek" ve "değişiklikleri gönder". Ekran başına ayrı API yok; bir ekran sunucu tarafında hesaplama gerektirirse (ilerleme, haftalık özet gibi) ayrıca eklenir.

---

## 4. Veri modeli (uygulamada saklanan her şey)

Her kayıtta kimlik, sürüm, oluşturulma, güncellenme ve silinme bilgisi var. Silme yumuşaktır (kayıt "silindi" olarak işaretlenir).

| Varlık | Türkçe karşılığı | Alanlar |
|---|---|---|
| `week` | Hafta | başlangıç (Pazartesi), haftanın odağı, değerlendirme: iyi giden / zorlanılan / değiştirilecek |
| `weekly_goal` | Haftanın hedefi | hafta, sıra, metin, işaret (yapıldı / devam / kaçtı) |
| `time_block` | Zaman bloğu (plan/yapılan) | tarih, başlangıç–bitiş saati, kategori, başlık, yapılan başlık (plandan farklıysa), proje, durum |
| `daily_check_in` | Günlük kontrol | tarih, uyku saati, su (L), enerji 1–5, ruh hali, beslenme puanı, not |
| `project` | Proje | ad, açıklama, kimlerle, durum, başlangıç, hedef tarih, sonraki adım, notlar |
| `task` | Görev | başlık, alan, proje, öncelik, son tarih, durum, tamamlanma zamanı, not |
| `course_deadline` | Ders tarihi (sınav/ödev) | tür, başlık, tarih, ağırlık %, durum, puan 0–100, not |
| `course_topic` | Ders konusu | sıra, konu, kaynak, planlanan tarih, durum, anlama 1–5, çalışma saati, not |
| `exercise` | Egzersiz | ad, not |
| `program_item` | Program satırı | gün (A/B/C/kardiyo/diğer), sıra, egzersiz, set, tekrar min–maks, başlangıç kg, dinlenme sn, not |
| `workout_set` | Antrenman kaydı | tarih, gün, egzersiz, set, tekrar, kg, süre dk, RPE 1–10, not |
| `meal` | Öğün | tarih, öğün, ne yendi, protein g, kalori, not |
| `body_measurement` | Vücut ölçümü | tarih, kilo, bel cm, yağ %, not |
| `note` | Not | tarih, alan, proje, başlık, gövde, aksiyon, etiketler (en fazla 20) |
| `UserSettings` | Hedefler | haftalık spor günü, protein, kalori, su, uyku, artış adımı. Tablo hazır, ama uygulamadan değiştirme ucu henüz yok. |

### Seçenek listeleri

| Alan | Değerler |
|---|---|
| Zaman bloğu kategorisi | iş · ders · spor · kişisel · dinlenme |
| Zaman bloğu durumu | planlandı · plana uygun yapıldı ("ok") · başka şey yapıldı · atlandı |
| Görev durumu | yapılacak · devam ediyor · beklemede · bitti |
| Öncelik | yüksek · orta · düşük |
| Alan (görev, not) | iş · ders · spor · beslenme · kişisel · toplantı · fikir |
| Proje durumu | aktif · beklemede · fikir · tamamlandı |
| Antrenman günü | A · B · C · kardiyo · diğer |
| Ruh hali | harika · iyi · normal · kötü · berbat |
| Beslenme puanı | çok iyi · iyi · idare eder · kötü |
| Öğün | kahvaltı · ara öğün · öğle · antrenman öncesi · antrenman sonrası · akşam · gece |
| Ders tarihi türü | ara sınav · final · quiz · ödev · proje · sunum · diğer |
| Ders tarihi durumu | bekliyor · hazırlanıyor · tamamlandı |
| Konu durumu | başlamadım · çalışıyorum · bitti · tekrar lazım |
| Not aksiyonu | gerekli · görev açıldı · gerek yok |

**Hazır veri:** Egzersiz kataloğu ve A/B/C full-body programı uygulamaya yükleniyor. Örnek: A = Squat, Bench Press, Lat Pulldown, Dumbbell Shoulder Press, Plank; B = Romanian Deadlift, Incline DB Press, Seated Cable Row, Leg Press, Biceps Curl.

---

## 5. Uygulamada şu an ne var?

Alt sekme çubuğunda 5 sekme var:

| Sekme | Durum |
|---|---|
| **Bugün (Panel)** | Yer tutucu. Yerel veriden birkaç sayı gösteriyor. |
| **Hafta** | Yer tutucu. Bu haftanın sayıları. |
| **Görevler** | **Çalışıyor:** liste, yeni görev, düzenleme, tamamlama, silme; çevrimdışı kayıt ve senkron. |
| **Spor** | Yer tutucu. A/B/C programını yalnızca okunur gösteriyor. |
| **Daha fazla** | Senkron durumu, son senkron zamanı, bekleyen değişiklik sayısı, çıkış. |

Diğer giriş akışları: açılış ekranı ve giriş ekranı.

**Henüz ekranı olmayanlar:** Projeler, Ders, Beslenme ve vücut, Notlar, İlerleme, Antrenman Kartı ve spor günlüğü girişi, Ayarlar ve hedefler, haftalık zaman çizelgesi.

---

## 6. Planlama yaparken bilinmesi gereken boşluklar ve kararlar

1. **Günün 3 önceliği:** Sheets'te her gün için 3 öncelik vardı; veri modelinde bunun için ayrı bir alan yok. İki yol var: "bugün" tarihli yüksek öncelikli görevler kullanılır ya da yeni bir alan veya varlık eklenir.
2. **Hafta şablonu:** Sabit, tekrarlayan bloklar (ders saati, ekip toplantısı) için şablon veya tekrar özelliği modelde yok. Basit çözüm: "geçen haftadan kopyala" veya "şablondan oluştur" eklemek.
3. **Ders bilgisi:** Ders adı, hoca, hedef not ve link için varlık yok; yalnızca tarihler ve konular var. Tek ders olduğu için ayarlara eklenebilir.
4. **Hedefleri düzenleme:** Ayarlar tablosu var, ama uygulamadan değiştirme ucu henüz yok.
5. **Otomatik özetler** (ilerleme, ortalama, haftalık saatler, PR): Telefonda yerel veriden hesaplanabilir; sunucu tarafı rapor gerekmez. Grafikler için karar verilmeli (ilerleme, kilo, 8 haftalık spor).
6. **Plan vs yapılan:** Modelde blok başına durum ve "yapılan başlık" var. "ok" tek dokunuşla "plana uygun" yapılabilir. Arayüzde bunun nasıl görüneceği planlanmalı (takvim görünümü, gün listesi, iki sütun?).
7. **Spor günleri esnek:** Sabit gün yok, hedef haftada 3. "Bugün hangi antrenman?" önerisi son yapılan A/B/C'ye göre sıradaki olabilir.
8. **Sekme yapısı:** 5 sekme var; Projeler, Ders, Beslenme, Notlar ve İlerleme'nin nereye konacağı (Daha fazla altı mı, Bugün'den kısayol mu) açık.
9. **Henüz yok, ileride düşünülebilir:** bildirimler ve hatırlatıcılar, Face ID ile kilit, arka planda senkron, çakışma inceleme ekranı, deep link, widget, birden fazla kullanıcı, LLM/asistan özellikleri.
10. **Bir karar notu:** Çevrimdışı iki cihaz aynı haftayı veya günü ayrı ayrı oluşturursa uygulama en eskisini gösterir ve birleştirmeyi önerir.
