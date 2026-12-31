@echo off
rem Count Chinese string occurrences per file across .ex/.ucl into aux DB wuxia_strings (table game_string_counts)
rem Usage: scripts\extract_string_counts.bat [--dry-run] [--top 20] [--dsn ...]
setlocal
where python >nul 2>nul
if %errorlevel%==0 (
  python "%~dp0extract_string_counts.py" %*
) else (
  py -3 "%~dp0extract_string_counts.py" %*
)
endlocal
