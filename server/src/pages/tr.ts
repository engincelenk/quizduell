import { html } from "hono/html";
import type { PageTexts } from "./types.ts";

const binding = html`<p><i>Bu bir çeviridir. Ülkendeki emredici hukuk kuralları aksini söylemedikçe hukuken <a href="?lang=de">Almanca metin</a> bağlayıcıdır.</i></p>`;

export const tr: PageTexts = {
  titles: {
    hilfe: "Yardım",
    regeln: "Topluluk kuralları",
    nutzungsbedingungen: "Kullanım koşulları",
    datenschutz: "Gizlilik",
    impressum: "Künye",
  },
  links: { hilfe: "Yardım", regeln: "Kurallar", nutzungsbedingungen: "Kullanım koşulları", datenschutz: "Gizlilik", impressum: "Künye" },
  missing: "(bilgiler eklenecek)",
  email: "E-posta",
  hilfe: ({ mail }) => html`
    <p>Bize ${mail} adresinden yaz. En kısa sürede, sohbetten gelen bildirimlere ise genellikle 24 saat içinde yanıt veririz.</p>
    <h2>Biri kötü davranıyor</h2>
    <p>Düelloda sohbeti aç ve yukarıdaki üç noktaya dokun. Orada bildirebilir ve engelleyebilirsin. Tek bir mesajı bildirmek için mesaja basılı tut.</p>
    <h2>Bir soru yanlış</h2>
    <p>Düelloda yanıtladıktan sonra “Soruyu bildir”e dokun veya bize e-posta gönder.</p>
    <h2>Satın alımı geri yükleme</h2>
    <p>Uygulamada ayarları aç ve “Satın alımı geri yükle”ye dokun. Satın alırken kullandığın Apple Hesabı gerekir.</p>
    <h2>Para iadesi veya cayma</h2>
    <p>Tam sürümü Apple’dan satın alırsın. Bu yüzden cayma ve iade işlemlerini de Apple yürütür: <a href="https://reportaproblem.apple.com">reportaproblem.apple.com</a>. İadeden sonra yeniden deneme süresinin koşulları geçerli olur.</p>
    <h2>Anne babalar için</h2>
    <p>Kraken’e karşı herkes hesapsız oynayabilir. İnsanlara karşı düellolar 13 yaşından itibaren, 16 yaşın altında ise yalnızca sizin onayınızla mümkündür. Rastgele rakiplerle serbest sohbet ancak 16 yaşından itibaren mümkündür. Kodla davet edilen arkadaşlarla daha küçükler de serbestçe yazışabilir. Sohbeti ayarlardan kapatabilirsiniz. Satın almalara iPhone’da “Ekran Süresi” ve “Satın Almak İçin Sor” ile izin verebilir veya engelleyebilirsiniz. Çocuğunuzun hesabını silmemizi isterseniz bize yazın.</p>
    <h2>Yaş bilgisini değiştirme</h2>
    <p>16 yaşına mı girdin ya da yanlış mı yazdın? Bize hesabının e-posta adresinden yaz.</p>
    <h2>Hesabı silme</h2>
    <p>“Hesabım”ı aç ve “Hesabı sil”e dokun. Hemen geçerli olur.</p>`,
  impressum: ({ mail, operator }) => html`
    ${operator}
    <h2>Dijital Hizmetler Yasası’nın 11. ve 12. maddelerine göre irtibat noktası</h2>
    <p>Resmî makamlar ve kullanıcılar bize doğrudan ${mail} adresinden Almanca veya İngilizce ulaşabilir. Yanıtı bir insan verir.</p>
    <h2>Yasa dışı içerik bildirme</h2>
    <p>Uygulamada düellodaki ve sohbetteki üç nokta üzerinden veya aynı adrese e-posta ile.</p>`,
  nutzungsbedingungen: ({ operator }) => html`
    <p>25 Aralık 2026 tarihli sürüm</p>
    ${binding}
    <h2>Konu</h2>
    <p>Bu koşullar Quizkrake uygulamasındaki hesap, düellolar ve sohbet için geçerlidir. Sözleşme tarafın:</p>
    ${operator}
    <h2>Kimler katılabilir</h2>
    <p>İnsanlara karşı düellolar 13 yaşından itibarendir. 16 yaşından küçüksen anne babanın onayı gerekir. Lütfen yaşını doğru belirt, çünkü sana kimlerin yazabileceği buna bağlıdır. Her kişinin yalnızca bir hesabı olabilir.</p>
    <h2>Ne ücretsiz, ne değil</h2>
    <p>Quizkrake’yi 3 gün ücretsiz deneyebilirsin. Buna insanlara karşı 5 düello ve bilgisayara karşı 5 oyun dahildir. 3 gün dolduğunda veya oyunlar bittiğinde, yeni düellolar ve bilgisayara karşı oyunlar için tam sürüm gerekir. Başladığın oyunları her zaman bitirebilirsin. Deneme bir kez sunulur, kendiliğinden biter ve ücretsizdir. Tam sürüm için bir kez ödersin, abonelik yoktur. Fiyatı satın almadan önce görürsün. Satış, ödeme, cayma ve iade işlemlerini Apple yürütür. Ayıplı hizmete ilişkin yasal hakların saklıdır.</p>
    <h2>Adil oyun</h2>
    <p><a href="/regeln?lang=tr">Topluluk kuralları</a> geçerlidir. Hile programları, ücretsiz düello toplamak için birden fazla hesap ve hizmete yönelik saldırılar da yasaktır.</p>
    <h2>Mesajların</h2>
    <p>Mesajlarından sen sorumlusun. Mesajları saklar ve rakibine gösteririz. Otomatik bir filtre hakaret içeren sözcükleri, bağlantıları, e-posta adreslerini ve telefon numaralarını reddeder.</p>
    <h2>Bildirimler ve engeller</h2>
    <p>Bildirilen içerikleri bir insan inceler. İhlal durumunda mesajları silebilir, adları sıfırlayabilir, seni sohbetten çıkarabilir veya hesabını düellolara kapatabiliriz. Bunu yaparken ihlalin ne kadar ağır olduğunu ve tekrarlanıp tekrarlanmadığını dikkate alırız. Gerekçeyi e-posta ile alırsın ve itiraz edebilirsin. O zaman durumu yeniden inceleriz. Sürekli olarak açıkça dayanaksız bildirimde bulunanların bildirimlerini geçici olarak bekletebiliriz.</p>
    <h2>Erişilebilirlik</h2>
    <p>Elimizden geleni yaparız ama kesintisiz bir hizmet sözü veremeyiz. Düelloları kalıcı olarak kapatmak istersek bunu en az 3 ay önceden uygulamada duyururuz. Yasal hakların saklıdır.</p>
    <h2>Sorumluluk</h2>
    <p>Kasıt ve ağır ihmalde, yaşam, beden ve sağlığa verilen zararlarda ve Alman Ürün Sorumluluğu Yasası uyarınca sınırsız sorumluyuz. Hafif ihmalde yalnızca yerine getirileceğine güvenebileceğin bir yükümlülüğü ihlal edersek ve yalnızca tipik, öngörülebilir zarar için sorumluyuz.</p>
    <h2>Sona erme</h2>
    <p>Hesabını istediğin zaman uygulamada “Hesabım” bölümünden silebilirsin. Böylece sözleşme sona erer. Satın alımını yeni bir hesapla geri yükleyebilirsin. Biz sözleşmeyi 4 hafta önceden bildirerek, ağır ihlallerde ise hemen feshedebiliriz.</p>
    <h2>Değişiklikler</h2>
    <p>Bu koşulları değiştirirsek uygulamada onayını isteriz. Onaylamazsan yeni düello başlatamazsın ve hesabını istediğin zaman silebilirsin.</p>
    <h2>Hukuk ve uyuşmazlıklar</h2>
    <p>Alman hukuku geçerlidir. Yaşadığın ülkenin emredici tüketici hakları saklıdır. Tüketici hakem kurulu süreçlerine katılmıyoruz ve buna zorunlu değiliz.</p>`,
  regeln: ({ mail }) => html`
    <p>İnsanlara karşı oynayan veya onlara yazan herkes bu kurallara uyar. Hakaret içeren içeriklere ve tacize göz yummayız.</p>
    <ul>
      <li>Hakaret, tehdit veya nefret söylemi yok</li>
      <li>Cinsel içerik ve karşı tarafın onaylamadığı yakınlaşma girişimleri yok</li>
      <li>Reklam, bağlantı, telefon numarası veya adres yok</li>
      <li>Başkalarının özel bilgileri yok</li>
      <li>Başkasının adı ve başkalarını inciten adlar yok</li>
    </ul>
    <h2>İhlal durumunda ne olur</h2>
    <p>Her mesaj ve her oyuncu bildirilebilir. Bir insan, genellikle 24 saat içinde inceler. İhlalleri siler, adları sıfırlar ve oyuncuları sohbetten veya tamamen düellolardan çıkarırız. Sonucu her iki taraf da e-posta ile alır.</p>
    <p>Bir engele katılmıyor musun? ${mail} adresine yaz.</p>`,
  datenschutz: ({ mail, operator }) => html`
    <p>Güncelleme: 25 Aralık 2026</p>
    ${binding}
    <h2>Veri sorumlusu</h2>${operator}
    <h2>Kısaca</h2>
    <p>Kraken’e karşı hesapsız oynarsın. Oyunun ve istatistiklerin o zaman cihazında kalır. İnsanlara karşı düellolar için yalnızca gerekli olanı saklarız. Reklam ve izleme yoktur.</p>
    <h2>Düellolar için ne saklıyoruz</h2>
    <ul>
      <li><b>Hesap:</b> e-posta adresin. Apple ile giriş yaparsan bu, Apple’ın oluşturduğu bir yönlendirme adresi olabilir. Ayrıca bir kimlik ve Apple’da, hesap silinirken bağlantıyı kesmemizi sağlayan bir anahtar.</li>
      <li><b>Girişler:</b> kötüye kullanımı fark etmek için zaman, IP adresi ve cihaz türü</li>
      <li><b>Onaylar:</b> kullanım koşullarının hangi sürümünü ne zaman kabul ettiğin ve meslek ile cinsiyet bilgisini ne zaman verdiğin</li>
      <li><b>Profil:</b> oyuncu adı, yaş grubu, ilgi alanları, favori konular, uygulamanın dili ve 16 yaşından itibaren meslek, cinsiyet ve rakip tercihi. Meslek ve cinsiyette “Belirtmek istemiyorum”u seçebilirsin. Yaş kontrolünün zorunlu olduğu ülkelerde uygulama iPhone’undan yaş aralığını ister. Yalnızca yaş grubunu ve reşit olmadığın için sadece hızlı mesaj gönderip gönderemeyeceğini saklarız.</li>
      <li><b>Düellolar:</b> sorular, yanıtlar, sonuçlar ve süreler</li>
      <li><b>Sohbet:</b> mesajların. Bunları sen ve rakibin okuyabilir. Bir mesaj bildirilirse biz de görürüz.</li>
      <li><b>Anlık bildirimler:</b> izin verirsen cihazının Apple’dan gelen bir kimliği</li>
      <li><b>Satın alım:</b> Apple’ın satın alma numarası ve iade edilip edilmediği. Ödeme bilgilerini almayız.</li>
      <li><b>Bildirimler ve engeller:</b> neden, bildirilen içerikten bir alıntı ve karar</li>
    </ul>
    <p>Yalnızca e-posta adresi, oyuncu adı ve yaş grubu zorunludur. Bunlar olmadan düello yapılamaz. Diğer tüm bilgilerde seçim senindir.</p>
    <h2>Diğer oyuncular ne görür</h2>
    <p>Rakibin oyuncu adını, kendi turundan sonra yanıtlarını ve mesajlarını görür. Meslek ve cinsiyetini yalnızca sen paylaşırsan görür. Ev sahibi turu, ilgi alanlarından ve paylaştığın meslekten oluşur; rakibin bunları tahmin edebilir. Belirli bir cinsiyette rakip arayanlar yalnızca bunu paylaşan oyuncularla karşılaşır.</p>
    <h2>Neden ve hangi hukuki dayanakla</h2>
    <ul>
      <li>Hesap, düellolar, sohbet ve satın alım, oyunu sana sunabilmemiz için gereklidir (GDPR md. 6/1 b).</li>
      <li>Meslek, cinsiyet ve ilgi alanı bilgileri, bunların paylaşılması ve anlık bildirimler senin rızana dayanır (md. 6/1 a). Bunları istediğin zaman profilinden veya ayarlardan ileriye dönük olarak değiştirebilirsin.</li>
      <li>Kötüye kullanıma karşı koruma ve hizmetin güvenliği meşru menfaatimizdir (md. 6/1 f).</li>
      <li>Bildirimleri yasa gerektirdiği için işleriz (md. 6/1 c ve Dijital Hizmetler Yasası).</li>
    </ul>
    <p>Engellere her zaman bir insan karar verir. Otomatik olarak yalnızca sözcük filtresi tek tek mesajları ve adları reddeder.</p>
    <h2>Bize kimler yardım ediyor</h2>
    <ul>
      <li><b>Cloudflare</b> (ABD) sunucuyu ve veritabanını işletir. Veritabanı AB’dedir.</li>
      <li><b>Resend</b> (ABD) e-postalarımızı gönderir ve 30 güne kadar saklar.</li>
      <li><b>Apple</b> “Apple ile Giriş Yap”ı ve satın alımı yürütür, anlık bildirimleri iletir. Bundan Apple’ın kendisi sorumludur.</li>
    </ul>
    <p>ABD’ye aktarımlarda, sağlayıcı katılıyorsa AB-ABD Veri Gizliliği Çerçevesi’ne ilişkin yeterlilik kararına ve Avrupa Komisyonu’nun standart sözleşme maddelerine dayanırız. İstersen sana bir kopya göndeririz. Veri satmayız.</p>
    <h2>Ne kadar süreyle</h2>
    <ul>
      <li>Mesajlar: düello bittikten sonra 30 güne kadar</li>
      <li>Hesap, profil ve düellolar: hesabını silene kadar</li>
      <li>Girişler: çıkış yapana kadar, aksi hâlde son kullanımdan sonra 60 gün</li>
      <li>Bildirimler: yaklaşık 6 ay</li>
      <li>Toplu e-postalara karşı e-posta adresinin denetim değeri: bir gün</li>
      <li>Teknik hata kayıtları: 7 güne kadar</li>
    </ul>
    <p>Hesabını uygulamada silersen hesabı, profili, mesajları ve satın alım bağlantısını hemen sileriz. Rakiplerinin düellolarında yalnızca adın olmadan yanıtlar kalır. Veritabanı yedeklerinde veriler 30 güne kadar daha bulunur. Hesabın engelliyse, engelin sürmesi için girişinin bir denetim değerini 12 ay saklarız. Bundan e-posta adresin okunamaz.</p>
    <h2>Hakların</h2>
    <p>Verilerine erişmeyi, bunların düzeltilmesini, silinmesini, kısıtlanmasını ve aktarılmasını isteyebilir, rızanı geri çekebilir ve meşru menfaate dayalı işlemeye itiraz edebilirsin. Bunun için ${mail} adresine yaz. Ayrıca örneğin yaşadığın yerdeki bir veri koruma kurumuna şikâyette bulunabilirsin. İsviçre’de bu EDÖB, Avusturya’da ise Viyana’daki veri koruma kurumudur.</p>
    <h2>Yaş</h2>
    <p>İnsanlara karşı düellolar 13 yaşından itibaren, 16 yaşın altında anne baba onayıyla mümkündür. 16 yaşından küçük oyuncuların meslek ve cinsiyetini saklamayız. Cinsiyete göre rakip seçimi ve rastgele rakiplerle serbest sohbet 16 yaşından itibarendir. Birbirini kodla davet eden arkadaşlar daha önce de serbestçe yazışabilir.</p>`,
};
