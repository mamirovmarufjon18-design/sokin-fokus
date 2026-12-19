@echo off
cd /d "%~dp0"
title Sokin Fokus - Lokal Server (5050)
echo Sokin Fokus sayti ishga tushirilmoqda: http://localhost:5050
start "" "http://localhost:5050"
"C:\Users\qwerty\flutter\bin\dart.bat" run tool/local_server.dart 5050
pause
