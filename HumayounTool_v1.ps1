#Requires -Version 5.1

# Self-elevate to Administrator
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" -Verb RunAs
    exit
}

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms

# ---------------------------------------------------------------------------
# BD-HVE v2  --  Bangladeshi Hybrid Hardware Valuation Engine
# Separate calibrated engines for Laptop vs. Desktop + Repair-Cost Anchoring
# ---------------------------------------------------------------------------

function Calc-StorageScore {
    param($drives)
    $internal = @($drives | Where-Object { $_.BusType -ne 'USB' })
    if (-not $internal -or $internal.Count -eq 0) { return 75 }
    $scores = foreach ($d in $internal) {
        if ($d.HealthStatus -eq 'Healthy') {
            if ($d.WearLevel -ge 0) { [math]::Max(15, 100 - $d.WearLevel) } else { 90 }
        } elseif ($d.HealthStatus -eq 'Warning') {
            45
        } else {
            20
        }
    }
    return [math]::Round(($scores | Measure-Object -Average).Average, 0)
}

function Parse-BestDiscreteGPU {
    param([string]$gpuString, [hashtable]$vramMap)
    $result = @{
        HasDiscrete = $false
        Name        = 'Integrated Graphics'
        VRAM_GB     = 0
        IsMobile    = $false
        IsWorkstation = $false
    }
    if (-not $gpuString) { return $result }

    $parts = $gpuString -split ',\s*' | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' }
    $bestRank = 0

    foreach ($g in $parts) {
        # Skip virtual, basic, and integrated GPUs
        if ($g -match 'Microsoft Basic|Remote Display|Parsec|Citrix|Virtual|VMware|Hyper-V') { continue }
        if ($g -match 'Intel.*(UHD|HD|Iris|Graphics|Arc\(TM\) Graphics)' -and $g -notmatch 'Arc A[357]\d0|Arc B[57]\d0') { continue }
        if ($g -match '^AMD Radeon(\(TM\))?\s*(Vega\s*\d+|Graphics|6\d0M|7\d0M|8\d0M)?$' -and $g -notmatch 'RX\s*\d|R[579]\s*\d|Pro\s*W') { continue }

        $rank = 10
        if ($g -match 'RTX\s*50') { $rank = 100 }
        elseif ($g -match 'RTX\s*40') { $rank = 90 }
        elseif ($g -match 'RTX\s*30') { $rank = 80 }
        elseif ($g -match 'RX\s*7\d{3}') { $rank = 78 }
        elseif ($g -match 'RX\s*6\d{3}') { $rank = 70 }
        elseif ($g -match 'RTX\s*20') { $rank = 65 }
        elseif ($g -match 'RTX\s*A\d{4}|RTX\s*\d{4}\s*Ada|Quadro\s*RTX') { $rank = 75 }
        elseif ($g -match 'GTX\s*16') { $rank = 55 }
        elseif ($g -match 'Arc\s*[AB]\d{3}') { $rank = 58 }
        elseif ($g -match 'GTX\s*10') { $rank = 45 }
        elseif ($g -match 'RX\s*5\d{2,3}') { $rank = 42 }
        elseif ($g -match 'GTX\s*9\d{2}|GTX\s*7\d{2}') { $rank = 30 }
        elseif ($g -match 'MX\s*\d{3}|GT\s*\d{3,4}|Quadro') { $rank = 25 }

        if ($rank -gt $bestRank) {
            $bestRank = $rank
            $vgb = 0
            if ($vramMap -and $vramMap.ContainsKey($g)) { $vgb = [int]$vramMap[$g] }
            $result = @{
                HasDiscrete   = $true
                Name          = $g
                VRAM_GB       = $vgb
                IsMobile      = ($g -match 'Laptop|Mobile|Max-Q|\d{3,4}M\b|\d{3,4}S\b|MX\d{3}')
                IsWorkstation = ($g -match 'Quadro|RTX\s*A\d|Ada|Pro\s*W|FirePro|T[12]\d00|T[56]00')
            }
        }
    }
    return $result
}

function Get-LaptopGPUValueBDT {
    param($gpu)
    if (-not $gpu.HasDiscrete) { return 0 }
    $n = $gpu.Name
    $vram = $gpu.VRAM_GB

    if ($n -match 'RTX\s*5090') { return 145000 }
    if ($n -match 'RTX\s*5080') { return 110000 }
    if ($n -match 'RTX\s*5070\s*Ti') { return 82000 }
    if ($n -match 'RTX\s*5070') { return 68000 }
    if ($n -match 'RTX\s*5060') { return 52000 }
    if ($n -match 'RTX\s*5050') { return 40000 }

    if ($n -match 'RTX\s*4090') { return 105000 }
    if ($n -match 'RTX\s*4080') { return 80000 }
    if ($n -match 'RTX\s*4070') { return 50000 }
    if ($n -match 'RTX\s*4060') { return 36500 }
    if ($n -match 'RTX\s*4050') { return 26500 }

    if ($n -match 'RTX\s*3080\s*Ti') { return 58000 }
    if ($n -match 'RTX\s*3080') { return 50000 }
    if ($n -match 'RTX\s*3070\s*Ti') { return 44000 }
    if ($n -match 'RTX\s*3070') { return 39000 }
    if ($n -match 'RTX\s*3060') { return 31000 }
    if ($n -match 'RTX\s*3050\s*Ti') { return 22500 }
    if ($n -match 'RTX\s*3050') {
        if ($vram -ge 6) { return 22000 }
        return 19500
    }

    if ($n -match 'RTX\s*2080') { return 30000 }
    if ($n -match 'RTX\s*2070') { return 25000 }
    if ($n -match 'RTX\s*2060') { return 20000 }
    if ($n -match 'RTX\s*2050') { return 15500 }

    if ($n -match 'GTX\s*1660\s*Ti') { return 16500 }
    if ($n -match 'GTX\s*1650\s*Ti') { return 13000 }
    if ($n -match 'GTX\s*1650') { return 11500 }
    if ($n -match 'GTX\s*1070|GTX\s*1080') { return 14000 }
    if ($n -match 'GTX\s*1060') { return 10500 }
    if ($n -match 'GTX\s*1050\s*Ti') { return 8500 }
    if ($n -match 'GTX\s*1050') { return 7000 }

    if ($n -match 'RX\s*7700S|RX\s*7600M\s*XT') { return 36000 }
    if ($n -match 'RX\s*7600S|RX\s*6800M|RX\s*6800S') { return 32000 }
    if ($n -match 'RX\s*6700M|RX\s*6700S|RX\s*6600M') { return 24000 }
    if ($n -match 'RX\s*6550M|RX\s*6500M|RX\s*5500M') { return 14000 }

    if ($n -match 'RTX\s*A4000|RTX\s*A5000|RTX\s*4000\s*Ada') { return 55000 }
    if ($n -match 'RTX\s*A2000|RTX\s*A3000|RTX\s*2000\s*Ada') { return 32000 }
    if ($n -match 'RTX\s*A1000|RTX\s*A500|T2000|T1200') { return 18000 }
    if ($n -match 'T1000|T600|T500|P2000|P1000|Quadro') { return 11000 }

    if ($n -match 'MX\s*550|MX\s*570') { return 7500 }
    if ($n -match 'MX\s*450|MX\s*350') { return 5500 }
    if ($n -match 'MX\s*330|MX\s*250|MX\s*150|MX\s*130') { return 3500 }

    return 6500
}

function Get-DesktopGPUValueBDT {
    param($gpu)
    if (-not $gpu.HasDiscrete) { return 0 }
    $n = $gpu.Name
    $vram = $gpu.VRAM_GB

    # NVIDIA RTX 50 series (BD 2025-2026 used/open-box)
    if ($n -match 'RTX\s*5090') { return 245000 }
    if ($n -match 'RTX\s*5080') { return 135000 }
    if ($n -match 'RTX\s*5070\s*Ti') { return 98000 }
    if ($n -match 'RTX\s*5070') { return 76000 }
    if ($n -match 'RTX\s*5060\s*Ti') { return 62000 }
    if ($n -match 'RTX\s*5060') { return 50000 }

    # NVIDIA RTX 40 series (BD Multiplan/Bikroy)
    if ($n -match 'RTX\s*4090') { return 185000 }
    if ($n -match 'RTX\s*4080\s*Super') { return 118000 }
    if ($n -match 'RTX\s*4080') { return 108000 }
    if ($n -match 'RTX\s*4070\s*Ti\s*Super') { return 90000 }
    if ($n -match 'RTX\s*4070\s*Ti') { return 78000 }
    if ($n -match 'RTX\s*4070\s*Super') { return 69000 }
    if ($n -match 'RTX\s*4070') { return 60000 }
    if ($n -match 'RTX\s*4060\s*Ti') {
        if ($vram -ge 16) { return 50000 }
        return 44000
    }
    if ($n -match 'RTX\s*4060') { return 37500 }

    # NVIDIA RTX 30 series
    if ($n -match 'RTX\s*3090') { return 78000 }
    if ($n -match 'RTX\s*3080\s*Ti') { return 56000 }
    if ($n -match 'RTX\s*3080') { return 47000 }
    if ($n -match 'RTX\s*3070\s*Ti') { return 39000 }
    if ($n -match 'RTX\s*3070') { return 35000 }
    if ($n -match 'RTX\s*3060\s*Ti') { return 32000 }
    if ($n -match 'RTX\s*3060') {
        if ($vram -ge 12) { return 27500 }
        return 24500
    }
    if ($n -match 'RTX\s*3050') {
        if ($vram -ge 8) { return 19500 }
        return 16500
    }

    # NVIDIA RTX 20 & GTX 16/10/9/7 series
    if ($n -match 'RTX\s*2080\s*Ti') { return 32000 }
    if ($n -match 'RTX\s*2080') { return 26000 }
    if ($n -match 'RTX\s*2070\s*Super') { return 24500 }
    if ($n -match 'RTX\s*2070') { return 22000 }
    if ($n -match 'RTX\s*2060\s*Super') { return 22000 }
    if ($n -match 'RTX\s*2060') { return 18500 }

    if ($n -match 'GTX\s*1660\s*Ti') { return 15500 }
    if ($n -match 'GTX\s*1660\s*Super') { return 14500 }
    if ($n -match 'GTX\s*1660') { return 13000 }
    if ($n -match 'GTX\s*1650\s*Super') { return 12500 }
    if ($n -match 'GTX\s*1650') { return 11500 }

    if ($n -match 'GTX\s*1080\s*Ti') { return 18500 }
    if ($n -match 'GTX\s*1080') { return 14000 }
    if ($n -match 'GTX\s*1070\s*Ti|GTX\s*1070') { return 12000 }
    if ($n -match 'GTX\s*1060') {
        if ($vram -ge 6) { return 9500 }
        return 7500
    }
    if ($n -match 'GTX\s*1050\s*Ti') { return 7500 }
    if ($n -match 'GTX\s*1050') { return 5500 }
    if ($n -match 'GTX\s*970|GTX\s*980') { return 7000 }
    if ($n -match 'GTX\s*960|GTX\s*950|GTX\s*750\s*Ti') { return 4800 }
    if ($n -match 'GT\s*1030') { return 4500 }
    if ($n -match 'GT\s*730|GT\s*710') { return 2200 }

    # AMD Radeon RX series
    if ($n -match 'RX\s*9070\s*XT') { return 78000 }
    if ($n -match 'RX\s*9070') { return 66000 }
    if ($n -match 'RX\s*7900\s*XTX') { return 95000 }
    if ($n -match 'RX\s*7900\s*XT') { return 76000 }
    if ($n -match 'RX\s*7900\s*GRE|RX\s*7800\s*XT') { return 54000 }
    if ($n -match 'RX\s*7700\s*XT') { return 44000 }
    if ($n -match 'RX\s*7600\s*XT') { return 34000 }
    if ($n -match 'RX\s*7600') { return 28500 }

    if ($n -match 'RX\s*6950|RX\s*6900') { return 52000 }
    if ($n -match 'RX\s*6800\s*XT') { return 42000 }
    if ($n -match 'RX\s*6800') { return 37000 }
    if ($n -match 'RX\s*6750\s*XT|RX\s*6700\s*XT') { return 30000 }
    if ($n -match 'RX\s*6650\s*XT|RX\s*6600\s*XT') { return 23500 }
    if ($n -match 'RX\s*6600') { return 20500 }
    if ($n -match 'RX\s*6500\s*XT|RX\s*6400') { return 12500 }

    if ($n -match 'RX\s*5700\s*XT') { return 17500 }
    if ($n -match 'RX\s*5700|RX\s*5600\s*XT') { return 14500 }
    if ($n -match 'RX\s*5500\s*XT') { return 10500 }
    if ($n -match 'RX\s*590|RX\s*580') { return 8000 }
    if ($n -match 'RX\s*570|RX\s*480|RX\s*470') { return 6500 }
    if ($n -match 'RX\s*560|RX\s*550') { return 4500 }

    # Intel Arc Desktop
    if ($n -match 'Arc\s*B580') { return 31000 }
    if ($n -match 'Arc\s*B570') { return 26000 }
    if ($n -match 'Arc\s*A770') { return 27000 }
    if ($n -match 'Arc\s*A750') { return 21000 }
    if ($n -match 'Arc\s*A580|Arc\s*A380') { return 14000 }

    return 8000
}

