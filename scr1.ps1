# ==================================================
# УНИВЕРСАЛЬНЫЙ ИНСТРУМЕНТ ДИАГНОСТИКИ КОМПЬЮТЕРА
# Версия: 3.1
# ==================================================

$Timestamp = Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'
$ReportDir = "$env:USERPROFILE\Desktop\PC-Diag-$Timestamp"
New-Item -ItemType Directory -Path $ReportDir -Force | Out-Null

$LogPath = "$ReportDir\diagnostic-report.txt"
$BatteryReportPath = "$ReportDir\battery-report.html"

$divider = "=" * 60

$divider | Out-File $LogPath -Encoding UTF8
"ОТЧЁТ ДИАГНОСТИКИ КОМПЬЮТЕРА" | Out-File $LogPath -Append -Encoding UTF8
"Дата и время: $(Get-Date -Format 'dd.MM.yyyy HH:mm:ss')" | Out-File $LogPath -Append -Encoding UTF8
"Имя компьютера: $env:COMPUTERNAME" | Out-File $LogPath -Append -Encoding UTF8
$divider | Out-File $LogPath -Append -Encoding UTF8
"" | Out-File $LogPath -Append -Encoding UTF8

# --------------------------------------------------
# ОСНОВНАЯ ИНФОРМАЦИЯ
# --------------------------------------------------
"" | Out-File $LogPath -Append -Encoding UTF8
"ОСНОВНАЯ ИНФОРМАЦИЯ" | Out-File $LogPath -Append -Encoding UTF8

$os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
if ($os) {
    "Операционная система: $($os.Caption)" | Out-File $LogPath -Append -Encoding UTF8
    "Версия сборки: $($os.BuildNumber)" | Out-File $LogPath -Append -Encoding UTF8
}

$uptime = (Get-Date) - $os.LastBootUpTime
"Время с последней перезагрузки: $($uptime.Days) дней, $($uptime.Hours) часов" | Out-File $LogPath -Append -Encoding UTF8

$currentUser = (Get-CimInstance Win32_ComputerSystem).UserName
"Текущий пользователь: $(if ($currentUser) { $currentUser } else { 'не определён' })" | Out-File $LogPath -Append -Encoding UTF8

# --------------------------------------------------
# АППАРАТНЫЕ РЕСУРСЫ
# --------------------------------------------------
"" | Out-File $LogPath -Append -Encoding UTF8
"АППАРАТНЫЕ РЕСУРСЫ" | Out-File $LogPath -Append -Encoding UTF8

$cpu = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue
if ($cpu) {
    if ($cpu -is [array]) { $cpu = $cpu[0] }
    "Процессор: $($cpu.Name.Trim())" | Out-File $LogPath -Append -Encoding UTF8
    "Ядра: $($cpu.NumberOfCores), логических процессоров: $($cpu.NumberOfLogicalProcessors)" | Out-File $LogPath -Append -Encoding UTF8
}

$ramTotal = [math]::Round((Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue).TotalPhysicalMemory / 1GB, 0)
"Оперативная память: $ramTotal ГБ" | Out-File $LogPath -Append -Encoding UTF8

# --------------------------------------------------
# ИСПОЛЬЗОВАНИЕ РЕСУРСОВ
# --------------------------------------------------
"" | Out-File $LogPath -Append -Encoding UTF8
"ИСПОЛЬЗОВАНИЕ РЕСУРСОВ" | Out-File $LogPath -Append -Encoding UTF8

# --- Загрузка процессора ---
$cpuLoadValue = $null
$cpu = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue
if ($cpu -and $cpu.LoadPercentage -ne $null) {
    $cpuLoadValue = $cpu.LoadPercentage
} else {
    $counter = Get-Counter "\Processor(_Total)\% Processor Time" -ErrorAction SilentlyContinue
    if ($counter) {
        $cpuLoadValue = [math]::Round($counter.CounterSamples.CookedValue, 1)
    }
}
if ($cpuLoadValue -ne $null) {
    "Загрузка процессора: $cpuLoadValue%" | Out-File $LogPath -Append -Encoding UTF8
} else {
    "Загрузка процессора: не удалось определить" | Out-File $LogPath -Append -Encoding UTF8
}

# --- Использование оперативной памяти ---
$memUsedPercent = $null
$totalPhysicalMemory = 0
$mem = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
if ($mem -and $mem.TotalVisibleMemorySize -gt 0) {
    $freeMem = $mem.FreePhysicalMemory
    $totalMem = $mem.TotalVisibleMemorySize
    $memUsedPercent = [math]::Round((1 - ($freeMem / $totalMem)) * 100, 1)
    $totalPhysicalMemory = [math]::Round($totalMem * 1KB / 1MB, 0) # в МБ
}
if ($memUsedPercent -ne $null) {
    "Использование оперативной памяти: $memUsedPercent%" | Out-File $LogPath -Append -Encoding UTF8
} else {
    "Использование оперативной памяти: не удалось определить" | Out-File $LogPath -Append -Encoding UTF8
}

