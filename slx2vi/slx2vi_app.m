function app = slx2vi_app()
%SLX2VI_APP  Simulink -> LabVIEW (Model Interface Toolkit) uygulamasi.
%
%   slx2vi_app   arayuzu acar.
%
%   1) Simulink modelini secin, hedefi ve ayarlari yapin.
%   2) (Istege bagli) "I/O Analiz Et": girdi/cikti adlari ve boyutlari.
%   3) "Derle + VI Uret": model veristand.tlc ile derlenir (.vsmodel / .so), modele ozel
%      LabVIEW VI'i uretilir. cRIO hedefinde adim dongusu Timed Loop olur, cRIO hedefli
%      bir LabVIEW projesi yazilir ve istenirse model TCP ile cRIO'ya aktarilir.
%
%   Isi slx2vi.m yapar; bu dosya yalnizca arayuzdur.

arac = fileparts(mfilename('fullpath'));
addpath(arac);

T = struct( ...
    'Name',   {'CompactRIO cRIO-9045 (NI Linux RT x64)', 'Windows - LabVIEW Desktop (x64)', ...
               'Diger NI Linux RT x64 (cRIO/PXI/sbRIO)'}, ...
    'Id',     {'crio9045', 'windows', 'linuxrt64'}, ...
    'Target', {'linuxrt', 'windows', 'linuxrt'}, ...
    'Info',   {['Derleyici: NI Linux RT GCC (D:\build\...). Cikti: .so. Dongu: Timed Loop. ' ...
                'cRIO-9045 hedefli LabVIEW projesi yazilir.'], ...
               'Derleyici: MinGW-w64 GCC. Cikti: .vsmodel/.dll. Dongu: While (CSV testi yapilabilir).', ...
               ['Derleyici: NI Linux RT GCC. Cikti: .so. Dongu: Timed Loop. Proje cRIO-9045 ' ...
                'ayarlariyla yazilir; baska bir hedefte VI''i kendi projenize ekleyin.']});
S = struct('io', [], 'sonuc', []);

fig = uifigure('Name', 'slx2vi - Simulink -> LabVIEW (Model Interface Toolkit)', ...
    'Position', [60 60 1240 760]);
g = uigridlayout(fig, [1 2], 'ColumnWidth', {420, '1x'});

%% --- sol panel: ayarlar
L = uigridlayout(g, [26 3], 'RowHeight', repmat({'fit'}, 1, 26), ...
    'ColumnWidth', {125, '1x', 75}, 'Scrollable', 'on', 'RowSpacing', 6);
L.Layout.Row = 1; L.Layout.Column = 1;

ttl = uilabel(L, 'Text', 'Simulink -> LabVIEW (MIT)', 'FontSize', 16, 'FontWeight', 'bold');
ttl.Layout.Column = [1 3];

uilabel(L, 'Text', 'Simulink modeli:');
edModel = uieditfield(L, 'text', 'Placeholder', 'model.slx');
uibutton(L, 'Text', 'Gozat...', 'ButtonPushedFcn', @onBrowseModel);

uilabel(L, 'Text', 'Hedef (target):');
ddTarget = uidropdown(L, 'Items', {T.Name}, 'ItemsData', 1:numel(T), 'Value', 1, ...
    'ValueChangedFcn', @onTargetChanged);
ddTarget.Layout.Column = [2 3];
lblTc = uilabel(L, 'Text', '', 'WordWrap', 'on', 'FontColor', [0.35 0.35 0.35], 'FontSize', 10);
lblTc.Layout.Column = [1 3];

hdr(L, 'Simulasyon');
uilabel(L, 'Text', 'Solver (sabit adim):');
ddSolver = uidropdown(L, 'Items', {'(modelinki / otomatik)', 'ode4', 'ode1', 'ode2', 'ode3', ...
    'ode5', 'ode8', 'ode14x', 'ode1be', 'FixedStepDiscrete'}, 'Value', '(modelinki / otomatik)');
ddSolver.Layout.Column = [2 3];
uilabel(L, 'Text', 'Adim boyutu Ts (s):');
edStep = uieditfield(L, 'text', 'Value', '0.001');
edStep.Layout.Column = [2 3];
uilabel(L, 'Text', 'Bitis zamani (s):');
edStop = uieditfield(L, 'text', 'Value', 'inf', 'Tooltip', 'inf = surekli calisir');
edStop.Layout.Column = [2 3];

