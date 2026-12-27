function sonuc = slx2vi(slxDosyasi, Ts, opts)
%SLX2VI  Simulink modelinden (.slx) LabVIEW VI'i otomatik uretir.
%
%   sonuc = slx2vi('model.slx', 0.001)
%   sonuc = slx2vi('model.slx', 0.001, 'OutDir', 'C:\cikti', 'Overwrite', true)
%   sonuc = slx2vi('model.slx', 0.001, 'InputCSV', 'girdi.csv', 'OutputCSV', 'cikti.csv')
%   sonuc = slx2vi('model.slx', 0.001, 'Target', 'linuxrt', 'TargetIP', '169.254.55.209')
%
%   Adimlar:
%     1. Modeli veristand.tlc + sabit adim (Ts) ile derler -> <model>.vsmodel (Windows)
%        veya NI Linux RT icin .so. Model dosyasi KAYDEDILMEZ, ayarlar yalnizca
%        bellekte degistirilir.
%     2. LabVIEW'i ActiveX ile acar ve lib\S2LV Generate VI.vi'yi calistirir. Bu VI,
%        VI Scripting ile sablonun bir kopyasini <model>_lv.vi olarak kaydeder ve on
%        paneldeki "Girdi Sinyalleri" / "Cikti Sinyalleri" kumelerini modelin port
%        adlari ve boyutlariyla doldurur.
%     3. Dongu "timed" ise (cRIO icin varsayilan) adim dongusu Timed Loop'a cevrilir;
%        periyodu model periyodu (ms), onceligi Priority olur.
%     4. linuxrt hedefinde istege bagli olarak cRIO hedefli bir .lvproj yazar ve
%        modeli TCP ile cRIO'ya aktarir (projedeki S2LV Fetch Model.vi ile).
%     5. (Istege bagli) InputCSV verilirse uretilen VI'i bu CSV ile bastan sona kosar.
%
%   Secenekler (ad-deger):
%     OutDir      cikti klasoru (varsayilan: .slx'in klasoru)
%     VIName      uretilecek VI'in adi (varsayilan: <model>_lv.vi, linuxrt: <model>_rt.vi)
%     Target      "windows" (varsayilan) veya "linuxrt" (cRIO / NI Linux RT)
%     Solver      sabit adimli solver (or. 'ode4'); bos = modelinki (degisken adimliysa otomatik)
%     StopTime    bitis zamani (varsayilan 'inf')
%     Loop        "auto" (windows: while, linuxrt: timed), "while" veya "timed"
%     Priority    Timed Loop onceligi (varsayilan 100)
%     Build       false ise derleme atlanir, OutDir'deki mevcut model kullanilir
%     Overwrite   true ise var olan VI'in uzerine yazilir (varsayilan false)
%     RTModelPath linuxrt: VI'in hedefte yukleyecegi yol
%                 (varsayilan /home/lvuser/natinst/bin/<model dosyasi>)
%     Project     linuxrt: cRIO hedefli <model>_cRIO.lvproj yaz (varsayilan true)
%     TargetIP    linuxrt: cRIO IP adresi (proje ve kopyalama icin)
%     TargetName  linuxrt: projedeki hedef adi (varsayilan 'cRIO')
%     Deploy      linuxrt: modeli TCP ile cRIO'ya aktar; cRIO'da S2LV Fetch Model.vi calistirilir
%     InputCSV    test girdisi: satir basina bir adim, sutunlar = duz inport vektoru
%     OutputCSV   test ciktisi (varsayilan: OutDir\<model>_lv_output.csv)
%     Log         mesajlar icin fonksiyon @(metin) (varsayilan: komut penceresi)
%
%   Cikti: vsmodel, vi, girdiler, ciktilar, buildLog, (varsa) project, outputCSV alanli struct.

arguments
    slxDosyasi (1,:) char
    Ts (1,1) double {mustBePositive}
    opts.OutDir (1,:) char = ''
    opts.VIName (1,:) char = ''
    opts.Target (1,:) char {mustBeMember(opts.Target, {'windows','linuxrt'})} = 'windows'
    opts.Solver (1,:) char = ''
    opts.StopTime (1,:) char = 'inf'
    opts.Loop (1,:) char {mustBeMember(opts.Loop, {'auto','while','timed'})} = 'auto'
    opts.Priority (1,1) double = 100
    opts.Build (1,1) logical = true
    opts.Overwrite (1,1) logical = false
    opts.RTModelPath (1,:) char = ''
    opts.Project (1,1) logical = true
    opts.TargetIP (1,:) char = ''
    opts.TargetName (1,:) char = 'cRIO'
    opts.Deploy (1,1) logical = false
    opts.InputCSV (1,:) char = ''
    opts.OutputCSV (1,:) char = ''
    opts.Log = @(m) fprintf('%s\n', m)
end
yaz = @(varargin) opts.Log(['[slx2vi] ' sprintf(varargin{:})]);

aracKlasoru = fileparts(mfilename('fullpath'));
uretici  = fullfile(aracKlasoru, 'lib', 'S2LV Generate VI.vi');
zamanlayici = fullfile(aracKlasoru, 'lib', 'S2LV Make Timed Loop.vi');
assert(isfile(uretici), 'slx2vi:lib', 'lib klasoru eksik: %s bulunamadi.', uretici);

if strcmp(opts.Loop, 'auto')
    if strcmp(opts.Target, 'linuxrt'), opts.Loop = 'timed'; else, opts.Loop = 'while'; end
end
if strcmp(opts.Loop, 'timed')
    sablon = fullfile(aracKlasoru, 'lib', 'S2LV Template RT.vi');
    periyotMs = Ts * 1000;
    assert(periyotMs >= 1 && abs(periyotMs - round(periyotMs)) < 1e-9, 'slx2vi:period', ...
        ['Timed Loop 1 kHz saatle calisir: Ts 1 ms''nin tam kati olmali ' ...
         '(verilen %g s). Daha kucuk adim icin dongu tipini "while" secin.'], Ts);
    assert(isempty(opts.InputCSV), 'slx2vi:csv', ...
        'CSV testi yalnizca "while" dongulu Windows VI''inde calisir.');
else
    sablon = fullfile(aracKlasoru, 'lib', 'S2LV Template.vi');
end

slxDosyasi = tamYol(slxDosyasi);
assert(isfile(slxDosyasi), 'slx2vi:slx', 'Model bulunamadi: %s', slxDosyasi);
[slxKlasoru, model] = fileparts(slxDosyasi);
if isempty(opts.OutDir), opts.OutDir = slxKlasoru; end
opts.OutDir = tamYol(opts.OutDir);
if ~isfolder(opts.OutDir), mkdir(opts.OutDir); end
if isempty(opts.VIName)
    if strcmp(opts.Target, 'linuxrt'), opts.VIName = [model '_rt.vi']; else, opts.VIName = [model '_lv.vi']; end
end
if ~endsWith(opts.VIName, '.vi'), opts.VIName = [opts.VIName '.vi']; end
viYolu = fullfile(opts.OutDir, opts.VIName);
if isfile(viYolu) && ~opts.Overwrite
    error('slx2vi:exists', ['%s zaten var. Uzerine yazmak icin ''Overwrite'', true ' ...
        'verin ya da ''VIName'' ile baska bir ad secin.'], viYolu);
end
sonuc = struct('vsmodel', '', 'vi', viYolu, 'girdiler', {{}}, 'ciktilar', {{}}, ...
    'buildLog', '', 'project', '', 'outputCSV', '');

%% 1) Modeli derle ve port bilgisini al
eskiKlasor = pwd;
temizle = onCleanup(@() cd(eskiKlasor));
oncedenYuklu = bdIsLoaded(model);
load_system(slxDosyasi);
if ~oncedenYuklu
    kapat = onCleanup(@() close_system(model, 0));   % model KAYDEDILMEZ
