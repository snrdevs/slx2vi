# slx2vi: Simulink modelinden otomatik LabVIEW VI

Bir Simulink modelini (.slx) NI Model Interface Toolkit (MIT) modeline derler ve o modele özel bir LabVIEW VI üretir. VI'daki girdi ve çıktı kontrollerinin adları ve boyutları modelin gerçek Inport/Outport'larından alınır. Hedef cRIO ise adım döngüsü Timed Loop olur ve cRIO hedefli bir LabVIEW projesi yazılır. Claude ya da başka bir eklenti gerekmez.

## Gereksinimler

- MATLAB R2023b + Simulink Coder + "VeriStand Model Generation Support" eklentisi (veristand.tlc)
- Windows hedefi: "MATLAB Support for MinGW-w64 C/C++ Compiler"
- cRIO hedefi: NI Linux RT GCC çapraz derleyicisi ("GNU C & C++ Compile Tools x64", bu istasyonda `D:\build\2024Q4`)
- LabVIEW 2025 64-bit + NI Model Interface Toolkit; cRIO için ayrıca LabVIEW Real-Time
- Bu `slx2vi` klasörü yerinde kalmalı. Üretilen VI, `lib\` içindeki alt VI'lara göreli yolla bağlıdır.

## Uygulama (GUI)

`slx2vi_app.bat` dosyasına çift tıklayın ya da MATLAB'de:

```matlab
addpath('D:\Personal_Folders\HasanSener\phD-SimLabView\slx2vi')
slx2vi_app
```

1. **Simulink modeli**: Gözat ile .slx seçin.
2. **Hedef**: `CompactRIO cRIO-9045` (varsayılan), `Windows - LabVIEW Desktop` ya da `Diğer NI Linux RT x64`.
3. **Simülasyon**: solver (boş bırakılırsa modelinki), adım boyutu Ts, bitiş zamanı (`inf` = sürekli).
4. **LabVIEW**: döngü tipi (Otomatik: cRIO'da Timed Loop, Windows'ta While), Timed Loop önceliği, çıktı klasörü (varsayılan `S2LV_<model>_<hedef>` modelin yanında), VI adı, üzerine yazma.
5. **cRIO**: IP adresi, projedeki hedef adı, `.lvproj` oluşturma, modeli scp ile cRIO'ya kopyalama.
6. **Test** (yalnızca Windows + While): girdi CSV'si verilirse üretilen VI bir kez koşturulur ve çıktı CSV'si yazılır.
7. **1) I/O Analiz Et** (isteğe bağlı): modeli derleyip girdi/çıktıları şema ve tabloda gösterir.
8. **2) Derle + LabVIEW VI Üret**: özeti gösterir, onaylarsanız her şeyi yapar. Log alttaki pencerede akar.
9. Bitince **VI'ı aç**, **Projeyi aç**, **Klasörü aç** düğmeleri etkinleşir.

## Komut satırı

```
slx2vi model.slx 0.001
slx2vi model.slx 0.001 "'Target','linuxrt','TargetIP','169.254.55.209'"
slx2vi model.slx 0.001 "'InputCSV','girdi.csv','OutputCSV','cikti.csv'"
```

MATLAB içinden: `s = slx2vi('model.slx', 0.001, 'Target','linuxrt');`

| Seçenek | Varsayılan | Açıklama |
|---|---|---|
| `OutDir` | modelin klasörü | Model dosyası, VI ve projenin yazılacağı klasör |
| `VIName` | `<model>_lv.vi`, linuxrt: `<model>_rt.vi` | Üretilecek VI'nın adı |
| `Overwrite` | `false` | VI zaten varsa hata verir |
| `Build` | `true` | `false` ise derleme atlanır, var olan model dosyası kullanılır |
| `Target` | `windows` | `windows` ya da `linuxrt` (cRIO) |
| `Solver` | modelinki | Sabit adımlı solver (ode4, ode1, ... FixedStepDiscrete) |
| `StopTime` | modelinki | Bitiş zamanı; `'inf'` sürekli |
| `Loop` | `auto` | `auto`, `while`, `timed`. auto: linuxrt → timed, windows → while |
| `Priority` | `100` | Timed Loop önceliği |
| `RTModelPath` | `/home/lvuser/natinst/bin/<dosya>` | VI'ya yazılacak cRIO üzerindeki model yolu |
| `Project` | `true` | linuxrt'de `<model>_cRIO.lvproj` yazar |
| `TargetIP`, `TargetName` | `''`, `cRIO` | Projedeki cRIO hedefi |
| `Deploy` | `false` | `true` ise model `scp` ile `admin@<IP>:/home/lvuser/natinst/bin/` altına kopyalanır (SSH anahtarı gerekir) |
| `InputCSV`, `OutputCSV` | yok | Test koşusu (yalnızca while döngüsü) |

## Ne yapar?

1. Modeli belleğe yükler, etkin config set'in geçici bir kopyasını ekleyip ayarları onun üzerinde yapar (veristand.tlc, Ts, solver, toolchain, long long). Sonunda eski config set geri gelir. .slx dosyası kaydedilmez, değişmez.
2. `slbuild` ile Windows'ta `.vsmodel` + `.dll`, cRIO'da `.so` üretir. Derleme logu `<model>_build_log.txt`.
3. LabVIEW'i açar (ActiveX), şablonu kopyalar ve modelin portlarına göre doldurur. cRIO'da port bilgisi modelden alınır, çünkü Linux RT modeli Windows'ta yüklenemez.
4. Timed Loop seçildiyse VI scripting ile While Loop'u Timed Loop'a çevirir, periyodu (Ts, ms) ve önceliği bağlar. Ts 1 ms'nin tam katı olmalıdır (1 kHz saat).
5. cRIO'da `.lvproj` yazar: My Computer + cRIO-9045 hedefi (Linux x64), VI hedefin altında.
6. İstenirse modeli scp ile kopyalar ya da CSV testi koşturur.

## Üretilen VI'nın ön paneli

- **Model Dosyasi**: model yolu (önceden dolu; cRIO'da `/home/lvuser/natinst/bin/...`)
- **Girdi Sinyalleri / Cikti Sinyalleri**: her Inport/Outport için bir eleman. Skaler → sayı, vektör → 1B dizi, matris → 2B dizi.
- **STOP**: VI'yı her zaman STOP ile durdurun, Abort ile değil. Abort'ta model bellekte kalır ve sonraki çalıştırma -383200 hatası verir; o durumda LabVIEW'i (ya da cRIO'yu) yeniden başlatın.
- **Adim, Model Periyodu, error out**
- Windows/While VI'da ayrıca **Girdi CSV / Cikti CSV** vardır.

## cRIO'da çalıştırma

1. GUI'de hedef cRIO-9045 ile üretin.
2. `<model>.so` dosyasını cRIO'da `/home/lvuser/natinst/bin/` altına koyun (Deploy işaretliyse otomatik).
3. `<model>_cRIO.lvproj`'u açın, hedefin IP'sini kontrol edin, VI'ı hedefin altında çalıştırın.

## Klasör yapısı

- `slx2vi_app.m`, `slx2vi_app.bat`: uygulama (GUI)
- `slx2vi.m`, `slx2vi.bat`: işi yapan fonksiyon ve komut satırı girişi
- `lib\`: LabVIEW alt VI'ları ve şablonlar (Init, Pack, Unpack, Close, Template, Template RT, Fill Cluster, Generate VI, Make Timed Loop, Find Node)
- `src\`: bu VI'ların AIXML kaynakları (yeniden üretmek için; normal kullanımda gerekmez)

## Doğrulama (mskf_sarici, Ts = 0.001)

- Windows: GUI'den derleme + VI + CSV testi yaklaşık 40 s. 4053 adımlık çıktı, elle yapılan `mskf_lv.vi` çıktısıyla birebir aynı (fark 0). Simulink'e göre en büyük bağıl fark 1.9e-10.
- cRIO-9045: GUI'den Linux RT derleme + Timed Loop VI + proje yaklaşık 60 s. VI çalıştırılabilir durumda, proje LabVIEW'de açılıyor.
- Timed Loop şablonu Windows'ta 1 ms periyotla denendi: 3448 adım, STOP ile temiz durdu.
- Henüz gerçek bir cRIO üzerinde denenmedi.