hdr(L, 'LabVIEW');
uilabel(L, 'Text', 'Dongu tipi:');
ddLoop = uidropdown(L, 'Items', {'Otomatik (cRIO: Timed Loop)', 'While Loop', 'Timed Loop'}, ...
    'ItemsData', {'auto', 'while', 'timed'}, 'Value', 'auto', 'ValueChangedFcn', @onTargetChanged);
ddLoop.Layout.Column = [2 3];
uilabel(L, 'Text', 'Timed Loop onceligi:');
edPrio = uieditfield(L, 'numeric', 'Value', 100, 'Limits', [1 65535], 'RoundFractionalValues', 'on');
edPrio.Layout.Column = [2 3];
uilabel(L, 'Text', 'Cikti klasoru:');
edOut = uieditfield(L, 'text', 'Value', '');
uibutton(L, 'Text', 'Gozat...', 'ButtonPushedFcn', @onBrowseOut);
uilabel(L, 'Text', 'VI adi:');
edVI = uieditfield(L, 'text', 'Placeholder', '<model>_lv.vi  (cRIO: <model>_rt.vi)');
edVI.Layout.Column = [2 3];
cbOver = uicheckbox(L, 'Text', 'Var olan VI''in uzerine yaz', 'Value', false);
cbOver.Layout.Column = [1 3];

hdr(L, 'cRIO');
uilabel(L, 'Text', 'cRIO IP adresi:');
edIP = uieditfield(L, 'text', 'Value', '169.254.55.209');
edIP.Layout.Column = [2 3];
uilabel(L, 'Text', 'Projedeki hedef adi:');
edTName = uieditfield(L, 'text', 'Value', 'NI-cRIO-9045');
edTName.Layout.Column = [2 3];
cbProj = uicheckbox(L, 'Text', 'cRIO hedefli LabVIEW projesi (.lvproj) olustur', 'Value', true);
cbProj.Layout.Column = [1 3];
cbDeploy = uicheckbox(L, 'Text', 'Modeli cRIO''ya aktar (TCP, S2LV Fetch Model.vi ile)', 'Value', true);
cbDeploy.Layout.Column = [1 3];

hdr(L, 'Test (yalnizca Windows + While)');
uilabel(L, 'Text', 'Girdi CSV (ops.):');
edCSV = uieditfield(L, 'text', 'Placeholder', 'bos = test yok');
uibutton(L, 'Text', 'Gozat...', 'ButtonPushedFcn', @onBrowseCSV);

btnAnalyze = uibutton(L, 'Text', '1) I/O Analiz Et', 'FontWeight', 'bold', ...
    'ButtonPushedFcn', @onAnalyze);
btnAnalyze.Layout.Column = [1 3];
btnBuild = uibutton(L, 'Text', '2) Derle + LabVIEW VI Uret', 'FontWeight', 'bold', ...
    'FontSize', 14, 'BackgroundColor', [0.85 0.95 0.85], 'ButtonPushedFcn', @onBuild);
btnBuild.Layout.Column = [1 3];
B = uigridlayout(L, [1 3], 'Padding', [0 0 0 0], 'ColumnSpacing', 6);
B.Layout.Column = [1 3];
btnOpenVI = uibutton(B, 'Text', 'VI''i ac', 'Enable', 'off', 'ButtonPushedFcn', @onOpenVI);
btnOpenProj = uibutton(B, 'Text', 'Projeyi ac', 'Enable', 'off', 'ButtonPushedFcn', @onOpenProj);
btnOpenDir = uibutton(B, 'Text', 'Klasoru ac', 'Enable', 'off', ...
    'ButtonPushedFcn', @(~,~) winopen(fileparts(S.sonuc.vi)));