end
logDosyasi = fullfile(opts.OutDir, [model '_build_log.txt']);
if opts.Build
    csGeriAl = ayarla(model, Ts, opts); %#ok<NASGU> gecici config set, sonunda geri alinir
    yaz('%s derleniyor (veristand.tlc, Ts = %g s, %s)... birkac dakika surebilir.', ...
        model, Ts, opts.Target);
    eskiFG = Simulink.fileGenControl('getConfig');
    fgGeriAl = onCleanup(@() Simulink.fileGenControl('setConfig', 'config', eskiFG));
    Simulink.fileGenControl('set', 'CodeGenFolder', opts.OutDir, ...
        'CacheFolder', opts.OutDir, 'createDir', true);
    cd(opts.OutDir);
    t0 = tic;
    try
        kayit = evalc('slbuild(model)');
    catch be
        kayit = getReport(be, 'extended', 'hyperlinks', 'off');
        dosyaYaz(logDosyasi, kayit);
        error('slx2vi:build', 'Derleme basarisiz: %s\nAyrintilar: %s', be.message, logDosyasi);
    end
    dosyaYaz(logDosyasi, kayit);
    cd(eskiKlasor);
    clear fgGeriAl
    yaz('Derleme bitti (%.0f s). Log: %s', toc(t0), logDosyasi);
