@echo off
setlocal
title SurrounDead MP Fix v5.0
echo ==========================================
echo  SurrounDead MP Fix v5.0
echo  Serve para quem HOSPEDA e para quem ENTRA
echo ==========================================
echo.

tasklist /FI "IMAGENAME eq SurrounDead-Win64-Shipping.exe" 2>nul | find /I "SurrounDead-Win64" >nul
if not errorlevel 1 (
    echo Feche o jogo primeiro e rode de novo.
    pause
    exit /b 1
)

set "GAME=%~1"
if defined GAME goto check
if exist "%~dp0SurrounDead\Binaries\Win64\SurrounDead-Win64-Shipping.exe" set "GAME=%~dp0."
if defined GAME goto check
for %%D in ("C:\Program Files (x86)\Steam" "C:\Program Files\Steam" "C:\SteamLibrary" "D:\SteamLibrary" "E:\SteamLibrary" "F:\SteamLibrary" "G:\SteamLibrary" "M:\SteamLibrary") do (
    if exist "%%~D\steamapps\common\SurrounDead\SurrounDead.exe" set "GAME=%%~D\steamapps\common\SurrounDead"
)
if defined GAME goto check
echo Arraste para esta janela a pasta onde fica o SurrounDead.exe e aperte Enter:
set /p "GAME=> "
if not defined GAME goto bad
set "GAME=%GAME:"=%"

:check
set "WIN64=%GAME%\SurrounDead\Binaries\Win64"
set "LOGIC=%GAME%\SurrounDead\Content\Paks\LogicMods"
if not exist "%WIN64%\SurrounDead-Win64-Shipping.exe" goto bad
echo Jogo: "%GAME%"

set "BK=%GAME%\MPFix_backup_%RANDOM%%RANDOM%"
mkdir "%BK%" || goto fail
if exist "%WIN64%\Mods" xcopy /E /I /Y /Q "%WIN64%\Mods" "%BK%\Mods" >nul || goto fail
for %%F in (dwmapi.dll UE4SS.dll UE4SS-settings.ini) do if exist "%WIN64%\%%F" copy /Y "%WIN64%\%%F" "%BK%\" >nul
echo Backup: "%BK%"

rem O .pak antigo tambem cria personagens e briga com a v5: sai do jogo e fica no backup.
if exist "%LOGIC%\MPSpawnFix_P.pak" move /Y "%LOGIC%\MPSpawnFix_P.pak" "%BK%\" >nul || goto fail

copy /Y "%~dp0dwmapi.dll" "%WIN64%\" >nul || goto fail
copy /Y "%~dp0UE4SS.dll" "%WIN64%\" >nul || goto fail
copy /Y "%~dp0UE4SS-settings.ini" "%WIN64%\" >nul || goto fail
xcopy /E /I /Y /Q "%~dp0Mods" "%WIN64%\Mods" >nul || goto fail

echo.
echo Instalado!
echo.
echo Vai ENTRAR na partida de um amigo? Digite o IP dele.
echo Vai HOSPEDAR? So aperte Enter.
set "IP="
set /p "IP=IP do host: "
if defined IP call :saveip
echo.
echo HOSPEDAR: no menu do jogo aperte F8
echo ENTRAR:   no menu do jogo aperte F9
echo F6 = tentar de novo se alguem ficar sem personagem
pause
exit /b 0

:saveip
echo %IP%| find ":" >nul || set "IP=%IP%:7777"
>"%WIN64%\Mods\SurrounDeadMPMenu\join_ip.txt" echo %IP%
echo IP salvo: %IP%
exit /b 0

:bad
echo.
echo Nao achei o jogo nessa pasta. Precisa ser a pasta que tem o SurrounDead.exe.
pause
exit /b 1

:fail
echo.
echo ERRO ao copiar arquivos. Feche o jogo e confira se a pasta nao esta protegida.
pause
exit /b 1
