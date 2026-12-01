# Humayoun Kobir Tool (HK-Tool v2.0)

<div align="center">

<img src="logo.png" alt="Humayoun Kobir Tool Logo" width="96" style="border-radius: 16px; margin-bottom: 12px;"/>

### কেনা-বেচার আগে পিসির আসল দাম জানুন — Know what any Windows PC is really worth.

A zero-install Windows hardware diagnostic utility and **Bangladesh second-hand resale valuation engine** for laptops and desktops. Runs directly in PowerShell with automatic device detection and device-specific condition surveys.

[Website](https://hktool.vercel.app) • [GitHub Repository](https://github.com/humayunk45423/HK-Tool) • [Installer Endpoint](https://hktool.vercel.app/i)

---

</div>

## How to Run It

Open **Windows Terminal (Admin)** or **PowerShell (Admin)** (`Win + X`) and run:

```powershell
irm https://hktool.vercel.app/i | iex
```

Nothing is permanently installed. The bootstrap script (`i.ps1`) self-elevates, downloads the latest `HumayounTool_v1.ps1` directly from GitHub with cache-busting, runs the WPF interface, and cleans up the temporary file on exit.

---

## What's New in v2.0 (BD-HVE Valuation Architecture)

### 1. Multi-Signal Laptop vs. Desktop Auto-Detection
Instead of guessing from battery presence alone, HK-Tool classifies the machine using 5 hardware signals:
- `Win32_SystemEnclosure.ChassisTypes` (Notebook/Convertible vs. Tower/Desktop/Mini PC/AIO)
- `Win32_ComputerSystem.PCSystemType` (Mobile vs. Desktop/Workstation)
- CPU SKU & Socket architecture (`U/P/H/HS/HX` mobile chips vs. `F/K/KF/X/X3D/G` desktop chips & `AM4/AM5/LGA` sockets)
- Motherboard chipset & model signature (`ThinkPad/Latitude/EliteBook/TUF/ROG` vs. `H61–Z790 / B450–X870`)
- Internal ACPI battery check (filtering out external USB UPS devices)

Users can also flip modes manually via **Switch Mode** in the Overview header if needed.

### 2. Device-Specific Condition Surveys
- **Laptop Survey**: Screen & panel flaws, hinges & chassis wear, keyboard & trackpad, ports/charging jack/Wi-Fi, webcam/mic/speakers, charger/box/BD warranty, and repair/liquid history.
- **Desktop Survey**: Captures hardware Windows cannot read via WMI — **PSU wattage/80+ rating**, **casing & CPU cooling/AIO**, **optional included monitor**, motherboard/PCIe/thermal stability, **Bangladesh humidity/rust inspection**, Star Tech/Ryans warranty stickers & mining history, and chip-level repair history.

### 3. Dual Bangladesh Market Valuation Engines (BD-HVE v2)
- **Laptop Engine (SKU + Series Model)**:
  - Non-linear BD generation curve across Intel 3rd–14th Gen, Core Ultra, and AMD Ryzen 2000–AI 300.
  - Brand liquidity tiers (ThinkPad X1/T/P, EliteBook, Latitude, XPS, ROG, Legion vs. standard consumer vs. budget lines).
  - **Hybrid-safe GPU parser** with **64-bit Registry VRAM detection** (`HardwareInformation.qwMemorySize`) so Optimus/switchable laptops (e.g., Radeon + RTX 3050/4060) are never misread.
  - Display resolution & refresh-rate detection (`768p`, `1080p`, `2K/4K`, `120Hz–240Hz`).
  - **Repair-Cost-Anchored Battery Deductions**: Deducts realistic Dhaka replacement costs (৳3,200–৳5,500) rather than slashing the entire laptop's percentage value.
- **Desktop Engine (Multiplan Component-Sum Model)**:
  - Prices every detected internal component separately (Desktop CPU, Motherboard chipset, DDR3/4/5 RAM, Desktop GPU + VRAM, per-drive NVMe/SATA SSD/HDD while excluding external USB drives).
  - Zero penalty for not having a battery.
  - Adds declared PSU, casing/cooling, and optional monitor, then applies a realistic BD complete-build liquidity adjustment (`-8%`).
- **3-Tier BD Resale Output + Itemized Audit Breakdown**:
  - **Quick Sale / Shop Buyback** (Multiplan / IDB shop offer)
  - **Fair Direct Resale Range** (Bikroy / Facebook Marketplace sweet spot)
  - **Asking Price Ceiling** (Starting listing price with BD bargaining margin)
  - Optional **Retail Price Anchor** input to cross-anchor against current Star Tech / Ryans new prices.
  - One-click **Copy Listing Summary** and **Export JSON Report** to Desktop.

---

## Data Privacy & Local Execution

- **Zero Telemetry**: No serial numbers, MAC/IP addresses, or hardware logs ever leave your PC.
- **Auditable Open Source**: Uncompiled PowerShell script — inspect every WMI query and pricing rule before running.

## Repository Structure

```text
HK-Tool/
├── index.html                           # Minimal bilingual (BN/EN) landing page with Light/Dark theme
├── i.ps1                                # Bootstrap installer stub (served at /i)
├── HumayounTool_v1.ps1                  # Main WPF diagnostic GUI & BD-HVE v2 valuation engine
├── vercel.json                          # Vercel /i edge rewrite
├── logo.png                             # Application & site logo
├── robots.txt                           # Search crawler directives
├── sitemap.xml                          # XML sitemap
└── README.md                            # Project documentation
```

## License

MIT License.
