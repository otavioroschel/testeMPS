@echo off
setlocal
title SurrounDead MP Fix - primeira vez
set "PATH=%PATH%;%ProgramFiles%\Git\cmd;%LocalAppData%\Programs\Git\cmd"
set "DEST=%USERPROFILE%\SurrounDead-MP-Fix"
echo Antes de continuar, aceite o convite do repositorio no GitHub (chega por e-mail).
echo.
where git >nul 2>nul
if not errorlevel 1 goto clone
echo Este PC nao tem o Git, o programa que baixa as atualizacoes.
set "OK="
set /p "OK=Instalar o Git agora? (S/N): "
if /I not "%OK%"=="S" exit /b 1
winget install --id Git.Git -e --source winget
where git >nul 2>nul
if not errorlevel 1 goto clone
echo.
echo Nao deu para instalar sozinho. Baixe em https://git-scm.com/download/win, instale e rode isto de novo.
pause
exit /b 1

:clone
if exist "%DEST%\.git" goto update
echo Vai abrir o navegador para voce entrar na SUA conta do GitHub.
call git clone https://github.com/massitacaio/SurrounDead-MP-Fix.git "%DEST%"
if errorlevel 1 goto fail
echo.
echo Baixado em "%DEST%"
echo Para atualizar depois: abra essa pasta e rode atualizar.bat
call "%DEST%\instalar.bat"
exit /b

:update
call "%DEST%\atualizar.bat"
exit /b

:fail
echo.
echo Nao consegui baixar. Voce aceitou o convite e entrou com a conta certa do GitHub?
pause
exit /b 1