%% --- sag panel: I/O semasi, tablo, log
R = uigridlayout(g, [3 1], 'RowHeight', {'1.4x', '0.9x', '1x'});
R.Layout.Row = 1; R.Layout.Column = 2;
ax = uiaxes(R); axis(ax, 'off');
title(ax, 'Girdi Sinyalleri  -->  [Model]  -->  Cikti Sinyalleri');
tbl = uitable(R, 'ColumnName', {'Yon', '#', 'Isim', 'Boyut', 'Veri tipi'}, ...
    'ColumnWidth', {60, 40, 'auto', 90, 100});
txtLog = uitextarea(R, 'Editable', 'off', 'FontName', 'Consolas', 'FontSize', 10);

onTargetChanged();
logMsg('Hazir. Bir Simulink modeli secin, ayarlari yapin ve "Derle + LabVIEW VI Uret"e basin.');
app = struct('Figure', fig);

%% ================================================================ callbacks
    function onBrowseModel(~, ~)
        [f, p] = uigetfile({'*.slx;*.mdl', 'Simulink modelleri'}, 'Simulink modeli sec');
        figure(fig);
        if isequal(f, 0), return; end
        edModel.Value = fullfile(p, f);
        S.io = []; cla(ax); tbl.Data = {};
        varsayilanKlasor();
        logMsg(['Model secildi: ' edModel.Value]);
    end

    function onBrowseOut(~, ~)
        p0 = edOut.Value; if ~isfolder(p0), p0 = pwd; end
        p = uigetdir(p0, 'Cikti klasoru sec');
        figure(fig);
        if ~isequal(p, 0), edOut.Value = p; end
    end

    function onBrowseCSV(~, ~)
        [f, p] = uigetfile({'*.csv;*.txt', 'CSV'}, 'Girdi CSV sec');
        figure(fig);
        if ~isequal(f, 0), edCSV.Value = fullfile(p, f); end
    end

    function onTargetChanged(~, ~)
        t = T(ddTarget.Value);
        lblTc.Text = t.Info;
        rt = strcmp(t.Target, 'linuxrt');
        set([edIP edTName cbProj cbDeploy], 'Enable', onoff(rt));
        timed = strcmp(ddLoop.Value, 'timed') || (strcmp(ddLoop.Value, 'auto') && rt);
        edPrio.Enable = onoff(timed);
        edCSV.Enable = onoff(~rt && ~timed);
        varsayilanKlasor();
    end

    function onAnalyze(~, ~)
        if ~modelVar(), return; end
        d = uiprogressdlg(fig, 'Title', 'I/O analizi', 'Message', 'Model derleniyor (compile)...', ...
            'Indeterminate', 'on');
        try
            S.io = analizEt(edModel.Value);
            close(d);
            ciz(ax, S.io);
            tbl.Data = satirlar(S.io);
            logMsg(sprintf('I/O analizi: %d girdi, %d cikti.', numel(S.io.in), numel(S.io.out)));
        catch e
            close(d);
            logMsg(['HATA: ' e.message]);
            uialert(fig, e.message, 'I/O analizi basarisiz');
        end
    end

    function onBuild(~, ~)
        if ~modelVar(), return; end
        t = T(ddTarget.Value);
        Ts = str2double(strtrim(edStep.Value));
        if ~(isfinite(Ts) && Ts > 0)
            uialert(fig, 'Adim boyutu pozitif bir sayi olmali (or. 0.001).', 'Gecersiz adim'); return;
        end
        stopVal = str2double(strtrim(edStop.Value));
        if isnan(stopVal) || stopVal <= 0
            uialert(fig, 'Bitis zamani pozitif bir sayi veya inf olmali.', 'Gecersiz bitis zamani'); return;
        end
        [ok, uyari] = ortamKontrol(t.Target);
        if ~ok
            uialert(fig, uyari, 'Ortam eksik'); logMsg(['HATA: ' uyari]); return;
        end
        loop = ddLoop.Value;
        if strcmp(loop, 'auto')
            if strcmp(t.Target, 'linuxrt'), loop = 'timed'; else, loop = 'while'; end
        end
        if strcmp(loop, 'timed')
            pms = Ts * 1000;
            if pms < 1 || abs(pms - round(pms)) > 1e-9
                uialert(fig, ['Timed Loop 1 kHz saatle calisir: Ts 1 ms''nin tam kati olmali. ' ...
                    'Daha kucuk adim icin dongu tipini While secin.'], 'Gecersiz adim'); return;
            end
        end
        solver = ddSolver.Value;
        if startsWith(solver, '('), solver = ''; end
        [~, mdl] = fileparts(edModel.Value);
        outDir = strtrim(edOut.Value);
        if isempty(outDir), varsayilanKlasor(); outDir = edOut.Value; end
        viAdi = strtrim(edVI.Value);
        if isempty(viAdi)
            if strcmp(t.Target, 'linuxrt'), viAdi = [mdl '_rt.vi']; else, viAdi = [mdl '_lv.vi']; end
        end
        csv = '';
        if strcmp(edCSV.Enable, 'on'), csv = strtrim(edCSV.Value); end

        q = sprintf([ ...
            'Model        : %s\nHedef        : %s\nSolver       : %s\nAdim (Ts)    : %g s\n' ...
            'Bitis zamani : %s s\nDongu        : %s%s\nCikti klasoru: %s\nVI           : %s\n%s%s\n' ...
            'Model dosyasi degistirilmez (ayarlar yalnizca bellekte).\n\nDevam edilsin mi?'], ...
            mdl, t.Name, ddSolver.Value, Ts, strtrim(edStop.Value), dongusuAdi(loop), ...
            ternary(strcmp(loop, 'timed'), sprintf(' (oncelik %d)', edPrio.Value), ''), ...
            outDir, viAdi, ...
            ternary(strcmp(t.Target, 'linuxrt'), sprintf('cRIO         : %s (%s)%s%s\n', ...
                edTName.Value, edIP.Value, ternary(cbProj.Value, ', proje', ''), ...
                ternary(cbDeploy.Value, ', modeli TCP ile aktar', '')), ''), ...
            ternary(isempty(csv), '', sprintf('Test CSV     : %s\n', csv)));
        if ~isempty(uyari), q = [uyari newline newline q]; end
        if isappdata(fig, 'S2LV_AutoConfirm'), sec = 'Derle + Uret'; else
        sec = uiconfirm(fig, q, 'Derleme onayi', 'Options', {'Derle + Uret', 'Iptal'}, ...
            'DefaultOption', 1, 'CancelOption', 2, 'Icon', 'question');
        end
        if ~strcmp(sec, 'Derle + Uret'), logMsg('Iptal edildi.'); return; end

        if isfile(fullfile(outDir, viAdi)) && ~cbOver.Value
            sec = uiconfirm(fig, sprintf('%s zaten var. Uzerine yazilsin mi?', fullfile(outDir, viAdi)), ...
                'VI var', 'Options', {'Uzerine yaz', 'Iptal'}, 'DefaultOption', 2, 'CancelOption', 2, ...
                'Icon', 'warning');
            if ~strcmp(sec, 'Uzerine yaz'), logMsg('Iptal edildi (VI zaten var).'); return; end
            over = true;
        else
            over = cbOver.Value;
        end

        d = uiprogressdlg(fig, 'Title', 'slx2vi', 'Indeterminate', 'on', ...
            'Message', sprintf('%s: derleniyor ve VI uretiliyor... (birkac dakika surebilir)', t.Name));
        btnBuild.Enable = 'off';
        geri = onCleanup(@() set(btnBuild, 'Enable', 'on'));
        try
            args = {'OutDir', outDir, 'VIName', viAdi, 'Target', t.Target, 'Solver', solver, ...
                'StopTime', strtrim(edStop.Value), 'Loop', loop, 'Priority', edPrio.Value, ...
                'Overwrite', over, 'Project', cbProj.Value, 'TargetIP', strtrim(edIP.Value), ...
                'TargetName', strtrim(edTName.Value), 'Deploy', cbDeploy.Value, ...
                'InputCSV', csv, 'Log', @(m) logMsg(m, d)};
            t0 = tic;
            r = slx2vi(edModel.Value, Ts, args{:});
            close(d);
            S.sonuc = r;
            btnOpenVI.Enable = 'on'; btnOpenDir.Enable = 'on';
            btnOpenProj.Enable = onoff(~isempty(r.project));
            if isempty(S.io) || ~strcmp(S.io.model, mdl)
                try
                    S.io = struct('model', mdl, 'in', {r.girdiler}, 'out', {r.ciktilar}, 'detay', false);
                    ciz(ax, S.io); tbl.Data = satirlar(S.io);
                catch
                end
            end
            mesaj = sprintf('Tamam (%.0f s).\n\nVI: %s\nModel: %s', toc(t0), r.vi, r.vsmodel);
            if ~isempty(r.project), mesaj = sprintf('%s\nProje: %s', mesaj, r.project); end
            if ~isempty(r.outputCSV), mesaj = sprintf('%s\nTest ciktisi: %s', mesaj, r.outputCSV); end
            if strcmp(t.Target, 'linuxrt') && ~cbDeploy.Value
                mesaj = sprintf('%s\n\nModeli cRIO''da /home/lvuser/natinst/bin/ altina kopyalayin.', mesaj);
            elseif strcmp(t.Target, 'linuxrt')
                mesaj = sprintf(['%s\n\nSonraki adimlar (10 dk icinde):\n1) Projeyi acin.\n' ...
                    '2) cRIO altindaki "S2LV Fetch Model.vi"yi calistirin (model cRIO''ya aktarilir).\n' ...
                    '3) %s''i calistirin.'], mesaj, viAdi);
            end
            logMsg(strrep(mesaj, newline, ' | '));
            if ~isappdata(fig, 'S2LV_AutoConfirm'), uialert(fig, mesaj, 'Basarili', 'Icon', 'success'); end
        catch e
            close(d);
            logMsg(['HATA: ' e.message]);
            uialert(fig, e.message, 'slx2vi basarisiz');
        end
    end

    function onOpenVI(~, ~)
        try
            lv = actxserver('LabVIEW.Application');
            vi = invoke(lv, 'GetVIReference', S.sonuc.vi);
            vi.FPWinOpen = true;
            release(vi); release(lv);
        catch e
            logMsg(['VI acilamadi: ' e.message]);
        end
    end

    function onOpenProj(~, ~)
        try
            winopen(S.sonuc.project);
        catch e
            logMsg(['Proje acilamadi: ' e.message]);
        end
    end