function Get-LaptopBaseValuation {
    param($sys, $storDrives)
    $cpu   = $sys.CPU
    $ram   = [int]$sys.RAM
    $ramType = $sys.RAMType
    $brand = "$($sys.Manufacturer) $($sys.Model)"
    $gpu   = Parse-BestDiscreteGPU $sys.GPU $sys.VRAMMap
    $lines = [System.Collections.Generic.List[object]]::new()

    # 1. CPU + Platform Core Value (calibrated to 8GB RAM + 256/512GB SSD standard BD used laptop)
    $platVal = 14000
    $cpuLabel = 'Standard Laptop Platform'

    if ($cpu -match 'Core\(TM\)\s*Ultra\s*(\d)\s*(\d)\d{2}([A-Z]*)') {
        $tier = [int]$Matches[1]; $ser = [int]$Matches[2]; $suf = $Matches[3]
        $baseT = switch ($tier) { 5 { 54000 } 7 { 68000 } 9 { 86000 } default { 52000 } }
        if ($ser -ge 2) { $baseT += 10000 }
        if ($suf -match 'H|HX') { $baseT += 6000 }
        $platVal = $baseT
        $cpuLabel = "Intel Core Ultra $tier (Series $ser)"
    }
    elseif ($cpu -match 'Core\(TM\)\s*([3579])\s*(\d{3})([A-Z]*)') {
        $tier = [int]$Matches[1]; $suf = $Matches[3]
        $platVal = switch ($tier) { 3 { 36000 } 5 { 47000 } 7 { 58000 } 9 { 70000 } default { 42000 } }
        if ($suf -match 'H') { $platVal += 5000 }
        $cpuLabel = "Intel Core $tier Series 1/2"
    }
    elseif ($cpu -match 'i([3579])-(\d{4,5})([A-Z0-9]*)') {
        $tier = [int]$Matches[1]
        $num  = $Matches[2]
        $suf  = $Matches[3]
        $gen  = if ($num.Length -eq 5) { [int]$num.Substring(0,2) } else { [int]$num.Substring(0,1) }

        # Non-linear BD market curve for i5 U-series baseline (8GB/256-512GB)
        $i5Map = @{
            3=11000; 4=12500; 5=14500; 6=17500; 7=19500;
            8=24500; 9=27500; 10=31000; 11=36500;
            12=43500; 13=49500; 14=56000
        }
        $gBase = if ($i5Map.ContainsKey($gen)) { $i5Map[$gen] } elseif ($gen -gt 14) { 60000 } else { 10000 }
        $tierMult = switch ($tier) { 3 { 0.80 } 5 { 1.00 } 7 { 1.18 } 9 { 1.38 } default { 1.00 } }
        $sufMult  = if ($suf -match 'HX|HK') { 1.18 } elseif ($suf -match 'H') { 1.12 } elseif ($suf -match 'P') { 1.05 } else { 1.00 }

        $platVal  = [math]::Round($gBase * $tierMult * $sufMult)
        $cpuLabel = "Intel Core i$tier ${gen}th Gen ($suf)"
    }
    elseif ($cpu -match 'Ryzen\s*AI\s*(\d)') {
        $tier = [int]$Matches[1]
        $platVal = switch ($tier) { 5 { 60000 } 7 { 74000 } 9 { 92000 } default { 65000 } }
        $cpuLabel = "AMD Ryzen AI $tier"
    }
    elseif ($cpu -match 'Ryzen\s*([3579])\s*(?:PRO\s*)?(\d)(\d)(\d{2})([A-Z]*)') {
        $tier = [int]$Matches[1]
        $genDigit = [int]$Matches[2]
        $archDigit = [int]$Matches[3]
        $suf  = $Matches[5]

        # Handle AMD 7000/8000 naming (7x20 is Zen2 budget, 7x30/7x35 is Zen3+, 7x40/8x40 is Zen4)
        $effGen = $genDigit
        if ($genDigit -eq 7 -and $archDigit -eq 2) { $effGen = 4 }
        elseif ($genDigit -eq 7 -and $archDigit -eq 3) { $effGen = 6 }

        $r5Map = @{
            2=16500; 3=21000; 4=26500; 5=32000;
            6=38500; 7=45500; 8=52000; 9=58000
        }
        $gBase = if ($r5Map.ContainsKey($effGen)) { $r5Map[$effGen] } elseif ($effGen -gt 9) { 62000 } else { 15000 }
        $tierMult = switch ($tier) { 3 { 0.80 } 5 { 1.00 } 7 { 1.17 } 9 { 1.35 } default { 1.00 } }
        $sufMult  = if ($suf -match 'HX') { 1.17 } elseif ($suf -match 'H|HS') { 1.10 } else { 1.00 }

        $platVal  = [math]::Round($gBase * $tierMult * $sufMult)
        $cpuLabel = "AMD Ryzen $tier ${genDigit}000 ($suf)"
    }
    elseif ($cpu -match 'Xeon') {
        $platVal = 36000
        $cpuLabel = 'Intel Xeon Mobile Workstation'
    }
    elseif ($cpu -match 'N100|N200|N305|N95') {
        $platVal = 20000
        $cpuLabel = 'Intel N-Series Efficiency Platform'
    }
    elseif ($cpu -match 'Celeron|Pentium|Athlon|Atom') {
        $platVal = 12500
        $cpuLabel = 'Entry-Level Laptop Platform'
    }

    $lines.Add([PSCustomObject]@{ Item = "Laptop Platform ($cpuLabel)"; Amount = $platVal })

    # 2. Brand & Product Line BD Market Liquidity Multiplier
    $brandMult = 1.00
    $brandTier = 'Standard Consumer'
    if ($brand -match 'ThinkPad\s*(X1|P1|P14|P15|P16|T14|T15|T16|T480|T490)|XPS|Precision|EliteBook|ZBook|Spectre|ROG|Zephyrus|Strix|Legion|Razer|Surface\s*(Laptop|Book|Pro)|MacBook|Gram|ThinkPad\s*X') {
        $brandMult = 1.14
        $brandTier = 'Premium Business / Flagship (+14%)'
    }
    elseif ($brand -match 'ThinkPad|Latitude|ProBook|Envy|Omen|Victus|TUF|ZenBook|LOQ|Yoga|ThinkBook|Predator|Nitro|Swift|Stealth|Raider|Creator|Prestige|Aero|Aorus|G15|G16') {
        $brandMult = 1.05
        $brandTier = 'Business / Mainstream Gaming (+5%)'
    }
    elseif ($brand -match 'Walton|Chuwi|Teclast|Avita|Infinix|itel|Jumper|BMAX') {
        $brandMult = 0.86
        $brandTier = 'Budget / Lower BD Resale Liquidity (-14%)'
    }

    $brandAdj = [math]::Round($platVal * ($brandMult - 1.0))
    if ($brandAdj -ne 0) {
        $lines.Add([PSCustomObject]@{ Item = "Brand & Series Tier ($brandTier)"; Amount = $brandAdj })
    }

    # 3. Discrete GPU Value (Hybrid-Safe)
    $gpuVal = Get-LaptopGPUValueBDT $gpu
    if ($gpuVal -gt 0) {
        $vStr = if ($gpu.VRAM_GB -gt 0) { " ($($gpu.VRAM_GB)GB)" } else { '' }
        $lines.Add([PSCustomObject]@{ Item = "Dedicated GPU ($($gpu.Name)$vStr)"; Amount = $gpuVal })
    }

    # 4. RAM Delta (relative to tier baseline: 16GB for RTX 40/50 gaming, 8GB otherwise)
    $ramBase = if ($gpu.HasDiscrete -and $gpu.Name -match 'RTX\s*[45]0') { 16 } else { 8 }
    $ramDelta = 0
    $perGB = if ($ramType -match 'DDR5') { 400 } elseif ($ramType -match 'DDR3') { 150 } else { 260 }
    if ($ram -gt $ramBase) {
        $ramDelta = [math]::Round(($ram - $ramBase) * $perGB)
        $lines.Add([PSCustomObject]@{ Item = "Extra RAM ($ram GB $ramType vs ${ramBase}GB base)"; Amount = $ramDelta })
    } elseif ($ram -gt 0 -and $ram -lt $ramBase) {
        $ramDelta = -2000
        $lines.Add([PSCustomObject]@{ Item = "Below-Standard RAM ($ram GB vs ${ramBase}GB base)"; Amount = $ramDelta })
    }

    # 5. Internal Storage Delta (Fixed BusType NVMe vs SATA vs HDD, excludes USB!)
    $internalDrives = @($storDrives | Where-Object { $_.BusType -ne 'USB' })
    $totalSSD_GB = 0
    $totalNVMe_GB = 0
    $totalHDD_GB = 0
    foreach ($d in $internalDrives) {
        if ($d.BusType -eq 'NVMe') { $totalNVMe_GB += $d.Size }
        elseif ($d.MediaType -eq 'SSD') { $totalSSD_GB += $d.Size }
        else { $totalHDD_GB += $d.Size }
    }
    $storDelta = 0
    $totalFastGB = $totalNVMe_GB + $totalSSD_GB
    if ($totalFastGB -eq 0 -and $totalHDD_GB -gt 0) {
        $storDelta = -2500
        $lines.Add([PSCustomObject]@{ Item = "HDD Only (No SSD installed)"; Amount = $storDelta })
    } else {
        # Baseline is 256GB for <30k laptops, 512GB for >=30k laptops
        $baseGB = if (($platVal + $gpuVal) -ge 38000) { 512 } else { 256 }
        if ($totalFastGB -gt ($baseGB + 100)) {
            $extraGB = $totalFastGB - $baseGB
            $rate = if ($totalNVMe_GB -gt 0) { 5.2 } else { 4.0 }
            $storDelta = [math]::Round($extraGB * $rate)
            $lines.Add([PSCustomObject]@{ Item = "Extra SSD/NVMe Storage (${totalFastGB}GB total)"; Amount = $storDelta })
        }
        if ($totalHDD_GB -ge 400) {
            $hddAdd = [math]::Round(($totalHDD_GB / 1000) * 1600)
            $storDelta += $hddAdd
            $lines.Add([PSCustomObject]@{ Item = "Secondary HDD (${totalHDD_GB}GB)"; Amount = $hddAdd })
        }
    }

    # 6. Display Resolution & Refresh Rate Adjustment
    $dispAdj = 0
    $resW = [int]$sys.DisplayW
    $resH = [int]$sys.DisplayH
    $hz   = [int]$sys.RefreshHz
    if ($resW -ge 3200) {
        $dispAdj += 7500
        $lines.Add([PSCustomObject]@{ Item = "4K / UHD Display (${resW}x${resH})"; Amount = 7500 })
    } elseif ($resW -ge 2400) {
        $dispAdj += 4500
        $lines.Add([PSCustomObject]@{ Item = "2K / QHD Display (${resW}x${resH})"; Amount = 4500 })
    } elseif ($resW -gt 0 -and $resW -lt 1600) {
        $dispAdj -= 2000
        $lines.Add([PSCustomObject]@{ Item = "HD 768p Panel (${resW}x${resH})"; Amount = -2000 })
    }
    if ($hz -ge 165) {
        $dispAdj += 4000
        $lines.Add([PSCustomObject]@{ Item = "High-Refresh Display (${hz}Hz)"; Amount = 4000 })
    } elseif ($hz -ge 120) {
        $dispAdj += 2500
        $lines.Add([PSCustomObject]@{ Item = "Gaming Refresh Display (${hz}Hz)"; Amount = 2500 })
    }

    $totalBase = $platVal + $brandAdj + $gpuVal + $ramDelta + $storDelta + $dispAdj
    if ($totalBase -lt 7000) { $totalBase = 7000 }
    if ($totalBase -gt 450000) { $totalBase = 450000 }
    $totalBase = [math]::Round($totalBase / 500) * 500

    return @{
        BaseValue = $totalBase
        Breakdown = $lines
        BestGPU   = $gpu
    }
}

function Get-DesktopBaseValuation {
    param($sys, $storDrives)
    $cpu     = $sys.CPU
    $board   = "$($sys.BoardManuf) $($sys.BoardModel)"
    $ram     = [int]$sys.RAM
    $ramType = $sys.RAMType
    $gpu     = Parse-BestDiscreteGPU $sys.GPU $sys.VRAMMap
    $lines   = [System.Collections.Generic.List[object]]::new()

    # 1. Desktop CPU Used BD Market Value
    $cpuVal = 4000
    $cpuLabel = $cpu
    if ($cpu -match 'Core\(TM\)\s*Ultra\s*([579])\s*(\d{3})([A-Z]*)') {
        $tier = [int]$Matches[1]
        $cpuVal = switch ($tier) { 5 { 24000 } 7 { 36000 } 9 { 52000 } default { 24000 } }
    }
    elseif ($cpu -match 'i([3579])-(\d{4,5})([A-Z]*)') {
        $tier = [int]$Matches[1]; $num = $Matches[2]; $suf = $Matches[3]
        $gen  = if ($num.Length -eq 5) { [int]$num.Substring(0,2) } else { [int]$num.Substring(0,1) }
        # Desktop i5 BD used market prices
        $i5Desk = @{
            2=1500; 3=1800; 4=2500; 5=3000; 6=3800; 7=4500;
            8=6200; 9=7200; 10=8200; 11=9200;
            12=11000; 13=14500; 14=17500
        }
        $gBase = if ($i5Desk.ContainsKey($gen)) { $i5Desk[$gen] } elseif ($gen -gt 14) { 20000 } else { 1200 }
        $tMult = switch ($tier) { 3 { 0.62 } 5 { 1.00 } 7 { 1.55 } 9 { 2.25 } default { 1.00 } }
        $sMult = if ($suf -match 'KS|K$') { 1.18 } elseif ($suf -match 'KF') { 1.10 } elseif ($suf -match 'F$') { 0.94 } else { 1.00 }
        $cpuVal = [math]::Round(($gBase * $tMult * $sMult) / 100) * 100
    }
    elseif ($cpu -match 'Ryzen\s*([3579])\s*(\d)(\d{3})([A-Z0-9]*)') {
        $tier = [int]$Matches[1]; $gen = [int]$Matches[2]; $sub = [int]$Matches[3]; $suf = $Matches[4]
        # Desktop Ryzen 5 BD used market prices
        $r5Desk = @{ 1=3800; 2=4800; 3=6500; 4=7200; 5=9200; 7=15500; 8=16500; 9=21000 }
        $gBase = if ($r5Desk.ContainsKey($gen)) { $r5Desk[$gen] } elseif ($gen -gt 9) { 22000 } else { 3500 }
        $tMult = switch ($tier) { 3 { 0.65 } 5 { 1.00 } 7 { 1.55 } 9 { 2.20 } default { 1.00 } }
        $sMult = 1.00
        if ($suf -match 'X3D') { $sMult = 1.45 }
        elseif ($suf -match 'G|GT') { $sMult = 1.06 } # High BD demand for APUs (5600G/8600G)
        elseif ($suf -match 'X') { $sMult = 1.08 }
        $cpuVal = [math]::Round(($gBase * $tMult * $sMult) / 100) * 100
    }
    elseif ($cpu -match 'Xeon') { $cpuVal = 5500 }
    elseif ($cpu -match 'Pentium|Celeron|Athlon') { $cpuVal = 2000 }

    $lines.Add([PSCustomObject]@{ Item = "Processor ($($cpu.Trim()))"; Amount = $cpuVal })

    # 2. Motherboard Chipset Used BD Value
    $moboVal = 5500
    $moboTag = $sys.BoardModel
    if ($board -match 'X870|Z890') { $moboVal = 24000 }
    elseif ($board -match 'X670|Z790') { $moboVal = 19500 }
    elseif ($board -match 'Z690|X570|B850') { $moboVal = 15500 }
    elseif ($board -match 'B650') { $moboVal = 13500 }
    elseif ($board -match 'B760|A620') { $moboVal = 11000 }
    elseif ($board -match 'B660|Z590|Z490') { $moboVal = 9500 }
    elseif ($board -match 'B550|B560') { $moboVal = 9000 }
    elseif ($board -match 'H610|B460|B450') { $moboVal = 6500 }
    elseif ($board -match 'A520|H510|H410|B365|B360') { $moboVal = 5200 }
    elseif ($board -match 'A320|H310|B250') { $moboVal = 4200 }
    elseif ($board -match 'H110|B150') { $moboVal = 3500 }
    elseif ($board -match 'H81|B85') { $moboVal = 2500 }
    elseif ($board -match 'H61|G41') { $moboVal = 1800 }
    elseif ($sys.Manufacturer -match 'Dell|HP|Lenovo') { $moboVal = 4000 }

    # Premium board brand bump (ROG/AORUS/MAG/TUF)
    if ($board -match 'ROG|STRIX|AORUS|CARBON|TOMAHAWK|MORTAR|TUF|STEEL LEGEND') {
        $moboVal += 2000
    }
    $lines.Add([PSCustomObject]@{ Item = "Motherboard ($moboTag)"; Amount = $moboVal })

    # 3. Desktop RAM Used BD Value
    $perGB = if ($ramType -match 'DDR5') { 420 } elseif ($ramType -match 'DDR3') { 140 } else { 260 }
    $ramVal = [math]::Round(($ram * $perGB) / 100) * 100
    if ($ramVal -lt 500 -and $ram -gt 0) { $ramVal = 500 }
    $lines.Add([PSCustomObject]@{ Item = "Memory ($ram GB $ramType)"; Amount = $ramVal })

    # 4. Desktop Discrete GPU Used BD Value
    $gpuVal = Get-DesktopGPUValueBDT $gpu
    if ($gpuVal -gt 0) {
        $vStr = if ($gpu.VRAM_GB -gt 0) { " ($($gpu.VRAM_GB)GB)" } else { '' }
        $lines.Add([PSCustomObject]@{ Item = "Graphics Card ($($gpu.Name)$vStr)"; Amount = $gpuVal })
    } else {
        $lines.Add([PSCustomObject]@{ Item = "Graphics (Integrated / APU)"; Amount = 0 })
    }

    # 5. Internal Storage Drives Used BD Value (per-drive, excludes USB)
    $internalDrives = @($storDrives | Where-Object { $_.BusType -ne 'USB' })
    $storVal = 0
    foreach ($d in $internalDrives) {
        $sz = [int]$d.Size
        $dv = 0
        if ($d.BusType -eq 'NVMe') {
            if ($sz -ge 1800) { $dv = 10500 }
            elseif ($sz -ge 900) { $dv = 5500 }
            elseif ($sz -ge 450) { $dv = 3200 }
            elseif ($sz -ge 220) { $dv = 1900 }
            else { $dv = 1200 }
        } elseif ($d.MediaType -eq 'SSD') {
            if ($sz -ge 1800) { $dv = 8500 }
            elseif ($sz -ge 900) { $dv = 4500 }
            elseif ($sz -ge 450) { $dv = 2600 }
            elseif ($sz -ge 220) { $dv = 1500 }
            else { $dv = 900 }
        } else {
            # HDD
            if ($sz -ge 3500) { $dv = 5000 }
            elseif ($sz -ge 1800) { $dv = 2800 }
            elseif ($sz -ge 900) { $dv = 1700 }
            else { $dv = 900 }
        }
        $storVal += $dv
    }
    $lines.Add([PSCustomObject]@{ Item = "Internal Storage ($($internalDrives.Count) drive(s))"; Amount = $storVal })

    $coreSum = $cpuVal + $moboVal + $ramVal + $gpuVal + $storVal
    if ($coreSum -lt 4500) { $coreSum = 4500 }
    $coreSum = [math]::Round($coreSum / 500) * 500

    return @{
        BaseValue = $coreSum
        Breakdown = $lines
        BestGPU   = $gpu
    }
}

