# Online sunucusunu bu bilgisayarda başlatır (aynı ağdaki oyuncular için). Durdurmak: Ctrl+C
# Kullanım: .\sunucu.ps1 [-Port 7860] [-Godot C:\yol\Godot_console.exe]
param([int]$Port = 7860, [string]$Godot = "godot")
& $Godot --headless --path $PSScriptRoot -- --sunucu --port=$Port
