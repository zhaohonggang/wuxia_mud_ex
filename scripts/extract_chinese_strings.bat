@echo off
rem Extract Chinese strings from .ex/.ucl into aux DB wuxia_strings (table game_strings)
rem Usage: scripts\extract_chinese_strings.bat [--dry-run] [--include-comments] [--dsn ...]
setlocal
where python >nul 2>nul
if %errorlevel%==0 (
  python "%~dp0extract_chinese_strings.py" %*
) else (
  py -3 "%~dp0extract_chinese_strings.py" %*
)
endlocal