function Calc-FinalValuation {
    param(
        [string]$deviceType,
        $baseResult,
        $batInfo,
        $storDrives,
        $surveyData,
        [double]$retailOverride = 0
    )

    $baseVal = [double]$baseResult.BaseValue
    $auditLines = [System.Collections.Generic.List[object]]::new()
    foreach ($ln in $baseResult.Breakdown) { $auditLines.Add($ln) }

    # Optional Retail-Price Anchor blending (if user enters current Star Tech / Ryans new price)
    if ($retailOverride -ge 10000) {
        $anchored = [math]::Round(($retailOverride * 0.68) / 500) * 500
        $diff = $anchored - $baseVal
        $baseVal = $anchored
        $auditLines.Add([PSCustomObject]@{ Item = "Retail Anchor Adjustment (New: Tk $('{0:N0}' -f $retailOverride))"; Amount = $diff })
    }

    $storScore = Calc-StorageScore $storDrives
    $deductions = 0
    $additions  = 0

    if ($deviceType -eq 'Laptop') {
        # Battery repair-cost-anchored deduction (real BD Dhaka replacement pricing!)
        $batPct = if ($batInfo -and $batInfo.HealthPct -ge 0) { [double]$batInfo.HealthPct } else { 75 }
        $batReplCost = if ($baseVal -ge 65000) { 5500 } elseif ($baseVal -ge 35000) { 4200 } else { 3200 }
        $batDed = 0
        if ($batPct -lt 45) { $batDed = $batReplCost }
        elseif ($batPct -lt 65) { $batDed = [math]::Round(($batReplCost * 0.72) / 100) * 100 }
        elseif ($batPct -lt 80) { $batDed = [math]::Round(($batReplCost * 0.35) / 100) * 100 }
        if ($batDed -gt 0) {
            $deductions += $batDed
            $auditLines.Add([PSCustomObject]@{ Item = "Battery Wear Deduction ($batPct% health)"; Amount = -$batDed })
        }

        # Storage SMART health deduction
        $storDed = 0
        if ($storScore -lt 45) { $storDed = 4000 }
        elseif ($storScore -lt 70) { $storDed = 1800 }
        if ($storDed -gt 0) {
            $deductions += $storDed
            $auditLines.Add([PSCustomObject]@{ Item = "Storage Wear / SMART Warning ($storScore/100)"; Amount = -$storDed })
        }

        # Physical & Functional Survey (percentage + fixed repair floors)
        $pctAdj = ($surveyData.ScreenPct + $surveyData.BodyPct + $surveyData.KeyPct +
                   $surveyData.PortPct + $surveyData.CamSpkPct + $surveyData.AccPct + $surveyData.RepairPct)
        $surveyMoney = [math]::Round(($baseVal * ($pctAdj / 100.0)) / 100) * 100
        if ($surveyMoney -ne 0) {
            if ($surveyMoney -gt 0) { $additions += $surveyMoney } else { $deductions += [math]::Abs($surveyMoney) }
            $auditLines.Add([PSCustomObject]@{ Item = "Condition, Accessories & History ($($pctAdj)%)"; Amount = $surveyMoney })
        }

        $fairMid = $baseVal + $additions - $deductions
        $diagScore = [math]::Round(($batPct * 0.55 + $storScore * 0.45), 0)
        $condScore = $surveyData.ConditionScore
        $overallPct = [math]::Round(($diagScore * 0.45 + $condScore * 0.55), 1)
    }
    else {
        # DESKTOP ENGINE: Add user-declared PSU + Casing/Cooling + Monitor!
        $psuAdd  = [double]$surveyData.PSUAdd
        $caseAdd = [double]$surveyData.CaseAdd
        $monAdd  = [double]$surveyData.MonitorAdd

        if ($psuAdd -gt 0)  { $additions += $psuAdd;  $auditLines.Add([PSCustomObject]@{ Item = "Power Supply ($($surveyData.PSULabel))"; Amount = $psuAdd }) }
        if ($caseAdd -gt 0) { $additions += $caseAdd; $auditLines.Add([PSCustomObject]@{ Item = "Casing & Cooling ($($surveyData.CaseLabel))"; Amount = $caseAdd }) }
        if ($monAdd -gt 0)  { $additions += $monAdd;  $auditLines.Add([PSCustomObject]@{ Item = "Included Monitor ($($surveyData.MonLabel))"; Amount = $monAdd }) }

        $grossDesktop = $baseVal + $additions

        # Complete PC Bundle Liquidity Factor (-8% vs buying individual parts separately)
        $bundleDisc = [math]::Round(($grossDesktop * 0.08) / 100) * 100
        $deductions += $bundleDisc
        $auditLines.Add([PSCustomObject]@{ Item = "Complete Build Resale Liquidity (-8%)"; Amount = -$bundleDisc })

        # Storage SMART health deduction
        $storDed = 0
        if ($storScore -lt 45) { $storDed = 3500 }
        elseif ($storScore -lt 70) { $storDed = 1500 }
        if ($storDed -gt 0) {
            $deductions += $storDed
            $auditLines.Add([PSCustomObject]@{ Item = "Storage Wear / SMART Warning ($storScore/100)"; Amount = -$storDed })
        }

        # Desktop physical, stability, rust/humidity, warranty & repair survey
        $pctAdj = ($surveyData.StabilityPct + $surveyData.DustRustPct + $surveyData.WarrantyPct + $surveyData.RepairPct)
        $surveyMoney = [math]::Round(($grossDesktop * ($pctAdj / 100.0)) / 100) * 100
        if ($surveyMoney -ne 0) {
            if ($surveyMoney -gt 0) { $additions += $surveyMoney } else { $deductions += [math]::Abs($surveyMoney) }
            $auditLines.Add([PSCustomObject]@{ Item = "Condition, Thermals & Warranty ($($pctAdj)%)"; Amount = $surveyMoney })
        }

        $fairMid = $baseVal + $additions - $deductions
        $diagScore = $storScore # Desktops have no battery -- never penalize for missing battery!
        $condScore = $surveyData.ConditionScore
        $overallPct = [math]::Round(($diagScore * 0.35 + $condScore * 0.65), 1)
    }

    if ($fairMid -lt 4000) { $fairMid = 4000 }

    $quickSale = [math]::Round(($fairMid * 0.84) / 100) * 100
    $directMin = [math]::Round(($fairMid * 0.94) / 100) * 100
    $directMax = [math]::Round(($fairMid * 1.05) / 100) * 100
    $askCeil   = [math]::Round(($fairMid * 1.11) / 100) * 100

    return @{
        FairMid    = [math]::Round($fairMid / 100) * 100
        QuickSale  = $quickSale
        Min        = $directMin
        Max        = $directMax
        AskCeiling = $askCeil
        OverallPct = $overallPct
        DiagScore  = $diagScore
        CondScore  = $condScore
        AuditLines = $auditLines
    }
}

