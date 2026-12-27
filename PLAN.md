# PLAN: OCRMRAC'ı cRIO'ya 1 kHz aktarma ve sağ tık menüsü

Yazıldı: 27 Aralık 2026. **Durum: yalnız tasarım.** Bu plan için kod yazılmadı, derleme yapılmadı, hiçbir şey cRIO'da denenmedi.
Kaynak: model dosyaları, `setup.m`, `blok_kodlari/` ve `slx2vi.m` okunarak çıkarıldı.

## 1. Kararlar

- Yeni app yazılmayacak; bu depo (`slx2vi`) genişletilecek.
- Bloklar tek tek aktarılıp doğrulanacak. Düzenekte denetleyicinin tamamı **tek model** olarak koşacak (öneri; kullanıcı henüz ayrıca onaylamadı).
- Derleme ve MIT adımları diğer bilgisayarda yapılacak: MATLAB R2023b ve Model Interface Toolkit orada. Proje dosyalarına Drive ile ulaşılıyor, iş iki ayrı projeye bölünmeyecek.
- Kullanıcı süreci elle yönetmek istiyor: betik ya da menü, sormadan benzetim koşusu başlatmamalı.

## 2. Aktarılacak model

`phdMain/3_MRAC_Design/20261227_SIMULINK_ELLE/V5_Kontrol_Bloklu.slx` içindeki `DENETLEYICI (1 ms)`.
(Bu bilgisayarda `phdMain` = `C:\_PhD\4_Tez\0_Main\0_Modelling\phdMain`.)

- Bu model seçildi, çünkü hafıza akımının ±1 mA sınırı (`HAF_AKIM_SINIR`) yalnız onda var; `V5_Kontrol.slx`'te yok.
- Modelin tamamı aktarılmaz: içinde plant var ve temel adımı 0,05 ms (`TS_PLANT`).
- Parametreleri aynı klasördeki `setup.m` temel çalışma alanına yükler.

| Sıra | Parça | Giriş | Çıkış |
|---|---|---|---|
| 1 | Referans modeli (bugün alt sistem değil, dağınık bloklar) | r, y | zm |
| 2 | HAFIZA | y, zm | dF, Fdot; Fdot → kazanç → ±1 mA sınırı → u_f |
| 3 | KALMAN | u3, y, dF(4) | xh |
| 4 | ONGORUCU | xh, zm, r, u1, u2, u3, dF | xp, zp |
| 5 | MRAC | xp, zp, r, u3, aktif, u_f | u ve 8 izleme çıkışı |
| 5' | PI (diğer kol) | y, zm, zp, aktif, u_f | u ve 3 izleme çıkışı |

Boyut ve birimler:

- `r` [mm]; `y` = [konum m; PA Pa; PB Pa]; `zm`, `zp` = [mm; mm/s; bar]
- `xh`, `xp` = [m; m/s; Pa; Pa; N; m³/s]; `dF` 4x1 [N]; `u`, `u1`-`u3`, `u_f` [mA]
- `u1`, `u2`, `u3`: 1, 2 ve 3 örnek önceki, `I_MAX` ile sınırlanmış akım

Bu sırada parçalar arasında cebirsel döngü yok; geri dönüşler yalnız `u1`-`u3` ve `zm` birim gecikmelerinden. Parçalar **tek Timed Loop'ta, bu sırayla** çağrılmalı. Ayrı döngüler fazladan 1 ms ekleyebilir.

## 3. Aktarım adımları

| # | İş | Geçme ölçütü |
|---|---|---|
| 0 | Ön kontrol (aşağıda) | Hepsi tamam |
| 1 | Denetleyiciyi 1 ms, `FixedStepDiscrete` ayrı modele çıkar | Özgün modelle aynı `u` |
| 2 | Parçalara ayır, her birinin giriş/çıkışını CSV'ye yaz | Zincir, bütün modelle aynı |
| 3 | Her parçayı Windows VI'ı yap, CSV ile sına | Bağıl fark < 1e-9, örnek kayması 0 |
| 4 | VI'ları zincirle, tek modelle kıyasla | Aynı `u` |
| 5 | cRIO'da kayıtlı veriyle koş, valf bağlı değil | En uzun hesap < 0,5 ms, kaçan periyot 0 |
| 6 | Gerçek G/Ç, valf bağlı değil: birim, işaret, gecikme | Ölçüm cihazıyla doğrulandı |
| 7 | Düzenek: yüksüz, küçük genlik, önce PI, sonra MRAC | Akım ve hata sınırların içinde |

1e-9 ve 0,5 ms, önerilen eşiklerdir; ölçümden sonra gözden geçirilebilir.

Ön kontrol (diğer bilgisayar):

- [ ] MATLAB'de `which veristand.tlc` bir yol gösteriyor
- [ ] `coder.make.getToolchains` listesinde VeriStand Windows ve NI Linux RT GCC araç zincirleri var
- [ ] NI Linux RT GCC çapraz derleyicisi kurulu (README_TR: o istasyonda `D:\build\2024Q4`)
- [ ] LabVIEW 2025 64-bit, MIT ve LabVIEW Real-Time kurulu
- [ ] Drive eşitlemesi bitmiş
- [ ] cRIO modeli kesinleşti (`slx2vi` cRIO-9045 varsayıyor; `.lvproj` içinde DeviceCode 78E4)

## 4. Baştan çözülmesi gerekenler

