@echo off
rem Log changes of Chinese strings (content + per-file counts) into aux DB wuxia_strings (table game_string_migrations)
rem Usage: scripts\log_string_migrations.bat [--dry-run] [--description "..."] [--dsn ...]
setlocal
where python >nul 2>nul
if %errorlevel%==0 (
  python "%~dp0log_string_migrations.py" %*
) else (
  py -3 "%~dp0log_string_migrations.py" %*
)
endlocal