# ---------------------------------------------------------------------------
# XAML  --  HK-Tool v2.0 (Device-Aware WPF UI, Zero Emojis, Segoe MDL2 Icons)
# ---------------------------------------------------------------------------
[xml]$xaml = @'
<Window
  xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
  xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
  Title="Humayoun Kobir Tool — BD Hardware Diagnostic &amp; Valuation"
  Width="1080" Height="800"
  MinWidth="940" MinHeight="680"
  WindowStartupLocation="CenterScreen"
  Background="{DynamicResource AppBg}"
  Foreground="{DynamicResource TextMain}"
  FontFamily="Segoe UI Variable Display, Segoe UI, sans-serif"
  SnapsToDevicePixels="True"
  UseLayoutRounding="True">

  <Window.Resources>
    <SolidColorBrush x:Key="AppBg" Color="#090B0A"/>
    <SolidColorBrush x:Key="CardBg" Color="#111614"/>
    <SolidColorBrush x:Key="BorderCol" Color="#1F2925"/>
    <SolidColorBrush x:Key="TextMain" Color="#F4F7F5"/>
    <SolidColorBrush x:Key="TextSec" Color="#A3B3AC"/>
    <SolidColorBrush x:Key="TextMuted" Color="#6F8078"/>
    <SolidColorBrush x:Key="TextDark" Color="#3E4C46"/>
    <SolidColorBrush x:Key="BtnBg" Color="#10B981"/>
    <SolidColorBrush x:Key="BtnHover" Color="#34D399"/>
    <SolidColorBrush x:Key="BtnPress" Color="#059669"/>
    <SolidColorBrush x:Key="BtnText" Color="#04150E"/>
    <SolidColorBrush x:Key="PopupBg" Color="#141A17"/>
    <SolidColorBrush x:Key="PopupHover" Color="#1E2723"/>
    <SolidColorBrush x:Key="BarBg" Color="#1F2925"/>
    <SolidColorBrush x:Key="BarFg" Color="#10B981"/>
    <SolidColorBrush x:Key="AccentGreen" Color="#10B981"/>
    <SolidColorBrush x:Key="AccentAmber" Color="#F59E0B"/>
    <SolidColorBrush x:Key="BadgeBg" Color="#132A21"/>

    <Style x:Key="Card" TargetType="Border">
      <Setter Property="Background"       Value="{DynamicResource CardBg}"/>
      <Setter Property="BorderBrush"      Value="{DynamicResource BorderCol}"/>
      <Setter Property="BorderThickness"  Value="1"/>
      <Setter Property="CornerRadius"     Value="14"/>
      <Setter Property="Padding"          Value="24"/>
    </Style>

    <Style x:Key="FieldLabel" TargetType="TextBlock">
      <Setter Property="FontSize"    Value="11"/>
      <Setter Property="FontWeight"  Value="Bold"/>
      <Setter Property="Foreground"  Value="{DynamicResource TextMuted}"/>
      <Setter Property="Margin"      Value="0,0,0,6"/>
    </Style>

    <Style x:Key="BigNum" TargetType="TextBlock">
      <Setter Property="FontSize"   Value="32"/>
      <Setter Property="FontWeight" Value="Bold"/>
      <Setter Property="Foreground" Value="{DynamicResource TextMain}"/>
      <Setter Property="Margin"     Value="0,0,0,4"/>
    </Style>

    <Style x:Key="BodyText" TargetType="TextBlock">
      <Setter Property="FontSize"      Value="14"/>
      <Setter Property="Foreground"    Value="{DynamicResource TextSec}"/>
      <Setter Property="TextWrapping"  Value="Wrap"/>
    </Style>

    <Style x:Key="PrimaryBtn" TargetType="Button">
      <Setter Property="Background"      Value="{DynamicResource BtnBg}"/>
      <Setter Property="Foreground"      Value="{DynamicResource BtnText}"/>
      <Setter Property="FontWeight"      Value="Bold"/>
      <Setter Property="FontSize"        Value="13"/>
      <Setter Property="Padding"         Value="26,12"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="Cursor"          Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border Name="Bd" Background="{TemplateBinding Background}" CornerRadius="9" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="{DynamicResource BtnHover}"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="{DynamicResource BtnPress}"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False">
                <Setter TargetName="Bd" Property="Background" Value="{DynamicResource BarBg}"/>
                <Setter Property="Foreground" Value="{DynamicResource TextMuted}"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="SecondaryBtn" TargetType="Button">
      <Setter Property="Background"      Value="{DynamicResource PopupBg}"/>
      <Setter Property="Foreground"      Value="{DynamicResource TextMain}"/>
      <Setter Property="BorderBrush"     Value="{DynamicResource BorderCol}"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="FontWeight"      Value="SemiBold"/>
      <Setter Property="FontSize"        Value="13"/>
      <Setter Property="Padding"         Value="20,11"/>
      <Setter Property="Cursor"          Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="9" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="{DynamicResource PopupHover}"/>
                <Setter TargetName="Bd" Property="BorderBrush" Value="{DynamicResource AccentGreen}"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="DarkCombo" TargetType="ComboBox">
      <Setter Property="Background" Value="{DynamicResource CardBg}"/>
      <Setter Property="Foreground" Value="{DynamicResource TextMain}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource BorderCol}"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Padding" Value="12,9"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ComboBox">
            <Grid>
              <ToggleButton x:Name="ToggleButton" Focusable="false"
                            IsChecked="{Binding Path=IsDropDownOpen,Mode=TwoWay,RelativeSource={RelativeSource TemplatedParent}}"
                            ClickMode="Press">
                <ToggleButton.Template>
                  <ControlTemplate TargetType="ToggleButton">
                    <Border x:Name="Bd" Background="{DynamicResource PopupBg}" BorderBrush="{DynamicResource BorderCol}" BorderThickness="1" CornerRadius="8">
                      <Grid>
                        <Grid.ColumnDefinitions>
                          <ColumnDefinition />
                          <ColumnDefinition Width="34" />
                        </Grid.ColumnDefinitions>
                        <Path Grid.Column="1" HorizontalAlignment="Center" VerticalAlignment="Center"
                              Data="M 0 0 L 5 5 L 10 0 Z" Fill="{DynamicResource TextMuted}" />
                      </Grid>
                    </Border>
                    <ControlTemplate.Triggers>
                      <Trigger Property="IsMouseOver" Value="True">
                        <Setter Property="Background" Value="{DynamicResource PopupHover}" TargetName="Bd" />
                        <Setter Property="BorderBrush" Value="{DynamicResource AccentGreen}" TargetName="Bd" />
                      </Trigger>
                    </ControlTemplate.Triggers>
                  </ControlTemplate>
                </ToggleButton.Template>
              </ToggleButton>
              <ContentPresenter x:Name="ContentSite" IsHitTestVisible="False"
                                Content="{TemplateBinding SelectionBoxItem}"
                                ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}"
                                Margin="12,9,34,9" VerticalAlignment="Center" HorizontalAlignment="Left" />
              <Popup x:Name="Popup" Placement="Bottom" IsOpen="{TemplateBinding IsDropDownOpen}"
                     AllowsTransparency="True" Focusable="False" PopupAnimation="Slide">
                <Grid x:Name="DropDown" SnapsToDevicePixels="True" MinWidth="{TemplateBinding ActualWidth}" MaxHeight="{TemplateBinding MaxDropDownHeight}">
                  <Border x:Name="DropDownBorder" Background="{DynamicResource PopupBg}" BorderThickness="1" BorderBrush="{DynamicResource BorderCol}" CornerRadius="8" Margin="0,4,0,10"/>
                  <ScrollViewer Margin="1,5,1,11" SnapsToDevicePixels="True">
                    <StackPanel IsItemsHost="True" KeyboardNavigation.DirectionalNavigation="Contained" />
                  </ScrollViewer>
                </Grid>
              </Popup>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
      <Setter Property="ItemContainerStyle">
        <Setter.Value>
          <Style TargetType="ComboBoxItem">
            <Setter Property="Background" Value="{DynamicResource PopupBg}"/>
            <Setter Property="Foreground" Value="{DynamicResource TextMain}"/>
            <Setter Property="Padding" Value="12,10"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Style.Triggers>
              <Trigger Property="IsHighlighted" Value="True">
                <Setter Property="Background" Value="{DynamicResource PopupHover}"/>
              </Trigger>
            </Style.Triggers>
          </Style>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="SlimBar" TargetType="ProgressBar">
      <Setter Property="Background"      Value="{DynamicResource BarBg}"/>
      <Setter Property="Foreground"      Value="{DynamicResource BarFg}"/>
      <Setter Property="Height"          Value="8"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="Maximum"         Value="100"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ProgressBar">
            <Border Background="{TemplateBinding Background}" CornerRadius="4">
              <Grid>
                <Border Name="PART_Track"/>
                <Border Name="PART_Indicator" Background="{TemplateBinding Foreground}" CornerRadius="4" HorizontalAlignment="Left" />
              </Grid>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="TabItem">
      <Setter Property="FontSize"   Value="14"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Foreground" Value="{DynamicResource TextMuted}"/>
      <Setter Property="Padding"    Value="0"/>
      <Setter Property="Cursor"     Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="TabItem">
            <Border Name="Bd" Padding="20,14" BorderThickness="0,0,0,2" BorderBrush="Transparent" Background="Transparent" Margin="0,0,6,0">
              <ContentPresenter ContentSource="Header" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsSelected" Value="True">
                <Setter TargetName="Bd" Property="BorderBrush" Value="{DynamicResource AccentGreen}"/>
                <Setter Property="Foreground" Value="{DynamicResource TextMain}"/>
              </Trigger>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter Property="Foreground" Value="{DynamicResource TextMain}"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="TabControl">
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="TabControl">
            <Grid>
              <Grid.RowDefinitions>
                <RowDefinition Height="Auto"/>
                <RowDefinition Height="*"/>
              </Grid.RowDefinitions>
              <Border Grid.Row="0" Background="{DynamicResource CardBg}" BorderBrush="{DynamicResource BorderCol}" BorderThickness="0,0,0,1">
                <TabPanel IsItemsHost="True" Background="Transparent" Margin="24,0,0,0"/>
              </Border>
              <Border Grid.Row="1" Background="Transparent">
                <ContentPresenter ContentSource="SelectedContent"/>
              </Border>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <Grid>
    <Grid.RowDefinitions>
      <RowDefinition Height="64"/>
      <RowDefinition Height="*"/>
      <RowDefinition Height="40"/>
    </Grid.RowDefinitions>

    <!-- Header -->
    <Border Grid.Row="0" Background="{DynamicResource CardBg}" BorderBrush="{DynamicResource BorderCol}" BorderThickness="0,0,0,1">
      <Grid Margin="28,0">
        <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
          <Border Width="34" Height="34" CornerRadius="9" Margin="0,0,14,0">
            <Border.Background>
              <ImageBrush ImageSource="https://raw.githubusercontent.com/humayunk45423/HK-Tool/main/logo.png" Stretch="UniformToFill"/>
            </Border.Background>
          </Border>
          <TextBlock Text="Humayoun Kobir Tool" FontSize="17" FontWeight="Bold" Foreground="{DynamicResource TextMain}" VerticalAlignment="Center"/>
          <Border Background="{DynamicResource BadgeBg}" CornerRadius="6" Margin="10,0,0,0" Padding="8,3" BorderBrush="{DynamicResource BorderCol}" BorderThickness="1">
            <TextBlock Text="v2.0 BD" FontSize="11" FontWeight="Bold" Foreground="{DynamicResource AccentGreen}" FontFamily="Consolas"/>
          </Border>
          <Border Name="BadgeDevice" Background="{DynamicResource PopupBg}" CornerRadius="6" Margin="10,0,0,0" Padding="10,3" BorderBrush="{DynamicResource BorderCol}" BorderThickness="1" Visibility="Collapsed">
            <StackPanel Orientation="Horizontal">
              <TextBlock Name="IconDevice" Text="&#xE7F8;" FontFamily="Segoe MDL2 Assets" FontSize="12" Foreground="{DynamicResource AccentGreen}" VerticalAlignment="Center" Margin="0,0,6,0"/>
              <TextBlock Name="LblDeviceBadge" Text="DETECTED" FontSize="11" FontWeight="Bold" Foreground="{DynamicResource TextMain}" FontFamily="Consolas" VerticalAlignment="Center"/>
            </StackPanel>
          </Border>
        </StackPanel>

        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
          <Button Name="BtnTheme" Content="&#xE706;" FontFamily="Segoe MDL2 Assets" FontSize="15" Width="36" Height="36"
                  Background="{DynamicResource PopupBg}" BorderBrush="{DynamicResource BorderCol}" BorderThickness="1"
                  Foreground="{DynamicResource TextMain}" Cursor="Hand" Margin="0,0,18,0" ToolTip="Switch to Light Mode">
            <Button.Template>
              <ControlTemplate TargetType="Button">
                <Border Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="18">
                  <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                </Border>
                <ControlTemplate.Triggers>
                  <Trigger Property="IsMouseOver" Value="True">
                    <Setter TargetName="Bd" Property="Background" Value="{DynamicResource PopupHover}"/>
                    <Setter TargetName="Bd" Property="BorderBrush" Value="{DynamicResource AccentGreen}"/>
                  </Trigger>
                </ControlTemplate.Triggers>
              </ControlTemplate>
            </Button.Template>
          </Button>
          <Ellipse Name="StatusDot" Width="8" Height="8" Fill="{DynamicResource TextMuted}" Margin="0,0,10,0"/>
          <TextBlock Name="StatusText" FontSize="13" FontWeight="SemiBold" Foreground="{DynamicResource TextMuted}" VerticalAlignment="Center"
                     Text="Ready -- click Run Full Scan" MaxWidth="360" TextTrimming="CharacterEllipsis"/>
        </StackPanel>
      </Grid>
    </Border>

    <!-- Main tabs -->
    <TabControl Grid.Row="1" Name="MainTabs">

      <!-- Tab 0: Overview -->
      <TabItem Header="Overview">
        <ScrollViewer VerticalScrollBarVisibility="Auto" Background="Transparent">
          <StackPanel Margin="40,32,40,40">

            <Grid Margin="0,0,0,24">
              <StackPanel>
                <TextBlock Text="System Overview" FontSize="24" FontWeight="Bold" Foreground="{DynamicResource TextMain}"/>
                <TextBlock Name="LblDeviceSummary" Text="Auto-detects Laptop vs. Desktop and reads real hardware telemetry."
                           Style="{StaticResource BodyText}" Foreground="{DynamicResource TextMuted}" Margin="0,4,0,0"/>
              </StackPanel>
              <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
                <Button Name="BtnSwitchMode" Content="Switch to Desktop Mode" Style="{StaticResource SecondaryBtn}" Margin="0,0,12,0" Visibility="Collapsed"/>
                <Button Name="BtnScan" Content="Run Full Scan" Style="{StaticResource PrimaryBtn}"/>
              </StackPanel>
            </Grid>

            <!-- CPU + GPU row -->
            <Grid Margin="0,0,0,16">
              <Grid.ColumnDefinitions>
                <ColumnDefinition/>
                <ColumnDefinition Width="16"/>
                <ColumnDefinition/>
              </Grid.ColumnDefinitions>
              <Border Grid.Column="0" Style="{StaticResource Card}">
                <StackPanel>
                  <TextBlock Text="PROCESSOR" Style="{StaticResource FieldLabel}"/>
                  <TextBlock Name="LblCPU" Style="{StaticResource BodyText}" Text="Not scanned yet" FontWeight="SemiBold" Foreground="{DynamicResource TextMain}"/>
                  <TextBlock Name="LblCPUMeta" FontSize="12" Foreground="{DynamicResource TextMuted}" Margin="0,6,0,0"/>
                </StackPanel>
              </Border>
              <Border Grid.Column="2" Style="{StaticResource Card}">
                <StackPanel>
                  <TextBlock Text="GRAPHICS" Style="{StaticResource FieldLabel}"/>
                  <TextBlock Name="LblGPU" Style="{StaticResource BodyText}" Text="Not scanned yet" FontWeight="SemiBold" Foreground="{DynamicResource TextMain}"/>
                  <TextBlock Name="LblGPUMeta" FontSize="12" Foreground="{DynamicResource TextMuted}" Margin="0,6,0,0"/>
                </StackPanel>
              </Border>
            </Grid>

            <!-- RAM + Motherboard/Model + Display/BIOS row -->
            <Grid Margin="0,0,0,16">
              <Grid.ColumnDefinitions>
                <ColumnDefinition Width="0.7*"/>
                <ColumnDefinition Width="16"/>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="16"/>
                <ColumnDefinition Width="*"/>
              </Grid.ColumnDefinitions>
              <Border Grid.Column="0" Style="{StaticResource Card}">
                <StackPanel>
                  <TextBlock Text="MEMORY" Style="{StaticResource FieldLabel}"/>
                  <TextBlock Name="LblRAM" Style="{StaticResource BigNum}" Text="--"/>
                  <TextBlock Name="LblRAMMeta" Text="GB installed" FontSize="12" Foreground="{DynamicResource TextMuted}"/>
                </StackPanel>
              </Border>
              <Border Grid.Column="2" Style="{StaticResource Card}">
                <StackPanel>
                  <TextBlock Text="DEVICE &amp; BOARD" Style="{StaticResource FieldLabel}"/>
                  <TextBlock Name="LblModel" Style="{StaticResource BodyText}" Text="--" FontWeight="SemiBold" Foreground="{DynamicResource TextMain}"/>
                  <TextBlock Name="LblBoard" FontSize="12" Foreground="{DynamicResource TextMuted}" Margin="0,6,0,0"/>
                </StackPanel>
              </Border>
              <Border Grid.Column="4" Style="{StaticResource Card}">
                <StackPanel>
                  <TextBlock Text="DISPLAY &amp; BIOS DATE" Style="{StaticResource FieldLabel}"/>
                  <TextBlock Name="LblDisplay" Style="{StaticResource BodyText}" Text="--" FontWeight="SemiBold" Foreground="{DynamicResource TextMain}"/>
                  <TextBlock Name="LblBIOS" FontSize="12" Foreground="{DynamicResource TextMuted}" Margin="0,6,0,0"/>
                </StackPanel>
              </Border>
            </Grid>

            <!-- OS card -->
            <Border Style="{StaticResource Card}">
              <Grid>
                <Grid.ColumnDefinitions>
                  <ColumnDefinition/>
                  <ColumnDefinition/>
                </Grid.ColumnDefinitions>
                <StackPanel Grid.Column="0">
                  <TextBlock Text="OPERATING SYSTEM" Style="{StaticResource FieldLabel}"/>
                  <TextBlock Name="LblOS" Style="{StaticResource BodyText}" Text="--" FontWeight="SemiBold" Foreground="{DynamicResource TextMain}"/>
                </StackPanel>
                <StackPanel Grid.Column="1">
                  <TextBlock Text="DETECTION CONFIDENCE" Style="{StaticResource FieldLabel}"/>
                  <TextBlock Name="LblDetectReason" Style="{StaticResource BodyText}" Text="Run a scan to classify device architecture." Foreground="{DynamicResource TextSec}"/>
                </StackPanel>
              </Grid>
            </Border>

          </StackPanel>
        </ScrollViewer>
      </TabItem>

      <!-- Tab 1: System Details -->
      <TabItem Header="System Details" Name="TabSysDetails">
        <ScrollViewer VerticalScrollBarVisibility="Auto" Background="Transparent">
          <StackPanel Margin="40,32,40,40">
            <TextBlock Text="System Details" FontSize="24" FontWeight="Bold" Foreground="{DynamicResource TextMain}" Margin="0,0,0,6"/>
            <TextBlock Text="Full hardware telemetry collected locally from Windows CIM/WMI." Style="{StaticResource BodyText}" Foreground="{DynamicResource TextMuted}" Margin="0,0,0,24"/>
            <TextBlock Name="LblSysDetailsPH" Style="{StaticResource BodyText}" Text="Run a scan first to view full system details." Foreground="{DynamicResource TextMuted}"/>
            <ItemsControl Name="SysDetailsPanel">
              <ItemsControl.ItemTemplate>
                <DataTemplate>
                  <Grid Margin="0,0,0,1">
                    <Grid.ColumnDefinitions>
                      <ColumnDefinition Width="240"/>
                      <ColumnDefinition Width="*"/>
                    </Grid.ColumnDefinitions>
                    <TextBlock Grid.Column="0" Text="{Binding Key}" FontSize="13" FontWeight="SemiBold" Foreground="{DynamicResource TextMuted}" Padding="0,8" TextWrapping="Wrap"/>
                    <TextBlock Grid.Column="1" Text="{Binding Value}" FontSize="13" Foreground="{DynamicResource TextMain}" Padding="0,8" TextWrapping="Wrap"/>
                  </Grid>
                </DataTemplate>
              </ItemsControl.ItemTemplate>
            </ItemsControl>
          </StackPanel>
        </ScrollViewer>
      </TabItem>

      <!-- Tab 2: Battery -->
      <TabItem Header="Battery" Name="TabBattery">
        <ScrollViewer VerticalScrollBarVisibility="Auto" Background="Transparent">
          <StackPanel Margin="40,32,40,40">
            <TextBlock Text="Battery Health" FontSize="24" FontWeight="Bold" Foreground="{DynamicResource TextMain}" Margin="0,0,0,24"/>
            <Grid Margin="0,0,0,16">
              <Grid.ColumnDefinitions>
                <ColumnDefinition/><ColumnDefinition Width="16"/>
                <ColumnDefinition/><ColumnDefinition Width="16"/>
                <ColumnDefinition/>
              </Grid.ColumnDefinitions>
              <Border Grid.Column="0" Style="{StaticResource Card}">
                <StackPanel>
                  <TextBlock Text="HEALTH" Style="{StaticResource FieldLabel}"/>
                  <TextBlock Name="LblBatHealth" Style="{StaticResource BigNum}" Text="--"/>
                  <ProgressBar Name="BarBatHealth" Style="{StaticResource SlimBar}" Margin="0,10,0,0"/>
                </StackPanel>
              </Border>
              <Border Grid.Column="2" Style="{StaticResource Card}">
                <StackPanel>
                  <TextBlock Text="CYCLE COUNT" Style="{StaticResource FieldLabel}"/>
                  <TextBlock Name="LblCycles" Style="{StaticResource BigNum}" Text="--"/>
                  <TextBlock Text="charge cycles" FontSize="12" Foreground="{DynamicResource TextMuted}"/>
                </StackPanel>
              </Border>
              <Border Grid.Column="4" Style="{StaticResource Card}">
                <StackPanel>
                  <TextBlock Text="CAPACITY" Style="{StaticResource FieldLabel}"/>
                  <TextBlock Name="LblCapNow" FontSize="20" FontWeight="Bold" Foreground="{DynamicResource TextMain}" Margin="0,0,0,4" Text="--"/>
                  <TextBlock Text="current full charge" FontSize="12" Foreground="{DynamicResource TextMuted}"/>
                  <TextBlock Name="LblCapDesign" FontSize="12" Foreground="{DynamicResource TextMuted}" Margin="0,6,0,0"/>
                </StackPanel>
              </Border>
            </Grid>
            <Border Style="{StaticResource Card}">
              <StackPanel>
                <TextBlock Text="CONDITION SUMMARY" Style="{StaticResource FieldLabel}"/>
                <TextBlock Name="LblBatNote" Style="{StaticResource BodyText}" Text="Run a scan to inspect battery telemetry."/>
              </StackPanel>
            </Border>
          </StackPanel>
        </ScrollViewer>
      </TabItem>

      <!-- Tab 3: Storage -->
      <TabItem Header="Storage">
        <ScrollViewer VerticalScrollBarVisibility="Auto" Background="Transparent">
          <StackPanel Name="StoragePanel" Margin="40,32,40,40">
            <TextBlock Text="Storage Health" FontSize="24" FontWeight="Bold" Foreground="{DynamicResource TextMain}" Margin="0,0,0,24"/>
            <TextBlock Name="LblStoragePH" Style="{StaticResource BodyText}" Text="Run a scan to inspect internal SSD/NVMe/HDD drives." Foreground="{DynamicResource TextMuted}"/>
          </StackPanel>
        </ScrollViewer>
      </TabItem>

      <!-- Tab 4: Device-Aware Condition Survey -->
      <TabItem Header="Condition Survey" Name="TabSurvey">
        <ScrollViewer VerticalScrollBarVisibility="Auto" Background="Transparent">
          <StackPanel Margin="40,32,40,40">

            <TextBlock Name="LblSurveyTitle" Text="Condition Survey" FontSize="24" FontWeight="Bold" Foreground="{DynamicResource TextMain}" Margin="0,0,0,6"/>
            <TextBlock Name="LblSurveySub" Text="Questions adapt automatically based on whether your machine is a Laptop or Desktop."
                       Style="{StaticResource BodyText}" Foreground="{DynamicResource TextMuted}" Margin="0,0,0,24"/>

            <!-- LAPTOP SURVEY PANEL -->
            <Border Name="PanelLaptopSurvey" Style="{StaticResource Card}" Margin="0,0,0,24">
              <Grid>
                <Grid.ColumnDefinitions>
                  <ColumnDefinition Width="*"/>
                  <ColumnDefinition Width="370"/>
                </Grid.ColumnDefinitions>
                <Grid.RowDefinitions>
                  <RowDefinition/><RowDefinition Height="16"/><RowDefinition/>
                  <RowDefinition Height="16"/><RowDefinition/>
                  <RowDefinition Height="16"/><RowDefinition/>
                  <RowDefinition Height="16"/><RowDefinition/>
                  <RowDefinition Height="16"/><RowDefinition/>
                  <RowDefinition Height="16"/><RowDefinition/>
                </Grid.RowDefinitions>

                <TextBlock Grid.Row="0" Grid.Column="0" Text="Screen &amp; Display Panel" FontSize="14" FontWeight="SemiBold" Foreground="{DynamicResource TextMain}" VerticalAlignment="Center"/>
                <ComboBox Grid.Row="0" Grid.Column="1" Name="CboLapScreen" Style="{StaticResource DarkCombo}">
                  <ComboBoxItem Content="Flawless (No scratches, spots, or dead pixels)" Tag="0|100" IsSelected="True"/>
                  <ComboBoxItem Content="Minor keyboard imprint / light scuffs (-4%)"     Tag="-4|88"/>
                  <ComboBoxItem Content="White spots, dead pixels, or bleed (-12%)"       Tag="-12|65"/>
                  <ComboBoxItem Content="Cracked, lines, or needs replacement (-22%)"     Tag="-22|30"/>
                </ComboBox>

                <TextBlock Grid.Row="2" Grid.Column="0" Text="Hinges &amp; Body Chassis" FontSize="14" FontWeight="SemiBold" Foreground="{DynamicResource TextMain}" VerticalAlignment="Center"/>
                <ComboBox Grid.Row="2" Grid.Column="1" Name="CboLapBody" Style="{StaticResource DarkCombo}">
                  <ComboBoxItem Content="Fresh / Mint (Tight hinges, no dents)"           Tag="0|100" IsSelected="True"/>
                  <ComboBoxItem Content="Normal light wear / minor scratches (-4%)"       Tag="-4|86"/>
                  <ComboBoxItem Content="Visible dents or slightly loose hinge (-10%)"    Tag="-10|65"/>
                  <ComboBoxItem Content="Broken hinge or cracked chassis (-18%)"          Tag="-18|35"/>
                </ComboBox>

                <TextBlock Grid.Row="4" Grid.Column="0" Text="Keyboard &amp; Trackpad" FontSize="14" FontWeight="SemiBold" Foreground="{DynamicResource TextMain}" VerticalAlignment="Center"/>
                <ComboBox Grid.Row="4" Grid.Column="1" Name="CboLapKeys" Style="{StaticResource DarkCombo}">
                  <ComboBoxItem Content="All keys, backlight &amp; trackpad perfect"      Tag="0|100" IsSelected="True"/>
                  <ComboBoxItem Content="Shiny keycaps or minor wear (-2%)"               Tag="-2|90"/>
                  <ComboBoxItem Content="1-2 keys faulty or backlight issue (-7%)"        Tag="-7|65"/>
                  <ComboBoxItem Content="Multiple keys or trackpad faulty (-14%)"         Tag="-14|35"/>
                </ComboBox>

                <TextBlock Grid.Row="6" Grid.Column="0" Text="Ports, Charging Jack &amp; Wi-Fi" FontSize="14" FontWeight="SemiBold" Foreground="{DynamicResource TextMain}" VerticalAlignment="Center"/>
                <ComboBox Grid.Row="6" Grid.Column="1" Name="CboLapPorts" Style="{StaticResource DarkCombo}">
                  <ComboBoxItem Content="All USB, HDMI, Audio, Wi-Fi &amp; DC jack solid" Tag="0|100" IsSelected="True"/>
                  <ComboBoxItem Content="1 port loose or non-functional (-4%)"            Tag="-4|82"/>
                  <ComboBoxItem Content="Charging jack loose or Wi-Fi drops (-10%)"       Tag="-10|60"/>
                  <ComboBoxItem Content="Multiple ports dead (-16%)"                      Tag="-16|40"/>
                </ComboBox>

                <TextBlock Grid.Row="8" Grid.Column="0" Text="Webcam, Mic &amp; Speakers" FontSize="14" FontWeight="SemiBold" Foreground="{DynamicResource TextMain}" VerticalAlignment="Center"/>
                <ComboBox Grid.Row="8" Grid.Column="1" Name="CboLapCamSpk" Style="{StaticResource DarkCombo}">
                  <ComboBoxItem Content="All clear and loud"                              Tag="0|100" IsSelected="True"/>
                  <ComboBoxItem Content="Minor speaker crackle or blurry cam (-3%)"       Tag="-3|82"/>
                  <ComboBoxItem Content="One speaker or webcam dead (-8%)"                Tag="-8|55"/>
                </ComboBox>

                <TextBlock Grid.Row="10" Grid.Column="0" Text="Charger, Box &amp; BD Warranty" FontSize="14" FontWeight="SemiBold" Foreground="{DynamicResource TextMain}" VerticalAlignment="Center"/>
                <ComboBox Grid.Row="10" Grid.Column="1" Name="CboLapAcc" Style="{StaticResource DarkCombo}">
                  <ComboBoxItem Content="Original charger + Box + Active official warranty (+6%)" Tag="6|100"/>
                  <ComboBoxItem Content="Original charger + Box / Cash memo (+2%)"        Tag="2|98"/>
                  <ComboBoxItem Content="Original charger only (Standard)"                Tag="0|95" IsSelected="True"/>
                  <ComboBoxItem Content="Copy / third-party charger or missing (-6%)"     Tag="-6|75"/>
                </ComboBox>

                <TextBlock Grid.Row="12" Grid.Column="0" Text="Repair &amp; Service History" FontSize="14" FontWeight="SemiBold" Foreground="{DynamicResource TextMain}" VerticalAlignment="Center"/>
                <ComboBox Grid.Row="12" Grid.Column="1" Name="CboLapRepair" Style="{StaticResource DarkCombo}">
                  <ComboBoxItem Content="Intact / Never repaired (RAM/SSD upgrade OK)"    Tag="0|100" IsSelected="True"/>
                  <ComboBoxItem Content="Battery / Screen / Keyboard replaced cleanly (-5%)" Tag="-5|85"/>
                  <ComboBoxItem Content="Motherboard / IC repaired or liquid spill (-24%)" Tag="-24|40"/>
                </ComboBox>
              </Grid>
            </Border>

            <!-- DESKTOP SURVEY PANEL -->
            <Border Name="PanelDesktopSurvey" Style="{StaticResource Card}" Margin="0,0,0,24" Visibility="Collapsed">
              <Grid>
                <Grid.ColumnDefinitions>
                  <ColumnDefinition Width="*"/>
                  <ColumnDefinition Width="370"/>
                </Grid.ColumnDefinitions>
                <Grid.RowDefinitions>
                  <RowDefinition/><RowDefinition Height="16"/><RowDefinition/>
                  <RowDefinition Height="16"/><RowDefinition/>
                  <RowDefinition Height="16"/><RowDefinition/>
                  <RowDefinition Height="16"/><RowDefinition/>
                  <RowDefinition Height="16"/><RowDefinition/>
                  <RowDefinition Height="16"/><RowDefinition/>
                </Grid.RowDefinitions>

                <TextBlock Grid.Row="0" Grid.Column="0" Text="Power Supply Unit (PSU)" FontSize="14" FontWeight="SemiBold" Foreground="{DynamicResource TextMain}" VerticalAlignment="Center"/>
                <ComboBox Grid.Row="0" Grid.Column="1" Name="CboDeskPSU" Style="{StaticResource DarkCombo}">
                  <ComboBoxItem Content="Generic / Non-branded PSU (+Tk 800)"             Tag="800|Generic PSU"/>
                  <ComboBoxItem Content="Branded 450W-550W 80+ White/Bronze (+Tk 3,000)"  Tag="3000|450W-550W 80+" IsSelected="True"/>
                  <ComboBoxItem Content="Branded 650W-750W 80+ Bronze/Gold (+Tk 5,500)"   Tag="5500|650W-750W 80+"/>
                  <ComboBoxItem Content="High-End 850W+ 80+ Gold/Platinum (+Tk 9,500)"    Tag="9500|850W+ Gold/Plat"/>
                </ComboBox>

                <TextBlock Grid.Row="2" Grid.Column="0" Text="Casing &amp; CPU Cooling" FontSize="14" FontWeight="SemiBold" Foreground="{DynamicResource TextMain}" VerticalAlignment="Center"/>
                <ComboBox Grid.Row="2" Grid.Column="1" Name="CboDeskCase" Style="{StaticResource DarkCombo}">
                  <ComboBoxItem Content="Standard office case + stock cooler (+Tk 1,500)" Tag="1500|Office + Stock"/>
                  <ComboBoxItem Content="Gaming mesh/glass case + stock/air (+Tk 3,500)"  Tag="3500|Gaming + Air" IsSelected="True"/>
                  <ComboBoxItem Content="Airflow case + Tower cooler / 240mm AIO (+Tk 6,500)" Tag="6500|Airflow + 240mm AIO"/>
                  <ComboBoxItem Content="Premium case + 360mm AIO Liquid (+Tk 11,000)"    Tag="11000|Premium + 360mm AIO"/>
                </ComboBox>

                <TextBlock Grid.Row="4" Grid.Column="0" Text="Monitor Included in Sale?" FontSize="14" FontWeight="SemiBold" Foreground="{DynamicResource TextMain}" VerticalAlignment="Center"/>
                <ComboBox Grid.Row="4" Grid.Column="1" Name="CboDeskMon" Style="{StaticResource DarkCombo}">
                  <ComboBoxItem Content="Tower / PC Only (No monitor included)"           Tag="0|None" IsSelected="True"/>
                  <ComboBoxItem Content="19-22 inch 60-75Hz Office Monitor (+Tk 5,500)"   Tag="5500|22in Office Monitor"/>
                  <ComboBoxItem Content="24 inch 100-180Hz IPS Gaming Monitor (+Tk 11,500)" Tag="11500|24in Gaming IPS"/>
                  <ComboBoxItem Content="27+ inch 1440p / 4K Pro Monitor (+Tk 20,000)"    Tag="20000|27in QHD/4K"/>
                </ComboBox>

                <TextBlock Grid.Row="6" Grid.Column="0" Text="Motherboard Ports, Slots &amp; Thermals" FontSize="14" FontWeight="SemiBold" Foreground="{DynamicResource TextMain}" VerticalAlignment="Center"/>
                <ComboBox Grid.Row="6" Grid.Column="1" Name="CboDeskStab" Style="{StaticResource DarkCombo}">
                  <ComboBoxItem Content="All USB/PCIe/RAM slots &amp; thermals solid"     Tag="0|100" IsSelected="True"/>
                  <ComboBoxItem Content="1-2 USB/audio ports faulty or noisy fan (-5%)"   Tag="-5|80"/>
                  <ComboBoxItem Content="Thermal throttling or GPU fan rattle (-11%)"     Tag="-11|60"/>
                  <ComboBoxItem Content="Dead RAM/PCIe slot or random crashes (-20%)"     Tag="-20|35"/>
                </ComboBox>

                <TextBlock Grid.Row="8" Grid.Column="0" Text="Casing Condition &amp; BD Humidity/Rust" FontSize="14" FontWeight="SemiBold" Foreground="{DynamicResource TextMain}" VerticalAlignment="Center"/>
                <ComboBox Grid.Row="8" Grid.Column="1" Name="CboDeskRust" Style="{StaticResource DarkCombo}">
                  <ComboBoxItem Content="Clean interior, zero rust/corrosion"             Tag="0|100" IsSelected="True"/>
                  <ComboBoxItem Content="Light dust / minor case scratches (-3%)"         Tag="-3|88"/>
                  <ComboBoxItem Content="Visible port oxidation or backplate rust (-9%)"  Tag="-9|65"/>
                  <ComboBoxItem Content="Heavy rust, broken glass, or missing panels (-16%)" Tag="-16|40"/>
                </ComboBox>

                <TextBlock Grid.Row="10" Grid.Column="0" Text="BD Warranty Stickers &amp; Usage History" FontSize="14" FontWeight="SemiBold" Foreground="{DynamicResource TextMain}" VerticalAlignment="Center"/>
                <ComboBox Grid.Row="10" Grid.Column="1" Name="CboDeskWar" Style="{StaticResource DarkCombo}">
                  <ComboBoxItem Content="Active Star Tech / Ryans / Official warranty + boxes (+7%)" Tag="7|100"/>
                  <ComboBoxItem Content="Boxes / memo available, partial warranty (+3%)"  Tag="3|95"/>
                  <ComboBoxItem Content="Normal personal/gaming use, out of warranty"     Tag="0|90" IsSelected="True"/>
                  <ComboBoxItem Content="Heavy 24/7 mining or render farm history (-15%)" Tag="-15|55"/>
                </ComboBox>

                <TextBlock Grid.Row="12" Grid.Column="0" Text="Component Repair History" FontSize="14" FontWeight="SemiBold" Foreground="{DynamicResource TextMain}" VerticalAlignment="Center"/>
                <ComboBox Grid.Row="12" Grid.Column="1" Name="CboDeskRepair" Style="{StaticResource DarkCombo}">
                  <ComboBoxItem Content="All components intact / never repaired"          Tag="0|100" IsSelected="True"/>
                  <ComboBoxItem Content="Cleaned / thermal paste repasted only (-2%)"     Tag="-2|95"/>
                  <ComboBoxItem Content="Motherboard or GPU chip-level repaired (-20%)"   Tag="-20|45"/>
                </ComboBox>
              </Grid>
            </Border>

            <Button Name="BtnCondition" Content="Calculate BD Resale Price" Style="{StaticResource PrimaryBtn}" HorizontalAlignment="Left"/>

          </StackPanel>
        </ScrollViewer>
      </TabItem>

      <!-- Tab 5: Price Estimate -->
      <TabItem Header="Price Estimate">
        <ScrollViewer VerticalScrollBarVisibility="Auto" Background="Transparent">
          <StackPanel Margin="40,32,40,40">

            <Grid Margin="0,0,0,24">
              <StackPanel>
                <TextBlock Text="Bangladesh Resale Valuation" FontSize="24" FontWeight="Bold" Foreground="{DynamicResource TextMain}"/>
                <TextBlock Name="LblEngineTag" Text="Calibrated for Dhaka (Multiplan / IDB) &amp; Bikroy / FB Marketplace."
                           Style="{StaticResource BodyText}" Foreground="{DynamicResource TextMuted}" Margin="0,4,0,0"/>
              </StackPanel>
              <!-- Optional Retail Anchor Override -->
              <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
                <TextBlock Text="Optional New Price (Tk):" FontSize="12" Foreground="{DynamicResource TextMuted}" VerticalAlignment="Center" Margin="0,0,8,0"/>
                <TextBox Name="TxtRetailOverride" Width="110" Padding="8,6" FontSize="13" Background="{DynamicResource PopupBg}"
                         Foreground="{DynamicResource TextMain}" BorderBrush="{DynamicResource BorderCol}" BorderThickness="1" VerticalContentAlignment="Center"
                         ToolTip="Optional: Enter current Star Tech / Ryans brand-new BDT price to anchor depreciation"/>
                <Button Name="BtnRecalc" Content="Apply" Style="{StaticResource SecondaryBtn}" Padding="14,7" Margin="8,0,0,0"/>
              </StackPanel>
            </Grid>

            <!-- Base Hardware Card -->
            <Border Style="{StaticResource Card}" Margin="0,0,0,16">
              <Grid>
                <Grid.ColumnDefinitions>
                  <ColumnDefinition/>
                  <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <StackPanel Grid.Column="0">
                  <TextBlock Text="AUTO-DETECTED HARDWARE BENCHMARK (MINT-USED BDT)" Style="{StaticResource FieldLabel}"/>
                  <TextBlock Name="LblBasePrice" FontSize="36" FontWeight="Bold" Text="-- Tk" Foreground="{DynamicResource TextMain}"/>
                  <TextBlock Name="LblBaseSub" Text="Run a scan and complete the Condition Survey to generate your 3-tier BD price range." FontSize="12" Foreground="{DynamicResource TextMuted}" Margin="0,4,0,0"/>
                </StackPanel>
                <StackPanel Grid.Column="1" VerticalAlignment="Center" HorizontalAlignment="Right">
                  <TextBlock Text="OVERALL SCORE" Style="{StaticResource FieldLabel}" HorizontalAlignment="Right"/>
                  <TextBlock Name="LblScore" FontSize="34" FontWeight="Bold" Text="--" Foreground="{DynamicResource AccentGreen}" HorizontalAlignment="Right"/>
                  <TextBlock Name="LblScoreSub" FontSize="12" Foreground="{DynamicResource TextMuted}" HorizontalAlignment="Right"/>
                </StackPanel>
              </Grid>
            </Border>

            <!-- 3-Tier BD Resale Result Card -->
            <Border Name="PriceCard" Style="{StaticResource Card}" Margin="0,0,0,16" Visibility="Collapsed">
              <StackPanel>
                <TextBlock Text="RECOMMENDED BANGLADESH MARKET PRICING" Style="{StaticResource FieldLabel}" Margin="0,0,0,14"/>
                <Grid>
                  <Grid.ColumnDefinitions>
                    <ColumnDefinition/><ColumnDefinition Width="16"/>
                    <ColumnDefinition Width="1.35*"/><ColumnDefinition Width="16"/>
                    <ColumnDefinition/>
                  </Grid.ColumnDefinitions>

                  <Border Grid.Column="0" Background="{DynamicResource PopupBg}" BorderBrush="{DynamicResource BorderCol}" BorderThickness="1" CornerRadius="10" Padding="18">
                    <StackPanel>
                      <TextBlock Text="QUICK SALE / SHOP BUYBACK" FontSize="10" FontWeight="Bold" Foreground="{DynamicResource TextMuted}"/>
                      <TextBlock Name="LblQuickSale" FontSize="22" FontWeight="Bold" Foreground="{DynamicResource TextMain}" Margin="0,6,0,4"/>
                      <TextBlock Text="Multiplan / IDB shop offer" FontSize="11" Foreground="{DynamicResource TextMuted}"/>
                    </StackPanel>
                  </Border>

                  <Border Grid.Column="2" Background="{DynamicResource BadgeBg}" BorderBrush="{DynamicResource AccentGreen}" BorderThickness="1.5" CornerRadius="10" Padding="18">
                    <StackPanel>
                      <TextBlock Text="FAIR DIRECT RESALE (BIKROY / FB)" FontSize="10" FontWeight="Bold" Foreground="{DynamicResource AccentGreen}"/>
                      <TextBlock Name="LblPriceRange" FontSize="24" FontWeight="Bold" Foreground="{DynamicResource AccentGreen}" Margin="0,6,0,4"/>
                      <TextBlock Name="LblPriceNote" FontSize="11" Foreground="{DynamicResource TextSec}" TextWrapping="Wrap"/>
                    </StackPanel>
                  </Border>

                  <Border Grid.Column="4" Background="{DynamicResource PopupBg}" BorderBrush="{DynamicResource BorderCol}" BorderThickness="1" CornerRadius="10" Padding="18">
                    <StackPanel>
                      <TextBlock Text="ASKING PRICE CEILING" FontSize="10" FontWeight="Bold" Foreground="{DynamicResource AccentAmber}"/>
                      <TextBlock Name="LblAskCeil" FontSize="22" FontWeight="Bold" Foreground="{DynamicResource AccentAmber}" Margin="0,6,0,4"/>
                      <TextBlock Text="Starting list price (room to bargain)" FontSize="11" Foreground="{DynamicResource TextMuted}"/>
                    </StackPanel>
                  </Border>
                </Grid>
              </StackPanel>
            </Border>

            <!-- Itemized Transparent Math Breakdown -->
            <Border Name="BreakdownCard" Style="{StaticResource Card}" Margin="0,0,0,20" Visibility="Collapsed">
              <StackPanel>
                <TextBlock Text="TRANSPARENT VALUATION BREAKDOWN (BDT)" Style="{StaticResource FieldLabel}" Margin="0,0,0,12"/>
                <ItemsControl Name="BreakdownList">
                  <ItemsControl.ItemTemplate>
                    <DataTemplate>
                      <Grid Margin="0,0,0,6">
                        <Grid.ColumnDefinitions>
                          <ColumnDefinition Width="*"/>
                          <ColumnDefinition Width="Auto"/>
                        </Grid.ColumnDefinitions>
                        <TextBlock Grid.Column="0" Text="{Binding Item}" FontSize="13" Foreground="{DynamicResource TextSec}" TextWrapping="Wrap"/>
                        <TextBlock Grid.Column="1" Text="{Binding AmountFormatted}" FontSize="13" FontWeight="SemiBold" FontFamily="Consolas" Foreground="{DynamicResource TextMain}"/>
                      </Grid>
                    </DataTemplate>
                  </ItemsControl.ItemTemplate>
                </ItemsControl>
              </StackPanel>
            </Border>

            <StackPanel Orientation="Horizontal">
              <Button Name="BtnCopySummary" Content="Copy Listing Summary" Style="{StaticResource PrimaryBtn}" Margin="0,0,12,0" Visibility="Collapsed"/>
              <Button Name="BtnExportJSON" Content="Export JSON Report" Style="{StaticResource SecondaryBtn}" Visibility="Collapsed"/>
            </StackPanel>

          </StackPanel>
        </ScrollViewer>
      </TabItem>

    </TabControl>

    <!-- Status bar -->
    <Border Grid.Row="2" Background="{DynamicResource CardBg}" BorderBrush="{DynamicResource BorderCol}" BorderThickness="0,1,0,0" Padding="28,0">
      <TextBlock Name="FooterText" FontSize="12" Foreground="{DynamicResource TextMuted}" VerticalAlignment="Center" FontWeight="SemiBold"
                 Text="Humayoun Kobir Tool v2.0   BD Market Engine   100% Local &amp; Open Source"/>
    </Border>
  </Grid>
