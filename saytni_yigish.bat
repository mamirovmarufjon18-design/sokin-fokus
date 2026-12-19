@echo off
setlocal enabledelayedexpansion
cd /d "%~dp0"
title Sokin Fokus - Saytni Yig'ish

set "SUPABASE_URL="
set "SUPABASE_ANON_KEY="
set "SITE_URL=https://sokin-fokus.netlify.app"

if exist "supabase.env" (
  for /f "usebackq tokens=1,* delims==" %%A in ("supabase.env") do (
    set "K=%%A"
    set "V=%%B"
    if /i "!K!"=="SUPABASE_URL" set "SUPABASE_URL=!V!"
    if /i "!K!"=="SUPABASE_ANON_KEY" set "SUPABASE_ANON_KEY=!V!"
    if /i "!K!"=="SITE_URL" set "SITE_URL=!V!"
  )
)

echo SEO fayllari yangilanmoqda (%SITE_URL%)...
powershell -NoProfile -Command "$u = '%SITE_URL%'.TrimEnd('/'); Set-Content -Path 'web\robots.txt' -Value \"User-agent: *`r`nAllow: /`r`nSitemap: $u/sitemap.xml\"; Set-Content -Path 'web\sitemap.xml' -Value \"<?xml version=`\"1.0`\" encoding=`\"UTF-8`\"?>`r`n<urlset xmlns=`\"http://www.sitemaps.org/schemas/sitemap/0.9`\">`r`n  <url>`r`n    <loc>$u/</loc>`r`n    <changefreq>weekly</changefreq>`r`n    <priority>1.0</priority>`r`n  </url>`r`n</urlset>\""

if not "%SUPABASE_URL%"=="" if not "%SUPABASE_ANON_KEY%"=="" (
  echo Supabase kalitlari bilan Sokin Fokus sayti yig'ilmoqda...
  call "C:\Users\qwerty\flutter\bin\flutter.bat" build web --dart-define=SUPABASE_URL=%SUPABASE_URL% --dart-define=SUPABASE_ANON_KEY=%SUPABASE_ANON_KEY%
  goto :after_build
)

echo ESLATMA: supabase.env topilmadi. Sayt hozircha mahalliy rejimda yig'ilmoqda...
call "C:\Users\qwerty\flutter\bin\flutter.bat" build web

:after_build
if errorlevel 1 (
  echo Xatolik yuz berdi!
  pause
  exit /b 1
)

echo.
echo TAYYOR! build\web papkasi ochilmoqda — uni https://app.netlify.com/drop sahifasiga tashlang!
explorer.exe "%~dp0build\web"
pause