%% ================================================================ helpers
    function logMsg(m, d)
        satir = sprintf('[%s] %s', char(datetime('now', 'Format', 'HH:mm:ss')), m);
        txtLog.Value = [txtLog.Value; splitlines(string(satir))];
        scroll(txtLog, 'bottom');
        if nargin > 1 && isvalid(d), d.Message = strrep(m, '[slx2vi] ', ''); end
        drawnow limitrate;
    end

    function ok = modelVar()
        ok = isfile(strtrim(edModel.Value));
        if ~ok, uialert(fig, 'Once gecerli bir Simulink modeli (.slx) secin.', 'Model yok'); end
    end

    function varsayilanKlasor()
        if isempty(strtrim(edModel.Value)), return; end
        [p, mdl] = fileparts(edModel.Value);
        edOut.Value = fullfile(p, sprintf('S2LV_%s_%s', mdl, T(ddTarget.Value).Id));
    end
end

% ===================================================================== yerel
function hdr(L, metin)
h = uilabel(L, 'Text', metin, 'FontWeight', 'bold', 'FontColor', [0.15 0.3 0.6]);
h.Layout.Column = [1 3];
end

function s = onoff(b)
if b, s = 'on'; else, s = 'off'; end
end

function s = ternary(c, a, b)
if c, s = a; else, s = b; end
end

