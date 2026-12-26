@echo off
setlocal
title Atualizar SurrounDead MP Fix
if not "%~1"=="" goto run
rem Roda de uma copia temporaria, porque o pull pode trocar este arquivo
cd /d "%~dp0"
copy /Y "%~f0" "%TEMP%\mpfix_atualizar.bat" >nul
rem cmd /k deixa a janela aberta no final, com ou sem erro
cmd /k ""%TEMP%\mpfix_atualizar.bat" "%CD%"" & exit

:run
cd /d "%~1"
set "PATH=%PATH%;%ProgramFiles%\Git\cmd;%LocalAppData%\Programs\Git\cmd"
where git >nul 2>nul
if errorlevel 1 goto nogit
if not exist ".git" goto zip
echo Baixando a ultima versao...
call git pull --ff-only
if errorlevel 1 goto fail
call instalar.bat /auto
if errorlevel 1 exit /b 1
echo.
find "local VERSION" "Mods\MPFix\Scripts\main.lua"
echo.
echo TUDO CERTO. Pode fechar esta janela.
exit /b 0

:nogit
echo O Git nao esta instalado. Rode o PRIMEIRA-VEZ.bat.
exit /b 1

:zip
echo Esta pasta veio de um ZIP e nao atualiza sozinha. Rode o PRIMEIRA-VEZ.bat.
exit /b 1

:fail
echo.
echo Nao consegui baixar. Confira a internet e se voce aceitou o convite no GitHub.
exit /b 1
