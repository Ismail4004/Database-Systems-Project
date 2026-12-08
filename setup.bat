@echo off
rem Rebuilds the tournament_db database from sql\ and runs the tests.
rem Double-click it, or run "setup.bat" in a terminal. It asks for your postgres password.
setlocal
cd /d "%~dp0"

set "PSQL="
for /f "delims=" %%P in ('where psql 2^>nul') do if not defined PSQL set "PSQL=%%P"
if not defined PSQL for /d %%D in ("C:\Program Files\PostgreSQL\*") do if exist "%%D\bin\psql.exe" set "PSQL=%%D\bin\psql.exe"
if not defined PSQL (
    echo psql was not found. Install PostgreSQL from postgresql.org first.
    pause
    exit /b 1
)

if not defined PGUSER set "PGUSER=postgres"
if not defined PGHOST set "PGHOST=localhost"
echo Using "%PSQL%"
"%PSQL%" -U %PGUSER% -h %PGHOST% -d postgres -f sql\build.sql
if errorlevel 1 (
    echo.
    echo BUILD FAILED - read the first ERROR line above.
)
pause
