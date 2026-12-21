@echo off
setlocal DisableDelayedExpansion
set "__COMPAT_LAYER=RunAsInvoker"
"ABYSS_PWSH" -NoLogo -NoProfile -NonInteractive -WindowStyle Hidden -File "%~dp0QuitSession.ps1"
