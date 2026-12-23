@echo off
setlocal enabledelayedexpansion

REM ============================================================
REM  ExVenture / Kalevala MUD - 全量回归辅助脚本入口 (Windows)
REM  用法:
REM    run_full_regression.bat                    运行全部建议批次
REM    run_full_regression.bat --batches admin communication
REM    run_full_regression.bat --all-suggested
REM ============================================================

echo [run_full_regression] 启动全量回归辅助脚本...

python scripts/run_full_regression.py %*

if errorlevel 1 (
    echo.
    echo [run_full_regression] 全量回归执行失败或未通过。
    exit /b 1
)

echo.
echo [run_full_regression] 全量回归全部批次通过。
exit /b 0