end
sonuc.buildLog = logDosyasi;
modelDosyasi = modelBul(opts.OutDir, model, opts.Target);
sonuc.vsmodel = modelDosyasi;
yaz('Model: %s', modelDosyasi);
portlar = [];
if strcmp(opts.Target, 'linuxrt')
    % Windows, NI Linux RT icin derlenmis modeli yukleyemez: portlari MATLAB'den al
    portlar = portBilgisi(model);
    [~, ad, uz] = fileparts(modelDosyasi);
    if isempty(opts.RTModelPath)
        opts.RTModelPath = ['/home/lvuser/natinst/bin/' ad uz];
    end
end

%% 2) LabVIEW'de VI'i uret (VI Scripting)
if isfile(viYolu), delete(viYolu); end
lv = actxserver('LabVIEW.Application');
gen = invoke(lv, 'GetVIReference', uretici);
gen.SetControlValue('Model Dosyasi', modelDosyasi);
gen.SetControlValue('Sablon VI', sablon);
gen.SetControlValue('Hedef VI', viYolu);
if ~isempty(portlar)
    diziYaz(gen, 'Port Girdi Adlari', portlar.girdiAd);
    diziYaz(gen, 'Port Girdi Satir', portlar.girdiSatir);
    diziYaz(gen, 'Port Girdi Sutun', portlar.girdiSutun);
    diziYaz(gen, 'Port Cikti Adlari', portlar.ciktiAd);
    diziYaz(gen, 'Port Cikti Satir', portlar.ciktiSatir);
    diziYaz(gen, 'Port Cikti Sutun', portlar.ciktiSutun);
    gen.SetControlValue('VI icindeki Model Yolu', opts.RTModelPath);
else
    diziYaz(gen, 'Port Girdi Adlari', {});
    gen.SetControlValue('VI icindeki Model Yolu', '');
end
yaz('LabVIEW VI uretiliyor: %s', viYolu);
gen.Run(false);
hataKontrol(gen.GetControlValue('error out'), 'S2LV Generate VI.vi');
sonuc.girdiler = hucre(gen.GetControlValue('Girdi Adlari'));
sonuc.ciktilar = hucre(gen.GetControlValue('Cikti Adlari'));
release(gen);
yaz('Girdiler : %s', strjoin(sonuc.girdiler, ', '));
yaz('Ciktilar : %s', strjoin(sonuc.ciktilar, ', '));

if strcmp(opts.Loop, 'timed')
    tl = invoke(lv, 'GetVIReference', zamanlayici);
    tl.SetControlValue('VI Path', viYolu);
    tl.SetControlValue('Period (ms)', uint32(round(periyotMs)));
    tl.SetControlValue('Priority', int32(opts.Priority));
    tl.Run(false);
    hataKontrol(tl.GetControlValue('error out'), 'S2LV Make Timed Loop.vi');
    release(tl);
    yaz('Adim dongusu Timed Loop yapildi: periyot %d ms, oncelik %d.', ...
        round(periyotMs), opts.Priority);
end

%% 3) cRIO: proje ve kopyalama
if strcmp(opts.Target, 'linuxrt')
    if opts.Project
        sonuc.project = fullfile(opts.OutDir, [model '_cRIO.lvproj']);
        projeYaz(sonuc.project, opts.VIName, opts.TargetName, opts.TargetIP, aracKlasoru);
        yaz('LabVIEW projesi: %s', sonuc.project);
    end
    if opts.Deploy
        modeliKopyala(modelDosyasi, opts.TargetIP, opts.RTModelPath, aracKlasoru, yaz);
    else
        yaz('Modeli cRIO''ya kopyalayin: %s -> %s', modelDosyasi, opts.RTModelPath);
    end
end