</Window>
'@

# ---------------------------------------------------------------------------
# Load window & bind controls
# ---------------------------------------------------------------------------
$reader = [System.Xml.XmlNodeReader]::new($xaml)
$window = [Windows.Markup.XamlReader]::Load($reader)

$MainTabs          = $window.FindName('MainTabs')
$StatusDot         = $window.FindName('StatusDot')
$StatusText        = $window.FindName('StatusText')
$FooterText        = $window.FindName('FooterText')
$BtnTheme          = $window.FindName('BtnTheme')
$BadgeDevice       = $window.FindName('BadgeDevice')
$IconDevice        = $window.FindName('IconDevice')
$LblDeviceBadge    = $window.FindName('LblDeviceBadge')
$LblDeviceSummary  = $window.FindName('LblDeviceSummary')
$BtnSwitchMode     = $window.FindName('BtnSwitchMode')
$BtnScan           = $window.FindName('BtnScan')
$SysDetailsPanel   = $window.FindName('SysDetailsPanel')
$LblSysDetailsPH   = $window.FindName('LblSysDetailsPH')
$LblCPU            = $window.FindName('LblCPU')
$LblCPUMeta        = $window.FindName('LblCPUMeta')
$LblGPU            = $window.FindName('LblGPU')
$LblGPUMeta        = $window.FindName('LblGPUMeta')
$LblRAM            = $window.FindName('LblRAM')
$LblRAMMeta        = $window.FindName('LblRAMMeta')
$LblModel          = $window.FindName('LblModel')
$LblBoard          = $window.FindName('LblBoard')
$LblDisplay        = $window.FindName('LblDisplay')
$LblBIOS           = $window.FindName('LblBIOS')
$LblOS             = $window.FindName('LblOS')
$LblDetectReason   = $window.FindName('LblDetectReason')
$LblBatHealth      = $window.FindName('LblBatHealth')
$BarBatHealth      = $window.FindName('BarBatHealth')
$LblCycles         = $window.FindName('LblCycles')
$LblCapNow         = $window.FindName('LblCapNow')
$LblCapDesign      = $window.FindName('LblCapDesign')
$LblBatNote        = $window.FindName('LblBatNote')
$StoragePanel      = $window.FindName('StoragePanel')
$LblStoragePH      = $window.FindName('LblStoragePH')
$LblSurveyTitle    = $window.FindName('LblSurveyTitle')
$LblSurveySub      = $window.FindName('LblSurveySub')
$PanelLaptopSurvey = $window.FindName('PanelLaptopSurvey')
$PanelDesktopSurvey= $window.FindName('PanelDesktopSurvey')
$CboLapScreen      = $window.FindName('CboLapScreen')
$CboLapBody        = $window.FindName('CboLapBody')
$CboLapKeys        = $window.FindName('CboLapKeys')
$CboLapPorts       = $window.FindName('CboLapPorts')
$CboLapCamSpk      = $window.FindName('CboLapCamSpk')
$CboLapAcc         = $window.FindName('CboLapAcc')
$CboLapRepair      = $window.FindName('CboLapRepair')
$CboDeskPSU        = $window.FindName('CboDeskPSU')
$CboDeskCase       = $window.FindName('CboDeskCase')
$CboDeskMon        = $window.FindName('CboDeskMon')
$CboDeskStab       = $window.FindName('CboDeskStab')
$CboDeskRust       = $window.FindName('CboDeskRust')
$CboDeskWar        = $window.FindName('CboDeskWar')
$CboDeskRepair     = $window.FindName('CboDeskRepair')
$BtnCondition      = $window.FindName('BtnCondition')
$LblEngineTag      = $window.FindName('LblEngineTag')
$TxtRetailOverride = $window.FindName('TxtRetailOverride')
$BtnRecalc         = $window.FindName('BtnRecalc')
$LblBasePrice      = $window.FindName('LblBasePrice')
$LblBaseSub        = $window.FindName('LblBaseSub')
$LblScore          = $window.FindName('LblScore')
$LblScoreSub       = $window.FindName('LblScoreSub')
$PriceCard         = $window.FindName('PriceCard')
$LblQuickSale      = $window.FindName('LblQuickSale')
$LblPriceRange     = $window.FindName('LblPriceRange')
$LblPriceNote      = $window.FindName('LblPriceNote')
$LblAskCeil        = $window.FindName('LblAskCeil')
$BreakdownCard     = $window.FindName('BreakdownCard')
$BreakdownList     = $window.FindName('BreakdownList')
$BtnCopySummary    = $window.FindName('BtnCopySummary')
$BtnExportJSON     = $window.FindName('BtnExportJSON')

