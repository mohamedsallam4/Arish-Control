<div align="center">

<!-- Animated Main Title Banner -->
<a href="https://github.com/mohamedsallam4/Arish-Control">
  <img src="https://readme-typing-svg.demolab.com?font=Fira+Code&weight=800&size=38&duration=2500&pause=2000&color=38BDF8&center=true&vCenter=true&width=820&height=65&lines=ARISH+CONTROL+SYSTEM;SMART+CREDIT+HOURS+PLATFORM" alt="Arish Control System" />
</a>

<!-- Animated Subtitle Typing SVG -->
<a href="https://github.com/mohamedsallam4/Arish-Control">
  <img src="https://readme-typing-svg.demolab.com?font=Fira+Code&weight=600&size=20&duration=3200&pause=1000&color=F59E0B&center=true&vCenter=true&multiline=true&repeat=true&width=780&height=70&lines=Faculty+of+Computers+%26+Information+%E2%80%94+Arish+University;4.0+GPA+Engine+%E2%80%A2+Blind+Grading+%E2%80%A2+Tamper-Proof+Audit+Trail" alt="Typing SVG" />
</a>

<br/>

<!-- Tech & Platform Badges -->
<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Dart-3.x-0175C2?style=for-the-badge&logo=dart&logoColor=white" alt="Dart" />
  <img src="https://img.shields.io/badge/Platform-Windows%20%7C%20Web-0D9488?style=for-the-badge&logo=windows&logoColor=white" alt="Platform" />
  <img src="https://img.shields.io/badge/Google%20Drive-Cloud%20Sync-1E3A8A?style=for-the-badge&logo=googledrive&logoColor=F59E0B" alt="Google Drive" />
  <img src="https://img.shields.io/badge/Credit%20Hours-4.0%20Scale-B45309?style=for-the-badge&logo=googleclassroom&logoColor=white" alt="Credit Hours" />
  <img src="https://img.shields.io/badge/Security-PIN%20Lock%20%26%20Audit-DC2626?style=for-the-badge&logo=shield&logoColor=white" alt="Security" />
</p>

<p align="center">
  <b>An enterprise-grade, cross-platform academic examination and control management system engineered for the Faculty of Computers and Information, Arish University.</b>
</p>