- **Çıkış zamanı.** Tasarım 1 ms hesap gecikmesi ve yaklaşık 1,07 ms valf ölü zamanı varsayıyor. Akım hesap biter bitmez değil, bir sonraki periyodun başında yazılmalı; yoksa Kalman ve öngörücünün zamanlaması kayar.
- **Devreye alma.** Denetleyici bugün `0.5 s sonra ac` Step bloğuyla kendiliğinden açılıyor. Yerine dışarıdan `aktif` girişi konmalı. Kapalıyken `zm` ölçümü izliyor (`Bekleme` kazancı); bu davranış korunmalı.
- **Parametreler.** `setup.m` değerleri her derlemede dondurulup modelle saklanmalı. İlk set `BOLGE='yuksuz'`: ölçümle doğrulanan tek plant o. 25 kg, 50 kg ve 5 kat sürtünme hesapla türetildi.
- **Güvenlik.** Akım ve strok sınırı ile RT durunca akımı sıfırlayan watchdog FPGA'da olmalı.
- **50 kg'da devreye giriş.** Benzetimde akım 23 mA'ye çıkıyor; yumuşak devreye giriş tasarlanmadı.
- **LabVIEW sürümü.** VI'lar LabVIEW 2025 ile hazırlandı. LabVIEW 2026 olan bilgisayarda kaydedilmemeli; 2025 açamaz.
- **Klasör.** Derleme Drive'da değil, kısa bir yerel yolda (`C:\S2LV` gibi) yapılmalı.
- **Hesap süresi.** Benzer C kodu (`20261223_A_YONU/duzenek_D1_v5`) masaüstünde yaklaşık 19 µs/adım. cRIO'da ölçülmedi.

## 5. slx2vi'de bugün ne var, ne eksik

Var (README_TR ve `slx2vi.m`):

- `slx2vi(slx, Ts, ...)`: geçici config set, `veristand.tlc` ile derleme, VI üretimi; `.slx` kaydedilmez
- cRIO'da Timed Loop, `.lvproj`, modeli TCP ile aktarma (`S2LV Fetch Model.vi`)
- `InputCSV` testi: satır başına bir adım, sütunlar düz inport vektörü. Yalnız `while` döngülü Windows VI'ında
- GUI: `slx2vi_app`

Eksik:

- [ ] Alt sistemi modele ayırma (`slx2vi` yalnız `.slx` alıyor)
- [ ] Parça listesini tek seferde derleme
- [ ] Çıkış CSV'sini Simulink ile kıyaslama: en büyük bağıl fark ve örnek kayması
- [ ] Parametre setini çıktıyla saklama
- [ ] cRIO'da adım süresini ve kaçan periyodu kaydetme
- [ ] Gerçek cRIO'da deneme (README_TR'ye göre yapılmadı)

## 6. Sağ tık menüsü

```
LabVIEW'e aktar (slx2vi)  >  Yalnız modele ayır + test CSV'si
                             Windows VI üret ve sına
                             cRIO-9045 VI üret (1 kHz)
                             Ayarlar...
```

Önerilen dosyalar:

| Dosya | İş |
|---|---|
| `sl_customization.m` | Menüyü ekler: `cm.addCustomMenuFcn('Simulink:ContextMenu', ...)`, `sl_container_schema` ve `sl_action_schema` |
| `slx2vi_ayir.m` | Alt sistemi ayrı modele çıkarır |
| `slx2vi_kaydet.m` | Üst modeli koşturup giriş/çıkış CSV'lerini yazar |
| `slx2vi_kiyasla.m` | VI çıktısını Simulink ile kıyaslar |

Tıklayınca akış:

1. Üst model `compile` edilir; port boyutları, tipleri ve örnekleme süresi okunur, `term` ile kapatılır.
2. `Simulink.SubSystem.copyContentsToBlockDiagram` ile içerik yeni modele kopyalanır. Kök Inport'lara boyut, tip ve 1e-3 örnekleme yazılır; çözücü `FixedStepDiscrete`, adım 1e-3. Özgün model kaydedilmez.
3. Modelin kullandığı çalışma alanı değişkenleri (`Simulink.findVars`) `.mat` olarak saklanır.
4. **Onay sorulur**, sonra üst model bir kez koşturulur. Bloğun giriş ve çıkışları 1 ms'de kaydedilip `InputCSV` düzeninde yazılır.
5. Ayrılan model `slx2vi(...)` ile derlenir.
6. Windows hedefinde VI aynı CSV ile koşturulur, fark raporlanır.

Menünün reddetmesi ve nedenini yazması gereken durumlar: sürekli durum, bus port, sınırdan geçen Goto/From, Enable/Trigger/For Iterator alt sisteminin kendisi, 1 ms'nin tam katı olmayan adım. MIT olmayan bilgisayarda yalnız ilk komut etkin olur.

`HAFIZA`, `KALMAN`, `ONGORUCU`, `MRAC` ve `PI` yapıca uygun görünüyor; denenmedi. Referans modeli önce bir alt sisteme toplanmalı.

Kurulum: bu klasör her bilgisayarda MATLAB yoluna eklenir, sonra `sl_refresh_customizations`.

## 7. Yarın buradan başlayın

1. Bölüm 3'teki ön kontrolü yapın.
2. `slx2vi_ayir.m`'yi yazın ve menüsüz, yalnız `KALMAN` ile deneyin.
3. Ayrılan modeli Simulink'te kayıtlı girişle koşturup özgün blokla kıyaslayın.
4. Windows VI'ını üretip aynı CSV ile sınayın. Örnek kaymasına özellikle bakın: MIT adımının fazladan gecikme eklemediği bu testle kesinleşir.
5. Sonuç tutarsa menüyü ekleyin, öteki parçalara geçin.
