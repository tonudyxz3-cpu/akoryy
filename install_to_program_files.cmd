@echo off
chcp 65001 >nul
:: Request elevation if not running as Administrator
net session >nul 2>&1
if %errorLevel% neq 0 (
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

echo Установка akoryy в C:\Program Files\akoryy ...

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference = 'Stop';" ^
  "Get-Process -Name 'akoryy' -ErrorAction SilentlyContinue | Stop-Process -Force;" ^
  "$src = 'C:\projects\akoryy\build\windows\x64\runner\Release';" ^
  "$dst = 'C:\Program Files\akoryy';" ^
  "$ico = 'C:\projects\akoryy\windows\runner\resources\app_icon.ico';" ^
  "New-Item -ItemType Directory -Path $dst -Force | Out-Null;" ^
  "Copy-Item -Path \"$src\*\" -Destination $dst -Recurse -Force;" ^
  "Copy-Item -Path $ico -Destination \"$dst\akoryy.ico\" -Force;" ^
  "$sh = New-Object -ComObject WScript.Shell;" ^
  "$dLnk = $sh.CreateShortcut('C:\Users\ivaki\OneDrive\Desktop\akoryy.lnk');" ^
  "$dLnk.TargetPath = \"$dst\akoryy.exe\";" ^
  "$dLnk.WorkingDirectory = $dst;" ^
  "$dLnk.IconLocation = \"$dst\akoryy.ico,0\";" ^
  "$dLnk.Description = 'akoryy Music';" ^
  "$dLnk.Save();" ^
  "$sLnk = $sh.CreateShortcut('C:\ProgramData\Microsoft\Windows\Start Menu\Programs\akoryy.lnk');" ^
  "$sLnk.TargetPath = \"$dst\akoryy.exe\";" ^
  "$sLnk.WorkingDirectory = $dst;" ^
  "$sLnk.IconLocation = \"$dst\akoryy.ico,0\";" ^
  "$sLnk.Description = 'akoryy Music';" ^
  "$sLnk.Save();" ^
  "Write-Host 'Готово! akoryy установлен в C:\Program Files\akoryy' -ForegroundColor Green"

pause