[Key Features](#-key-features) • [System Workflow](#-examination--control-workflow) • [Grading Rules](#-credit-hours--40-scale-grading-engine) • [Official Reports](#-official-document--report-generator) • [Quick Start](#-installation--quick-start)

</div>

---

## 🎬 Live Interface Preview

<div align="center">
  <img src="https://placehold.co/1000x480/0B1324/F59E0B.png?text=Arish+Control+System+%7C+Executive+Dashboard+%26+Smart+Grading" alt="Arish Control System Preview" width="92%" />
  <br/>
  <sub><i>Executive Dashboard featuring real-time department filtering (CS, IS, IT), KPI analytics, and animated navigation.</i></sub>
</div>

---

## 🚀 Key Features

| Module | Capabilities & Highlights |
| :--- | :--- |
| **🎓 Credit Hours & GPA Engine** | Full automation of `40/60` mark distribution (`5` Attendance + `10` Practical + `15` Midterm + `10` Oral + `60` Written), enforcing the mandatory **30% written exam threshold (18/60)**, Pass/Fail general requirements, Semester `GPA`, and Cumulative `CGPA`. |
| **🔐 Blind Grading & Secret Numbers** | Generates randomized or sequential **Secret Numbers** per course, exports anonymous grading sheets for professors, keeps decryption keys restricted to the Control Head, and auto-maps scores back to real student seat numbers. |
| **🛡️ Tamper-Proof Result Locking** | PIN-protected **Result Finalization (`Lock Final Result`)** converts the entire application into strict **Read-Only mode** upon official approval by the Dean and Control Committee, preventing accidental or unauthorized edits. |
| **📜 Real-Time Audit Trail** | Every grade entry, modification, student record update, Excel import, or lock/unlock action is logged with exact timestamps, details, and actor attribution—exportable as an official Excel audit report. |
| **📊 Smart Excel & Clipboard Parser** | Supports instant `Ctrl + V` clipboard pasting directly from Microsoft Excel as well as `.xls`, `.xlsx`, `.csv`, and `.tsv` file imports, plus multi-sheet Excel workbook exports. |
| **☁️ Resilient Storage & Cloud Sync** | Automatic local persistence (`SharedPreferences` / `LocalStorage` / File I/O), one-click full `.json` snapshot backup & restore, and **Google Drive API v3** synchronization. |
| **🎨 Executive Dual-Theme UI/UX** | Responsive layout built for both **Windows Desktop** and **Web**, featuring an animated collapsible sidebar, interactive hover-glow KPI cards, and **Obsidian Dark** & **Royal Pearl Light** themes. |

---

## 🔄 Examination & Control Workflow

```mermaid
flowchart LR
    A[📥 Student & Course Setup<br/>Excel / Manual] --> B[🔑 Secret Numbers<br/>Blind Coding]
    B --> C[📝 Smart Grading Grid<br/>40 CW + 60 Written]
    C --> D[🧮 4.0 GPA & CGPA<br/>Auto-Calculation]
    D --> E{🔒 Result Finalization<br/>PIN Lock}
    E -->|Locked Read-Only| F[📄 Official Reports<br/>PDF / Word / Excel]
    E -->|Audit Trail| G[📜 Security Audit Log<br/>Timestamped History]

    style A fill:#1E3A8A,stroke:#60A5FA,color:#fff
    style B fill:#B45309,stroke:#F59E0B,color:#fff
    style C fill:#0D9488,stroke:#5EEAD4,color:#fff
    style D fill:#1D4ED8,stroke:#93C5FD,color:#fff
    style E fill:#991B1B,stroke:#F87171,color:#fff
    style F fill:#065F46,stroke:#34D399,color:#fff
    style G fill:#0F172A,stroke:#F59E0B,color:#fff
```

---

## 🧮 Credit Hours & 4.0-Scale Grading Engine

<details>
<summary><b>Click to expand the Official University Grading Scale & Bylaws</b></summary>
<br/>

* **Passing Threshold:** Students must score at least **30% (`18 / 60`)** in the final written exam to pass the course; otherwise, an automatic `F` (`0.00` points) is assigned regardless of coursework marks.
* **General Requirements (`GENERAL`):** Evaluated on a Pass/Fail basis; earned hours are credited without affecting GPA/CGPA weights.

| Percentage (%) | Letter Grade | Grade Points | Status |
| :---: | :---: | :---: | :---: |
| `97% – 100%` | **A+** | `4.00` | Excellent |
| `93% – < 97%` | **A** | `4.00` | Excellent |
| `89% – < 93%` | **A-** | `3.70` | Excellent |
| `84% – < 89%` | **B+** | `3.30` | Very Good |
| `80% – < 84%` | **B** | `3.00` | Very Good |
| `76% – < 80%` | **B-** | `2.70` | Very Good |
| `73% – < 76%` | **C+** | `2.30` | Good |
| `70% – < 73%` | **C** | `2.00` | Good |
| `67% – < 70%` | **C-** | `1.70` | Pass |
| `64% – < 67%` | **D+** | `1.30` | Pass |
| `60% – < 64%` | **D** | `1.00` | Pass |
| `< 60%` or Written `< 18` | **F** | `0.00` | Fail |
| Absent | **Abs** | `0.00` | Absent |

</details>

---

## 📄 Official Document & Report Generator

The built-in reporting engine generates print-ready **A4 HTML/PDF**, **Microsoft Word (`.doc`)**, and **Formatted Excel (`.xls` / SpreadsheetML)** documents branded with the official **Arish University** & **Faculty of Computers and Information** vector emblems:

1. **Committee Attendance & Exit Sheets:** Auto-paginated by customizable committee capacity with signature blocks for invigilators and control heads.
2. **Coursework Breakdown Sheets (40 Marks):** Detailed breakdown (`5 + 10 + 15 + 10`) signed by the course instructor.
3. **Final Grading Master Sheets (100 Marks):** Complete course result sheet with pass/fail/absence KPIs and success rate statistics.
4. **Desk Seating Slips (4 Cards per A4):** Ready-to-cut exam desk labels displaying seat numbers and enrolled courses.
5. **Individual & Batch Student Transcripts:** Official academic certificates showing semester `GPA`, cumulative `CGPA`, and earned hours.
6. **Master Result Sheet (Excel):** Multi-course department-wide matrix with color-coded grades and final academic standing.
7. **Top Students & Honors List:** Ranked honor roll highlighting Dean's List candidates (`CGPA >= 3.0` with zero failures).
8. **Course Quality Audit Report:** Statistical quality assurance metrics (pass percentages, mean coursework, and mean written scores).
9. **Security Audit Trail Sheet:** Chronological log of all system events and result locking records.

---

## 🗂️ Project Architecture

```text
lib/
├── main.dart                          # Application entry, responsive shell, animated sidebar & dialogs
├── data/
│   └── seed_level3_data.dart          # Initial Level 3 cohort (CS, IS, IT) & curriculum metadata
├── models/
│   └── control_models.dart            # CourseMetadata, StudentRecord, GradeEntry & AuditLogEntry
├── services/
│   ├── database_service.dart          # State management, GPA engine, PIN locking & JSON backup/restore
│   ├── report_service.dart            # HTML5/PDF, Word & Multi-sheet Excel report generator + parsers
│   ├── google_drive_service.dart      # Google Drive API v3 & OAuth 2.0 cloud synchronization
│   ├── file_download_helper.dart      # Cross-platform file download, printing & file picker
│   └── storage_helper.dart            # LocalStorage & Desktop File I/O persistence abstraction
└── theme/
    ├── premium_theme.dart             # Obsidian Dark & Royal Pearl Light themes + Hover animations
    └── control_logos.dart             # Embedded SVG vector logos & official report headers
```

---

## 🛠️ Installation & Quick Start

### Prerequisites
* **Flutter SDK** (`>= 3.2.0`)
* **Dart SDK** (`>= 3.2.0`)
* **Google Chrome** (for Web) or **Visual Studio C++ Desktop Tools** (for Windows Desktop)

### Run Locally

```bash
# 1. Clone the repository
git clone https://github.com/mohamedsallam4/Arish-Control.git
cd Arish-Control

# 2. Install dependencies
flutter pub get

# 3. Run on Windows Desktop
flutter run -d windows

# Or run on Web (Chrome)
flutter run -d chrome
```

### Default Security & Control Credentials
* **Result Locking / Unlocking PIN:** `2026` *(configurable in `DatabaseService`)*
* **Google Drive Cloud Sync:** Supports instant one-click export + browser upload, or automated background sync via Google Cloud OAuth 2.0 Client ID.

---

<div align="center">

### **Engineered & Developed by [Mohamed Sallam](https://github.com/mohamedsallam4)**
*Faculty of Computers and Information — Arish University*

<br/>

<a href="https://github.com/mohamedsallam4/Arish-Control">
  <img src="https://img.shields.io/badge/GitHub-mohamedsallam4%2FArish--Control-1E3A8A?style=for-the-badge&logo=github&logoColor=F59E0B" alt="GitHub Repository" />
</a>

</div>
