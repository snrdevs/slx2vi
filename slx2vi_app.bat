@echo off
rem slx2vi uygulamasini (GUI) acar. Cift tiklayin.
set NoDefaultCurrentDirectoryInExePath=
start "" matlab -nosplash -sd "%~dp0" -r "slx2vi_app"
