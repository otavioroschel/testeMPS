@echo off
setlocal
title SurrounDead MP Fix
set "AUTO="
if /I "%~1"=="/auto" set "AUTO=1"
set "HERE=%~dp0"
set "SAVED=%HERE%pasta_do_jogo.txt"

echo ==========================================
echo  SurrounDead MP Fix - instalador
echo ==========================================

tasklist /FI "IMAGENAME eq SurrounDead-Win64-Shipping.exe" 2>nul | find /I "SurrounDead-Win64" >nul
if not errorlevel 1 goto running

set "GAME="
if exist "%SAVED%" for /f "usebackq delims=" %%L in ("%SAVED%") do set "GAME=%%L"
if not defined GAME goto detect
if exist "%GAME%\SurrounDead\Binaries\Win64\SurrounDead-Win64-Shipping.exe" goto found
set "GAME="

:detect
for %%D in ("C:\Program Files (x86)\Steam" "C:\Program Files\Steam" "C:\SteamLibrary" "D:\SteamLibrary" "E:\SteamLibrary" "F:\SteamLibrary" "G:\SteamLibrary" "M:\SteamLibrary") do if exist "%%~D\steamapps\common\SurrounDead\SurrounDead.exe" set "GAME=%%~D\steamapps\common\SurrounDead"
if defined GAME goto found
echo.
echo Arraste para esta janela a pasta que tem o SurrounDead.exe e aperte Enter:
set /p "GAME=> "
if not defined GAME goto bad
set "GAME=%GAME:"=%"

:found
if not exist "%HERE%Mods\mods.txt" goto incomplete
set "WIN64=%GAME%\SurrounDead\Binaries\Win64"
set "LOGIC=%GAME%\SurrounDead\Content\Paks\LogicMods"
set "MENU=%WIN64%\Mods\SurrounDeadMPMenu"
if not exist "%WIN64%\SurrounDead-Win64-Shipping.exe" goto bad
echo Jogo: "%GAME%"

rem Backup da versao anterior (so a ultima) e do IP salvo
set "BK=%GAME%\MPFix_backup_ultimo"
if not exist "%BK%" mkdir "%BK%"
if exist "%WIN64%\Mods" xcopy /E /I /Y /Q "%WIN64%\Mods" "%BK%\Mods" >nul
for %%F in (dwmapi.dll UE4SS.dll UE4SS-settings.ini) do if exist "%WIN64%\%%F" copy /Y "%WIN64%\%%F" "%BK%\" >nul
if exist "%BK%\ip" rmdir /S /Q "%BK%\ip"
mkdir "%BK%\ip"
if exist "%MENU%\join_ip.txt" copy /Y "%MENU%\join_ip.txt" "%BK%\ip\" >nul
if exist "%MENU%\host_map.txt" copy /Y "%MENU%\host_map.txt" "%BK%\ip\" >nul

rem O .pak antigo tambem cria personagens e briga com este mod: vai para o backup
if exist "%LOGIC%\MPSpawnFix_P.pak" move /Y "%LOGIC%\MPSpawnFix_P.pak" "%BK%\" >nul

copy /Y "%HERE%dwmapi.dll" "%WIN64%\" >nul
if errorlevel 1 goto fail
copy /Y "%HERE%UE4SS.dll" "%WIN64%\" >nul
if errorlevel 1 goto fail
copy /Y "%HERE%UE4SS-settings.ini" "%WIN64%\" >nul
if errorlevel 1 goto fail
xcopy /E /I /Y /Q "%HERE%Mods" "%WIN64%\Mods" >nul
if errorlevel 1 goto fail
if exist "%BK%\ip\join_ip.txt" copy /Y "%BK%\ip\join_ip.txt" "%MENU%\" >nul
if exist "%BK%\ip\host_map.txt" copy /Y "%BK%\ip\host_map.txt" "%MENU%\" >nul
rem Confere se os mods chegaram mesmo na pasta do jogo
if not exist "%WIN64%\Mods\mods.txt" goto fail
if not exist "%WIN64%\Mods\MPFix\Scripts\main.lua" goto fail
if not exist "%MENU%\Scripts\main.lua" goto fail
>"%SAVED%" echo %GAME%

echo.
echo INSTALADO!
if defined AUTO goto done
echo.
echo Vai ENTRAR na partida de um amigo? Digite o IP do host.
echo Vai HOSPEDAR, ou quer manter o IP ja salvo? So aperte Enter.
set "IP="
set /p "IP=IP do host: "
if not defined IP goto done
echo %IP%| find ":" >nul
if errorlevel 1 set "IP=%IP%:7777"
>"%MENU%\join_ip.txt" echo %IP%
echo IP salvo: %IP%

:done
echo.
echo No menu do jogo: F8 = hospedar   F9 = entrar   F6 = tentar de novo
if not defined AUTO pause
exit /b 0

:running
echo.
echo O jogo esta aberto. Feche e rode de novo.
if not defined AUTO pause
exit /b 1

:incomplete
echo.
echo Falta a pasta Mods ao lado deste instalador. Extraia o zip inteiro ou rode o PRIMEIRA-VEZ.bat.
pause
exit /b 1

:bad
echo.
echo Nao achei o jogo. Precisa ser a pasta que tem o SurrounDead.exe.
pause
exit /b 1

:fail
echo.
echo ERRO ao copiar. Feche o jogo e confira se a pasta nao esta protegida.
pause
exit /b 1
