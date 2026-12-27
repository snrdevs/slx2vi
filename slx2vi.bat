@echo off
rem slx2vi - Simulink modelinden LabVIEW VI uretir (Claude gerekmez).
rem Kullanim:  slx2vi model.slx 0.001 [ek MATLAB secenekleri]
rem Ornek:     slx2vi D:\proje\model.slx 0.001 "'Overwrite',true"
rem            slx2vi model.slx 0.001 "'InputCSV','girdi.csv','OutputCSV','cikti.csv'"
if "%~2"=="" (
  echo Kullanim: slx2vi model.slx Ts [ek secenekler]
  echo   ornek : slx2vi mskf_sarici.slx 0.001
  exit /b 1
)
set "S2LV_DIR=%~dp0"
set "S2LV_MODEL=%~f1"
set "S2LV_EXTRA="
rem Bazi ortamlarda bu degisken MATLAB derlemesinin .bat dosyasini bulmasini engeller
set "NoDefaultCurrentDirectoryInExePath="
if not "%~3"=="" set "S2LV_EXTRA=, %~3"
matlab -batch "addpath(getenv('S2LV_DIR')); slx2vi(getenv('S2LV_MODEL'), %~2%S2LV_EXTRA%);"
exit /b %ERRORLEVEL%