%% 4) Istege bagli CSV testi
if ~isempty(opts.InputCSV)
    assert(strcmp(opts.Target, 'windows'), 'slx2vi:csv', ...
        'CSV testi yalnizca Windows hedefinde calisir.');
    if isempty(opts.OutputCSV)
        opts.OutputCSV = fullfile(opts.OutDir, [model '_lv_output.csv']);
    end
    opts.InputCSV = tamYol(opts.InputCSV);
    opts.OutputCSV = tamYol(opts.OutputCSV);
    yaz('Test kosusu: %s -> %s', opts.InputCSV, opts.OutputCSV);
    vi = invoke(lv, 'GetVIReference', viYolu);
    vi.SetControlValue('Girdi CSV (opsiyonel)', opts.InputCSV);
    vi.SetControlValue('Cikti CSV (opsiyonel)', opts.OutputCSV);
    vi.Run(false);
    hataKontrol(vi.GetControlValue('error out'), opts.VIName);
    yaz('%d adim kosuldu.', vi.GetControlValue('Adim'));
    release(vi);
    sonuc.outputCSV = opts.OutputCSV;
end
release(lv);
yaz('Tamam.');
end

% -------------------------------------------------------------------------
function geriAl = ayarla(model, Ts, opts)
% Modelin etkin config set'inin bir kopyasini ekleyip etkinlestirir ve ayarlari
% onun uzerinde yapar; geriAl temizlenince eski set geri gelir, kopya silinir ve
% modelin "degisti" isareti eski haline doner. Model dosyasi hic kaydedilmez.
kirli = get_param(model, 'Dirty');
asil = getActiveConfigSet(model);
cs = copy(asil);
cs.Name = 'S2LV_gecici';
if any(strcmp(getConfigSets(model), cs.Name)), detachConfigSet(model, cs.Name); end
attachConfigSet(model, cs, true);
setActiveConfigSet(model, cs.Name);
geriAl = onCleanup(@() csGeriYukle(model, asil.Name, cs.Name, kirli));
model = cs;   % asagidaki set_param cagrilari kopyaya gider
set_param(model, 'SystemTargetFile', 'veristand.tlc');
if ~isempty(opts.Solver)
    set_param(model, 'SolverType', 'Fixed-step');
    set_param(model, 'Solver', opts.Solver);
elseif strcmp(get_param(model, 'SolverType'), 'Variable-step')
    set_param(model, 'SolverType', 'Fixed-step');
    set_param(model, 'Solver', 'FixedStepAuto');   % surekli durum varsa uygun ode secer
end
set_param(model, 'FixedStep', num2str(Ts, '%.17g'));
if ~isempty(opts.StopTime), set_param(model, 'StopTime', opts.StopTime); end
set_param(model, 'GenCodeOnly', 'off');
set_param(model, 'GenerateReport', 'off');
switch opts.Target
    case 'windows'
        set_param(model, 'ProdHWDeviceType', 'Intel->x86-64 (Windows64)');
        set_param(model, 'Toolchain', ...
            'GCC Compiler for VeriStand Windows targets | gmake makefile (64-bit Windows)');
    case 'linuxrt'
        set_param(model, 'ProdHWDeviceType', 'Intel->x86-64 (Linux 64)');
        set_param(model, 'Toolchain', ...
            'GCC Compiler for VeriStand NI Linux Real-Time targets | gmake makefile (64-bit Windows)');
end
set_param(model, 'ProdLongLongMode', 'on');   % veristand.tlc bunu ister
end

function csGeriYukle(model, asil, gecici, kirli)
if ~bdIsLoaded(model), return; end
try
    setActiveConfigSet(model, asil);
    detachConfigSet(model, gecici);
    set_param(model, 'Dirty', kirli);
catch
end
end

function f = modelBul(klasor, model, hedef)
% Derlemenin urettigi, MIT'in yukleyecegi dosya.
if strcmp(hedef, 'windows')
    adaylar = {[model '.vsmodel'], [model '.dll']};
else
    adaylar = {[model '.so'], ['lib' model '.so'], [model '.vsmodel']};
end
for k = 1:numel(adaylar)
    if isfile(fullfile(klasor, adaylar{k})), f = fullfile(klasor, adaylar{k}); return; end
end
for k = 1:numel(adaylar)
    d = dir(fullfile(klasor, '**', adaylar{k}));
    if ~isempty(d)
        [~, i] = max([d.datenum]);
        f = fullfile(d(i).folder, d(i).name); return;
    end