# --- Топ-3 процесса по использованию памяти ---
"" | Out-File $LogPath -Append -Encoding UTF8
"Топ-3 процесса по потреблению оперативной памяти:" | Out-File $LogPath -Append -Encoding UTF8

if ($totalPhysicalMemory -gt 0) {
    $topProcesses = Get-Process -ErrorAction SilentlyContinue |
                    Where-Object { $_.WorkingSet -gt 0 } |
                    Sort-Object WorkingSet -Descending |
                    Select-Object -First 3

    if ($topProcesses) {
        foreach ($proc in $topProcesses) {
            $memMB = [math]::Round($proc.WorkingSet / 1MB, 1)
            $memPct = [math]::Round(($proc.WorkingSet / ($totalPhysicalMemory * 1MB)) * 100, 1)
            "  $($proc.ProcessName) (PID: $($proc.Id)) — $memMB МБ ($memPct%)" | Out-File $LogPath -Append -Encoding UTF8
        }
    } else {
        "  Не удалось получить данные о процессах" | Out-File $LogPath -Append -Encoding UTF8
    }
} else {
    "  Общий объём памяти не определён — топ недоступен" | Out-File $LogPath -Append -Encoding UTF8
}

# --- Свободное место на дисках ---
"" | Out-File $LogPath -Append -Encoding UTF8
"Свободное место на дисках:" | Out-File $LogPath -Append -Encoding UTF8
Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue | Where-Object { $_.Used -gt 0 } | ForEach-Object {
    $total = $_.Used + $_.Free
    if ($total -gt 0) {
        $freePct = [math]::Round(($_.Free / $total) * 100, 1)
        "  Диск $($_.Name): $freePct% свободно"
    } else {
        "  Диск $($_.Name): недоступен"
    }
} | Out-File $LogPath -Append -Encoding UTF8
# --------------------------------------------------
# СЕТЬ
# --------------------------------------------------
"" | Out-File $LogPath -Append -Encoding UTF8
"СЕТЬ" | Out-File $LogPath -Append -Encoding UTF8

# --- MAC-адреса всех сетевых адаптеров ---
"MAC-адреса всех адаптеров:" | Out-File $LogPath -Append -Encoding UTF8
Get-NetAdapter | ForEach-Object {
    "  $($_.Name): $($_.MacAddress)"
} | Out-File $LogPath -Append -Encoding UTF8

# --- IP-адреса (только IPv4, активные) ---
"" | Out-File $LogPath -Append -Encoding UTF8
"Активные IPv4-адреса:" | Out-File $LogPath -Append -Encoding UTF8
Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -notlike "127.*" -and $_.IPAddress -notlike "169.254.*" } | ForEach-Object {
    $adapterName = (Get-NetAdapter -InterfaceIndex $_.InterfaceIndex -ErrorAction SilentlyContinue).Name
    "  $($_.IPAddress)/$($_.PrefixLength) [$adapterName]"
} | Out-File $LogPath -Append -Encoding UTF8

# --- Шлюз по умолчанию ---
$gateway = (Get-NetRoute -DestinationPrefix "0.0.0.0/0" -ErrorAction SilentlyContinue | Select-Object -First 1).NextHop
if ($gateway -and $gateway -ne '0.0.0.0') {
    "Шлюз по умолчанию: $gateway" | Out-File $LogPath -Append -Encoding UTF8
} else {
    "Шлюз по умолчанию: не обнаружен" | Out-File $LogPath -Append -Encoding UTF8
}

# --- Пинг до шлюза ---
if ($gateway -and $gateway -ne '0.0.0.0') {
    $pingGateway = Test-Connection $gateway -Count 1 -Quiet -ErrorAction SilentlyContinue
    "Пинг до шлюза ($gateway): $(if ($pingGateway) { 'успешен' } else { 'НЕДОСТУПЕН' })" | Out-File $LogPath -Append -Encoding UTF8
}

# --- Пинг до Google DNS ---
$pingGoogle = Test-Connection 8.8.8.8 -Count 1 -Quiet -ErrorAction SilentlyContinue
"Пинг до 8.8.8.8 (Google DNS): $(if ($pingGoogle) { 'успешен' } else { 'НЕДОСТУПЕН' })" | Out-File $LogPath -Append -Encoding UTF8

# --- Трассировка до Google ---
"" | Out-File $LogPath -Append -Encoding UTF8
"Трассировка маршрута до 8.8.8.8:" | Out-File $LogPath -Append -Encoding UTF8
try {
    $traceResult = tracert -h 10 -w 1000 8.8.8.8 2>$null
    if ($traceResult) {
        $traceResult | ForEach-Object { "  $_" } | Out-File $LogPath -Append -Encoding UTF8
    } else {
        "  Трассировка не выполнена (возможно, запрещена брандмауэром)" | Out-File $LogPath -Append -Encoding UTF8
    }
} catch {
    "  Ошибка при выполнении трассировки" | Out-File $LogPath -Append -Encoding UTF8
}

# --------------------------------------------------
# БЕЗОПАСНОСТЬ
# --------------------------------------------------
"" | Out-File $LogPath -Append -Encoding UTF8
"БЕЗОПАСНОСТЬ" | Out-File $LogPath -Append -Encoding UTF8