# Script-scope state
$script:BatInfo           = $null
$script:StorDrives        = $null
$script:SysInfo           = $null
$script:DeviceType        = 'Laptop'
$script:DeviceSubtype     = ''
$script:BaseResult        = $null
$script:LastValuation     = $null
$script:dotCount          = 0
$script:scanDone          = $false

# ---------------------------------------------------------------------------
# Helper: Apply active Device Mode (Laptop vs Desktop) across UI
# ---------------------------------------------------------------------------
function Apply-DeviceModeUI {
    param([string]$mode)
    $script:DeviceType = $mode
    $BadgeDevice.Visibility   = 'Visible'
    $BtnSwitchMode.Visibility = 'Visible'

    if ($mode -eq 'Laptop') {
        $IconDevice.Text               = [char]0xE7F8 # Laptop glyph
        $LblDeviceBadge.Text           = "LAPTOP" + $(if ($script:DeviceSubtype) { " - $($script:DeviceSubtype.ToUpper())" } else { '' })
        $BtnSwitchMode.Content         = 'Switch to Desktop Mode'
        $PanelLaptopSurvey.Visibility  = 'Visible'
        $PanelDesktopSurvey.Visibility = 'Collapsed'
        $LblSurveyTitle.Text           = 'Laptop Condition Survey'
        $LblSurveySub.Text             = 'Tailored for laptops: screen, hinges, keyboard, ports, charger & repair history.'
        $LblEngineTag.Text             = 'Engine: Laptop Market Model (Brand tier + CPU/GPU + Display + BD battery repair anchoring)'
    } else {
        $IconDevice.Text               = [char]0xE7F4 # Desktop/Monitor glyph
        $LblDeviceBadge.Text           = "DESKTOP" + $(if ($script:DeviceSubtype) { " - $($script:DeviceSubtype.ToUpper())" } else { '' })
        $BtnSwitchMode.Content         = 'Switch to Laptop Mode'
        $PanelLaptopSurvey.Visibility  = 'Collapsed'
        $PanelDesktopSurvey.Visibility = 'Visible'
        $LblSurveyTitle.Text           = 'Desktop PC Condition & Build Survey'
        $LblSurveySub.Text             = 'Tailored for desktops: PSU, casing/cooling, optional monitor, humidity/rust & warranty stickers.'
        $LblEngineTag.Text             = 'Engine: Desktop Component-Sum Model (CPU + Chipset + RAM + GPU + Storage + PSU/Case/Monitor)'
    }

    if ($script:scanDone) {
        if ($mode -eq 'Laptop') {
            $script:BaseResult = Get-LaptopBaseValuation $script:SysInfo $script:StorDrives
        } else {
            $script:BaseResult = Get-DesktopBaseValuation $script:SysInfo $script:StorDrives
        }
        $LblBasePrice.Text = 'Tk ' + ('{0:N0}' -f $script:BaseResult.BaseValue)
        $LblBaseSub.Text   = if ($mode -eq 'Laptop') {
            'Auto-calculated from CPU, Brand Tier, GPU, RAM, NVMe/SSD & Display Panel.'
        } else {
            'Core tower components (CPU + Motherboard + RAM + GPU + Drives) before PSU, Case & Monitor.'
        }
    }
}

$BtnSwitchMode.Add_Click({
    $newMode = if ($script:DeviceType -eq 'Laptop') { 'Desktop' } else { 'Laptop' }
    Apply-DeviceModeUI $newMode
    if ($script:LastValuation) { Run-ValuationCalculation $false }
})

# ---------------------------------------------------------------------------
# Smooth Theme Toggle (Sun in Dark Mode -> switches to Light; Moon in Light Mode -> switches to Dark)
# ---------------------------------------------------------------------------
$script:isDarkMode = $true
$BtnTheme.Add_Click({
    $script:isDarkMode = -not $script:isDarkMode

    $ease = [Windows.Media.Animation.CubicEase]::new()
    $ease.EasingMode = [Windows.Media.Animation.EasingMode]::EaseOut
    $anim = [Windows.Media.Animation.DoubleAnimation]::new(0.72, 1.0, [Windows.Duration]::new([TimeSpan]::FromMilliseconds(260)))
    $anim.EasingFunction = $ease
    $window.BeginAnimation([Windows.UIElement]::OpacityProperty, $anim)

    $bc = [Windows.Media.BrushConverter]::new()
    if ($script:isDarkMode) {
        $BtnTheme.Content                = [char]0xE706 # Sun icon (click to switch to Light)
        $BtnTheme.ToolTip                = 'Switch to Light Mode'
        $window.Resources['AppBg']       = $bc.ConvertFromString('#090B0A')
        $window.Resources['CardBg']      = $bc.ConvertFromString('#111614')
        $window.Resources['BorderCol']   = $bc.ConvertFromString('#1F2925')
        $window.Resources['TextMain']    = $bc.ConvertFromString('#F4F7F5')
        $window.Resources['TextSec']     = $bc.ConvertFromString('#A3B3AC')
        $window.Resources['TextMuted']   = $bc.ConvertFromString('#6F8078')
        $window.Resources['TextDark']    = $bc.ConvertFromString('#3E4C46')
        $window.Resources['BtnBg']       = $bc.ConvertFromString('#10B981')
        $window.Resources['BtnHover']    = $bc.ConvertFromString('#34D399')
        $window.Resources['BtnPress']    = $bc.ConvertFromString('#059669')
        $window.Resources['BtnText']     = $bc.ConvertFromString('#04150E')
        $window.Resources['PopupBg']     = $bc.ConvertFromString('#141A17')
        $window.Resources['PopupHover']  = $bc.ConvertFromString('#1E2723')
        $window.Resources['BarBg']       = $bc.ConvertFromString('#1F2925')
        $window.Resources['BarFg']       = $bc.ConvertFromString('#10B981')
        $window.Resources['AccentGreen'] = $bc.ConvertFromString('#10B981')
        $window.Resources['AccentAmber'] = $bc.ConvertFromString('#F59E0B')
        $window.Resources['BadgeBg']     = $bc.ConvertFromString('#132A21')
    } else {
        $BtnTheme.Content                = [char]0xE708 # Moon icon (click to switch to Dark)
        $BtnTheme.ToolTip                = 'Switch to Dark Mode'
        $window.Resources['AppBg']       = $bc.ConvertFromString('#F7F8F7')
        $window.Resources['CardBg']      = $bc.ConvertFromString('#FFFFFF')
        $window.Resources['BorderCol']   = $bc.ConvertFromString('#E2E8E5')
        $window.Resources['TextMain']    = $bc.ConvertFromString('#101915')
        $window.Resources['TextSec']     = $bc.ConvertFromString('#475550')
        $window.Resources['TextMuted']   = $bc.ConvertFromString('#6B7C75')
        $window.Resources['TextDark']    = $bc.ConvertFromString('#94A39D')
        $window.Resources['BtnBg']       = $bc.ConvertFromString('#0F766E')
        $window.Resources['BtnHover']    = $bc.ConvertFromString('#115E59')
        $window.Resources['BtnPress']    = $bc.ConvertFromString('#134E4A')
        $window.Resources['BtnText']     = $bc.ConvertFromString('#FFFFFF')
        $window.Resources['PopupBg']     = $bc.ConvertFromString('#FFFFFF')
        $window.Resources['PopupHover']  = $bc.ConvertFromString('#EFF4F1')
        $window.Resources['BarBg']       = $bc.ConvertFromString('#E2E8E5')
        $window.Resources['BarFg']       = $bc.ConvertFromString('#0F766E')
        $window.Resources['AccentGreen'] = $bc.ConvertFromString('#0F766E')
        $window.Resources['AccentAmber'] = $bc.ConvertFromString('#B45309')
        $window.Resources['BadgeBg']     = $bc.ConvertFromString('#E6F4F1')
    }
})