end
error('slx2vi:vsmodel', '%s icin derlenmis model (%s) %s altinda bulunamadi.', ...
    model, strjoin(adaylar, ', '), klasor);
end

function p = portBilgisi(model)
% Kok seviyedeki Inport/Outport bloklarinin adlari ve derlenmis boyutlari,
% port numarasi sirasiyla (MIT'in indeks sirasi).
feval(model, [], [], [], 'compile');
bitir = onCleanup(@() feval(model, [], [], [], 'term'));
[p.girdiAd, p.girdiSatir, p.girdiSutun] = oku(model, 'Inport', 'Outport');
[p.ciktiAd, p.ciktiSatir, p.ciktiSutun] = oku(model, 'Outport', 'Inport');
end

function [ad, satir, sutun] = oku(model, tip, yon)
b = find_system(model, 'SearchDepth', 1, 'BlockType', tip);
[~, sira] = sort(cellfun(@(x) str2double(get_param(x, 'Port')), b));
b = b(sira);
ad = cell(1, numel(b)); satir = zeros(1, numel(b)); sutun = ones(1, numel(b));
for k = 1:numel(b)
    ad{k} = strrep(get_param(b{k}, 'Name'), newline, ' ');
    d = get_param(b{k}, 'CompiledPortDimensions');
    d = d.(yon);
    if d(1) == 1, satir(k) = d(2); else, satir(k) = d(2); sutun(k) = d(3); end
end
end

function projeYaz(yol, viAdi, hedefAdi, ip, aracKlasoru)
% cRIO (NI Linux RT x64) hedefli asgari LabVIEW projesi. Hedefin altinda uretilen VI ve
% modeli cRIO'ya aktaran S2LV Fetch Model.vi bulunur.
if isempty(ip), ip = '0.0.0.0'; end
fetchURL = projeURL(fileparts(yol), fullfile(aracKlasoru, 'lib', 'S2LV Fetch Model.vi'));
s = [ ...
 '<?xml version=''1.0'' encoding=''UTF-8''?>' newline ...
 '<Project Type="Project" LVVersion="25008000">' newline ...
 '	<Property Name="NI.LV.All.SourceOnly" Type="Bool">true</Property>' newline ...
 '	<Item Name="My Computer" Type="My Computer">' newline ...
 '		<Item Name="Dependencies" Type="Dependencies"/>' newline ...
 '		<Item Name="Build Specifications" Type="Build"/>' newline ...
 '	</Item>' newline ...
 '	<Item Name="' xmlKac(hedefAdi) '" Type="RT CompactRIO">' newline ...
 '		<Property Name="alias.name" Type="Str">' xmlKac(hedefAdi) '</Property>' newline ...
 '		<Property Name="alias.value" Type="Str">' xmlKac(ip) '</Property>' newline ...
 '		<Property Name="CCSymbols" Type="Str">TARGET_TYPE,RT;OS,Linux;CPU,x64;DeviceCode,78E4;</Property>' newline ...
 '		<Property Name="crio.ControllerPID" Type="Str">78E4</Property>' newline ...
 '		<Property Name="host.TargetCPUID" Type="UInt">9</Property>' newline ...
 '		<Property Name="host.TargetOSID" Type="UInt">19</Property>' newline ...
 '		<Property Name="host.TargetUIEnabled" Type="Bool">false</Property>' newline ...
 '		<Property Name="target.RTTarget.VIPath" Type="Path">/home/lvuser/natinst/bin</Property>' newline ...
 '		<Item Name="' xmlKac(viAdi) '" Type="VI" URL="../' xmlKac(viAdi) '"/>' newline ...
 '		<Item Name="S2LV Fetch Model.vi" Type="VI" URL="' xmlKac(fetchURL) '"/>' newline ...
 '		<Item Name="Dependencies" Type="Dependencies"/>' newline ...
 '		<Item Name="Build Specifications" Type="Build"/>' newline ...
 '	</Item>' newline ...
 '</Project>' newline];
dosyaYaz(yol, s);
end

function u = projeURL(projeKlasoru, hedef)
% .lvproj icindeki URL: proje dosyasina gore goreli ("../" = projenin klasoru).
a = strsplit(strrep(projeKlasoru, '/', '\'), '\'); a = a(~cellfun(@isempty, a));
b = strsplit(strrep(hedef, '/', '\'), '\');        b = b(~cellfun(@isempty, b));
if ~strcmpi(a{1}, b{1})                       % farkli surucu: mutlak yol
    u = ['/' strrep(b{1}, ':', '') '/' strjoin(b(2:end), '/')];
    return
end
n = 0;
while n < min(numel(a), numel(b)) && strcmpi(a{n+1}, b{n+1}), n = n + 1; end
u = [repmat('../', 1, numel(a) - n + 1) strjoin(b(n+1:end), '/')];
end

function modeliKopyala(dosya, ip, hedefYol, aracKlasoru, yaz)
% cRIO'da SSH genelde kapali oldugundan model TCP ile aktarilir: bu bilgisayar
% s2lv_serve_file.ps1 ile baglanmayi dener (10 dk), cRIO'da projedeki
% "S2LV Fetch Model.vi" calistirilinca dosyayi alip hedefYol'a yazar.
assert(~isempty(ip), 'slx2vi:ip', 'Kopyalama icin cRIO IP adresi gerekli.');
ps1 = fullfile(aracKlasoru, 's2lv_serve_file.ps1');
log = [dosya '_deploy_log.txt'];
komut = sprintf(['start "slx2vi deploy" /min cmd /c powershell -NoProfile -ExecutionPolicy Bypass ' ...
    '-File "%s" -File "%s" -TargetIP %s -RemotePath "%s" -TimeoutSec 600 ^> "%s" 2^>^&1'], ...
    ps1, dosya, ip, hedefYol, log);
system(komut);
yaz(['Model aktarimi hazir (10 dk bekler). Projede cRIO altindaki "S2LV Fetch Model.vi"yi ' ...
    'calistirin: model %s:%s yoluna yazilir. Sonuc: %s'], ip, hedefYol, log);
end

function diziYaz(vi, ad, deger)
% ActiveX ile LabVIEW 1B dizisi yazar. MATLAB varsayilan olarak 2B SAFEARRAY
% gonderir ve LabVIEW bunu sessizce reddeder: tek boyut + sutun hucre dizisi gerekir.
eski = feature('COM_SafeArraySingleDim');
feature('COM_SafeArraySingleDim', 1);
geriAl = onCleanup(@() feature('COM_SafeArraySingleDim', eski));
if isnumeric(deger), deger = num2cell(double(deger(:))); else, deger = deger(:); end
vi.SetControlValue(ad, deger);
okunan = vi.GetControlValue(ad);
if ~iscell(okunan) && ~isempty(okunan), okunan = num2cell(okunan); end
assert(numel(okunan) == numel(deger), 'slx2vi:activex', ...
    '%s LabVIEW''e yazilamadi (%d eleman beklendi, %d okundu).', ad, numel(deger), numel(okunan));
end

function hataKontrol(e, kaynak)
% e = {status, code, source} (ActiveX'ten gelen hata kumesi)
if iscell(e) && numel(e) >= 3 && logical(e{1})
    if e{2} == 1051
        e{3} = sprintf(['%s\n\nAyni adli bir VI LabVIEW belleginde acik (or. baska bir klasordeki ' ...
            'ayni adli VI veya projesi). Onu kapatin ya da baska bir VI adi secin.'], e{3});
    end
    error('slx2vi:labview', '%s LabVIEW hatasi %d:\n%s', kaynak, e{2}, e{3});
end
end

function dosyaYaz(f, metin)
fid = fopen(f, 'w', 'n', 'UTF-8');
assert(fid > 0, 'slx2vi:write', '%s yazilamadi.', f);
fwrite(fid, metin, 'char'); fclose(fid);
end

function s = xmlKac(s)
s = strrep(strrep(strrep(s, '&', '&amp;'), '<', '&lt;'), '"', '&quot;');
end

function c = hucre(x)
if ischar(x), c = {x}; elseif isstring(x), c = cellstr(x); else, c = reshape(cellstr(x), 1, []); end
end

function y = tamYol(x)
if isempty(x), y = x; return; end
if ~(startsWith(x, filesep) || ~isempty(regexp(x, '^[A-Za-z]:', 'once')) || startsWith(x, '\\'))
    x = fullfile(pwd, x);
end
y = char(java.io.File(x).getCanonicalPath());
end