# --- TPM ---
$tpm = Get-Tpm -ErrorAction SilentlyContinue
if ($tpm -and $tpm.TpmPresent) {
    $status = if ($tpm.TpmReady) { "активен" } else { "обнаружен, но не активен" }
    "TPM: $status (версия: $($tpm.ManufacturerVersion))" | Out-File $LogPath -Append -Encoding UTF8
} else {
    "TPM: не обнаружен" | Out-File $LogPath -Append -Encoding UTF8
}

$secureBootState = "не определён"
try {
    if (Get-Command Confirm-SecureBootUEFI -ErrorAction SilentlyContinue) {
        $secureBootEnabled = Confirm-SecureBootUEFI -ErrorAction Stop
        $secureBootState = if ($secureBootEnabled) { "включён" } else { "отключён" }
    } else {
        $secureBootState = "недоступен (команда Confirm-SecureBootUEFI отсутствует)"
    }
} catch {
    if ($_.Exception.Message -like "*не поддерживается*") {
        $secureBootState = "отключён или недоступен"
    } else {
        $secureBootState = "ошибка при проверке: $($_.Exception.Message)"
    }
}
"Secure Boot: $secureBootState" | Out-File $LogPath -Append -Encoding UTF8

# --- Все отключённые службы ---
"" | Out-File $LogPath -Append -Encoding UTF8
"Отключённые службы (StartType = Disabled):" | Out-File $LogPath -Append -Encoding UTF8

$disabledServices = Get-Service -ErrorAction SilentlyContinue | Where-Object { $_.StartType -eq "Disabled" }

if ($disabledServices) {
    $disabledServices | ForEach-Object {
        "  $($_.Name) — $($_.DisplayName)"
    } | Out-File $LogPath -Append -Encoding UTF8
} else {
    "  Отключённых служб не обнаружено" | Out-File $LogPath -Append -Encoding UTF8
}
# --------------------------------------------------
# ОБНОВЛЕНИЯ WINDOWS
# --------------------------------------------------
"" | Out-File $LogPath -Append -Encoding UTF8
"ОБНОВЛЕНИЯ WINDOWS" | Out-File $LogPath -Append -Encoding UTF8

$lastUpdate = Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object -First 1
if ($lastUpdate) {
    "Последнее обновление: $($lastUpdate.HotFixID) от $($lastUpdate.InstalledOn.ToShortDateString())" | Out-File $LogPath -Append -Encoding UTF8
    $daysOld = ((Get-Date) - $lastUpdate.InstalledOn).Days
    if ($daysOld -gt 45) {
        "ВНИМАНИЕ: Обновления не устанавливались более 45 дней!" | Out-File $LogPath -Append -Encoding UTF8
    }
} else {
    "Обновления не найдены" | Out-File $LogPath -Append -Encoding UTF8
}

# --------------------------------------------------
# КРИТИЧЕСКИЕ ОШИБКИ (последние 24 часа)
# --------------------------------------------------
"" | Out-File $LogPath -Append -Encoding UTF8
"КРИТИЧЕСКИЕ ОШИБКИ (последние 24 часа)" | Out-File $LogPath -Append -Encoding UTF8

$errs = Get-WinEvent -FilterHashtable @{LogName='System','Application'; Level=1,2; StartTime=(Get-Date).AddHours(-24)} -ErrorAction SilentlyContinue | Select-Object -First 5
if ($errs) {
    $errs | ForEach-Object {
        "$($_.TimeCreated.ToString('HH:mm')) | ID:$($_.Id) | $($_.Message -replace '\r?\n', ' ' -replace '\s+', ' ')" | Out-File $LogPath -Append -Encoding UTF8
    }
} else {
    "Критических ошибок за последние 24 часа не обнаружено" | Out-File $LogPath -Append -Encoding UTF8
}

# --------------------------------------------------
# ОТЧЁТ ПО БАТАРЕЕ
# --------------------------------------------------
"" | Out-File $LogPath -Append -Encoding UTF8
"ОТЧЁТ ПО БАТАРЕЕ" | Out-File $LogPath -Append -Encoding UTF8

try {
    powercfg /batteryreport /output "$BatteryReportPath" 2>$null | Out-Null
    if (Test-Path $BatteryReportPath) {
        "Подробный отчёт по батарее сохранён как:" | Out-File $LogPath -Append -Encoding UTF8
        "  battery-report.html" | Out-File $LogPath -Append -Encoding UTF8
    } else {
        "Не удалось создать отчёт по батарее." | Out-File $LogPath -Append -Encoding UTF8
    }
} catch {
    "Ошибка при создании отчёта по батарее." | Out-File $LogPath -Append -Encoding UTF8
}

# --------------------------------------------------
# ЗАВЕРШЕНИЕ
# --------------------------------------------------
"" | Out-File $LogPath -Append -Encoding UTF8
$divider | Out-File $LogPath -Append -Encoding UTF8
"Диагностика завершена. Все файлы сохранены в папке:" | Out-File $LogPath -Append -Encoding UTF8
"$ReportDir" | Out-File $LogPath -Append -Encoding UTF8