# ---------------------------------------------------------------------------
# Async Hardware Scan (PowerShell Runspace + DispatcherTimer)
# ---------------------------------------------------------------------------
$BtnScan.Add_Click({
    $StatusText.Text    = 'Scanning hardware...'
    $StatusDot.Fill     = [Windows.Media.Brushes]::Goldenrod
    $BtnScan.IsEnabled  = $false
    $script:dotCount    = 0
    $script:scanDone    = $false
    $script:BatInfo     = $null
    $script:StorDrives  = $null
    $script:SysInfo     = $null
    $script:BaseResult  = $null
    $script:LastValuation = $null
    $PriceCard.Visibility     = 'Collapsed'
    $BreakdownCard.Visibility = 'Collapsed'
    $BtnCopySummary.Visibility = 'Collapsed'
    $BtnExportJSON.Visibility  = 'Collapsed'

    $script:scanPS = [System.Management.Automation.PowerShell]::Create()

    $null = $script:scanPS.AddScript({

        function Get-BatteryInfo {
            $design = 0; $full = 0; $cycles = -1; $health = -1; $hasInternal = $false
            try {
                $staticData = Get-WmiObject -Namespace root\wmi -Class BatteryStaticData -ErrorAction Stop | Select-Object -First 1
                $fullCharge = Get-WmiObject -Namespace root\wmi -Class BatteryFullChargedCapacity -ErrorAction Stop | Select-Object -First 1
                $cycleObj   = Get-WmiObject -Namespace root\wmi -Class BatteryCycleCount -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($staticData -and $staticData.DesignedCapacity -gt 0) {
                    $design = [int]$staticData.DesignedCapacity
                    $bName = "$($staticData.DeviceName)"
                    if ($bName -notmatch 'UPS|APC|CyberPower') { $hasInternal = $true }
                }
                if ($fullCharge -and $fullCharge.FullChargedCapacity -gt 0) { $full = [int]$fullCharge.FullChargedCapacity }
                if ($cycleObj -and $null -ne $cycleObj.CycleCount -and [int]$cycleObj.CycleCount -gt 0) { $cycles = [int]$cycleObj.CycleCount }
            } catch {}

            if ($design -le 0 -or $full -le 0 -or $cycles -lt 0) {
                try {
                    $tmp = "$env:TEMP\batreport_hktool.html"
                    powercfg /batteryreport /output $tmp 2>$null | Out-Null
                    if (Test-Path $tmp) {
                        $html = Get-Content $tmp -Raw -ErrorAction Stop
                        if ($design -le 0 -and $html -match 'DESIGN CAPACITY.*?(\d[\d,]+)\s*mWh')       { $design = [int]($Matches[1] -replace ',',''); $hasInternal = $true }
                        if ($full   -le 0 -and $html -match 'FULL CHARGE CAPACITY.*?(\d[\d,]+)\s*mWh') { $full   = [int]($Matches[1] -replace ',','') }
                        if ($cycles -lt 0 -and $html -match 'CYCLE COUNT.*?<td>\s*([1-9][0-9]*)')       { $cycles = [int]$Matches[1] }
                        Remove-Item $tmp -Force -ErrorAction SilentlyContinue
                    }
                } catch {}
            }

            if ($design -gt 0 -and $full -gt 0) {
                $health = [math]::Round(($full / $design) * 100, 1)
                if ($health -gt 105) { $health = 100 }
                return @{ DesignmWh=$design; FullmWh=$full; CycleCount=$cycles; HealthPct=$health; HasInternal=$hasInternal }
            }
            return @{ DesignmWh=0; FullmWh=0; CycleCount=-1; HealthPct=-1; HasInternal=$false }
        }

        function Get-StorageInfo {
            $drives = @()
            try {
                foreach ($d in (Get-PhysicalDisk -ErrorAction Stop)) {
                    $rel = $null
                    try { $rel = $d | Get-StorageReliabilityCounter -ErrorAction Stop } catch {}
                    $bus = if ($d.BusType) { [string]$d.BusType } else { 'Unknown' }
                    $mtype = if ($d.MediaType -and $d.MediaType -ne 'Unspecified') { [string]$d.MediaType }
                             elseif ($bus -eq 'NVMe') { 'SSD' }
                             else { 'HDD' }
                    $drives += @{
                        FriendlyName = [string]$d.FriendlyName
                        MediaType    = $mtype
                        BusType      = $bus
                        Size         = [math]::Round($d.Size / 1GB, 0)
                        HealthStatus = [string]$d.HealthStatus
                        WearLevel    = if ($rel -and $null -ne $rel.Wear)         { [int]$rel.Wear }         else { -1 }
                        Temperature  = if ($rel -and $null -ne $rel.Temperature)  { [int]$rel.Temperature }  else { -1 }
                        PowerOnHours = if ($rel -and $null -ne $rel.PowerOnHours) { [int]$rel.PowerOnHours } else { -1 }
                    }
                }
            } catch {}
            return $drives
        }

        function Get-TrueVRAMMap {
            $map = @{}
            try {
                $regPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\00*'
                Get-ItemProperty -Path $regPath -ErrorAction SilentlyContinue | ForEach-Object {
                    $desc = $_.DriverDesc
                    $qw   = $_.'HardwareInformation.qwMemorySize'
                    if ($desc -and $qw -and [double]$qw -gt 0) {
                        $gb = [math]::Round([double]$qw / 1GB, 0)
                        if ($gb -gt 0) { $map[$desc] = $gb }
                    }
                }
            } catch {}
            return $map
        }

        function Get-SystemInfo {
            param($batInfo)
            $cpu     = Get-CimInstance Win32_Processor       -ErrorAction SilentlyContinue | Select-Object -First 1
            $gpuObjs = @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue)
            $gpus    = ($gpuObjs.Name | Where-Object { $_ }) -join ', '
            $vramMap = Get-TrueVRAMMap
            foreach ($go in $gpuObjs) {
                if ($go.Name -and -not $vramMap.ContainsKey($go.Name) -and $go.AdapterRAM -gt 0) {
                    $vramMap[$go.Name] = [math]::Round([double]$go.AdapterRAM / 1GB, 0)
                }
            }

            # Display resolution & refresh rate
            $dispW = 0; $dispH = 0; $hz = 60
            foreach ($go in $gpuObjs) {
                if ($go.CurrentHorizontalResolution -gt $dispW) {
                    $dispW = [int]$go.CurrentHorizontalResolution
                    $dispH = [int]$go.CurrentVerticalResolution
                }
                if ($go.CurrentRefreshRate -gt $hz) { $hz = [int]$go.CurrentRefreshRate }
            }

            $ramObjs = @(Get-CimInstance Win32_PhysicalMemory -ErrorAction SilentlyContinue)
            $ram     = [math]::Round(($ramObjs | Measure-Object -Property Capacity -Sum).Sum / 1GB, 0)
            $smbios  = ($ramObjs | Select-Object -First 1).SMBIOSMemoryType
            $ramType = switch ([int]$smbios) {
                24 { 'DDR3' } 26 { 'DDR4' } 28 { 'LPDDR4' } 29 { 'LPDDR4' } 34 { 'DDR5' } 35 { 'LPDDR5' }
                default {
                    $spd = ($ramObjs | Select-Object -First 1).Speed
                    if ($spd -ge 4400) { 'DDR5' } elseif ($spd -ge 2133) { 'DDR4' } else { 'DDR3' }
                }
            }
            $ramSlots = ($ramObjs | ForEach-Object { "$([math]::Round($_.Capacity/1GB,0)) GB $($_.Speed) MHz" }) -join ' | '

            $os      = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
            $bios    = Get-CimInstance Win32_BIOS            -ErrorAction SilentlyContinue
            $cs      = Get-CimInstance Win32_ComputerSystem  -ErrorAction SilentlyContinue
            $board   = Get-CimInstance Win32_BaseBoard       -ErrorAction SilentlyContinue
            $enc     = Get-CimInstance Win32_SystemEnclosure -ErrorAction SilentlyContinue | Select-Object -First 1
            $disks   = Get-CimInstance Win32_DiskDrive       -ErrorAction SilentlyContinue
            $net     = Get-CimInstance Win32_NetworkAdapterConfiguration -ErrorAction SilentlyContinue | Where-Object { $_.IPEnabled } | Select-Object -First 1
            $diskList = ($disks | ForEach-Object { "$($_.Model) ($([math]::Round($_.Size/1GB,0)) GB)" }) -join '; '

            # --- Multi-Signal Device Classification (Laptop vs Desktop) ---
            $lapScore = 0; $deskScore = 0; $signals = @()
            $chassisCodes = @($enc.ChassisTypes)
            $lapChassis  = @(8,9,10,11,14,30,31,32)
            $deskChassis = @(3,4,5,6,7,13,15,35)

            if ($chassisCodes | Where-Object { $lapChassis -contains $_ })  { $lapScore += 5;  $signals += 'Notebook Chassis' }
            if ($chassisCodes | Where-Object { $deskChassis -contains $_ }) { $deskScore += 5; $signals += 'Desktop/Tower Chassis' }

            if ($cs.PCSystemType -eq 2) { $lapScore += 4; $signals += 'Mobile SystemType' }
            elseif ($cs.PCSystemType -in @(1,3)) { $deskScore += 4; $signals += 'Desktop SystemType' }

            if ($batInfo.HasInternal) { $lapScore += 4; $signals += 'Internal ACPI Battery' }

            $cpuName = "$($cpu.Name)"
            if ($cpuName -match '(i[3579]-\d{4,5}(U|P|H|HS|HX|HK|G[147]|HQ|MQ)\b|Ryzen\s*\d\s*\d{4}(U|H|HS|HX)\b|Ultra\s*\d\s*\d{3}(U|H|V)\b)') {
                $lapScore += 3; $signals += 'Mobile CPU SKU'
            } elseif ($cpuName -match '(i[3579]-\d{4,5}(F|K|KF|KS)?\s*$|Ryzen\s*\d\s*\d{4}(X|XT|X3D|G|GT)?\s*$)' -or "$($cpu.SocketDesignation)" -match 'AM4|AM5|LGA1') {
                $deskScore += 3; $signals += 'Desktop CPU Socket'
            }

            $modelFull = "$($cs.Manufacturer) $($cs.Model) $($board.Product)"
            if ($modelFull -match 'ThinkPad|Latitude|EliteBook|ProBook|Pavilion|Inspiron|VivoBook|ZenBook|TUF\s*Gaming|ROG\s*(Strix|Zephyrus|Flow)|IdeaPad|Legion|LOQ|Nitro|Aspire|Predator|Victus|Omen|Surface|XPS|Spectre|Envy|Katana|Modern|Swift|MateBook|Laptop|Notebook') {
                $lapScore += 3; $signals += 'Laptop Model Signature'
            }
            if ($modelFull -match '\b(H61|H81|H110|H310|H410|H510|H610|B450|B550|B650|B660|B760|Z490|Z590|Z690|Z790|X570|X670|X870|A320|A520|A620|OptiPlex|ProDesk|EliteDesk|ThinkCentre)\b') {
                $deskScore += 3; $signals += 'Desktop Chipset Board'
            }

            $detectedType = if ($lapScore -ge $deskScore) { 'Laptop' } else { 'Desktop' }
            $subtype = if ($detectedType -eq 'Laptop') {
                if ($gpus -match 'RTX|GTX|RX\s*[567]\d{2,3}[MS]|TUF|ROG|Legion|Nitro|Victus|Omen|Predator') { 'Gaming / Creator' }
                elseif ($modelFull -match 'ThinkPad|Latitude|EliteBook|ProBook|ZBook|Precision|XPS|Surface') { 'Business / Ultrabook' }
                else { 'Consumer' }
            } else {
                if ($gpus -match 'RTX|GTX\s*1[06]|RX\s*[5679]\d{2,3}|Arc\s*[AB]') { 'Gaming / Workstation PC' }
                elseif ($chassisCodes -contains 13) { 'All-in-One' }
                elseif ($chassisCodes -contains 35) { 'Mini PC' }
                else { 'Office / Custom PC' }
            }

            return @{
                DeviceType    = $detectedType
                DeviceSubtype = $subtype
                DetectSignals = ($signals -join ' · ')
                CPU           = if ($cpu.Name) { $cpu.Name.Trim() } else { 'Not detected' }
                CPUCores      = if ($cpu.NumberOfCores) { "$($cpu.NumberOfCores) cores / $($cpu.NumberOfLogicalProcessors) threads" } else { 'N/A' }
                CPUSpeed      = if ($cpu.MaxClockSpeed) { "$([math]::Round($cpu.MaxClockSpeed/1000,2)) GHz base" } else { 'N/A' }
                CPUSocket     = if ($cpu.SocketDesignation) { $cpu.SocketDesignation } else { 'N/A' }
                GPU           = if ($gpus) { $gpus } else { 'Not detected' }
                VRAMMap       = $vramMap
                DisplayW      = $dispW
                DisplayH      = $dispH
                RefreshHz     = $hz
                RAM           = $ram
                RAMType       = $ramType
                RAMSlots      = if ($ramSlots) { $ramSlots } else { 'N/A' }
                OS            = if ($os.Caption) { $os.Caption.Trim() } else { 'Unknown' }
                OSVersion     = if ($os.Version) { $os.Version } else { 'N/A' }
                OSBuild       = if ($os.BuildNumber) { "Build $($os.BuildNumber)" } else { 'N/A' }
                InstallDate   = if ($os.InstallDate) { $os.InstallDate.ToString('yyyy-MM-dd') } else { 'N/A' }
                LastBoot      = if ($os.LastBootUpTime) { $os.LastBootUpTime.ToString('yyyy-MM-dd HH:mm') } else { 'N/A' }
                Uptime        = if ($os.LastBootUpTime) { $ts = (Get-Date) - $os.LastBootUpTime; "$($ts.Days)d $($ts.Hours)h $($ts.Minutes)m" } else { 'N/A' }
                SystemName    = if ($cs.Name) { $cs.Name } else { 'N/A' }
                Manufacturer  = if ($cs.Manufacturer) { $cs.Manufacturer } else { 'N/A' }
                Model         = if ($cs.Model) { $cs.Model } else { 'N/A' }
                SystemType    = if ($cs.SystemType) { $cs.SystemType } else { 'N/A' }
                BIOSDate      = if ($bios.ReleaseDate) { $bios.ReleaseDate.ToString('yyyy-MM-dd') } else { 'Unknown' }
                BIOSVersion   = if ($bios.SMBIOSBIOSVersion) { $bios.SMBIOSBIOSVersion } else { 'N/A' }
                BIOSManuf     = if ($bios.Manufacturer) { $bios.Manufacturer } else { 'N/A' }
                BoardManuf    = if ($board.Manufacturer) { $board.Manufacturer } else { 'N/A' }
                BoardModel    = if ($board.Product) { $board.Product } else { 'N/A' }
                Disks         = if ($diskList) { $diskList } else { 'N/A' }
                MACAddress    = if ($net.MACAddress) { $net.MACAddress } else { 'N/A' }
                IPAddress     = if ($net.IPAddress) { $net.IPAddress[0] } else { 'N/A' }
            }
        }

        $bat  = Get-BatteryInfo
        $stor = Get-StorageInfo
        $sys  = Get-SystemInfo $bat
        [PSCustomObject]@{ Bat=$bat; Stor=$stor; Sys=$sys }
    })

    $script:scanHandle = $script:scanPS.BeginInvoke()

    $script:scanTimer = [System.Windows.Threading.DispatcherTimer]::new()
    $script:scanTimer.Interval = [TimeSpan]::FromMilliseconds(320)
    $script:scanTimer.Add_Tick({
        if (-not $script:scanHandle.IsCompleted) {
            $script:dotCount = ($script:dotCount % 3) + 1
            $StatusText.Text = 'Scanning hardware' + ('.' * $script:dotCount)
            return
        }
        $script:scanTimer.Stop()

        try {
            $r = $script:scanPS.EndInvoke($script:scanHandle)[0]
            $script:BatInfo       = $r.Bat
            $script:StorDrives    = $r.Stor
            $script:SysInfo       = $r.Sys
            $script:DeviceSubtype = $r.Sys.DeviceSubtype
            $script:scanDone      = $true

            # Overview population
            $LblCPU.Text          = $r.Sys.CPU
            $LblCPUMeta.Text      = "$($r.Sys.CPUCores)  |  $($r.Sys.CPUSpeed)  |  Socket: $($r.Sys.CPUSocket)"
            $LblGPU.Text          = $r.Sys.GPU
            $bestG = Parse-BestDiscreteGPU $r.Sys.GPU $r.Sys.VRAMMap
            $LblGPUMeta.Text      = if ($bestG.HasDiscrete) {
                "Primary Discrete: $($bestG.Name)" + $(if ($bestG.VRAM_GB -gt 0) { " ($($bestG.VRAM_GB) GB VRAM)" } else { '' })
            } else { 'Integrated Graphics' }

            $LblRAM.Text          = if ($r.Sys.RAM -gt 0) { "$($r.Sys.RAM)" } else { '--' }
            $LblRAMMeta.Text      = "GB $($r.Sys.RAMType)  ($($r.Sys.RAMSlots))"
            $LblModel.Text        = "$($r.Sys.Manufacturer) $($r.Sys.Model)"
            $LblBoard.Text        = "Board: $($r.Sys.BoardManuf) $($r.Sys.BoardModel)"
            $LblDisplay.Text      = if ($r.Sys.DisplayW -gt 0) { "$($r.Sys.DisplayW) x $($r.Sys.DisplayH) @ $($r.Sys.RefreshHz)Hz" } else { 'Standard Display' }
            $LblBIOS.Text         = "BIOS Date: $($r.Sys.BIOSDate)"
            $LblOS.Text           = "$($r.Sys.OS) ($($r.Sys.OSBuild))"
            $LblDetectReason.Text = "$($r.Sys.DeviceType) ($($r.Sys.DeviceSubtype))  --  $($r.Sys.DetectSignals)"
            $LblDeviceSummary.Text = "Classified as $($r.Sys.DeviceType) ($($r.Sys.DeviceSubtype)). Condition survey & pricing engine adapted automatically."

            # Apply Device Mode UI + calculate Base Value
            Apply-DeviceModeUI $r.Sys.DeviceType

            # Battery Tab
            $bat = $r.Bat
            $bcB = [Windows.Media.BrushConverter]::new()
            if ($bat.HealthPct -ge 0 -and $r.Sys.DeviceType -eq 'Laptop') {
                $LblBatHealth.Text  = "$($bat.HealthPct)%"
                $BarBatHealth.Value = [math]::Min($bat.HealthPct, 100)
                if ($bat.HealthPct -ge 80)     { $LblBatHealth.Foreground = $bcB.ConvertFromString('#10B981') }
                elseif ($bat.HealthPct -ge 60) { $LblBatHealth.Foreground = $bcB.ConvertFromString('#F59E0B') }
                else                           { $LblBatHealth.Foreground = $bcB.ConvertFromString('#EF4444') }

                if ($bat.CycleCount -ge 0) { $LblCycles.Text = [string]$bat.CycleCount; $LblCycles.FontSize = 32 }
                else                       { $LblCycles.Text = 'Not reported'; $LblCycles.FontSize = 15 }

                $LblCapNow.Text    = if ($bat.FullmWh -gt 0)   { "$([math]::Round($bat.FullmWh/1000,1)) Wh" } else { 'N/A' }
                $LblCapDesign.Text = if ($bat.DesignmWh -gt 0) { "Design: $([math]::Round($bat.DesignmWh/1000,1)) Wh" } else { '' }
                $LblBatNote.Text   = switch ($true) {
                    ($bat.HealthPct -ge 85) { 'Excellent -- healthy battery, zero BD replacement deduction applied.' }
                    ($bat.HealthPct -ge 65) { 'Good -- moderate wear, minor wear adjustment applied.' }
                    ($bat.HealthPct -ge 45) { 'Fair -- noticeably reduced runtime. Partial BD battery replacement cost deducted.' }
                    default                 { 'Poor -- replacement needed soon. Standard Dhaka replacement cost deducted from resale value.' }
                }
            } elseif ($r.Sys.DeviceType -eq 'Desktop') {
                $LblBatHealth.Text  = 'N/A'
                $BarBatHealth.Value = 0
                $LblCycles.Text     = 'Desktop'
                $LblCycles.FontSize = 20
                $LblCapNow.Text     = 'AC Powered'
                $LblCapDesign.Text  = ''
                $LblBatNote.Text    = 'Desktop PC detected -- no internal battery required. Your valuation score is NOT penalized for missing a battery.'
            } else {
                $LblBatHealth.Text  = 'N/A'
                $BarBatHealth.Value = 0
                $LblCycles.Text     = 'N/A'
                $LblCapNow.Text     = 'N/A'
                $LblCapDesign.Text  = ''
                $LblBatNote.Text    = 'Battery telemetry unavailable or battery removed.'
            }

            # Storage Tab
            $toRemove = [System.Collections.Generic.List[object]]::new()
            foreach ($child in $StoragePanel.Children) {
                if ($child -is [System.Windows.Controls.Border] -and $child.Tag -eq 'drivecard') { $toRemove.Add($child) }
            }
            foreach ($c in $toRemove) { $null = $StoragePanel.Children.Remove($c) }

            if (-not $r.Stor -or $r.Stor.Count -eq 0) {
                $LblStoragePH.Text       = 'No drives detected (requires Administrator access).'
                $LblStoragePH.Visibility = 'Visible'
            } else {
                $LblStoragePH.Visibility = 'Collapsed'
                foreach ($d in $r.Stor) {
                    $card = [Windows.Controls.Border]::new()
                    $card.Tag = 'drivecard'
                    $card.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'CardBg')
                    $card.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, 'BorderCol')
                    $card.BorderThickness = [Windows.Thickness]::new(1)
                    $card.CornerRadius    = [Windows.CornerRadius]::new(12)
                    $card.Padding         = [Windows.Thickness]::new(20)
                    $card.Margin          = [Windows.Thickness]::new(0, 0, 0, 12)

                    $sp = [Windows.Controls.StackPanel]::new()
                    $mkTb = {
                        param($text, $size, $colorKey, $margin)
                        $tb = [System.Windows.Controls.TextBlock]::new()
                        $tb.Text = $text; $tb.FontSize = $size; $tb.TextWrapping = 'Wrap'
                        $tb.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, $colorKey)
                        if ($margin) { $tb.Margin = $margin }
                        $tb
                    }
                    $extNote = if ($d.BusType -eq 'USB') { '  [External USB -- excluded from valuation]' } else { '' }
                    $null = $sp.Children.Add((&$mkTb "$($d.FriendlyName)$extNote" 15 'TextMain' $null))
                    $sub1 = "$($d.BusType) $($d.MediaType)  |  $($d.Size) GB  |  Status: $($d.HealthStatus)"
                    $null = $sp.Children.Add((&$mkTb $sub1 13 'TextSec' ([Windows.Thickness]::new(0,6,0,0))))

                    $metaParts = @()
                    if ($d.WearLevel -ge 0)    { $metaParts += "Wear: $($d.WearLevel)%" }
                    if ($d.Temperature -ge 0)  { $metaParts += "Temp: $($d.Temperature) C" }
                    if ($d.PowerOnHours -ge 0) { $metaParts += "Power-On: $($d.PowerOnHours) hrs" }
                    if ($metaParts.Count -gt 0) {
                        $null = $sp.Children.Add((&$mkTb ($metaParts -join '   |   ') 12 'TextMuted' ([Windows.Thickness]::new(0,4,0,0))))
                    }
                    $card.Child = $sp
                    $null = $StoragePanel.Children.Add($card)
                }
            }

            # System Details Tab
            $LblSysDetailsPH.Visibility = 'Collapsed'
            $s = $r.Sys
            $rows = [System.Collections.ObjectModel.ObservableCollection[object]]::new()
            @(
                [PSCustomObject]@{ Key='Device Classification'; Value="$($s.DeviceType) ($($s.DeviceSubtype))" }
                [PSCustomObject]@{ Key='Detection Signals';     Value=$s.DetectSignals }
                [PSCustomObject]@{ Key='Manufacturer / Model';  Value="$($s.Manufacturer) $($s.Model)" }
                [PSCustomObject]@{ Key='Motherboard';           Value="$($s.BoardManuf) $($s.BoardModel)" }
                [PSCustomObject]@{ Key=''; Value='' }
                [PSCustomObject]@{ Key='Processor';             Value=$s.CPU }
                [PSCustomObject]@{ Key='CPU Cores / Speed';     Value="$($s.CPUCores)  |  $($s.CPUSpeed)" }
                [PSCustomObject]@{ Key='CPU Socket';            Value=$s.CPUSocket }
                [PSCustomObject]@{ Key='Graphics';              Value=$s.GPU }
                [PSCustomObject]@{ Key='Display Mode';          Value="$($s.DisplayW) x $($s.DisplayH) @ $($s.RefreshHz)Hz" }
                [PSCustomObject]@{ Key='RAM Installed';         Value="$($s.RAM) GB $($s.RAMType) ($($s.RAMSlots))" }
                [PSCustomObject]@{ Key='Storage Drives';        Value=$s.Disks }
                [PSCustomObject]@{ Key=''; Value='' }
                [PSCustomObject]@{ Key='OS Name / Build';       Value="$($s.OS) ($($s.OSBuild))" }
                [PSCustomObject]@{ Key='OS Install / Uptime';   Value="Installed $($s.InstallDate)  |  Uptime $($s.Uptime)" }
                [PSCustomObject]@{ Key='BIOS Version / Date';   Value="$($s.BIOSVersion) ($($s.BIOSDate))" }
                [PSCustomObject]@{ Key='System Name / IP';      Value="$($s.SystemName)  |  $($s.IPAddress)" }
            ) | ForEach-Object { $rows.Add($_) }
            $SysDetailsPanel.ItemsSource = $rows

            $bcDone          = [Windows.Media.BrushConverter]::new()
            $now             = Get-Date -Format 'HH:mm'
            $StatusText.Text = "Scan complete ($($s.DeviceType))  $now"
            $StatusDot.Fill  = $bcDone.ConvertFromString('#10B981')
            $FooterText.Text = "Humayoun Kobir Tool v2.0   $($s.DeviceType) Mode   Last scan: $now"
        } catch {
            $StatusText.Text = "Scan error: $($_.Exception.Message)"
            $StatusDot.Fill  = [Windows.Media.Brushes]::Firebrick
        } finally {
            $script:scanPS.Dispose()
            $BtnScan.IsEnabled = $true
        }
    })
    $script:scanTimer.Start()
})

