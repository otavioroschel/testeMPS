@echo off
setlocal
rem Uso: instalar.bat            (pergunta tudo)
rem      instalar.bat /auto DIR  (chamado pelo atualizar.bat; DIR = de onde ele foi aberto)
set "AUTO="
if /I "%~1"=="/auto" set "AUTO=1"
set "HERE=%~dp0"
set "EXE=SurrounDead\Binaries\Win64\SurrounDead-Win64-Shipping.exe"
set "SAVED=%HERE%pasta_do_jogo.txt"
if not exist "%HERE%Mods\mods.txt" goto incomplete

tasklist /FI "IMAGENAME eq SurrounDead-Win64-Shipping.exe" 2>nul | find /I "SurrounDead-Win64" >nul
if not errorlevel 1 goto running

rem ---- acha o jogo ----
set "GAME="
if exist "%SAVED%" for /f "usebackq delims=" %%L in ("%SAVED%") do set "GAME=%%L"
if defined GAME if exist "%GAME%\%EXE%" goto found
set "GAME="
rem aberto de dentro da pasta do jogo?
if exist "%~2SurrounDead-Win64-Shipping.exe" for %%P in ("%~2..\..\..") do set "GAME=%%~fP"
if defined GAME goto found
if exist "%~2%EXE%" for %%P in ("%~2.") do set "GAME=%%~fP"
if defined GAME goto found
for %%D in ("C:\Program Files (x86)\Steam" "C:\Program Files\Steam" "C:\SteamLibrary" "D:\SteamLibrary" "E:\SteamLibrary" "F:\SteamLibrary" "G:\SteamLibrary" "M:\SteamLibrary") do if exist "%%~D\steamapps\common\SurrounDead\%EXE%" set "GAME=%%~D\steamapps\common\SurrounDead"
if defined GAME goto found
echo       Procurando o jogo em Downloads, Area de Trabalho e Documentos...
for %%B in (Downloads Desktop Documents OneDrive\Desktop) do for %%S in (. SurrounDead SurrounDead\SurrounDead) do if exist "%USERPROFILE%\%%B\%%S\%EXE%" for %%P in ("%USERPROFILE%\%%B\%%S") do set "GAME=%%~fP"
if defined GAME goto found
:ask
echo.
echo       Nao achei o jogo sozinho.
echo       Arraste para esta janela a pasta que tem o SurrounDead.exe e aperte Enter:
set "GAME="
set /p "GAME=> "
if not defined GAME goto bad
set "GAME=%GAME:"=%"
if exist "%GAME%\%EXE%" goto found
if exist "%GAME%\SurrounDead\%EXE%" set "GAME=%GAME%\SurrounDead"
if not exist "%GAME%\%EXE%" goto bad

:found
set "WIN64=%GAME%\SurrounDead\Binaries\Win64"
set "LOGIC=%GAME%\SurrounDead\Content\Paks\LogicMods"
set "MENU=%WIN64%\Mods\SurrounDeadMPMenu"
echo       Jogo: "%GAME%"

rem ---- backup da versao anterior (so a ultima) e das configuracoes ----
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

rem ---- copia ----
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

rem ---- confere se a versao nova chegou mesmo no jogo ----
if not exist "%WIN64%\Mods\mods.txt" goto fail
if not exist "%MENU%\Scripts\main.lua" goto fail
set "VNOVA="
set "VJOGO="
if exist "%HERE%Mods\MPFix\versao.txt" for /f "usebackq" %%V in ("%HERE%Mods\MPFix\versao.txt") do set "VNOVA=%%V"
if exist "%WIN64%\Mods\MPFix\versao.txt" for /f "usebackq" %%V in ("%WIN64%\Mods\MPFix\versao.txt") do set "VJOGO=%%V"
if not defined VJOGO goto fail
if not "%VNOVA%"=="%VJOGO%" goto fail
>"%SAVED%" echo %GAME%
echo       INSTALADO: versao %VJOGO%

rem ---- IP do host ----
set "ATUAL="
if exist "%MENU%\join_ip.txt" for /f "usebackq delims=" %%L in ("%MENU%\join_ip.txt") do set "ATUAL=%%L"
echo.
echo  IP do host salvo: %ATUAL%
echo  Aperte Enter para manter, ou digite o IP de quem vai hospedar.
set "IP="
set /p "IP=IP: "
if not defined IP goto done
set "IP=%IP: =%"
echo %IP%| find ":" >nul
if errorlevel 1 set "IP=%IP%:7777"
>"%MENU%\join_ip.txt" echo %IP%
echo  IP salvo: %IP%

:done
echo.
echo  No menu do jogo: F8 = hospedar   F9 = entrar   F6 = tentar de novo
if not defined AUTO pause
exit /b 0

:running
echo.
echo  *** O JOGO ESTA ABERTO *** Feche e rode de novo.
if not defined AUTO pause
exit /b 1

:incomplete
echo.
echo  *** FALTAM ARQUIVOS *** Use o atualizar.bat, que baixa tudo sozinho.
if not defined AUTO pause
exit /b 1

:bad
echo.
echo  *** ESSA PASTA NAO TEM O JOGO *** Precisa ser a que tem o SurrounDead.exe.
if defined AUTO goto ask
pause
exit /b 1

:fail
echo.
echo  *** NAO CONSEGUI COPIAR PARA O JOGO ***
echo  Feche o jogo e veja se o antivirus nao bloqueou a pasta:
echo  "%WIN64%"
if not defined AUTO pause
exit /b 1
