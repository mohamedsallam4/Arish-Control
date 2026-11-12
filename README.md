Key Features • System Workflow • Grading Rules • Official Reports • Quick Start🎬 Live Interface Preview🚀 Key FeaturesModuleCapabilities & Highlights🎓 Credit Hours & GPA EngineFull automation of 40/60 mark distribution (5 Attendance + 10 Practical + 15 Midterm + 10 Oral + 60 Written), enforcing the mandatory 30% written exam threshold (18/60), Pass/Fail general requirements, Semester GPA, and Cumulative CGPA.🔐 Blind Grading & Secret NumbersGenerates randomized or sequential Secret Numbers per course, exports anonymous grading sheets for professors, keeps decryption keys restricted to the Control Head, and auto-maps scores back to real student seat numbers.🛡️ Tamper-Proof Result LockingPIN-protected Result Finalization (Lock Final Result) converts the entire application into strict Read-Only mode upon official approval by the Dean and Control Committee, preventing accidental or unauthorized edits.📜 Real-Time Audit TrailEvery grade entry, modification, student record update, Excel import, or lock/unlock action is logged with exact timestamps, details, and actor attribution—exportable as an official Excel audit report.📊 Smart Excel & Clipboard ParserSupports instant Ctrl + V clipboard pasting directly from Microsoft Excel as well as .xls, .xlsx, .csv, and .tsv file imports, plus multi-sheet Excel workbook exports.☁️ Resilient Storage & Cloud SyncAutomatic local persistence (SharedPreferences / LocalStorage / File I/O), one-click full .json snapshot backup & restore, and Google Drive API v3 synchronization.🎨 Executive Dual-Theme UI/UXResponsive layout built for both Windows Desktop and Web, featuring an animated collapsible sidebar, interactive hover-glow KPI cards, and Obsidian Dark & Royal Pearl Light themes.🔄 Examination & Control Workflowflowchart LR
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
🧮 Credit Hours & 4.0-Scale Grading EnginePassing Threshold: Students must score at least 30% (18 / 60) in the final written exam to pass the course; otherwise, an automatic F (0.00 points) is assigned regardless of coursework marks.General Requirements (GENERAL): Evaluated on a Pass/Fail basis; earned hours are credited without affecting GPA/CGPA weights.Percentage (%)Letter GradeGrade PointsStatus97% – 100%A+4.00Excellent93% – < 97%A4.00Excellent89% – < 93%A-3.70Excellent84% – < 89%B+3.30Very Good80% – < 84%B3.00Very Good76% – < 80%B-2.70Very Good73% – < 76%C+2.30Good70% – < 73%C2.00Good67% – < 70%C-1.70Pass64% – < 67%D+1.30Pass60% – < 64%D1.00Pass< 60% or Written < 18F0.00FailAbsentAbs0.00Absent📄 Official Document & Report GeneratorThe built-in reporting engine generates print-ready A4 HTML/PDF, Microsoft Word (.doc), and Formatted Excel (.xls / SpreadsheetML) documents branded with the official Arish University & Faculty of Computers and Information vector emblems:Committee Attendance & Exit Sheets: Auto-paginated by customizable committee capacity with signature blocks for invigilators and control heads.Coursework Breakdown Sheets (40 Marks): Detailed breakdown (5 + 10 + 15 + 10) signed by the course instructor.Final Grading Master Sheets (100 Marks): Complete course result sheet with pass/fail/absence KPIs and success rate statistics.Desk Seating Slips (4 Cards per A4): Ready-to-cut exam desk labels displaying seat numbers and enrolled courses.Individual & Batch Student Transcripts: Official academic certificates showing semester GPA, cumulative CGPA, and earned hours.Master Result Sheet (Excel): Multi-course department-wide matrix with color-coded grades and final academic standing.Top Students & Honors List: Ranked honor roll highlighting Dean's List candidates (CGPA >= 3.0 with zero failures).Course Quality Audit Report: Statistical quality assurance metrics (pass percentages, mean coursework, and mean written scores).Security Audit Trail Sheet: Chronological log of all system events and result locking records.🗂️ Project Architecturelib/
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
🛠️ Installation & Quick StartPrerequisitesFlutter SDK (>= 3.2.0)Dart SDK (>= 3.2.0)Google Chrome (for Web) or Visual Studio C++ Desktop Tools (for Windows Desktop)Run Locally# 1. Clone the repository
git clone https://github.com/mohamedsallam4/Arish-Control.git
cd Arish-Control

# 2. Install dependencies
flutter pub get

# 3. Run on Windows Desktop
flutter run -d windows

# Or run on Web (Chrome)
flutter run -d chrome
Default Security & Control CredentialsResult Locking / Unlocking PIN: 2026 (configurable in DatabaseService)Google Drive Cloud Sync: Supports instant one-click export + browser upload, or automated background sync via Google Cloud OAuth 2.0 Client ID.Engineered & Developed by Mohamed SallamFaculty of Computers and Information — Arish University
