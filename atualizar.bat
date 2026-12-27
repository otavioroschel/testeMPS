@echo off
rem Atalho mantido para quem ja tem o atualizar.bat: quem baixa e instala e o install.bat
if exist "%~dp0install.bat" goto aqui
if exist "%USERPROFILE%\SurrounDead-MP-Fix\install.bat" goto pasta
echo.
echo  *** NAO ACHEI O install.bat ***
echo  Baixe tudo de novo em https://github.com/massitacaio/SurrounDead-MP-Fix
echo.
pause
exit /b 1
:aqui
call "%~dp0install.bat" %*
exit /b
:pasta
call "%USERPROFILE%\SurrounDead-MP-Fix\install.bat" %*
exit /b
