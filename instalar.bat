@echo off
setlocal
rem Uso: instalar.bat            (pergunta tudo)
rem      instalar.bat /auto DIR  (chamado pelo atualizar.bat; DIR = de onde ele foi aberto)
rem So mexe na pasta do jogo que a pessoa escolher. Nunca procura outras copias.
set "AUTO="
if /I "%~1"=="/auto" set "AUTO=1"
set "HERE=%~dp0"
set "EXE=SurrounDead\Binaries\Win64\SurrounDead-Win64-Shipping.exe"
set "SAVED=%HERE%pasta_escolhida.txt"
if not exist "%HERE%Mods\mods.txt" goto incomplete

tasklist /FI "IMAGENAME eq SurrounDead-Win64-Shipping.exe" 2>nul | find /I "SurrounDead-Win64" >nul
if not errorlevel 1 goto running

rem ---- a pessoa escolhe a pasta; a escolha fica guardada ----
set "GAME="
if exist "%SAVED%" for /f "usebackq delims=" %%L in ("%SAVED%") do set "GAME=%%L"
if defined GAME if not exist "%GAME%\%EXE%" set "GAME="
if not defined GAME goto ask
echo.
echo  Pasta escolhida: "%GAME%"
echo  Enter = atualizar essa pasta      T = escolher outra
set "TROCA="
set /p "TROCA=> "
if /I not "%TROCA%"=="T" goto found
:ask
echo.
echo  Escolha a pasta do SurrounDead em que voce quer jogar.
echo  Abri uma janela para isso. Se ela nao aparecer, olhe atras desta.
set "GAME="
set "ESC=%TEMP%\mpfix_pasta.txt"
if exist "%ESC%" del "%ESC%"
powershell -NoProfile -STA -ExecutionPolicy Bypass -Command "Add-Type -AssemblyName System.Windows.Forms; $f = New-Object System.Windows.Forms.Form -Property @{TopMost=$true}; $d = New-Object System.Windows.Forms.FolderBrowserDialog; $d.Description = 'Escolha a pasta do SurrounDead em que voce quer jogar'; $d.ShowNewFolderButton = $false; if ($d.ShowDialog($f) -eq 'OK') { $d.SelectedPath }" >"%ESC%" 2>nul
if exist "%ESC%" for /f "usebackq delims=" %%L in ("%ESC%") do set "GAME=%%L"
if defined GAME goto confere
echo.
echo  Nenhuma pasta escolhida. Arraste a pasta do jogo para esta janela e aperte Enter.
echo  Para desistir, aperte so Enter.
set /p "GAME=> "
if not defined GAME goto desistiu
set "GAME=%GAME:"=%"
:confere
rem vale a pasta do SurrounDead.exe, a de fora ou qualquer uma ate a Win64
set "OK="
for %%R in (. SurrounDead .. ..\.. ..\..\..) do if not defined OK if exist "%GAME%\%%R\%EXE%" for %%P in ("%GAME%\%%R") do set "OK=%%~fP"
if not defined OK goto bad
set "GAME=%OK%"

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
echo       INSTALADO: versao %VJOGO%
>"%SAVED%" echo %GAME%

rem ---- IP do host ----
set "ATUAL="
if exist "%MENU%\join_ip.txt" for /f "usebackq delims=" %%L in ("%MENU%\join_ip.txt") do set "ATUAL=%%L"
echo.
echo  IP do host salvo: %ATUAL%
echo %ATUAL%| find "127.0.0.1" >nul
if not errorlevel 1 echo  *** ATENCAO: 127.0.0.1 e este proprio PC. Digite o IP de quem vai hospedar. ***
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
echo  *** ESSA PASTA NAO TEM O JOGO ***
echo  "%GAME%"
echo  Precisa ser a que tem o SurrounDead.exe. Vamos tentar de novo.
goto ask

:desistiu
echo.
echo  *** NADA FOI MUDADO *** Nenhuma pasta foi escolhida.
if not defined AUTO pause
exit /b 1

:fail
echo.
echo  *** NAO CONSEGUI COPIAR PARA O JOGO ***
echo  Feche o jogo e veja se o antivirus nao bloqueou a pasta:
echo  "%WIN64%"
if not defined AUTO pause
exit /b 1