function s = dongusuAdi(l)
if strcmp(l, 'timed'), s = 'Timed Loop'; else, s = 'While Loop'; end
end

function [ok, msg] = ortamKontrol(hedef)
ok = true; msg = {};
if isempty(which('veristand.tlc'))
    ok = false;
    msg{end+1} = ['veristand.tlc bulunamadi: MATLAB Add-On Explorer''dan ' ...
        '"VeriStand Model Generation Support" eklentisini kurun.'];
end
if strcmp(hedef, 'windows') && isempty(getenv('MW_MINGW64_LOC'))
    ok = false;
    msg{end+1} = '"MATLAB Support for MinGW-w64 C/C++ Compiler" kurulu degil.';
end
if strcmp(hedef, 'linuxrt') && isempty(dir('C:\build\*\x64\sysroots')) && isempty(dir('D:\build\*\x64\sysroots'))
    msg{end+1} = ['UYARI: NI Linux RT GCC capraz derleyicisi bulunamadi ' ...
        '("GNU C & C++ Compile Tools x64"). Derleme basarisiz olabilir.'];
end
msg = strjoin(msg, newline);
end

function io = analizEt(slx)
[~, mdl] = fileparts(slx);
yuklu = bdIsLoaded(mdl);
load_system(slx);
if ~yuklu, kapat = onCleanup(@() close_system(mdl, 0)); end
feval(mdl, [], [], [], 'compile');
bitir = onCleanup(@() feval(mdl, [], [], [], 'term'));
io.model = mdl;
io.in = portlar(mdl, 'Inport');
io.out = portlar(mdl, 'Outport');
io.detay = true;
clear bitir
end