# ---------------------------------------------------------------------------
# Valuation Runner (shared by Survey button & Retail Override Recalc)
# ---------------------------------------------------------------------------
function Parse-TagPair {
    param($combo, $defaultA, $defaultB)
    if ($combo.SelectedItem -and $combo.SelectedItem.Tag) {
        $p = ([string]$combo.SelectedItem.Tag) -split '\|'
        return @($p[0], $p[1])
    }
    return @($defaultA, $defaultB)
}

function Run-ValuationCalculation {
    param([bool]$switchTab = $true)
    if (-not $script:scanDone) {
        [System.Windows.MessageBox]::Show(
            'Run a full scan first (Overview tab) before calculating your valuation.',
            'Scan Required', 'OK', 'Warning')
        return
    }

    $overrideVal = 0.0
    $rawOv = ($TxtRetailOverride.Text -replace '[^\d.]','')
    if ($rawOv) { [double]::TryParse($rawOv, [ref]$overrideVal) | Out-Null }

    if ($script:DeviceType -eq 'Laptop') {
        $s1 = Parse-TagPair $CboLapScreen 0 100
        $s2 = Parse-TagPair $CboLapBody   0 100
        $s3 = Parse-TagPair $CboLapKeys   0 100
        $s4 = Parse-TagPair $CboLapPorts  0 100
        $s5 = Parse-TagPair $CboLapCamSpk 0 100
        $s6 = Parse-TagPair $CboLapAcc    0 95
        $s7 = Parse-TagPair $CboLapRepair 0 100

        $condAvg = [math]::Round((([int]$s1[1] + [int]$s2[1] + [int]$s3[1] + [int]$s4[1] + [int]$s5[1] + [int]$s6[1] + [int]$s7[1]) / 7.0), 0)
        $survey = @{
            ScreenPct      = [double]$s1[0]
            BodyPct        = [double]$s2[0]
            KeyPct         = [double]$s3[0]
            PortPct        = [double]$s4[0]
            CamSpkPct      = [double]$s5[0]
            AccPct         = [double]$s6[0]
            RepairPct      = [double]$s7[0]
            ConditionScore = $condAvg
        }
    } else {
        $d1 = Parse-TagPair $CboDeskPSU    3000 '450W-550W 80+'
        $d2 = Parse-TagPair $CboDeskCase   3500 'Gaming + Air'
        $d3 = Parse-TagPair $CboDeskMon    0    'None'
        $d4 = Parse-TagPair $CboDeskStab   0    100
        $d5 = Parse-TagPair $CboDeskRust   0    100
        $d6 = Parse-TagPair $CboDeskWar    0    90
        $d7 = Parse-TagPair $CboDeskRepair 0    100

        $condAvg = [math]::Round((([int]$d4[1] + [int]$d5[1] + [int]$d6[1] + [int]$d7[1]) / 4.0), 0)
        $survey = @{
            PSUAdd         = [double]$d1[0]; PSULabel  = $d1[1]
            CaseAdd        = [double]$d2[0]; CaseLabel = $d2[1]
            MonitorAdd     = [double]$d3[0]; MonLabel  = $d3[1]
            StabilityPct   = [double]$d4[0]
            DustRustPct    = [double]$d5[0]
            WarrantyPct    = [double]$d6[0]
            RepairPct      = [double]$d7[0]
            ConditionScore = $condAvg
        }
    }

    $res = Calc-FinalValuation $script:DeviceType $script:BaseResult $script:BatInfo $script:StorDrives $survey $overrideVal
    $script:LastValuation = $res

    $LblScore.Text      = "$($res.OverallPct)%"
    $LblScoreSub.Text   = if ($script:DeviceType -eq 'Laptop') {
        "Diag $($res.DiagScore)/100  |  Condition $($res.CondScore)/100"
    } else {
        "Storage $($res.DiagScore)/100  |  Build & Condition $($res.CondScore)/100"
    }
    $LblQuickSale.Text  = 'Tk ' + ('{0:N0}' -f $res.QuickSale)
    $LblPriceRange.Text = 'Tk ' + ('{0:N0}' -f $res.Min) + ' -- Tk ' + ('{0:N0}' -f $res.Max)
    $LblAskCeil.Text    = 'Tk ' + ('{0:N0}' -f $res.AskCeiling)
    $LblPriceNote.Text  = "Fair Midpoint: Tk $('{0:N0}' -f $res.FairMid)  ($($script:DeviceType) BD Market Model)"

    $bRows = [System.Collections.ObjectModel.ObservableCollection[object]]::new()
    foreach ($ln in $res.AuditLines) {
        $amt = [double]$ln.Amount
        $fmt = if ($amt -ge 0) { "+ Tk $('{0:N0}' -f $amt)" } else { "- Tk $('{0:N0}' -f [math]::Abs($amt))" }
        $bRows.Add([PSCustomObject]@{ Item = $ln.Item; AmountFormatted = $fmt })
    }
    $BreakdownList.ItemsSource = $bRows

    $PriceCard.Visibility      = 'Visible'
    $BreakdownCard.Visibility  = 'Visible'
    $BtnCopySummary.Visibility = 'Visible'
    $BtnExportJSON.Visibility  = 'Visible'
    $StatusText.Text           = 'BD valuation ready'
    if ($switchTab) { $MainTabs.SelectedIndex = 5 }
}

$BtnCondition.Add_Click({ Run-ValuationCalculation $true })
$BtnRecalc.Add_Click({ Run-ValuationCalculation $false })

# ---------------------------------------------------------------------------
# Copy Buyer-Ready Listing Summary (Bikroy / FB Marketplace)
# ---------------------------------------------------------------------------
$BtnCopySummary.Add_Click({
    if (-not $script:LastValuation) { return }
    $s = $script:SysInfo
    $r = $script:LastValuation
    $batLine = if ($script:DeviceType -eq 'Laptop' -and $script:BatInfo.HealthPct -ge 0) {
        "Battery Health: $($script:BatInfo.HealthPct)%"
    } else {
        "Device Type: Desktop PC (AC Powered)"
    }
    $summary = @"
=== HK-Tool Verified Hardware Report ===
Device: $($s.Manufacturer) $($s.Model) [$($script:DeviceType)]
CPU: $($s.CPU) ($($s.CPUCores))
GPU: $($s.GPU)
RAM: $($s.RAM) GB $($s.RAMType)
Storage: $($s.Disks)
Display: $($s.DisplayW)x$($s.DisplayH) @ $($s.RefreshHz)Hz
$batLine
Overall Health & Condition Score: $($r.OverallPct)%
Estimated Fair BD Price: Tk $('{0:N0}' -f $r.Min) - Tk $('{0:N0}' -f $r.Max)
Verified locally via Humayoun Kobir Tool (hktool.vercel.app)
"@
    [System.Windows.Clipboard]::SetText($summary)
    $StatusText.Text = 'Listing summary copied to clipboard!'
})

# ---------------------------------------------------------------------------
# Export Full JSON Audit Report
# ---------------------------------------------------------------------------
$BtnExportJSON.Add_Click({
    if (-not $script:scanDone -or -not $script:LastValuation) {
        [System.Windows.MessageBox]::Show('Run a scan and calculate valuation first.', 'No Data', 'OK', 'Warning')
        return
    }
    $report = [ordered]@{
        ToolVersion       = '2.0-BD'
        Timestamp         = (Get-Date).ToString('o')
        DeviceType        = $script:DeviceType
        DeviceSubtype     = $script:DeviceSubtype
        System            = $script:SysInfo
        Battery           = $script:BatInfo
        Storage           = $script:StorDrives
        BaseHardwareValue = $script:BaseResult.BaseValue
        Valuation         = [ordered]@{
            OverallPct    = "$($script:LastValuation.OverallPct)%"
            QuickSaleBDT  = $script:LastValuation.QuickSale
            FairMinBDT    = $script:LastValuation.Min
            FairMaxBDT    = $script:LastValuation.Max
            AskCeilingBDT = $script:LastValuation.AskCeiling
            Breakdown     = $script:LastValuation.AuditLines
        }
    }
    $json = $report | ConvertTo-Json -Depth 6
    $path = "$([Environment]::GetFolderPath('Desktop'))\HKT_Report_$(Get-Date -Format 'yyyyMMdd_HHmmss').json"
    try {
        $json | Out-File -FilePath $path -Encoding UTF8 -Force
        [System.Windows.MessageBox]::Show("Report exported successfully to:`n$path", 'Export Complete', 'OK', 'Information')
    } catch {
        [System.Windows.MessageBox]::Show("Failed to export report:`n$($_.Exception.Message)", 'Export Error', 'OK', 'Error')
    }
})

# ---------------------------------------------------------------------------
# Launch
# ---------------------------------------------------------------------------
$null = $window.ShowDialog()