function p = portlar(mdl, tip)
b = find_system(mdl, 'SearchDepth', 1, 'BlockType', tip);
[~, k] = sort(cellfun(@(x) str2double(get_param(x, 'Port')), b));
b = b(k);
p = struct('ad', {}, 'boyut', {}, 'tip', {});
for i = 1:numel(b)
    ph = get_param(b{i}, 'PortHandles');
    if strcmp(tip, 'Inport'), h = ph.Outport(1); else, h = ph.Inport(1); end
    d = get_param(h, 'CompiledPortDimensions');
    if d(1) == 1, bs = sprintf('%dx1', d(2)); else, bs = strjoin(string(d(2:end)), 'x'); end
    p(i).ad = strrep(get_param(b{i}, 'Name'), newline, ' ');
    p(i).boyut = char(bs);
    p(i).tip = get_param(h, 'CompiledPortDataType');
end
end

function rows = satirlar(io)
rows = cell(0, 5);
yon = {'Girdi', 'Cikti'}; listeler = {io.in, io.out};
for j = 1:2
    l = listeler{j};
    for i = 1:numel(l)
        if io.detay
            rows(end+1, :) = {yon{j}, i, l(i).ad, l(i).boyut, l(i).tip}; %#ok<AGROW>
        else
            rows(end+1, :) = {yon{j}, i, l{i}, '', ''}; %#ok<AGROW>
        end
    end
end
end

function ciz(ax, io)
cla(ax); hold(ax, 'on'); axis(ax, 'off');
nIn = numel(io.in); nOut = numel(io.out); n = max([nIn nOut 1]);
ylim(ax, [0 n+1]); xlim(ax, [0 10]);
rectangle(ax, 'Position', [3.6 0.4 2.8 n+0.2], 'Curvature', 0.06, ...
    'FaceColor', [0.90 0.94 1.00], 'EdgeColor', [0.15 0.30 0.65], 'LineWidth', 2);
text(ax, 5, (n+1)/2, io.model, 'HorizontalAlignment', 'center', 'FontWeight', 'bold', ...
    'FontSize', 12, 'Interpreter', 'none');
taraf(ax, io.in, n, true, io.detay);
taraf(ax, io.out, n, false, io.detay);
title(ax, sprintf('Girdi Sinyalleri (%d)  -->  Model  -->  Cikti Sinyalleri (%d)', nIn, nOut));
hold(ax, 'off');
end

function taraf(ax, l, n, giris, detay)
m = numel(l); if m == 0, return; end
ys = linspace(n, 1, m); if m == 1, ys = (n+1)/2; end
for i = 1:m
    if detay, e = sprintf('%s [%s]', l(i).ad, l(i).boyut); else, e = l{i}; end
    if giris
        plot(ax, [2.4 3.6], ys([i i]), '-', 'Color', [0.1 0.5 0.1], 'LineWidth', 1.6);
        text(ax, 2.35, ys(i), e, 'HorizontalAlignment', 'right', 'Interpreter', 'none');
    else
        plot(ax, [6.4 7.6], ys([i i]), '-', 'Color', [0.7 0.25 0.05], 'LineWidth', 1.6);
        text(ax, 7.65, ys(i), e, 'HorizontalAlignment', 'left', 'Interpreter', 'none');
    end
end
end
