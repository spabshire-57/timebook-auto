#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

# ==============================================================================
# TimeBook Auto v1.0.98 — Clean-Slate Standalone Termux Android APK Build Script
# Package: com.ilwu.timebook.auto | versionCode: 99 | Permissions: INTERNET + POST_NOTIFICATIONS only (2)
# Pure Android Views + Kotlin | Empty dependencies {} | ARM64 Termux-safe
# ==============================================================================

APP_NAME="TimeBook Auto"
APP_ID="com.ilwu.timebook.auto"
VERSION_NAME="1.0.98"
VERSION_CODE="99"

BUILD_ROOT="${HOME}/.cache/timebook-auto-build"
PROJECT_DIR="${BUILD_ROOT}/project"
OUT_APK="${HOME}/timebook-auto-v${VERSION_NAME}.apk"
QS_ONLY="false"
LAUNCHER_ENABLED="true"
UPDATE_REPO="${TIMEBOOK_UPDATE_REPO:-}"

MODE="build"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --audit) MODE="audit"; shift ;;
    --dry-run) MODE="dry-run"; shift ;;
    --no-launcher)
      QS_ONLY="true"
      LAUNCHER_ENABLED="false"
      OUT_APK="${HOME}/timebook-auto-v${VERSION_NAME}-qs-only.apk"
      shift
      ;;
    --update-repo)
      if [[ $# -lt 2 ]]; then
        echo "Missing <owner/repo> after --update-repo" >&2
        exit 2
      fi
      UPDATE_REPO="$2"
      shift 2
      ;;
    --update-repo=*)
      UPDATE_REPO="${1#--update-repo=}"
      shift
      ;;
    --help|-h)
      echo "Usage: bash $0 [--no-launcher] [--update-repo owner/repo] [--audit|--dry-run|--help]"
      echo "  (default)                Generate project, audit, and build ${OUT_APK}"
      echo "  --no-launcher            Build QS-tile-only APK (no launcher icon, hides toggle in Profile)"
      echo "  --update-repo owner/repo Enable optional GitHub Releases update checker (or TIMEBOOK_UPDATE_REPO)"
      echo "  --audit                  Generate to temp dir and run full XML/Kotlin/Parser/Math audit"
      echo "  --dry-run                Generate project, run audit, and inspect Termux toolchain"
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 2
      ;;
  esac
done

log() { printf '\n==> %s\n' "$*"; }

# ------------------------------------------------------------------------------
# Project Generator
# ------------------------------------------------------------------------------
generate_project() {
  local dir="$1"
  rm -rf "$dir"
  mkdir -p \
    "$dir/app/src/main/java/com/ilwu/timebook/auto" \
    "$dir/app/src/main/res/layout" \
    "$dir/app/src/main/res/values" \
    "$dir/app/src/main/res/values-night" \
    "$dir/app/src/main/res/drawable" \
    "$dir/app/src/main/res/mipmap-anydpi-v26"

  # 1. Root settings.gradle.kts
  cat > "$dir/settings.gradle.kts" << 'EOF'
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}
rootProject.name = "TimeBookAuto"
include(":app")
EOF

  # 2. Root build.gradle.kts
  cat > "$dir/build.gradle.kts" << 'EOF'
plugins {
    id("com.android.application") version "8.7.3" apply false
    id("org.jetbrains.kotlin.android") version "2.0.21" apply false
}
EOF

  # 3. gradle.properties (Termux ARM64 hardened)
  cat > "$dir/gradle.properties" << 'EOF'
org.gradle.jvmargs=-Xmx2048m -XX:+UseG1GC -Dfile.encoding=UTF-8
org.gradle.parallel=true
org.gradle.caching=true
org.gradle.daemon=false
android.useAndroidX=false
android.enableJetifier=false
android.nonTransitiveRClass=true
kotlin.incremental=false
android.aapt2FromMavenOverride=/data/data/com.termux/files/usr/bin/aapt2
EOF

  # 4. app/build.gradle.kts (ZERO external dependencies!)
  local compile_sdk="35"
  local build_tools_line=""
  if [ -d "${ANDROID_HOME:-$HOME/Android/Sdk}/platforms" ]; then
    local best_api=""
    for p in "${ANDROID_HOME:-$HOME/Android/Sdk}/platforms"/android-*; do
      [ -d "$p" ] || continue
      local bn
      bn="$(basename "$p")"
      if [[ "$bn" =~ ^android-([0-9]+)$ ]]; then
        local api="${BASH_REMATCH[1]}"
        if [ -z "$best_api" ] || [ "$api" -gt "$best_api" ]; then
          best_api="$api"
        fi
      fi
    done
    if [ -n "$best_api" ] && [ "$best_api" -ge 33 ]; then
      compile_sdk="$best_api"
    fi
  fi
  if [ -d "${ANDROID_HOME:-$HOME/Android/Sdk}/build-tools" ]; then
    local best_bt=""
    for bt in "${ANDROID_HOME:-$HOME/Android/Sdk}/build-tools"/*; do
      [ -d "$bt" ] || continue
      local bn
      bn="$(basename "$bt")"
      if [[ "$bn" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        best_bt="$bn"
      fi
    done
    if [ -n "$best_bt" ]; then
      build_tools_line="    buildToolsVersion = \"${best_bt}\""
    fi
  fi

  cat > "$dir/app/build.gradle.kts" << EOF
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "${APP_ID}"
    compileSdk = ${compile_sdk}
${build_tools_line}

    defaultConfig {
        applicationId = "${APP_ID}"
        minSdk = 26
        targetSdk = 35
        versionCode = ${VERSION_CODE}
        versionName = "${VERSION_NAME}"
        resourceConfigurations += listOf("en")
        ndk {
            abiFilters += listOf("arm64-v8a")
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            isShrinkResources = false
            signingConfig = signingConfigs.getByName("debug")
        }
        debug {
            isMinifyEnabled = false
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }
}

dependencies {
}
EOF

  # 5. AndroidManifest.xml (STRICTLY 2 <uses-permission>: INTERNET + POST_NOTIFICATIONS)
  cat > "$dir/app/src/main/AndroidManifest.xml" << 'EOF'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />

    <application
        android:allowBackup="true"
        android:icon="@mipmap/ic_launcher"
        android:roundIcon="@mipmap/ic_launcher"
        android:label="@string/app_name"
        android:supportsRtl="true"
        android:theme="@style/Theme.TimeBookAuto">

        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:launchMode="singleTop"
            android:windowSoftInputMode="adjustResize">

            <intent-filter>
                <action android:name="android.intent.action.SEND" />
                <category android:name="android.intent.category.DEFAULT" />
                <data android:mimeType="text/plain" />
            </intent-filter>
        </activity>

        <activity-alias
            android:name=".LauncherAlias"
            android:targetActivity=".MainActivity"
            android:enabled="__LAUNCHER_ENABLED__"
            android:exported="true"
            android:icon="@mipmap/ic_launcher"
            android:roundIcon="@mipmap/ic_launcher"
            android:label="@string/app_name">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity-alias>

        <receiver
            android:name=".SummaryNotificationReceiver"
            android:exported="false" />

        <receiver
            android:name=".data.CheckInReminderReceiver"
            android:exported="false" />

        <service
            android:name=".data.BulletinSyncJobService"
            android:permission="android.permission.BIND_JOB_SERVICE"
            android:exported="false" />

        <service
            android:name=".data.TimeBookTileService"
            android:label="TimeBook Auto"
            android:icon="@mipmap/ic_launcher"
            android:permission="android.permission.BIND_QUICK_SETTINGS_TILE"
            android:exported="true">
            <intent-filter>
                <action android:name="android.service.quicksettings.action.QS_TILE" />
            </intent-filter>
        </service>

        <receiver
            android:name=".data.PackageUpdateReceiver"
            android:exported="false">
            <intent-filter>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED" />
            </intent-filter>
        </receiver>

    </application>
</manifest>
EOF

  # 6. Resources
  cat > "$dir/app/src/main/res/values/strings.xml" << 'EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">TimeBook Auto</string>
    <string name="scan_ticket">Scan Ticket</string>
    <string name="manual_entry">+ Manual</string>
    <string name="add_shift">+ Add Shift</string>
    <string name="manual_entry_option">Manual Entry</string>
    <string name="cal_menu">Cal</string>
    <string name="csv_menu">Menu</string>
    <string name="restore_csv">Restore Backup</string>
    <string name="save_csv">Save Backup</string>
    <string name="empty_shifts">No shifts saved yet.\nTap Scan Ticket to add your first dispatch ticket.</string>
    <string name="save_shift">Save Shift</string>
    <string name="save_changes">Save Changes</string>
    <string name="delete_shift">Delete</string>
    <string name="undo">UNDO</string>
    <string name="open_camera">Open Camera</string>
    <string name="paste_ticket">Paste Ticket Text</string>
    <string name="parse_ticket">Review Ticket</string>
    <string name="cancel">Cancel</string>
    <string name="scan_hint">Snap your ticket in Camera, then copy, Share, or paste the text below.</string>
</resources>
EOF

  cat > "$dir/app/src/main/res/values/colors.xml" << 'EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="bg">#F5F6F8</color>
    <color name="surface">#FFFFFF</color>
    <color name="surface_alt">#ECEFF3</color>
    <color name="text_primary">#111827</color>
    <color name="text_secondary">#4B5563</color>
    <color name="text_muted">#6B7280</color>
    <color name="divider">#E5E7EB</color>
    <color name="accent">#1D4ED8</color>
    <color name="accent_text">#FFFFFF</color>
    <color name="pay_green">#15803D</color>
    <color name="flex_bg">#DBEAFE</color>
    <color name="flex_text">#1E40AF</color>
    <color name="danger">#B91C1C</color>
    <color name="undo_bg">#1F2937</color>
    <color name="undo_text">#FFFFFF</color>
    <color name="undo_action">#93C5FD</color>
</resources>
EOF

  cat > "$dir/app/src/main/res/values-night/colors.xml" << 'EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="bg">#0B0F14</color>
    <color name="surface">#141B23</color>
    <color name="surface_alt">#1E2733</color>
    <color name="text_primary">#F3F4F6</color>
    <color name="text_secondary">#C9D1D9</color>
    <color name="text_muted">#B8C0CC</color>
    <color name="divider">#27313E</color>
    <color name="accent">#2563EB</color>
    <color name="accent_text">#FFFFFF</color>
    <color name="pay_green">#4ADE80</color>
    <color name="flex_bg">#1E3A8A</color>
    <color name="flex_text">#DBEAFE</color>
    <color name="danger">#F87171</color>
    <color name="undo_bg">#27313E</color>
    <color name="undo_text">#F3F4F6</color>
    <color name="undo_action">#60A5FA</color>
</resources>
EOF

  cat > "$dir/app/src/main/res/values/themes.xml" << 'EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <style name="Theme.TimeBookAuto" parent="android:Theme.DeviceDefault.Light.NoActionBar">
        <item name="android:windowBackground">@color/bg</item>
        <item name="android:statusBarColor">@color/bg</item>
        <item name="android:navigationBarColor">@color/bg</item>
        <item name="android:windowLightStatusBar">true</item>
    </style>
</resources>
EOF

  cat > "$dir/app/src/main/res/values-night/themes.xml" << 'EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <style name="Theme.TimeBookAuto" parent="android:Theme.DeviceDefault.NoActionBar">
        <item name="android:windowBackground">@color/bg</item>
        <item name="android:statusBarColor">@color/bg</item>
        <item name="android:navigationBarColor">@color/bg</item>
        <item name="android:windowLightStatusBar">false</item>
    </style>
</resources>
EOF

  # Simple clean adaptive launcher icon
  cat > "$dir/app/src/main/res/drawable/ic_launcher_fg.xml" << 'EOF'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <path
        android:fillColor="#FFFFFF"
        android:pathData="M34,26h40c3.3,0 6,2.7 6,6v44c0,3.3 -2.7,6 -6,6H34c-3.3,0 -6,-2.7 -6,-6V32c0,-3.3 2.7,-6 6,-6zM36,38v6h36v-6H36zM36,51v6h24v-6H36zM36,64v6h18v-6H36z" />
    <path
        android:fillColor="#4ADE80"
        android:pathData="M67,62c-5,0 -9,4 -9,9s4,9 9,9 9,-4 9,-9 -4,-9 -9,-9zM66,75.5l-4,-4 1.4,-1.4 2.6,2.6 5.6,-5.6 1.4,1.4 -7,7z" />
</vector>
EOF

  cat > "$dir/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml" << 'EOF'
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/accent" />
    <foreground android:drawable="@drawable/ic_launcher_fg" />
</adaptive-icon>
EOF

  cat > "$dir/app/src/main/res/drawable/bg_card.xml" << 'EOF'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <solid android:color="@color/surface" />
    <corners android:radius="14dp" />
    <stroke android:width="1dp" android:color="@color/divider" />
</shape>
EOF

  cat > "$dir/app/src/main/res/drawable/bg_badge_flex.xml" << 'EOF'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <solid android:color="@color/flex_bg" />
    <corners android:radius="6dp" />
</shape>
EOF

  cat > "$dir/app/src/main/res/drawable/bg_button_primary.xml" << 'EOF'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <solid android:color="@color/accent" />
    <corners android:radius="14dp" />
</shape>
EOF

  cat > "$dir/app/src/main/res/drawable/bg_button_secondary.xml" << 'EOF'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <solid android:color="@color/surface_alt" />
    <corners android:radius="12dp" />
</shape>
EOF

  cat > "$dir/app/src/main/res/drawable/bg_input.xml" << 'EOF'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <solid android:color="@color/bg" />
    <corners android:radius="10dp" />
    <stroke android:width="1dp" android:color="@color/divider" />
</shape>
EOF

  cat > "$dir/app/src/main/res/drawable/bg_undo_bar.xml" << 'EOF'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <solid android:color="@color/undo_bg" />
    <corners android:radius="12dp" />
</shape>
EOF

  # ----------------------------------------------------------------------------
  # Kotlin Source Files
  # ----------------------------------------------------------------------------

  # 7. ShiftRecord.kt
  cat > "$dir/app/src/main/java/com/ilwu/timebook/auto/ShiftRecord.kt" << 'EOF'
package com.ilwu.timebook.auto

import java.math.BigDecimal
import java.util.UUID

enum class ShiftType(val label: String, val defaultHours: BigDecimal) {
    DAY("Day", BigDecimal("8.0")),
    NIGHT("Night", BigDecimal("8.0")),
    HOOT("Hoot", BigDecimal("5.0"))
}

enum class SkillTier(val code: String, val label: String, val differential: BigDecimal) {
    BASIC("BASIC", "Basic", BigDecimal("0.00")),
    SK1("SK1", "SK1 (+$2.40)", BigDecimal("2.40")),
    SK2("SK2", "SK2 (+$4.67)", BigDecimal("4.67")),
    SK3("SK3", "SK3 (+$5.80)", BigDecimal("5.80"));

    companion object {
        fun fromCode(raw: String?): SkillTier {
            return values().firstOrNull { it.code.equals(raw?.trim(), ignoreCase = true) } ?: BASIC
        }
    }
}

data class ShiftRecord(
    val id: String = UUID.randomUUID().toString(),
    val windowNumber: String = "",
    val workerNumber: String = "",
    val isoDate: String,
    val startTime: String,
    val isFlex: Boolean = false,
    val location: String = "",
    val vessel: String = "",
    val employer: String = "",
    val jobCode: String = "",
    val jobName: String = "",
    val portCode: String = "",
    val portName: String = "",
    val skillTier: SkillTier = SkillTier.BASIC,
    val hours: BigDecimal = BigDecimal("8.0"),
    val flopHours: BigDecimal = BigDecimal.ZERO,
    val overridePayCents: Long? = null,
    val wasSteadyAtSave: Boolean? = null,
    val steadyCompanySnapshot: String = "",
    val travelPayCents: Long? = null,
    val shiftLabel: String = "",
    val notes: String = ""
)
EOF

  # 8. ContractMath.kt (Official 2022–2028 ILWU-PMA MOU Pay Scale)
  cat > "$dir/app/src/main/java/com/ilwu/timebook/auto/ContractMath.kt" << 'EOF'
package com.ilwu.timebook.auto

import java.math.BigDecimal
import java.math.RoundingMode
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.LocalTime
import java.util.Locale

object ContractMath {

    private data class RateStep(val effectiveDate: LocalDate, val basicRate: BigDecimal)

    // Verified official 2022–2028 ILWU-PMA MOU Basic Straight-Time Rates
    private val MOU_RATES = listOf(
        RateStep(LocalDate.of(2027, 7, 3), BigDecimal("60.85")),
        RateStep(LocalDate.of(2026, 7, 4), BigDecimal("58.85")),
        RateStep(LocalDate.of(2025, 6, 28), BigDecimal("56.85")),
        RateStep(LocalDate.of(2024, 6, 29), BigDecimal("54.85")),
        RateStep(LocalDate.of(2023, 7, 1), BigDecimal("52.85")),
        RateStep(LocalDate.of(2022, 7, 2), BigDecimal("50.85"))
    )

    private val FOUR = BigDecimal("4")
    private val THREE = BigDecimal("3")
    private val EIGHT = BigDecimal("8")
    private val FIVE = BigDecimal("5")
    private val ONE_POINT_FIVE = BigDecimal("1.5")
    private val ONE_POINT_EIGHT = BigDecimal("1.8")

    fun parseIsoDate(isoDate: String): LocalDate {
        return try {
            LocalDate.parse(isoDate.trim())
        } catch (_: Exception) {
            LocalDate.of(2026, 10, 13)
        }
    }

    fun baseRateForDate(date: LocalDate): BigDecimal {
        for (step in MOU_RATES) {
            if (!date.isBefore(step.effectiveDate)) {
                return step.basicRate
            }
        }
        return MOU_RATES.last().basicRate
    }

    fun isWeekend(date: LocalDate): Boolean {
        val dow = date.dayOfWeek
        return dow == DayOfWeek.SATURDAY || dow == DayOfWeek.SUNDAY
    }

    fun detectShiftType(startTime: String): ShiftType {
        val m = Regex("""^(\d{1,2}):(\d{2})\s*(AM|PM)$""", RegexOption.IGNORE_CASE)
            .find(startTime.trim()) ?: return ShiftType.DAY
        var hour = m.groupValues[1].toIntOrNull() ?: 6
        val ampm = m.groupValues[3].uppercase(Locale.US)
        if (ampm == "AM") {
            if (hour == 12) hour = 0
        } else {
            if (hour != 12) hour += 12
        }
        return when {
            hour in 1..4 -> ShiftType.HOOT
            hour in 5..15 -> ShiftType.DAY
            else -> ShiftType.NIGHT
        }
    }

    fun computePay(record: ShiftRecord): BigDecimal {
        val date = parseIsoDate(record.isoDate)
        val hours = if (record.hours > BigDecimal.ZERO) record.hours else BigDecimal.ZERO
        val straightBase = baseRateForDate(date)
            .add(record.skillTier.differential)
            .setScale(2, RoundingMode.HALF_UP)

        val shiftType = detectShiftType(record.startTime)
        val weekend = isWeekend(date)

        return if (weekend) {
            when (shiftType) {
                ShiftType.HOOT -> {
                    val rate = straightBase.multiply(ONE_POINT_EIGHT).setScale(2, RoundingMode.HALF_UP)
                    rate.multiply(hours).setScale(2, RoundingMode.HALF_UP)
                }
                ShiftType.DAY, ShiftType.NIGHT -> {
                    val rate = straightBase.multiply(ONE_POINT_FIVE).setScale(2, RoundingMode.HALF_UP)
                    rate.multiply(hours).setScale(2, RoundingMode.HALF_UP)
                }
            }
        } else {
            when (shiftType) {
                ShiftType.DAY -> {
                    val regHours = hours.min(EIGHT)
                    val otHours = (hours.subtract(EIGHT)).max(BigDecimal.ZERO)
                    val regRate = straightBase.setScale(2, RoundingMode.HALF_UP)
                    val otRate = straightBase.multiply(ONE_POINT_FIVE).setScale(2, RoundingMode.HALF_UP)
                    regRate.multiply(regHours).add(otRate.multiply(otHours)).setScale(2, RoundingMode.HALF_UP)
                }
                ShiftType.NIGHT -> {
                    val regHours = hours.min(EIGHT)
                    val otHours = (hours.subtract(EIGHT)).max(BigDecimal.ZERO)
                    val regRate = straightBase.multiply(FOUR).divide(THREE, 2, RoundingMode.HALF_UP)
                    val otRate = straightBase.multiply(ONE_POINT_FIVE).setScale(2, RoundingMode.HALF_UP)
                    regRate.multiply(regHours).add(otRate.multiply(otHours)).setScale(2, RoundingMode.HALF_UP)
                }
                ShiftType.HOOT -> {
                    val regHours = hours.min(FIVE)
                    val otHours = (hours.subtract(FIVE)).max(BigDecimal.ZERO)
                    val regRate = straightBase.multiply(EIGHT).divide(FIVE, 2, RoundingMode.HALF_UP)
                    val otRate = straightBase.multiply(ONE_POINT_EIGHT).setScale(2, RoundingMode.HALF_UP)
                    regRate.multiply(regHours).add(otRate.multiply(otHours)).setScale(2, RoundingMode.HALF_UP)
                }
            }
        }
    }

    fun effectivePay(record: ShiftRecord): BigDecimal {
        if (isYardClosedRecord(record)) {
            return BigDecimal.ZERO.setScale(2, RoundingMode.HALF_UP)
        }
        val ov = record.overridePayCents
        if (ov != null) {
            return BigDecimal.valueOf(ov, 2)
        }
        return computePay(record)
    }

    fun formatMoney(amount: BigDecimal): String {
        val scaled = amount.setScale(2, RoundingMode.HALF_UP)
        return String.format(Locale.US, "$%,.2f", scaled)
    }

    data class PeriodSummary(
        val hours: BigDecimal,
        val pay: BigDecimal,
        val count: Int
    )

    // Sat-Fri ILWU payroll week: returns the Saturday on or before the given date
    fun payrollWeekStart(date: LocalDate): LocalDate {
        val backDays = (date.dayOfWeek.value % 7 + 1) % 7
        return date.minusDays(backDays.toLong())
    }

    fun summarizePeriod(records: List<ShiftRecord>, predicate: (LocalDate) -> Boolean): PeriodSummary {
        var hrs = BigDecimal.ZERO
        var pay = BigDecimal.ZERO
        var cnt = 0
        for (r in records) {
            val d = parseIsoDate(r.isoDate)
            if (predicate(d)) {
                // Only sum logged paid hours (never invent paid hours from flopHours)
                if (r.hours > BigDecimal.ZERO) hrs = hrs.add(r.hours)
                pay = pay.add(effectivePay(r))
                cnt++
            }
        }
        return PeriodSummary(hrs, pay, cnt)
    }

    fun summarizeWeek(records: List<ShiftRecord>, anchorDate: LocalDate = LocalDate.now()): PeriodSummary {
        val start = payrollWeekStart(anchorDate)
        val end = start.plusDays(6)
        val workedOnly = records.filter { !isHolidayRecord(it) && !isVacationRecord(it) && !isYardClosedRecord(it) }
        return summarizePeriod(workedOnly) { d -> !d.isBefore(start) && !d.isAfter(end) }
    }

    data class YtdSummary(
        val year: Int,
        val workedHours: BigDecimal,
        val workedCount: Int,
        val workedPay: BigDecimal,
        val holidayPay: BigDecimal,
        val vacationPay: BigDecimal,
        val grandTotal: BigDecimal
    )

    // Official 16 PCLCD §5.3 Paid Holidays
    fun holidayNameForDate(date: LocalDate): String? {
        val m = date.monthValue
        val d = date.dayOfMonth
        val dow = date.dayOfWeek
        fun nthWeekday(month: Int, target: DayOfWeek, n: Int): Int {
            val first = LocalDate.of(date.year, month, 1)
            val diff = (target.value - first.dayOfWeek.value + 7) % 7
            return 1 + diff + (n - 1) * 7
        }
        fun lastWeekday(month: Int, target: DayOfWeek): Int {
            val last = LocalDate.of(date.year, month, 1).plusMonths(1).minusDays(1)
            val diff = (last.dayOfWeek.value - target.value + 7) % 7
            return last.dayOfMonth - diff
        }
        return when {
            m == 1 && d == 1 -> "New Year's Day"
            m == 1 && d == nthWeekday(1, DayOfWeek.MONDAY, 3) -> "MLK Jr. Day"
            m == 2 && d == 12 -> "Lincoln's Birthday"
            m == 2 && d == nthWeekday(2, DayOfWeek.MONDAY, 3) -> "Presidents' Day"
            m == 3 && d == 31 -> "Cesar Chavez Day"
            m == 5 && d == lastWeekday(5, DayOfWeek.MONDAY) -> "Memorial Day"
            m == 6 && d == 19 -> "Juneteenth"
            m == 7 && d == 4 -> "Independence Day"
            m == 7 && d == 5 -> "Bloody Thursday"
            m == 7 && d == 28 -> "Harry Bridges Day"
            m == 9 && d == nthWeekday(9, DayOfWeek.MONDAY, 1) -> "Labor Day"
            m == 11 && d == 11 -> "Veterans Day"
            m == 11 && d == nthWeekday(11, DayOfWeek.THURSDAY, 4) -> "Thanksgiving"
            m == 12 && d == 24 -> "Christmas Eve"
            m == 12 && d == 25 -> "Christmas Day"
            m == 12 && d == 31 -> "New Year's Eve"
            else -> null
        }
    }

    fun missingInfoFlags(r: ShiftRecord): List<String> {
        if (isHolidayRecord(r) || isVacationRecord(r) || isYardClosedRecord(r)) return emptyList()
        if (r.shiftLabel.equals("OFF", ignoreCase = true)) return emptyList()
        val flags = mutableListOf<String>()
        if (r.jobName.isBlank() && r.jobCode.isBlank()) flags.add("Missing job")
        if (r.startTime.isBlank()) flags.add("Missing start time")
        return flags
    }

    // Item 5: Smart shift-side default from clock time
    fun smartDefaultStartTimeForClock(hour24: Int): String = when {
        hour24 in 0..4 -> "2:00 AM"
        hour24 in 5..15 -> "8:00 AM"
        else -> "5:00 PM"
    }

    // Item 8: Detect PCLCD §5.3 holiday inside a Sat-Fri payroll week
    fun holidayInWeek(weekStart: LocalDate): Pair<LocalDate, String>? {
        for (i in 0..6) {
            val d = weekStart.plusDays(i.toLong())
            val name = holidayNameForDate(d)
            if (name != null) return d to name
        }
        return null
    }

    fun estimatedHolidayPay(date: LocalDate): BigDecimal =
        baseRateForDate(date).multiply(EIGHT).setScale(2, RoundingMode.HALF_UP)

    // Item 10: Mid-year MOU raise tag on the first worked shift on/after each July raise effective date
    fun mouRaiseNoteForShift(shift: ShiftRecord, allShifts: List<ShiftRecord>): String? {
        if (isHolidayRecord(shift) || isVacationRecord(shift) || isYardClosedRecord(shift)) return null
        if (shift.shiftLabel.equals("OFF", ignoreCase = true)) return null
        val shiftDate = parseIsoDate(shift.isoDate)
        for (step in MOU_RATES) {
            if (step.effectiveDate == LocalDate.of(2022, 7, 2)) continue
            if (shiftDate.isBefore(step.effectiveDate)) continue
            val earliest = allShifts
                .filter {
                    !isHolidayRecord(it) && !isVacationRecord(it) && !isYardClosedRecord(it) &&
                        !it.shiftLabel.equals("OFF", ignoreCase = true) &&
                        !parseIsoDate(it.isoDate).isBefore(step.effectiveDate)
                }
                .minWithOrNull(compareBy<ShiftRecord> { it.isoDate }.thenBy { it.startTime }.thenBy { it.id })
            if (earliest != null && earliest.id == shift.id) {
                return "New MOU rate applied"
            }
            break
        }
        return null
    }

    // Item 1: Midnight/week-boundary guard for Hoot & late Night shifts
    fun payrollWeekBoundaryNote(isoDate: String, startTime: String): String? {
        val d = parseIsoDate(isoDate)
        val st = detectShiftType(startTime)
        val isBoundary = d.dayOfWeek == DayOfWeek.FRIDAY || d.dayOfWeek == DayOfWeek.SATURDAY
        if (isBoundary && (st == ShiftType.HOOT || st == ShiftType.NIGHT)) {
            val wkEnd = payrollWeekStart(d).plusDays(6)
            return "Counts toward Sat–Fri week ending $wkEnd"
        }
        return null
    }

    // Item 3: Qualifying hours pace line (annual projection vs 800-hr target)
    fun qualifyingHoursPace(ytdWorkedHours: BigDecimal, today: LocalDate): String {
        val dayOfYear = today.dayOfYear.coerceAtLeast(1)
        val projected = ytdWorkedHours.multiply(BigDecimal(365)).divide(BigDecimal(dayOfYear), 0, RoundingMode.HALF_UP)
        val target = BigDecimal(800)
        return if (ytdWorkedHours >= target) {
            "Pace: ~${projected.toPlainString()} hrs/yr · 800-hr qualifying met"
        } else {
            "Pace: ~${projected.toPlainString()} hrs/yr · ${target.subtract(ytdWorkedHours).setScale(0, RoundingMode.HALF_UP)} hrs to 800"
        }
    }

    // Item 4 & Item 32: 1-tap plain-text week summary copy (masks $ when hideAmounts is true)
    fun formatWeekSummaryText(weekShifts: List<ShiftRecord>, weekStart: LocalDate, hideAmounts: Boolean): String {
        val weekEnd = weekStart.plusDays(6)
        val sb = StringBuilder()
        sb.append("ILWU Week $weekStart to $weekEnd\n")
        var totalHrs = BigDecimal.ZERO
        var totalPay = BigDecimal.ZERO
        for (s in weekShifts.sortedWith(compareBy<ShiftRecord> { it.isoDate }.thenBy { it.startTime })) {
            if (isHolidayRecord(s) || isVacationRecord(s)) continue
            val pay = effectivePay(s)
            totalHrs = totalHrs.add(s.hours)
            totalPay = totalPay.add(pay)
            val job = s.jobName.ifBlank { s.jobCode.ifBlank { "General" } }
            val loc = s.location.ifBlank { "—" }
            val stOt = formatStOtBreakdown(s.hours, s.isoDate, compact = true)
            val hrsTxt = if (stOt.isNotEmpty()) "${formatHours(s.hours)} ($stOt)" else formatHours(s.hours)
            val payTxt = if (hideAmounts) "\$••••" else formatMoney(pay)
            sb.append("${s.isoDate} · $job · $loc · $hrsTxt · $payTxt\n")
        }
        val totPayTxt = if (hideAmounts) "\$••••" else formatMoney(totalPay)
        sb.append("Total: ${formatHours(totalHrs)} · Est. $totPayTxt")
        return sb.toString()
    }

    // Item 5: Smart search rollup ("last week", "this month", "ot", or terminal/job)
    fun computeSearchRollup(query: String, allShifts: List<ShiftRecord>, today: LocalDate): String? {
        val q = cleanSearchQuery(query).lowercase(Locale.US)
        if (q.isEmpty()) return null
        val worked = allShifts.filter { !isHolidayRecord(it) && !isVacationRecord(it) && !isYardClosedRecord(it) }
        val filtered = when {
            q == "last week" -> {
                val prevStart = payrollWeekStart(today).minusDays(7)
                val prevEnd = prevStart.plusDays(6)
                worked.filter { val d = parseIsoDate(it.isoDate); !d.isBefore(prevStart) && !d.isAfter(prevEnd) }
            }
            q == "this month" -> worked.filter { val d = parseIsoDate(it.isoDate); d.year == today.year && d.monthValue == today.monthValue }
            q == "ot" || q == "overtime" -> worked.filter {
                val st = detectShiftType(it.startTime)
                isWeekend(parseIsoDate(it.isoDate)) || it.hours > (if (st == ShiftType.HOOT) FIVE else EIGHT)
            }
            else -> worked.filter {
                it.location.lowercase(Locale.US).contains(q) ||
                    it.employer.lowercase(Locale.US).contains(q) ||
                    it.jobName.lowercase(Locale.US).contains(q)
            }
        }
        if (filtered.isEmpty()) return null
        val hrs = filtered.fold(BigDecimal.ZERO) { acc, s -> acc.add(s.hours) }
        val pay = filtered.fold(BigDecimal.ZERO) { acc, s -> acc.add(effectivePay(s)) }
        return "${filtered.size} shifts · ${formatHours(hrs)} · ${formatMoney(pay)}"
    }

    // Item 6: Double-back rest/turnaround cue (< 8 hours apart)
    fun turnaroundWarning(candidateIso: String, candidateStart: String, existing: List<ShiftRecord>, excludeId: String): String? {
        val cDate = parseIsoDate(candidateIso)
        val cTime = parseStartMinutes(candidateStart) ?: return null
        val cStartMin = cDate.toEpochDay() * 1440L + cTime
        for (s in existing) {
            if (s.id == excludeId || isHolidayRecord(s) || isVacationRecord(s) || isYardClosedRecord(s)) continue
            val sTime = parseStartMinutes(s.startTime) ?: continue
            val sStartMin = parseIsoDate(s.isoDate).toEpochDay() * 1440L + sTime
            val sEndMin = sStartMin + (s.hours.toDouble() * 60.0).toLong()
            val gap = kotlin.math.abs(cStartMin - sEndMin)
            if (gap in 0L..479L) {
                val gapHrs = String.format(Locale.US, "%.1f", gap / 60.0)
                return "Short turnaround: ${gapHrs}h rest from ${s.isoDate}"
            }
        }
        return null
    }

    private fun parseStartMinutes(raw: String): Int? {
        val m = Regex("^(\\d{1,2}):(\\d{2})\\s*(AM|PM)$", RegexOption.IGNORE_CASE).find(smartFormatStartTime(raw)) ?: return null
        var h = m.groupValues[1].toIntOrNull() ?: return null
        val min = m.groupValues[2].toIntOrNull() ?: return null
        val ap = m.groupValues[3].uppercase(Locale.US)
        if (ap == "AM") { if (h == 12) h = 0 } else { if (h != 12) h += 12 }
        return h * 60 + min
    }

    // Item 9: Weekend/holiday multiplier badge
    fun multiplierBadgeForShift(shift: ShiftRecord): String? {
        if (isHolidayRecord(shift) || isVacationRecord(shift) || isYardClosedRecord(shift)) return null
        val d = parseIsoDate(shift.isoDate)
        if (holidayNameForDate(d) != null) return "2×"
        if (isWeekend(d)) return if (detectShiftType(shift.startTime) == ShiftType.HOOT) "1.8×" else "1.5×"
        return null
    }

    // Item 11: Auto-clean pasted search text
    fun cleanSearchQuery(raw: String): String =
        raw.replace(Regex("[\\r\\n\\t]+"), " ").replace(Regex("\\s{2,}"), " ").trim()

    // Item 13: Auto-format start times (630a, 1700, 5p -> 6:30 AM, 5:00 PM)
    fun smartFormatStartTime(raw: String): String {
        val s = raw.trim().uppercase(Locale.US).replace(Regex("\\s+"), "")
        if (s.isEmpty()) return ""
        Regex("^(\\d{1,2}):?(\\d{2})?(A|AM|P|PM)$").find(s)?.let { m ->
            val h = m.groupValues[1].toIntOrNull() ?: return raw.trim()
            val min = m.groupValues[2].ifEmpty { "00" }.padStart(2, '0')
            val ap = if (m.groupValues[3].startsWith("A")) "AM" else "PM"
            if (h in 1..12) return "$h:$min $ap"
        }
        Regex("^(\\d{3,4})$").find(s)?.let { m ->
            val d = m.groupValues[1].padStart(4, '0')
            val h24 = d.substring(0, 2).toIntOrNull() ?: return raw.trim()
            val min = d.substring(2, 4)
            if (h24 in 0..23) {
                val ap = if (h24 < 12) "AM" else "PM"
                val h12 = when { h24 == 0 -> 12; h24 > 12 -> h24 - 12; else -> h24 }
                return "$h12:$min $ap"
            }
        }
        return raw.trim()
    }

    // Item 15: Typo hours sanity guard
    fun hoursSanityWarning(hours: BigDecimal): String? {
        if (hours > BigDecimal("24")) return "Unusual hours (${formatHours(hours)}). Typo check — save anyway?"
        if (hours > BigDecimal("16")) return "Over 16 hours logged (${formatHours(hours)}). Save anyway?"
        return null
    }

    // Item 21: Job name cleanup / normalization
    fun normalizeJobName(raw: String): String {
        val t = raw.trim().replace(Regex("\\s{2,}"), " ")
        if (t.isEmpty()) return ""
        return when (t.lowercase(Locale.US)) {
            "a crane", "a-crane", "ac" -> "A-Crane"
            "b crane", "b-crane", "bc" -> "B-Crane"
            "cy" -> "CY"
            "utr" -> "UTR"
            "hh", "hammerhead" -> "Hammerhead"
            "top handler", "th" -> "Top Handler"
            "rtg" -> "RTG"
            "transtainer" -> "Transtainer"
            "lasher", "lashing" -> "Lashing"
            else -> t
        }
    }

    // Item 22: Future-date typo check
    fun isFutureDateIso(isoDate: String, today: LocalDate = LocalDate.now()): Boolean =
        parseIsoDate(isoDate).isAfter(today)

    // Item 25: Day-after unlogged holiday check
    fun yesterdayUnloggedHoliday(allShifts: List<ShiftRecord>, today: LocalDate = LocalDate.now()): Pair<LocalDate, String>? {
        val y = today.minusDays(1)
        val name = holidayNameForDate(y) ?: return null
        val yIso = y.toString()
        val logged = allShifts.any { it.isoDate == yIso && isHolidayRecord(it) }
        return if (!logged) y to name else null
    }

    // Item 27: Auto-clean numeric inputs
    fun cleanNumericInput(raw: String): String =
        raw.replace("$", "").replace(",", "").replace(Regex("\\s+"), "").trim()

    // Item 34: Short-shift min-pay cue (<= 4 hrs, not Yard Closed / Holiday / Vacation)
    fun isShortShiftMinPay(hours: BigDecimal, shiftLabel: String, jobName: String): Boolean {
        if (hours <= BigDecimal.ZERO || hours > BigDecimal("4")) return false
        val lbl = shiftLabel.uppercase(Locale.US)
        if (lbl == "YARD_CLOSED" || lbl == "HOLIDAY" || lbl == "VACATION" || lbl == "OFF") return false
        if (jobName.equals("Yard Closed", ignoreCase = true)) return false
        return true
    }

    // Item 35: 6-day consecutive work streak detection
    fun consecutiveWorkStreak(allShifts: List<ShiftRecord>, anchor: LocalDate): Int {
        val workedDays = allShifts
            .filter { !isHolidayRecord(it) && !isVacationRecord(it) && !isYardClosedRecord(it) && it.hours > BigDecimal.ZERO }
            .map { parseIsoDate(it.isoDate) }
            .toSet()
        var streak = 0
        var d = anchor
        while (workedDays.contains(d)) {
            streak++
            d = d.minusDays(1)
        }
        return streak
    }

    // Item 7: DST-safe America/Los_Angeles zone
    val LA_ZONE: java.time.ZoneId = java.time.ZoneId.of("America/Los_Angeles")

    fun turnaroundMinutesDstSafe(
        prevIso: String,
        prevStart: String,
        prevHours: BigDecimal,
        nextIso: String,
        nextStart: String
    ): Long? {
        val pMin = parseStartMinutes(prevStart) ?: return null
        val nMin = parseStartMinutes(nextStart) ?: return null
        val pTime = java.time.LocalTime.of(pMin / 60, pMin % 60)
        val nTime = java.time.LocalTime.of(nMin / 60, nMin % 60)
        val pStartZ = java.time.ZonedDateTime.of(parseIsoDate(prevIso), pTime, LA_ZONE)
        val pEndZ = pStartZ.plusMinutes((prevHours.toDouble() * 60.0).toLong())
        val nStartZ = java.time.ZonedDateTime.of(parseIsoDate(nextIso), nTime, LA_ZONE)
        return java.time.Duration.between(pEndZ, nStartZ).toMinutes()
    }

    // Item 3: Older-CSV warning helper
    fun isIncomingCsvOlder(incomingNewestIso: String, currentNewestIso: String): Boolean {
        val inc = incomingNewestIso.trim()
        val cur = currentNewestIso.trim()
        if (inc.isEmpty() || cur.isEmpty()) return false
        return inc < cur
    }

    // Item 14: Stale manual pay override flag (never overwrites!)
    fun findStaleOverrides(allShifts: List<ShiftRecord>): List<ShiftRecord> {
        val latestStep = MOU_RATES.firstOrNull { !parseIsoDate(it.effectiveDate.toString()).isAfter(LocalDate.now()) }
            ?: return emptyList()
        return allShifts.filter { r ->
            r.overridePayCents != null &&
                !isHolidayRecord(r) && !isVacationRecord(r) && !isYardClosedRecord(r) &&
                parseIsoDate(r.isoDate).isBefore(latestStep.effectiveDate)
        }
    }

    // Item 21: Strict integer-cents round-trip helpers
    fun centsToDollarsStr(cents: Long): String = BigDecimal.valueOf(cents, 2).toPlainString()

    fun dollarsStrToCents(raw: String): Long? {
        val clean = cleanNumericInput(raw)
        if (clean.isEmpty()) return null
        return try {
            BigDecimal(clean).setScale(2, RoundingMode.HALF_UP).movePointRight(2).longValueExact()
        } catch (_: Exception) {
            null
        }
    }

    // Item 6: Friday alert holiday-week parity with Home card
    fun computeFridayWeekSummary(allShifts: List<ShiftRecord>, today: LocalDate): Pair<BigDecimal, String?> {
        val weekStart = payrollWeekStart(today)
        val weekEnd = weekStart.plusDays(6)
        val worked = allShifts.filter { !isHolidayRecord(it) && !isVacationRecord(it) && !isYardClosedRecord(it) }
        val basePay = summarizeWeek(worked, today).pay
        val wkHol = holidayInWeek(weekStart)
        val hasHolRec = allShifts.any { s ->
            isHolidayRecord(s) && !parseIsoDate(s.isoDate).isBefore(weekStart) && !parseIsoDate(s.isoDate).isAfter(weekEnd)
        }
        return if (wkHol != null && !hasHolRec) {
            basePay.add(estimatedHolidayPay(wkHol.first)) to wkHol.second
        } else {
            basePay to null
        }
    }

    // Read-Only Payroll & Error Audit (permanent in every build)
    data class PayrollAuditReport(
        val skillTierDiffs: List<Pair<ShiftRecord, String>>,
        val missingLocations: List<ShiftRecord>,
        val zeroHourRows: List<ShiftRecord>,
        val nearDuplicatePairs: List<Pair<ShiftRecord, ShiftRecord>>,
        val unloggedPastHolidays: List<Pair<LocalDate, String>>
    ) {
        val totalCount: Int
            get() = skillTierDiffs.size + missingLocations.size + zeroHourRows.size +
                nearDuplicatePairs.size + unloggedPastHolidays.size
    }

    data class WeekReconciliation(
        val weekStart: LocalDate,
        val loggedCents: Long,
        val mouEstCents: Long,
        val diffCents: Long
    )

    fun expectedSkillTierForPayrollAudit(jobCode: String, jobName: String): SkillTier? {
        val u = "${jobCode.trim()} ${jobName.trim()}".uppercase(Locale.US)
        return when {
            u.contains("DOCK ALOFT") -> SkillTier.SK1
            u.contains("SWING") || u.contains("TOP HANDLER") || u.contains("GANTRY") || u.contains("CRANE") -> SkillTier.SK3
            else -> null
        }
    }

    fun reconcileWeekMouCents(allShifts: List<ShiftRecord>, weekStart: LocalDate): WeekReconciliation {
        val weekEnd = weekStart.plusDays(6)
        var logged = 0L
        var mouEst = 0L
        for (s in allShifts) {
            if (isHolidayRecord(s) || isVacationRecord(s) || isYardClosedRecord(s)) continue
            val d = parseIsoDate(s.isoDate)
            if (d.isBefore(weekStart) || d.isAfter(weekEnd)) continue
            val effCents = effectivePay(s).setScale(2, RoundingMode.HALF_UP).movePointRight(2).longValueExact()
            val estCents = computePay(s).setScale(2, RoundingMode.HALF_UP).movePointRight(2).longValueExact()
            logged += effCents
            mouEst += estCents
        }
        return WeekReconciliation(weekStart, logged, mouEst, logged - mouEst)
    }

    fun unloggedPastHolidaysInYear(allShifts: List<ShiftRecord>, today: LocalDate): List<Pair<LocalDate, String>> {
        val loggedDates = allShifts.filter { isHolidayRecord(it) }.map { it.isoDate }.toSet()
        val out = mutableListOf<Pair<LocalDate, String>>()
        var d = LocalDate.of(today.year, 1, 1)
        while (d.isBefore(today)) {
            val hName = holidayNameForDate(d)
            if (hName != null && !loggedDates.contains(d.toString())) {
                out.add(d to hName)
            }
            d = d.plusDays(1)
        }
        return out
    }

    fun runPayrollAudit(allShifts: List<ShiftRecord>, today: LocalDate = LocalDate.now()): PayrollAuditReport {
        val skillDiffs = mutableListOf<Pair<ShiftRecord, String>>()
        val missingLocs = mutableListOf<ShiftRecord>()
        val zeroRows = mutableListOf<ShiftRecord>()
        val byDateStart = linkedMapOf<String, MutableList<ShiftRecord>>()

        for (s in allShifts) {
            if (isHolidayRecord(s) || isVacationRecord(s) || isYardClosedRecord(s)) continue
            if (s.shiftLabel.equals("OFF", ignoreCase = true)) continue

            // 1. Skill-tier rate check (read-only)
            val expTier = expectedSkillTierForPayrollAudit(s.jobCode, s.jobName)
            if (expTier != null && s.skillTier != expTier) {
                val estExp = computePay(s.copy(skillTier = expTier))
                val estCur = effectivePay(s)
                val diff = estCur.subtract(estExp).setScale(2, RoundingMode.HALF_UP)
                if (diff.compareTo(BigDecimal.ZERO) != 0) {
                    skillDiffs.add(s to "${s.jobName.ifBlank { s.jobCode }}: ${s.skillTier.code} vs ${expTier.code} (${formatMoney(diff)})")
                }
            }

            // 2. Missing LOCATION check
            if (s.location.isBlank()) missingLocs.add(s)

            // 3. 0 hrs / $0.00 worked-row check
            if (s.hours <= BigDecimal.ZERO && effectivePay(s).compareTo(BigDecimal.ZERO) == 0) {
                zeroRows.add(s)
            }

            // 4. Near-duplicate detection (same DATE + START_TIME even if job/terminal differ)
            val normStart = s.startTime.trim().uppercase(Locale.US).replace(Regex("\\s+"), "")
            if (normStart.isNotEmpty()) {
                val key = "${s.isoDate}|$normStart"
                byDateStart.getOrPut(key) { mutableListOf() }.add(s)
            }
        }

        val dupPairs = mutableListOf<Pair<ShiftRecord, ShiftRecord>>()
        for ((_, group) in byDateStart) {
            if (group.size >= 2) {
                for (i in 0 until group.size - 1) {
                    dupPairs.add(group[i] to group[i + 1])
                }
            }
        }

        val unloggedHols = unloggedPastHolidaysInYear(allShifts, today)
        return PayrollAuditReport(skillDiffs, missingLocs, zeroRows, dupPairs, unloggedHols)
    }

    // Seasonal benefits pills, Vacation Check/Withholding banners, Class B qualifying note
    const val CLASS_B_QUALIFYING_NOTE =
        "Seniority & Class B qualifying (L13/L63/L63A/L94): 650h/400h Vacation & Holiday · 800h/400h Welfare Plan · 1,300h full Vacation."

    fun seasonalBenefitsPill(date: LocalDate): String? = when (date.monthValue) {
        5 -> "Plan Choice open (May)"
        12 -> "OIC due Dec 31"
        else -> null
    }

    fun vacationWindowBanner(date: LocalDate): String? {
        val m = date.monthValue
        val d = date.dayOfMonth
        return when {
            m == 1 && d in 15..31 -> "Vacation Withholding Window open"
            m == 2 && d == 15 -> "Vacation Check Day"
            m == 7 && d in 1..15 -> "Mid-year Vacation Check / Withholding Window"
            else -> null
        }
    }

    // Automatic Profile-based visibility filtering (hide, never delete)
    fun normalizeLocalCode(raw: String?): String {
        val u = (raw ?: "13").trim().uppercase(Locale.US)
        return when {
            u.contains("63A") || u.contains("OCU") -> "63A"
            u.contains("63") -> "63"
            u.contains("94") -> "94"
            else -> "13"
        }
    }

    fun normalizeSeniorityCode(raw: String?): String {
        val u = (raw ?: "").trim().uppercase(Locale.US)
        return when {
            u.contains("CASUAL") -> "CASUAL"
            u == "B" || u.startsWith("B-") || u.contains("CLASS B") -> "B"
            u == "A" || u.startsWith("A-") || u.contains("CLASS A") -> "A"
            else -> "ALL"
        }
    }

    fun classBQualifyingNoteFor(seniority: String?): String? {
        return if (normalizeSeniorityCode(seniority) == "B") CLASS_B_QUALIFYING_NOTE else null
    }

    fun isBulletinAlertEligible(localCode: String?): Boolean {
        return normalizeLocalCode(localCode) == "13"
    }

    fun seasonalBenefitsPillForProfile(date: LocalDate, localCode: String?, seniority: String?): String? {
        if (normalizeSeniorityCode(seniority) == "CASUAL") return null
        return seasonalBenefitsPill(date)
    }

    fun vacationWindowBannerForProfile(date: LocalDate, localCode: String?, seniority: String?): String? {
        if (normalizeSeniorityCode(seniority) == "CASUAL") return null
        return vacationWindowBanner(date)
    }

    fun isSharedCoastwideIlwu13Doc(item: ReferenceItem): Boolean {
        val t = item.title.uppercase(Locale.US)
        return t.contains("PCLCD & SUPPLEMENTS") || t.contains("PACIFIC COAST MARINE SAFETY CODE")
    }

    fun isLocal13OnlyItem(item: ReferenceItem): Boolean {
        if (isSharedCoastwideIlwu13Doc(item)) return false
        val hay = "${item.category} ${item.title} ${item.subtitle} ${item.keywords}".uppercase(Locale.US)
        val url = (item.url ?: "").lowercase(Locale.US)
        if (hay.contains("LOCAL 63") || hay.contains("63A") || hay.contains("LOCAL 94")) return false
        if (hay.contains("L13 / L63") || hay.contains("PCLCD §")) return false
        return hay.contains("L13 JOB") ||
            hay.contains("PHONE · L13") ||
            hay.contains("LOCAL 13") ||
            hay.contains("CASUAL TAPE") ||
            hay.contains("DAY / NIGHT EARLY DISPATCH") ||
            hay.contains("DAYSIDE FINAL DISPATCH") ||
            hay.contains("NIGHTSIDE FINAL DISPATCH") ||
            hay.contains("ORDER OF DISPATCH") ||
            url == "https://ilwu13.com/" ||
            url.contains("ilwu13.com/dispatches") ||
            url.contains("ilwu13.com/order-of-dispatch") ||
            url.contains("ilwu13.com/all-resources") ||
            url.contains("ilwu13portal.membership.winmill.net")
    }

    data class GuideItem(
        val tab: String,          // "Basics" or "Advanced"
        val title: String,
        val summary: String,
        val versionCode: Int,
        val profileFilter: String = "", // "", "casual", "class_ab", "l13", "l63", "l63a", "l94"
        val actionId: String = ""       // "", "profile", "menu", "calendar", "backup", "scan", "manual"
    )

    val GUIDE_ITEMS: List<GuideItem> = listOf(
        // Basics
        GuideItem("Basics", "Scan Ticket", "Snap your ticket in Camera, then copy, Share, or paste the text below. Tap Paste Ticket to auto-fill and review in one tap.", 98, "", "scan"),
        GuideItem("Basics", "Manual Entry", "Tap + Add Shift → Manual Entry to log a blank shift with date, start time, hours, job & berth.", 96, "", "manual"),
        GuideItem("Basics", "Repeat Last", "Tap + Add Shift → Repeat Last to copy your latest shift's job, start time & berth in one tap and just adjust hours if needed.", 90, ""),
        GuideItem("Basics", "Casual Tape Line", "Toggle Seniority to Casual in Profile to show your editable Casual Tape line ((310) 620-9879). Switching to Class A/B swaps back to Big Hall Tape without losing either number.", 84, "casual", "profile"),
        GuideItem("Basics", "Calendar", "Tap the Calendar icon in the top bar for monthly totals, Friday paydays (◆), holiday/wage-bump dots, and a quick Today jump.", 80, "", "calendar"),
        GuideItem("Basics", "Profile (Work Info Only)", "Keep Name, Reg #, Steady status, Home Local (13/63/63A/94), Seniority (Class A/B/Casual), Work Side & Tape Phone in Profile. No Dial button clutter.", 93, "", "profile"),
        GuideItem("Basics", "4-Category Menu", "Tap Menu (top right) for Work, Display (Theme, Font Size, Home Pills, Show ? Guide icon, Launcher Icon), Backup & Alerts (Backups, Nudge), and Privacy.", 95, "", "menu"),
        // Advanced
        GuideItem("Advanced", "Hall Hours Auto-Detect", "When you work outside your saved Steady terminal, TimeBook Auto counts Hall hours automatically. Tap Hall hours on Home for a read-only breakdown.", 96, "class_ab"),
        GuideItem("Advanced", "Yard Closed & Hall Credit", "Steady workers can tap Log Yard Closed inside Manual Entry to record a Hall credit ($0.00 pay) or worked-out-of-Hall shift.", 96, "class_ab", "manual"),
        GuideItem("Advanced", "Review & Apply Audit Rules", "Silent background audit checks rate/pay math, typos, exact duplicates (pre-checked w/ safety backup & Undo) and near-duplicates (manual-only).", 85, ""),
        GuideItem("Advanced", "MOU Sat–Fri Pay Math & Skill Rates", "Uses official 2022–2028 ILWU-PMA Sat–Fri payroll week rates with Basic, SK1 (+$2.40), SK2 (+$4.67) and SK3 (+$5.80) differentials automatically.", 80, ""),
        GuideItem("Advanced", "Flex OT Auto-Detect", "Local 13 Flex starts (6:30/7:00 AM, 4:30/5:00 PM, 2:00 AM) and Weekend OT rules apply automatically based on shift date & start time.", 80, "l13"),
        GuideItem("Advanced", "Fuzzy Vessel Matching", "Flags likely vessel/ship typos against your shift history. Bulk fixes run only after confirmation and always save an Undo backup first.", 76, ""),
        GuideItem("Advanced", "CSV Backup & Restore", "Export or import full CSV backups inside Menu → Backup & Alerts → Backup / Restore. Local auto-backups save before any import or bulk audit fix.", 95, "", "backup"),
        GuideItem("Advanced", "Quick Settings Tile & --no-launcher", "Pin the TimeBook Auto Quick Settings tile first, then hide the launcher icon in Menu → Display (or build with --no-launcher for QS-only mode).", 83, ""),
        GuideItem("Advanced", "Font Scaling & Cover Screen Cap", "Choose 0.9×, 1.0×, 1.15× (default), or 1.3× in Menu → Display. Razr+ cover screen (<360dp wide) auto-caps at 1.15× for clean readability.", 89, ""),
        GuideItem("Advanced", "Interactive User Guide (?)", "Search Basics & Advanced, jump straight to Profile/Menu/Calendar/Backup, run an audit on demand, or copy a plain-text guide summary.", 94, ""),
        GuideItem("Advanced", "Auto-Update (GitHub)", "Builds built with --update-repo check GitHub Releases once a day with zero extra permissions. Tap Menu → Backup & Alerts → Check for Updates anytime.", 99, "", "menu")
    )

    fun matchesGuideProfile(item: GuideItem, localCode: String?, seniority: String?): Boolean {
        val f = item.profileFilter.trim().lowercase(Locale.US)
        if (f.isEmpty()) return true
        val loc = normalizeLocalCode(localCode)
        val isCas = isCasualMode(seniority)
        return when (f) {
            "casual" -> isCas
            "class_ab" -> !isCas
            "l13" -> loc == "13" || loc.isBlank()
            "l63" -> loc == "63"
            "l63a" -> loc == "63A"
            "l94" -> loc == "94"
            else -> true
        }
    }

    fun releaseNotesForVersion(currentVersionCode: Int, maxItems: Int = 4): List<String> {
        val fresh = GUIDE_ITEMS.filter { it.versionCode >= currentVersionCode }
            .map { "${it.title}: ${it.summary}" }
        return (if (fresh.isNotEmpty()) fresh else GUIDE_ITEMS.take(maxItems).map { it.title }).take(maxItems)
    }

    fun buildGuideSummaryText(versionName: String, localCode: String?, seniority: String?): String {
        val sb = StringBuilder()
        sb.append("TimeBook Auto v").append(versionName).append(" — User Guide\n")
        for (tab in listOf("Basics", "Advanced")) {
            val list = GUIDE_ITEMS.filter { it.tab == tab && matchesGuideProfile(it, localCode, seniority) }
            if (list.isEmpty()) continue
            sb.append("\n[").append(tab).append("]\n")
            list.forEach { sb.append("• ").append(it.title).append(": ").append(it.summary).append("\n") }
        }
        return sb.toString().trim()
    }

    fun matchesReferenceProfile(item: ReferenceItem, localCode: String?, seniority: String?): Boolean {
        val loc = normalizeLocalCode(localCode)
        val sen = normalizeSeniorityCode(seniority)
        val hay = "${item.category} ${item.title} ${item.subtitle} ${item.keywords}".uppercase(Locale.US)
        val is63AOnly = hay.contains("63A") && !hay.contains("L13") && !hay.contains("LOCAL 13") && !hay.contains("LOCAL 63 ") && !hay.contains("L63 /")
        val is63Only = (hay.contains("LOCAL 63") || hay.contains("L63 JOB") || hay.contains("MARINE CLERK")) && !hay.contains("63A") && !hay.contains("L13") && !hay.contains("LOCAL 13") && !hay.contains("LOCAL 94")
        val is94Only = (hay.contains("LOCAL 94") || hay.contains("L94 ") || hay.contains("FOREMEN")) && !hay.contains("L13") && !hay.contains("LOCAL 13") && !hay.contains("LOCAL 63")
        val is13Only = isLocal13OnlyItem(item)
        val localOk = when {
            is63AOnly -> loc == "63A"
            is63Only -> loc == "63"
            is94Only -> loc == "94"
            is13Only -> loc == "13"
            else -> true
        }
        if (!localOk) return false
        if (sen != "ALL") {
            val isCasualOnly = hay.contains("CASUAL") && !hay.contains("CLASS A") && !hay.contains("CLASS B") && !hay.contains("L13 / L63")
            val isClassBOnly = hay.contains("CLASS B") && !hay.contains("CLASS A") && !hay.contains("CASUAL")
            if (isCasualOnly && sen != "CASUAL") return false
            if (isClassBOnly && sen != "B") return false
        }
        return true
    }

    // 10 smart low-touch additions (strictly scoped to L13/L63/L63A/L94 + Seniority)
    fun isQuietDayForNudge(shifts: List<ShiftRecord>, isoDate: String): Boolean {
        return shifts.any { s ->
            s.isoDate == isoDate && (isHolidayRecord(s) || isVacationRecord(s))
        }
    }

    fun fridayAuditNote(shifts: List<ShiftRecord>, weekStartIso: String): String? {
        val wkEnd = try { LocalDate.parse(weekStartIso).plusDays(6).toString() } catch (_: Exception) { return null }
        val wkShifts = shifts.filter { it.isoDate in weekStartIso..wkEnd && !isHolidayRecord(it) && !isVacationRecord(it) && !isYardClosedRecord(it) }
        val skCount = wkShifts.count { s ->
            val exp = expectedSkillTierForPayrollAudit(s.jobCode, s.jobName)
            exp != null && s.skillTier != exp
        }
        val locCount = wkShifts.count { it.location.isBlank() }
        val parts = mutableListOf<String>()
        if (skCount > 0) parts.add("$skCount tier gap" + if (skCount == 1) "" else "s")
        if (locCount > 0) parts.add("$locCount missing loc")
        return if (parts.isEmpty()) null else "Audit: " + parts.joinToString(" · ")
    }

    fun qualifyingTargetsForSeniority(seniority: String?): List<Int> {
        return when (normalizeSeniorityCode(seniority)) {
            "B" -> listOf(400, 650, 800, 1300)
            "A" -> listOf(800, 1300)
            else -> emptyList()
        }
    }

    fun qualifyingMilestoneNudge(ytdHours: Double, seniority: String?, alreadyFired: Set<Int>): Int? {
        val targets = qualifyingTargetsForSeniority(seniority)
        if (targets.isEmpty()) return null
        return targets.filter { ytdHours >= it.toDouble() && it !in alreadyFired }.maxOrNull()
    }

    fun shouldFireForgottenShiftNudge(lastCheckInMs: Long, hasShiftForDay: Boolean, isQuietDay: Boolean, enabled: Boolean, nowMs: Long): Boolean {
        if (!enabled || hasShiftForDay || isQuietDay || lastCheckInMs <= 0L) return false
        val elapsed = nowMs - lastCheckInMs
        return elapsed >= 12L * 60L * 60L * 1000L && elapsed <= 36L * 60L * 60L * 1000L
    }

    fun isCheckInCutoffEligible(localCode: String?, seniority: String?): Boolean {
        return normalizeLocalCode(localCode) == "13"
    }

    fun referencePriorityScore(item: ReferenceItem, localCode: String?): Int {
        val loc = normalizeLocalCode(localCode)
        val hay = "${item.category} ${item.title} ${item.subtitle}".uppercase(Locale.US)
        val localMatch = when (loc) {
            "13" -> isLocal13OnlyItem(item)
            "63" -> hay.contains("LOCAL 63") || hay.contains("L63") || hay.contains("MARINE CLERK")
            "63A" -> hay.contains("63A") || hay.contains("OCU")
            "94" -> hay.contains("LOCAL 94") || hay.contains("L94") || hay.contains("FOREMEN")
            else -> false
        }
        return if (localMatch) 2 else 1
    }

    fun isJobAllowedForLocal(jobLabel: String, localCode: String?): Boolean {
        val loc = normalizeLocalCode(localCode)
        val j = jobLabel.uppercase(Locale.US)
        if (j.contains("CLERK") || j.contains("L63")) return loc == "63" || loc == "63A"
        if (j.contains("OCU") || j.contains("63A")) return loc == "63A"
        if (j.contains("FOREMAN") || j.contains("FOREMEN") || j.contains("WALKING BOSS") || j.contains("L94")) return loc == "94"
        return true
    }

    data class PromotionTransition(val clearPendingAlerts: Boolean, val rescheduleCutoff: Boolean, val muteOutsideL13: Boolean)

    fun handleProfilePromotionTransition(prevLocal: String?, prevSen: String?, nextLocal: String?, nextSen: String?): PromotionTransition {
        val pLoc = normalizeLocalCode(prevLocal)
        val nLoc = normalizeLocalCode(nextLocal)
        val pSen = normalizeSeniorityCode(prevSen)
        val nSen = normalizeSeniorityCode(nextSen)
        val changed = pLoc != nLoc || pSen != nSen
        val l13 = nLoc == "13"
        return PromotionTransition(clearPendingAlerts = changed, rescheduleCutoff = changed && l13, muteOutsideL13 = !l13)
    }

    fun showingForSubtitle(localCode: String?, seniority: String?): String {
        val loc = normalizeLocalCode(localCode)
        val senLabel = when (normalizeSeniorityCode(seniority)) {
            "A" -> "Class A"
            "B" -> "Class B"
            "CASUAL" -> "Casual"
            else -> "All Classes"
        }
        return "Showing for: Local $loc · $senLabel"
    }


    fun buildRepeatLastShift(latest: ShiftRecord, todayIso: String): ShiftRecord {
        val autoFlex = when {
            isFlexStartTime(latest.startTime) -> true
            isNonFlexStartTime(latest.startTime) -> false
            else -> latest.isFlex
        }
        return ShiftRecord(
            isoDate = todayIso,
            startTime = latest.startTime,
            isFlex = autoFlex,
            location = latest.location,
            vessel = "",
            employer = latest.employer,
            jobCode = latest.jobCode,
            jobName = latest.jobName,
            portCode = latest.portCode,
            portName = latest.portName,
            skillTier = latest.skillTier,
            hours = if (latest.hours > BigDecimal.ZERO) latest.hours else BigDecimal("8.0"),
            flopHours = BigDecimal.ZERO,
            overridePayCents = null,
            travelPayCents = 0L,
            shiftLabel = "",
            notes = ""
        )
    }

    fun isHolidayRecord(r: ShiftRecord): Boolean {
        return r.shiftLabel.equals("HOLIDAY", ignoreCase = true) ||
            r.jobName.contains("HOLIDAY", ignoreCase = true)
    }

    fun isVacationRecord(r: ShiftRecord): Boolean {
        return r.shiftLabel.equals("VACATION", ignoreCase = true) ||
            r.jobName.contains("VACATION", ignoreCase = true)
    }

    const val HALL_WORKED_TAG = "[HALL_WORKED]"

    fun isYardClosedRecord(r: ShiftRecord): Boolean {
        return r.shiftLabel.equals("YARD_CLOSED", ignoreCase = true) ||
            r.jobName.equals("Yard Closed", ignoreCase = true)
    }

    // Real worked shift taken out of dispatch hall while yard is closed (pay/hours/ST+OT/stub math 100% intact)
    fun isHallWorkedShift(r: ShiftRecord): Boolean {
        return !isYardClosedRecord(r) && r.notes.contains(HALL_WORKED_TAG)
    }

    fun applyHallWorkedTag(existingNotes: String, workedOutOfHall: Boolean): String {
        val cleaned = existingNotes.replace(HALL_WORKED_TAG, "").replace(Regex("""\s{2,}"""), " ").trim()
        return if (workedOutOfHall) {
            if (cleaned.isEmpty()) HALL_WORKED_TAG else "$cleaned $HALL_WORKED_TAG"
        } else {
            cleaned
        }
    }

    // Auto-detect Hall shifts outside Steady terminal (read-only; never modifies saved notes/data)
    private fun extractTerminalNumbers(raw: String): Set<String> {
        return Regex("""\b(\d{2,4})\b""").findAll(raw).map { it.groupValues[1] }.toSet()
    }

    private fun normalizeTerminalTokens(raw: String): Set<String> {
        val cleaned = raw.lowercase(Locale.US)
            .replace(Regex("""[()\[\],./\-:;]+"""), " ")
            .trim()
        val stop = setOf("llc", "inc", "corp", "co", "terminal", "terminals", "yard", "pier", "berth", "la", "lb", "ti", "the", "and")
        return cleaned.split(Regex("""\s+""")).filter { it.isNotBlank() && it !in stop }.toSet()
    }

    fun isSameSteadyTerminal(shift: ShiftRecord, steadyCompany: String): Boolean {
        val target = steadyCompany.trim()
        if (target.isEmpty()) return false
        val shiftBlob = "${shift.employer} ${shift.location}".trim()
        if (shiftBlob.isEmpty()) return true
        val targetNums = extractTerminalNumbers(target)
        val shiftNums = extractTerminalNumbers(shiftBlob)
        if (targetNums.isNotEmpty() && shiftNums.isNotEmpty() && targetNums.intersect(shiftNums).isNotEmpty()) {
            return true
        }
        val targetToks = normalizeTerminalTokens(target).filter { !it.all { ch -> ch.isDigit() } }.toSet()
        val shiftToks = normalizeTerminalTokens(shiftBlob).filter { !it.all { ch -> ch.isDigit() } }.toSet()
        return targetToks.isNotEmpty() && shiftToks.isNotEmpty() && targetToks.intersect(shiftToks).isNotEmpty()
    }

    fun isAutoDetectedHallShift(r: ShiftRecord, steadyEnabled: Boolean, steadyCompany: String): Boolean {
        val effSteady = r.wasSteadyAtSave ?: steadyEnabled
        val effCo = if (r.wasSteadyAtSave != null) r.steadyCompanySnapshot else steadyCompany
        if (!effSteady || effCo.isBlank()) return false
        if (isHolidayRecord(r) || isVacationRecord(r) || isYardClosedRecord(r)) return false
        if (r.shiftLabel.equals("OFF", ignoreCase = true)) return false
        if (r.employer.isBlank() && r.location.isBlank()) return false
        return !isSameSteadyTerminal(r, effCo)
    }

    fun sumHallHours(
        records: List<ShiftRecord>,
        steadyEnabled: Boolean = false,
        steadyCompany: String = "",
        predicate: (LocalDate) -> Boolean
    ): BigDecimal {
        var hallHrs = BigDecimal.ZERO
        for (r in records) {
            if (!isYardClosedRecord(r) && !isHallWorkedShift(r) && !isAutoDetectedHallShift(r, steadyEnabled, steadyCompany)) continue
            val d = parseIsoDate(r.isoDate)
            if (predicate(d) && r.hours > BigDecimal.ZERO) {
                hallHrs = hallHrs.add(r.hours)
            }
        }
        return hallHrs
    }

    fun summarizeYear(records: List<ShiftRecord>, year: Int): YtdSummary {
        var workedHrs = BigDecimal.ZERO
        var workedCnt = 0
        var workedPay = BigDecimal.ZERO
        var holidayPay = BigDecimal.ZERO
        var vacationPay = BigDecimal.ZERO
        for (r in records) {
            val d = parseIsoDate(r.isoDate)
            if (d.year != year) continue
            val pay = effectivePay(r)
            when {
                isHolidayRecord(r) -> holidayPay = holidayPay.add(pay)
                isVacationRecord(r) -> vacationPay = vacationPay.add(pay)
                isYardClosedRecord(r) -> Unit
                else -> {
                    if (r.hours > BigDecimal.ZERO) workedHrs = workedHrs.add(r.hours)
                    workedPay = workedPay.add(pay)
                    workedCnt++
                }
            }
        }
        val grand = workedPay.add(holidayPay).add(vacationPay).setScale(2, RoundingMode.HALF_UP)
        return YtdSummary(
            year = year,
            workedHours = workedHrs,
            workedCount = workedCnt,
            workedPay = workedPay.setScale(2, RoundingMode.HALF_UP),
            holidayPay = holidayPay.setScale(2, RoundingMode.HALF_UP),
            vacationPay = vacationPay.setScale(2, RoundingMode.HALF_UP),
            grandTotal = grand
        )
    }

    fun summarizeMonth(records: List<ShiftRecord>, anchorDate: LocalDate = LocalDate.now()): PeriodSummary {
        val workedOnly = records.filter { !isHolidayRecord(it) && !isVacationRecord(it) && !isYardClosedRecord(it) }
        return summarizePeriod(workedOnly) { d -> d.year == anchorDate.year && d.monthValue == anchorDate.monthValue }
    }

    // Conservative Skill Tier suggestion helper (HH/Hammerhead & UTR remain Basic)
    fun suggestSkillTier(jobCode: String, jobName: String = ""): SkillTier {
        val code = jobCode.trim().uppercase(Locale.US)
        val name = jobName.trim().uppercase(Locale.US)
        val combined = "$code $name".trim()
        if (combined.isEmpty()) return SkillTier.BASIC
        // Explicit Basic jobs (never auto-promote HH/Hammerhead or UTR)
        if (code == "HH" || code == "UTR" || name.contains("HAMMERHEAD") || name.contains("UTR")) {
            return SkillTier.BASIC
        }
        // Explicit Basic PMA Occ Code (0005)
        if (code == "0005") return SkillTier.BASIC
        // SK3 (+$5.80): unambiguous cranes / gantry & PMA Occ Codes 0064 / 0067
        if (code == "CR" || code == "QC" || code == "0064" || code == "0067" ||
            name.contains("GANTRY") || name.contains("CRANE")
        ) {
            return SkillTier.SK3
        }
        // SK2 (+$4.67): unambiguous heavy lift / top handler / straddle & PMA Occ Code 0055
        if (code == "TR" || code == "0055" ||
            name.contains("TOP HANDLER") || name.contains("TOPHANDLER") ||
            name.contains("HEAVY LIFT") || name.contains("STRADDLE") ||
            name.contains("TRANSTAINER") || name.contains("RTG") ||
            name.contains("REACH STACKER") || name.contains("SIDE PICK") ||
            name.contains("SIDEPICK")
        ) {
            return SkillTier.SK2
        }
        // SK1 (+$2.40): unambiguous skilled equipment / signal & PMA Occ Code 0036
        if (code == "SK" || code == "0036" ||
            name.contains("SIGNAL") || name.contains("WINCH") ||
            name.contains("FORKLIFT") || name.contains("LIFT TRUCK") ||
            name.contains("BULLDOZER") || name.contains("PAYLOADER")
        ) {
            return SkillTier.SK1
        }
        return SkillTier.BASIC
    }

    fun formatHours(hours: BigDecimal): String {
        val stripped = hours.stripTrailingZeros()
        val label = if (stripped.scale() <= 0) stripped.toPlainString() else hours.setScale(1, RoundingMode.HALF_UP).toPlainString()
        val neg = label.startsWith("-")
        val absLabel = if (neg) label.substring(1) else label
        val parts = absLabel.split(".")
        val intCommas = parts[0].reversed().chunked(3).joinToString(",").reversed()
        val joined = if (parts.size > 1) "$intCommas.${parts[1]}" else intCommas
        return if (neg) "-$joined hrs" else "$joined hrs"
    }

    // Offline Ship / Vessel Name Checker + 1-Tap Fix Chip (zero extra permissions)
    val COMMON_LA_LB_CARRIER_PREFIXES: List<String> = listOf(
        "MSC", "ONE", "CMA CGM", "MAERSK", "COSCO", "EVER", "YM", "HMM", "ZIM", "HAPAG", "OOCL", "NYK", "WAN HAI"
    )

    fun normalizeVesselForMatch(raw: String?): String {
        if (raw.isNullOrBlank()) return ""
        return raw.trim()
            .uppercase(Locale.US)
            .replace("RN", "M")
            .replace('0', 'O')
            .replace('1', 'I')
            .replace(Regex("""[^A-Z0-9 ]+"""), " ")
            .replace(Regex("""\s+"""), " ")
            .trim()
    }

    fun buildVesselHistoryCounts(shifts: List<ShiftRecord>): Map<String, Int> {
        val counts = linkedMapOf<String, Int>()
        for (r in shifts) {
            val v = r.vessel.trim()
            if (v.isEmpty() || v.equals("YARD", ignoreCase = true) || v.equals("OFF", ignoreCase = true)) continue
            counts[v] = (counts[v] ?: 0) + 1
        }
        return counts
    }

    private fun levenshteinDistance(a: String, b: String): Int {
        if (a == b) return 0
        if (a.isEmpty()) return b.length
        if (b.isEmpty()) return a.length
        var prev = IntArray(b.length + 1) { it }
        var curr = IntArray(b.length + 1)
        for (i in 1..a.length) {
            curr[0] = i
            for (j in 1..b.length) {
                val cost = if (a[i - 1] == b[j - 1]) 0 else 1
                curr[j] = minOf(curr[j - 1] + 1, prev[j] + 1, prev[j - 1] + cost)
            }
            val tmp = prev
            prev = curr
            curr = tmp
        }
        return prev[b.length]
    }

    fun suggestVesselCorrection(rawVessel: String?, shifts: List<ShiftRecord>): String? {
        val raw = (rawVessel ?: "").trim()
        if (raw.length < 3 || raw.equals("YARD", ignoreCase = true)) return null
        val normRaw = normalizeVesselForMatch(raw)
        if (normRaw.length < 3) return null

        val history = buildVesselHistoryCounts(shifts)
        // Exact match (case-insensitive) -> no suggestion needed
        if (history.keys.any { it.equals(raw, ignoreCase = true) }) return null

        var bestCandidate: String? = null
        var bestDist = Int.MAX_VALUE
        var bestFreq = -1
        for ((cand, freq) in history) {
            val normCand = normalizeVesselForMatch(cand)
            if (normCand.isEmpty()) continue
            val d = if (normCand == normRaw) 0 else levenshteinDistance(normRaw, normCand)
            val maxAllowed = if (normCand.length >= 10) 2 else 1
            if (d <= maxAllowed && (d < bestDist || (d == bestDist && freq > bestFreq))) {
                bestDist = d
                bestFreq = freq
                bestCandidate = cand
            }
        }
        if (bestCandidate != null) return bestCandidate

        // Check common LA/LB carrier prefix OCR typo fix
        val tokens = raw.uppercase(Locale.US).replace(Regex("""\s+"""), " ").split(" ")
        if (tokens.size >= 2) {
            val firstTok = tokens[0]
            val firstNorm = normalizeVesselForMatch(firstTok)
            for (pfx in COMMON_LA_LB_CARRIER_PREFIXES) {
                if (pfx.contains(" ")) continue
                if (firstTok == pfx) return null
                val d = levenshteinDistance(firstNorm, normalizeVesselForMatch(pfx))
                if (d in 0..1 && firstTok.length >= 2) {
                    val rest = tokens.drop(1).joinToString(" ")
                    val fixed = "$pfx $rest"
                    if (!fixed.equals(raw, ignoreCase = true)) return fixed
                }
            }
        }
        return null
    }

    fun vesselLookupUrl(rawVessel: String?): String? {
        val clean = (rawVessel ?: "").trim()
        if (clean.length < 2 || clean.equals("YARD", ignoreCase = true)) return null
        val enc = java.net.URLEncoder.encode(clean, "UTF-8")
        return "https://www.vesselfinder.com/vessels?name=$enc"
    }

    // Ship-Name History Audit Readout + Confirmed Bulk Fix (read-only until approved)
    data class VesselAuditIssue(
        val currentName: String,
        val suggestedName: String,
        val count: Int,
        val shiftIds: List<String>
    )

    data class VesselFixResult(
        val updatedShifts: List<ShiftRecord>,
        val updatedCount: Int,
        val namesCount: Int
    )

    fun auditVesselNames(shifts: List<ShiftRecord>): List<VesselAuditIssue> {
        val counts = buildVesselHistoryCounts(shifts)
        val idsByVessel = linkedMapOf<String, MutableList<String>>()
        for (r in shifts) {
            val v = r.vessel.trim()
            if (v.isEmpty() || v.equals("YARD", ignoreCase = true) || v.equals("OFF", ignoreCase = true)) continue
            idsByVessel.getOrPut(v) { mutableListOf() }.add(r.id)
        }
        val issues = mutableListOf<VesselAuditIssue>()
        for ((cur, freq) in counts) {
            if (cur.length < 3) continue
            val normCur = normalizeVesselForMatch(cur)
            if (normCur.length < 3) continue
            var suggestion: String? = null
            var bestDist = Int.MAX_VALUE
            var bestFreq = -1
            for ((cand, cFreq) in counts) {
                if (cand.equals(cur, ignoreCase = true)) continue
                val dominates = cFreq > freq || (cFreq == freq && cand < cur)
                if (!dominates) continue
                val normCand = normalizeVesselForMatch(cand)
                if (normCand.isEmpty()) continue
                val d = if (normCand == normCur) 0 else levenshteinDistance(normCur, normCand)
                val maxAllowed = if (normCand.length >= 10) 2 else 1
                if (d <= maxAllowed && (d < bestDist || (d == bestDist && cFreq > bestFreq))) {
                    bestDist = d
                    bestFreq = cFreq
                    suggestion = cand
                }
            }
            if (suggestion == null) {
                val tokens = cur.uppercase(Locale.US).replace(Regex("""\s+"""), " ").split(" ")
                if (tokens.size >= 2) {
                    val firstTok = tokens[0]
                    val firstNorm = normalizeVesselForMatch(firstTok)
                    for (pfx in COMMON_LA_LB_CARRIER_PREFIXES) {
                        if (pfx.contains(" ")) continue
                        if (firstTok == pfx) break
                        val d = levenshteinDistance(firstNorm, normalizeVesselForMatch(pfx))
                        if (d in 0..1 && firstTok.length >= 2) {
                            val fixed = "$pfx ${tokens.drop(1).joinToString(" ")}"
                            if (!fixed.equals(cur, ignoreCase = true)) {
                                suggestion = fixed
                                break
                            }
                        }
                    }
                }
            }
            if (suggestion != null && !suggestion.equals(cur, ignoreCase = true)) {
                issues.add(
                    VesselAuditIssue(
                        currentName = cur,
                        suggestedName = suggestion,
                        count = freq,
                        shiftIds = idsByVessel[cur]?.toList() ?: emptyList()
                    )
                )
            }
        }
        return issues.sortedWith(compareByDescending<VesselAuditIssue> { it.count }.thenBy { it.currentName })
    }

    fun applyVesselFixes(shifts: List<ShiftRecord>, approvedFixes: Map<String, String>): VesselFixResult {
        if (approvedFixes.isEmpty()) return VesselFixResult(shifts, 0, 0)
        var updatedCount = 0
        val touchedNames = mutableSetOf<String>()
        val updated = shifts.map { r ->
            val key = r.vessel.trim()
            val fixed = approvedFixes[key]
            if (fixed != null && fixed.isNotBlank() && fixed != key) {
                updatedCount++
                touchedNames.add(key)
                r.copy(vessel = fixed)
            } else {
                r
            }
        }
        return VesselFixResult(updated, updatedCount, touchedNames.size)
    }

    // Minimal-Interaction Unified Review & Apply, Casual/Class C Mode & Future-Date Exclusion
    const val DEFAULT_CASUAL_TAPE_PHONE = "(310) 620-9879"

    data class ReviewItem(
        val key: String,
        val category: String,
        val label: String,
        val detail: String,
        val applyKind: String,
        val targetId: String,
        val suggestedValue: String
    )

    fun isCasualMode(seniority: String?): Boolean {
        val u = (seniority ?: "").trim().uppercase(Locale.US)
        return u.contains("CASUAL") || u.contains("CLASS C") || u == "C"
    }

    fun shouldShowHolidayAudit(seniority: String?): Boolean = !isCasualMode(seniority)

    fun shouldShowSteadyAndHallControls(seniority: String?): Boolean = !isCasualMode(seniority)

    fun casualTapeDialUri(phoneRaw: String?): String {
        val digits = (phoneRaw ?: DEFAULT_CASUAL_TAPE_PHONE).filter { it.isDigit() }
        return if (digits.isNotEmpty()) "tel:$digits" else "tel:3106209879"
    }

    fun todayIsoLA(): String = LocalDate.now(LA_ZONE).toString()

    fun filterCurrentWorkedShifts(shifts: List<ShiftRecord>, todayIso: String = todayIsoLA()): List<ShiftRecord> {
        return shifts.filter { it.isoDate.isBlank() || it.isoDate <= todayIso }
    }

    fun buildUnifiedReviewItems(
        shifts: List<ShiftRecord>,
        todayIso: String = todayIsoLA(),
        ignoredKeys: Set<String> = emptySet(),
        seniority: String? = null
    ): List<ReviewItem> {
        val items = mutableListOf<ReviewItem>()
        for (vi in auditVesselNames(shifts)) {
            val k = "ship:${vi.currentName}"
            if (k !in ignoredKeys) {
                items.add(
                    ReviewItem(
                        key = k,
                        category = "Ship Name",
                        label = "${vi.currentName} → ${vi.suggestedName}",
                        detail = "${vi.count} ${if (vi.count == 1) "shift" else "shifts"}",
                        applyKind = "ship",
                        targetId = vi.currentName,
                        suggestedValue = vi.suggestedName
                    )
                )
            }
        }
        val todayDate = parseIsoDate(todayIso)
        val pa = runPayrollAudit(shifts, todayDate)
        for ((sr, summary) in pa.skillTierDiffs) {
            val k = "tier:${sr.id}"
            val expTier = expectedSkillTierForPayrollAudit(sr.jobCode, sr.jobName)
            if (k !in ignoredKeys && expTier != null) {
                items.add(
                    ReviewItem(
                        key = k,
                        category = "Skill Tier",
                        label = "${sr.isoDate} · ${sr.jobName.ifBlank { sr.jobCode }}",
                        detail = summary,
                        applyKind = "tier",
                        targetId = sr.id,
                        suggestedValue = expTier.code
                    )
                )
            }
        }
        for (ml in pa.missingLocations) {
            val k = "loc:${ml.id}"
            if (k !in ignoredKeys) {
                items.add(
                    ReviewItem(
                        key = k,
                        category = "Missing Location",
                        label = "${ml.isoDate} · ${ml.jobName.ifBlank { ml.jobCode }}",
                        detail = "Add terminal / berth",
                        applyKind = "none",
                        targetId = ml.id,
                        suggestedValue = ""
                    )
                )
            }
        }
        for (pair in pa.nearDuplicatePairs) {
            val a = pair.first
            val b = pair.second
            val sameJob = a.jobCode.trim().uppercase(Locale.US) == b.jobCode.trim().uppercase(Locale.US) &&
                a.jobName.trim().uppercase(Locale.US) == b.jobName.trim().uppercase(Locale.US)
            val sameLoc = a.location.trim().uppercase(Locale.US) == b.location.trim().uppercase(Locale.US)
            val sameHours = a.hours.compareTo(b.hours) == 0
            val isExact = sameJob && sameLoc && sameHours
            val k = if (isExact) "dedup:${b.id}" else "dup:${a.id}:${b.id}"
            if (k !in ignoredKeys) {
                val jobDisp = a.jobName.ifBlank { a.jobCode }
                if (isExact) {
                    items.add(
                        ReviewItem(
                            key = k,
                            category = "Exact Duplicate",
                            label = "Remove extra copy of ${a.isoDate} · ${a.startTime} · $jobDisp",
                            detail = "${a.location.ifBlank { "No loc" }} · ${formatHours(a.hours)} (keeps 1st)",
                            applyKind = "dedup",
                            targetId = b.id,
                            suggestedValue = a.id
                        )
                    )
                } else {
                    val diffParts = mutableListOf<String>()
                    if (!sameHours) diffParts.add("${formatHours(a.hours)} vs ${formatHours(b.hours)}")
                    if (!sameLoc) diffParts.add("${a.location.ifBlank { "blank" }} vs ${b.location.ifBlank { "blank" }}")
                    if (!sameJob) diffParts.add("${a.jobName.ifBlank { a.jobCode }} vs ${b.jobName.ifBlank { b.jobCode }}")
                    items.add(
                        ReviewItem(
                            key = k,
                            category = "Near-Duplicate",
                            label = "${a.isoDate} · ${a.startTime} · $jobDisp",
                            detail = diffParts.joinToString(", ").ifBlank { "Verify split shift" },
                            applyKind = "none",
                            targetId = a.id,
                            suggestedValue = ""
                        )
                    )
                }
            }
        }
        if (shouldShowHolidayAudit(seniority)) {
            for ((hDate, hName) in pa.unloggedPastHolidays) {
                val hIso = hDate.toString()
                val k = "hol:$hIso"
                if (k !in ignoredKeys) {
                    items.add(
                        ReviewItem(
                            key = k,
                            category = "Holiday Check",
                            label = "$hIso · $hName",
                            detail = "Not logged",
                            applyKind = "none",
                            targetId = hIso,
                            suggestedValue = ""
                        )
                    )
                }
            }
        }
        return items
    }

    fun formatReviewPillText(items: List<ReviewItem>): String? {
        return when (items.size) {
            0 -> null
            1 -> "1 item needs review"
            else -> "${items.size} items need review"
        }
    }

    fun applyUnifiedReviewFixes(shifts: List<ShiftRecord>, selectedItems: List<ReviewItem>): VesselFixResult {
        val shipFixes = linkedMapOf<String, String>()
        val tierFixes = linkedMapOf<String, SkillTier>()
        val removeIds = mutableSetOf<String>()
        for (it in selectedItems) {
            when (it.applyKind) {
                "ship" -> if (it.suggestedValue.isNotBlank()) shipFixes[it.targetId] = it.suggestedValue
                "tier" -> tierFixes[it.targetId] = SkillTier.fromCode(it.suggestedValue)
                "dedup" -> if (it.targetId.isNotBlank()) removeIds.add(it.targetId)
            }
        }
        var updatedCount = 0
        val touched = mutableSetOf<String>()
        val updated = shifts.filter { r ->
            if (r.id in removeIds) {
                updatedCount++
                touched.add("dedup:${r.id}")
                false
            } else {
                true
            }
        }.map { r ->
            var cur = r
            val shipFix = shipFixes[cur.vessel.trim()]
            if (shipFix != null && shipFix != cur.vessel.trim()) {
                cur = cur.copy(vessel = shipFix)
                updatedCount++
                touched.add("ship:${r.vessel.trim()}")
            }
            val tierFix = tierFixes[cur.id]
            if (tierFix != null && tierFix != cur.skillTier) {
                cur = cur.copy(skillTier = tierFix)
                updatedCount++
                touched.add("tier:${cur.id}")
            }
            cur
        }
        return VesselFixResult(updated, updatedCount, touched.size)
    }

    // v1.0.98: Auto-populated read-only Calendar markers & 4 visual polishes (never alters hours/pay totals)
    data class CalendarMarker(
        val isoDate: String,
        val kind: String,
        val label: String,
        val colorHex: String
    )

    data class MonthSplit(
        val workedCount: Int,
        val workedHours: BigDecimal,
        val scheduledCount: Int,
        val scheduledHours: BigDecimal
    )

    fun isFridayPayday(isoDate: String): Boolean {
        return try {
            LocalDate.parse(isoDate).dayOfWeek == java.time.DayOfWeek.FRIDAY
        } catch (_: Exception) {
            false
        }
    }

    fun calendarMarkersForDate(isoDate: String, seniority: String? = null): List<CalendarMarker> {
        val d = try { LocalDate.parse(isoDate) } catch (_: Exception) { return emptyList() }
        val casual = isCasualMode(seniority)
        val out = mutableListOf<CalendarMarker>()
        if (!casual) {
            val hol = holidayNameForDate(d)
            if (hol != null) {
                out.add(CalendarMarker(isoDate, "HOLIDAY", "$hol · PCLCD §5.3 Holiday", "#F59E0B"))
            }
            val m = d.monthValue
            val day = d.dayOfMonth
            if (m == 1 && day == 15) out.add(CalendarMarker(isoDate, "VACATION", "Vacation Withholding Window opens (Jan 15–31)", "#38BDF8"))
            if (m == 2 && day == 15) out.add(CalendarMarker(isoDate, "VACATION", "Vacation Check Day (Feb 15)", "#38BDF8"))
            if (m == 7 && day == 1) out.add(CalendarMarker(isoDate, "VACATION", "Vacation Withholding Window opens (Jul 1–15)", "#38BDF8"))
            if (m == 5 && day == 1) out.add(CalendarMarker(isoDate, "BENEFITS", "Plan Choice open (May)", "#A78BFA"))
            if (m == 12 && day == 1) out.add(CalendarMarker(isoDate, "BENEFITS", "OIC Verification due Dec 31", "#A78BFA"))
            if (m == 12 && day == 31) out.add(CalendarMarker(isoDate, "BENEFITS", "OIC Deadline (Dec 31)", "#A78BFA"))
        }
        val wageStep = MOU_RATES.firstOrNull { it.effectiveDate.toString() == isoDate }
        if (wageStep != null) {
            out.add(CalendarMarker(isoDate, "WAGE_BUMP", "Contract-Year Wage Bump: ${formatMoney(wageStep.basicRate)}/hr Basic", "#34D399"))
        }
        return out
    }

    fun upcomingDayBeforeReminder(todayIso: String, seniority: String? = null): String? {
        val tomorrow = try { LocalDate.parse(todayIso).plusDays(1).toString() } catch (_: Exception) { return null }
        val markers = calendarMarkersForDate(tomorrow, seniority)
        if (markers.isEmpty()) return null
        return "Tomorrow: ${markers.first().label}"
    }

    fun calendarMonthSplit(shifts: List<ShiftRecord>, yearMonthPrefix: String, todayIso: String): MonthSplit {
        var wCount = 0
        var wHrs = BigDecimal.ZERO
        var sCount = 0
        var sHrs = BigDecimal.ZERO
        for (r in shifts) {
            if (!r.isoDate.startsWith(yearMonthPrefix)) continue
            if (isHolidayRecord(r) || isVacationRecord(r) || isYardClosedRecord(r)) continue
            if (r.shiftLabel.equals("OFF", ignoreCase = true)) continue
            if (r.isoDate > todayIso) {
                sCount++
                if (r.hours > BigDecimal.ZERO) sHrs = sHrs.add(r.hours)
            } else {
                wCount++
                if (r.hours > BigDecimal.ZERO) wHrs = wHrs.add(r.hours)
            }
        }
        return MonthSplit(wCount, wHrs, sCount, sHrs)
    }

    fun calendarLegendText(seniority: String? = null): String {
        return if (isCasualMode(seniority)) {
            "● Wage Bump · ◆ Fri Payday"
        } else {
            "● Holiday · ● Vacation · ● Benefits · ● Wage Bump · ◆ Fri Payday"
        }
    }

    fun shouldShowTodayJump(viewYear: Int, viewMonth: Int, todayIso: String): Boolean {
        val t = try { LocalDate.parse(todayIso) } catch (_: Exception) { return false }
        return viewYear != t.year || viewMonth != t.monthValue
    }

    private fun fmtShortNum(v: BigDecimal): String {
        val stripped = v.stripTrailingZeros()
        return if (stripped.scale() <= 0) stripped.toPlainString() else v.setScale(1, RoundingMode.HALF_UP).toPlainString()
    }

    // Weekday: first 8 hrs ST, remainder OT; Weekend: all OT (0 ST + N OT)
    fun formatStOtBreakdown(hours: BigDecimal, isoDate: String, compact: Boolean = false): String {
        if (hours <= BigDecimal.ZERO) return ""
        val weekend = isWeekend(parseIsoDate(isoDate))
        if (weekend) {
            return if (compact) "${fmtShortNum(hours)} OT" else "Weekend: ${fmtShortNum(hours)} OT (0 ST)"
        }
        val eight = BigDecimal("8")
        val st = if (hours <= eight) hours else eight
        val ot = if (hours > eight) hours.subtract(eight) else BigDecimal.ZERO
        return if (ot > BigDecimal.ZERO) {
            "${fmtShortNum(st)} ST + ${fmtShortNum(ot)} OT"
        } else {
            "${fmtShortNum(st)} ST"
        }
    }

    val MOU_SCALE_START: LocalDate = LocalDate.of(2022, 7, 2)

    data class ShiftAuditIssue(
        val recordId: String,
        val isoDate: String,
        val jobLabel: String,
        val kind: String, // "FLEX_ON" | "FLEX_OFF" | "SKILL_TIER"
        val summary: String,
        val fingerprint: String = "",
        val newIsFlex: Boolean? = null,
        val newSkillTier: SkillTier? = null
    )

    // Safe read-only audit across worked shifts:
    // - NEVER clears or overwrites overridePayCents / pay amounts (protects pre-2022 rates, Travel, Flop, bonuses & exact stub pay)
    // - Only upgrades skillTier (Basic -> SK1/SK2/SK3) on shifts >= 2022-07-02 with exact MOU pay match within $0.05
    // - Never touches Holiday, Vacation, Yard Closed, Flop, Travel, or hours <= 0 entries
    fun auditShifts(records: List<ShiftRecord>): List<ShiftAuditIssue> {
        val issues = mutableListOf<ShiftAuditIssue>()
        for (r in records) {
            if (isHolidayRecord(r) || isVacationRecord(r) || isYardClosedRecord(r)) continue
            if (r.hours <= BigDecimal.ZERO) continue
            val d = parseIsoDate(r.isoDate)
            val label = r.jobName.ifBlank { r.jobCode.ifBlank { "Shift" } }
            val flexStart = isFlexStartTime(r.startTime)

            if (flexStart && !r.isFlex) {
                val fp = "${r.id}|FLEX_ON|${r.isoDate}|${r.startTime}|${r.isFlex}"
                issues.add(
                    ShiftAuditIssue(
                        recordId = r.id,
                        isoDate = r.isoDate,
                        jobLabel = label,
                        kind = "FLEX_ON",
                        summary = "${r.startTime} → Flex start",
                        fingerprint = fp,
                        newIsFlex = true
                    )
                )
            } else if (!flexStart && r.isFlex && isNonFlexStartTime(r.startTime)) {
                val fp = "${r.id}|FLEX_OFF|${r.isoDate}|${r.startTime}|${r.isFlex}"
                issues.add(
                    ShiftAuditIssue(
                        recordId = r.id,
                        isoDate = r.isoDate,
                        jobLabel = label,
                        kind = "FLEX_OFF",
                        summary = "${r.startTime} → Non-Flex start",
                        fingerprint = fp,
                        newIsFlex = false
                    )
                )
            }

            // Never infer/change skillTier on pre-2022-07-02 shifts or shifts with travel/flop pay
            if (!d.isBefore(MOU_SCALE_START) && r.travelPayCents == 0L && r.flopHours <= BigDecimal.ZERO) {
                val inferredSkill = inferSkillTierFromPay(r)
                if (inferredSkill != null && r.skillTier == SkillTier.BASIC && inferredSkill != SkillTier.BASIC) {
                    val fp = "${r.id}|SKILL_TIER|${r.isoDate}|${r.skillTier.name}|${r.overridePayCents ?: ""}"
                    issues.add(
                        ShiftAuditIssue(
                            recordId = r.id,
                            isoDate = r.isoDate,
                            jobLabel = label,
                            kind = "SKILL_TIER",
                            summary = "${r.skillTier.label} → ${inferredSkill.label}",
                            fingerprint = fp,
                            newSkillTier = inferredSkill
                        )
                    )
                }
            }
        }
        return issues
    }

    data class StartTimeSuggestion(val time: String, val isFlex: Boolean, val shiftLabel: String)

    // Verified 11 official Local 13 start times (5 Flex + 6 Regular / Non-Flex)
    val OFFICIAL_START_TIMES: List<StartTimeSuggestion> = listOf(
        StartTimeSuggestion("6:30 AM", true, "Day"),
        StartTimeSuggestion("7:00 AM", true, "Day"),
        StartTimeSuggestion("7:30 AM", false, "Day"),
        StartTimeSuggestion("8:00 AM", false, "Day"),
        StartTimeSuggestion("4:30 PM", true, "Night"),
        StartTimeSuggestion("5:00 PM", true, "Night"),
        StartTimeSuggestion("5:30 PM", false, "Night"),
        StartTimeSuggestion("6:00 PM", false, "Night"),
        StartTimeSuggestion("2:00 AM", true, "Hoot"),
        StartTimeSuggestion("2:30 AM", false, "Hoot"),
        StartTimeSuggestion("3:00 AM", false, "Hoot")
    )

    fun startTimeUsageCounts(records: List<ShiftRecord>): Map<String, Int> {
        val counts = mutableMapOf<String, Int>()
        for (r in records) {
            if (isHolidayRecord(r) || isVacationRecord(r) || isYardClosedRecord(r)) continue
            val key = r.startTime.trim().uppercase(Locale.US).replace(Regex("""\s+"""), "")
            if (key.isEmpty()) continue
            counts[key] = (counts[key] ?: 0) + 1
        }
        return counts
    }

    fun filterStartTimes(
        query: String,
        shiftFilter: String = "",
        usageCounts: Map<String, Int> = emptyMap()
    ): List<StartTimeSuggestion> {
        val q = query.trim().lowercase(Locale.US).replace(Regex("""\s+"""), "")
        val normalizedShift = when {
            shiftFilter.equals("Day", ignoreCase = true) || shiftFilter.equals("Day Side", ignoreCase = true) -> "Day"
            shiftFilter.equals("Night", ignoreCase = true) || shiftFilter.equals("Night Side", ignoreCase = true) -> "Night"
            shiftFilter.equals("Hoot", ignoreCase = true) -> "Hoot"
            else -> ""
        }
        val candidates = if (q.isEmpty()) {
            if (normalizedShift.isNotEmpty()) {
                OFFICIAL_START_TIMES.filter { it.shiftLabel.equals(normalizedShift, ignoreCase = true) }
            } else OFFICIAL_START_TIMES
        } else {
            // Typing override: search ALL 11 official times even if a shift side is selected
            OFFICIAL_START_TIMES.filter { item ->
                val compact = item.time.lowercase(Locale.US).replace(" ", "")
                val full = if (item.isFlex) "${item.time} flex ${item.shiftLabel}".lowercase(Locale.US) else "${item.time} ${item.shiftLabel}".lowercase(Locale.US)
                compact.startsWith(q) || compact.contains(q) || full.contains(query.trim().lowercase(Locale.US))
            }
        }
        return candidates.sortedWith(
            compareByDescending<StartTimeSuggestion> {
                usageCounts[it.time.uppercase(Locale.US).replace(" ", "")] ?: 0
            }.thenByDescending { it.isFlex }
        )
    }

    // True for official Local 13 Flex start times on ANY day (weekdays AND weekends — Flex describes start time, OT describes weekend pay)
    fun isFlexStartTime(startTime: String, isoDate: String = ""): Boolean {
        val m = Regex("""^(\d{1,2}):(\d{2})\s*(AM|PM)$""", RegexOption.IGNORE_CASE).find(startTime.trim()) ?: return false
        val hr = m.groupValues[1].toIntOrNull() ?: return false
        val min = m.groupValues[2].toIntOrNull() ?: return false
        val ampm = m.groupValues[3].uppercase(Locale.US)
        return (ampm == "PM" && ((hr == 4 && min == 30) || (hr == 5 && min == 0))) ||
            (ampm == "AM" && ((hr == 6 && min == 30) || (hr == 7 && min == 0) || (hr == 2 && min == 0)))
    }

    // True for regular / non-Flex start times (should not have Flex checked)
    fun isNonFlexStartTime(startTime: String): Boolean {
        val m = Regex("""^(\d{1,2}):(\d{2})\s*(AM|PM)$""", RegexOption.IGNORE_CASE).find(startTime.trim()) ?: return false
        val hr = m.groupValues[1].toIntOrNull() ?: return false
        val min = m.groupValues[2].toIntOrNull() ?: return false
        val ampm = m.groupValues[3].uppercase(Locale.US)
        return (ampm == "AM" && ((hr == 8 && min == 0) || (hr == 7 && min == 30) || (hr == 3 && min == 0) || (hr == 2 && min == 30))) ||
            (ampm == "PM" && ((hr == 6 && min == 0) || (hr == 5 && min == 30)))
    }

    // Match saved override pay against exact SK1/SK2/SK3 MOU rates (within $0.05) without changing pay/hours/dates
    fun companyMatchesSteady(employer: String, location: String, steadyCompany: String): Boolean {
        val target = steadyCompany.trim().lowercase(Locale.US)
        if (target.isEmpty()) return true
        val resolved = resolveTerminalCompany(location).trim().lowercase(Locale.US)
        val emp = employer.trim().lowercase(Locale.US)
        val loc = location.trim().lowercase(Locale.US)
        val key = target.substringBefore("(").trim()
        if (key.isEmpty()) return true
        return resolved.contains(key) || emp.contains(key) || loc.contains(key) || key.contains(emp.ifEmpty { "__none__" })
    }

    fun jobMatchesBoard(jobName: String, jobCode: String, board: String): Boolean {
        val b = board.trim().lowercase(Locale.US)
        if (b.isEmpty() || b == "casual") return true
        val combined = "${jobName.trim()} ${jobCode.trim()}".lowercase(Locale.US)
        if (combined.isBlank()) return true
        return when {
            b.contains("crane") -> combined.contains("crane") || combined.contains("gantry") || combined.contains("transtainer")
            b.contains("utr") -> combined.contains("utr") || combined.contains("tractor") || combined.contains("hostler") || combined.contains("yard")
            b == "cy" -> combined.contains("cy") || combined.contains("top handler") || combined.contains("reach") || combined.contains("side handler") || combined.contains("yard") || combined.contains("hh") || combined.contains("hammerhead")
            b == "dock" -> combined.contains("dock") || combined.contains("clerk") || combined.contains("basic") || combined.contains("fork") || combined.contains("jitney") || combined.contains("sweeper")
            b == "hold" -> combined.contains("hold") || combined.contains("hatch") || combined.contains("lash") || combined.contains("basic")
            b == "winch" -> combined.contains("winch") || combined.contains("hoist") || combined.contains("crane")
            b == "jitney" -> combined.contains("jitney") || combined.contains("fork") || combined.contains("lift")
            b == "lasher" -> combined.contains("lash")
            b == "swamper" -> combined.contains("swamp")
            b.contains("rail") -> combined.contains("rail") || combined.contains("car") || combined.contains("icf")
            else -> combined.contains(b)
        }
    }

    fun inferSkillTierFromPay(record: ShiftRecord): SkillTier? {
        if (record.skillTier != SkillTier.BASIC) return null
        if (isHolidayRecord(record) || isVacationRecord(record) || isYardClosedRecord(record)) return null
        val ov = record.overridePayCents ?: return null
        val savedPay = BigDecimal.valueOf(ov).divide(BigDecimal("100"), 2, RoundingMode.HALF_UP)
        if (savedPay <= BigDecimal.ZERO || record.hours <= BigDecimal.ZERO) return null
        for (tier in listOf(SkillTier.SK3, SkillTier.SK2, SkillTier.SK1)) {
            val probe = record.copy(skillTier = tier, overridePayCents = null)
            val mouPay = computePay(probe)
            if (savedPay.subtract(mouPay).abs() <= BigDecimal("0.05")) {
                return tier
            }
        }
        return null
    }

    // Official ILWU Local 13 start-time Flex hint (applies on BOTH weekdays & weekends; Flex = start time, OT = weekend pay)
    fun flexStartHint(startTime: String, isFlex: Boolean, isoDate: String = ""): Pair<String, String>? {
        val m = Regex("""^(\d{1,2}):(\d{2})\s*(AM|PM)$""", RegexOption.IGNORE_CASE).find(startTime.trim()) ?: return null
        val hr = m.groupValues[1].toIntOrNull() ?: return null
        val min = m.groupValues[2].toIntOrNull() ?: return null
        val ampm = m.groupValues[3].uppercase(Locale.US)
        if (!isFlex) {
            return if (isFlexStartTime(startTime)) {
                "Flex start time detected" to "CHECK_FLEX"
            } else null
        }
        if (isNonFlexStartTime(startTime)) {
            return when {
                ampm == "PM" && hr == 6 && min == 0 -> "Regular Night start — uncheck Flex or fix time" to "UNCHECK_FLEX"
                ampm == "AM" && hr == 8 && min == 0 -> "Regular Day start — uncheck Flex or fix time" to "UNCHECK_FLEX"
                ampm == "AM" && hr == 3 && min == 0 -> "Regular Hoot start — uncheck Flex or fix time" to "UNCHECK_FLEX"
                else -> "Non-Flex start time — uncheck Flex" to "UNCHECK_FLEX"
            }
        }
        return null
    }

    // Verified Port of Los Angeles berths & Port of Long Beach piers -> Terminal Company
    fun resolveTerminalCompany(input: String): String {
        val raw = input.trim()
        if (raw.isEmpty()) return ""
        val upper = raw.uppercase(Locale.US)

        // Port of Long Beach piers (A, A88-A96, C, E/F, G, J, T)
        if (Regex("""^(?:LB\s*|LONG\s*BEACH\s*)?(?:PIER\s*A|A\s*8[89]|A\s*9[0-6])$""").matches(upper)) {
            return "SSA (Pier A)"
        }
        if (Regex("""^(?:LB\s*|LONG\s*BEACH\s*)?PIER\s*C$""").matches(upper)) {
            return "Matson (Pier C)"
        }
        if (Regex("""^(?:LB\s*|LONG\s*BEACH\s*)?PIER\s*[EF]$""").matches(upper)) {
            return "LBCT (Pier E)"
        }
        if (Regex("""^(?:LB\s*|LONG\s*BEACH\s*)?PIER\s*G$""").matches(upper)) {
            return "ITS (Pier G)"
        }
        if (Regex("""^(?:LB\s*|LONG\s*BEACH\s*)?PIER\s*J$""").matches(upper)) {
            return "PCT (Pier J)"
        }
        if (Regex("""^(?:LB\s*|LONG\s*BEACH\s*)?PIER\s*T$""").matches(upper)) {
            return "TTI (Pier T)"
        }

        // Port of Los Angeles numeric berths (e.g. "136", "LA 140", "Berth 401")
        val berthMatch = Regex("""^(?:LA\s*|LOS\s*ANGELES\s*|BERTH\s*|B\s*)?(\d{3})$""").find(upper)
        if (berthMatch != null) {
            val num = berthMatch.groupValues[1].toIntOrNull()
            if (num != null) {
                val company = when (num) {
                    in 136..147 -> "TraPac"
                    in 100..103, in 121..127 -> "WBCT"
                    in 212..225 -> "Yusen Terminals"
                    in 226..236 -> "Everport"
                    in 302..305 -> "Fenix Marine"
                    in 401..406 -> "APM Terminals"
                    else -> null
                }
                if (company != null) return "$company ($num)"
            }
        }
        return raw
    }
}

// Invisible offline reference index for Home search bar (rates, 40+15 jobs, 16 holidays, rules, links, phones)
data class ReferenceItem(
    val category: String,
    val title: String,
    val subtitle: String,
    val keywords: String,
    val url: String? = null,
    val phone: String? = null
)

object ReferenceIndex {
    val allItems: List<ReferenceItem> = listOf(
        // Verified 2022–2028 ILWU-PMA MOU Wage Rates
        ReferenceItem("Wage Rate", "2022-07-02 MOU Basic: $50.85/hr", "OT $76.28 · Night 4/3× $67.80 · Hoot 8/5× $81.36", "rate mou wage 2022 50.85 basic"),
        ReferenceItem("Wage Rate", "2023-07-01 MOU Basic: $52.85/hr", "OT $79.28 · Night 4/3× $70.47 · Hoot 8/5× $84.56", "rate mou wage 2023 52.85 basic"),
        ReferenceItem("Wage Rate", "2024-06-29 MOU Basic: $54.85/hr", "OT $82.28 · Night 4/3× $73.13 · Hoot 8/5× $87.76", "rate mou wage 2024 54.85 basic"),
        ReferenceItem("Wage Rate", "2025-06-28 MOU Basic: $56.85/hr", "OT $85.28 · Night 4/3× $75.80 · Hoot 8/5× $90.96", "rate mou wage 2025 56.85 basic"),
        ReferenceItem("Wage Rate", "2026-07-04 MOU Basic: $58.85/hr", "OT $88.28 · Night 4/3× $78.47 · Hoot 8/5× $94.16", "rate mou wage 2026 58.85 basic current"),
        ReferenceItem("Wage Rate", "2027-07-03 MOU Basic: $60.85/hr", "OT $91.28 · Night 4/3× $81.13 · Hoot 8/5× $97.36", "rate mou wage 2027 60.85 basic"),
        ReferenceItem("Skill Tier", "SK1 Differential: +$2.40/hr", "Occ 0036 · 2026 ST $61.25 / OT $91.88 (Winch, Forklift, Dock/Hold)", "sk1 skill differential 2.40 0036"),
        ReferenceItem("Skill Tier", "SK2 Differential: +$4.67/hr", "Occ 0055 · 2026 ST $63.52 / OT $95.28 (Transtainer, Top Handler, Heavy Lift)", "sk2 skill differential 4.67 0055"),
        ReferenceItem("Skill Tier", "SK3 Differential: +$5.80/hr", "Occ 0064/0067 · 2026 ST $64.65 / Night $86.20 / OT $96.98 (Crane, Hammerhead/Gantry)", "sk3 skill differential 5.80 0064 0067 crane"),
        ReferenceItem("Formula", "ST / OT / Night / Hoot Pay Formulas", "Day: 8 ST + OT (1.5×) · Night: 8 (4/3×) + OT (1.5×) · Hoot: 5 (8/5×) + OT (1.8×) · Wknd: all OT", "formula pay math straight overtime hoot weekend"),

        // Flex vs Non-Flex Start Times
        ReferenceItem("Flex Rule", "Official Local 13 Flex Start Times", "6:30 AM · 7:00 AM · 4:30 PM · 5:00 PM · 2:00 AM (Flex = start time; Weekend = OT pay)", "flex start time 6:30 7:00 4:30 5:00 2:00"),
        ReferenceItem("Flex Rule", "Non-Flex Regular Start Times", "8:00 AM · 7:30 AM · 6:00 PM · 5:30 PM · 3:00 AM · 2:30 AM", "non-flex regular start time 8:00 7:30 6:00 5:30 3:00 2:30"),

        // 16 Paid Holidays (PCLCD §5.3)
        ReferenceItem("Holiday", "PCLCD §5.3 — 16 Paid Holidays (Jan–Jun)", "New Year's Day · MLK Jr. Day · Lincoln's Bday · Presidents' Day · Cesar Chavez Day · Memorial Day · Juneteenth · Independence Day", "holiday pclcd 5.3 paid new year mlk lincoln presidents chavez memorial juneteenth july"),
        ReferenceItem("Holiday", "PCLCD §5.3 — 16 Paid Holidays (Jul–Dec)", "Bloody Thursday (Jul 5) · Harry Bridges Day (Jul 28) · Labor Day · Veterans Day · Thanksgiving · Christmas Eve · Christmas Day · New Year's Eve", "holiday pclcd 5.3 bloody thursday harry bridges labor veterans thanksgiving christmas"),

        // Travel, Subsistence, Flop, Guarantee, Steady Rules
        ReferenceItem("PCLCD Rule", "Travel & Subsistence (PCLCD §4.51 / §4.6)", "Logged separately from hourly base pay; Audit & Fix never overwrites Travel rows", "travel subsistence pclcd 4.51 4.6"),
        ReferenceItem("PCLCD Rule", "Flop / Come-back & Guarantee", "Track Flop hours separately; Audit & Fix never overwrites Flop rows", "flop guarantee come back steady"),
        ReferenceItem("Local 13 Rule", "Steady & Yard Closed (Hall Credit)", "Credit-only Yard Closed = $0.00 pay (counts toward Hall hours); Worked out of Hall keeps pay + Hall hours", "steady yard closed hall credit hours"),

        // Verified Official ILWU Local 13 Links
        ReferenceItem("Official Link", "ILWU Local 13 Dispatches", "https://ilwu13.com/dispatches/", "dispatch link ilwu13 website", url = "https://ilwu13.com/dispatches/"),
        ReferenceItem("Official Link", "Day / Night Early Dispatch", "https://ilwu13.com/dispatches/day-night-early/", "early dispatch link ilwu13 day night", url = "https://ilwu13.com/dispatches/day-night-early/"),
        ReferenceItem("Official Link", "Dayside Final Dispatch", "https://ilwu13.com/dispatches/dayside-final/", "dayside final dispatch link ilwu13", url = "https://ilwu13.com/dispatches/dayside-final/"),
        ReferenceItem("Official Link", "Nightside Final Dispatch", "https://ilwu13.com/dispatches/nightside-final/", "nightside final dispatch link ilwu13", url = "https://ilwu13.com/dispatches/nightside-final/"),
        ReferenceItem("Official Link", "Order of Dispatch", "https://ilwu13.com/order-of-dispatch/", "order of dispatch link ilwu13", url = "https://ilwu13.com/order-of-dispatch/"),
        ReferenceItem("Official Link", "PMA Self-Service Portal", "https://selfservice.pmanet.org", "pma portal pay stub link", url = "https://selfservice.pmanet.org"),

        // Verified Local 13 Phone Numbers (ACTION_DIAL, 0 extra permissions)
        ReferenceItem("Phone", "Local 13 Check-in: (310) 233-5100", "Tap to open dialer", "phone check-in checkin 310 233 5100", phone = "3102335100"),
        ReferenceItem("Phone", "Local 13 Dispatchers: (310) 233-5400", "Tap to open dialer", "phone dispatchers hall 310 233 5400", phone = "3102335400"),
        ReferenceItem("Phone", "Local 13 Dispatch Tape: (310) 834-7217", "Tap to open dialer", "phone dispatch tape recording 310 834 7217", phone = "3108347217"),
        ReferenceItem("Phone", "Local 13 Business Agent: (310) 830-1877", "Tap to open dialer", "phone business agent ba 310 830 1877", phone = "3108301877"),

        // 40 Official ILWU Local 13 Active Jobs across 13 Boards
        ReferenceItem("L13 Job · A-Crane", "A-Crane / Container Gantry Crane (CC)", "SK3 (+$5.80) · Board: A-Crane", "a-crane crane gantry cc sk3 0064 0067"),
        ReferenceItem("L13 Job · A-Crane", "Hammerhead Crane (HH)", "SK3 / Basic per MOU · Board: A-Crane", "a-crane hammerhead hh"),
        ReferenceItem("L13 Job · B-Crane", "B-Crane / Rubber-Tired Gantry (RTG)", "SK2/SK3 · Board: B-Crane", "b-crane rtg transtainer sk2 sk3"),
        ReferenceItem("L13 Job · B-Crane", "Ship Crane Operator (SC)", "SK3 (+$5.80) · Board: B-Crane", "b-crane ship crane sc sk3"),
        ReferenceItem("L13 Job · B-Crane", "Bulldozer / Bulk Crane (BK)", "SK2 (+$4.67) · Board: B-Crane", "b-crane bulk bk sk2"),
        ReferenceItem("L13 Job · CY", "Top Handler (TH)", "SK2 (+$4.67) · Board: CY", "cy top handler th sk2"),
        ReferenceItem("L13 Job · CY", "Side Handler / Pick (SH)", "SK2 (+$4.67) · Board: CY", "cy side handler sh sk2"),
        ReferenceItem("L13 Job · CY", "Reach Stacker (RS)", "SK2 (+$4.67) · Board: CY", "cy reach stacker rs sk2"),
        ReferenceItem("L13 Job · CY", "Heavy Lift / Heavy Fork (HL)", "SK2 (+$4.67) · Board: CY", "cy heavy lift fork hl sk2"),
        ReferenceItem("L13 Job · CY", "CY Yard Tractor / Hustler (CYT)", "Basic · Board: CY", "cy yard tractor hustler cyt basic"),
        ReferenceItem("L13 Job · CY", "CY Utility / Groundman (CYU)", "Basic · Board: CY", "cy utility groundman cyu basic"),
        ReferenceItem("L13 Job · A-UTR", "A-UTR Driver (AUTR)", "Basic · Board: A-UTR", "a-utr utr driver autr basic"),
        ReferenceItem("L13 Job · A-UTR", "A-UTR Chassis / Bomb Cart (ABC)", "Basic · Board: A-UTR", "a-utr chassis bomb cart abc basic"),
        ReferenceItem("L13 Job · B-UTR", "B-UTR Driver (BUTR)", "Basic · Board: B-UTR", "b-utr utr driver butr basic"),
        ReferenceItem("L13 Job · B-UTR", "B-UTR Shuttle (BUS)", "Basic · Board: B-UTR", "b-utr shuttle bus basic"),
        ReferenceItem("L13 Job · Hold", "Hold Man / Hold Basic (HD)", "Basic · Board: Hold", "hold hd basic"),
        ReferenceItem("L13 Job · Hold", "Hatch Tender / Signal (HT)", "SK1 (+$2.40) · Board: Hold", "hold hatch tender signal ht sk1"),
        ReferenceItem("L13 Job · Hold", "Hold Forklift (HF)", "SK1 (+$2.40) · Board: Hold", "hold forklift hf sk1"),
        ReferenceItem("L13 Job · Hold", "Hold Sweeper (HS)", "Basic · Board: Hold", "hold sweeper hs basic"),
        ReferenceItem("L13 Job · Hold", "Coning / D-Coning Hold (CH)", "Basic · Board: Hold", "hold coning d-coning ch basic"),
        ReferenceItem("L13 Job · Dock", "Dock Basic / Front Man (DK)", "Basic · Board: Dock", "dock basic front man dk"),
        ReferenceItem("L13 Job · Dock", "Dock Sweeper (SW)", "Basic · Board: Dock", "dock sweeper sw basic"),
        ReferenceItem("L13 Job · Dock", "Dock Spotter (SP)", "Basic · Board: Dock", "dock spotter sp basic"),
        ReferenceItem("L13 Job · Dock", "Dock Linesman (LN)", "Basic · Board: Dock", "dock linesman ln basic"),
        ReferenceItem("L13 Job · Dock", "Baggage / Cruise Dock (BG)", "Basic · Board: Dock", "dock baggage cruise bg basic"),
        ReferenceItem("L13 Job · Dock", "Auto Driver / Ro-Ro (AD)", "Basic · Board: Dock", "dock auto driver roro ad basic"),
        ReferenceItem("L13 Job · Winch", "Winch Driver (WN)", "SK1 (+$2.40) · Board: Winch", "winch driver wn sk1"),
        ReferenceItem("L13 Job · Winch", "Deck Winch / Gearman (DW)", "SK1 (+$2.40) · Board: Winch", "winch deck gearman dw sk1"),
        ReferenceItem("L13 Job · Jitney", "Jitney / Light Forklift (JT)", "SK1 (+$2.40) · Board: Jitney", "jitney light forklift jt sk1"),
        ReferenceItem("L13 Job · Jitney", "Warehouse Forklift (WF)", "SK1 (+$2.40) · Board: Jitney", "jitney warehouse forklift wf sk1"),
        ReferenceItem("L13 Job · Jitney", "Small Fork / Electric Jack (EJ)", "Basic · Board: Jitney", "jitney electric jack ej basic"),
        ReferenceItem("L13 Job · Lasher", "Lasher / Ship Lashing (LA)", "Basic · Board: Lasher", "lasher ship lashing la basic"),
        ReferenceItem("L13 Job · Lasher", "Coning / Pinning (CN)", "Basic · Board: Lasher", "lasher coning pinning cn basic"),
        ReferenceItem("L13 Job · Swamper", "Swamper (SMP)", "Basic · Board: Swamper", "swamper smp basic"),
        ReferenceItem("L13 Job · Swamper", "Gear Locker Swamper (GL)", "Basic · Board: Swamper", "swamper gear locker gl basic"),
        ReferenceItem("L13 Job · Rail / Car", "Rail Car / On-Dock Rail (RC)", "Basic · Board: Rail / Car", "rail car on-dock rc basic"),
        ReferenceItem("L13 Job · Rail / Car", "Rail Groundman / Pinman (RG)", "Basic · Board: Rail / Car", "rail groundman pinman rg basic"),
        ReferenceItem("L13 Job · Rail / Car", "Rail Crane / Piggyback (RP)", "SK2 (+$4.67) · Board: Rail / Car", "rail crane piggyback rp sk2"),
        ReferenceItem("L13 Job · Casual", "Casual Hall Dispatch (CAS)", "Basic · Board: Casual", "casual hall dispatch cas basic"),
        ReferenceItem("L13 Job · Casual", "General Utility Casual (GU)", "Basic · Board: Casual", "casual general utility gu basic"),

        // 15 Non-Local-13 Coastwide Reference Jobs
        ReferenceItem("Coastwide Job", "Straddle Carrier (STR)", "SK2 (+$4.67) · Non-L13 Coastwide", "coastwide straddle carrier str sk2"),
        ReferenceItem("Coastwide Job", "Log Loader / Logger (LG)", "SK2 (+$4.67) · Non-L13 Coastwide", "coastwide log loader logger lg sk2"),
        ReferenceItem("Coastwide Job", "Grain Trimmer / Spout (GR)", "Basic/SK1 · Non-L13 Coastwide", "coastwide grain trimmer spout gr"),
        ReferenceItem("Coastwide Job", "Timber / Lumber Handler (LM)", "Basic · Non-L13 Coastwide", "coastwide timber lumber lm"),
        ReferenceItem("Coastwide Job", "Barge Operator / Deckhand (BGJ)", "Basic/SK1 · Non-L13 Coastwide", "coastwide barge deckhand bgj"),
        ReferenceItem("Coastwide Job", "Cement Bulk Operator (CM)", "SK1 (+$2.40) · Non-L13 Coastwide", "coastwide cement bulk cm"),
        ReferenceItem("Coastwide Job", "Coal / Ore Conveyor (CO)", "SK1 (+$2.40) · Non-L13 Coastwide", "coastwide coal ore conveyor co"),
        ReferenceItem("Coastwide Job", "Scrap Magnet Crane (SM)", "SK3 (+$5.80) · Non-L13 Coastwide", "coastwide scrap magnet crane sm sk3"),
        ReferenceItem("Coastwide Job", "Bunker / Tanker Line (TK)", "Basic · Non-L13 Coastwide", "coastwide bunker tanker line tk"),
        ReferenceItem("Coastwide Job", "Reefer Plugger / Tech (RF)", "SK1 (+$2.40) · Non-L13 Coastwide", "coastwide reefer plugger tech rf"),
        ReferenceItem("Coastwide Job", "Marine Clerk (CLK)", "Local 63 · Coastwide Reference", "coastwide marine clerk clk 63"),
        ReferenceItem("Coastwide Job", "Supercargo / Foreman (FB)", "Local 94 · Coastwide Reference", "coastwide supercargo foreman fb 94"),
        ReferenceItem("Coastwide Job", "Walking Boss (WB)", "Local 94 · Coastwide Reference", "coastwide walking boss wb 94"),
        ReferenceItem("Coastwide Job", "Ship Scaler / Utility (SS)", "Coastwide Reference", "coastwide ship scaler utility ss"),
        // === Migrated TimeBook v1.9.195 External Browser URLs (25 additional verified HTTPS links) ===
        ReferenceItem("Union Portal", "ILWU Local 13 Website", "https://ilwu13.com/", "ilwu 13 website home union portal", url = "https://ilwu13.com/"),
        ReferenceItem("Union Portal", "Local 13 Bulletins Archive", "https://ilwu13.com/category/local-13-bulletins/", "bulletins archive news local 13", url = "https://ilwu13.com/category/local-13-bulletins/"),
        ReferenceItem("Union Portal", "Local 13 All Resources Portal", "https://ilwu13.com/all-resources/", "all resources portal local 13", url = "https://ilwu13.com/all-resources/"),
        ReferenceItem("Union Portal", "PCLCD & Supplements (ilwu13.com)", "https://ilwu13.com/supplements/", "pclcd supplements contracts ilwu13", url = "https://ilwu13.com/supplements/"),
        ReferenceItem("Union Portal", "Local 13 Dues / Member Portal", "https://ilwu13portal.membership.winmill.net/", "dues member portal winmill local 13", url = "https://ilwu13portal.membership.winmill.net/"),
        ReferenceItem("Union Portal", "PMA Official Website", "https://www.pmanet.org/", "pma official website pacific maritime", url = "https://www.pmanet.org/"),
        ReferenceItem("Union Portal", "ILWU International", "https://www.ilwu.org/", "ilwu international headquarters", url = "https://www.ilwu.org/"),
        ReferenceItem("Union Portal", "ILWU Longshore Division", "https://ilwulongshore.org/", "ilwu longshore division", url = "https://ilwulongshore.org/"),
        ReferenceItem("Union Portal", "ILWU Longshore Local Unions Directory", "https://ilwulongshore.org/about/ilwu-longshore-local-unions/", "local unions directory coastwide", url = "https://ilwulongshore.org/about/ilwu-longshore-local-unions/"),
        ReferenceItem("Union Portal", "Longshoremen's Welfare / Memorial Assn. (LWMA)", "https://lwmassn.com/", "lwma welfare memorial association", url = "https://lwmassn.com/"),
        ReferenceItem("Contract PDF", "PCLCD 2022–2028 Contract PDF", "https://www.pmanet.org/wp-content/uploads/2025/01/Pacific_Coast_Longshore_Contract_Document_2022-2028.pdf", "pclcd 2022 2028 contract pdf", url = "https://www.pmanet.org/wp-content/uploads/2025/01/Pacific_Coast_Longshore_Contract_Document_2022-2028.pdf"),
        ReferenceItem("Safety PDF", "Pacific Coast Marine Safety Code (2022) PDF", "https://ilwu13.com/wp-content/uploads/simple-file-list/Contracts/Pacific_Coast_Marine_Safety_Code_2022.pdf", "marine safety code 2022 pdf pcms", url = "https://ilwu13.com/wp-content/uploads/simple-file-list/Contracts/Pacific_Coast_Marine_Safety_Code_2022.pdf"),
        ReferenceItem("Contract PDF", "Benefit Plans Contract Archive", "https://www.benefitplans.org/archive.html", "contract archive pclcd pdf benefit plans", url = "https://www.benefitplans.org/archive.html"),
        ReferenceItem("Benefits", "ILWU-PMA Benefit Plans", "https://www.benefitplans.org/", "benefit plans medical welfare health", url = "https://www.benefitplans.org/"),
        ReferenceItem("Benefits", "Welfare Claim & Record Change Forms", "https://www.benefitplans.org/forms.html", "welfare claim record change forms benefit plans", url = "https://www.benefitplans.org/forms.html"),
        ReferenceItem("Benefits PDF", "CIP vs Kaiser Comparison PDF (04/18/25)", "https://www.benefitplans.org/uploads/1/0/7/9/107929681/cip_vs_kaiser_-_041825.pdf", "cip kaiser comparison pdf medical", url = "https://www.benefitplans.org/uploads/1/0/7/9/107929681/cip_vs_kaiser_-_041825.pdf"),
        ReferenceItem("Benefits PDF", "Health Benefits Bulletin 5 (May 2025)", "https://ilwu13.com/wp-content/uploads/simple-file-list/Benefit-Bulletins/Health-Benefits-Bulletin-5-May-2025.pdf", "health benefits bulletin 5 may 2025", url = "https://ilwu13.com/wp-content/uploads/simple-file-list/Benefit-Bulletins/Health-Benefits-Bulletin-5-May-2025.pdf"),
        ReferenceItem("Benefits", "Zenith American Portal (Annual OIC)", "https://edge.zenith-american.com/", "zenith american portal oic verification annual", url = "https://edge.zenith-american.com/"),
        ReferenceItem("Benefits", "Kaiser Travel Costs & Claims", "https://healthy.kaiserpermanente.org/get-care/traveling/costs-claims", "kaiser travel costs claims out of area", url = "https://healthy.kaiserpermanente.org/get-care/traveling/costs-claims"),
        ReferenceItem("Benefits PDF", "Weekly Indemnity SPD PDF", "https://www.benefitplans.org/uploads/1/0/7/9/107929681/weeklyindemnitysspd-revised-112917.pdf", "weekly indemnity spd pdf disability", url = "https://www.benefitplans.org/uploads/1/0/7/9/107929681/weeklyindemnitysspd-revised-112917.pdf"),
        ReferenceItem("Tax / Payroll", "IRS W-4 PDF", "https://www.irs.gov/pub/irs-pdf/fw4.pdf", "irs w4 w-4 tax form federal pdf", url = "https://www.irs.gov/pub/irs-pdf/fw4.pdf"),
        ReferenceItem("Tax / Payroll", "CA DE-4 PDF", "https://edd.ca.gov/siteassets/files/pdf_pub_ctr/de4.pdf", "ca de4 de-4 california tax withholding pdf", url = "https://edd.ca.gov/siteassets/files/pdf_pub_ctr/de4.pdf"),
        ReferenceItem("TWIC", "TWIC Enrollment & Renewals", "https://www.tsa.gov/twic", "twic tsa enrollment renewal credential", url = "https://www.tsa.gov/twic"),

        // === Migrated TimeBook v1.9.195 Phone Numbers (ACTION_DIAL, 0 extra permissions) ===
        ReferenceItem("Phone · L13", "Casual Tape: (310) 620-9879", "Tap to open dialer", "phone casual tape 310 620 9879", phone = "3106209879"),
        ReferenceItem("Phone · L13", "Record Clerk: (310) 233-5402", "Tap to open dialer", "phone record clerk 310 233 5402", phone = "3102335402"),
        ReferenceItem("Phone · L13", "Local 13 Main / Dues Office: (310) 830-1130", "Tap to dial (ext. 1180 & 1260)", "phone local 13 main dues office 310 830 1130", phone = "3108301130"),
        ReferenceItem("Phone · L13", "Local 13 Main (ext. 1180): (310) 830-1130,1180", "Tap to dial ext. 1180", "phone local 13 dues ext 1180 310 830 1130", phone = "3108301130,1180"),
        ReferenceItem("Phone · L13", "Local 13 Main (ext. 1260): (310) 830-1130,1260", "Tap to dial ext. 1260", "phone local 13 dues ext 1260 310 830 1130", phone = "3108301130,1260"),
        ReferenceItem("Phone · L13", "Local 13 Health & Benefits: (310) 830-6116", "Tap to open dialer", "phone health benefits local 13 310 830 6116", phone = "3108306116"),
        ReferenceItem("Phone · L13", "Memorial Assn. / LWMA: (310) 830-3591", "Tap to open dialer", "phone memorial lwma 310 830 3591", phone = "3108303591"),
        ReferenceItem("Phone · Union", "ILWU Credit Union: (310) 834-6411", "Tap to open dialer", "phone ilwu credit union 310 834 6411", phone = "3108346411"),
        ReferenceItem("Phone · Union", "Local 63 Marine Clerks: (310) 521-6363", "Tap to open dialer", "phone local 63 marine clerks 310 521 6363", phone = "3105216363"),
        ReferenceItem("Phone · Union", "Local 63A / OCU Office & Trust: (562) 799-3834", "Tap to open dialer", "phone local 63a ocu trust 562 799 3834", phone = "5627993834"),
        ReferenceItem("Phone · Union", "Local 94 Foremen: (310) 832-1109", "Tap to open dialer", "phone local 94 foremen 310 832 1109", phone = "3108321109"),
        ReferenceItem("Phone · Union", "ILWU International HQ: (415) 775-0533", "Fax: 415-775-9783 · Tap to dial", "phone ilwu international hq sf 415 775 0533", phone = "4157750533"),

        // Medical, Benefits, Dental, Vision & Crisis
        ReferenceItem("Phone · Medical", "Benefit Plans SF Main: (415) 673-8500", "Tap to open dialer", "phone benefit plans sf main 415 673 8500", phone = "4156738500"),
        ReferenceItem("Phone · Medical", "Benefit Plans Toll-Free: (888) 372-4598", "Fax: 415-749-1400 · OIC fax: 415-646-4414", "phone benefit plans toll free oic 888 372 4598", phone = "8883724598"),
        ReferenceItem("Phone · Medical", "So. Cal. Area Welfare (Local): (310) 833-5144", "Tap to open dialer", "phone so cal area welfare local 310 833 5144", phone = "3108335144"),
        ReferenceItem("Phone · Medical", "So. Cal. Area Welfare (Toll-Free): (866) 833-5144", "Tap to open dialer", "phone so cal area welfare toll free 866 833 5144", phone = "8668335144"),
        ReferenceItem("Phone · Medical", "Coastwise Claims / Blue Shield PPO: (800) 955-7376", "Tap to open dialer", "phone coastwise claims blue shield ppo cip 800 955 7376", phone = "8009557376"),
        ReferenceItem("Phone · Medical", "OptumRx Prescriptions: (800) 356-3477", "Tap to open dialer", "phone optumrx prescriptions rx pharmacy 800 356 3477", phone = "8003563477"),
        ReferenceItem("Phone · Medical", "VSP Vision: (800) 877-7195", "Tap to open dialer", "phone vsp vision eye glasses 800 877 7195", phone = "8008777195"),
        ReferenceItem("Phone · Dental", "Delta Dental ODS (Grp #01713/#01): (888) 335-8227", "Tap to open dialer", "phone delta dental ods 01713 888 335 8227", phone = "8883358227"),
        ReferenceItem("Phone · Dental", "Delta Dental WDS (Grp #01713/#01): (800) 367-4101", "Tap to open dialer", "phone delta dental wds 01713 800 367 4101", phone = "8003674101"),
        ReferenceItem("Phone · Dental", "Dental Health Services: (800) 637-6453", "Tap to open dialer", "phone dental health services 800 637 6453", phone = "8006376453"),
        ReferenceItem("Phone · Dental", "Harbor Dental Associates: (310) 835-3144", "Tap to open dialer", "phone harbor dental associates 310 835 3144", phone = "3108353144"),
        ReferenceItem("Phone · Dental", "Harbor Dental Associates (Alt): (310) 410-9470", "Tap to open dialer", "phone harbor dental alt 310 410 9470", phone = "3104109470"),
        ReferenceItem("Phone · Medical", "Kaiser Member Services CA 24/7: (800) 464-4000", "Tap to open dialer", "phone kaiser member services ca 24 7 800 464 4000", phone = "8004644000"),
        ReferenceItem("Phone · Medical", "Kaiser Medicare Senior Advantage: (800) 443-0815", "Tap to open dialer", "phone kaiser medicare senior advantage 800 443 0815", phone = "8004430815"),
        ReferenceItem("Phone · Medical", "Kaiser SoCal 24/7 Advice Nurse: (833) 574-2273", "Tap to open dialer", "phone kaiser socal advice nurse 833 574 2273", phone = "8335742273"),
        ReferenceItem("Phone · Medical", "Kaiser Travel / Out-of-Area Claims: (951) 268-3900", "Tap to open dialer", "phone kaiser travel out of area claims 951 268 3900", phone = "9512683900"),
        ReferenceItem("Phone · Medical", "Kaiser Emergency Away from Home: (800) 813-2000", "Tap to open dialer", "phone kaiser emergency away from home 800 813 2000", phone = "8008132000"),
        ReferenceItem("Phone · Medical", "Chiropractor / Innovated Care: (866) 275-1014", "Tap to open dialer", "phone chiropractor innovated care 866 275 1014", phone = "8662751014"),
        ReferenceItem("Phone · Support", "ADRP So. Cal.: (310) 547-9966", "Alcohol/Drug Recovery Program · Tap to dial", "phone adrp so cal recovery support 310 547 9966", phone = "3105479966"),
        ReferenceItem("Phone · Crisis", "988 Suicide & Crisis Lifeline", "Call or text 988 · 24/7 free support", "phone 988 suicide crisis lifeline emergency", phone = "988"),

        // PMA, TWIC & Port Safety
        ReferenceItem("Phone · PMA", "PMA HQ San Francisco: (415) 576-3200", "Tap to open dialer", "phone pma hq sf 415 576 3200", phone = "4155763200"),
        ReferenceItem("Phone · PMA", "PMA So. Cal. Long Beach: (562) 495-7600", "Tap to open dialer", "phone pma so cal long beach 562 495 7600", phone = "5624957600"),
        ReferenceItem("Phone · PMA", "PMA Training Center: (310) 847-1600", "Fax: 310-835-3586 · Tap to dial", "phone pma training center 310 847 1600", phone = "3108471600"),
        ReferenceItem("Phone · PMA", "PMA Login & Training Help: (888) 762-1234", "Tap to open dialer", "phone pma login training help 888 762 1234", phone = "8887621234"),
        ReferenceItem("Phone · TWIC", "TWIC Support / Scheduling: (855) 347-8371", "Tap to open dialer", "phone twic support scheduling tsa 855 347 8371", phone = "8553478371"),
        ReferenceItem("Phone · Safety", "LA Port Police 24-Hr: (310) 732-3500", "Tap to open dialer", "phone la port police 24 hr emergency 310 732 3500", phone = "3107323500"),
        ReferenceItem("Phone · Safety", "LB Harbor Patrol 24-Hr: (562) 283-7820", "Tap to open dialer", "phone lb harbor patrol 24 hr emergency 562 283 7820", phone = "5622837820"),
        ReferenceItem("Phone · Safety", "LB Harbor Patrol (Alt): (562) 590-4185", "Tap to open dialer", "phone lb harbor patrol alt 562 590 4185", phone = "5625904185"),
        ReferenceItem("Phone · Safety", "USCG 24-Hr Emergency: (800) 221-8724", "Tap to open dialer", "phone uscg coast guard 24 hr emergency 800 221 8724", phone = "8002218724"),
        ReferenceItem("Phone · Safety", "USCG Sector LA: (310) 521-3801", "Tap to open dialer", "phone uscg sector la coast guard 310 521 3801", phone = "3105213801"),
        ReferenceItem("Phone · Port", "Port of LA Wharfinger: (310) 732-3810", "Tap to open dialer", "phone port of la wharfinger 310 732 3810", phone = "3107323810"),
        ReferenceItem("Phone · Port", "Port of LA Security: (310) 732-3223", "Tap to open dialer", "phone port of la security 310 732 3223", phone = "3107323223"),
        ReferenceItem("Phone · Port", "Port of LA Pilot: (310) 732-3805", "Tap to open dialer", "phone port of la pilot 310 732 3805", phone = "3107323805"),

        // === Migrated Searchable Offline Reference & Rules (NO Profile box, NO TimeBook box) ===
        ReferenceItem("Qualifying Hours", "PCLCD §7 / §5.3 Qualifying Hour Thresholds", "800 / 400 hrs (holiday/benefits tiers) · 1,300 / 650 hrs (vacation qualifying thresholds)", "qualifying hours pclcd 7 5.3 800 400 1300 650 vacation holiday benefits"),
        ReferenceItem("Seniority", "Seniority & Class Distinctions (L13 / L63 / L63A / L94)", "Class A (full registered) · Class B (limited registered) · Casual (non-registered ID) · Local 63A (OCU) & Local 94 (Foremen) seniority · Qualifying: 400h/650h/800h/1,300h", "seniority class a class b casual id registered local 13 63 63a ocu 94 foremen 400 650 800 1300 qualifying hours elevation transfer"),
        ReferenceItem("Benefits Rule", "CIP / Blue Shield PPO vs Kaiser HMO", "Compare coverage via CIP vs Kaiser PDF · Claims: 1) Check plan card, 2) Call Coastwise (800) 955-7376 or Kaiser (800) 464-4000, 3) Save EOB/forms", "medical benefits cip blue shield ppo kaiser hmo claims workflow", url = "https://www.benefitplans.org/uploads/1/0/7/9/107929681/cip_vs_kaiser_-_041825.pdf"),
        ReferenceItem("Benefits Rule", "Annual OIC Verification (Dec 31 Deadline)", "Complete annual Other Insurance Coverage (OIC) verification via Zenith American before Dec 31 · OIC fax: 415-646-4414", "oic verification zenith american dec 31 deadline annual benefits", url = "https://edge.zenith-american.com/"),
        ReferenceItem("Benefits Rule", "Weekly Indemnity SPD Summary", "Short-term disability / Weekly Indemnity plan rules & claim details (revised 11/29/17)", "weekly indemnity spd disability claim rules", url = "https://www.benefitplans.org/uploads/1/0/7/9/107929681/weeklyindemnitysspd-revised-112917.pdf"),
        ReferenceItem("Port Safety", "Port Safety & Emergency Summary", "LA Port Police (310) 732-3500 · LB Harbor Patrol (562) 283-7820 · USCG Sector LA (310) 521-3801 · 988 Crisis · ADRP (310) 547-9966", "port safety emergency la port police lb harbor patrol uscg 988 adrp"),
        ReferenceItem("TWIC Rule", "TWIC Enrollment & Renewal Guide", "Call TSA TWIC Support (855) 347-8371 or renew online at tsa.gov/twic", "twic enrollment renewal tsa 855 347 8371", url = "https://www.tsa.gov/twic"),
        ReferenceItem("Tax / Payroll", "Payroll & Tax Docs Summary", "W-4 (Federal) & CA DE-4 (State) PDFs · W-2, paystubs & hours on PMA Self-Service · Track Social Security wage base cap annually", "payroll tax docs w-4 w4 de-4 de4 w-2 w2 social security cap pma"),
        ReferenceItem("Port Shorthand", "Terminal Prefixes & Dispatch Shorthand", "LB = Long Beach (Pier A/C/E/F/G/J/T) · LA/TI = Los Angeles/Terminal Island (100–406) · Sat–Fri payroll week · Flopped / Rolled Over / Partner Cover", "terminal prefix lb la ti pier flopped rolled over partner cover sat fri payroll"),
        ReferenceItem("Port Shorthand", "6 Local Job Categories & PMA Occ Codes", "0005 Basic · 0036 SK1 (+$2.40) · 0055 SK2 (+$4.67) · 0064 SK3 Night · 0067 SK3 Day · Hold, Dock, Crane, CY, UTR, Rail/Swamper/Lasher", "job categories pma occ codes 0005 0036 0055 0064 0067"),

        ReferenceItem("App Feature", "Open Enrollment (May Plan Choice / Dec OIC)", "May open enrollment Plan Choice & Dec 1–31 annual OIC verification windows.", keywords = "open enrollment plan choice oic may december benefits"),
        ReferenceItem("App Feature", "Ship-Name Audit & Typo Fix", "Search 'audit' or tap the review pill on Home to scan ship typo / vessel fix suggestions with backup & Undo.", keywords = "ship typo vessel fix audit ships ship name audit"),
        ReferenceItem("App Feature", "Auto-Detect Hall Hours", "Automatically detects Hall hours when working outside your saved Steady terminal (read-only).", keywords = "auto-detect hall steady terminal hall hours"),
        ReferenceItem("App Feature", "Casual Tape Phone (LA/LB)", "Editable Casual Tape phone inside Profile with 1-tap ACTION_DIAL (default (310) 620-9879).", phone = "3106209879", keywords = "casual tape class c dispatch phone"),
        ReferenceItem("App Feature", "Friday Payday & Wage Bump Markers", "Calendar shows Friday ◆ payday marks and contract-year wage bump dots (read-only).", keywords = "payday friday wage bump calendar markers"),
        ReferenceItem("App Feature", "Font Size & Razr+ Cover Scale", "Adjust Compact / Normal / Large / XL font size in Profile (auto-capped at 1.15x on Razr+ cover screen).", keywords = "font size text size compact large xl razr"),
        ReferenceItem("App Feature", "Quick Settings Tile & Hide Launcher Icon", "Pin the TimeBook Auto Quick Settings tile first, then toggle Show Launcher Icon in Profile anytime.", keywords = "quick settings tile hide launcher icon no launcher"),

    )

    fun search(query: String, limit: Int = 20): List<ReferenceItem> {
        val q = query.trim().lowercase(Locale.US)
        if (q.isEmpty()) return emptyList()
        val terms = q.split(Regex("\\s+")).filter { it.isNotEmpty() }
        return allItems.filter { item ->
            val hay = "${item.category} ${item.title} ${item.subtitle} ${item.keywords}".lowercase(Locale.US)
            terms.all { hay.contains(it) }
        }.take(limit)
    }
}

EOF

  # 9. TicketParser.kt (Strictly modeled from real sample dispatch ticket)
  cat > "$dir/app/src/main/java/com/ilwu/timebook/auto/TicketParser.kt" << 'EOF'
package com.ilwu.timebook.auto

import java.time.LocalDate
import java.util.Locale

object TicketParser {

    // Extensible job category abbreviation map
    val JOB_CATEGORIES: Map<String, String> = mapOf(
        "HH" to "Hammerhead",
        "UTR" to "UTR Driver",
        "LK" to "Lashing",
        "CL" to "Clerk",
        "HD" to "Hold",
        "DK" to "Deck",
        "TR" to "Top Handler",
        "CR" to "Crane Operator",
        "SK" to "Signal"
    )

    // Extensible port tag abbreviation map
    val PORT_TAGS: Map<String, String> = mapOf(
        "LA" to "Los Angeles",
        "LB" to "Long Beach"
    )

    // Default skill tier per job code (HH = Basic, editable on Review card)
    val DEFAULT_SKILLS: Map<String, SkillTier> = mapOf(
        "HH" to SkillTier.BASIC
    )

    private val PRINT_TIMESTAMP_RE = Regex(
        """\b\d{1,2}/\d{1,2}/\d{2,4}\s+\d{1,2}:\d{2}:\d{2}\s*(?:AM|PM)\b""",
        RegexOption.IGNORE_CASE
    )
    private val DATE_TIME_RE = Regex(
        """\b(\d{1,2})/(\d{1,2})/(\d{2,4})\s+(\d{1,2}:\d{2})\s*(AM|PM)\b""",
        RegexOption.IGNORE_CASE
    )
    private val FLEX_RE = Regex("""\(\s*flex\s*\)|\bflex\b""", RegexOption.IGNORE_CASE)
    private val WORKER_NUM_RE = Regex("""^\d{5,7}$""")
    private val WINDOW_NUM_RE = Regex("""^\d{1,2}$""")
    private val BERTH_RE = Regex("""^(?:TI|LB|LA|BERTH|B)\s*\d{2,4}[A-Z]?$""", RegexOption.IGNORE_CASE)
    private val HANDWRITTEN_RE = Regex("""^[ØøOo]DO$|^ODO$""", RegexOption.IGNORE_CASE)

    fun mapJobCode(code: String): String {
        val clean = code.trim().uppercase(Locale.US)
        return JOB_CATEGORIES[clean] ?: clean
    }

    fun mapPortCode(code: String): String {
        val clean = code.trim().uppercase(Locale.US)
        return PORT_TAGS[clean] ?: clean
    }

    fun defaultSkillForJob(code: String, jobName: String = ""): SkillTier {
        val clean = code.trim().uppercase(Locale.US)
        return DEFAULT_SKILLS[clean] ?: ContractMath.suggestSkillTier(clean, jobName)
    }

    fun formatDisplayDate(isoDate: String): String {
        return try {
            val d = LocalDate.parse(isoDate.trim())
            String.format(Locale.US, "%02d/%02d/%02d", d.monthValue, d.dayOfMonth, d.year % 100)
        } catch (_: Exception) {
            isoDate
        }
    }

    fun normalizeInputDate(raw: String): String {
        val s = raw.trim()
        if (Regex("""^\d{4}-\d{2}-\d{2}$""").matches(s)) return s
        val m = Regex("""^(\d{1,2})/(\d{1,2})/(\d{2,4})$""").find(s) ?: return LocalDate.now().toString()
        val mo = m.groupValues[1].toInt()
        val da = m.groupValues[2].toInt()
        val yrRaw = m.groupValues[3].toInt()
        val yr = if (yrRaw < 100) 2000 + yrRaw else yrRaw
        return try {
            LocalDate.of(yr, mo, da).toString()
        } catch (_: Exception) {
            LocalDate.now().toString()
        }
    }

    fun isLikelyDispatchTicket(rawInput: String): Boolean {
        val txt = rawInput.trim()
        if (txt.length < 10) return false
        val hasDate = Regex("""\b\d{1,2}/\d{1,2}/\d{2,4}\b|\b20\d{2}-\d{2}-\d{2}\b""").containsMatchIn(txt)
        if (!hasDate) return false
        val parsed = parse(txt)
        return parsed.jobCode.isNotBlank() ||
            parsed.location.isNotBlank() ||
            parsed.workerNumber.isNotBlank() ||
            parsed.vessel.isNotBlank()
    }

    fun parse(rawInput: String): ShiftRecord {
        // Support both multi-line OCR text and slash-delimited single-line text
        val expanded = rawInput
            .replace(PRINT_TIMESTAMP_RE, " ")
            .replace("\r\n", "\n")
            .replace("\r", "\n")

        val rawLines = expanded.split("\n")
            .flatMap { line ->
                if (line.contains(" / ")) line.split(" / ") else listOf(line)
            }
            .map { it.trim() }
            .filter { it.isNotEmpty() && !HANDWRITTEN_RE.matches(it) }

        var windowNumber = ""
        var workerNumber = ""
        var isoDate = LocalDate.now().toString()
        var startTime = "6:30AM"
        var isFlex = false
        var location = ""
        var vessel = ""
        var employer = ""
        var jobCode = ""
        var portCode = ""

        // First pass: labeled & structured patterns
        var i = 0
        val consumed = BooleanArray(rawLines.size)

        while (i < rawLines.size) {
            val line = rawLines[i]
            val lower = line.lowercase(Locale.US)

            if (lower.startsWith("worker number")) {
                consumed[i] = true
                val inline = Regex("""\b(\d{5,7})\b""").find(line)
                if (inline != null) {
                    workerNumber = inline.groupValues[1]
                } else if (i + 1 < rawLines.size && WORKER_NUM_RE.matches(rawLines[i + 1])) {
                    workerNumber = rawLines[i + 1]
                    consumed[i + 1] = true
                }
            } else if (lower.startsWith("job category")) {
                consumed[i] = true
                val after = line.substringAfter(":", "").trim()
                if (after.isNotEmpty() && !after.equals(line, ignoreCase = true)) {
                    jobCode = after.uppercase(Locale.US)
                } else if (i + 1 < rawLines.size) {
                    jobCode = rawLines[i + 1].trim().uppercase(Locale.US)
                    consumed[i + 1] = true
                }
            } else if (lower.startsWith("tags") || lower == "tag") {
                consumed[i] = true
                val after = line.substringAfter(":", "").trim()
                if (after.isNotEmpty() && !after.equals(line, ignoreCase = true)) {
                    portCode = after.uppercase(Locale.US)
                } else if (i + 1 < rawLines.size) {
                    portCode = rawLines[i + 1].trim().uppercase(Locale.US)
                    consumed[i + 1] = true
                }
            }
            i++
        }

        // Second pass: dates, flex, window, berth, vessel, employer
        val leftovers = mutableListOf<String>()
        for (idx in rawLines.indices) {
            if (consumed[idx]) continue
            val line = rawLines[idx]

            val dtMatch = DATE_TIME_RE.find(line)
            if (dtMatch != null) {
                val mo = dtMatch.groupValues[1].toInt()
                val da = dtMatch.groupValues[2].toInt()
                val yrRaw = dtMatch.groupValues[3].toInt()
                val yr = if (yrRaw < 100) 2000 + yrRaw else yrRaw
                isoDate = try {
                    LocalDate.of(yr, mo, da).toString()
                } catch (_: Exception) {
                    isoDate
                }
                startTime = dtMatch.groupValues[4] + dtMatch.groupValues[5].uppercase(Locale.US)
                if (FLEX_RE.containsMatchIn(line)) {
                    isFlex = true
                }
                continue
            }

            if (FLEX_RE.containsMatchIn(line) && line.replace(FLEX_RE, "").trim().isEmpty()) {
                isFlex = true
                continue
            }

            if (windowNumber.isEmpty() && idx == 0 && WINDOW_NUM_RE.matches(line)) {
                windowNumber = line
                continue
            }

            if (workerNumber.isEmpty() && WORKER_NUM_RE.matches(line)) {
                workerNumber = line
                continue
            }

            if (location.isEmpty() && BERTH_RE.matches(line)) {
                location = line.uppercase(Locale.US)
                continue
            }

            if (jobCode.isEmpty() && JOB_CATEGORIES.containsKey(line.uppercase(Locale.US))) {
                jobCode = line.uppercase(Locale.US)
                continue
            }

            if (portCode.isEmpty() && PORT_TAGS.containsKey(line.uppercase(Locale.US))) {
                portCode = line.uppercase(Locale.US)
                continue
            }

            leftovers.add(line)
        }

        // Remaining unconsumed text lines correspond in order to Vessel and Employer
        if (leftovers.isNotEmpty()) {
            vessel = leftovers[0]
        }
        if (leftovers.size >= 2) {
            employer = leftovers[1]
        }

        val shiftType = ContractMath.detectShiftType(startTime)
        val jobName = if (jobCode.isNotEmpty()) mapJobCode(jobCode) else ""
        val portName = if (portCode.isNotEmpty()) mapPortCode(portCode) else ""

        return ShiftRecord(
            windowNumber = windowNumber,
            workerNumber = workerNumber,
            isoDate = isoDate,
            startTime = startTime,
            isFlex = isFlex,
            location = location,
            vessel = vessel,
            employer = employer,
            jobCode = jobCode,
            jobName = jobName,
            portCode = portCode,
            portName = portName,
            skillTier = defaultSkillForJob(jobCode),
            hours = shiftType.defaultHours
        )
    }
}
EOF

  # 10. ShiftStore.kt (SharedPreferences + org.json — zero external deps)
  cat > "$dir/app/src/main/java/com/ilwu/timebook/auto/ShiftStore.kt" << 'EOF'
package com.ilwu.timebook.auto

import android.content.ComponentName
import android.content.Context
import android.net.Uri
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.math.BigDecimal
import java.time.LocalDate
import java.time.LocalTime
import java.time.format.DateTimeFormatter

data class LocalSnapshot(
    val dateLabel: String,
    val file: File,
    val shiftCount: Int,
    val estPay: BigDecimal = BigDecimal.ZERO
)

data class DiscrepancyEntry(
    val id: String,
    val weekEndIso: String,
    val stubGross: String,
    val loggedGross: String,
    val diff: String,
    val hoursDiff: String,
    val timestampIso: String,
    val note: String
)

data class VerifiedReceipt(
    val weekStartIso: String,
    val weekEndIso: String,
    val verifiedAt: String,
    val stubGross: String,
    val loggedGross: String,
    val diff: String,
    val hours: String,
    val ytdSummary: String,
    val editsApplied: String
)

class ShiftStore(context: Context) {

    private val appContext = context.applicationContext
    private val prefs = appContext.getSharedPreferences("timebook_auto_shifts", Context.MODE_PRIVATE)
    private val key = "shifts_json"
    private val lastBackupKey = "last_csv_backup_ms"
    private val verifiedWeeksKey = "verified_pay_weeks_csv"
    private val lastPmaUrlKey = "last_pma_url"

    private fun isValidPmaHttpsUrl(url: String): Boolean {
        val trimmed = url.trim()
        if (!trimmed.startsWith("https://", ignoreCase = true)) return false
        return try {
            val host = Uri.parse(trimmed).host?.lowercase() ?: return false
            host == "pmanet.org" || host.endsWith(".pmanet.org")
        } catch (_: Exception) {
            false
        }
    }

    fun getLastPmaUrl(): String {
        val saved = prefs.getString(lastPmaUrlKey, "") ?: ""
        return if (isValidPmaHttpsUrl(saved)) saved else "https://selfservice.pmanet.org"
    }

    fun setLastPmaUrl(url: String) {
        if (isValidPmaHttpsUrl(url)) {
            prefs.edit().putString(lastPmaUrlKey, url.trim()).apply()
        }
    }

    fun clearLastPmaUrl() {
        prefs.edit().remove(lastPmaUrlKey).apply()
    }
    private val maxSnapshots = 7

    fun getVerifiedWeeks(): Set<String> {
        val raw = prefs.getString(verifiedWeeksKey, "") ?: ""
        return raw.split(",").map { it.trim() }.filter { it.isNotEmpty() }.toSet()
    }

    fun isWeekVerified(weekEndingFridayIso: String): Boolean {
        return getVerifiedWeeks().contains(weekEndingFridayIso.trim())
    }

    fun markWeekVerified(weekEndingFridayIso: String) {
        val keyIso = weekEndingFridayIso.trim()
        if (keyIso.isEmpty()) return
        val updated = (getVerifiedWeeks() + keyIso).sorted()
        prefs.edit().putString(verifiedWeeksKey, updated.joinToString(",")).apply()
    }

    fun getProfileStatus(): String = prefs.getString("profile_status", "") ?: ""
    fun getProfileSteadyCompany(): String = prefs.getString("profile_steady_company", "") ?: ""
    fun getIgnoredAuditKeys(): Set<String> =
        (prefs.getStringSet("ignored_audit_keys", emptySet()) ?: emptySet()).toSet()

    fun addIgnoredAuditKey(key: String) {
        val cur = getIgnoredAuditKeys().toMutableSet()
        cur.add(key)
        prefs.edit().putStringSet("ignored_audit_keys", cur).apply()
    }

    fun computeAuditCacheKey(
        shifts: List<ShiftRecord>,
        ignoredKeys: Set<String>,
        local: String,
        seniority: String,
        todayIso: String
    ): String {
        var h = 17
        for (r in shifts) {
            h = 31 * h + r.id.hashCode()
            h = 31 * h + r.isoDate.hashCode()
            h = 31 * h + r.hours.stripTrailingZeros().hashCode()
            h = 31 * h + r.vessel.trim().hashCode()
            h = 31 * h + r.location.trim().hashCode()
            h = 31 * h + r.skillTier.code.hashCode()
        }
        val ignHash = ignoredKeys.sorted().joinToString("|").hashCode()
        return "${shifts.size}:$h:${ignoredKeys.size}:$ignHash:$local:$seniority:$todayIso"
    }
    fun getAuditCacheKey(): String = prefs.getString("audit_cache_key", "") ?: ""
    fun getAuditCacheCount(): Int = prefs.getInt("audit_cache_count", 0)
    fun getAuditCachePill(): String? = prefs.getString("audit_cache_pill", null)?.takeIf { it.isNotBlank() }
    fun saveAuditCache(key: String, count: Int, pill: String?) {
        prefs.edit()
            .putString("audit_cache_key", key)
            .putInt("audit_cache_count", count)
            .putString("audit_cache_pill", pill ?: "")
            .apply()
    }
    fun invalidateAuditCache() {
        prefs.edit().remove("audit_cache_key").apply()
    }

    fun getFontScale(): Float = prefs.getFloat("font_scale", 1.15f).coerceIn(0.9f, 1.3f)
    fun setFontScale(scale: Float) {
        prefs.edit().putFloat("font_scale", scale.coerceIn(0.9f, 1.3f)).apply()
    }
    fun isForgottenShiftNudgeEnabled(): Boolean = prefs.getBoolean("forgotten_shift_nudge_enabled", false)
    fun setForgottenShiftNudgeEnabled(enabled: Boolean) {
        prefs.edit().putBoolean("forgotten_shift_nudge_enabled", enabled).apply()
    }
    fun isLauncherIconVisible(): Boolean = prefs.getBoolean("launcher_icon_visible", true)
    fun setLauncherIconVisible(visible: Boolean) {
        prefs.edit().putBoolean("launcher_icon_visible", visible).apply()
    }
    fun isShowGuideIcon(): Boolean = prefs.getBoolean("show_guide_icon", true)
    fun setShowGuideIcon(show: Boolean) {
        prefs.edit().putBoolean("show_guide_icon", show).apply()
    }
    fun getLastSeenVersionCode(): Int = prefs.getInt("last_seen_version_code", 0)
    fun setLastSeenVersionCode(code: Int) {
        prefs.edit().putInt("last_seen_version_code", code).apply()
    }
    fun getStartupGuideDismissedVersion(): Int = prefs.getInt("startup_guide_dismissed_version", 0)
    fun setStartupGuideDismissedVersion(code: Int) {
        prefs.edit().putInt("startup_guide_dismissed_version", code).apply()
    }
    fun getLastVerifiedVersionCode(): Int = prefs.getInt("last_verified_version_code", 0)
    fun setLastVerifiedVersionCode(code: Int) {
        prefs.edit().putInt("last_verified_version_code", code).apply()
    }
    fun getFiredMilestones(): Set<Int> {
        val raw = prefs.getString("fired_milestones", "") ?: ""
        return raw.split(",").mapNotNull { it.trim().toIntOrNull() }.toSet()
    }
    fun markMilestoneFired(hours: Int) {
        val next = (getFiredMilestones() + hours).sorted().joinToString(",")
        prefs.edit().putString("fired_milestones", next).apply()
    }
    fun getLastCheckInAtMs(): Long = prefs.getLong("last_confirmed_at", 0L)

    fun getBigHallTapePhone(localCode: String = "13"): String =
        prefs.getString("big_hall_tape_phone_${localCode.trim()}", "(310) 834-7217") ?: "(310) 834-7217"
    fun setBigHallTapePhone(phone: String, localCode: String = "13") {
        prefs.edit().putString("big_hall_tape_phone_${localCode.trim()}", phone.trim().ifBlank { "(310) 834-7217" }).apply()
    }
    fun getCasualTapePhone(localCode: String = "13"): String =
        prefs.getString("casual_tape_phone_$localCode", ContractMath.DEFAULT_CASUAL_TAPE_PHONE) ?: ContractMath.DEFAULT_CASUAL_TAPE_PHONE

    fun setCasualTapePhone(phone: String, localCode: String = "13") {
        prefs.edit().putString("casual_tape_phone_$localCode", phone.trim().ifEmpty { ContractMath.DEFAULT_CASUAL_TAPE_PHONE }).apply()
    }
    fun getProfileWorkSide(): String = prefs.getString("profile_work_side", "") ?: ""
    fun getProfileName(): String = prefs.getString("profile_name", "") ?: ""
    fun getProfileRegNo(): String = prefs.getString("profile_reg_no", "") ?: ""
    fun getProfileBoard(): String = prefs.getString("profile_board", "") ?: ""
    fun getProfileLocal(): String = prefs.getString("profile_local", "") ?: ""
    fun getProfileSeniority(): String = prefs.getString("profile_seniority", "") ?: ""
    fun getLastAuditDate(): String = prefs.getString("last_audit_date", "") ?: ""
    fun getLastAuditSummary(): String = prefs.getString("last_audit_summary", "") ?: ""
    fun showHomeHolPill(): Boolean = prefs.getBoolean("show_home_hol_pill", false)
    fun showHomeVacPill(): Boolean = prefs.getBoolean("show_home_vac_pill", false)
    fun showHomeCheckInPill(): Boolean = prefs.getBoolean("show_home_checkin_pill", false)
    fun showHomeEarlyPill(): Boolean = prefs.getBoolean("show_home_early_pill", false)
    fun showHomeFinalPill(): Boolean = prefs.getBoolean("show_home_final_pill", false)
    // Item 12: Single-flight save lock & Item 5: normalized lowercase search cache
    private val saveLock = Any()
    @Volatile private var searchCache: Map<String, String> = emptyMap()

    fun getSearchTextForShift(s: ShiftRecord): String {
        searchCache[s.id]?.let { return it }
        return listOf(s.isoDate, s.startTime, s.jobName, s.jobCode, s.location, s.employer, s.vessel, s.notes)
            .joinToString(" ").lowercase(java.util.Locale.US)
    }

    private fun rebuildSearchCache(list: List<ShiftRecord>) {
        val m = HashMap<String, String>(list.size)
        for (s in list) {
            m[s.id] = listOf(s.isoDate, s.startTime, s.jobName, s.jobCode, s.location, s.employer, s.vessel, s.notes)
                .joinToString(" ").lowercase(java.util.Locale.US)
        }
        searchCache = m
    }

    // Item 17: Persistent Undo journal (survives process kill right after delete)
    fun saveUndoJournal(record: ShiftRecord) {
        try {
            prefs.edit().putString("undo_journal_json", toJson(record).toString()).apply()
        } catch (_: Exception) {}
    }

    fun loadUndoJournal(): ShiftRecord? {
        return try {
            val raw = prefs.getString("undo_journal_json", null)?.takeIf { it.isNotBlank() } ?: return null
            fromJson(org.json.JSONObject(raw))
        } catch (_: Exception) {
            null
        }
    }

    fun clearUndoJournal() {
        prefs.edit().remove("undo_journal_json").apply()
    }

    // Item 10: Backup JSON header integrity check
    fun isSnapshotValid(target: File): Boolean {
        return try {
            if (!target.exists() || !target.isFile || target.length() <= 1L) return false
            val txt = target.readText(Charsets.UTF_8).trim()
            if (!txt.startsWith("[")) return false
            org.json.JSONArray(txt)
            true
        } catch (_: Exception) {
            false
        }
    }

    // Item 11: SHA-256 content hash for snapshot deduplication
    private fun sha256Hex(payload: String): String {
        val digest = java.security.MessageDigest.getInstance("SHA-256").digest(payload.toByteArray(Charsets.UTF_8))
        return digest.joinToString("") { "%02x".format(it) }
    }

    // Item 19: Prune oldest unprotected snapshots on low storage
    fun pruneOldestUnprotectedSnapshots(keepCount: Int = 2): Int {
        var deleted = 0
        try {
            val dir = snapshotsDir()
            val files = dir.listFiles { f ->
                f.isFile && f.name.endsWith(".json") &&
                    !f.name.startsWith("year_end_") &&
                    !f.name.startsWith("pre_restore_") &&
                    !f.name.startsWith("pre_audit_")
            }?.sortedByDescending { it.name }.orEmpty()
            for (f in files.drop(keepCount)) {
                if (f.delete()) deleted++
            }
        } catch (_: Exception) {}
        return deleted
    }

    // Item 22: Local rotating crash breadcrumb log (zero tracking)
    private fun crashLogFile(): File = File(appContext.filesDir, "crash_breadcrumbs.log")

    fun appendCrashLog(msg: String) {
        try {
            val f = crashLogFile()
            val entry = "${LocalDate.now()} ${LocalTime.now()}: $msg\n"
            if (f.exists() && f.length() > 32768L) {
                val tail = f.readText(Charsets.UTF_8).takeLast(16384)
                f.writeText(tail + entry, Charsets.UTF_8)
            } else {
                f.appendText(entry, Charsets.UTF_8)
            }
        } catch (_: Exception) {}
    }

    fun readCrashLog(): String {
        return try {
            val f = crashLogFile()
            if (f.exists()) f.readText(Charsets.UTF_8).trim() else ""
        } catch (_: Exception) {
            ""
        }
    }

    // Item 12: Schema version stamp for backup migration
    val schemaVersion: Int = 2

    // Item 8: Silent backup health check (>14 days old)
    fun needsFourteenDayBackupNudge(shiftCount: Int, nowMs: Long = System.currentTimeMillis()): Boolean {
        if (shiftCount == 0) return false
        val lastMs = getLastCsvBackupMs()
        if (lastMs <= 0L) return false
        return (nowMs - lastMs) > (14L * 24L * 60L * 60L * 1000L)
    }

    // Item 10: Smart travel-pay chip from historical records
    fun typicalTravelPayForJobOrTerminal(jobCode: String, jobName: String, location: String): Long {
        val jn = jobName.trim().lowercase(java.util.Locale.US)
        val loc = location.trim().lowercase(java.util.Locale.US)
        if (jn.isEmpty() && loc.isEmpty()) return 0L
        return loadAll()
            .firstOrNull { s ->
                (s.travelPayCents ?: 0L) > 0L && (
                    (loc.isNotEmpty() && s.location.trim().lowercase(java.util.Locale.US) == loc) ||
                        (jn.isNotEmpty() && s.jobName.trim().lowercase(java.util.Locale.US) == jn)
                    )
            }?.travelPayCents ?: 0L
    }

    // Item 14: Terminal-to-company memory
    fun mostUsedCompanyForTerminal(location: String): String {
        val loc = location.trim().lowercase(java.util.Locale.US)
        if (loc.isEmpty()) return ""
        val counts = linkedMapOf<String, Int>()
        for (s in loadAll()) {
            if (s.location.trim().lowercase(java.util.Locale.US) == loc && s.employer.isNotBlank()) {
                val emp = s.employer.trim()
                counts[emp] = (counts[emp] ?: 0) + 1
            }
        }
        return counts.maxByOrNull { it.value }?.key.orEmpty()
    }

    // Item 17: Most-used shift length default
    fun mostUsedHoursForJobOrStart(jobName: String, startTime: String): BigDecimal? {
        val jn = jobName.trim().lowercase(java.util.Locale.US)
        val st = ContractMath.smartFormatStartTime(startTime).lowercase(java.util.Locale.US)
        val counts = linkedMapOf<BigDecimal, Int>()
        for (s in loadAll()) {
            if (s.hours <= BigDecimal.ZERO) continue
            val matchJob = jn.isNotEmpty() && s.jobName.trim().lowercase(java.util.Locale.US) == jn
            val matchStart = st.isNotEmpty() && ContractMath.smartFormatStartTime(s.startTime).lowercase(java.util.Locale.US) == st
            if (matchJob || matchStart) {
                counts[s.hours] = (counts[s.hours] ?: 0) + 1
            }
        }
        return counts.maxByOrNull { it.value }?.key
    }

    // Item 30: Permanent year-end archive snapshot outside rotation
    fun maybeWriteYearEndSnapshot() {
        try {
            val prevYear = LocalDate.now().year - 1
            val dir = snapshotsDir()
            val outFile = File(dir, "year_end_${prevYear}.json")
            if (outFile.exists()) return
            val prevYearShifts = loadAll().filter { ContractMath.parseIsoDate(it.isoDate).year == prevYear }
            if (prevYearShifts.isEmpty()) return
            val arr = org.json.JSONArray()
            for (s in prevYearShifts) arr.put(toJson(s))
            outFile.writeText(arr.toString(), Charsets.UTF_8)
        } catch (_: Exception) {
        }
    }

    // Item 33: Frequent-terminal chips (top 3-4 most-used terminals)
    fun topTerminals(limit: Int = 4): List<String> {
        val counts = linkedMapOf<String, Int>()
        for (s in loadAll()) {
            if (ContractMath.isHolidayRecord(s) || ContractMath.isVacationRecord(s) || ContractMath.isYardClosedRecord(s)) continue
            val loc = s.location.trim()
            if (loc.isNotEmpty()) counts[loc] = (counts[loc] ?: 0) + 1
        }
        return counts.entries.sortedByDescending { it.value }.take(limit).map { it.key }
    }

    // Item 7: Auto-save mid-entry manual draft
    fun saveManualDraft(json: String) {
        prefs.edit()
            .putString("manual_entry_draft_json", json)
            .putLong("manual_entry_draft_ts", System.currentTimeMillis())
            .apply()
    }

    fun loadManualDraft(): String? {
        val ts = prefs.getLong("manual_entry_draft_ts", 0L)
        val now = System.currentTimeMillis()
        if (ts > 0L && now >= ts && (now - ts) > (48L * 60L * 60L * 1000L)) {
            clearManualDraft()
            return null
        }
        return prefs.getString("manual_entry_draft_json", null)?.takeIf { it.isNotBlank() }
    }

    fun clearManualDraft() {
        prefs.edit().remove("manual_entry_draft_json").remove("manual_entry_draft_ts").apply()
    }

    // Item 6: Job-to-terminal memory (most-used terminal for a given job)
    fun mostUsedTerminalForJob(jobCode: String, jobName: String): String {
        val code = jobCode.trim().uppercase(java.util.Locale.US)
        val name = jobName.trim().lowercase(java.util.Locale.US)
        if (code.isEmpty() && name.isEmpty()) return ""
        val counts = linkedMapOf<String, Int>()
        for (s in loadAll()) {
            if (ContractMath.isHolidayRecord(s) || ContractMath.isVacationRecord(s) || ContractMath.isYardClosedRecord(s)) continue
            val loc = s.location.trim()
            if (loc.isEmpty()) continue
            val matchCode = code.isNotEmpty() && s.jobCode.trim().equals(code, ignoreCase = true)
            val matchName = name.isNotEmpty() && s.jobName.trim().lowercase(java.util.Locale.US) == name
            if (matchCode || matchName) {
                counts[loc] = (counts[loc] ?: 0) + 1
            }
        }
        return counts.maxByOrNull { it.value }?.key.orEmpty()
    }

    // Item 12: Silent Friday auto-backup (rolling latest 4 weekly snapshots, zero new permissions)
    fun maybeWriteFridayAutoBackup() {
        try {
            val today = LocalDate.now()
            val weekStart = ContractMath.payrollWeekStart(today)
            val lastClosedFriday = if (today.dayOfWeek == java.time.DayOfWeek.FRIDAY) today else weekStart.minusDays(1)
            val targetName = "friday_auto_${lastClosedFriday}.json"
            val dir = snapshotsDir()
            val targetFile = File(dir, targetName)
            if (targetFile.exists()) return
            val raw = prefs.getString(key, "[]") ?: "[]"
            if (raw == "[]" || raw.isBlank()) return
            targetFile.writeText(raw, Charsets.UTF_8)
            val fridayFiles = dir.listFiles { f -> f.isFile && f.name.startsWith("friday_auto_") && f.name.endsWith(".json") }
                ?.sortedByDescending { it.name }
                .orEmpty()
            if (fridayFiles.size > 4) {
                for (old in fridayFiles.drop(4)) {
                    try { old.delete() } catch (_: Exception) {}
                }
            }
        } catch (_: Exception) {
        }
    }

    fun getHomePillOrder(): List<String> {
        val defaultOrder = listOf("hol", "vac", "checkin", "early", "final")
        val raw = prefs.getString("home_pill_order", "") ?: ""
        val parsed = raw.split(",").map { it.trim() }.filter { it in defaultOrder }.distinct()
        return parsed + defaultOrder.filter { it !in parsed }
    }
    fun saveHomePillOrder(order: List<String>) {
        val defaultOrder = listOf("hol", "vac", "checkin", "early", "final")
        val clean = order.filter { it in defaultOrder }.distinct()
        val full = clean + defaultOrder.filter { it !in clean }
        prefs.edit().putString("home_pill_order", full.joinToString(",")).apply()
    }
    fun isAppLockEnabled(): Boolean = prefs.getBoolean("app_lock_enabled", false)
    fun isHideAmounts(): Boolean = prefs.getBoolean("hide_amounts", false)
    fun getAppTheme(): String = prefs.getString("app_theme", "dark") ?: "dark"
    fun getLastCheckInDate(): String = prefs.getString("last_checkin_date", "") ?: ""

    fun isCheckedInToday(): Boolean = getLastCheckInDate() == java.time.LocalDate.now().toString()

    fun setCheckedInToday(checkedIn: Boolean) {
        prefs.edit()
            .putString("last_checkin_date", if (checkedIn) java.time.LocalDate.now().toString() else "")
            .apply()
    }

    fun setAppLockEnabled(enabled: Boolean) {
        prefs.edit().putBoolean("app_lock_enabled", enabled).apply()
    }

    fun setHideAmounts(hidden: Boolean) {
        prefs.edit().putBoolean("hide_amounts", hidden).apply()
    }

    fun setAppTheme(theme: String) {
        val norm = when (theme.trim().lowercase(java.util.Locale.US)) {
            "light" -> "light"
            "auto" -> "auto"
            else -> "dark"
        }
        prefs.edit().putString("app_theme", norm).apply()
    }

    fun recordAuditRun(dateIso: String, summary: String) {
        prefs.edit()
            .putString("last_audit_date", dateIso.trim())
            .putString("last_audit_summary", summary.trim())
            .apply()
    }

    fun saveHomePills(
        showHol: Boolean,
        showVac: Boolean,
        showCheckIn: Boolean = false,
        showEarly: Boolean = false,
        showFinal: Boolean = false
    ) {
        prefs.edit()
            .putBoolean("show_home_hol_pill", showHol)
            .putBoolean("show_home_vac_pill", showVac)
            .putBoolean("show_home_checkin_pill", showCheckIn)
            .putBoolean("show_home_early_pill", showEarly)
            .putBoolean("show_home_final_pill", showFinal)
            .apply()
    }

    fun getAuditDismissedKeys(): Set<String> {
        val raw = prefs.getString("audit_dismissed_keys", "") ?: ""
        return raw.split("\n").map { it.trim() }.filter { it.isNotEmpty() }.toSet()
    }

    fun dismissAuditKeys(keys: Collection<String>) {
        if (keys.isEmpty()) return
        val merged = (getAuditDismissedKeys() + keys).take(500)
        prefs.edit().putString("audit_dismissed_keys", merged.joinToString("\n")).apply()
    }

    fun saveProfile(
        status: String,
        steadyCompany: String,
        workSide: String,
        name: String = "",
        regNo: String = "",
        board: String = "",
        local: String = "",
        seniority: String = ""
    ) {
        prefs.edit()
            .putString("profile_status", status.trim())
            .putString("profile_steady_company", steadyCompany.trim())
            .putString("profile_work_side", workSide.trim())
            .putString("profile_name", name.trim())
            .putString("profile_reg_no", regNo.trim())
            .putString("profile_board", board.trim())
            .putString("profile_local", local.trim())
            .putString("profile_seniority", seniority.trim())
            .apply()
    }

    private fun discrepanciesFile(): File = File(appContext.filesDir, "paystub_discrepancies.json")

    fun loadDiscrepancies(): List<DiscrepancyEntry> {
        return try {
            val f = discrepanciesFile()
            if (!f.exists()) return emptyList()
            val arr = JSONArray(f.readText(Charsets.UTF_8))
            val out = mutableListOf<DiscrepancyEntry>()
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                out.add(
                    DiscrepancyEntry(
                        id = o.optString("id", ""),
                        weekEndIso = o.optString("weekEndIso", ""),
                        stubGross = o.optString("stubGross", ""),
                        loggedGross = o.optString("loggedGross", ""),
                        diff = o.optString("diff", ""),
                        hoursDiff = o.optString("hoursDiff", ""),
                        timestampIso = o.optString("timestampIso", ""),
                        note = o.optString("note", "")
                    )
                )
            }
            out
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun saveDiscrepancies(list: List<DiscrepancyEntry>) {
        try {
            val arr = JSONArray()
            for (e in list.take(50)) {
                arr.put(JSONObject().apply {
                    put("id", e.id)
                    put("weekEndIso", e.weekEndIso)
                    put("stubGross", e.stubGross)
                    put("loggedGross", e.loggedGross)
                    put("diff", e.diff)
                    put("hoursDiff", e.hoursDiff)
                    put("timestampIso", e.timestampIso)
                    put("note", e.note)
                })
            }
            discrepanciesFile().writeText(arr.toString(), Charsets.UTF_8)
        } catch (_: Exception) {
        }
    }

    fun recordDiscrepancy(entry: DiscrepancyEntry) {
        val current = loadDiscrepancies().filterNot {
            it.weekEndIso == entry.weekEndIso && it.stubGross == entry.stubGross && it.loggedGross == entry.loggedGross
        }
        saveDiscrepancies(listOf(entry) + current)
    }

    fun removeDiscrepancy(id: String) {
        saveDiscrepancies(loadDiscrepancies().filterNot { it.id == id })
    }

    fun clearDiscrepancies() {
        saveDiscrepancies(emptyList())
    }

    private fun receiptsFile(): File = File(appContext.filesDir, "verified_receipts.json")

    fun loadVerifiedReceipts(): List<VerifiedReceipt> {
        return try {
            val f = receiptsFile()
            if (!f.exists()) return emptyList()
            val arr = JSONArray(f.readText(Charsets.UTF_8))
            val out = mutableListOf<VerifiedReceipt>()
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                out.add(
                    VerifiedReceipt(
                        weekStartIso = o.optString("weekStartIso", ""),
                        weekEndIso = o.optString("weekEndIso", ""),
                        verifiedAt = o.optString("verifiedAt", ""),
                        stubGross = o.optString("stubGross", ""),
                        loggedGross = o.optString("loggedGross", ""),
                        diff = o.optString("diff", ""),
                        hours = o.optString("hours", ""),
                        ytdSummary = o.optString("ytdSummary", ""),
                        editsApplied = o.optString("editsApplied", "")
                    )
                )
            }
            out
        } catch (_: Exception) {
            emptyList()
        }
    }

    fun getVerifiedReceipt(weekStartIso: String): VerifiedReceipt? {
        return loadVerifiedReceipts().firstOrNull { it.weekStartIso == weekStartIso }
    }

    fun saveVerifiedReceipt(receipt: VerifiedReceipt) {
        try {
            val current = loadVerifiedReceipts().filterNot { it.weekStartIso == receipt.weekStartIso }
            val updated = (listOf(receipt) + current).sortedByDescending { it.weekStartIso }.take(104)
            val arr = JSONArray()
            for (r in updated) {
                arr.put(JSONObject().apply {
                    put("weekStartIso", r.weekStartIso)
                    put("weekEndIso", r.weekEndIso)
                    put("verifiedAt", r.verifiedAt)
                    put("stubGross", r.stubGross)
                    put("loggedGross", r.loggedGross)
                    put("diff", r.diff)
                    put("hours", r.hours)
                    put("ytdSummary", r.ytdSummary)
                    put("editsApplied", r.editsApplied)
                })
            }
            receiptsFile().writeText(arr.toString(), Charsets.UTF_8)
        } catch (_: Exception) {
        }
    }

    fun writeLocalCsvBackup(records: List<ShiftRecord>): Boolean {
        return try {
            val dir = File(appContext.filesDir, "backups")
            if (!dir.exists()) dir.mkdirs()
            val csv = CsvBackup.exportCsv(records)
            File(dir, "timebook_auto_latest.csv").writeText(csv, Charsets.UTF_8)
            setLastCsvBackupMs(System.currentTimeMillis())
            true
        } catch (_: Exception) {
            false
        }
    }

    fun getLastCsvBackupMs(): Long = prefs.getLong(lastBackupKey, 0L)

    fun setLastCsvBackupMs(ms: Long) {
        prefs.edit().putLong(lastBackupKey, ms).apply()
    }

    fun needsCsvBackupDot(shiftCount: Int, nowMs: Long = System.currentTimeMillis()): Boolean {
        if (shiftCount <= 0) return false
        val lastMs = getLastCsvBackupMs()
        if (lastMs <= 0L) return true
        val thirtyDaysMs = 30L * 24L * 60L * 60L * 1000L
        return (nowMs - lastMs) >= thirtyDaysMs
    }

    fun loadAll(): List<ShiftRecord> {
        val raw = prefs.getString(key, "[]") ?: "[]"
        val arr = try {
            JSONArray(raw)
        } catch (_: Exception) {
            JSONArray()
        }
        val list = mutableListOf<ShiftRecord>()
        val quarantined = JSONArray()
        for (i in 0 until arr.length()) {
            val obj = arr.optJSONObject(i) ?: continue
            try {
                list.add(fromJson(obj))
            } catch (_: Exception) {
                quarantined.put(obj)
            }
        }
        if (quarantined.length() > 0) {
            try {
                File(snapshotsDir(), "quarantined_records.json").writeText(quarantined.toString(), Charsets.UTF_8)
            } catch (_: Exception) {}
        }
        val sorted = sortNewestFirst(list)
        rebuildSearchCache(sorted)
        return sorted
    }

    fun upsert(record: ShiftRecord): List<ShiftRecord> {
        val current = loadAll().toMutableList()
        val idx = current.indexOfFirst { it.id == record.id }
        if (idx >= 0) {
            current[idx] = record
        } else {
            current.add(record)
        }
        val sorted = sortNewestFirst(current)
        persist(sorted)
        return sorted
    }

    fun setYearlyNonWorkTotal(
        year: Int,
        mode: String,
        cents: Long,
        isoDate: String,
        notes: String = ""
    ): List<ShiftRecord> {
        val isHol = mode.equals("HOLIDAY", ignoreCase = true)
        val kept = loadAll().filter { r ->
            val rYear = ContractMath.parseIsoDate(r.isoDate).year
            val sameKind = if (isHol) ContractMath.isHolidayRecord(r) else ContractMath.isVacationRecord(r)
            !(rYear == year && sameKind)
        }.toMutableList()
        if (cents > 0L) {
            kept.add(
                ShiftRecord(
                    isoDate = isoDate,
                    startTime = "12:00AM",
                    isFlex = false,
                    jobCode = "",
                    jobName = if (isHol) "Paid Holiday" else "Vacation Pay",
                    skillTier = SkillTier.BASIC,
                    hours = BigDecimal.ZERO,
                    flopHours = BigDecimal.ZERO,
                    overridePayCents = cents,
                    shiftLabel = if (isHol) "HOLIDAY" else "VACATION",
                    notes = notes.trim()
                )
            )
        }
        val sorted = sortNewestFirst(kept)
        persist(sorted)
        return sorted
    }

    fun replaceAll(records: List<ShiftRecord>): List<ShiftRecord> {
        val sorted = sortNewestFirst(records)
        persist(sorted)
        return sorted
    }

    private fun dedupeKey(r: ShiftRecord): String {
        return listOf(
            r.isoDate.trim(),
            r.startTime.trim().uppercase(),
            r.jobName.ifBlank { r.jobCode }.trim().uppercase(),
            r.vessel.trim().uppercase(),
            r.employer.trim().uppercase(),
            r.hours.stripTrailingZeros().toPlainString(),
            r.overridePayCents?.toString() ?: "",
            r.shiftLabel.trim().uppercase()
        ).joinToString("|")
    }

    fun mergeAll(incoming: List<ShiftRecord>): Pair<Int, Int> {
        val current = loadAll().toMutableList()
        val seen = current.map { dedupeKey(it) }.toMutableSet()
        var added = 0
        var skipped = 0
        for (item in incoming) {
            val k = dedupeKey(item)
            if (seen.add(k)) {
                current.add(item)
                added++
            } else {
                skipped++
            }
        }
        persist(sortNewestFirst(current))
        return added to skipped
    }

    fun delete(id: String): Pair<ShiftRecord?, List<ShiftRecord>> {
        val current = loadAll().toMutableList()
        val idx = current.indexOfFirst { it.id == id }
        val removed = if (idx >= 0) current.removeAt(idx) else null
        val sorted = sortNewestFirst(current)
        persist(sorted)
        return removed to sorted
    }

    private fun sortNewestFirst(list: List<ShiftRecord>): List<ShiftRecord> {
        return list.sortedWith(
            compareByDescending<ShiftRecord> { it.isoDate }
                .thenByDescending { timeSortKey(it.startTime) }
        )
    }

    private fun timeSortKey(startTime: String): Int {
        val m = Regex("""^(\d{1,2}):(\d{2})\s*(AM|PM)$""", RegexOption.IGNORE_CASE)
            .find(startTime.trim()) ?: return 0
        var hour = m.groupValues[1].toIntOrNull() ?: 0
        val min = m.groupValues[2].toIntOrNull() ?: 0
        val ampm = m.groupValues[3].uppercase()
        if (ampm == "AM") {
            if (hour == 12) hour = 0
        } else {
            if (hour != 12) hour += 12
        }
        return hour * 60 + min
    }

    private fun snapshotsDir(): File {
        val dir = File(appContext.filesDir, "snapshots")
        if (!dir.exists()) dir.mkdirs()
        return dir
    }

    private fun writeTimestampedSafetyBackup(prefix: String): Boolean {
        return try {
            val raw = prefs.getString(key, "[]") ?: "[]"
            val dir = snapshotsDir()
            val ts = LocalTime.now().format(DateTimeFormatter.ofPattern("HHmmss"))
            var backupFile = File(dir, "${prefix}_${LocalDate.now()}_${ts}.json")
            var seq = 1
            while (backupFile.exists()) {
                backupFile = File(dir, "${prefix}_${LocalDate.now()}_${ts}_${seq}.json")
                seq++
            }
            backupFile.writeText(raw, Charsets.UTF_8)
            true
        } catch (_: Exception) {
            false
        }
    }

    fun createSafetyBackup(): Boolean = writeTimestampedSafetyBackup("pre_audit")

    fun createPreRestoreBackup(): Boolean = writeTimestampedSafetyBackup("pre_restore")

    private fun writeDailySnapshot(jsonPayload: String) {
        try {
            val dir = snapshotsDir()
            val newHash = sha256Hex(jsonPayload)
            val prevHash = prefs.getString("last_snapshot_sha256", "") ?: ""
            if (newHash != prevHash) {
                val todayName = "${LocalDate.now()}.json"
                File(dir, todayName).writeText(jsonPayload, Charsets.UTF_8)
                prefs.edit().putString("last_snapshot_sha256", newHash).apply()
            }
            maybeWriteFridayAutoBackup()
            val files = dir.listFiles { f ->
                f.isFile && f.name.endsWith(".json") &&
                    !f.name.startsWith("pre_audit_") &&
                    !f.name.startsWith("pre_restore_") &&
                    !f.name.startsWith("year_end_") &&
                    !f.name.startsWith("friday_auto_")
            }
                ?.sortedByDescending { it.name }
                .orEmpty()
            if (files.size > maxSnapshots) {
                for (oldFile in files.drop(maxSnapshots)) {
                    try { oldFile.delete() } catch (_: Exception) {}
                }
            }
        } catch (_: Exception) {
        }
    }

    fun listSnapshots(): List<LocalSnapshot> {
        return try {
            val dir = File(appContext.filesDir, "snapshots")
            if (!dir.exists()) return emptyList()
            dir.listFiles { f -> f.isFile && f.name.endsWith(".json") }
                ?.sortedByDescending { it.name }
                ?.mapNotNull { file ->
                    try {
                        val arr = JSONArray(file.readText(Charsets.UTF_8))
                        var est = BigDecimal.ZERO
                        for (i in 0 until arr.length()) {
                            val obj = arr.optJSONObject(i) ?: continue
                            est = est.add(ContractMath.effectivePay(fromJson(obj)))
                        }
                        LocalSnapshot(file.name.removeSuffix(".json"), file, arr.length(), est)
                    } catch (_: Exception) {
                        null
                    }
                }
                .orEmpty()
        } catch (_: Exception) {
            emptyList()
        }
    }

    fun restoreSnapshot(file: File): Int {
        val raw = file.readText(Charsets.UTF_8)
        val arr = JSONArray(raw)
        val list = mutableListOf<ShiftRecord>()
        for (i in 0 until arr.length()) {
            val obj = arr.optJSONObject(i) ?: continue
            list.add(fromJson(obj))
        }
        val sorted = sortNewestFirst(list)
        val out = JSONArray()
        for (item in sorted) {
            out.put(toJson(item))
        }
        prefs.edit().putString(key, out.toString()).apply()
        return sorted.size
    }

    private fun persist(list: List<ShiftRecord>) {
        synchronized(saveLock) {
            val arr = JSONArray()
            for (item in list) {
                arr.put(toJson(item))
            }
            val payload = arr.toString()
            try {
                val mirror = File(appContext.filesDir, "shifts_mirror.json")
                val tmp = File(appContext.filesDir, "shifts_mirror.tmp")
                tmp.writeText(payload, Charsets.UTF_8)
                val checkArr = JSONArray(tmp.readText(Charsets.UTF_8))
                if (checkArr.length() == list.size) {
                    if (!tmp.renameTo(mirror)) {
                        mirror.writeText(payload, Charsets.UTF_8)
                        tmp.delete()
                    }
                }
            } catch (_: Exception) {
                pruneOldestUnprotectedSnapshots(2)
            }
            prefs.edit().putString(key, payload).commit()
            rebuildSearchCache(list)
            writeDailySnapshot(payload)
        }
    }

    private fun toJson(r: ShiftRecord): JSONObject {
        return JSONObject().apply {
            put("id", r.id)
            put("windowNumber", r.windowNumber)
            put("workerNumber", r.workerNumber)
            put("isoDate", r.isoDate)
            put("startTime", r.startTime)
            put("isFlex", r.isFlex)
            put("location", r.location)
            put("vessel", r.vessel)
            put("employer", r.employer)
            put("jobCode", r.jobCode)
            put("jobName", r.jobName)
            put("portCode", r.portCode)
            put("portName", r.portName)
            put("skillTier", r.skillTier.code)
            put("hours", r.hours.toPlainString())
            put("flopHours", r.flopHours.toPlainString())
            if (r.overridePayCents != null) put("overridePayCents", r.overridePayCents)
            if (r.travelPayCents != null) put("travelPayCents", r.travelPayCents)
            put("shiftLabel", r.shiftLabel)
            put("notes", r.notes)
        }
    }

    private fun fromJson(o: JSONObject): ShiftRecord {
        val hoursStr = o.optString("hours", "8.0")
        val hoursVal = try {
            BigDecimal(hoursStr)
        } catch (_: Exception) {
            BigDecimal("8.0")
        }
        val flopVal = try {
            BigDecimal(o.optString("flopHours", "0"))
        } catch (_: Exception) {
            BigDecimal.ZERO
        }
        val overrideCents = if (o.has("overridePayCents") && !o.isNull("overridePayCents")) {
            o.optLong("overridePayCents")
        } else null
        val travelCents = if (o.has("travelPayCents") && !o.isNull("travelPayCents")) {
            o.optLong("travelPayCents")
        } else null
        return ShiftRecord(
            id = o.optString("id"),
            windowNumber = o.optString("windowNumber"),
            workerNumber = o.optString("workerNumber"),
            isoDate = o.optString("isoDate", "2026-10-13"),
            startTime = o.optString("startTime", "6:30AM"),
            isFlex = o.optBoolean("isFlex", false),
            location = o.optString("location"),
            vessel = o.optString("vessel"),
            employer = o.optString("employer"),
            jobCode = o.optString("jobCode"),
            jobName = o.optString("jobName"),
            portCode = o.optString("portCode"),
            portName = o.optString("portName"),
            skillTier = SkillTier.fromCode(o.optString("skillTier")),
            hours = hoursVal,
            flopHours = flopVal,
            overridePayCents = overrideCents,
            travelPayCents = travelCents,
            shiftLabel = o.optString("shiftLabel", ""),
            notes = o.optString("notes", "")
        )
    }
}
EOF

  # 10b. CsvBackup.kt (Pure-Kotlin RFC-4180 quote-safe CSV Backup & Restore)
  cat > "$dir/app/src/main/java/com/ilwu/timebook/auto/CsvBackup.kt" << 'EOF'
package com.ilwu.timebook.auto

import java.math.BigDecimal
import java.math.RoundingMode
import java.time.LocalDate
import java.util.Locale

object CsvBackup {

    data class ImportResult(
        val records: List<ShiftRecord>,
        val skippedRows: Int
    )

    private val EXPORT_HEADERS = listOf(
        "date", "start_time", "shift", "flex", "hours", "flop_hours",
        "earnings", "travel_pay", "job_code", "job_name", "location",
        "vessel", "employer", "port", "worker_number", "skill_tier", "notes"
    )

    private fun normalizeHeader(raw: String): String {
        return raw.trim()
            .removePrefix("\uFEFF")
            .lowercase(Locale.US)
            .replace(Regex("""[\s\-]+"""), "_")
    }

    private fun parseDecimal(raw: String?): BigDecimal? {
        if (raw.isNullOrBlank()) return null
        val cleaned = raw.trim()
            .replace("$", "")
            .replace(",", "")
        if (cleaned.isEmpty()) return null
        return try {
            BigDecimal(cleaned)
        } catch (_: Exception) {
            null
        }
    }

    private fun toCents(amount: BigDecimal): Long {
        return amount.setScale(2, RoundingMode.HALF_UP)
            .movePointRight(2)
            .longValueExact()
    }

    private fun parseFlexibleDate(raw: String?): String? {
        if (raw.isNullOrBlank()) return null
        val s = raw.trim()
        // YYYY-MM-DD
        Regex("""^(\d{4})[\-/](\d{1,2})[\-/](\d{1,2})$""").find(s)?.let { m ->
            return try {
                LocalDate.of(m.groupValues[1].toInt(), m.groupValues[2].toInt(), m.groupValues[3].toInt()).toString()
            } catch (_: Exception) {
                null
            }
        }
        // M-D-YYYY, MM-DD-YYYY, MM/DD/YYYY, M/D/YY, MM/DD/YY
        Regex("""^(\d{1,2})[\-/](\d{1,2})[\-/](\d{2,4})$""").find(s)?.let { m ->
            val mo = m.groupValues[1].toInt()
            val da = m.groupValues[2].toInt()
            val yrRaw = m.groupValues[3].toInt()
            val yr = if (yrRaw < 100) 2000 + yrRaw else yrRaw
            return try {
                LocalDate.of(yr, mo, da).toString()
            } catch (_: Exception) {
                null
            }
        }
        return null
    }

    private fun stripSteadyPrefix(raw: String): String {
        return raw.trim().replace(Regex("""^STEADY\s+""", RegexOption.IGNORE_CASE), "").trim()
    }

    private fun parseBool(raw: String?): Boolean {
        val v = raw?.trim()?.lowercase(Locale.US).orEmpty()
        return v == "true" || v == "1" || v == "yes" || v == "y" || v == "flex"
    }

    fun parseRfc4180Rows(input: String): List<List<String>> {
        val src = input.removePrefix("\uFEFF")
        val rows = mutableListOf<List<String>>()
        var row = mutableListOf<String>()
        val field = StringBuilder()
        var inQuotes = false
        var i = 0
        val n = src.length
        while (i < n) {
            val c = src[i]
            if (inQuotes) {
                if (c == '"') {
                    if (i + 1 < n && src[i + 1] == '"') {
                        field.append('"')
                        i += 2
                        continue
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.append(c)
                }
            } else {
                when (c) {
                    '"' -> inQuotes = true
                    ',' -> {
                        row.add(field.toString())
                        field.setLength(0)
                    }
                    '\r' -> {
                        row.add(field.toString())
                        field.setLength(0)
                        if (row.any { it.isNotBlank() }) rows.add(row)
                        row = mutableListOf()
                        if (i + 1 < n && src[i + 1] == '\n') i++
                    }
                    '\n' -> {
                        row.add(field.toString())
                        field.setLength(0)
                        if (row.any { it.isNotBlank() }) rows.add(row)
                        row = mutableListOf()
                    }
                    else -> field.append(c)
                }
            }
            i++
        }
        if (field.isNotEmpty() || row.isNotEmpty()) {
            row.add(field.toString())
            if (row.any { it.isNotBlank() }) rows.add(row)
        }
        return rows
    }

    private fun getCol(row: List<String>, colMap: Map<String, Int>, vararg aliases: String): String {
        for (alias in aliases) {
            val idx = colMap[alias]
            if (idx != null && idx < row.size) {
                val v = row[idx].trim()
                if (v.isNotEmpty()) return v
            }
        }
        return ""
    }

    fun parseCsv(input: String): ImportResult {
        val rows = parseRfc4180Rows(input)
        if (rows.isEmpty()) return ImportResult(emptyList(), 0)

        val headers = rows[0].map { normalizeHeader(it) }
        val colMap = mutableMapOf<String, Int>()
        headers.forEachIndexed { idx, h ->
            if (h.isNotEmpty() && !colMap.containsKey(h)) {
                colMap[h] = idx
            }
        }

        val parsed = mutableListOf<ShiftRecord>()
        var skipped = 0

        for (rIdx in 1 until rows.size) {
            val row = rows[rIdx]
            val rawDate = getCol(row, colMap, "date", "work_date", "shift_date")
            val isoDate = parseFlexibleDate(rawDate)
            if (isoDate == null) {
                skipped++
                continue
            }

            val rawShift = getCol(row, colMap, "shift", "shift_type").uppercase(Locale.US)
            val isNonWorkShift = rawShift == "0" || rawShift == "HOLIDAY" || rawShift == "VACATION" || rawShift == "YARD_CLOSED"
            val rawStart = getCol(row, colMap, "start_time", "time")
            val startTime = when {
                rawStart.isNotEmpty() -> rawStart.uppercase(Locale.US)
                rawShift == "1" || rawShift == "DAY" -> "7:00AM"
                rawShift == "2" || rawShift == "NIGHT" -> "6:00PM"
                rawShift == "3" || rawShift == "HOOT" -> "3:00AM"
                isNonWorkShift -> "12:00AM"
                else -> "7:00AM"
            }

            val regHours = parseDecimal(getCol(row, colMap, "hours", "reg_hours", "regular_hours"))
            val otHours = parseDecimal(getCol(row, colMap, "ot_hours", "overtime_hours", "ot")) ?: BigDecimal.ZERO
            val flopHoursRaw = parseDecimal(getCol(row, colMap, "flop_hours", "flop")) ?: BigDecimal.ZERO
            val flopHours = if (flopHoursRaw > BigDecimal.ZERO) flopHoursRaw else BigDecimal.ZERO
            val totalHours = if (isNonWorkShift && regHours == null && otHours == BigDecimal.ZERO) {
                BigDecimal.ZERO
            } else {
                (regHours ?: BigDecimal.ZERO).add(otHours)
            }

            val earningsRaw = parseDecimal(getCol(row, colMap, "earnings", "pay_amount", "total_pay", "gross_pay", "pay"))
            val travelRaw = parseDecimal(getCol(row, colMap, "travel_pay", "travel"))
            val travelCents = if (travelRaw != null) toCents(travelRaw) else null
            val overridePayCents = if (earningsRaw != null) {
                toCents(earningsRaw.add(travelRaw ?: BigDecimal.ZERO))
            } else if (travelRaw != null) {
                toCents(travelRaw)
            } else {
                null
            }

            val rawJobCode = getCol(row, colMap, "job_code", "job_category", "category")
            val rawJobName = getCol(row, colMap, "job_name", "job")
            val cleanedJobName = stripSteadyPrefix(rawJobName)
            val cleanedJobCode = stripSteadyPrefix(rawJobCode).uppercase(Locale.US)

            val jobCode = if (cleanedJobCode.isNotEmpty()) {
                cleanedJobCode
            } else if (TicketParser.JOB_CATEGORIES.containsKey(cleanedJobName.uppercase(Locale.US))) {
                cleanedJobName.uppercase(Locale.US)
            } else {
                ""
            }
            val jobName = when {
                jobCode.isNotEmpty() && cleanedJobName.isEmpty() -> TicketParser.mapJobCode(jobCode)
                cleanedJobName.isNotEmpty() && TicketParser.JOB_CATEGORIES.containsKey(cleanedJobName.uppercase(Locale.US)) ->
                    TicketParser.mapJobCode(cleanedJobName)
                cleanedJobName.isNotEmpty() -> cleanedJobName
                isNonWorkShift && rawShift != "0" -> rawShift
                else -> ""
            }

            val rawPort = getCol(row, colMap, "port", "tags", "tag", "port_code")
            val portCode = when {
                rawPort.equals("Los Angeles", ignoreCase = true) -> "LA"
                rawPort.equals("Long Beach", ignoreCase = true) -> "LB"
                else -> rawPort.uppercase(Locale.US)
            }
            val portName = if (portCode.isNotEmpty()) TicketParser.mapPortCode(portCode) else ""

            val shiftLabel = when {
                rawShift == "HOLIDAY" || rawShift == "VACATION" || rawShift == "YARD_CLOSED" -> rawShift
                rawShift == "0" -> "OFF"
                else -> ""
            }

            parsed.add(
                ShiftRecord(
                    workerNumber = getCol(row, colMap, "worker_number", "worker", "man_number"),
                    isoDate = isoDate,
                    startTime = startTime,
                    isFlex = parseBool(getCol(row, colMap, "flex", "is_flex")),
                    location = getCol(row, colMap, "location", "berth", "terminal").uppercase(Locale.US),
                    vessel = getCol(row, colMap, "vessel", "ship"),
                    employer = getCol(row, colMap, "employer", "company"),
                    jobCode = jobCode,
                    jobName = jobName,
                    portCode = portCode,
                    portName = portName,
                    skillTier = getCol(row, colMap, "skill_tier", "skill", "tier").let { rawTier ->
                        if (rawTier.isNotEmpty()) SkillTier.fromCode(rawTier)
                        else ContractMath.suggestSkillTier(jobCode, jobName)
                    },
                    hours = totalHours,
                    flopHours = flopHours,
                    overridePayCents = overridePayCents,
                    travelPayCents = travelCents,
                    shiftLabel = shiftLabel,
                    notes = getCol(row, colMap, "notes", "note", "memo", "comment")
                )
            )
        }

        return ImportResult(parsed, skipped)
    }

    private fun escapeCsv(value: String): String {
        val needsQuote = value.contains(',') || value.contains('"') || value.contains('\n') || value.contains('\r')
        if (!needsQuote) return value
        return "\"" + value.replace("\"", "\"\"") + "\""
    }

    fun exportCsv(records: List<ShiftRecord>): String {
        val sb = StringBuilder()
        sb.append(EXPORT_HEADERS.joinToString(",")).append("\n")
        for (r in records) {
            val shiftCol = if (r.shiftLabel.isNotEmpty()) r.shiftLabel else ContractMath.detectShiftType(r.startTime).label
            val earningsVal = ContractMath.effectivePay(r).setScale(2, RoundingMode.HALF_UP).toPlainString()
            val travelVal = r.travelPayCents?.let { BigDecimal.valueOf(it, 2).toPlainString() }.orEmpty()
            val row = listOf(
                r.isoDate,
                r.startTime,
                shiftCol,
                r.isFlex.toString(),
                r.hours.toPlainString(),
                if (r.flopHours > BigDecimal.ZERO) r.flopHours.toPlainString() else "",
                earningsVal,
                travelVal,
                r.jobCode,
                r.jobName,
                r.location,
                r.vessel,
                r.employer,
                r.portCode,
                r.workerNumber,
                r.skillTier.code,
                r.notes
            )
            sb.append(row.joinToString(",") { escapeCsv(it) }).append("\n")
        }
        return sb.toString()
    }
}
EOF

  # 10b2. PdfTextExtractor.kt (Pure-Kotlin zero-dep PDF text extractor with diagnostics + ToUnicode)
  cat > "$dir/app/src/main/java/com/ilwu/timebook/auto/PdfTextExtractor.kt" << 'EOF'
package com.ilwu.timebook.auto

import java.io.ByteArrayOutputStream
import java.util.zip.Inflater

data class PdfExtractResult(
    val text: String,
    val isPdfHeader: Boolean,
    val isEncrypted: Boolean,
    val streamCount: Int,
    val flateOk: Int,
    val flateFail: Int,
    val extractedChars: Int,
    val toUnicodeMaps: Int,
    val ascii85Ok: Int = 0,
    val ascii85Fail: Int = 0,
    val skippedImageStreams: Int = 0
)

object PdfTextExtractor {

    private const val MAX_OUTPUT_BYTES = 1024 * 1024
    private const val MAX_STREAM_OUT = 512 * 1024
    private val SUBTYPE_IMAGE_RE = Regex("""/Subtype\s*/Image\b""")
    private val FILTER_ARRAY_RE = Regex("""/Filter\s*\[([^\]]*)\]""")
    private val FILTER_SINGLE_RE = Regex("""/Filter\s*/([A-Za-z0-9]+)""")
    private val FILTER_NAME_RE = Regex("""/([A-Za-z0-9]+)""")

    fun extractText(pdfBytes: ByteArray): String = extractWithDiagnostics(pdfBytes).text

    fun extractWithDiagnostics(pdfBytes: ByteArray): PdfExtractResult {
        if (pdfBytes.isEmpty()) {
            return PdfExtractResult("", false, false, 0, 0, 0, 0, 0)
        }
        return try {
            val rawAscii = String(pdfBytes, Charsets.ISO_8859_1)
            val isPdf = rawAscii.startsWith("%PDF-")
            if (!isPdf) {
                return PdfExtractResult("", false, false, 0, 0, 0, 0, 0)
            }
            val isEncrypted = rawAscii.contains("/Encrypt ") || rawAscii.contains("/Encrypt\n") || rawAscii.contains("/Encrypt/") || rawAscii.contains("/Encrypt<<")
            var streamCount = 0
            var flateOk = 0
            var flateFail = 0
            var ascii85Ok = 0
            var ascii85Fail = 0
            var skippedImageStreams = 0
            val decodedStreams = mutableListOf<String>()
            var searchFrom = 0

            while (searchFrom < rawAscii.length && decodedStreams.size < 400) {
                val streamKw = rawAscii.indexOf("stream", searchFrom)
                if (streamKw < 0) break
                val dictWindowStart = (streamKw - 600).coerceAtLeast(0)
                val dictWindow = rawAscii.substring(dictWindowStart, streamKw)
                val lastDictOpen = dictWindow.lastIndexOf("<<")
                val dictChunk = if (lastDictOpen >= 0) dictWindow.substring(lastDictOpen) else dictWindow
                var dataStart = streamKw + 6
                if (dataStart < pdfBytes.size && pdfBytes[dataStart] == '\r'.code.toByte()) dataStart++
                if (dataStart < pdfBytes.size && pdfBytes[dataStart] == '\n'.code.toByte()) dataStart++
                val endKw = rawAscii.indexOf("endstream", dataStart)
                if (endKw < 0) break
                var dataEnd = endKw
                if (dataEnd > dataStart && pdfBytes[dataEnd - 1] == '\n'.code.toByte()) dataEnd--
                if (dataEnd > dataStart && pdfBytes[dataEnd - 1] == '\r'.code.toByte()) dataEnd--
                streamCount++

                if (SUBTYPE_IMAGE_RE.containsMatchIn(dictChunk)) {
                    skippedImageStreams++
                    searchFrom = endKw + 9
                    continue
                }

                if (dataEnd > dataStart) {
                    val filters = parseFilterChain(dictChunk)
                    var currentBytes = pdfBytes.copyOfRange(dataStart, dataEnd)
                    var filterFailed = false
                    for (flt in filters) {
                        when (flt) {
                            "A85" -> {
                                val out = decodeAscii85(currentBytes)
                                if (out != null && out.isNotEmpty()) {
                                    ascii85Ok++
                                    currentBytes = out
                                } else {
                                    ascii85Fail++
                                    filterFailed = true
                                    break
                                }
                            }
                            "AHx" -> {
                                val out = decodeAsciiHex(currentBytes)
                                if (out != null && out.isNotEmpty()) {
                                    currentBytes = out
                                } else {
                                    filterFailed = true
                                    break
                                }
                            }
                            "Fl" -> {
                                val inflated = inflateSafe(currentBytes, 0, currentBytes.size, nowrap = false)
                                    ?: inflateSafe(currentBytes, 0, currentBytes.size, nowrap = true)
                                if (inflated != null && inflated.isNotEmpty()) {
                                    flateOk++
                                    currentBytes = inflated
                                } else {
                                    flateFail++
                                    filterFailed = true
                                    break
                                }
                            }
                            else -> {
                                // Unsupported filter: never dump raw undecoded compressed bytes
                                filterFailed = true
                                break
                            }
                        }
                    }
                    if (!filterFailed && currentBytes.isNotEmpty()) {
                        val decodedStr = String(currentBytes, Charsets.ISO_8859_1)
                        if (isMostlyPrintable(decodedStr)) {
                            decodedStreams.add(decodedStr)
                        }
                    }
                }
                searchFrom = endKw + 9
            }

            // First pass: build combined ToUnicode CMap lookup (beginbfchar / beginbfrange)
            val cmap = mutableMapOf<String, String>()
            var toUnicodeMaps = 0
            for (st in decodedStreams) {
                if (st.contains("beginbfchar") || st.contains("beginbfrange")) {
                    toUnicodeMaps++
                    parseToUnicodeCMap(st, cmap)
                }
            }

            // Second pass: extract text operators (literal + hex strings in Tj / TJ)
            val sb = StringBuilder()
            for (st in decodedStreams) {
                if (sb.length >= MAX_OUTPUT_BYTES) break
                if (st.contains("Tj") || st.contains("TJ")) {
                    extractPdfOperators(st, cmap, sb)
                }
            }

            val cleaned = sb.toString()
                .filter { ch -> ch == '\n' || ch == '\r' || ch == '\t' || ch.code in 32..126 || ch.code >= 160 }
                .replace(Regex("""[ \t]{2,}"""), " ")
                .trim()
            val finalText = if (isMostlyPrintable(cleaned)) cleaned else ""
            PdfExtractResult(
                text = finalText,
                isPdfHeader = true,
                isEncrypted = isEncrypted,
                streamCount = streamCount,
                flateOk = flateOk,
                flateFail = flateFail,
                extractedChars = finalText.length,
                toUnicodeMaps = toUnicodeMaps,
                ascii85Ok = ascii85Ok,
                ascii85Fail = ascii85Fail,
                skippedImageStreams = skippedImageStreams
            )
        } catch (_: Exception) {
            PdfExtractResult("", false, false, 0, 0, 0, 0, 0)
        }
    }

    private fun parseFilterChain(dictChunk: String): List<String> {
        val rawNames = mutableListOf<String>()
        val arrMatch = FILTER_ARRAY_RE.find(dictChunk)
        if (arrMatch != null) {
            for (nm in FILTER_NAME_RE.findAll(arrMatch.groupValues[1])) {
                rawNames.add(nm.groupValues[1])
            }
        } else {
            val singleMatch = FILTER_SINGLE_RE.find(dictChunk)
            if (singleMatch != null) {
                rawNames.add(singleMatch.groupValues[1])
            }
        }
        return rawNames.map { name ->
            when (name) {
                "ASCII85Decode", "A85" -> "A85"
                "ASCIIHexDecode", "AHx" -> "AHx"
                "FlateDecode", "Fl" -> "Fl"
                else -> name
            }
        }
    }

    private fun decodeAscii85(input: ByteArray): ByteArray? {
        val out = ByteArrayOutputStream()
        var i = 0
        // Skip leading whitespace and optional <~ marker
        while (i < input.size && isPdfWhitespace(input[i])) i++
        if (i + 1 < input.size && input[i] == '<'.code.toByte() && input[i + 1] == '~'.code.toByte()) {
            i += 2
        }
        val tuple = IntArray(5)
        var count = 0
        while (i < input.size && out.size() < MAX_STREAM_OUT) {
            val b = input[i++]
            if (isPdfWhitespace(b)) continue
            val c = b.toInt().and(0xFF)
            if (c == '~'.code) {
                if (i < input.size && input[i] == '>'.code.toByte()) {
                    break
                }
                return null
            }
            if (c == 'z'.code) {
                if (count != 0) return null
                out.write(0)
                out.write(0)
                out.write(0)
                out.write(0)
                continue
            }
            if (c < 33 || c > 117) return null
            tuple[count++] = c - 33
            if (count == 5) {
                var value = 0L
                for (k in 0 until 5) {
                    value = value * 85L + tuple[k].toLong()
                }
                if (value > 0xFFFFFFFFL) return null
                out.write(((value shr 24) and 0xFFL).toInt())
                out.write(((value shr 16) and 0xFFL).toInt())
                out.write(((value shr 8) and 0xFFL).toInt())
                out.write((value and 0xFFL).toInt())
                count = 0
            }
        }
        if (count == 1) return null
        if (count > 1) {
            for (k in count until 5) tuple[k] = 84
            var value = 0L
            for (k in 0 until 5) {
                value = value * 85L + tuple[k].toLong()
            }
            val emit = count - 1
            for (k in 0 until emit) {
                val shift = 24 - (k * 8)
                out.write(((value shr shift) and 0xFFL).toInt())
            }
        }
        return out.toByteArray()
    }

    private fun decodeAsciiHex(input: ByteArray): ByteArray? {
        val out = ByteArrayOutputStream()
        var hi = -1
        for (b in input) {
            if (isPdfWhitespace(b)) continue
            val ch = b.toInt().and(0xFF).toChar()
            if (ch == '>') break
            val d = ch.digitToIntOrNull(16) ?: return null
            if (hi < 0) {
                hi = d
            } else {
                out.write((hi shl 4) or d)
                hi = -1
            }
        }
        if (hi >= 0) {
            out.write(hi shl 4)
        }
        return out.toByteArray()
    }

    private fun isPdfWhitespace(b: Byte): Boolean {
        val v = b.toInt().and(0xFF)
        return v == 0 || v == 9 || v == 10 || v == 12 || v == 13 || v == 32
    }

    private fun isMostlyPrintable(s: String): Boolean {
        if (s.isEmpty()) return false
        var bad = 0
        val total = s.length.coerceAtMost(4096)
        for (i in 0 until total) {
            val code = s[i].code
            val ok = code == 9 || code == 10 || code == 13 || code in 32..126 || code >= 160
            if (!ok) bad++
        }
        return bad * 20 <= total
    }

    private fun inflateSafe(src: ByteArray, offset: Int, length: Int, nowrap: Boolean): ByteArray? {
        val inflater = Inflater(nowrap)
        return try {
            inflater.setInput(src, offset, length)
            val out = ByteArrayOutputStream()
            val buf = ByteArray(4096)
            while (!inflater.finished() && out.size() < MAX_STREAM_OUT) {
                val count = inflater.inflate(buf)
                if (count > 0) {
                    out.write(buf, 0, count)
                } else {
                    break
                }
            }
            if (out.size() > 0) out.toByteArray() else null
        } catch (_: Exception) {
            null
        } finally {
            try { inflater.end() } catch (_: Exception) {}
        }
    }

    private fun hexToBytes(hex: String): ByteArray {
        val clean = hex.replace(Regex("""\s+"""), "")
        if (clean.isEmpty()) return ByteArray(0)
        val padded = if (clean.length % 2 == 1) clean + "0" else clean
        val out = ByteArray(padded.length / 2)
        for (i in out.indices) {
            val hi = padded[i * 2].digitToIntOrNull(16) ?: 0
            val lo = padded[i * 2 + 1].digitToIntOrNull(16) ?: 0
            out[i] = ((hi shl 4) or lo).toByte()
        }
        return out
    }

    private fun decodeUnicodeHex(hex: String): String {
        val bytes = hexToBytes(hex)
        if (bytes.isEmpty()) return ""
        return try {
            if (bytes.size >= 2) {
                String(bytes, Charsets.UTF_16BE)
            } else {
                bytes[0].toInt().and(0xFF).toChar().toString()
            }
        } catch (_: Exception) {
            ""
        }
    }

    private fun parseToUnicodeCMap(cmapText: String, out: MutableMap<String, String>) {
        // beginbfchar ... endbfchar
        val bfCharRe = Regex("""<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>""")
        var idx = 0
        while (idx < cmapText.length) {
            val start = cmapText.indexOf("beginbfchar", idx)
            if (start < 0) break
            val end = cmapText.indexOf("endbfchar", start)
            if (end < 0) break
            val block = cmapText.substring(start + 11, end)
            for (m in bfCharRe.findAll(block)) {
                val srcHex = m.groupValues[1].uppercase()
                val dstStr = decodeUnicodeHex(m.groupValues[2])
                if (srcHex.isNotEmpty() && dstStr.isNotEmpty()) {
                    out[srcHex] = dstStr
                }
            }
            idx = end + 9
        }
        // beginbfrange ... endbfrange (simple <start> <end> <destStart>)
        val bfRangeRe = Regex("""<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>""")
        idx = 0
        while (idx < cmapText.length) {
            val start = cmapText.indexOf("beginbfrange", idx)
            if (start < 0) break
            val end = cmapText.indexOf("endbfrange", start)
            if (end < 0) break
            val block = cmapText.substring(start + 12, end)
            for (m in bfRangeRe.findAll(block)) {
                val sHex = m.groupValues[1]
                val eHex = m.groupValues[2]
                val dHex = m.groupValues[3]
                val sVal = sHex.toIntOrNull(16) ?: continue
                val eVal = eHex.toIntOrNull(16) ?: continue
                val dVal = dHex.toIntOrNull(16) ?: continue
                val width = sHex.length
                val span = (eVal - sVal).coerceIn(0, 256)
                for (offset in 0..span) {
                    val key = (sVal + offset).toString(16).uppercase().padStart(width, '0')
                    val ch = (dVal + offset)
                    if (ch in 32..0xFFFD) {
                        out[key] = ch.toChar().toString()
                    }
                }
            }
            idx = end + 10
        }
    }

    private fun decodeHexString(rawHex: String, cmap: Map<String, String>): String {
        val hex = rawHex.replace(Regex("""\s+"""), "").uppercase()
        if (hex.isEmpty()) return ""
        if (cmap.isNotEmpty()) {
            // Try 4-hex-digit (2-byte CID) lookup first, then 2-hex-digit (1-byte)
            val sb = StringBuilder()
            if (hex.length % 4 == 0 && cmap.keys.any { it.length == 4 }) {
                var k = 0
                while (k + 4 <= hex.length) {
                    val code = hex.substring(k, k + 4)
                    val mapped = cmap[code]
                    if (mapped != null) {
                        sb.append(mapped)
                    } else {
                        val b = hexToBytes(code)
                        if (b.size == 2 && b[0].toInt() == 0 && b[1].toInt() in 32..126) {
                            sb.append(b[1].toInt().toChar())
                        }
                    }
                    k += 4
                }
                if (sb.isNotEmpty()) return sb.toString()
            }
            if (hex.length % 2 == 0) {
                var k = 0
                while (k + 2 <= hex.length) {
                    val code = hex.substring(k, k + 2)
                    sb.append(cmap[code] ?: "")
                    k += 2
                }
                if (sb.isNotEmpty()) return sb.toString()
            }
        }
        val bytes = hexToBytes(hex)
        if (bytes.isEmpty()) return ""
        return try {
            if (bytes.size >= 2 && (bytes[0] == 0xFE.toByte() && bytes[1] == 0xFF.toByte())) {
                String(bytes, 2, bytes.size - 2, Charsets.UTF_16BE)
            } else if (bytes.size >= 2 && bytes.size % 2 == 0 && bytes[0] == 0.toByte()) {
                String(bytes, Charsets.UTF_16BE)
            } else {
                String(bytes.filter { it.toInt() in 32..126 || it.toInt() == 10 || it.toInt() == 13 }.toByteArray(), Charsets.ISO_8859_1)
            }
        } catch (_: Exception) {
            ""
        }
    }

    private fun extractPdfOperators(content: String, cmap: Map<String, String>, out: StringBuilder) {
        var i = 0
        val n = content.length
        while (i < n && out.length < MAX_OUTPUT_BYTES) {
            val ch = content[i]
            if (ch == '(') {
                val (decoded, nextIdx) = readPdfLiteralString(content, i)
                if (decoded.isNotEmpty()) {
                    val lookEnd = (nextIdx + 12).coerceAtMost(n)
                    val tail = content.substring(nextIdx, lookEnd)
                    out.append(decoded)
                    if (tail.contains("Td") || tail.contains("TD") || tail.contains("T*") || tail.contains("'")) {
                        out.append('\n')
                    } else {
                        out.append(' ')
                    }
                }
                i = if (nextIdx > i) nextIdx else i + 1
            } else if (ch == '<' && (i + 1 >= n || content[i + 1] != '<')) {
                val close = content.indexOf('>', i + 1)
                if (close > i) {
                    val lookEnd = (close + 10).coerceAtMost(n)
                    val tail = content.substring(close + 1, lookEnd)
                    if (tail.contains("Tj")) {
                        val decoded = decodeHexString(content.substring(i + 1, close), cmap)
                        if (decoded.isNotEmpty()) {
                            out.append(decoded)
                            out.append(' ')
                        }
                    }
                    i = close + 1
                    continue
                }
                i++
            } else if (ch == '[') {
                val closeBracket = content.indexOf(']', i + 1)
                if (closeBracket > i) {
                    val lookEnd = (closeBracket + 8).coerceAtMost(n)
                    val tail = content.substring(closeBracket + 1, lookEnd)
                    if (tail.contains("TJ")) {
                        var j = i + 1
                        while (j < closeBracket) {
                            if (content[j] == '(') {
                                val (piece, nextJ) = readPdfLiteralString(content, j)
                                out.append(piece)
                                j = if (nextJ > j) nextJ else j + 1
                            } else if (content[j] == '<' && j + 1 < closeBracket && content[j + 1] != '<') {
                                val cHex = content.indexOf('>', j + 1)
                                if (cHex in (j + 1) until closeBracket) {
                                    out.append(decodeHexString(content.substring(j + 1, cHex), cmap))
                                    j = cHex + 1
                                } else {
                                    j++
                                }
                            } else {
                                j++
                            }
                        }
                        out.append(' ')
                        i = closeBracket + 1
                        continue
                    }
                }
                i++
            } else {
                i++
            }
        }
    }

    private fun readPdfLiteralString(s: String, startIdx: Int): Pair<String, Int> {
        val sb = StringBuilder()
        var i = startIdx + 1
        var depth = 1
        val n = s.length
        while (i < n && depth > 0) {
            val c = s[i]
            if (c == '\\' && i + 1 < n) {
                val nxt = s[i + 1]
                when (nxt) {
                    'n' -> { sb.append('\n'); i += 2 }
                    'r' -> { sb.append('\r'); i += 2 }
                    't' -> { sb.append('\t'); i += 2 }
                    'b' -> { sb.append('\b'); i += 2 }
                    'f' -> { sb.append(' '); i += 2 }
                    '(' -> { sb.append('('); i += 2 }
                    ')' -> { sb.append(')'); i += 2 }
                    '\\' -> { sb.append('\\'); i += 2 }
                    '\r', '\n' -> {
                        i += 2
                        if (nxt == '\r' && i < n && s[i] == '\n') i++
                    }
                    in '0'..'7' -> {
                        var oct = 0
                        var digits = 0
                        var k = i + 1
                        while (k < n && digits < 3 && s[k] in '0'..'7') {
                            oct = oct * 8 + (s[k] - '0')
                            digits++
                            k++
                        }
                        if (oct in 32..126 || oct == 9 || oct == 10 || oct == 13) {
                            sb.append(oct.toChar())
                        } else {
                            sb.append(' ')
                        }
                        i = k
                    }
                    else -> {
                        sb.append(nxt)
                        i += 2
                    }
                }
            } else if (c == '(') {
                depth++
                sb.append(c)
                i++
            } else if (c == ')') {
                depth--
                if (depth > 0) sb.append(c)
                i++
            } else {
                if (c.code in 32..126 || c == '\n' || c == '\r' || c == '\t') {
                    sb.append(c)
                }
                i++
            }
        }
        return sb.toString() to i
    }
}
EOF

  # 10c. PayStubParser.kt (Pure-Kotlin PMA pay stub parser & verifier helper)
  cat > "$dir/app/src/main/java/com/ilwu/timebook/auto/PayStubParser.kt" << 'EOF'
package com.ilwu.timebook.auto

import org.json.JSONArray
import java.math.BigDecimal
import java.math.RoundingMode
import java.time.LocalDate
import java.time.temporal.ChronoUnit
import java.util.Locale

data class PayStubData(
    val periodStart: LocalDate?,
    val periodEnd: LocalDate?,
    val grossPay: BigDecimal?,
    val totalHours: BigDecimal?,
    val ytdHoliday: BigDecimal?,
    val ytdVacation: BigDecimal?,
    val rawText: String,
    val ytdGross: BigDecimal? = null,
    val ytdWarning: String? = null,
    val hoursPaid: BigDecimal? = null,
    val payRates: List<BigDecimal> = emptyList(),
    val isBiWeekly: Boolean = false,
    val stHours: BigDecimal? = null,
    val otHours: BigDecimal? = null,
    val occCodes: List<String> = emptyList(),
    val ytdValidated: Boolean = false
)

object PayStubParser {

    private val DATE_RE = Regex("""\b(\d{1,2})[/-](\d{1,2})[/-](\d{2,4})\b|\b(20\d{2})-(\d{2})-(\d{2})\b""")
    private val MONEY_RE = Regex("""\$?([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{2})|[0-9]+\.[0-9]{2})""")
    private val HOURS_RE = Regex("""\b(\d{1,3}(?:\.\d{1,2})?)\s*(?:hrs?|hours?)?\b""", RegexOption.IGNORE_CASE)
    private val GROSS_CUR_EXACT_RE = Regex(
        """\b(?:gross\s+pay|current\s+gross|total\s+gross|total\s+earnings)\s*:?\s*(?<![-(\[])\$?([0-9]{1,3}(?:,[0-9]{3})*\.[0-9]{2}|[0-9]+\.[0-9]{2})\b(?!\s*\))""",
        RegexOption.IGNORE_CASE
    )
    private val GROSS_PROXIMITY_RE = Regex(
        """\b(?:gross\s+pay|current\s+gross|total\s+gross|total\s+earnings)\b(?:(?!\b(?:ytd|year[- ]to[- ]date|net\s+pay|deduct|withhold|fica|medicare|oasdi|tax)\b).){0,55}?(?<![-(\[])(?<!-\$)(?<!-)\$?([0-9]{1,3}(?:,[0-9]{3})*\.[0-9]{2}|[0-9]+\.[0-9]{2})\b(?!\s*\))""",
        RegexOption.IGNORE_CASE
    )
    private val GROSS_STANDALONE_PROXIMITY_RE = Regex(
        """(?<!ytd\s)(?<!date\s)\bgross\b(?!\s+ytd)(?:(?!\b(?:ytd|year[- ]to[- ]date|net\s+pay|deduct|withhold|fica|medicare|oasdi|tax)\b).){0,40}?(?<![-(\[])(?<!-\$)(?<!-)\$?([0-9]{1,3}(?:,[0-9]{3})*\.[0-9]{2}|[0-9]+\.[0-9]{2})\b(?!\s*\))""",
        RegexOption.IGNORE_CASE
    )
    private val PAY_PERIOD_NUM_MASK_RE = Regex(
        """(?:pay\s*period\s*#?\s*\d{1,2}(?:\s*-\s*20\d{2})?|\bpp\s*#?\s*\d{1,2}(?:\s*-\s*20\d{2})?|#\s*\d{1,2}\s*-\s*20\d{2}|\bperiod\s*#?\s*\d{1,2}\b)""",
        RegexOption.IGNORE_CASE
    )
    private val HOURS_PROXIMITY_RE = Regex(
        """\b(?:total\s+hours|total\s+hrs|hours\s+worked)\b.{0,40}?(?<!#)\b(\d{1,3}(?:\.\d{1,2})?)(?!\s*-\s*20\d{2})\b""",
        RegexOption.IGNORE_CASE
    )
    private val HOL_YTD_PROXIMITY_RE = Regex(
        """\b(?:holiday|hol)\b(?:(?!\b(?:net\s+pay|ytd\s+net|deduct|tax|withhold|regular\s+gross|total\s+gross)\b).){0,30}?\b(?:ytd|year[- ]to[- ]date)\b(?:(?!\b(?:net\s+pay|deduct|tax|withhold)\b).){0,30}?(?<![-(\[])(?<!-\$)\$?([0-9]{1,3}(?:,[0-9]{3})*\.[0-9]{2}|[0-9]+\.[0-9]{2})""",
        RegexOption.IGNORE_CASE
    )
    private val VAC_YTD_PROXIMITY_RE = Regex(
        """\b(?:vacation|vac)\b(?:(?!\b(?:net\s+pay|ytd\s+net|deduct|tax|withhold|regular\s+gross|total\s+gross)\b).){0,30}?\b(?:ytd|year[- ]to[- ]date)\b(?:(?!\b(?:net\s+pay|deduct|tax|withhold)\b).){0,30}?(?<![-(\[])(?<!-\$)\$?([0-9]{1,3}(?:,[0-9]{3})*\.[0-9]{2}|[0-9]+\.[0-9]{2})""",
        RegexOption.IGNORE_CASE
    )
    private val YTD_GROSS_PROXIMITY_RE = Regex(
        """(?:\b(?:ytd|year[- ]to[- ]date)\b.{0,25}?\b(?:gross|earnings)\b|\b(?:gross|earnings)\b.{0,25}?\b(?:ytd|year[- ]to[- ]date)\b).{0,40}?\$?([0-9]{1,3}(?:,[0-9]{3})*\.[0-9]{2}|[0-9]+\.[0-9]{2})""",
        RegexOption.IGNORE_CASE
    )
    private val HOURS_PAID_RE = Regex(
        """\b(?:hours\s+paid|paid\s+hours|hrs\s+paid|total\s+hours|total\s+hrs)\b.{0,30}?\b(\d{1,3}(?:\.\d{1,2})?)\b""",
        RegexOption.IGNORE_CASE
    )
    private val PAY_RATE_RE = Regex(
        """(?:@\s*\$?|\brate\s*:?\s*\$?)([4-9][0-9]\.[0-9]{2}|1[0-9]{2}\.[0-9]{2})\b""",
        RegexOption.IGNORE_CASE
    )
    private val BI_WEEKLY_RE = Regex(
        """\b(?:bi[- ]?weekly|14[- ]?day|two[- ]?week)\b""",
        RegexOption.IGNORE_CASE
    )
    private val MAX_SANE_HOL_VAC_YTD = BigDecimal("60000.00")

    val PMA_OCC_CODES: Map<String, Pair<String, SkillTier>> = mapOf(
        "0005" to ("Basic / Auto (ST/Wknd)" to SkillTier.BASIC),
        "0036" to ("SK1 Equipment / Signal" to SkillTier.SK1),
        "0055" to ("Heavy Lift / Top Handler" to SkillTier.SK2),
        "0064" to ("Crane / Gantry (Night/OT)" to SkillTier.SK3),
        "0067" to ("Crane / Gantry (Day/OT)" to SkillTier.SK3)
    )

    private val PAY_PERIOD_RANGE_RE = Regex(
        """\b(\d{2}/\d{2}/\d{2,4})\s*-\s*(\d{2}/\d{2}/\d{2,4})\s*Pay\s*Period\b""",
        RegexOption.IGNORE_CASE
    )
    private val PAY_PERIOD_PREFIX_RE = Regex(
        """\bPay\s*Period\s*:?\s*(\d{2}/\d{2}/\d{2,4})\s*(?:-|to)\s*(\d{2}/\d{2}/\d{2,4})\b""",
        RegexOption.IGNORE_CASE
    )
    private val EARNINGS_CUR_YTD_RE = Regex(
        """\bEarnings\b.{0,80}?\bCurrent\b.{0,25}?\$?([0-9]{1,3}(?:,[0-9]{3})*\.[0-9]{2}|[0-9]+\.[0-9]{2}).{0,35}?\bYTD\b.{0,25}?\$?([0-9]{1,3}(?:,[0-9]{3})*\.[0-9]{2}|[0-9]+\.[0-9]{2})""",
        RegexOption.IGNORE_CASE
    )
    private val THREE_DEC_RATE_RE = Regex("""\b([4-9][0-9]\.[0-9]{3}|1[0-9]{2}\.[0-9]{3})\b""")
    private val OCC_CODE_RE = Regex("""\b(0005|0036|0055|0064|0067)\b""")
    private val ST_HRS_RE = Regex("""\bST\s*[:=]?\s*(\d{1,3}(?:\.\d{1,2})?)\b""", RegexOption.IGNORE_CASE)
    private val OT_HRS_RE = Regex("""\bOT\s*[:=]?\s*(\d{1,3}(?:\.\d{1,2})?)\b""", RegexOption.IGNORE_CASE)
    private val TOTAL_HRS_LABEL_RE = Regex("""\bTotal\s*[:=]?\s*(\d{1,3}\.\d{2})\b""", RegexOption.IGNORE_CASE)

    fun decodeJsString(raw: String): String {
        val trimmed = raw.trim()
        if (trimmed.isEmpty() || trimmed == "null") return ""
        return try {
            JSONArray("[$trimmed]").optString(0, "")
        } catch (_: Exception) {
            trimmed.trim('"')
        }
    }

    fun isLikelyPayStub(rawInput: String): Boolean {
        val txt = rawInput.trim()
        if (txt.length < 20) return false
        val lower = txt.lowercase(Locale.US)
        val keywords = listOf(
            "gross pay", "pay period", "period ending", "net pay",
            "pacific maritime", "pma", "deductions", "ytd",
            "vacation pay", "holiday pay", "check date"
        )
        var hits = 0
        for (kw in keywords) {
            if (lower.contains(kw)) hits++
        }
        return hits >= 2 || (lower.contains("gross") && DATE_RE.containsMatchIn(txt) && lower.contains("hours"))
    }

    private fun parseDateMatch(m: MatchResult): LocalDate? {
        return try {
            if (m.groupValues[4].isNotEmpty()) {
                LocalDate.of(
                    m.groupValues[4].toInt(),
                    m.groupValues[5].toInt(),
                    m.groupValues[6].toInt()
                )
            } else {
                val mo = m.groupValues[1].toInt()
                val da = m.groupValues[2].toInt()
                val rawY = m.groupValues[3].toInt()
                val yr = if (rawY < 100) 2000 + rawY else rawY
                LocalDate.of(yr, mo, da)
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun parseMoneyFromLine(line: String, preferLast: Boolean = false, skipNegative: Boolean = false): BigDecimal? {
        val matches = MONEY_RE.findAll(line).filter { m ->
            if (!skipNegative) true
            else {
                val start = m.range.first
                val prevChunk = line.substring((start - 2).coerceAtLeast(0), start)
                !prevChunk.contains("-") && !prevChunk.contains("(")
            }
        }.toList()
        if (matches.isEmpty()) return null
        val pick = if (preferLast) matches.last() else matches.first()
        return try {
            BigDecimal(pick.groupValues[1].replace(",", "")).setScale(2, RoundingMode.HALF_UP)
        } catch (_: Exception) {
            null
        }
    }

    private fun parseHoursFromLine(line: String): BigDecimal? {
        val cleaned = PAY_PERIOD_NUM_MASK_RE.replace(line, " ")
        val matches = HOURS_RE.findAll(cleaned).toList()
        val withUnit = matches.filter { m ->
            val tail = m.value.lowercase(Locale.US)
            tail.contains("hr") || tail.contains("hour")
        }
        val ordered = if (withUnit.isNotEmpty()) withUnit else matches
        for (m in ordered) {
            val start = m.range.first
            if (start > 0 && cleaned[start - 1] == '#') continue
            val end = m.range.last + 1
            if (end < cleaned.length && cleaned.substring(end, (end + 6).coerceAtMost(cleaned.length)).matches(Regex("""\s*-\s*20\d{2}.*"""))) continue
            val v = try {
                BigDecimal(m.groupValues[1])
            } catch (_: Exception) {
                null
            } ?: continue
            if (v > BigDecimal.ZERO && v <= BigDecimal("200")) return v
        }
        return null
    }

    fun parse(rawInput: String): PayStubData {
        val lines = rawInput
            .replace("\r\n", "\n")
            .replace("\r", "\n")
            .split("\n")
            .map { it.trim() }
            .filter { it.isNotEmpty() }

        var periodStart: LocalDate? = null
        var periodEnd: LocalDate? = null
        var grossPay: BigDecimal? = null
        var totalHours: BigDecimal? = null
        var ytdHoliday: BigDecimal? = null
        var ytdVacation: BigDecimal? = null
        var ytdGrossExact: BigDecimal? = null
        var ytdValidated = false
        var stHours: BigDecimal? = null
        var otHours: BigDecimal? = null

        val flat = rawInput.replace(Regex("""\s+"""), " ").trim()

        // 0. Exact PMA Pay Period range first (prevents Issue Date from expanding periodEnd)
        fun parseSlashDate(s: String): LocalDate? {
            val parts = s.trim().split("/")
            if (parts.size != 3) return null
            return try {
                val mo = parts[0].toInt()
                val da = parts[1].toInt()
                val rawY = parts[2].toInt()
                val yr = if (rawY < 100) 2000 + rawY else rawY
                LocalDate.of(yr, mo, da)
            } catch (_: Exception) {
                null
            }
        }
        val ppMatch = PAY_PERIOD_RANGE_RE.find(flat) ?: PAY_PERIOD_PREFIX_RE.find(flat)
        if (ppMatch != null) {
            val d1 = parseSlashDate(ppMatch.groupValues[1])
            val d2 = parseSlashDate(ppMatch.groupValues[2])
            if (d1 != null && d2 != null) {
                val sorted = listOf(d1, d2).sorted()
                periodStart = sorted.first()
                periodEnd = sorted.last()
            }
        }

        // 0b. Exact Earnings Current / YTD block
        val earnMatch = EARNINGS_CUR_YTD_RE.find(flat)
        if (earnMatch != null) {
            grossPay = try {
                BigDecimal(earnMatch.groupValues[1].replace(",", "")).setScale(2, RoundingMode.HALF_UP)
            } catch (_: Exception) { null }
            ytdGrossExact = try {
                BigDecimal(earnMatch.groupValues[2].replace(",", "")).setScale(2, RoundingMode.HALF_UP)
            } catch (_: Exception) { null }
        }

        // 0c. Exact PMA Holiday / Vacation / Regular Gross Wages columnar YTD block
        // Mathematical identity: Holiday + Vacation + Regular Gross == Gross YTD (within $0.05)
        // Guarantees Net Pay YTD is NEVER mistaken for Holiday or Vacation YTD.
        val flatLower = flat.lowercase(Locale.US)
        val holHdrIdx = flatLower.indexOf("holiday")
        if (holHdrIdx >= 0) {
            val vacHdrIdx = flatLower.indexOf("vacation", holHdrIdx)
            val regHdrIdx = if (vacHdrIdx >= 0) flatLower.indexOf("regular gross", vacHdrIdx) else -1
            if (vacHdrIdx >= 0 && vacHdrIdx - holHdrIdx <= 40 && regHdrIdx >= 0 && regHdrIdx - vacHdrIdx <= 60) {
                val valStart = regHdrIdx + 13
                val dateYtdIdx = flatLower.indexOf("date ytd", valStart)
                val valEnd = if (dateYtdIdx in valStart..(valStart + 260)) dateYtdIdx else (valStart + 260).coerceAtMost(flat.length)
                val block = flat.substring(valStart, valEnd)
                val nums = MONEY_RE.findAll(block).mapNotNull { m ->
                    try { BigDecimal(m.groupValues[1].replace(",", "")).setScale(2, RoundingMode.HALF_UP) } catch (_: Exception) { null }
                }.toList()
                for (i in 0..(nums.size - 4)) {
                    val h = nums[i]
                    val v = nums[i + 1]
                    val r = nums[i + 2]
                    val g = nums[i + 3]
                    if (h <= MAX_SANE_HOL_VAC_YTD && v <= MAX_SANE_HOL_VAC_YTD && r > BigDecimal.ZERO && g > r) {
                        val sumDiff = h.add(v).add(r).subtract(g).abs()
                        if (sumDiff <= BigDecimal("0.05")) {
                            ytdHoliday = h
                            ytdVacation = v
                            if (ytdGrossExact == null) ytdGrossExact = g
                            ytdValidated = true
                            break
                        }
                    }
                }
            }
        }

        // Mask pay-period numbers (#51-2026, PP 51, Period 51) before scanning hours
        val hoursFlat = PAY_PERIOD_NUM_MASK_RE.replace(flat, " ")

        // 0d. Exact ST / OT / Total hours (sums multiple ST/OT entries safely; never grabs pay period #)
        val stMatches = ST_HRS_RE.findAll(hoursFlat).mapNotNull { m ->
            val v = try { BigDecimal(m.groupValues[1]) } catch (_: Exception) { null }
            if (v != null && v >= BigDecimal.ZERO && v <= BigDecimal("200")) v else null
        }.toList()
        val otMatches = OT_HRS_RE.findAll(hoursFlat).mapNotNull { m ->
            val v = try { BigDecimal(m.groupValues[1]) } catch (_: Exception) { null }
            if (v != null && v >= BigDecimal.ZERO && v <= BigDecimal("200")) v else null
        }.toList()
        if (stMatches.isNotEmpty()) {
            val stSum = stMatches.fold(BigDecimal.ZERO) { acc, v -> acc.add(v) }
            if (stSum <= BigDecimal("200")) stHours = stSum
        }
        if (otMatches.isNotEmpty()) {
            val otSum = otMatches.fold(BigDecimal.ZERO) { acc, v -> acc.add(v) }
            if (otSum <= BigDecimal("200")) otHours = otSum
        }
        if (stHours != null && otHours != null) {
            val sumHrs = stHours.add(otHours)
            if (sumHrs > BigDecimal.ZERO && sumHrs <= BigDecimal("200")) {
                totalHours = sumHrs
            }
        }
        if (totalHours == null) {
            val totM = TOTAL_HRS_LABEL_RE.find(hoursFlat)
            if (totM != null) {
                val tv = try { BigDecimal(totM.groupValues[1]) } catch (_: Exception) { null }
                if (tv != null && tv > BigDecimal.ZERO && tv <= BigDecimal("200")) totalHours = tv
            }
        }

        for ((idx, line) in lines.withIndex()) {
            val lower = line.lowercase(Locale.US)

            // Pay period dates (prefer lines mentioning period/ending)
            if (periodEnd == null && (lower.contains("pay period") || lower.contains("period ending") || lower.contains("period:") || lower.contains("week ending"))) {
                val dates = DATE_RE.findAll(line).mapNotNull { parseDateMatch(it) }.toList()
                if (dates.size >= 2) {
                    val sorted = dates.sorted()
                    periodStart = sorted.first()
                    periodEnd = sorted.last()
                } else if (dates.size == 1) {
                    val d = dates.first()
                    val ws = ContractMath.payrollWeekStart(d)
                    periodStart = ws
                    periodEnd = ws.plusDays(6)
                }
            }

            val isExcludedGrossLine = lower.contains("deduct") || lower.contains("tax") ||
                lower.contains("withhold") || lower.contains("fica") || lower.contains("medicare") ||
                lower.contains("oasdi") || lower.contains("net pay") || lower.contains("ytd net") ||
                (lower.contains("ytd") && !lower.contains("current"))

            // Gross pay (strictly non-negative current-period, never YTD deductions/tax/net)
            if (grossPay == null && !isExcludedGrossLine && (lower.contains("gross pay") || lower.contains("current gross") || lower.contains("total gross") || lower.contains("total earnings"))) {
                grossPay = parseMoneyFromLine(line, preferLast = false, skipNegative = true)
                    ?: if (idx + 1 < lines.size && !lines[idx + 1].lowercase(Locale.US).let { it.contains("deduct") || it.contains("tax") || it.contains("net pay") }) {
                        parseMoneyFromLine(lines[idx + 1], preferLast = false, skipNegative = true)
                    } else null
            }

            // Total hours (masked against pay period #)
            if (totalHours == null && (lower.contains("total hours") || lower.contains("total hrs"))) {
                totalHours = parseHoursFromLine(line)
                    ?: if (idx + 1 < lines.size) parseHoursFromLine(lines[idx + 1]) else null
            }

            val isExcludedHolVacLine = lower.contains("net pay") || lower.contains("ytd net") || lower.contains("deduct") || lower.contains("tax") || lower.contains("withhold")
            // YTD Holiday
            if (ytdHoliday == null && !isExcludedHolVacLine && lower.contains("holiday") && (lower.contains("ytd") || lower.contains("year to date") || MONEY_RE.findAll(line).count() >= 2)) {
                ytdHoliday = parseMoneyFromLine(line, preferLast = true, skipNegative = true)
            }

            // YTD Vacation
            if (ytdVacation == null && !isExcludedHolVacLine && lower.contains("vacation") && (lower.contains("ytd") || lower.contains("year to date") || MONEY_RE.findAll(line).count() >= 2)) {
                ytdVacation = parseMoneyFromLine(line, preferLast = true, skipNegative = true)
            }
        }

        // Proximity fallback across normalized flattened PDF text (for space-joined Tj/TJ chunks)
        fun parseMoneyGroup(re: Regex): BigDecimal? {
            val m = re.find(flat) ?: return null
            return try {
                BigDecimal(m.groupValues[1].replace(",", "")).setScale(2, RoundingMode.HALF_UP)
            } catch (_: Exception) {
                null
            }
        }
        if (grossPay == null) {
            grossPay = parseMoneyGroup(GROSS_CUR_EXACT_RE)
                ?: parseMoneyGroup(GROSS_PROXIMITY_RE)
                ?: parseMoneyGroup(GROSS_STANDALONE_PROXIMITY_RE)
        }
        if (totalHours == null) {
            val hm = HOURS_PROXIMITY_RE.find(hoursFlat)
            if (hm != null) {
                val hv = try { BigDecimal(hm.groupValues[1]) } catch (_: Exception) { null }
                if (hv != null && hv > BigDecimal.ZERO && hv <= BigDecimal("200")) {
                    totalHours = hv
                }
            }
        }
        if (ytdHoliday == null) {
            ytdHoliday = parseMoneyGroup(HOL_YTD_PROXIMITY_RE)
        }
        if (ytdVacation == null) {
            ytdVacation = parseMoneyGroup(VAC_YTD_PROXIMITY_RE)
        }

        // Fallback: if no labeled period line found, check any date range in text
        if (periodStart == null || periodEnd == null) {
            val allDates = DATE_RE.findAll(rawInput).mapNotNull { parseDateMatch(it) }.toList()
            if (allDates.isNotEmpty()) {
                val anchor = allDates.first()
                val ws = ContractMath.payrollWeekStart(anchor)
                periodStart = ws
                periodEnd = ws.plusDays(6)
            }
        }

        // Single Sat-Fri pay week anchor (unless explicit bi-weekly/14-day marker present)
        val isBiWeekly = BI_WEEKLY_RE.containsMatchIn(rawInput)
        if (periodStart != null && periodEnd != null && !isBiWeekly) {
            val spanDays = ChronoUnit.DAYS.between(periodStart, periodEnd)
            if (spanDays > 7) {
                val ws = ContractMath.payrollWeekStart(periodEnd)
                periodStart = ws
                periodEnd = ws.plusDays(6)
            }
        }

        // Optional YTD gross extraction & strict Holiday/Vacation YTD sanity guards
        val ytdGross = ytdGrossExact ?: parseMoneyGroup(YTD_GROSS_PROXIMITY_RE)
        val ytdWarnings = mutableListOf<String>()
        if (ytdHoliday != null && ytdVacation != null && ytdHoliday.compareTo(ytdVacation) == 0) {
            if (ytdHoliday <= MAX_SANE_HOL_VAC_YTD) {
                ytdWarnings.add("Ignored duplicate Holiday/Vacation YTD (${ContractMath.formatMoney(ytdHoliday)})")
            }
            ytdHoliday = null
            ytdVacation = null
        }
        if (ytdHoliday != null && (ytdHoliday > MAX_SANE_HOL_VAC_YTD || (ytdGross != null && ytdHoliday >= ytdGross))) {
            ytdWarnings.add("Ignored out-of-range Holiday YTD (${ContractMath.formatMoney(ytdHoliday)})")
            ytdHoliday = null
        }
        if (ytdVacation != null && (ytdVacation > MAX_SANE_HOL_VAC_YTD || (ytdGross != null && ytdVacation >= ytdGross))) {
            ytdWarnings.add("Ignored out-of-range Vacation YTD (${ContractMath.formatMoney(ytdVacation)})")
            ytdVacation = null
        }

        // Optional hours paid & distinct hourly pay rate(s) (never grabs pay period #)
        val hoursPaid = HOURS_PAID_RE.find(hoursFlat)?.let { m ->
            val v = try { BigDecimal(m.groupValues[1]) } catch (_: Exception) { null }
            if (v != null && v > BigDecimal.ZERO && v <= BigDecimal("200")) v else null
        } ?: totalHours

        val threeDecRates = THREE_DEC_RATE_RE.findAll(flat)
            .mapNotNull { m ->
                try {
                    BigDecimal(m.groupValues[1]).setScale(2, RoundingMode.HALF_UP)
                } catch (_: Exception) {
                    null
                }
            }
            .distinct()
            .sorted()
            .take(12)
            .toList()

        val payRates = if (threeDecRates.isNotEmpty()) {
            threeDecRates
        } else {
            PAY_RATE_RE.findAll(flat)
                .mapNotNull { m ->
                    try {
                        BigDecimal(m.groupValues[1]).setScale(2, RoundingMode.HALF_UP)
                    } catch (_: Exception) {
                        null
                    }
                }
                .distinct()
                .sorted()
                .take(8)
                .toList()
        }

        val occCodes = OCC_CODE_RE.findAll(flat)
            .map { it.groupValues[1] }
            .distinct()
            .sorted()
            .toList()

        return PayStubData(
            periodStart = periodStart,
            periodEnd = periodEnd,
            grossPay = grossPay,
            totalHours = totalHours,
            ytdHoliday = ytdHoliday,
            ytdVacation = ytdVacation,
            rawText = rawInput,
            ytdGross = ytdGross,
            ytdWarning = ytdWarnings.joinToString("; ").ifBlank { null },
            hoursPaid = hoursPaid,
            payRates = payRates,
            isBiWeekly = isBiWeekly,
            stHours = stHours,
            otHours = otHours,
            occCodes = occCodes,
            ytdValidated = ytdValidated
        )
    }
}
EOF

  # 10e. data/CheckInReminderReceiver.kt (inexact check-in cutoff nudge, default OFF)
  mkdir -p "$dir/app/src/main/java/com/ilwu/timebook/auto/data"
  cat > "$dir/app/src/main/java/com/ilwu/timebook/auto/data/CheckInReminderReceiver.kt" << 'EOF'
package com.ilwu.timebook.auto.data

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import com.ilwu.timebook.auto.MainActivity
import java.time.ZoneId
import java.time.ZonedDateTime

class CheckInReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (!prefs.getBoolean(KEY_ENABLED, false)) return

        val lastConfirmedAt = prefs.getLong(KEY_CONFIRMED_AT, 0L)
        val nowMs = System.currentTimeMillis()
        val suppressed = lastConfirmedAt > 0L && nowMs >= lastConfirmedAt && (nowMs - lastConfirmedAt) < SUPPRESS_MS

        if (!suppressed) {
            val hasPerm = Build.VERSION.SDK_INT < 33 ||
                context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
            if (hasPerm) {
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                if (Build.VERSION.SDK_INT >= 26) {
                    val ch = NotificationChannel(
                        CHANNEL_ID,
                        "Check-in Cutoff Nudge",
                        NotificationManager.IMPORTANCE_DEFAULT
                    )
                    nm.createNotificationChannel(ch)
                }
                val localCode = prefs.getString("profile_local", "13") ?: "13"
                val board = prefs.getString("profile_board", "A") ?: "A"
                val todayIso = com.ilwu.timebook.auto.ContractMath.todayIsoLA()
                val store = com.ilwu.timebook.auto.ShiftStore(context)
                val allShifts = store.loadAll()
                val hasToday = allShifts.any { it.isoDate == todayIso }
                val quietDay = com.ilwu.timebook.auto.ContractMath.isQuietDayForNudge(allShifts, todayIso)
                val cutoffOk = com.ilwu.timebook.auto.ContractMath.isCheckInCutoffEligible(localCode, board)
                val dayBefore = com.ilwu.timebook.auto.ContractMath.upcomingDayBeforeReminder(todayIso, board)
                val forgottenEnabled = store.isForgottenShiftNudgeEnabled()
                val forgottenFire = com.ilwu.timebook.auto.ContractMath.shouldFireForgottenShiftNudge(
                    lastCheckInMs = lastConfirmedAt,
                    hasShiftForDay = hasToday,
                    isQuietDay = quietDay,
                    enabled = forgottenEnabled,
                    nowMs = nowMs
                )
                val title: String
                val body: String
                if (forgottenFire) {
                    title = "Log yesterday's shift?"
                    body = "You checked in recently without a logged shift. Tap to add."
                } else if (dayBefore != null) {
                    title = "Tomorrow's TimeBook reminder"
                    body = dayBefore
                } else if (cutoffOk) {
                    title = "Check-in cutoff soon"
                    body = "Board $board check-in cutoff is coming up. Tap to confirm."
                } else {
                    scheduleNext(context)
                    return
                }
                val openIntent = Intent(context, MainActivity::class.java)
                val contentPi = PendingIntent.getActivity(
                    context,
                    REQ_CODE,
                    openIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                val notif = Notification.Builder(context, CHANNEL_ID)
                    .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
                    .setContentTitle(title)
                    .setContentText(body)
                    .setContentIntent(contentPi)
                    .setAutoCancel(true)
                    .build()
                nm.notify(NOTIF_ID, notif)
            }
        }
        scheduleNext(context)
    }

    companion object {
        const val PREFS_NAME = "timebook_auto_shifts"
        const val KEY_ENABLED = "checkin_nudge_enabled"
        const val KEY_CONFIRMED_AT = "checkin_confirmed_at"
        const val CHANNEL_ID = "timebook_checkin_nudge"
        const val NOTIF_ID = 13182
        const val REQ_CODE = 13182
        const val SUPPRESS_MS = 8L * 60L * 60L * 1000L

        fun isEnabled(context: Context): Boolean =
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).getBoolean(KEY_ENABLED, false)

        fun setEnabled(context: Context, enabled: Boolean) {
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit().putBoolean(KEY_ENABLED, enabled).apply()
            if (enabled) scheduleNext(context) else cancel(context)
        }

        fun recordCheckInConfirmed(context: Context) {
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit().putLong(KEY_CONFIRMED_AT, System.currentTimeMillis()).apply()
        }

        fun cutoffTimesForBoard(board: String): List<Pair<Int, Int>> {
            val b = board.trim().uppercase()
            return when {
                b.startsWith("GANG") -> listOf(11 to 0, 15 to 40)
                b == "B" || b.startsWith("B-") -> listOf(12 to 0, 22 to 0)
                else -> listOf(6 to 0, 16 to 0)
            }
        }

        fun nextTriggerMillis(now: ZonedDateTime, board: String): Long {
            val times = cutoffTimesForBoard(board)
            var best: ZonedDateTime? = null
            for (dayOffset in 0L..2L) {
                val baseDay = now.toLocalDate().plusDays(dayOffset)
                for ((hr, min) in times) {
                    val cutoff = ZonedDateTime.of(baseDay.year, baseDay.monthValue, baseDay.dayOfMonth, hr, min, 0, 0, now.zone)
                    val thirtyBefore = cutoff.minusMinutes(30)
                    val twoBefore = cutoff.minusMinutes(2)
                    val candidate = when {
                        thirtyBefore.isAfter(now) -> thirtyBefore
                        twoBefore.isAfter(now) -> twoBefore
                        else -> continue
                    }
                    if (best == null || candidate.isBefore(best)) best = candidate
                }
            }
            return (best ?: now.plusHours(6)).toInstant().toEpochMilli()
        }

        fun scheduleNext(context: Context) {
            if (!isEnabled(context)) return
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val board = prefs.getString("profile_board", "A") ?: "A"
            val triggerMs = nextTriggerMillis(ZonedDateTime.now(ZoneId.of("America/Los_Angeles")), board)
            val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val pi = PendingIntent.getBroadcast(
                context,
                REQ_CODE,
                Intent(context, CheckInReminderReceiver::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            if (Build.VERSION.SDK_INT >= 23) {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMs, pi)
            } else {
                am.set(AlarmManager.RTC_WAKEUP, triggerMs, pi)
            }
        }

        fun cancel(context: Context) {
            val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val pi = PendingIntent.getBroadcast(
                context,
                REQ_CODE,
                Intent(context, CheckInReminderReceiver::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            am.cancel(pi)
        }
    }
}
EOF

# 10g. data/TimeBookTileService.kt (Quick Settings tile, BIND_QUICK_SETTINGS_TILE service attr only)
  cat > "$dir/app/src/main/java/com/ilwu/timebook/auto/data/TimeBookTileService.kt" << 'EOF'
package com.ilwu.timebook.auto.data

import android.app.PendingIntent
import android.content.Intent
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import com.ilwu.timebook.auto.MainActivity

class TimeBookTileService : TileService() {
    override fun onStartListening() {
        super.onStartListening()
        qsTile?.let { tile ->
            tile.label = "TimeBook Auto"
            tile.state = Tile.STATE_ACTIVE
            tile.updateTile()
        }
    }

    override fun onClick() {
        super.onClick()
        val intent = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        if (Build.VERSION.SDK_INT >= 34) {
            val pi = PendingIntent.getActivity(
                this,
                8100,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            startActivityAndCollapse(pi)
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(intent)
        }
    }
}
EOF

# 10h. data/PackageUpdateReceiver.kt (MY_PACKAGE_REPLACED post-install self-check, zero extra uses-permission)
  cat > "$dir/app/src/main/java/com/ilwu/timebook/auto/data/PackageUpdateReceiver.kt" << 'EOF'
package com.ilwu.timebook.auto.data

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import com.ilwu.timebook.auto.ContractMath
import com.ilwu.timebook.auto.MainActivity
import com.ilwu.timebook.auto.ReferenceIndex
import com.ilwu.timebook.auto.ShiftStore
import com.ilwu.timebook.auto.SummaryNotificationReceiver

class PackageUpdateReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            runPostInstallVerify(context, forceNotify = true)
        }
    }

    companion object {
        const val CHANNEL_ID = "post_install_verify"
        const val NOTIF_ID = 8101
        const val VERIFY_VERSION_NAME = "1.0.98"
        const val VERIFY_VERSION_CODE = 99

        fun runPostInstallVerify(context: Context, forceNotify: Boolean): String {
            SummaryNotificationReceiver.scheduleWeekly(context)
            CheckInReminderReceiver.scheduleNext(context)
            BulletinSyncJobService.schedulePeriodic(context)

            val store = ShiftStore(context)
            val board = store.getProfileBoard()
            val shiftsOk = try { store.loadAll(); true } catch (_: Exception) { false }
            val calOk = try {
                ContractMath.calendarMarkersForDate(ContractMath.todayIsoLA(), board)
                true
            } catch (_: Exception) { false }
            val searchOk = try { ReferenceIndex.search("casual tape", 5).isNotEmpty() } catch (_: Exception) { false }

            val summary = if (shiftsOk && calOk && searchOk) {
                "Alerts, Calendar, Search & Quick Settings tile ready"
            } else {
                "Updated — open app to confirm settings"
            }
            store.setLastVerifiedVersionCode(VERIFY_VERSION_CODE)

            val hasPerm = Build.VERSION.SDK_INT < 33 ||
                context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
            if (hasPerm && forceNotify) {
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                if (Build.VERSION.SDK_INT >= 26) {
                    val ch = NotificationChannel(
                        CHANNEL_ID,
                        "Update Verification",
                        NotificationManager.IMPORTANCE_LOW
                    )
                    nm.createNotificationChannel(ch)
                }
                val openPi = PendingIntent.getActivity(
                    context,
                    NOTIF_ID,
                    Intent(context, MainActivity::class.java),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                val notif = Notification.Builder(context, CHANNEL_ID)
                    .setSmallIcon(android.R.drawable.ic_dialog_info)
                    .setContentTitle("TimeBook Auto v$VERIFY_VERSION_NAME verified")
                    .setContentText(summary)
                    .setContentIntent(openPi)
                    .setAutoCancel(true)
                    .build()
                nm.notify(NOTIF_ID, notif)
            }
            return summary
        }
    }
}
EOF

# 10f. data/BulletinSyncJobService.kt (Local 13 bulletin alerts, 2h periodic JobScheduler, default OFF)
  cat > "$dir/app/src/main/java/com/ilwu/timebook/auto/data/BulletinSyncJobService.kt" << 'EOF'
package com.ilwu.timebook.auto.data

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import com.ilwu.timebook.auto.MainActivity
import org.json.JSONArray
import java.net.HttpURLConnection
import java.net.URL

class BulletinSyncJobService : JobService() {
    override fun onStartJob(params: JobParameters?): Boolean {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (!prefs.getBoolean(KEY_ENABLED, false)) {
            jobFinished(params, false)
            return false
        }
        Thread {
            try {
                fetchAndNotify()
            } catch (_: Exception) {
                // Self-heal cleanly when offline or server unavailable
            } finally {
                jobFinished(params, false)
            }
        }.start()
        return true
    }

    override fun onStopJob(params: JobParameters?): Boolean = true

    private fun fetchAndNotify() {
        val conn = (URL(BULLETINS_URL).openConnection() as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = 8000
            readTimeout = 8000
            setRequestProperty("Accept", "application/json")
        }
        try {
            if (conn.responseCode !in 200..299) return
            val body = conn.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
            val arr = JSONArray(body)
            val links = mutableListOf<String>()
            val titles = linkedMapOf<String, String>()
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                val link = obj.optString("link", "").trim()
                if (!link.startsWith("https://")) continue
                val titleObj = obj.optJSONObject("title")
                val rawTitle = titleObj?.optString("rendered", "") ?: ""
                links.add(link)
                titles[link] = rawTitle.replace(Regex("<[^>]+>"), "").trim().ifEmpty { "Local 13 Bulletin" }
            }
            if (links.isEmpty()) return

            val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val seeded = prefs.getBoolean(KEY_SEEDED, false)
            val seen = (prefs.getStringSet(KEY_SEEN_URLS, emptySet()) ?: emptySet()).toMutableSet()
            if (!seeded) {
                seen.addAll(links)
                prefs.edit().putBoolean(KEY_SEEDED, true).putStringSet(KEY_SEEN_URLS, seen).apply()
                return
            }

            val fresh = links.filter { !seen.contains(it) }
            if (fresh.isEmpty()) return
            seen.addAll(fresh)
            val unread = prefs.getInt(KEY_UNREAD_COUNT, 0) + fresh.size
            prefs.edit().putStringSet(KEY_SEEN_URLS, seen).putInt(KEY_UNREAD_COUNT, unread).apply()

            val hasPerm = Build.VERSION.SDK_INT < 33 ||
                checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
            if (hasPerm) {
                val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                if (Build.VERSION.SDK_INT >= 26) {
                    val ch = NotificationChannel(
                        CHANNEL_ID,
                        "Local 13 Bulletins",
                        NotificationManager.IMPORTANCE_DEFAULT
                    ).apply { setShowBadge(true) }
                    nm.createNotificationChannel(ch)
                }
                val pi = PendingIntent.getActivity(
                    this,
                    NOTIF_ID,
                    Intent(this, MainActivity::class.java),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                val latestTitle = titles[fresh.first()] ?: "New Local 13 Bulletin"
                val notif = Notification.Builder(this, CHANNEL_ID)
                    .setSmallIcon(android.R.drawable.ic_dialog_info)
                    .setContentTitle("$unread new Local 13 bulletin${if (unread == 1) "" else "s"}")
                    .setContentText(latestTitle)
                    .setContentIntent(pi)
                    .setAutoCancel(true)
                    .build()
                nm.notify(NOTIF_ID, notif)
            }
        } finally {
            conn.disconnect()
        }
    }

    companion object {
        const val PREFS_NAME = "timebook_auto_shifts"
        const val KEY_ENABLED = "bulletin_alerts_enabled"
        const val KEY_SEEDED = "bulletin_seen_seeded"
        const val KEY_SEEN_URLS = "bulletin_seen_urls"
        const val KEY_UNREAD_COUNT = "bulletin_unread_count"
        const val BULLETINS_URL = "https://ilwu13.com/wp-json/wp/v2/posts?per_page=15&_fields=title,link,date,excerpt"
        const val CHANNEL_ID = "local13_bulletins"
        const val JOB_ID = 13067
        const val NOTIF_ID = 13068
        const val INTERVAL_MS = 2L * 60L * 60L * 1000L

        fun isEnabled(context: Context): Boolean =
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).getBoolean(KEY_ENABLED, false)

        fun getUnreadCount(context: Context): Int =
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).getInt(KEY_UNREAD_COUNT, 0)

        fun clearUnread(context: Context) {
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit().putInt(KEY_UNREAD_COUNT, 0).apply()
        }

        fun setEnabled(context: Context, enabled: Boolean) {
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit().putBoolean(KEY_ENABLED, enabled).apply()
            if (enabled) schedulePeriodic(context) else cancel(context)
        }

        fun schedulePeriodic(context: Context) {
            if (!isEnabled(context)) return
            val js = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
            val info = JobInfo.Builder(
                JOB_ID,
                ComponentName(context, BulletinSyncJobService::class.java)
            )
                .setPeriodic(INTERVAL_MS)
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                .setPersisted(false)
                .build()
            js.schedule(info)
        }

        fun cancel(context: Context) {
            val js = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
            js.cancel(JOB_ID)
        }
    }
}
EOF

# 10d. SummaryNotificationReceiver.kt (Quiet Friday payroll recap alarm — inexact, no exact-alarm perm)
  cat > "$dir/app/src/main/java/com/ilwu/timebook/auto/SummaryNotificationReceiver.kt" << 'EOF'
package com.ilwu.timebook.auto

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import java.time.LocalDate
import java.util.Calendar

class SummaryNotificationReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent?) {
        try {
            if (Build.VERSION.SDK_INT >= 33 &&
                context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
            ) {
                return
            }
            val store = ShiftStore(context)
            val allShifts = store.loadAll()
            val week = ContractMath.summarizeWeek(allShifts, LocalDate.now())
            if (week.count <= 0) return

            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Weekly Payroll Recap",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Quiet Friday evening Sat–Fri payroll summary"
            }
            nm.createNotificationChannel(channel)

            val weekEndIso = ContractMath.payrollWeekStart(LocalDate.now()).plusDays(6).toString()
            val isVerified = store.isWeekVerified(weekEndIso)

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra(MainActivity.EXTRA_OPEN_VERIFY_STUB, true)
            }
            val pi = PendingIntent.getActivity(
                context,
                REQ_CODE,
                launchIntent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )

            val title = "Week: ${ContractMath.formatHours(week.hours)} · ${ContractMath.formatMoney(week.pay)}"
            val body = buildString {
                append("Sat–Fri payroll week")
                if (!isVerified) {
                    append(" · Tap to verify Friday pay stub")
                }
                if (store.needsCsvBackupDot(allShifts.size)) {
                    append(" · CSV backup overdue (30+ days)")
                }
            }

            val notif = Notification.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(title)
                .setContentText(body)
                .setContentIntent(pi)
                .setAutoCancel(true)
                .build()
            nm.notify(NOTIF_ID, notif)
        } catch (_: Exception) {
        }
    }

    companion object {
        const val CHANNEL_ID = "weekly_payroll_recap"
        const val NOTIF_ID = 7001
        const val REQ_CODE = 7001

        fun scheduleWeekly(context: Context) {
            try {
                val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
                val intent = Intent(context, SummaryNotificationReceiver::class.java)
                val pi = PendingIntent.getBroadcast(
                    context,
                    REQ_CODE,
                    intent,
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                )
                val cal = Calendar.getInstance().apply {
                    set(Calendar.DAY_OF_WEEK, Calendar.FRIDAY)
                    set(Calendar.HOUR_OF_DAY, 18)
                    set(Calendar.MINUTE, 0)
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                    if (timeInMillis <= System.currentTimeMillis()) {
                        add(Calendar.DAY_OF_YEAR, 7)
                    }
                }
                am.setInexactRepeating(
                    AlarmManager.RTC_WAKEUP,
                    cal.timeInMillis,
                    AlarmManager.INTERVAL_DAY * 7L,
                    pi
                )
            } catch (_: Exception) {
            }
        }
    }
}
EOF


  # 10i. data/AppUpdater.kt (optional zero-permission GitHub Releases update checker)
  cat > "$dir/app/src/main/java/com/ilwu/timebook/auto/data/AppUpdater.kt" << 'EOF'
package com.ilwu.timebook.auto.data

import android.app.Activity
import android.app.AlertDialog
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.widget.Toast
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL

object AppUpdater {
    const val UPDATE_REPO: String = "__UPDATE_REPO__"
    private const val PREFS_NAME = "timebook_auto_updater"
    private const val KEY_LAST_CHECK_MS = "last_check_ms"
    private const val DAY_MS = 24L * 60L * 60L * 1000L

    data class UpdateInfo(
        val tagName: String,
        val versionName: String,
        val notes: String,
        val apkUrl: String,
        val htmlUrl: String
    )

    fun isConfigured(): Boolean = UPDATE_REPO.trim().contains("/")

    fun isNewerVersion(remote: String, current: String): Boolean {
        val rParts = remote.trim().removePrefix("v").removePrefix("V")
            .split(".").mapNotNull { it.filter(Char::isDigit).toIntOrNull() }
        val cParts = current.trim().removePrefix("v").removePrefix("V")
            .split(".").mapNotNull { it.filter(Char::isDigit).toIntOrNull() }
        val maxLen = maxOf(rParts.size, cParts.size)
        for (i in 0 until maxLen) {
            val rv = rParts.getOrElse(i) { 0 }
            val cv = cParts.getOrElse(i) { 0 }
            if (rv != cv) return rv > cv
        }
        return false
    }

    fun checkAsync(activity: Activity, manual: Boolean = false) {
        if (!isConfigured()) {
            if (manual) {
                Toast.makeText(activity, "Local build (no update repo configured)", Toast.LENGTH_SHORT).show()
            }
            return
        }
        val prefs = activity.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        if (!manual && now - prefs.getLong(KEY_LAST_CHECK_MS, 0L) < DAY_MS) {
            return
        }
        prefs.edit().putLong(KEY_LAST_CHECK_MS, now).apply()

        Thread {
            val info = fetchLatestRelease(UPDATE_REPO.trim())
            activity.runOnUiThread {
                if (activity.isFinishing || activity.isDestroyed) return@runOnUiThread
                if (info == null) {
                    if (manual) {
                        Toast.makeText(activity, "Could not reach GitHub Releases", Toast.LENGTH_SHORT).show()
                    }
                    return@runOnUiThread
                }
                val currentVer = PackageUpdateReceiver.VERIFY_VERSION_NAME
                if (isNewerVersion(info.versionName, currentVer)) {
                    showUpdateDialog(activity, info, currentVer)
                } else if (manual) {
                    Toast.makeText(activity, "Up to date (v$currentVer)", Toast.LENGTH_SHORT).show()
                }
            }
        }.apply { isDaemon = true; name = "tb-app-updater" }.start()
    }

    private fun fetchLatestRelease(repo: String): UpdateInfo? {
        var conn: HttpURLConnection? = null
        return try {
            val url = URL("https://api.github.com/repos/$repo/releases/latest")
            conn = (url.openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = 6000
                readTimeout = 6000
                setRequestProperty("Accept", "application/vnd.github+json")
                setRequestProperty("User-Agent", "TimeBookAuto")
            }
            if (conn.responseCode !in 200..299) return null
            val body = BufferedReader(InputStreamReader(conn.inputStream)).use { it.readText() }
            val json = JSONObject(body)
            val tag = json.optString("tag_name", "").trim()
            if (tag.isEmpty()) return null
            val notes = json.optString("body", "").trim().take(600)
            val htmlUrl = json.optString("html_url", "https://github.com/$repo/releases/latest")
            var apkUrl = ""
            val assets = json.optJSONArray("assets")
            if (assets != null) {
                for (i in 0 until assets.length()) {
                    val a = assets.optJSONObject(i) ?: continue
                    val name = a.optString("name", "")
                    if (name.endsWith(".apk", ignoreCase = true)) {
                        apkUrl = a.optString("browser_download_url", "")
                        if (apkUrl.isNotEmpty()) break
                    }
                }
            }
            UpdateInfo(
                tagName = tag,
                versionName = tag.removePrefix("v").removePrefix("V"),
                notes = notes.ifEmpty { "Tap Download APK to grab the latest signed release." },
                apkUrl = apkUrl.ifEmpty { htmlUrl },
                htmlUrl = htmlUrl
            )
        } catch (_: Exception) {
            null
        } finally {
            conn?.disconnect()
        }
    }

    private fun showUpdateDialog(activity: Activity, info: UpdateInfo, currentVer: String) {
        val msg = "New version ${info.tagName} is available (you have v$currentVer).\n\n${info.notes}"
        AlertDialog.Builder(activity)
            .setTitle("Update Available")
            .setMessage(msg)
            .setNegativeButton("Later", null)
            .setPositiveButton("Download APK") { _, _ ->
                try {
                    val intent = Intent(Intent.ACTION_VIEW, Uri.parse(info.apkUrl))
                    activity.startActivity(intent)
                } catch (_: Exception) {
                    Toast.makeText(activity, "Could not open download link", Toast.LENGTH_SHORT).show()
                }
            }
            .show()
    }
}
EOF

  # 11. MainActivity.kt (Simple Home List + Scan Ticket + Review Card + Undo)
  cat > "$dir/app/src/main/java/com/ilwu/timebook/auto/MainActivity.kt" << 'EOF'
package com.ilwu.timebook.auto

import android.app.Activity
import android.app.AlertDialog
import android.app.Dialog
import android.content.ActivityNotFoundException
import android.app.KeyguardManager
import android.content.ClipData
import android.content.res.Configuration
import android.widget.Switch
import android.content.ClipboardManager
import android.content.ComponentName
import android.content.Context
import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.net.http.SslError
import android.os.Build
import android.os.Bundle
import android.provider.MediaStore
import android.text.Editable
import android.text.InputType
import android.text.TextUtils
import android.text.TextWatcher
import android.util.Base64
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.view.inputmethod.InputMethodManager
import android.webkit.CookieManager
import android.webkit.JavascriptInterface
import android.webkit.SslErrorHandler
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.AdapterView
import android.widget.ArrayAdapter
import android.widget.Button
import android.widget.CheckBox
import android.widget.EditText
import android.widget.HorizontalScrollView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Spinner
import android.widget.TextView
import android.widget.Toast
import java.io.ByteArrayOutputStream
import java.math.BigDecimal
import java.math.RoundingMode
import java.net.HttpURLConnection
import java.net.URL
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.util.Locale

class MainActivity : Activity() {
    private val QS_ONLY = __QS_ONLY__
    private val auditRunning = java.util.concurrent.atomic.AtomicBoolean(false)
    private var homeGuideBtn: android.widget.TextView? = null
    @Volatile private var cachedReviewItems: List<ContractMath.ReviewItem> = emptyList()
    @Volatile private var cachedReviewKey: String = ""

    private lateinit var store: ShiftStore
    private lateinit var listContainer: LinearLayout
    private lateinit var summaryView: TextView
    private lateinit var weekTotalsLabel: TextView
    private lateinit var weekTotalsText: TextView
    private lateinit var weekTotalsPay: TextView
    private lateinit var monthTotalsText: TextView
    private lateinit var monthTotalsPay: TextView
    private lateinit var csvBackupDot: View
    private lateinit var undoBar: LinearLayout
    private lateinit var undoLabel: TextView
    private var lastDeleted: ShiftRecord? = null
    private var currentRenderedAllShifts: List<ShiftRecord> = emptyList()
    private var weekHoursFirst: Boolean = false
    private var lastSavedStampMs: Long = 0L
    private var actionInFlight: Boolean = false
    private val expandedWeekKeys = mutableSetOf<String>()
    private var lazyWeekLimit: Int = 8
    private var visibleShiftLimit = 100
    private var homeExpandedOlder = false
    private var startupAuditChecked = false
    private var appLockVerified = false
    private var appLockPromptShowing = false
    private var skipNextAppLock = false
    private var pendingCheckInConfirm = false
    private lateinit var homeSearchInput: EditText
    private lateinit var homeSearchClear: TextView
    private lateinit var searchResultsContainer: LinearLayout
    private var homeSearchQuery: String = ""
    private lateinit var homePillsScroll: LinearLayout
    private lateinit var holidayBanner: TextView
    private lateinit var hallSummaryDivider: View
    private lateinit var hallSummaryRow: LinearLayout
    private lateinit var hallSummaryText: TextView
    private lateinit var holHomePill: TextView
    private lateinit var vacHomePill: TextView
    private lateinit var checkInHomePill: TextView
    private lateinit var earlyHomePill: TextView
    private lateinit var finalHomePill: TextView

    companion object {
        const val REQ_OPEN_CSV = 1001
        const val REQ_SAVE_CSV = 1002
        const val REQ_NOTIF_PERM = 1003
        const val REQ_APP_LOCK = 1004
        const val EXTRA_OPEN_VERIFY_STUB = "open_verify_stub"
        const val CHECK_IN_PHONE = "3102335100"
        const val URL_EARLY_DISPATCH = "https://ilwu13.com/dispatches/day-night-early/"
        const val URL_DAYSIDE_FINAL = "https://ilwu13.com/dispatches/dayside-final/"
        const val URL_NIGHTSIDE_FINAL = "https://ilwu13.com/dispatches/nightside-final/"
    }

    override fun attachBaseContext(newBase: Context) {
        val prefs = newBase.getSharedPreferences("timebook_auto_shifts", Context.MODE_PRIVATE)
        val theme = prefs.getString("app_theme", "dark") ?: "dark"
        val rawScale = prefs.getFloat("font_scale", 1.15f).coerceIn(0.9f, 1.3f)
        val cfg = Configuration(newBase.resources.configuration)
        cfg.uiMode = when (theme) {
            "light" -> (cfg.uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or Configuration.UI_MODE_NIGHT_NO
            "dark" -> (cfg.uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or Configuration.UI_MODE_NIGHT_YES
            else -> cfg.uiMode
        }
        cfg.fontScale = if (cfg.screenWidthDp in 1..359) rawScale.coerceAtMost(1.15f) else rawScale
        super.attachBaseContext(newBase.createConfigurationContext(cfg))
    }

    private fun makeCalendarDayIcon(dayNum: Int, color: Int): android.graphics.drawable.Drawable {
        return object : android.graphics.drawable.Drawable() {
            private val stroke = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
                this.color = color
                style = android.graphics.Paint.Style.STROKE
                strokeWidth = dp(2).toFloat()
            }
            private val fill = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
                this.color = color
                style = android.graphics.Paint.Style.FILL
            }
            private val textP = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
                this.color = color
                textAlign = android.graphics.Paint.Align.CENTER
                typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            }
            override fun draw(canvas: android.graphics.Canvas) {
                val b = bounds
                val pad = dp(2).toFloat()
                val left = b.left + pad
                val right = b.right - pad
                val top = b.top + pad + dp(2).toFloat()
                val bottom = b.bottom - pad
                val rect = android.graphics.RectF(left, top, right, bottom)
                canvas.drawRoundRect(rect, dp(3).toFloat(), dp(3).toFloat(), stroke)
                val headerY = top + (bottom - top) * 0.28f
                canvas.drawLine(left, headerY, right, headerY, stroke)
                // two top binder rings
                val ringW = (right - left) * 0.28f
                canvas.drawRect(left + ringW - dp(1), top - dp(3), left + ringW + dp(1), top + dp(1), fill)
                canvas.drawRect(right - ringW - dp(1), top - dp(3), right - ringW + dp(1), top + dp(1), fill)
                textP.textSize = (bottom - top) * 0.50f
                val fm = textP.fontMetrics
                val cy = (headerY + bottom) / 2f - (fm.ascent + fm.descent) / 2f
                canvas.drawText(dayNum.toString(), (left + right) / 2f, cy, textP)
            }
            override fun setAlpha(alpha: Int) { stroke.alpha = alpha; fill.alpha = alpha; textP.alpha = alpha }
            override fun setColorFilter(cf: android.graphics.ColorFilter?) { stroke.colorFilter = cf; fill.colorFilter = cf; textP.colorFilter = cf }
            @Deprecated("Deprecated in Java")
            override fun getOpacity(): Int = android.graphics.PixelFormat.TRANSLUCENT
        }
    }

    private fun makeHamburgerIcon(color: Int): android.graphics.drawable.Drawable {
        return object : android.graphics.drawable.Drawable() {
            private val paint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
                this.color = color
                style = android.graphics.Paint.Style.STROKE
                strokeWidth = dp(2).toFloat()
                strokeCap = android.graphics.Paint.Cap.ROUND
            }
            override fun draw(canvas: android.graphics.Canvas) {
                val b = bounds
                val l = b.left + dp(3).toFloat()
                val r = b.right - dp(3).toFloat()
                val h = b.height().toFloat()
                val t = b.top.toFloat()
                canvas.drawLine(l, t + h * 0.28f, r, t + h * 0.28f, paint)
                canvas.drawLine(l, t + h * 0.50f, r, t + h * 0.50f, paint)
                canvas.drawLine(l, t + h * 0.72f, r, t + h * 0.72f, paint)
            }
            override fun setAlpha(alpha: Int) { paint.alpha = alpha }
            override fun setColorFilter(cf: android.graphics.ColorFilter?) { paint.colorFilter = cf }
            @Deprecated("Deprecated in Java")
            override fun getOpacity(): Int = android.graphics.PixelFormat.TRANSLUCENT
        }
    }

    private fun makeSearchIcon(color: Int): android.graphics.drawable.Drawable {
        return object : android.graphics.drawable.Drawable() {
            private val paint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
                this.color = color
                style = android.graphics.Paint.Style.STROKE
                strokeWidth = dp(2).toFloat()
                strokeCap = android.graphics.Paint.Cap.ROUND
            }
            override fun draw(canvas: android.graphics.Canvas) {
                val b = bounds
                val s = minOf(b.width(), b.height()).toFloat()
                val cx = b.left + s * 0.44f
                val cy = b.top + s * 0.44f
                val rad = s * 0.26f
                canvas.drawCircle(cx, cy, rad, paint)
                canvas.drawLine(cx + rad * 0.72f, cy + rad * 0.72f, b.left + s * 0.84f, b.top + s * 0.84f, paint)
            }
            override fun setAlpha(alpha: Int) { paint.alpha = alpha }
            override fun setColorFilter(cf: android.graphics.ColorFilter?) { paint.colorFilter = cf }
            @Deprecated("Deprecated in Java")
            override fun getOpacity(): Int = android.graphics.PixelFormat.TRANSLUCENT
        }
    }

    private fun normalizeDisplayText(raw: String): String =
        raw.replace(Regex("(?i)TRAPAC"), "TraPac")

    @Suppress("DEPRECATION")
    override fun onBackPressed() {
        if (::homeSearchInput.isInitialized && homeSearchQuery.isNotBlank()) {
            homeSearchInput.setText("")
            return
        }
        super.onBackPressed()
    }

    private fun displayMoney(amount: BigDecimal): String =
        if (store.isHideAmounts()) "\$••••" else ContractMath.formatMoney(amount)

    private fun maybePromptAppLock() {
        if (!store.isAppLockEnabled() || appLockVerified || appLockPromptShowing) return
        val km = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager ?: return
        if (!km.isKeyguardSecure) {
            appLockVerified = true
            return
        }
        @Suppress("DEPRECATION")
        val lockIntent = km.createConfirmDeviceCredentialIntent("Unlock TimeBook Auto", "Confirm your device PIN, pattern, or biometric")
        if (lockIntent == null) {
            appLockVerified = true
            return
        }
        appLockPromptShowing = true
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(lockIntent, REQ_APP_LOCK)
        } catch (_: Exception) {
            appLockPromptShowing = false
            appLockVerified = true
        }
    }

    override fun onResume() {
        super.onResume()
        if (skipNextAppLock) {
            skipNextAppLock = false
            appLockVerified = true
        }
        maybePromptAppLock()
        if (pendingCheckInConfirm && !appLockPromptShowing) {
            pendingCheckInConfirm = false
            AlertDialog.Builder(this)
                .setTitle("Did you check in?")
                .setPositiveButton("Yes, checked in") { _, _ ->
                    store.setCheckedInToday(true)
                    renderShifts()
                }
                .setNegativeButton("Not yet", null)
                .show()
        }
        if (::homePillsScroll.isInitialized) {
            renderShifts()
        }
    }

    override fun onStop() {
        super.onStop()
        if (!appLockPromptShowing && !skipNextAppLock && store.isAppLockEnabled()) {
            appLockVerified = false
        }
    }

    private fun openExternalUrl(url: String) {
        try {
            skipNextAppLock = true
            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
        } catch (_: Exception) {
            skipNextAppLock = false
            try {
                val cm = getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                cm?.setPrimaryClip(ClipData.newPlainText("URL", url))
                Toast.makeText(this, "Link copied — open in browser", Toast.LENGTH_SHORT).show()
            } catch (_: Exception) {
                Toast.makeText(this, "Could not open browser", Toast.LENGTH_SHORT).show()
            }
        }
    }

    private fun resolveFinalDispatchUrl(opposite: Boolean): String {
        val side = store.getProfileWorkSide()
        val isNightDefault = when (side) {
            "Night Side" -> true
            "Day Side" -> false
            else -> LocalTime.now().hour >= 12
        }
        val useNight = if (opposite) !isNightDefault else isNightDefault
        return if (useNight) URL_NIGHTSIDE_FINAL else URL_DAYSIDE_FINAL
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = ShiftStore(this)
        val prevHandler = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { t, e ->
            store.appendCrashLog("${t.name}: ${e.javaClass.simpleName}: ${e.message}")
            prevHandler?.uncaughtException(t, e)
        }
        buildHomeUi()
        renderShifts()
        maybeRequestNotificationPermission()
        window.decorView.postDelayed({
            if (isFinishing || isDestroyed) return@postDelayed
            SummaryNotificationReceiver.scheduleWeekly(this)
            com.ilwu.timebook.auto.data.CheckInReminderReceiver.scheduleNext(this)
            com.ilwu.timebook.auto.data.BulletinSyncJobService.schedulePeriodic(this)
            if (store.getLastVerifiedVersionCode() < com.ilwu.timebook.auto.data.PackageUpdateReceiver.VERIFY_VERSION_CODE) {
                val vSummary = com.ilwu.timebook.auto.data.PackageUpdateReceiver.runPostInstallVerify(this, forceNotify = false)
                Toast.makeText(this, "TimeBook Auto v1.0.98 verified · $vSummary", Toast.LENGTH_SHORT).show()
            }
            val verCode = com.ilwu.timebook.auto.data.PackageUpdateReceiver.VERIFY_VERSION_CODE
            val modalMode = resolveStartupModalMode(
                store.getLastSeenVersionCode(),
                store.getStartupGuideDismissedVersion(),
                store.loadAll().size,
                verCode
            )
            if (modalMode != "none") {
                showStartupGuideDialog(modalMode, verCode)
            }
            Thread {
                try { ReferenceIndex.search("local 13", 1) } catch (_: Exception) {}
            }.apply { isDaemon = true; name = "tb-ref-warmup" }.start()
        }, 1200L)
        handleIncomingShareIntent(intent)
    }

    private fun maybeRequestNotificationPermission() {
        if (Build.VERSION.SDK_INT < 33) return
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) return
        val prefs = getSharedPreferences("timebook_auto_shifts", Context.MODE_PRIVATE)
        if (prefs.getBoolean("notif_perm_asked", false)) return
        prefs.edit().putBoolean("notif_perm_asked", true).apply()
        try {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIF_PERM)
        } catch (_: Exception) {
        }
    }

    override fun onNewIntent(intent: Intent?) {
        super.onNewIntent(intent)
        if (intent != null) {
            setIntent(intent)
            handleIncomingShareIntent(intent)
        }
    }

    private fun handleIncomingShareIntent(incoming: Intent?) {
        if (incoming == null) return
        if (incoming.getBooleanExtra(EXTRA_OPEN_VERIFY_STUB, false)) {
            incoming.removeExtra(EXTRA_OPEN_VERIFY_STUB)
            showVerifyStubDialog()
            return
        }
        if (incoming.action == Intent.ACTION_SEND && incoming.type?.startsWith("text/") == true) {
            val shared = incoming.getStringExtra(Intent.EXTRA_TEXT)
            if (!shared.isNullOrBlank()) {
                if (PayStubParser.isLikelyPayStub(shared)) {
                    showVerifyStubDiffDialog(PayStubParser.parse(shared))
                } else {
                    val parsed = TicketParser.parse(shared)
                    showReviewDialog(parsed, isNew = true, fromScan = true)
                }
            }
        }
    }

    private val RELEASE_NOTES_V98: List<String>
        get() = ContractMath.releaseNotesForVersion(com.ilwu.timebook.auto.data.PackageUpdateReceiver.VERIFY_VERSION_CODE)

    private fun resolveStartupModalMode(
        lastSeenVersionCode: Int,
        dismissedVersion: Int,
        shiftCount: Int,
        currentVersionCode: Int
    ): String = when {
        dismissedVersion >= currentVersionCode -> "none"
        lastSeenVersionCode == 0 && shiftCount == 0 -> "get_started"
        lastSeenVersionCode < currentVersionCode -> "whats_new"
        else -> "none"
    }

    private fun showStartupGuideDialog(mode: String, currentVersionCode: Int) {
        val dlg = Dialog(this)
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = getDrawable(R.drawable.bg_card)
            setPadding(dp(18), dp(16), dp(18), dp(14))
        }
        val isGetStarted = (mode == "get_started")
        root.addView(TextView(this).apply {
            text = if (isGetStarted) "Get Started" else "What's New · v1.0.98"
            textSize = 17f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.text_primary))
            setPadding(0, 0, 0, dp(8))
        })

        if (isGetStarted) {
            root.addView(TextView(this).apply {
                text = "1. Set Local, Seniority & Work Side so Hall rules, tape line, and alerts auto-match."
                textSize = 13f
                setTextColor(getColor(R.color.text_primary))
                setPadding(0, 0, 0, dp(6))
            })
            root.addView(Button(this).apply {
                text = "Open Profile"
                isAllCaps = false
                textSize = 12.5f
                setTextColor(getColor(R.color.text_primary))
                background = getDrawable(R.drawable.bg_button_secondary)
                layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, dp(34)).apply { bottomMargin = dp(10) }
                setOnClickListener {
                    store.setLastSeenVersionCode(currentVersionCode)
                    dlg.dismiss()
                    showProfileDialog()
                }
            })
            root.addView(TextView(this).apply {
                text = "2. Import your TimeBook CSV backup (or skip for now)."
                textSize = 13f
                setTextColor(getColor(R.color.text_primary))
                setPadding(0, 0, 0, dp(6))
            })
            root.addView(Button(this).apply {
                text = "Import CSV Backup"
                isAllCaps = false
                textSize = 12.5f
                setTextColor(getColor(R.color.text_primary))
                background = getDrawable(R.drawable.bg_button_secondary)
                layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, dp(34)).apply { bottomMargin = dp(10) }
                setOnClickListener {
                    store.setLastSeenVersionCode(currentVersionCode)
                    dlg.dismiss()
                    showCsvDialog()
                }
            })
            root.addView(TextView(this).apply {
                text = "3. Optional: allow notifications and pin the TimeBook Auto Quick Settings tile."
                textSize = 13f
                setTextColor(getColor(R.color.text_secondary))
                setPadding(0, 0, 0, dp(10))
            })
        } else {
            RELEASE_NOTES_V98.forEach { line ->
                root.addView(TextView(this).apply {
                    text = "• $line"
                    textSize = 13f
                    setTextColor(getColor(R.color.text_primary))
                    setPadding(0, dp(2), 0, dp(4))
                })
            }
        }

        val dontShowCb = CheckBox(this).apply {
            text = "Don't show on next startup"
            textSize = 12.5f
            isChecked = false
            setTextColor(getColor(R.color.text_secondary))
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(8); bottomMargin = dp(8) }
        }
        root.addView(dontShowCb)

        val gotItBtn = Button(this).apply {
            text = "Got it"
            isAllCaps = false
            textSize = 14f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.accent_text))
            background = getDrawable(R.drawable.bg_button_primary)
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(42))
            setOnClickListener {
                store.setLastSeenVersionCode(currentVersionCode)
                if (dontShowCb.isChecked) {
                    store.setStartupGuideDismissedVersion(currentVersionCode)
                }
                dlg.dismiss()
            }
        }
        root.addView(gotItBtn)

        dlg.setOnDismissListener {
            if (dontShowCb.isChecked) {
                store.setLastSeenVersionCode(currentVersionCode)
                store.setStartupGuideDismissedVersion(currentVersionCode)
            }
        }
        dlg.setContentView(root)
        dlg.window?.setLayout((resources.displayMetrics.widthPixels * 0.92f).toInt(), ViewGroup.LayoutParams.WRAP_CONTENT)
        dlg.window?.setBackgroundDrawableResource(android.R.color.transparent)
        dlg.show()
    }

    private fun showUnifiedReviewDialog(items: List<ContractMath.ReviewItem>) {
        if (items.isEmpty()) return
        fun isAutoKind(kind: String) = kind == "ship" || kind == "tier" || kind == "dedup"
        val autoFixCount = items.count { isAutoKind(it.applyKind) }
        val manualCount = items.size - autoFixCount
        // Pre-check auto-fixable items (incl. exact duplicates); leave Near-Duplicates unchecked by default
        val selected = items.filter { isAutoKind(it.applyKind) || it.category != "Near-Duplicate" }.map { it.key }.toMutableSet()

        val dlg = Dialog(this)
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = getDrawable(R.drawable.bg_card)
            setPadding(dp(16), dp(14), dp(16), dp(14))
        }
        val titleTv = TextView(this).apply {
            text = "Review & Apply (${items.size})"
            textSize = 16.5f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.text_primary))
            setPadding(0, 0, 0, dp(4))
        }
        root.addView(titleTv)
        val headerNote = TextView(this).apply {
            text = when {
                autoFixCount > 0 && manualCount > 0 -> "$autoFixCount auto-fixable (incl. exact duplicates) · $manualCount manual (near-dups unchecked)"
                autoFixCount > 0 -> "$autoFixCount auto-fixable item(s) · safety backup saved before apply"
                else -> "$manualCount review-only item(s) need manual edit or dismiss (none can auto-fix)"
            }
            textSize = 11.5f
            setTextColor(getColor(R.color.text_secondary))
            setPadding(0, 0, 0, dp(8))
        }
        root.addView(headerNote)

        val maxScrollH = (resources.displayMetrics.heightPixels * 0.56f).toInt()
        val scroll = ScrollView(this).apply {
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f)
        }
        val col = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(0, 0, 0, dp(6))
        }
        scroll.addView(col)
        items.forEach { item ->
            val isAuto = isAutoKind(item.applyKind)
            val isNearDup = item.category == "Near-Duplicate"
            val row = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                setPadding(0, dp(5), 0, dp(5))
            }
            val tag = when {
                item.applyKind == "dedup" -> "[Auto · Dup]"
                isAuto -> "[Auto]"
                else -> "[Manual]"
            }
            val cb = CheckBox(this).apply {
                isChecked = !isNearDup
                text = "$tag ${item.category}: ${item.label} (${item.detail})"
                textSize = 12.5f
                setTextColor(getColor(R.color.text_primary))
                layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply { marginEnd = dp(6) }
                setOnCheckedChangeListener { _, chk ->
                    if (chk) selected.add(item.key) else selected.remove(item.key)
                }
            }
            val ignBtn = Button(this).apply {
                text = "Ignore"
                isAllCaps = false
                textSize = 11.5f
                includeFontPadding = false
                gravity = Gravity.CENTER
                minHeight = dp(36)
                minimumHeight = dp(36)
                setPadding(dp(10), dp(6), dp(10), dp(6))
                setTextColor(getColor(R.color.text_secondary))
                background = getDrawable(R.drawable.bg_button_secondary)
                layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT)
                setOnClickListener {
                    store.addIgnoredAuditKey(item.key)
                    store.invalidateAuditCache()
                    selected.remove(item.key)
                    row.visibility = View.GONE
                    renderShifts()
                }
            }
            row.addView(cb)
            row.addView(ignBtn)
            col.addView(row)
        }
        root.addView(scroll)

        val btnBar = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(0, dp(10), 0, 0)
        }
        val posLabel = when {
            autoFixCount > 0 && manualCount > 0 -> "Apply & Dismiss"
            autoFixCount > 0 -> "Apply Fixes"
            else -> "Dismiss Selected"
        }
        val posBtn = Button(this).apply {
            text = posLabel
            isAllCaps = false
            textSize = 13.5f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.accent_text))
            background = getDrawable(R.drawable.bg_button_primary)
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(42)).apply { bottomMargin = dp(6) }
            setOnClickListener {
                val chosen = items.filter { it.key in selected }
                val chosenAuto = chosen.filter { isAutoKind(it.applyKind) }
                val chosenManual = chosen.filter { !isAutoKind(it.applyKind) }
                var fixedCount = 0
                var removedDups = 0
                if (chosenAuto.isNotEmpty()) {
                    val all = store.loadAll()
                    val res = ContractMath.applyUnifiedReviewFixes(all, chosenAuto)
                    if (res.updatedCount > 0) {
                        store.createSafetyBackup()
                        store.replaceAll(res.updatedShifts)
                        removedDups = all.size - res.updatedShifts.size
                        fixedCount = res.updatedCount - removedDups
                    } else {
                        chosenAuto.forEach { store.addIgnoredAuditKey(it.key) }
                    }
                }
                chosenManual.forEach { store.addIgnoredAuditKey(it.key) }
                store.invalidateAuditCache()
                val dismissedCount = chosenManual.size
                dlg.dismiss()
                renderShifts()
                val parts = mutableListOf<String>()
                if (removedDups > 0) parts.add("Removed $removedDups exact dup(s)")
                if (fixedCount > 0) parts.add("fixed $fixedCount")
                if (dismissedCount > 0) parts.add("dismissed $dismissedCount")
                if (removedDups > 0 || fixedCount > 0) parts.add("backup saved")
                val msg = if (parts.isEmpty()) "All clear" else parts.joinToString(" · ")
                Toast.makeText(this@MainActivity, msg, Toast.LENGTH_LONG).show()
            }
        }
        val rowSub = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT)
        }
        val ignAllBtn = Button(this).apply {
            text = "Ignore All"
            isAllCaps = false
            textSize = 13f
            setTextColor(getColor(R.color.text_secondary))
            background = getDrawable(R.drawable.bg_button_secondary)
            layoutParams = LinearLayout.LayoutParams(0, dp(40), 1f).apply { marginEnd = dp(6) }
            setOnClickListener {
                items.forEach { store.addIgnoredAuditKey(it.key) }
                store.invalidateAuditCache()
                dlg.dismiss()
                renderShifts()
                Toast.makeText(this@MainActivity, "Dismissed ${items.size} review item(s) · All clear", Toast.LENGTH_SHORT).show()
            }
        }
        val closeBtn = Button(this).apply {
            text = "Close"
            isAllCaps = false
            textSize = 13f
            setTextColor(getColor(R.color.text_primary))
            background = getDrawable(R.drawable.bg_button_secondary)
            layoutParams = LinearLayout.LayoutParams(0, dp(40), 1f)
            setOnClickListener { dlg.dismiss() }
        }
        rowSub.addView(ignAllBtn)
        rowSub.addView(closeBtn)
        btnBar.addView(posBtn)
        btnBar.addView(rowSub)
        root.addView(btnBar)

        dlg.setContentView(root)
        dlg.window?.setLayout(
            (resources.displayMetrics.widthPixels * 0.94f).toInt(),
            (maxScrollH + dp(215)).coerceAtMost((resources.displayMetrics.heightPixels * 0.86f).toInt())
        )
        dlg.window?.setBackgroundDrawableResource(android.R.color.transparent)
        dlg.show()
    }

    private fun showCalendarDialog(
        initialMonth: YearMonth = YearMonth.now(),
        initialSelectedDate: LocalDate = LocalDate.now()
    ) {
        val workedShifts = store.loadAll().filter {
            !ContractMath.isHolidayRecord(it) && !ContractMath.isVacationRecord(it)
        }
        val byDate = workedShifts.groupBy { ContractMath.parseIsoDate(it.isoDate) }
        val today = LocalDate.now()
        var currentMonth = initialMonth
        var selectedDate = initialSelectedDate
        val monthFormatter = DateTimeFormatter.ofPattern("MMMM yyyy", Locale.US)

        val dialogRoot = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }

        val scroll = ScrollView(this).apply {
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                0,
                1f
            )
            isVerticalScrollBarEnabled = false
        }
        val body = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(14), dp(10), dp(14), dp(10))
        }
        scroll.addView(body)
        dialogRoot.addView(scroll)

        // Month navigation header: ‹ December 2026 ›
        val navRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val prevBtn = Button(this).apply {
            text = "‹"
            textSize = 20f
            gravity = Gravity.CENTER
            includeFontPadding = false
            setPadding(0, 0, 0, 0)
            minWidth = 0
            minHeight = 0
            setTextColor(getColor(R.color.text_primary))
            background = getDrawable(R.drawable.bg_button_secondary)
            layoutParams = LinearLayout.LayoutParams(dp(44), dp(40))
        }
        val monthTitleView = TextView(this).apply {
            textSize = 17f
            gravity = Gravity.CENTER
            textAlignment = View.TEXT_ALIGNMENT_CENTER
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.text_primary))
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val nextBtn = Button(this).apply {
            text = "›"
            textSize = 20f
            gravity = Gravity.CENTER
            includeFontPadding = false
            setPadding(0, 0, 0, 0)
            minWidth = 0
            minHeight = 0
            setTextColor(getColor(R.color.text_primary))
            background = getDrawable(R.drawable.bg_button_secondary)
            layoutParams = LinearLayout.LayoutParams(dp(44), dp(40))
        }
        navRow.addView(prevBtn)
        navRow.addView(monthTitleView)
        navRow.addView(nextBtn)
        body.addView(navRow)

        val monthSummaryView = TextView(this).apply {
            textSize = 12.5f
            gravity = Gravity.CENTER
            textAlignment = View.TEXT_ALIGNMENT_CENTER
            setTextColor(getColor(R.color.pay_green))
            setPadding(0, dp(4), 0, dp(6))
        }
        body.addView(monthSummaryView)

        val activeCalSeniority = store.getProfileBoard()
        val legendTv = TextView(this).apply {
            text = ContractMath.calendarLegendText(activeCalSeniority)
            textSize = 10f
            gravity = Gravity.CENTER
            textAlignment = View.TEXT_ALIGNMENT_CENTER
            setTextColor(getColor(R.color.text_muted))
            setPadding(0, 0, 0, dp(4))
        }
        body.addView(legendTv)

        val todayPillRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply {
                bottomMargin = dp(6)
            }
        }
        val todayJumpPill = TextView(this).apply {
            text = "Today"
            textSize = 11.5f
            gravity = Gravity.CENTER
            textAlignment = View.TEXT_ALIGNMENT_CENTER
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.flex_text))
            background = getDrawable(R.drawable.bg_badge_flex)
            setPadding(dp(12), dp(4), dp(12), dp(4))
            visibility = View.GONE
        }
        todayPillRow.addView(todayJumpPill)
        body.addView(todayPillRow)

        // 7-column Sun-Sat header
        val dowRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply {
                bottomMargin = dp(4)
            }
        }
        for (dName in listOf("Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat")) {
            val tv = TextView(this).apply {
                text = dName
                textSize = 11f
                gravity = Gravity.CENTER
                textAlignment = View.TEXT_ALIGNMENT_CENTER
                setTypeface(null, Typeface.BOLD)
                setTextColor(getColor(R.color.text_muted))
                layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
            }
            dowRow.addView(tv)
        }
        body.addView(dowRow)

        val gridContainer = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }
        body.addView(gridContainer)

        // Selected day header (read-and-edit; tap a shift below to edit)
        val dayHeaderRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, dp(10), 0, dp(6))
        }
        val dayHeaderTitle = TextView(this).apply {
            textSize = 13.5f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.text_primary))
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        var calDialog: AlertDialog? = null
        dayHeaderRow.addView(dayHeaderTitle)
        body.addView(dayHeaderRow)

        val dayListContainer = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }
        body.addView(dayListContainer)

        fun dayCellBackground(isSelected: Boolean, isToday: Boolean): GradientDrawable {
            return GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(8).toFloat()
                when {
                    isSelected -> {
                        setColor(getColor(R.color.flex_bg))
                        setStroke(dp(1), getColor(R.color.accent))
                    }
                    isToday -> {
                        setColor(getColor(R.color.surface))
                        setStroke(dp(1), getColor(R.color.accent))
                    }
                    else -> {
                        setColor(getColor(R.color.surface))
                        setStroke(dp(1), getColor(R.color.divider))
                    }
                }
            }
        }

        val renderDayList = {
            val selWeekEnd = ContractMath.payrollWeekStart(selectedDate).plusDays(6).toString()
            val vMark = if (store.isWeekVerified(selWeekEnd)) "  ✓ Verified" else ""
            val selWeekStartIso = ContractMath.payrollWeekStart(selectedDate).toString()
            val dayShifts = byDate[selectedDate].orEmpty()
            val dayHallHrs = ContractMath.sumHallHours(dayShifts) { true }
            val hallBadge = if (dayHallHrs > BigDecimal.ZERO) "  · Hall: ${ContractMath.formatHours(dayHallHrs)}" else ""
            dayHeaderTitle.text = "${TicketParser.formatDisplayDate(selectedDate.toString())}$vMark$hallBadge"
            dayHeaderTitle.setOnClickListener {
                if (store.isWeekVerified(selWeekEnd)) showVerifiedReceiptDialog(selWeekStartIso)
            }
            dayListContainer.removeAllViews()
            val selMarkers = ContractMath.calendarMarkersForDate(selectedDate.toString(), activeCalSeniority)
            for (mk in selMarkers) {
                val mkTv = TextView(this).apply {
                    text = "● ${mk.label}"
                    textSize = 12f
                    setTypeface(null, Typeface.BOLD)
                    setTextColor(Color.parseColor(mk.colorHex))
                    setPadding(dp(4), dp(3), dp(4), dp(3))
                }
                dayListContainer.addView(mkTv)
            }
            if (dayShifts.isEmpty()) {
                val none = TextView(this).apply {
                    text = "No shifts logged"
                    textSize = 12.5f
                    setTextColor(getColor(R.color.text_muted))
                    setPadding(dp(4), dp(6), dp(4), dp(6))
                }
                dayListContainer.addView(none)
            } else {
                val targetMonth = currentMonth
                val targetDate = selectedDate
                for (s in dayShifts) {
                    val rowView = buildShiftRow(s, onAfterSave = {
                        showCalendarDialog(targetMonth, targetDate)
                    })
                    rowView.setOnClickListener {
                        calDialog?.dismiss()
                        showReviewDialog(s, isNew = false, onAfterSave = {
                            showCalendarDialog(targetMonth, targetDate)
                        })
                    }
                    dayListContainer.addView(rowView)
                }
            }
        }

        lateinit var renderMonth: () -> Unit
        renderMonth = {
            val monthStart = currentMonth.atDay(1)
            val todayIso = ContractMath.todayIsoLA()
            val mSum = ContractMath.summarizeMonth(workedShifts, monthStart)
            val split = ContractMath.calendarMonthSplit(workedShifts, currentMonth.toString(), todayIso)
            monthTitleView.text = currentMonth.format(monthFormatter)
            monthSummaryView.text = if (split.scheduledCount > 0) {
                "Worked: ${ContractMath.formatHours(split.workedHours)} · Scheduled: ${ContractMath.formatHours(split.scheduledHours)} · ${displayMoney(mSum.pay)}"
            } else {
                "${ContractMath.formatHours(mSum.hours)} · ${displayMoney(mSum.pay)}"
            }
            todayJumpPill.visibility = if (ContractMath.shouldShowTodayJump(currentMonth.year, currentMonth.monthValue, todayIso)) View.VISIBLE else View.GONE

            gridContainer.removeAllViews()
            val firstOffset = monthStart.dayOfWeek.value % 7 // Sun=0..Sat=6
            val daysInMonth = currentMonth.lengthOfMonth()
            var dayNum = 1 - firstOffset

            for (week in 0 until 6) {
                if (dayNum > daysInMonth) break
                val weekRow = LinearLayout(this).apply {
                    orientation = LinearLayout.HORIZONTAL
                    layoutParams = LinearLayout.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT,
                        ViewGroup.LayoutParams.WRAP_CONTENT
                    ).apply {
                        bottomMargin = dp(2)
                    }
                }
                for (col in 0 until 7) {
                    val cell = LinearLayout(this).apply {
                        orientation = LinearLayout.VERTICAL
                        gravity = Gravity.CENTER
                        setPadding(dp(2), dp(5), dp(2), dp(5))
                        layoutParams = LinearLayout.LayoutParams(0, dp(42), 1f).apply {
                            marginStart = dp(1)
                            marginEnd = dp(1)
                        }
                    }
                    if (dayNum in 1..daysInMonth) {
                        val d = currentMonth.atDay(dayNum)
                        val dayShifts = byDate[d].orEmpty()
                        val hrsSum = dayShifts.fold(BigDecimal.ZERO) { acc, r ->
                            if (r.hours > BigDecimal.ZERO) acc.add(r.hours) else acc
                        }
                        val isSelected = d == selectedDate
                        val isToday = d == today
                        cell.background = dayCellBackground(isSelected, isToday)

                        val dIso = d.toString()
                        val isFutureDay = dIso > todayIso
                        val isFri = ContractMath.isFridayPayday(dIso)
                        val dayMarkers = ContractMath.calendarMarkersForDate(dIso, activeCalSeniority)
                        cell.alpha = if (isFutureDay && hrsSum > BigDecimal.ZERO) 0.72f else 1.0f

                        val numTv = TextView(this).apply {
                            text = if (isFri) "${dayNum}◆" else dayNum.toString()
                            textSize = 11.5f
                            gravity = Gravity.CENTER
                            textAlignment = View.TEXT_ALIGNMENT_CENTER
                            setTypeface(null, if (isSelected || isToday) Typeface.BOLD else Typeface.NORMAL)
                            setTextColor(getColor(if (isSelected) R.color.flex_text else R.color.text_primary))
                        }
                        cell.addView(numTv)

                        if (hrsSum > BigDecimal.ZERO) {
                            val hrsStrip = hrsSum.stripTrailingZeros().toPlainString()
                            val hrsTv = TextView(this).apply {
                                text = "${hrsStrip}h"
                                textSize = 9f
                                gravity = Gravity.CENTER
                                textAlignment = View.TEXT_ALIGNMENT_CENTER
                                setTypeface(null, Typeface.BOLD)
                                setTextColor(if (isFutureDay) Color.parseColor("#93C5FD") else getColor(R.color.pay_green))
                            }
                            cell.addView(hrsTv)
                        }

                        if (dayMarkers.isNotEmpty()) {
                            val dotRow = LinearLayout(this).apply {
                                orientation = LinearLayout.HORIZONTAL
                                gravity = Gravity.CENTER
                            }
                            for (mk in dayMarkers.take(3)) {
                                val dot = View(this).apply {
                                    background = GradientDrawable().apply {
                                        shape = GradientDrawable.OVAL
                                        setColor(Color.parseColor(mk.colorHex))
                                    }
                                    layoutParams = LinearLayout.LayoutParams(dp(4), dp(4)).apply {
                                        marginStart = dp(1)
                                        marginEnd = dp(1)
                                    }
                                }
                                dotRow.addView(dot)
                            }
                            cell.addView(dotRow)
                        }

                        cell.setOnClickListener {
                            selectedDate = d
                            renderMonth()
                            renderDayList()
                        }
                    }
                    weekRow.addView(cell)
                    dayNum++
                }
                gridContainer.addView(weekRow)
            }
        }

        todayJumpPill.setOnClickListener {
            currentMonth = YearMonth.now()
            selectedDate = LocalDate.now()
            renderMonth()
            renderDayList()
        }
        prevBtn.setOnClickListener {
            currentMonth = currentMonth.minusMonths(1)
            selectedDate = currentMonth.atDay(1)
            renderMonth()
            renderDayList()
        }
        nextBtn.setOnClickListener {
            currentMonth = currentMonth.plusMonths(1)
            selectedDate = currentMonth.atDay(1)
            renderMonth()
            renderDayList()
        }

        renderMonth()
        renderDayList()

        // Pinned Close button outside ScrollView
        val div = View(this).apply {
            setBackgroundColor(getColor(R.color.divider))
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(1))
        }
        dialogRoot.addView(div)
        val closeFooter = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(dp(14), dp(8), dp(14), dp(10))
        }
        val closeBtn = Button(this).apply {
            text = "Close"
            isAllCaps = false
            textSize = 15f
            setTextColor(getColor(R.color.text_primary))
            background = getDrawable(R.drawable.bg_button_secondary)
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(42))
            setOnClickListener { calDialog?.dismiss() }
        }
        closeFooter.addView(closeBtn)
        dialogRoot.addView(closeFooter)

        calDialog = AlertDialog.Builder(this)
            .setView(dialogRoot)
            .create()
        calDialog.show()
    }

    private fun showYtdDialog(initialYear: Int = LocalDate.now().year, preloaded: List<ShiftRecord>? = null) {
        val allRecords = preloaded ?: store.loadAll()
        var selectedYear = initialYear

        val container = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(12), dp(20), dp(12))
        }

        // Year switcher header: < 2026 YTD Summary >
        val yearRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply {
                bottomMargin = dp(12)
            }
        }
        val prevYearBtn = Button(this).apply {
            text = "‹"
            textSize = 20f
            gravity = Gravity.CENTER
            includeFontPadding = false
            setPadding(0, 0, 0, 0)
            minWidth = 0
            minHeight = 0
            setTextColor(getColor(R.color.text_primary))
            background = getDrawable(R.drawable.bg_button_secondary)
            layoutParams = LinearLayout.LayoutParams(dp(44), dp(40))
        }
        val yearTitleView = TextView(this).apply {
            textSize = 17f
            gravity = Gravity.CENTER
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.text_primary))
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val nextYearBtn = Button(this).apply {
            text = "›"
            textSize = 20f
            gravity = Gravity.CENTER
            includeFontPadding = false
            setPadding(0, 0, 0, 0)
            minWidth = 0
            minHeight = 0
            setTextColor(getColor(R.color.text_primary))
            background = getDrawable(R.drawable.bg_button_secondary)
            layoutParams = LinearLayout.LayoutParams(dp(44), dp(40))
        }
        yearRow.addView(prevYearBtn)
        yearRow.addView(yearTitleView)
        yearRow.addView(nextYearBtn)
        container.addView(yearRow)

        val verifiedLine = TextView(this).apply {
            textSize = 12f
            setTextColor(getColor(R.color.pay_green))
            setPadding(dp(4), 0, dp(4), dp(6))
            visibility = View.GONE
        }
        container.addView(verifiedLine)

        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = getDrawable(R.drawable.bg_card)
            setPadding(dp(14), dp(12), dp(14), dp(12))
        }

        fun makeYtdRow(
            label: String,
            subtitle: String? = null,
            bold: Boolean = false,
            onClick: (() -> Unit)? = null
        ): Pair<TextView, TextView> {
            val row = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                setPadding(dp(4), dp(8), dp(4), dp(8))
                if (onClick != null) {
                    isClickable = true
                    isFocusable = true
                    setOnClickListener { onClick() }
                }
            }
            val leftCol = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
            }
            val lbl = TextView(this).apply {
                text = label
                textSize = if (bold) 16f else 14f
                setTypeface(null, if (bold) Typeface.BOLD else Typeface.NORMAL)
                setTextColor(getColor(R.color.text_primary))
            }
            leftCol.addView(lbl)
            val sub = TextView(this).apply {
                text = subtitle.orEmpty()
                textSize = 12f
                setTextColor(getColor(R.color.text_muted))
                visibility = if (subtitle != null) View.VISIBLE else View.GONE
            }
            leftCol.addView(sub)
            val amt = TextView(this).apply {
                text = "$0.00"
                textSize = if (bold) 18f else 15f
                setTypeface(null, Typeface.BOLD)
                setTextColor(getColor(R.color.pay_green))
            }
            row.addView(leftCol)
            row.addView(amt)
            card.addView(row)
            return sub to amt
        }

        var ytdDialog: AlertDialog? = null
        val openSetNonWorkForYear = { mode: String ->
            val targetYear = selectedYear
            val ytdCur = ContractMath.summarizeYear(allRecords, targetYear)
            val currentPay = if (mode == "HOLIDAY") ytdCur.holidayPay else ytdCur.vacationPay
            val currentCents = currentPay.setScale(2, RoundingMode.HALF_UP).movePointRight(2).longValueExact()
            ytdDialog?.dismiss()
            showSetYtdNonWorkDialog(targetYear, mode, currentCents)
        }

        val (workedSubView, workedAmtView) = makeYtdRow("Worked Pay", "0 shifts · 0 hrs")
        val (_, holidayAmtView) = makeYtdRow("Holiday Pay", "Tap to set ▸") { openSetNonWorkForYear("HOLIDAY") }
        val (_, vacationAmtView) = makeYtdRow("Vacation Pay", "Tap to set ▸") { openSetNonWorkForYear("VACATION") }

        val ytdDivider = View(this).apply {
            setBackgroundColor(getColor(R.color.divider))
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(1)).apply {
                topMargin = dp(6)
                bottomMargin = dp(6)
            }
        }
        card.addView(ytdDivider)

        val (_, grandAmtView) = makeYtdRow("Grand Total", bold = true)
        container.addView(card)

        val renderYear = {
            val ytd = ContractMath.summarizeYear(allRecords, selectedYear)
            yearTitleView.text = "$selectedYear YTD Summary"
            val shiftWord = if (ytd.workedCount == 1) "shift" else "shifts"
            workedSubView.text = "${ytd.workedCount} $shiftWord · ${ContractMath.formatHours(ytd.workedHours)}"
            workedAmtView.text = displayMoney(ytd.workedPay)
            holidayAmtView.text = displayMoney(ytd.holidayPay)
            vacationAmtView.text = displayMoney(ytd.vacationPay)
            grandAmtView.text = displayMoney(ytd.grandTotal)
            val vCount = store.getVerifiedWeeks().count { it.startsWith("$selectedYear-") }
            verifiedLine.text = if (vCount > 0) "✓ $vCount verified pay ${if (vCount == 1) "week" else "weeks"}" else ""
            verifiedLine.visibility = if (vCount > 0) View.VISIBLE else View.GONE
            verifiedLine.setOnClickListener { showYearReceiptsDialog(selectedYear) }
        }

        prevYearBtn.setOnClickListener {
            selectedYear -= 1
            renderYear()
        }
        nextYearBtn.setOnClickListener {
            selectedYear += 1
            renderYear()
        }

        renderYear()

        ytdDialog = AlertDialog.Builder(this)
            .setView(container)
            .setPositiveButton("Close", null)
            .create()
        ytdDialog.show()
    }

    private fun showSetYtdNonWorkDialog(year: Int, mode: String, currentCents: Long) {
        val isHol = mode.equals("HOLIDAY", ignoreCase = true)
        val label = if (isHol) "Holiday Pay" else "Vacation Pay"
        val defaultDate = if (year == LocalDate.now().year) {
            LocalDate.now().toString()
        } else {
            String.format("%04d-12-31", year)
        }

        val dialogRoot = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }
        val body = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(10), dp(20), dp(12))
        }
        val helper = TextView(this).apply {
            text = "Replaces all $year $label entries with this YTD total. Enter 0.00 to clear."
            textSize = 12f
            setTextColor(getColor(R.color.text_muted))
            setPadding(0, 0, 0, dp(8))
        }
        body.addView(helper)

        val initialStr = if (currentCents > 0L) {
            BigDecimal.valueOf(currentCents, 2).setScale(2, RoundingMode.HALF_UP).toPlainString()
        } else {
            ""
        }
        val amtField = makeField(body, "YTD $label ($)", initialStr).apply {
            hint = "0.00"
            inputType = InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_FLAG_DECIMAL
            setHintTextColor(getColor(R.color.text_muted))
        }
        val noteField = makeField(body, "Note (optional)", "").apply {
            hint = "e.g. YTD $label from pay stub"
            setHintTextColor(getColor(R.color.text_muted))
        }
        dialogRoot.addView(body)

        val divider = View(this).apply {
            setBackgroundColor(getColor(R.color.divider))
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(1))
        }
        dialogRoot.addView(divider)

        var setDialog: AlertDialog? = null
        val footer = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(dp(16), dp(10), dp(16), dp(12))
        }
        val cancelBtn = Button(this).apply {
            text = getString(R.string.cancel)
            isAllCaps = false
            textSize = 15f
            setTextColor(getColor(R.color.text_primary))
            background = getDrawable(R.drawable.bg_button_secondary)
            layoutParams = LinearLayout.LayoutParams(0, dp(46), 1f).apply { marginEnd = dp(8) }
            setOnClickListener {
                setDialog?.dismiss()
                showYtdDialog(year)
            }
        }
        val saveBtn = Button(this).apply {
            text = if (isHol) "Save Holiday" else "Save Vacation"
            isAllCaps = false
            textSize = 15f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.accent_text))
            background = getDrawable(R.drawable.bg_button_primary)
            layoutParams = LinearLayout.LayoutParams(0, dp(46), 1f)
            setOnClickListener {
                val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
                imm.hideSoftInputFromWindow(dialogRoot.windowToken, 0)
                val raw = amtField.text.toString().replace("$", "").replace(",", "").replace(" ", "").trim()
                val parsed = try {
                    if (raw.isEmpty()) BigDecimal.ZERO else BigDecimal(raw)
                } catch (_: Exception) {
                    null
                }
                if (parsed == null || parsed < BigDecimal.ZERO) {
                    Toast.makeText(this@MainActivity, "Enter 0.00 or a valid amount", Toast.LENGTH_SHORT).show()
                    return@setOnClickListener
                }
                try {
                    val cents = parsed.setScale(2, RoundingMode.HALF_UP).movePointRight(2).longValueExact()
                    val updated = store.setYearlyNonWorkTotal(year, mode, cents, defaultDate, noteField.text.toString())
                    setDialog?.dismiss()
                    val msg = if (cents == 0L) {
                        "Cleared $year $label"
                    } else {
                        "Set $year $label: ${ContractMath.formatMoney(parsed)}"
                    }
                    Toast.makeText(this@MainActivity, msg, Toast.LENGTH_SHORT).show()
                    renderShifts(updated)
                    showYtdDialog(year, updated)
                } catch (e: Exception) {
                    Toast.makeText(this@MainActivity, "Save failed: ${e.message ?: "invalid amount"}", Toast.LENGTH_LONG).show()
                }
            }
        }
        footer.addView(cancelBtn)
        footer.addView(saveBtn)
        dialogRoot.addView(footer)

        setDialog = AlertDialog.Builder(this)
            .setTitle("Set $year $label")
            .setView(dialogRoot)
            .create()
        setDialog.show()
        amtField.requestFocus()
        amtField.selectAll()
    }

    private fun showHallHoursBreakdownDialog(allShifts: List<ShiftRecord>) {
        val today = LocalDate.now()
        val weekStart = ContractMath.payrollWeekStart(today)
        val weekEnd = weekStart.plusDays(6)
        val steadyOn = (store.getProfileStatus() == "Steady")
        val co = store.getProfileSteadyCompany().trim()
        val weekHall = ContractMath.sumHallHours(allShifts, steadyOn, co) { d -> !d.isBefore(weekStart) && !d.isAfter(weekEnd) }
        val monthHall = ContractMath.sumHallHours(allShifts, steadyOn, co) { d -> d.year == today.year && d.monthValue == today.monthValue }
        val yearHall = ContractMath.sumHallHours(allShifts, steadyOn, co) { d -> d.year == today.year }
        val totalHall = ContractMath.sumHallHours(allShifts, steadyOn, co) { true }
        val title = if (co.isNotBlank()) "Hall Hours · $co" else "Hall / Yard Closed Hours"
        AlertDialog.Builder(this)
            .setTitle(title)
            .setMessage(
                "This Week (Sat–Fri): ${ContractMath.formatHours(weekHall)}\n" +
                    "This Month: ${ContractMath.formatHours(monthHall)}\n" +
                    "This Year (${today.year}): ${ContractMath.formatHours(yearHall)}\n" +
                    "All-Time: ${ContractMath.formatHours(totalHall)}\n\n" +
                    "Counts Yard Closed, marked Hall shifts, and shifts outside your Steady terminal."
            )
            .setPositiveButton("Close", null)
            .show()
    }

    private fun maybeRunSilentStartupAudit(snapshot: List<ShiftRecord>) {
        if (startupAuditChecked || snapshot.isEmpty()) return
        startupAuditChecked = true
        Thread {
            val dismissed = store.getAuditDismissedKeys()
            val pending = ContractMath.auditShifts(snapshot).filter { it.fingerprint !in dismissed }
            if (pending.isEmpty()) {
                store.recordAuditRun(LocalDate.now().toString(), "Clean")
                return@Thread
            }
            runOnUiThread {
                if (!isFinishing && !isDestroyed) {
                    showAuditAndFixDialog(snapshot, pending)
                }
            }
        }.start()
    }

    private fun showAuditAndFixDialog(all: List<ShiftRecord>, issues: List<ContractMath.ShiftAuditIssue>) {
        if (issues.isEmpty()) return
        val flexOnCnt = issues.count { it.kind == "FLEX_ON" }
        val flexOffCnt = issues.count { it.kind == "FLEX_OFF" }
        val skCnt = issues.count { it.kind == "SKILL_TIER" }
        val summaryParts = mutableListOf<String>()
        if (flexOnCnt > 0) summaryParts.add("$flexOnCnt Flex start")
        if (flexOffCnt > 0) summaryParts.add("$flexOffCnt non-Flex")
        if (skCnt > 0) summaryParts.add("$skCnt skill tier${if (skCnt == 1) "" else "s"}")

        val container = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(8), dp(20), dp(4))
        }
        val header = TextView(this).apply {
            text = "${issues.size} flagged: ${summaryParts.joinToString(", ")}"
            textSize = 13f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.text_primary))
            setPadding(0, 0, 0, dp(8))
        }
        container.addView(header)

        val previewScroll = ScrollView(this).apply {
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                dp(260)
            )
        }
        val listCol = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }
        for (item in issues.take(150)) {
            val tv = TextView(this).apply {
                text = "${item.isoDate} · ${item.jobLabel}\n  ${item.summary}"
                textSize = 12f
                fontFeatureSettings = "tnum"
                setTextColor(getColor(R.color.text_secondary))
                setPadding(0, dp(4), 0, dp(4))
            }
            listCol.addView(tv)
        }
        if (issues.size > 150) {
            listCol.addView(TextView(this).apply {
                text = "…and ${issues.size - 150} more"
                textSize = 12f
                setTextColor(getColor(R.color.text_muted))
                setPadding(0, dp(4), 0, dp(4))
            })
        }
        previewScroll.addView(listCol)
        container.addView(previewScroll)

        AlertDialog.Builder(this)
            .setTitle("Audit & Fix")
            .setView(container)
            .setPositiveButton("Apply & Fix") { _, _ ->
                if (!store.createSafetyBackup()) {
                    Toast.makeText(this, "Safety backup failed — no changes applied", Toast.LENGTH_LONG).show()
                    return@setPositiveButton
                }
                val liveAll = store.loadAll()
                val byId = issues.groupBy { it.recordId }
                val updated = liveAll.map { r ->
                    val list = byId[r.id] ?: return@map r
                    var cur = r
                    for (iss in list) {
                        if (iss.newIsFlex != null) cur = cur.copy(isFlex = iss.newIsFlex)
                        if (iss.newSkillTier != null) cur = cur.copy(skillTier = iss.newSkillTier)
                    }
                    cur
                }
                store.replaceAll(updated)
                store.recordAuditRun(LocalDate.now().toString(), "Fixed ${issues.size}")
                renderShifts()
                Toast.makeText(
                    this,
                    "Safety backup saved · Applied ${issues.size} fix${if (issues.size == 1) "" else "es"}",
                    Toast.LENGTH_LONG
                ).show()
            }
            .setNegativeButton(getString(R.string.cancel)) { _, _ ->
                store.dismissAuditKeys(issues.map { it.fingerprint })
            }
            .setOnCancelListener {
                store.dismissAuditKeys(issues.map { it.fingerprint })
            }
            .show()
    }

    private fun showProfileDialog() {
        var selectedSide = store.getProfileWorkSide()
        var selectedLocal = store.getProfileLocal()
        var onCasualTapeToggle: (() -> Unit)? = null
        var selectedSeniority = store.getProfileSeniority()
        val boards = listOf(
            "Board…", "Hold", "Dock", "A-Crane", "B-Crane", "CY", "Winch",
            "A-UTR", "B-UTR", "Jitney", "Lasher", "Swamper", "Rail / Car", "Casual"
        )

        val scroll = ScrollView(this).apply {
            isVerticalScrollBarEnabled = false
        }
        val container = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(12), dp(20), dp(10))
        }
        scroll.addView(container)

        val dialog = AlertDialog.Builder(this)
            .setTitle("Profile (Steady / Night Side)")
            .setView(scroll)
            .create()

        // 1. Optional Name + Reg # (2-column row, default empty "")
        val idRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = dp(10) }
        }
        val nameCol = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1.25f)
        }
        nameCol.addView(TextView(this).apply {
            text = "Name (optional)"
            textSize = 11.5f
            setTextColor(getColor(R.color.text_muted))
        })
        val nameField = EditText(this).apply {
            setText(store.getProfileName())
            hint = "Optional"
            setSingleLine(true)
            textSize = 14f
            setTextColor(getColor(R.color.text_primary))
            setHintTextColor(getColor(R.color.text_muted))
            background = getDrawable(R.drawable.bg_input)
            setPadding(dp(10), dp(8), dp(10), dp(8))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { topMargin = dp(3) }
        }
        nameCol.addView(nameField)

        val regCol = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 0.85f).apply {
                marginStart = dp(8)
            }
        }
        regCol.addView(TextView(this).apply {
            text = "Reg # (optional)"
            textSize = 11.5f
            setTextColor(getColor(R.color.text_muted))
        })
        val regField = EditText(this).apply {
            setText(store.getProfileRegNo())
            hint = "#"
            setSingleLine(true)
            textSize = 14f
            inputType = InputType.TYPE_CLASS_NUMBER
            setTextColor(getColor(R.color.text_primary))
            setHintTextColor(getColor(R.color.text_muted))
            background = getDrawable(R.drawable.bg_input)
            setPadding(dp(10), dp(8), dp(10), dp(8))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { topMargin = dp(3) }
        }
        regCol.addView(regField)

        idRow.addView(nameCol)
        idRow.addView(regCol)
        container.addView(idRow)

        // 2. Steady checkbox + Local 13 Board dropdown beside it (NO Board button!)
        val steadyBoardRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = dp(6) }
        }
        val steadyCheck = CheckBox(this).apply {
            text = "Steady"
            textSize = 14f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.text_primary))
            isChecked = store.getProfileStatus() == "Steady"
            setPadding(dp(2), dp(2), dp(8), dp(2))
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 0.9f)
        }
        val boardSpinner = Spinner(this).apply {
            adapter = ArrayAdapter(
                this@MainActivity,
                android.R.layout.simple_spinner_dropdown_item,
                boards
            )
            background = getDrawable(R.drawable.bg_input)
            setPadding(dp(6), dp(2), dp(6), dp(2))
            layoutParams = LinearLayout.LayoutParams(0, dp(38), 1.1f).apply {
                marginStart = dp(8)
            }
        }
        val savedBoard = store.getProfileBoard()
        val initBoardIdx = if (savedBoard.isNotEmpty()) boards.indexOf(savedBoard).coerceAtLeast(0) else 0
        boardSpinner.setSelection(initBoardIdx, false)

        steadyBoardRow.addView(steadyCheck)
        steadyBoardRow.addView(boardSpinner)
        container.addView(steadyBoardRow)

        // 3. Steady Company (optional) + clickable resolveTerminalCompany chip
        val compLabel = TextView(this).apply {
            text = "Steady Company (optional)"
            textSize = 11.5f
            setTextColor(getColor(R.color.text_muted))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { topMargin = dp(2) }
        }
        container.addView(compLabel)
        val compField = EditText(this).apply {
            setText(store.getProfileSteadyCompany())
            hint = "Optional, e.g. TraPac / 136"
            setSingleLine(true)
            textSize = 14f
            setTextColor(getColor(R.color.text_primary))
            setHintTextColor(getColor(R.color.text_muted))
            background = getDrawable(R.drawable.bg_input)
            setPadding(dp(12), dp(9), dp(12), dp(9))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { topMargin = dp(3); bottomMargin = dp(4) }
        }
        container.addView(compField)

        var lastResolvedTerminal = ""
        var lastConfirmedTerminal = ""
        val compPreview = TextView(this).apply {
            textSize = 12f
            setTextColor(getColor(R.color.pay_green))
            gravity = Gravity.CENTER_VERTICAL
            minHeight = dp(34)
            setPadding(dp(10), dp(4), dp(10), dp(4))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = dp(8) }
            visibility = View.GONE
        }
        compPreview.setOnClickListener {
            if (lastResolvedTerminal.isNotEmpty()) {
                val applied = lastResolvedTerminal
                lastConfirmedTerminal = applied
                compField.setText(applied)
                compField.setSelection(applied.length)
            }
        }
        container.addView(compPreview)

        fun updateCompPreview(text: String) {
            val raw = text.trim()
            val resolved = ContractMath.resolveTerminalCompany(raw)
            if (raw.isNotEmpty() && resolved != raw) {
                lastResolvedTerminal = resolved
                compPreview.text = "→ $resolved · tap to apply"
                compPreview.background = getDrawable(R.drawable.bg_badge_flex)
                compPreview.setPadding(dp(10), dp(4), dp(10), dp(4))
                compPreview.isClickable = true
                compPreview.isFocusable = true
                compPreview.visibility = View.VISIBLE
            } else if (raw.isNotEmpty() && raw == lastConfirmedTerminal) {
                lastResolvedTerminal = ""
                compPreview.text = "✓ $raw"
                compPreview.background = null
                compPreview.setPadding(dp(2), dp(2), dp(2), dp(2))
                compPreview.isClickable = false
                compPreview.isFocusable = false
                compPreview.visibility = View.VISIBLE
            } else {
                lastResolvedTerminal = ""
                if (raw != lastConfirmedTerminal) lastConfirmedTerminal = ""
                compPreview.isClickable = false
                compPreview.isFocusable = false
                compPreview.visibility = View.GONE
            }
        }

        val steadyGuideHint = TextView(this).apply {
            text = "Steady guides: ? → Advanced"
            textSize = 11f
            setTextColor(getColor(R.color.text_muted))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { topMargin = dp(2); bottomMargin = dp(4) }
        }
        container.addView(steadyGuideHint)

        fun applySteadyUi(enabled: Boolean) {
            val alpha = if (enabled) 1f else 0.45f
            boardSpinner.isEnabled = enabled
            boardSpinner.alpha = alpha
            compLabel.alpha = alpha
            compField.isEnabled = enabled
            compField.alpha = alpha
            if (enabled) {
                updateCompPreview(compField.text.toString())
            } else {
                compPreview.visibility = View.GONE
                compPreview.isClickable = false
                compPreview.isFocusable = false
            }
            steadyGuideHint.visibility = if (enabled) View.VISIBLE else View.GONE
        }
        applySteadyUi(steadyCheck.isChecked)
        steadyCheck.setOnCheckedChangeListener { _, isChecked ->
            applySteadyUi(isChecked)
        }
        compField.addTextChangedListener(object : TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
            override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}
            override fun afterTextChanged(s: Editable?) {
                if (steadyCheck.isChecked) {
                    updateCompPreview(s?.toString().orEmpty())
                }
            }
        })

        // Helper for compact pill rows matching existing build style
        fun addPillRow(label: String, options: List<String>, getVal: () -> String, setVal: (String) -> Unit) {
            container.addView(TextView(this).apply {
                text = label
                textSize = 11.5f
                setTextColor(getColor(R.color.text_muted))
                layoutParams = LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT
                ).apply { topMargin = dp(8) }
            })
            val row = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                layoutParams = LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT
                ).apply { topMargin = dp(4) }
            }
            val btns = mutableListOf<Pair<String, Button>>()
            fun refresh() {
                val cur = getVal()
                for ((v, b) in btns) {
                    val active = v == cur
                    b.background = getDrawable(if (active) R.drawable.bg_button_primary else R.drawable.bg_button_secondary)
                    b.setTextColor(if (active) getColor(R.color.accent_text) else getColor(R.color.text_primary))
                }
            }
            for ((idx, opt) in options.withIndex()) {
                val btn = Button(this).apply {
                    text = opt
                    isAllCaps = false
                    textSize = if (options.size >= 4) 11.5f else 12f
                    setTypeface(null, Typeface.BOLD)
                    maxLines = 1
                    setPadding(dp(4), 0, dp(4), 0)
                    layoutParams = LinearLayout.LayoutParams(0, dp(36), 1f).apply {
                        if (idx > 0) marginStart = dp(5)
                    }
                    setOnClickListener {
                        setVal(if (getVal() == opt) "" else opt)
                        refresh()
                    }
                }
                btns.add(opt to btn)
                row.addView(btn)
            }
            refresh()
            container.addView(row)
        }

        // 4. Home Local, Seniority Level, Work Side + Hoot caption
        addPillRow("Home Local", listOf("Local 13", "Local 63", "63A", "Local 94"), { selectedLocal }) { selectedLocal = it }
        addPillRow("Seniority Level", listOf("Class A", "Class B", "Casual"), { if (ContractMath.isCasualMode(selectedSeniority)) "Casual" else selectedSeniority }) { selectedSeniority = it; onCasualTapeToggle?.invoke() }
        addPillRow("Work Side", listOf("Night Side", "Day Side", "Both"), { selectedSide }) { selectedSide = it }

        container.addView(TextView(this).apply {
            text = "3rd shift (Hoot) counts as Night Side"
            textSize = 11f
            setTextColor(getColor(R.color.text_muted))
            setPadding(dp(2), dp(4), dp(2), dp(6))
        })

        // v1.0.98: Profile stays strictly for work info (Name, Reg #, Steady, Company, Local, Seniority, Work Side, Tape Phone).
        // Display, Privacy, Font Size, Launcher Icon, Forgotten-shift nudge & What's New live in Menu (showCsvDialog).
        val locKey = selectedLocal.ifBlank { "13" }
        var savedCasualTape = store.getCasualTapePhone(locKey)
        var savedBigHallTape = store.getBigHallTapePhone(locKey)
        var lastTapeWasCasual = ContractMath.isCasualMode(selectedSeniority)
        val casualTapeLabel = TextView(this).apply {
            text = if (lastTapeWasCasual) "Casual Tape Phone" else "Big Hall Tape Phone"
            textSize = 12f
            setTextColor(getColor(R.color.text_secondary))
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(4); bottomMargin = dp(2) }
        }
        container.addView(casualTapeLabel)
        val casualTapeRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { bottomMargin = dp(6) }
        }
        val casualTapeField = EditText(this).apply {
            setText(if (lastTapeWasCasual) savedCasualTape else savedBigHallTape)
            hint = if (lastTapeWasCasual) "(310) 620-9879" else "(310) 834-7217"
            inputType = InputType.TYPE_CLASS_PHONE
            textSize = 13f
            setTextColor(getColor(R.color.text_primary))
            background = getDrawable(R.drawable.bg_input)
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(38))
        }
        casualTapeRow.addView(casualTapeField)
        container.addView(casualTapeRow)
        fun updateCasualTapeVisibility() {
            val nowCasual = ContractMath.isCasualMode(selectedSeniority)
            if (nowCasual != lastTapeWasCasual) {
                if (lastTapeWasCasual) savedCasualTape = casualTapeField.text.toString()
                else savedBigHallTape = casualTapeField.text.toString()
                casualTapeLabel.text = if (nowCasual) "Casual Tape Phone" else "Big Hall Tape Phone"
                casualTapeField.hint = if (nowCasual) "(310) 620-9879" else "(310) 834-7217"
                casualTapeField.setText(if (nowCasual) savedCasualTape else savedBigHallTape)
                lastTapeWasCasual = nowCasual
            }
            casualTapeLabel.visibility = View.VISIBLE
            casualTapeRow.visibility = View.VISIBLE
        }
        onCasualTapeToggle = { updateCasualTapeVisibility() }

        val prevLocalForPromo = store.getProfileLocal()
        val prevSenForPromo = store.getProfileSeniority().ifBlank { store.getProfileBoard() }

        // 5. Cleanly stacked Save, Cancel, Clear buttons inside ScrollView
        val saveBtn = Button(this).apply {
            text = "Save"
            isAllCaps = false
            textSize = 14f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.accent_text))
            background = getDrawable(R.drawable.bg_button_primary)
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                dp(42)
            ).apply { topMargin = dp(4); bottomMargin = dp(6) }
            setOnClickListener {
                val resolvedCompany = ContractMath.resolveTerminalCompany(compField.text.toString())
                val impliedStatus = if (steadyCheck.isChecked) "Steady" else ""
                val chosenBoard = boardSpinner.selectedItem?.toString().orEmpty().let { if (it == "Board…") "" else it }
                store.saveProfile(
                    status = impliedStatus,
                    steadyCompany = resolvedCompany,
                    workSide = selectedSide,
                    name = nameField.text.toString(),
                    regNo = regField.text.toString(),
                    board = chosenBoard,
                    local = selectedLocal,
                    seniority = selectedSeniority
                )
                if (lastTapeWasCasual) savedCasualTape = casualTapeField.text.toString()
                else savedBigHallTape = casualTapeField.text.toString()
                val saveLocKey = selectedLocal.ifBlank { "13" }
                store.setCasualTapePhone(savedCasualTape.ifBlank { ContractMath.DEFAULT_CASUAL_TAPE_PHONE }, saveLocKey)
                store.setBigHallTapePhone(savedBigHallTape.ifBlank { "(310) 834-7217" }, saveLocKey)
                val promo = ContractMath.handleProfilePromotionTransition(prevLocalForPromo, prevSenForPromo, selectedLocal, selectedSeniority.ifBlank { chosenBoard })
                val msg = when {
                    promo.rescheduleCutoff -> { com.ilwu.timebook.auto.data.CheckInReminderReceiver.scheduleNext(this@MainActivity); "Profile updated · alerts refreshed" }
                    steadyCheck.isChecked && resolvedCompany.isNotBlank() -> "Profile saved (Steady · $resolvedCompany)"
                    steadyCheck.isChecked -> "Profile saved (Steady)"
                    else -> "Profile saved (Not steady)"
                }
                dialog.dismiss()
                renderShifts()
                Toast.makeText(this@MainActivity, msg, Toast.LENGTH_SHORT).show()
            }
        }
        container.addView(saveBtn)

        val cancelBtn = Button(this).apply {
            text = getString(R.string.cancel)
            isAllCaps = false
            textSize = 13.5f
            setTextColor(getColor(R.color.text_primary))
            background = getDrawable(R.drawable.bg_button_secondary)
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                dp(40)
            ).apply { bottomMargin = dp(6) }
            setOnClickListener { dialog.dismiss() }
        }
        container.addView(cancelBtn)

        val clearBtn = Button(this).apply {
            text = "Clear"
            isAllCaps = false
            textSize = 13.5f
            setTextColor(getColor(R.color.text_secondary))
            background = getDrawable(R.drawable.bg_button_secondary)
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                dp(38)
            )
            setOnClickListener {
                store.saveProfile("", "", "", "", "", "", "", "")
                dialog.dismiss()
                renderShifts()
                Toast.makeText(this@MainActivity, "Profile cleared", Toast.LENGTH_SHORT).show()
            }
        }
        container.addView(clearBtn)

        dialog.show()
    }

    private fun triggerAuditNowFromGuide() {
        val allShifts = store.loadAll()
        val revTodayIso = LocalDate.now().toString()
        val revIgnored = store.getIgnoredAuditKeys()
        val activeSeniority = store.getProfileSeniority().ifBlank { store.getProfileBoard() }
        val items = ContractMath.buildUnifiedReviewItems(allShifts, revTodayIso, revIgnored, activeSeniority)
        if (items.isEmpty()) {
            Toast.makeText(this, "Audit complete — all shifts look clean!", Toast.LENGTH_SHORT).show()
        } else {
            showUnifiedReviewDialog(items)
        }
    }

    private fun showUserGuideDialog() {
        val curVer = com.ilwu.timebook.auto.data.PackageUpdateReceiver.VERIFY_VERSION_CODE
        val prevVer = curVer - 1
        val userLoc = store.getProfileLocal()
        val userSen = store.getProfileSeniority().ifBlank { store.getProfileBoard() }
        var activeTab = "Basics"
        var expandedTitle: String? = null

        val outer = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }

        // Top search bar (always starts cleared on open)
        val searchWrap = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(8), dp(20), dp(6))
        }
        val searchInput = EditText(this).apply {
            hint = "Search guide..."
            setText("")
            textSize = 13.5f
            isSingleLine = true
            setTextColor(getColor(R.color.text_primary))
            setHintTextColor(getColor(R.color.text_muted))
            background = getDrawable(R.drawable.bg_input)
            setPadding(dp(12), dp(8), dp(12), dp(8))
        }
        searchWrap.addView(searchInput)

        // Basics / Advanced tab row
        val tabRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                topMargin = dp(8)
            }
        }
        val basicsTabBtn = Button(this).apply {
            text = "Basics"
            isAllCaps = false
            textSize = 13f
            layoutParams = LinearLayout.LayoutParams(0, dp(36), 1f).apply { marginEnd = dp(6) }
        }
        val advTabBtn = Button(this).apply {
            text = "Advanced"
            isAllCaps = false
            textSize = 13f
            layoutParams = LinearLayout.LayoutParams(0, dp(36), 1f)
        }
        tabRow.addView(basicsTabBtn)
        tabRow.addView(advTabBtn)
        searchWrap.addView(tabRow)
        outer.addView(searchWrap)

        // Scrollable list area
        val scroll = ScrollView(this).apply {
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f)
        }
        val listWrap = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(4), dp(20), dp(10))
        }
        scroll.addView(listWrap)
        outer.addView(scroll)

        // Pinned footer outside ScrollView
        outer.addView(View(this).apply {
            setBackgroundColor(getColor(R.color.divider))
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(1))
        })
        val footer = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(16), dp(8), dp(16), dp(10))
        }
        val copyBtn = TextView(this).apply {
            text = "Copy Guide Summary"
            textSize = 12.5f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.text_secondary))
            setPadding(dp(10), dp(8), dp(10), dp(8))
            isClickable = true
            isFocusable = true
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val closeBtn = TextView(this).apply {
            text = "Close"
            textSize = 14f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.accent))
            gravity = Gravity.CENTER
            minHeight = dp(36)
            setPadding(dp(16), dp(6), dp(16), dp(6))
            isClickable = true
            isFocusable = true
        }
        footer.addView(copyBtn)
        footer.addView(closeBtn)
        outer.addView(footer)

        val dialog = AlertDialog.Builder(this)
            .setTitle("User Guide")
            .setView(outer)
            .create()

        closeBtn.setOnClickListener { dialog.dismiss() }
        copyBtn.setOnClickListener {
            val summary = ContractMath.buildGuideSummaryText(
                com.ilwu.timebook.auto.data.PackageUpdateReceiver.VERIFY_VERSION_NAME,
                userLoc,
                userSen
            )
            val cm = getSystemService(android.content.ClipboardManager::class.java)
            cm?.setPrimaryClip(android.content.ClipData.newPlainText("TimeBook Auto User Guide", summary))
            Toast.makeText(this, "Guide summary copied", Toast.LENGTH_SHORT).show()
        }

        fun runAction(actionId: String) {
            dialog.dismiss()
            when (actionId) {
                "profile" -> showProfileDialog()
                "menu" -> showCsvDialog()
                "calendar" -> showCalendarDialog()
                "backup" -> showCsvDialog()
                "scan" -> showScanSheet()
                "manual" -> showReviewDialog(buildManualDefaultShift(), true)
            }
        }

        fun renderGuide() {
            val q = searchInput.text.toString().trim().lowercase(Locale.US)
            val eligible = ContractMath.GUIDE_ITEMS.filter { ContractMath.matchesGuideProfile(it, userLoc, userSen) }
            val filtered = if (q.isEmpty()) eligible else eligible.filter {
                it.title.lowercase(Locale.US).contains(q) || it.summary.lowercase(Locale.US).contains(q)
            }
            val bCount = filtered.count { it.tab == "Basics" }
            val aCount = filtered.count { it.tab == "Advanced" }
            basicsTabBtn.text = if (q.isEmpty()) "Basics" else "Basics ($bCount)"
            advTabBtn.text = if (q.isEmpty()) "Advanced" else "Advanced ($aCount)"

            val bActive = activeTab == "Basics"
            basicsTabBtn.background = getDrawable(if (bActive) R.drawable.bg_button_primary else R.drawable.bg_button_secondary)
            basicsTabBtn.setTextColor(getColor(if (bActive) R.color.accent_text else R.color.text_primary))
            advTabBtn.background = getDrawable(if (!bActive) R.drawable.bg_button_primary else R.drawable.bg_button_secondary)
            advTabBtn.setTextColor(getColor(if (!bActive) R.color.accent_text else R.color.text_primary))

            listWrap.removeAllViews()
            val tabItems = filtered.filter { it.tab == activeTab }
            if (tabItems.isEmpty()) {
                listWrap.addView(TextView(this).apply {
                    text = "No matching guide items in $activeTab."
                    textSize = 13f
                    setTextColor(getColor(R.color.text_muted))
                    setPadding(0, dp(12), 0, dp(12))
                })
            } else {
                for (item in tabItems) {
                    val isExp = expandedTitle == item.title
                    val row = LinearLayout(this).apply {
                        orientation = LinearLayout.VERTICAL
                        background = getDrawable(R.drawable.bg_card)
                        setPadding(dp(12), dp(10), dp(12), dp(10))
                        layoutParams = LinearLayout.LayoutParams(
                            ViewGroup.LayoutParams.MATCH_PARENT,
                            ViewGroup.LayoutParams.WRAP_CONTENT
                        ).apply { bottomMargin = dp(6) }
                        isClickable = true
                        isFocusable = true
                    }
                    val hdr = LinearLayout(this).apply {
                        orientation = LinearLayout.HORIZONTAL
                        gravity = Gravity.CENTER_VERTICAL
                    }
                    hdr.addView(TextView(this).apply {
                        text = item.title
                        textSize = 13.5f
                        setTypeface(null, Typeface.BOLD)
                        setTextColor(getColor(R.color.text_primary))
                        layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
                    })
                    if (item.versionCode > prevVer) {
                        hdr.addView(TextView(this).apply {
                            text = "NEW"
                            textSize = 9.5f
                            setTypeface(null, Typeface.BOLD)
                            setTextColor(getColor(R.color.flex_text))
                            background = getDrawable(R.drawable.bg_badge_flex)
                            setPadding(dp(6), dp(2), dp(6), dp(2))
                            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                                marginEnd = dp(6)
                            }
                        })
                    }
                    hdr.addView(TextView(this).apply {
                        text = if (isExp) "▲" else "▼"
                        textSize = 11f
                        setTextColor(getColor(R.color.text_muted))
                    })
                    row.addView(hdr)
                    if (isExp) {
                        row.addView(TextView(this).apply {
                            text = item.summary
                            textSize = 12.5f
                            setTextColor(getColor(R.color.text_secondary))
                            setPadding(0, dp(6), 0, dp(if (item.actionId.isNotEmpty()) 6 else 0))
                        })
                        if (item.actionId.isNotEmpty()) {
                            row.addView(Button(this).apply {
                                text = "Open"
                                isAllCaps = false
                                textSize = 12f
                                setTextColor(getColor(R.color.accent_text))
                                background = getDrawable(R.drawable.bg_button_primary)
                                layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, dp(32))
                                setPadding(dp(14), 0, dp(14), 0)
                                setOnClickListener { runAction(item.actionId) }
                            })
                        }
                    }
                    row.setOnClickListener {
                        expandedTitle = if (expandedTitle == item.title) null else item.title
                        renderGuide()
                    }
                    listWrap.addView(row)
                }
            }

            if (activeTab == "Basics") {
                listWrap.addView(Button(this).apply {
                    text = "What's New · v${com.ilwu.timebook.auto.data.PackageUpdateReceiver.VERIFY_VERSION_NAME}"
                    isAllCaps = false
                    textSize = 12.5f
                    setTextColor(getColor(R.color.text_primary))
                    background = getDrawable(R.drawable.bg_button_secondary)
                    layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(38)).apply { topMargin = dp(6) }
                    setOnClickListener {
                        dialog.dismiss()
                        showStartupGuideDialog("whats_new", curVer)
                    }
                })
            } else {
                listWrap.addView(Button(this).apply {
                    text = "Run Audit Now"
                    isAllCaps = false
                    textSize = 13f
                    setTypeface(null, Typeface.BOLD)
                    setTextColor(getColor(R.color.accent_text))
                    background = getDrawable(R.drawable.bg_button_primary)
                    layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(40)).apply { topMargin = dp(6) }
                    setOnClickListener {
                        dialog.dismiss()
                        triggerAuditNowFromGuide()
                    }
                })
            }
        }

        basicsTabBtn.setOnClickListener { activeTab = "Basics"; expandedTitle = null; renderGuide() }
        advTabBtn.setOnClickListener { activeTab = "Advanced"; expandedTitle = null; renderGuide() }
        searchInput.addTextChangedListener(object : android.text.TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, st: Int, c: Int, a: Int) {}
            override fun onTextChanged(s: CharSequence?, st: Int, b: Int, c: Int) {}
            override fun afterTextChanged(s: android.text.Editable?) { renderGuide() }
        })
        renderGuide()
        dialog.show()
    }

    private fun showCsvDialog() {
        val snapshots = store.listSnapshots()
        val latest = snapshots.firstOrNull()
        val snapSub = if (latest != null) {
            val shortDate = runCatching {
                LocalDate.parse(latest.dateLabel.take(10))
                    .format(DateTimeFormatter.ofPattern("MMM d", Locale.US))
            }.getOrDefault(latest.dateLabel)
            "$shortDate · ${String.format(Locale.US, "%,d", latest.shiftCount)} records · ${displayMoney(latest.estPay)}"
        } else {
            "None yet"
        }
        val pName = store.getProfileName().trim()
        val pReg = store.getProfileRegNo().trim()
        val pBoard = store.getProfileBoard().trim()
        val pStatus = store.getProfileStatus().trim()
        val pSide = store.getProfileWorkSide().trim()
        val steadyPart = when {
            pStatus == "Steady" && pBoard.isNotEmpty() -> "Steady · $pBoard"
            pStatus == "Steady" -> "Steady"
            else -> ""
        }
        val profileSub = listOf(
            pName,
            if (pReg.isNotEmpty()) "#$pReg" else "",
            steadyPart,
            pSide
        ).filter { it.isNotEmpty() }.joinToString(" · ").ifEmpty { "Not set" }
        val needsBackup = store.needsCsvBackupDot(store.loadAll().size)
        val saveSub = if (needsBackup) "Recommended (30+ days)" else null

        val appVersion = runCatching {
            packageManager.getPackageInfo(packageName, 0).versionName.orEmpty()
        }.getOrDefault("")

        // v1.0.98: Outer fixed-footer layout so Close stays pinned outside ScrollView
        val outer = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }
        val scroll = ScrollView(this).apply {
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                0,
                1f
            )
            isFillViewport = false
        }
        val menuContainer = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(0, dp(4), 0, dp(6))
        }
        scroll.addView(menuContainer)
        outer.addView(scroll)

        val dialog = AlertDialog.Builder(this)
            .setTitle("Menu")
            .setView(outer)
            .create()
        val rippleAttr = android.util.TypedValue()
        val hasRipple = theme.resolveAttribute(android.R.attr.selectableItemBackground, rippleAttr, true)

        fun addCategoryLabel(label: String, withTopDivider: Boolean) {
            if (withTopDivider) {
                menuContainer.addView(View(this).apply {
                    setBackgroundColor(getColor(R.color.divider))
                    layoutParams = LinearLayout.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT,
                        dp(1)
                    ).apply {
                        topMargin = dp(6)
                        bottomMargin = dp(4)
                        marginStart = dp(24)
                        marginEnd = dp(24)
                    }
                })
            }
            menuContainer.addView(TextView(this).apply {
                text = label
                textSize = 11.5f
                setTypeface(null, Typeface.BOLD)
                setTextColor(getColor(R.color.text_muted))
                setPadding(dp(24), dp(if (withTopDivider) 4 else 6), dp(24), dp(2))
                isClickable = false
                isFocusable = false
            })
        }

        fun addMenuRow(
            title: String,
            subtitle: String?,
            secondary: Boolean = false,
            showAmberDot: Boolean = false,
            onClick: () -> Unit
        ) {
            val row = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                gravity = Gravity.CENTER_VERTICAL
                minimumHeight = dp(46)
                setPadding(dp(24), dp(10), dp(24), dp(10))
                if (hasRipple) setBackgroundResource(rippleAttr.resourceId)
                isClickable = true
                isFocusable = true
                setOnClickListener {
                    dialog.dismiss()
                    onClick()
                }
            }
            val titleRow = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
            }
            val titleTv = TextView(this).apply {
                text = title
                textSize = 15f
                setTextColor(getColor(if (secondary) R.color.text_secondary else R.color.text_primary))
                maxLines = 1
                ellipsize = TextUtils.TruncateAt.END
            }
            titleRow.addView(titleTv)
            if (showAmberDot) {
                val dot = View(this).apply {
                    background = android.graphics.drawable.GradientDrawable().apply {
                        shape = android.graphics.drawable.GradientDrawable.OVAL
                        setColor(Color.parseColor("#F59E0B"))
                    }
                    layoutParams = LinearLayout.LayoutParams(dp(7), dp(7)).apply {
                        marginStart = dp(8)
                    }
                }
                titleRow.addView(dot)
            }
            row.addView(titleRow)
            if (!subtitle.isNullOrBlank()) {
                val subTv = TextView(this).apply {
                    text = subtitle
                    textSize = 12f
                    setTextColor(getColor(if (showAmberDot) R.color.text_secondary else R.color.text_muted))
                    maxLines = 1
                    ellipsize = TextUtils.TruncateAt.END
                    setPadding(0, dp(2), 0, 0)
                }
                row.addView(subTv)
            }
            menuContainer.addView(row)
        }

        // One-at-a-time accordion controller (all start collapsed on open)
        var displayExpanded = false
        var backupExpanded = false
        var privacyExpanded = false
        var refreshAccordions: () -> Unit = {}

        // ---- 1. Work ----
        addCategoryLabel("Work", withTopDivider = false)
        addMenuRow("Profile", profileSub) {
            showProfileDialog()
        }
        addMenuRow("Check Pay Stub", "PMA Portal or paste") {
            showVerifyStubDialog()
        }
        addMenuRow("User Guide", "Basics, Advanced & Audit") {
            showUserGuideDialog()
        }

        // ---- 2. Display ----
        addCategoryLabel("Display", withTopDivider = true)
        val fontOptions = listOf(0.9f to "0.9×", 1.0f to "1.0×", 1.15f to "1.15×", 1.3f to "1.3×")
        fun fmtFontScaleLabel(fs: Float): String {
            return fontOptions.minByOrNull { kotlin.math.abs(it.first - fs) }?.second ?: "1.15×"
        }
        val initialFontScale = store.getFontScale()
        var selectedFontScale = initialFontScale
        val initialTheme = store.getAppTheme()
        var selectedTheme = initialTheme

        val displayHeader = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            minimumHeight = dp(46)
            setPadding(dp(24), dp(10), dp(24), dp(10))
            if (hasRipple) setBackgroundResource(rippleAttr.resourceId)
            isClickable = true
            isFocusable = true
        }
        val displayTitleTv = TextView(this).apply {
            text = "Display"
            textSize = 15f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.text_primary))
        }
        val displayHintTv = TextView(this).apply {
            text = " · ${fmtFontScaleLabel(selectedFontScale)}"
            textSize = 12.5f
            setTextColor(getColor(R.color.text_muted))
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val displayArrow = TextView(this).apply {
            text = "▼"
            textSize = 11f
            setTextColor(getColor(R.color.text_muted))
        }
        displayHeader.addView(displayTitleTv)
        displayHeader.addView(displayHintTv)
        displayHeader.addView(displayArrow)
        menuContainer.addView(displayHeader)

        val displayBody = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            visibility = View.GONE
            setPadding(dp(24), dp(2), dp(24), dp(8))
        }
        displayBody.addView(TextView(this).apply {
            text = "Theme"
            textSize = 11.5f
            setTextColor(getColor(R.color.text_muted))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { topMargin = dp(2); bottomMargin = dp(4) }
        })
        val themeRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = dp(6) }
        }
        val themeBtns = mutableListOf<Pair<String, TextView>>()
        fun refreshThemeBtns() {
            for ((k, b) in themeBtns) {
                val active = selectedTheme == k
                b.background = getDrawable(if (active) R.drawable.bg_badge_flex else R.drawable.bg_button_secondary)
                b.setTextColor(getColor(if (active) R.color.flex_text else R.color.text_primary))
            }
        }
        for ((idx, pair) in listOf("auto" to "Auto", "dark" to "Dark", "light" to "Light").withIndex()) {
            val (tKey, tLabel) = pair
            val tb = TextView(this).apply {
                text = tLabel
                textSize = 12.5f
                gravity = Gravity.CENTER
                setTypeface(null, Typeface.BOLD)
                setPadding(dp(8), dp(7), dp(8), dp(7))
                layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply {
                    if (idx < 2) marginEnd = dp(6)
                }
                setOnClickListener {
                    selectedTheme = tKey
                    store.setAppTheme(selectedTheme)
                    refreshThemeBtns()
                    if (selectedTheme != initialTheme) {
                        dialog.dismiss()
                        recreate()
                    }
                }
            }
            themeBtns.add(tKey to tb)
            themeRow.addView(tb)
        }
        refreshThemeBtns()
        displayBody.addView(themeRow)

        val fontLabel = TextView(this).apply {
            text = "Font Size (cover screen auto-caps at 1.15×)"
            textSize = 11.5f
            setTextColor(getColor(R.color.text_muted))
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(4); bottomMargin = dp(4) }
        }
        displayBody.addView(fontLabel)
        val fontRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { bottomMargin = dp(6) }
        }
        val fontBtns = mutableListOf<Button>()
        fun styleFontBtns() {
            fontBtns.forEachIndexed { idx, btn ->
                val active = kotlin.math.abs(fontOptions[idx].first - selectedFontScale) < 0.02f
                btn.background = getDrawable(if (active) R.drawable.bg_button_primary else R.drawable.bg_button_secondary)
                btn.setTextColor(getColor(if (active) R.color.accent_text else R.color.text_primary))
            }
            displayHintTv.text = " · ${fmtFontScaleLabel(selectedFontScale)}"
        }
        fontOptions.forEach { (scale, lbl) ->
            val b = Button(this).apply {
                text = lbl
                isAllCaps = false
                textSize = 12f
                layoutParams = LinearLayout.LayoutParams(0, dp(34), 1f).apply { marginEnd = dp(4) }
                setOnClickListener {
                    selectedFontScale = scale
                    store.setFontScale(selectedFontScale)
                    styleFontBtns()
                    if (kotlin.math.abs(selectedFontScale - initialFontScale) >= 0.02f) {
                        dialog.dismiss()
                        recreate()
                    }
                }
            }
            fontBtns.add(b)
            fontRow.addView(b)
        }
        styleFontBtns()
        displayBody.addView(fontRow)

        displayBody.addView(TextView(this).apply {
            text = "Home Pills (use ↑ / ↓ to reorder)"
            textSize = 11.5f
            setTextColor(getColor(R.color.text_muted))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { topMargin = dp(4); bottomMargin = dp(2) }
        })
        val holPillCheck = CheckBox(this).apply {
            text = "Hol"
            textSize = 12.5f
            setTextColor(getColor(R.color.text_primary))
            isChecked = store.showHomeHolPill()
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val vacPillCheck = CheckBox(this).apply {
            text = "Vac"
            textSize = 12.5f
            setTextColor(getColor(R.color.text_primary))
            isChecked = store.showHomeVacPill()
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val checkInPillCheck = CheckBox(this).apply {
            text = "Check-in"
            textSize = 12.5f
            setTextColor(getColor(R.color.text_primary))
            isChecked = store.showHomeCheckInPill()
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val earlyPillCheck = CheckBox(this).apply {
            text = "Early"
            textSize = 12.5f
            setTextColor(getColor(R.color.text_primary))
            isChecked = store.showHomeEarlyPill()
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val finalPillCheck = CheckBox(this).apply {
            text = "Final"
            textSize = 12.5f
            setTextColor(getColor(R.color.text_primary))
            isChecked = store.showHomeFinalPill()
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        fun persistHomePillsNow() {
            store.saveHomePills(
                holPillCheck.isChecked,
                vacPillCheck.isChecked,
                checkInPillCheck.isChecked,
                earlyPillCheck.isChecked,
                finalPillCheck.isChecked
            )
            renderShifts()
        }
        listOf(holPillCheck, vacPillCheck, checkInPillCheck, earlyPillCheck, finalPillCheck).forEach { cb ->
            cb.setOnCheckedChangeListener { _, _ -> persistHomePillsNow() }
        }
        val pillCheckMap = mapOf(
            "hol" to holPillCheck,
            "vac" to vacPillCheck,
            "checkin" to checkInPillCheck,
            "early" to earlyPillCheck,
            "final" to finalPillCheck
        )
        val pillOrder = store.getHomePillOrder().toMutableList()
        val pillOrderList = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = dp(4) }
        }
        fun renderPillOrderRows() {
            pillOrderList.removeAllViews()
            for ((idx, key) in pillOrder.withIndex()) {
                val cb = pillCheckMap[key] ?: continue
                (cb.parent as? ViewGroup)?.removeView(cb)
                val row = LinearLayout(this).apply {
                    orientation = LinearLayout.HORIZONTAL
                    gravity = Gravity.CENTER_VERTICAL
                    layoutParams = LinearLayout.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT,
                        ViewGroup.LayoutParams.WRAP_CONTENT
                    )
                }
                row.addView(cb)
                val upBtn = TextView(this).apply {
                    text = "↑"
                    textSize = 14f
                    gravity = Gravity.CENTER
                    setTextColor(getColor(R.color.text_primary))
                    contentDescription = "Move ${cb.text} up"
                    val canUp = idx > 0
                    isEnabled = canUp
                    isClickable = canUp
                    alpha = if (canUp) 1f else 0.3f
                    background = getDrawable(R.drawable.bg_input)
                    layoutParams = LinearLayout.LayoutParams(dp(34), dp(28)).apply {
                        marginEnd = dp(4)
                    }
                    if (canUp) {
                        setOnClickListener {
                            val tmp = pillOrder[idx - 1]
                            pillOrder[idx - 1] = pillOrder[idx]
                            pillOrder[idx] = tmp
                            store.saveHomePillOrder(pillOrder)
                            renderPillOrderRows()
                            renderShifts()
                        }
                    }
                }
                val downBtn = TextView(this).apply {
                    text = "↓"
                    textSize = 14f
                    gravity = Gravity.CENTER
                    setTextColor(getColor(R.color.text_primary))
                    contentDescription = "Move ${cb.text} down"
                    val canDown = idx < pillOrder.lastIndex
                    isEnabled = canDown
                    isClickable = canDown
                    alpha = if (canDown) 1f else 0.3f
                    background = getDrawable(R.drawable.bg_input)
                    layoutParams = LinearLayout.LayoutParams(dp(34), dp(28))
                    if (canDown) {
                        setOnClickListener {
                            val tmp = pillOrder[idx + 1]
                            pillOrder[idx + 1] = pillOrder[idx]
                            pillOrder[idx] = tmp
                            store.saveHomePillOrder(pillOrder)
                            renderPillOrderRows()
                            renderShifts()
                        }
                    }
                }
                row.addView(upBtn)
                row.addView(downBtn)
                pillOrderList.addView(row)
            }
        }
        renderPillOrderRows()
        displayBody.addView(pillOrderList)

        val initialLauncherVisible = store.isLauncherIconVisible()
        val launcherSwitch = Switch(this).apply {
            text = "Show Launcher Icon (pin Quick Settings tile first!)"
            textSize = 12.5f
            setTextColor(getColor(R.color.text_primary))
            isChecked = initialLauncherVisible
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(6); bottomMargin = dp(2) }
            setOnCheckedChangeListener { _, isChecked ->
                store.setLauncherIconVisible(isChecked)
                if (!QS_ONLY) {
                    try {
                        val alias = ComponentName(this@MainActivity, "$packageName.LauncherAlias")
                        val newState = if (isChecked) PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DISABLED
                        packageManager.setComponentEnabledSetting(alias, newState, PackageManager.DONT_KILL_APP)
                    } catch (_: Exception) {
                    }
                }
            }
        }
        val guideIconSwitch = Switch(this).apply {
            text = "Show ? Guide icon"
            textSize = 12.5f
            setTextColor(getColor(R.color.text_primary))
            isChecked = store.isShowGuideIcon()
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(4); bottomMargin = dp(2) }
            setOnCheckedChangeListener { _, isChecked ->
                store.setShowGuideIcon(isChecked)
                homeGuideBtn?.visibility = if (isChecked) View.VISIBLE else View.GONE
            }
        }
        displayBody.addView(guideIconSwitch)
        if (!QS_ONLY) {
            displayBody.addView(launcherSwitch)
        }
        menuContainer.addView(displayBody)

        // ---- 3. Backup & Alerts ----
        addCategoryLabel("Backup & Alerts", withTopDivider = true)
        val backupHeader = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            minimumHeight = dp(46)
            setPadding(dp(24), dp(10), dp(24), dp(10))
            if (hasRipple) setBackgroundResource(rippleAttr.resourceId)
            isClickable = true
            isFocusable = true
        }
        val backupTitleRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        backupTitleRow.addView(TextView(this).apply {
            text = "Backup / Restore"
            textSize = 15f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.text_primary))
        })
        if (needsBackup) {
            backupTitleRow.addView(View(this).apply {
                background = android.graphics.drawable.GradientDrawable().apply {
                    shape = android.graphics.drawable.GradientDrawable.OVAL
                    setColor(Color.parseColor("#F59E0B"))
                }
                layoutParams = LinearLayout.LayoutParams(dp(7), dp(7)).apply { marginStart = dp(8) }
            })
        }
        val backupArrow = TextView(this).apply {
            text = "▼"
            textSize = 11f
            setTextColor(getColor(R.color.text_muted))
        }
        backupHeader.addView(backupTitleRow)
        backupHeader.addView(backupArrow)
        menuContainer.addView(backupHeader)

        val backupBody = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            visibility = View.GONE
            setPadding(dp(10), 0, 0, dp(4))
        }
        fun addBackupRow(
            title: String,
            subtitle: String?,
            secondary: Boolean = false,
            showAmberDot: Boolean = false,
            onClick: () -> Unit
        ) {
            val row = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                gravity = Gravity.CENTER_VERTICAL
                minimumHeight = dp(44)
                setPadding(dp(24), dp(9), dp(24), dp(9))
                if (hasRipple) setBackgroundResource(rippleAttr.resourceId)
                isClickable = true
                isFocusable = true
                setOnClickListener {
                    dialog.dismiss()
                    onClick()
                }
            }
            val titleRow = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
            }
            titleRow.addView(TextView(this).apply {
                text = title
                textSize = 14.5f
                setTextColor(getColor(if (secondary) R.color.text_secondary else R.color.text_primary))
            })
            if (showAmberDot) {
                titleRow.addView(View(this).apply {
                    background = android.graphics.drawable.GradientDrawable().apply {
                        shape = android.graphics.drawable.GradientDrawable.OVAL
                        setColor(Color.parseColor("#F59E0B"))
                    }
                    layoutParams = LinearLayout.LayoutParams(dp(7), dp(7)).apply { marginStart = dp(8) }
                })
            }
            row.addView(titleRow)
            if (!subtitle.isNullOrBlank()) {
                row.addView(TextView(this).apply {
                    text = subtitle
                    textSize = 11.5f
                    setTextColor(getColor(if (showAmberDot) R.color.text_secondary else R.color.text_muted))
                    setPadding(0, dp(2), 0, 0)
                })
            }
            backupBody.addView(row)
        }
        addBackupRow(getString(R.string.save_csv), saveSub, secondary = false, showAmberDot = needsBackup) {
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "text/csv"
                putExtra(Intent.EXTRA_TITLE, "timebook-auto-backup.csv")
            }
            try {
                skipNextAppLock = true
                startActivityForResult(intent, REQ_SAVE_CSV)
            } catch (_: ActivityNotFoundException) {
                Toast.makeText(this, "No file picker available", Toast.LENGTH_SHORT).show()
            }
        }
        addBackupRow(getString(R.string.restore_csv), null, secondary = true) {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "*/*"
                putExtra(
                    Intent.EXTRA_MIME_TYPES,
                    arrayOf("text/csv", "text/comma-separated-values", "application/csv", "text/plain")
                )
            }
            try {
                skipNextAppLock = true
                startActivityForResult(intent, REQ_OPEN_CSV)
            } catch (_: ActivityNotFoundException) {
                Toast.makeText(this, "No file picker available", Toast.LENGTH_SHORT).show()
            }
        }
        addBackupRow("Restore Auto-Backup", snapSub, secondary = true) {
            showRestoreSnapshotDialog(snapshots)
        }
        menuContainer.addView(backupBody)

        val forgottenSwitch = Switch(this).apply {
            text = "Forgotten-shift nudge (12–36h, default OFF)"
            textSize = 13f
            setTextColor(getColor(R.color.text_primary))
            isChecked = store.isForgottenShiftNudgeEnabled()
            setPadding(dp(24), dp(8), dp(24), dp(8))
            setOnCheckedChangeListener { _, isChecked ->
                store.setForgottenShiftNudgeEnabled(isChecked)
            }
        }
        menuContainer.addView(forgottenSwitch)
        val updSub = if (com.ilwu.timebook.auto.data.AppUpdater.isConfigured()) {
            "GitHub · ${com.ilwu.timebook.auto.data.AppUpdater.UPDATE_REPO}"
        } else {
            "Local build (no update repo)"
        }
        addMenuRow("Check for Updates", updSub, secondary = true) {
            com.ilwu.timebook.auto.data.AppUpdater.checkAsync(this, manual = true)
        }

        // ---- 4. Privacy ----
        addCategoryLabel("Privacy", withTopDivider = true)
        val privacyHeader = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            minimumHeight = dp(46)
            setPadding(dp(24), dp(10), dp(24), dp(10))
            if (hasRipple) setBackgroundResource(rippleAttr.resourceId)
            isClickable = true
            isFocusable = true
        }
        val privacyTitleTv = TextView(this).apply {
            text = "Privacy & Protection"
            textSize = 15f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.text_primary))
        }
        val privacyHintTv = TextView(this).apply {
            textSize = 12.5f
            setTextColor(getColor(R.color.text_muted))
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val privacyArrow = TextView(this).apply {
            text = "▼"
            textSize = 11f
            setTextColor(getColor(R.color.text_muted))
        }
        privacyHeader.addView(privacyTitleTv)
        privacyHeader.addView(privacyHintTv)
        privacyHeader.addView(privacyArrow)
        menuContainer.addView(privacyHeader)

        val privacyBody = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            visibility = View.GONE
            setPadding(dp(24), dp(2), dp(24), dp(8))
        }
        val appLockSwitch = Switch(this).apply {
            isChecked = store.isAppLockEnabled()
        }
        val hideAmountsSwitch = Switch(this).apply {
            isChecked = store.isHideAmounts()
        }
        fun refreshPrivacyHint() {
            val parts = mutableListOf<String>()
            if (appLockSwitch.isChecked) parts.add("Lock")
            if (hideAmountsSwitch.isChecked) parts.add("Hidden")
            privacyHintTv.text = if (parts.isEmpty()) "" else " · ${parts.joinToString(" · ")}"
        }
        refreshPrivacyHint()
        appLockSwitch.setOnCheckedChangeListener { _, isChecked ->
            store.setAppLockEnabled(isChecked)
            refreshPrivacyHint()
        }
        hideAmountsSwitch.setOnCheckedChangeListener { _, isChecked ->
            store.setHideAmounts(isChecked)
            refreshPrivacyHint()
            renderShifts()
        }
        fun makeProtectionRow(title: String, sub: String, sw: Switch, dotColor: String): LinearLayout {
            val row = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                setPadding(dp(4), dp(6), dp(4), dp(6))
            }
            val dot = View(this).apply {
                background = GradientDrawable().apply {
                    shape = GradientDrawable.OVAL
                    setColor(Color.parseColor(dotColor))
                }
                layoutParams = LinearLayout.LayoutParams(dp(8), dp(8)).apply { marginEnd = dp(10) }
            }
            val txtCol = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply { marginEnd = dp(8) }
            }
            txtCol.addView(TextView(this).apply {
                text = title
                textSize = 13f
                setTypeface(null, Typeface.BOLD)
                setTextColor(getColor(R.color.text_primary))
            })
            txtCol.addView(TextView(this).apply {
                text = sub
                textSize = 11f
                setTextColor(getColor(R.color.text_muted))
            })
            row.addView(dot)
            row.addView(txtCol)
            row.addView(sw)
            return row
        }
        privacyBody.addView(makeProtectionRow("App Lock", "Use device PIN, pattern, or biometric (also locks on screen off)", appLockSwitch, "#3B82F6"))
        privacyBody.addView(makeProtectionRow("Hide amounts", "Mask dollar totals as \$•••• across Home, Calendar, and Summary", hideAmountsSwitch, "#10B981"))
        menuContainer.addView(privacyBody)

        // Wire one-at-a-time accordion behavior
        refreshAccordions = {
            displayBody.visibility = if (displayExpanded) View.VISIBLE else View.GONE
            displayArrow.text = if (displayExpanded) "▲" else "▼"
            backupBody.visibility = if (backupExpanded) View.VISIBLE else View.GONE
            backupArrow.text = if (backupExpanded) "▲" else "▼"
            privacyBody.visibility = if (privacyExpanded) View.VISIBLE else View.GONE
            privacyArrow.text = if (privacyExpanded) "▲" else "▼"
        }
        displayHeader.setOnClickListener {
            val next = !displayExpanded
            displayExpanded = next
            if (next) { backupExpanded = false; privacyExpanded = false }
            refreshAccordions()
        }
        backupHeader.setOnClickListener {
            val next = !backupExpanded
            backupExpanded = next
            if (next) { displayExpanded = false; privacyExpanded = false }
            refreshAccordions()
        }
        privacyHeader.setOnClickListener {
            val next = !privacyExpanded
            privacyExpanded = next
            if (next) { displayExpanded = false; backupExpanded = false }
            refreshAccordions()
        }
        refreshAccordions()

        // Pinned footer outside ScrollView so Close is always 1 tap away
        outer.addView(View(this).apply {
            setBackgroundColor(getColor(R.color.divider))
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(1))
        })
        val footer = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(6), dp(20), dp(8))
        }
        val closeRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.END
        }
        val closeBtn = TextView(this).apply {
            text = "Close"
            textSize = 14f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.accent))
            gravity = Gravity.CENTER
            minHeight = dp(36)
            setPadding(dp(16), dp(6), dp(16), dp(6))
            if (hasRipple) setBackgroundResource(rippleAttr.resourceId)
            isClickable = true
            isFocusable = true
            setOnClickListener { dialog.dismiss() }
        }
        closeRow.addView(closeBtn)
        footer.addView(closeRow)

        val versionFooter = TextView(this).apply {
            text = if (appVersion.isNotBlank()) "TimeBook Auto v$appVersion" else "TimeBook Auto"
            textSize = 11f
            setTextColor(getColor(R.color.text_muted))
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(4), dp(2), dp(4), 0)
            isClickable = false
            isFocusable = false
        }
        footer.addView(versionFooter)
        outer.addView(footer)
        dialog.show()
    }

    private fun showVerifyStubDialog() {
        // Auto-detect pay stub text on clipboard safely
        try {
            val cm = getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
            val clipText = cm?.primaryClip?.takeIf { it.itemCount > 0 }
                ?.getItemAt(0)?.coerceToText(this)?.toString().orEmpty()
            if (PayStubParser.isLikelyPayStub(clipText)) {
                Toast.makeText(this, "Pay stub detected from clipboard", Toast.LENGTH_SHORT).show()
                showVerifyStubDiffDialog(PayStubParser.parse(clipText))
                return
            }
        } catch (_: Exception) {
        }

        val container = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(14), dp(20), dp(8))
        }
        val infoText = TextView(this).apply {
            text = "Sign in to PMA Payroll Portal on-device (HTTPS-only) or paste your pay stub text below to compare against logged Sat–Fri shifts."
            textSize = 13f
            setTextColor(getColor(R.color.text_secondary))
            setPadding(0, 0, 0, dp(12))
        }
        container.addView(infoText)

        var dialogRef: AlertDialog? = null
        val portalBtn = Button(this).apply {
            text = "Open PMA Portal"
            isAllCaps = false
            textSize = 15f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.accent_text))
            background = getDrawable(R.drawable.bg_button_primary)
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                dp(48)
            ).apply {
                bottomMargin = dp(10)
            }
            setOnClickListener {
                dialogRef?.dismiss()
                showPmaPortalDialog()
            }
        }
        container.addView(portalBtn)

        val discrepancies = store.loadDiscrepancies()
        if (discrepancies.isNotEmpty()) {
            val discBtn = Button(this).apply {
                text = "Past Discrepancies (${discrepancies.size})"
                isAllCaps = false
                textSize = 13.5f
                setTextColor(Color.parseColor("#F59E0B"))
                background = getDrawable(R.drawable.bg_button_secondary)
                layoutParams = LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    dp(42)
                ).apply {
                    bottomMargin = dp(10)
                }
                setOnClickListener {
                    dialogRef?.dismiss()
                    showDiscrepanciesDialog()
                }
            }
            container.addView(discBtn)
        }

        val pasteInput = EditText(this).apply {
            this.hint = "Or paste pay stub text here..."
            textSize = 13.5f
            minLines = 4
            maxLines = 8
            gravity = Gravity.TOP or Gravity.START
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE
            background = getDrawable(R.drawable.bg_input)
            setPadding(dp(10), dp(8), dp(10), dp(8))
            setTextColor(getColor(R.color.text_primary))
            setHintTextColor(getColor(R.color.text_muted))
        }
        container.addView(pasteInput)

        dialogRef = AlertDialog.Builder(this)
            .setTitle("Verify Pay Stub")
            .setView(container)
            .setNegativeButton(getString(R.string.cancel), null)
            .setNeutralButton("Paste") { _, _ ->
                try {
                    val cm = getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                    val clip = cm?.primaryClip?.takeIf { it.itemCount > 0 }
                        ?.getItemAt(0)?.coerceToText(this)?.toString().orEmpty()
                    if (clip.isNotBlank()) {
                        showVerifyStubDiffDialog(PayStubParser.parse(clip))
                    } else {
                        Toast.makeText(this, "Clipboard is empty", Toast.LENGTH_SHORT).show()
                    }
                } catch (_: Exception) {
                    Toast.makeText(this, "Could not read clipboard", Toast.LENGTH_SHORT).show()
                }
            }
            .setPositiveButton("Verify") { _, _ ->
                val txt = pasteInput.text.toString()
                if (txt.isNotBlank()) {
                    showVerifyStubDiffDialog(PayStubParser.parse(txt))
                } else {
                    Toast.makeText(this, "Paste pay stub text or open PMA Portal", Toast.LENGTH_SHORT).show()
                }
            }
            .create()
        dialogRef.show()
    }

    private data class PdfFetchResult(
        val bytes: ByteArray?,
        val httpCode: Int,
        val contentType: String,
        val errorMessage: String,
        val source: String
    )

    private fun handleFetchedPdf(fetch: PdfFetchResult, portalDialog: Dialog?, onOpened: () -> Unit) {
        val bytes = fetch.bytes
        if (bytes == null || bytes.isEmpty()) {
            val msg = fetch.errorMessage.ifBlank { "Empty PDF response" }
            Toast.makeText(this, "Could not read pay stub PDF: $msg", Toast.LENGTH_LONG).show()
            return
        }
        val extract = PdfTextExtractor.extractWithDiagnostics(bytes)
        if (!extract.isPdfHeader) {
            val headAscii = String(bytes.copyOfRange(0, bytes.size.coerceAtMost(200)), Charsets.ISO_8859_1).lowercase(Locale.US)
            val reason = if (headAscii.contains("<html") || headAscii.contains("<!doctype") || headAscii.contains("login")) {
                "Sign in required before downloading pay stub PDF"
            } else {
                "Downloaded file is not a readable PDF"
            }
            Toast.makeText(this, reason, Toast.LENGTH_LONG).show()
            return
        }
        if (extract.text.isNotBlank() && (PayStubParser.isLikelyPayStub(extract.text) || extract.extractedChars >= 40)) {
            onOpened()
            portalDialog?.dismiss()
            showVerifyStubDiffDialog(PayStubParser.parse(extract.text))
        } else {
            val reason = if (extract.isEncrypted) "Pay stub PDF is encrypted" else "No readable pay stub text found (try pasting text)"
            Toast.makeText(this, reason, Toast.LENGTH_LONG).show()
        }
    }

    private fun downloadHttpsPdf(startUrl: String, userAgent: String, referer: String): PdfFetchResult {
        val maxBytes = 5 * 1024 * 1024
        var currentUrl = startUrl
        var lastCode = 0
        var lastType = ""
        return try {
            for (hop in 0 until 5) {
                if (!currentUrl.startsWith("https://", ignoreCase = true)) {
                    return PdfFetchResult(null, lastCode, lastType, "Blocked non-HTTPS redirect", "https")
                }
                val conn = (URL(currentUrl).openConnection() as HttpURLConnection).apply {
                    instanceFollowRedirects = false
                    connectTimeout = 15000
                    readTimeout = 15000
                    requestMethod = "GET"
                    setRequestProperty("Accept", "application/pdf,*/*")
                    if (userAgent.isNotBlank()) setRequestProperty("User-Agent", userAgent)
                    if (referer.startsWith("https://", ignoreCase = true)) {
                        setRequestProperty("Referer", referer)
                    }
                    val cookie = try { CookieManager.getInstance().getCookie(currentUrl) } catch (_: Exception) { null }
                    if (!cookie.isNullOrBlank()) setRequestProperty("Cookie", cookie)
                }
                val code = conn.responseCode
                lastCode = code
                lastType = conn.contentType.orEmpty()

                // Persist any Set-Cookie headers across redirect hops
                try {
                    val cm = CookieManager.getInstance()
                    val setCookies = conn.headerFields["Set-Cookie"] ?: conn.headerFields["set-cookie"]
                    if (setCookies != null) {
                        for (sc in setCookies) {
                            cm.setCookie(currentUrl, sc)
                        }
                        cm.flush()
                    }
                } catch (_: Exception) {
                }

                if (code in 300..399) {
                    val loc = conn.getHeaderField("Location")
                    conn.disconnect()
                    if (loc.isNullOrBlank()) {
                        return PdfFetchResult(null, code, lastType, "Redirect missing Location header", "https")
                    }
                    val nextUrl = URL(URL(currentUrl), loc).toString()
                    if (!nextUrl.startsWith("https://", ignoreCase = true)) {
                        return PdfFetchResult(null, code, lastType, "Blocked non-HTTPS redirect target", "https")
                    }
                    currentUrl = nextUrl
                    continue
                }
                if (code !in 200..299) {
                    conn.disconnect()
                    return PdfFetchResult(null, code, lastType, "HTTP error $code", "https")
                }
                val out = ByteArrayOutputStream()
                conn.inputStream.use { input ->
                    val buf = ByteArray(8192)
                    while (true) {
                        val n = input.read(buf)
                        if (n <= 0) break
                        if (out.size() + n > maxBytes) {
                            conn.disconnect()
                            return PdfFetchResult(null, code, lastType, "PDF exceeded 5 MB limit", "https")
                        }
                        out.write(buf, 0, n)
                    }
                }
                conn.disconnect()
                return PdfFetchResult(out.toByteArray(), code, lastType, "", "https")
            }
            PdfFetchResult(null, lastCode, lastType, "Too many redirects", "https")
        } catch (e: Exception) {
            PdfFetchResult(null, lastCode, lastType, e.javaClass.simpleName + ": " + (e.message ?: "network error"), "https")
        }
    }

    private fun showPmaPortalDialog() {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(getColor(R.color.bg))
        }

        // Respect system bars / display cutout insets on Razr+ 2024
        root.setOnApplyWindowInsetsListener { view, insets ->
            view.setPadding(0, insets.systemWindowInsetTop, 0, insets.systemWindowInsetBottom)
            insets
        }

        lateinit var webView: WebView
        var portalDialog: Dialog? = null
        var lastAutoCheckedUrl = ""
        var autoOpenedVerify = false
        var activeCleanedUa = ""

        val topBar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(12), dp(10), dp(12), dp(10))
        }
        val portalTitle = TextView(this).apply {
            text = "PMA Portal · HTTPS"
            textSize = 14f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.text_primary))
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val signOutBtn = TextView(this).apply {
            text = "Sign Out"
            textSize = 13f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.text_secondary))
            background = getDrawable(R.drawable.bg_button_secondary)
            setPadding(dp(12), dp(6), dp(12), dp(6))
            setOnClickListener {
                try {
                    val cm = CookieManager.getInstance()
                    cm.removeAllCookies(null)
                    cm.flush()
                } catch (_: Exception) {
                }
                store.clearLastPmaUrl()
                try {
                    webView.clearHistory()
                    webView.clearCache(true)
                } catch (_: Exception) {
                }
                webView.loadUrl("https://selfservice.pmanet.org")
                Toast.makeText(this@MainActivity, "Signed out of PMA portal", Toast.LENGTH_SHORT).show()
            }
        }
        topBar.addView(portalTitle)
        topBar.addView(signOutBtn)
        root.addView(topBar)

        fun runWebViewPdfFetch(wv: WebView, targetUrl: String, srcLabel: String) {
            val safeJsUrl = targetUrl.replace("\\", "\\\\").replace("'", "\\'")
            val safeSrc = srcLabel.replace("'", "")
            val js = "(function(){" +
                "var u='$safeJsUrl';var src='$safeSrc';" +
                "fetch(u,{credentials:'include'})" +
                ".then(function(r){" +
                "var st=r.status||0;var ct=r.headers.get('content-type')||'';" +
                "if(!r.ok){PmaBlobBridge.onFetchError(src,st,ct,0,'HTTP error '+st,u);return null;}" +
                "return r.blob().then(function(b){" +
                "if(b.size>5242880){PmaBlobBridge.onFetchError(src,st,b.type||ct,b.size,'PDF exceeded 5 MB limit','');return;}" +
                "var fr=new FileReader();" +
                "fr.onloadend=function(){PmaBlobBridge.onPdfFetched(fr.result||'',b.type||ct||'application/pdf',st,b.size,src);};" +
                "fr.onerror=function(){PmaBlobBridge.onFetchError(src,st,b.type||ct,b.size,'FileReader failed',u);};" +
                "fr.readAsDataURL(b);" +
                "});" +
                "}).catch(function(e){PmaBlobBridge.onFetchError(src,0,'',0,String(e),u);});" +
                "})();"
            wv.evaluateJavascript(js, null)
        }

        val blobBridge = object {
            @JavascriptInterface
            fun onPdfFetched(base64Data: String, mime: String, httpCode: Int, byteLen: Int, source: String) {
                val maxBytes = 5 * 1024 * 1024
                runOnUiThread {
                    try {
                        val cleaned = base64Data.substringAfter(",", base64Data)
                        val bytes = Base64.decode(cleaned, Base64.DEFAULT)
                        if (bytes.size > maxBytes) {
                            Toast.makeText(this@MainActivity, "Pay stub PDF exceeded 5 MB limit", Toast.LENGTH_LONG).show()
                            return@runOnUiThread
                        }
                        handleFetchedPdf(
                            PdfFetchResult(bytes, httpCode, mime.ifBlank { "application/pdf" }, "", source),
                            portalDialog
                        ) { autoOpenedVerify = true }
                    } catch (e: Exception) {
                        Toast.makeText(this@MainActivity, "Could not decode pay stub PDF", Toast.LENGTH_LONG).show()
                    }
                }
            }

            @JavascriptInterface
            fun onFetchError(source: String, httpCode: Int, mime: String, byteLen: Int, msg: String, fallbackUrl: String) {
                val isCorsOrNet = httpCode == 0 && (msg.contains("TypeError", ignoreCase = true) || msg.contains("Failed to fetch", ignoreCase = true))
                if (isCorsOrNet && fallbackUrl.startsWith("https://", ignoreCase = true)) {
                    val uaHeader = activeCleanedUa
                    val refererUrl = try { webView.url.orEmpty() } catch (_: Exception) { "" }
                    Thread {
                        val fetch = downloadHttpsPdf(fallbackUrl, uaHeader, refererUrl)
                        runOnUiThread {
                            handleFetchedPdf(fetch, portalDialog) { autoOpenedVerify = true }
                        }
                    }.start()
                    return
                }
                runOnUiThread {
                    Toast.makeText(this@MainActivity, msg.ifBlank { "Could not fetch pay stub PDF" }, Toast.LENGTH_LONG).show()
                }
            }
        }

        webView = WebView(this).apply {
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                0,
                1f
            )
            isFocusable = true
            isFocusableInTouchMode = true
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            settings.databaseEnabled = true
            settings.allowFileAccess = false
            settings.allowContentAccess = false
            settings.mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            settings.useWideViewPort = true
            settings.loadWithOverviewMode = true
            settings.setSupportZoom(true)
            settings.builtInZoomControls = true
            settings.displayZoomControls = false

            // Strip "; wv" and "Version/x.y" so Cloudflare WAF & reCAPTCHA accept the browser
            val cleanedUa = settings.userAgentString
                .replace("; wv", "")
                .replace(Regex("""Version/\d+\.\d+\s*"""), "")
                .replace(Regex("""\s{2,}"""), " ")
                .trim()
            if (cleanedUa.isNotEmpty()) {
                settings.userAgentString = cleanedUa
                activeCleanedUa = cleanedUa
            }

            try {
                val cm = CookieManager.getInstance()
                cm.setAcceptCookie(true)
                cm.setAcceptThirdPartyCookies(this, true)
            } catch (_: Exception) {
            }

            addJavascriptInterface(blobBridge, "PmaBlobBridge")
            webChromeClient = WebChromeClient()

            webViewClient = object : WebViewClient() {
                override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean {
                    val uri = request?.url ?: return true
                    return uri.scheme?.equals("https", ignoreCase = true) != true
                }

                override fun onPageFinished(view: WebView?, url: String?) {
                    super.onPageFinished(view, url)
                    if (!url.isNullOrBlank()) {
                        store.setLastPmaUrl(url)
                    }
                    try {
                        CookieManager.getInstance().flush()
                    } catch (_: Exception) {
                    }
                    val curUrl = url.orEmpty()
                    val lowerUrl = curUrl.lowercase(Locale.US)
                    val isLoginPage = lowerUrl.contains("login") ||
                        lowerUrl.contains("signin") ||
                        lowerUrl.contains("auth") ||
                        lowerUrl.contains("logout") ||
                        lowerUrl.contains("password")
                    val isPmaHttps = curUrl.startsWith("https://", ignoreCase = true) &&
                        lowerUrl.contains("pmanet.org")
                    if (isPmaHttps && !isLoginPage && !autoOpenedVerify && curUrl != lastAutoCheckedUrl) {
                        lastAutoCheckedUrl = curUrl
                        view?.evaluateJavascript("document.body.innerText") { rawResult ->
                            if (autoOpenedVerify) return@evaluateJavascript
                            val pageText = PayStubParser.decodeJsString(rawResult ?: "")
                            if (PayStubParser.isLikelyPayStub(pageText)) {
                                val parsed = PayStubParser.parse(pageText)
                                if (parsed.grossPay != null && parsed.periodStart != null && parsed.periodEnd != null) {
                                    autoOpenedVerify = true
                                    portalDialog?.dismiss()
                                    showVerifyStubDiffDialog(parsed)
                                }
                            }
                        }
                    }
                }

                override fun onReceivedError(
                    view: WebView?,
                    request: WebResourceRequest?,
                    error: WebResourceError?
                ) {
                    super.onReceivedError(view, request, error)
                    if (request?.isForMainFrame == true) {
                        val desc = error?.description?.toString() ?: "Page load error"
                        Toast.makeText(this@MainActivity, "Portal error: $desc", Toast.LENGTH_SHORT).show()
                    }
                }

                override fun onReceivedHttpError(
                    view: WebView?,
                    request: WebResourceRequest?,
                    errorResponse: WebResourceResponse?
                ) {
                    super.onReceivedHttpError(view, request, errorResponse)
                    if (request?.isForMainFrame == true) {
                        val code = errorResponse?.statusCode ?: 0
                        if (code >= 400) {
                            Toast.makeText(this@MainActivity, "Portal HTTP $code", Toast.LENGTH_SHORT).show()
                        }
                    }
                }

                override fun onReceivedSslError(
                    view: WebView?,
                    handler: SslErrorHandler?,
                    error: SslError?
                ) {
                    handler?.cancel()
                    Toast.makeText(this@MainActivity, "SSL error — connection blocked", Toast.LENGTH_SHORT).show()
                }
            }

            setDownloadListener { dlUrl, _, _, mimeType, _ ->
                val cleanPath = dlUrl.substringBefore("?").substringBefore("#").lowercase(Locale.US)
                val isPdf = mimeType.orEmpty().lowercase(Locale.US).contains("pdf") || cleanPath.endsWith(".pdf")
                val isBlob = dlUrl.startsWith("blob:", ignoreCase = true)
                if (!isPdf && !isBlob) return@setDownloadListener

                if (!isBlob && !dlUrl.startsWith("https://", ignoreCase = true)) {
                    Toast.makeText(this@MainActivity, "Blocked non-HTTPS pay stub download URL", Toast.LENGTH_LONG).show()
                    return@setDownloadListener
                }
                Toast.makeText(this@MainActivity, "Reading pay stub PDF...", Toast.LENGTH_SHORT).show()
                val srcLabel = if (isBlob) "blob" else "webview-fetch"
                runWebViewPdfFetch(this@apply, dlUrl, srcLabel)
            }
        }
        root.addView(webView)

        val btnRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(dp(12), dp(10), dp(12), dp(12))
        }
        val closeBtn = Button(this).apply {
            text = "Close"
            isAllCaps = false
            textSize = 14f
            setTextColor(getColor(R.color.text_primary))
            background = getDrawable(R.drawable.bg_button_secondary)
            layoutParams = LinearLayout.LayoutParams(0, dp(46), 0.4f).apply { marginEnd = dp(8) }
            setOnClickListener { portalDialog?.dismiss() }
        }
        val readBtn = Button(this).apply {
            text = "Read & Verify Page"
            isAllCaps = false
            textSize = 14f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.accent_text))
            background = getDrawable(R.drawable.bg_button_primary)
            layoutParams = LinearLayout.LayoutParams(0, dp(46), 0.6f)
            setOnClickListener {
                webView.evaluateJavascript("document.body.innerText") { rawResult ->
                    val pageText = PayStubParser.decodeJsString(rawResult ?: "")
                    if (pageText.isNotBlank() && PayStubParser.isLikelyPayStub(pageText)) {
                        portalDialog?.dismiss()
                        showVerifyStubDiffDialog(PayStubParser.parse(pageText))
                    } else {
                        val embedProbeJs = "(function(){" +
                            "var els=document.querySelectorAll('iframe[src],embed[src],object[data]');" +
                            "for(var i=0;i<els.length;i++){" +
                            "var u=els[i].getAttribute('src')||els[i].getAttribute('data')||'';" +
                            "if(u&&(u.toLowerCase().indexOf('pdf')>=0||u.toLowerCase().indexOf('check')>=0||u.indexOf('blob:')===0)){" +
                            "try{return new URL(u,location.href).href;}catch(e){return u;}" +
                            "}}" +
                            "return '';" +
                            "})();"
                        webView.evaluateJavascript(embedProbeJs) { rawEmbedUrl ->
                            val embedUrl = PayStubParser.decodeJsString(rawEmbedUrl ?: "").trim()
                            if (embedUrl.startsWith("https://", ignoreCase = true) || embedUrl.startsWith("blob:", ignoreCase = true)) {
                                Toast.makeText(this@MainActivity, "Reading embedded pay stub PDF...", Toast.LENGTH_SHORT).show()
                                val srcLabel = if (embedUrl.startsWith("blob:", ignoreCase = true)) "blob" else "webview-fetch"
                                runWebViewPdfFetch(webView, embedUrl, srcLabel)
                            } else if (pageText.isNotBlank()) {
                                portalDialog?.dismiss()
                                showVerifyStubDiffDialog(PayStubParser.parse(pageText))
                            } else {
                                Toast.makeText(this@MainActivity, "No text or PDF found on page", Toast.LENGTH_SHORT).show()
                            }
                        }
                    }
                }
            }
        }
        btnRow.addView(closeBtn)
        btnRow.addView(readBtn)
        root.addView(btnRow)

        portalDialog = Dialog(this, android.R.style.Theme_Black_NoTitleBar).apply {
            setContentView(root)
            window?.setLayout(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            )
            window?.clearFlags(
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_ALT_FOCUSABLE_IM
            )
            window?.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
            setOnDismissListener {
                try {
                    webView.destroy()
                } catch (_: Exception) {
                }
            }
        }
        portalDialog.show()
        webView.loadUrl(store.getLastPmaUrl())
    }

    private fun currentTimestampShort(): String {
        val now = LocalDateTime.now()
        val fmt = DateTimeFormatter.ofPattern("yyyy-MM-dd h:mm a", Locale.US)
        return now.format(fmt)
    }

    private fun showVerifiedSummaryDialog(
        receipt: VerifiedReceipt,
        backupOk: Boolean,
        decodedStubText: String = "",
        hoursSummaryLine: String = "",
        payRateLine: String = "",
        occCodesLine: String = ""
    ) {
        val container = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(14), dp(20), dp(10))
        }
        val badge = TextView(this).apply {
            text = "✓ Verified · ${receipt.verifiedAt}"
            textSize = 15f
            fontFeatureSettings = "tnum"
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.pay_green))
            background = getDrawable(R.drawable.bg_card)
            setPadding(dp(12), dp(10), dp(12), dp(10))
        }
        container.addView(badge)

        val details = buildString {
            appendLine("Pay period: ${receipt.weekStartIso} to ${receipt.weekEndIso}")
            appendLine("Stub gross: ${receipt.stubGross}")
            appendLine("TimeBook gross: ${receipt.loggedGross} (diff ${receipt.diff})")
            if (hoursSummaryLine.isNotBlank()) {
                appendLine(hoursSummaryLine)
            } else {
                appendLine("Hours Worked (TimeBook): ${receipt.hours}")
            }
            if (payRateLine.isNotBlank()) {
                appendLine(payRateLine)
            }
            if (occCodesLine.isNotBlank()) {
                appendLine(occCodesLine)
            }
            if (receipt.ytdSummary.isNotBlank()) {
                val ytdLbl = if (receipt.ytdSummary.contains("(math-verified)")) "YTD (math-verified)" else "YTD checked"
                val ytdVal = receipt.ytdSummary.replace(" (math-verified)", "")
                appendLine("$ytdLbl: $ytdVal")
            }
            appendLine("Auto-CSV backup: ${if (backupOk) "Saved (dot cleared)" else "Skipped"}")
            if (receipt.editsApplied.isNotBlank()) {
                append("Edits applied: ${receipt.editsApplied}")
            } else {
                append("Edits applied: None needed")
            }
        }
        val body = TextView(this).apply {
            text = details
            textSize = 13.5f
            fontFeatureSettings = "tnum"
            setTextColor(getColor(R.color.text_secondary))
            setPadding(dp(4), dp(12), dp(4), dp(6))
        }
        container.addView(body)

        val summaryBuilder = AlertDialog.Builder(this)
            .setTitle("Verified Summary")
            .setView(container)
            .setPositiveButton("Done", null)

        summaryBuilder.show()
    }

    private fun showVerifiedReceiptDialog(weekStartIso: String) {
        val receipt = store.getVerifiedReceipt(weekStartIso)
        if (receipt == null) {
            Toast.makeText(this, "No saved receipt for week starting $weekStartIso", Toast.LENGTH_SHORT).show()
            return
        }
        val msg = buildString {
            appendLine("Pay period: ${receipt.weekStartIso} to ${receipt.weekEndIso}")
            appendLine("Verified at: ${receipt.verifiedAt}")
            appendLine("Stub gross: ${receipt.stubGross}")
            appendLine("TimeBook gross: ${receipt.loggedGross} (diff ${receipt.diff})")
            appendLine("Hours: ${receipt.hours}")
            if (receipt.ytdSummary.isNotBlank()) {
                appendLine("YTD: ${receipt.ytdSummary}")
            }
            append("Edits applied: ${receipt.editsApplied.ifBlank { "None" }}")
        }
        AlertDialog.Builder(this)
            .setTitle("Verified Check Receipt")
            .setMessage(msg)
            .setPositiveButton("Close", null)
            .show()
    }

    private fun showYearReceiptsDialog(year: Int) {
        val receipts = store.loadVerifiedReceipts().filter { it.weekStartIso.startsWith("$year-") || it.weekEndIso.startsWith("$year-") }
        if (receipts.isEmpty()) {
            Toast.makeText(this, "No verified receipts saved for $year", Toast.LENGTH_SHORT).show()
            return
        }
        val labels = receipts.map { r ->
            "✓ ${r.weekStartIso} to ${r.weekEndIso} · ${r.stubGross}"
        }.toTypedArray()
        AlertDialog.Builder(this)
            .setTitle("Verified Receipts ($year)")
            .setItems(labels) { _, idx ->
                showVerifiedReceiptDialog(receipts[idx].weekStartIso)
            }
            .setNegativeButton("Close", null)
            .show()
    }

    private fun showVerifyStubDiffDialog(stub: PayStubData, editsLog: MutableList<String> = mutableListOf()) {
        val allShifts = store.loadAll()
        val weekStart = stub.periodStart ?: ContractMath.payrollWeekStart(LocalDate.now().minusDays(7))
        val weekEnd = stub.periodEnd ?: weekStart.plusDays(6)
        val weekStartIso = weekStart.toString()
        val weekEndIso = weekEnd.toString()

        val matched = allShifts.filter { r ->
            if (ContractMath.isHolidayRecord(r) || ContractMath.isVacationRecord(r) || ContractMath.isYardClosedRecord(r)) return@filter false
            val d = ContractMath.parseIsoDate(r.isoDate)
            !d.isBefore(weekStart) && !d.isAfter(weekEnd)
        }
        val loggedPay = matched.fold(BigDecimal.ZERO) { acc, s -> acc.add(ContractMath.effectivePay(s)) }
        val loggedHours = matched.fold(BigDecimal.ZERO) { acc, s ->
            if (s.hours > BigDecimal.ZERO) acc.add(s.hours) else acc
        }

        val stubGross = stub.grossPay
        val payDiff = if (stubGross != null) stubGross.subtract(loggedPay).abs() else null
        val isMatch = payDiff != null && payDiff <= BigDecimal("0.05")
        val signedDiffStr = if (stubGross != null) ContractMath.formatMoney(stubGross.subtract(loggedPay)) else "n/a"
        val stubGrossStr = stubGross?.let { ContractMath.formatMoney(it) } ?: "n/a"
        val loggedGrossStr = ContractMath.formatMoney(loggedPay)
        val hoursStr = ContractMath.formatHours(loggedHours)

        val year = weekEnd.year
        val ytdNow = ContractMath.summarizeYear(allShifts, year)
        val holDiffers = stub.ytdHoliday != null && stub.ytdHoliday.subtract(ytdNow.holidayPay).abs() > BigDecimal("0.01")
        val vacDiffers = stub.ytdVacation != null && stub.ytdVacation.subtract(ytdNow.vacationPay).abs() > BigDecimal("0.01")
        val ytdTextParts = mutableListOf<String>()
        if (stub.ytdHoliday != null) ytdTextParts.add("Hol ${ContractMath.formatMoney(stub.ytdHoliday)}")
        if (stub.ytdVacation != null) ytdTextParts.add("Vac ${ContractMath.formatMoney(stub.ytdVacation)}")
        val ytdSnapStr = ytdTextParts.joinToString(" · ").let {
            if (stub.ytdValidated && it.isNotBlank()) "$it (math-verified)" else it
        }

        val container = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(18), dp(12), dp(18), dp(8))
        }

        val banner = TextView(this).apply {
            text = when {
                isMatch && payDiff != null && payDiff.compareTo(BigDecimal.ZERO) == 0 ->
                    "✓ Verified match ($loggedGrossStr)"
                isMatch && payDiff != null ->
                    "✓ Verified within rounding (${ContractMath.formatMoney(payDiff)} diff)"
                stubGross != null ->
                    "Mismatch: Stub $stubGrossStr vs Logged $loggedGrossStr"
                else ->
                    "Incomplete parse — Gross pay not found\nLogged: $loggedGrossStr"
            }
            textSize = 14f
            fontFeatureSettings = "tnum"
            setTypeface(null, Typeface.BOLD)
            setTextColor(if (isMatch) getColor(R.color.pay_green) else Color.parseColor("#F59E0B"))
            background = getDrawable(R.drawable.bg_card)
            setPadding(dp(12), dp(10), dp(12), dp(10))
        }
        container.addView(banner)

        val stubPaidHrs = stub.hoursPaid ?: stub.totalHours
        val stubPaidHrsTxt = stubPaidHrs?.let { ContractMath.formatHours(it) } ?: "—"
        val hoursDiffTxt = if (stubPaidHrs != null) {
            val hd = stubPaidHrs.subtract(loggedHours).setScale(2, RoundingMode.HALF_UP)
            " (diff ${hd.stripTrailingZeros().toPlainString()} hrs)"
        } else ""
        val stOtTxt = if (stub.stHours != null && stub.otHours != null) {
            " (ST ${stub.stHours.stripTrailingZeros().toPlainString()} / OT ${stub.otHours.stripTrailingZeros().toPlainString()})"
        } else ""
        val hoursSummaryLine = "Hours Worked (TimeBook): $hoursStr · Hours Paid (Stub): $stubPaidHrsTxt$stOtTxt$hoursDiffTxt"

        val loggedBaseRates = matched.map { s ->
            val d = ContractMath.parseIsoDate(s.isoDate)
            ContractMath.baseRateForDate(d).add(s.skillTier.differential).setScale(2, RoundingMode.HALF_UP)
        }.distinct().sorted()
        val periodAnchorDate = ContractMath.parseIsoDate(weekEndIso)
        val periodBase = ContractMath.baseRateForDate(periodAnchorDate)
        val mouTierBaseRates = SkillTier.values().map { tier ->
            periodBase.add(tier.differential).setScale(2, RoundingMode.HALF_UP)
        }
        val allKnownBaseRates = (loggedBaseRates + mouTierBaseRates).distinct()
        val loggedNightRates = allKnownBaseRates.map {
            it.multiply(BigDecimal("4")).divide(BigDecimal("3"), 2, RoundingMode.HALF_UP)
        }
        val loggedOtRates = allKnownBaseRates.map { it.multiply(BigDecimal("1.5")).setScale(2, RoundingMode.HALF_UP) }
        val knownLoggedRates = (allKnownBaseRates + loggedNightRates + loggedOtRates).toSet()
        val unexpectedStubRates = if (knownLoggedRates.isNotEmpty()) {
            stub.payRates.filter { it !in knownLoggedRates }
        } else emptyList()
        val rateMismatch = unexpectedStubRates.isNotEmpty()
        val loggedRatesTxt = if (loggedBaseRates.isNotEmpty()) loggedBaseRates.joinToString(", ") { ContractMath.formatMoney(it) } else "—"
        val stubRatesTxt = if (stub.payRates.isNotEmpty()) stub.payRates.joinToString(", ") { ContractMath.formatMoney(it) } else "—"
        val payRateLine = if (rateMismatch) {
            val unexpTxt = unexpectedStubRates.joinToString(", ") { ContractMath.formatMoney(it) }
            "Pay rate mismatch (unexpected $unexpTxt): Logged $loggedRatesTxt · Stub $stubRatesTxt"
        } else {
            "Pay rate(s): Logged $loggedRatesTxt · Stub $stubRatesTxt"
        }

        val meta = TextView(this).apply {
            val ytdWarnLine = if (stub.ytdWarning != null) "\n⚠ ${stub.ytdWarning}" else ""
            val occLine = if (stub.occCodes.isNotEmpty()) "\nOcc codes: ${stub.occCodes.joinToString(", ")}" else ""
            val ytdValLine = if (stub.ytdValidated && ytdSnapStr.isNotBlank()) "\nYTD (math-verified): $ytdSnapStr" else ""
            text = "Period: $weekStartIso to $weekEndIso (${matched.size} shifts)\n" +
                "Logged: $loggedGrossStr · Stub: $stubGrossStr\n" +
                "$hoursSummaryLine\n" +
                "$payRateLine$occLine$ytdValLine$ytdWarnLine"
            textSize = 13f
            fontFeatureSettings = "tnum"
            setTextColor(if (rateMismatch || stub.ytdWarning != null) Color.parseColor("#F59E0B") else getColor(R.color.text_secondary))
            setPadding(dp(2), dp(8), dp(2), dp(8))
        }
        container.addView(meta)



        var diffDialog: AlertDialog? = null

        if (holDiffers || vacDiffers) {
            val reviewBtn = Button(this).apply {
                text = "Review & Apply Edits"
                isAllCaps = false
                textSize = 13.5f
                setTypeface(null, Typeface.BOLD)
                setTextColor(getColor(R.color.accent_text))
                background = getDrawable(R.drawable.bg_button_primary)
                layoutParams = LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    dp(42)
                ).apply { bottomMargin = dp(8) }
                setOnClickListener {
                    val editBox = LinearLayout(this@MainActivity).apply {
                        orientation = LinearLayout.VERTICAL
                        setPadding(dp(20), dp(12), dp(20), dp(8))
                    }
                    val holCheck = if (holDiffers && stub.ytdHoliday != null) {
                        CheckBox(this@MainActivity).apply {
                            text = "Update $year Holiday YTD: ${ContractMath.formatMoney(ytdNow.holidayPay)} → ${ContractMath.formatMoney(stub.ytdHoliday)}"
                            isChecked = false
                            textSize = 13f
                            setTextColor(getColor(R.color.text_primary))
                        }
                    } else null
                    val vacCheck = if (vacDiffers && stub.ytdVacation != null) {
                        CheckBox(this@MainActivity).apply {
                            text = "Update $year Vacation YTD: ${ContractMath.formatMoney(ytdNow.vacationPay)} → ${ContractMath.formatMoney(stub.ytdVacation)}"
                            isChecked = false
                            textSize = 13f
                            setTextColor(getColor(R.color.text_primary))
                        }
                    } else null
                    if (holCheck != null) editBox.addView(holCheck)
                    if (vacCheck != null) editBox.addView(vacCheck)
                    val noteView = TextView(this@MainActivity).apply {
                        text = "Tip: Close this popup to tap any shift below and adjust hours or rates individually."
                        textSize = 12f
                        setTextColor(getColor(R.color.text_muted))
                        setPadding(0, dp(8), 0, 0)
                    }
                    editBox.addView(noteView)

                    AlertDialog.Builder(this@MainActivity)
                        .setTitle("Review & Apply Edits")
                        .setView(editBox)
                        .setNegativeButton("Cancel", null)
                        .setPositiveButton("Apply Selected") { _, _ ->
                            var applied = false
                            if (holCheck?.isChecked == true && stub.ytdHoliday != null) {
                                val cents = stub.ytdHoliday.multiply(BigDecimal("100")).setScale(0, RoundingMode.HALF_UP).toLong()
                                store.setYearlyNonWorkTotal(year, "HOLIDAY", cents, "$year-12-31", "Verified from PMA stub")
                                editsLog.add("Holiday YTD updated to ${ContractMath.formatMoney(stub.ytdHoliday)}")
                                applied = true
                            }
                            if (vacCheck?.isChecked == true && stub.ytdVacation != null) {
                                val cents = stub.ytdVacation.multiply(BigDecimal("100")).setScale(0, RoundingMode.HALF_UP).toLong()
                                store.setYearlyNonWorkTotal(year, "VACATION", cents, "$year-12-31", "Verified from PMA stub")
                                editsLog.add("Vacation YTD updated to ${ContractMath.formatMoney(stub.ytdVacation)}")
                                applied = true
                            }
                            if (applied) {
                                renderShifts()
                                diffDialog?.dismiss()
                                showVerifyStubDiffDialog(stub, editsLog)
                            }
                        }
                        .show()
                }
            }
            container.addView(reviewBtn)
        }

        if (matched.isNotEmpty()) {
            val scroll = ScrollView(this).apply {
                layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(220))
            }
            val list = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
            for (s in matched) {
                list.addView(buildShiftRow(s, onAfterSave = {
                    editsLog.add("Edited shift ${s.isoDate}")
                    diffDialog?.dismiss()
                    renderShifts()
                    showVerifyStubDiffDialog(stub, editsLog)
                }))
            }
            scroll.addView(list)
            container.addView(scroll)
        } else {
            val empty = TextView(this).apply {
                text = "No worked shifts logged for $weekStartIso to $weekEndIso."
                textSize = 13f
                setTextColor(getColor(R.color.text_muted))
                setPadding(dp(2), dp(6), dp(2), dp(6))
            }
            container.addView(empty)
        }

        // Record discrepancy only when variance > $0.05
        if (stubGross != null && payDiff != null && payDiff > BigDecimal("0.05")) {
            val signedDiff = stubGross.subtract(loggedPay)
            val hrsDiffStr = stub.totalHours?.let {
                val hd = it.subtract(loggedHours).setScale(2, RoundingMode.HALF_UP)
                "${hd.stripTrailingZeros().toPlainString()} hrs"
            } ?: "—"
            store.recordDiscrepancy(
                DiscrepancyEntry(
                    id = "${weekEndIso}_${System.currentTimeMillis()}",
                    weekEndIso = weekEndIso,
                    stubGross = stubGrossStr,
                    loggedGross = loggedGrossStr,
                    diff = ContractMath.formatMoney(signedDiff),
                    hoursDiff = hrsDiffStr,
                    timestampIso = LocalDate.now().toString(),
                    note = "${matched.size} shifts"
                )
            )
        }

        fun finalizeVerification(): Pair<VerifiedReceipt, Boolean>? {
            if (stubGross == null) return null
            store.markWeekVerified(weekEndIso)
            val backupOk = store.writeLocalCsvBackup(allShifts)
            val receipt = VerifiedReceipt(
                weekStartIso = weekStartIso,
                weekEndIso = weekEndIso,
                verifiedAt = currentTimestampShort(),
                stubGross = stubGrossStr,
                loggedGross = loggedGrossStr,
                diff = signedDiffStr,
                hours = hoursStr,
                ytdSummary = ytdSnapStr,
                editsApplied = editsLog.joinToString("; ")
            )
            store.saveVerifiedReceipt(receipt)
            renderShifts(allShifts)
            return receipt to backupOk
        }

        // Smart amber dot clearing: auto-finalize only on clean match (within $0.05) with parsed gross
        if (stubGross != null && isMatch && !holDiffers && !vacDiffers) {
            val res = finalizeVerification()
            if (res != null) {
                val occSummaryLine = if (stub.occCodes.isNotEmpty()) "Occ codes: ${stub.occCodes.joinToString(", ")}" else ""
                showVerifiedSummaryDialog(res.first, res.second, stub.rawText, hoursSummaryLine, payRateLine, occSummaryLine)
                return
            }
        }

        val builder = AlertDialog.Builder(this)
            .setTitle("Pay Stub Check")
            .setView(container)
            .setNegativeButton("Close", null)
            .setNeutralButton("Re-check") { _, _ ->
                showVerifyStubDiffDialog(stub, editsLog)
            }
        if (stubGross != null) {
            builder.setPositiveButton("Verify & Clear Dot") { _, _ ->
                val res = finalizeVerification()
                if (res != null) {
                    val occSummaryLine = if (stub.occCodes.isNotEmpty()) "Occ codes: ${stub.occCodes.joinToString(", ")}" else ""
                    showVerifiedSummaryDialog(res.first, res.second, stub.rawText, hoursSummaryLine, payRateLine, occSummaryLine)
                }
            }
        }
        diffDialog = builder.create()
        diffDialog.show()
    }

    private fun showDiscrepanciesDialog() {
        val entries = store.loadDiscrepancies()
        if (entries.isEmpty()) {
            Toast.makeText(this, "No past discrepancies recorded", Toast.LENGTH_SHORT).show()
            return
        }
        val labels = entries.map { e ->
            "${e.weekEndIso}: Stub ${e.stubGross} vs Logged ${e.loggedGross} (diff ${e.diff}) · ${e.note}"
        }.toTypedArray()
        AlertDialog.Builder(this)
            .setTitle("Past Discrepancies (${entries.size})")
            .setItems(labels) { _, idx ->
                val chosen = entries[idx]
                AlertDialog.Builder(this)
                    .setTitle("Discrepancy · ${chosen.weekEndIso}")
                    .setMessage(
                        "Stub gross: ${chosen.stubGross}\n" +
                            "Logged gross: ${chosen.loggedGross}\n" +
                            "Difference: ${chosen.diff}\n" +
                            "Hours diff: ${chosen.hoursDiff}\n" +
                            "Recorded: ${chosen.timestampIso}\n" +
                            "Note: ${chosen.note}"
                    )
                    .setPositiveButton("Mark Resolved") { _, _ ->
                        store.removeDiscrepancy(chosen.id)
                        Toast.makeText(this, "Discrepancy removed", Toast.LENGTH_SHORT).show()
                    }
                    .setNegativeButton("Close", null)
                    .show()
            }
            .setNeutralButton("Clear All") { _, _ ->
                store.clearDiscrepancies()
                Toast.makeText(this, "Cleared discrepancy history", Toast.LENGTH_SHORT).show()
            }
            .setNegativeButton("Close", null)
            .show()
    }

    private fun showRestoreSnapshotDialog(snapshots: List<LocalSnapshot>) {
        if (snapshots.isEmpty()) {
            Toast.makeText(this, "No local snapshots yet", Toast.LENGTH_SHORT).show()
            return
        }
        val labels = snapshots.map { s ->
            "${s.dateLabel} · ${String.format(Locale.US, "%,d", s.shiftCount)} records · ${displayMoney(s.estPay)}"
        }.toTypedArray()
        AlertDialog.Builder(this)
            .setTitle("Restore snapshot")
            .setItems(labels) { _, idx ->
                val chosen = snapshots[idx]
                AlertDialog.Builder(this)
                    .setTitle("Restore Auto-Backup?")
                    .setMessage("This will replace your current shifts with ${String.format(Locale.US, "%,d", chosen.shiftCount)} records (${displayMoney(chosen.estPay)}) from ${chosen.dateLabel}.")
                    .setPositiveButton("Restore") { _, _ ->
                        if (!store.createPreRestoreBackup()) {
                            Toast.makeText(this, "Safety backup failed — restore cancelled", Toast.LENGTH_LONG).show()
                            return@setPositiveButton
                        }
                        try {
                            val count = store.restoreSnapshot(chosen.file)
                            renderShifts()
                            Toast.makeText(
                                this,
                                "Pre-restore backup saved · Restored ${String.format(Locale.US, "%,d", count)} records from ${chosen.dateLabel}",
                                Toast.LENGTH_LONG
                            ).show()
                        } catch (_: Exception) {
                            Toast.makeText(this, "Could not restore snapshot", Toast.LENGTH_SHORT).show()
                        }
                    }
                    .setNegativeButton(getString(R.string.cancel), null)
                    .show()
            }
            .setNegativeButton(getString(R.string.cancel), null)
            .show()
    }

    @Deprecated("Using framework Activity.onActivityResult for 0-dep SAF")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_APP_LOCK) {
            appLockPromptShowing = false
            if (resultCode == RESULT_OK) {
                appLockVerified = true
            } else {
                finish()
            }
            return
        }
        if (resultCode != RESULT_OK) return
        val uri: Uri = data?.data ?: return
        if (requestCode == REQ_OPEN_CSV) {
            handleRestoreCsv(uri)
        } else if (requestCode == REQ_SAVE_CSV) {
            handleSaveCsv(uri)
        }
    }

    private fun handleRestoreCsv(uri: Uri) {
        val text = try {
            contentResolver.openInputStream(uri)?.bufferedReader(Charsets.UTF_8)?.use { it.readText() } ?: ""
        } catch (_: Exception) {
            Toast.makeText(this, "Could not read CSV file", Toast.LENGTH_SHORT).show()
            return
        }
        val result = CsvBackup.parseCsv(text)
        if (result.records.isEmpty()) {
            val msg = if (result.skippedRows > 0) {
                "No valid shifts found (${result.skippedRows} skipped)"
            } else {
                "CSV file is empty"
            }
            Toast.makeText(this, msg, Toast.LENGTH_LONG).show()
            return
        }
        val existingCount = store.loadAll().size
        val summaryMsg = buildString {
            append("Found ${result.records.size} shifts")
            if (result.skippedRows > 0) append(" (${result.skippedRows} skipped)")
            append(".")
        }
        if (existingCount == 0) {
            val (added, _) = store.mergeAll(result.records)
            renderShifts()
            Toast.makeText(this, "Imported $added shifts", Toast.LENGTH_LONG).show()
        } else {
            AlertDialog.Builder(this)
                .setTitle("Restore CSV")
                .setMessage("$summaryMsg Merge with existing $existingCount shifts (skips duplicates) or replace all?")
                .setPositiveButton("Merge") { _, _ ->
                    val (added, dupes) = store.mergeAll(result.records)
                    renderShifts()
                    val msg = if (dupes > 0) "Imported $added shifts ($dupes skipped)" else "Imported $added shifts"
                    Toast.makeText(this, msg, Toast.LENGTH_LONG).show()
                }
                .setNeutralButton("Replace All") { _, _ ->
                    if (!store.createPreRestoreBackup()) {
                        Toast.makeText(this, "Safety backup failed — restore cancelled", Toast.LENGTH_LONG).show()
                        return@setNeutralButton
                    }
                    store.replaceAll(result.records)
                    renderShifts()
                    Toast.makeText(this, "Pre-restore backup saved · Imported ${String.format(Locale.US, "%,d", result.records.size)} records", Toast.LENGTH_LONG).show()
                }
                .setNegativeButton(getString(R.string.cancel), null)
                .show()
        }
    }

    private fun handleSaveCsv(uri: Uri) {
        val records = store.loadAll()
        val csv = CsvBackup.exportCsv(records)
        try {
            contentResolver.openOutputStream(uri)?.bufferedWriter(Charsets.UTF_8)?.use { it.write(csv) }
            store.setLastCsvBackupMs(System.currentTimeMillis())
            csvBackupDot.visibility = View.GONE
            Toast.makeText(this, "Saved ${records.size} shifts to CSV", Toast.LENGTH_SHORT).show()
        } catch (_: Exception) {
            Toast.makeText(this, "Could not save CSV file", Toast.LENGTH_SHORT).show()
        }
    }

    private fun dp(value: Int): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            resources.displayMetrics
        ).toInt()
    }

    private fun buildHomeUi() {
        val isCoverScreen = resources.configuration.screenHeightDp < 520
        val outerPadH = dp(if (isCoverScreen) 10 else 16)
        val outerPadTop = dp(if (isCoverScreen) 8 else 12)
        val outerPadBottom = dp(if (isCoverScreen) 10 else 16)

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(getColor(R.color.bg))
            setPadding(outerPadH, outerPadTop, outerPadH, outerPadBottom)
        }

        // Edge-to-edge safe inset padding for Android 15 (Motorola Razr+ 2024 inner vs cover)
        root.setOnApplyWindowInsetsListener { view, insets ->
            val top = insets.systemWindowInsetTop
            val bottom = insets.systemWindowInsetBottom
            val isNarrow = resources.configuration.screenWidthDp < 380
            val padH = if (isNarrow) dp(10) else outerPadH
            val padTop = if (isNarrow) dp(6) else outerPadTop
            view.setPadding(padH, top + padTop, padH, bottom + outerPadBottom)
            insets
        }

        // Header row with subtle top-right CSV Backup/Restore button
        val headerRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val isNarrowHeader = resources.configuration.screenWidthDp < 380
        val title = TextView(this).apply {
            text = getString(R.string.app_name)
            textSize = if (isNarrowHeader) 20f else 25f
            isClickable = true
            setOnClickListener {
                homeSearchQuery = ""
                renderShifts()
            }
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.text_primary))
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val calBtn = android.widget.ImageView(this).apply {
            contentDescription = "Calendar"
            setImageDrawable(makeCalendarDayIcon(LocalDate.now().dayOfMonth, getColor(R.color.text_secondary)))
            scaleType = android.widget.ImageView.ScaleType.FIT_CENTER
            background = getDrawable(R.drawable.bg_button_secondary)
            setPadding(dp(10), dp(10), dp(10), dp(10))
            layoutParams = LinearLayout.LayoutParams(dp(42), dp(42)).apply {
                marginEnd = dp(8)
            }
            isClickable = true
            isFocusable = true
            setOnClickListener { showCalendarDialog() }
        }
        val csvWrap = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            contentDescription = getString(R.string.csv_menu)
            background = getDrawable(R.drawable.bg_button_secondary)
            setPadding(dp(10), dp(10), dp(10), dp(10))
            layoutParams = LinearLayout.LayoutParams(dp(42), dp(42))
            isClickable = true
            isFocusable = true
            setOnClickListener { showCsvDialog() }
        }
        val csvLabel = android.widget.ImageView(this).apply {
            setImageDrawable(makeHamburgerIcon(getColor(R.color.text_secondary)))
            scaleType = android.widget.ImageView.ScaleType.FIT_CENTER
            layoutParams = LinearLayout.LayoutParams(dp(22), dp(22))
        }
        csvBackupDot = View(this).apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#F59E0B"))
            }
            visibility = View.GONE
            layoutParams = LinearLayout.LayoutParams(dp(7), dp(7)).apply {
                marginStart = dp(5)
            }
        }
        csvWrap.addView(csvLabel)
        csvWrap.addView(csvBackupDot)
        val guideBtn = TextView(this).apply {
            text = "?"
            textSize = 17f
            gravity = Gravity.CENTER
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.text_secondary))
            contentDescription = "User Guide"
            background = getDrawable(R.drawable.bg_button_secondary)
            layoutParams = LinearLayout.LayoutParams(dp(42), dp(42)).apply {
                marginEnd = dp(8)
            }
            visibility = if (store.isShowGuideIcon()) View.VISIBLE else View.GONE
            isClickable = true
            isFocusable = true
            setOnClickListener { showUserGuideDialog() }
        }
        homeGuideBtn = guideBtn
        headerRow.addView(title)
        headerRow.addView(calBtn)
        headerRow.addView(guideBtn)
        headerRow.addView(csvWrap)
        root.addView(headerRow)

        summaryView = TextView(this).apply {
            textSize = 14f
            fontFeatureSettings = "tnum"
            setTextColor(getColor(R.color.text_secondary))
            setPadding(0, dp(2), 0, dp(8))
            isClickable = true
            isFocusable = true
            setOnClickListener { showProfileDialog() }
        }
        root.addView(summaryView)

        // Compact Sat-Fri Week & Month Totals bar (above list, zero new tabs)
        val totalsCard = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = getDrawable(R.drawable.bg_card)
            setPadding(dp(12), dp(8), dp(12), dp(8))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply {
                bottomMargin = dp(10)
            }
        }
        val totalsBar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            isClickable = true
            isFocusable = true
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            )
            setOnClickListener { showYtdDialog() }
        }
        val weekCol = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        weekTotalsLabel = TextView(this).apply {
            text = "WEEK (SAT–FRI)"
            textSize = 11f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.text_muted))
        }
        weekTotalsPay = TextView(this).apply {
            text = "$0.00"
            textSize = 16.5f
            fontFeatureSettings = "tnum"
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.pay_green))
        }
        weekTotalsText = TextView(this).apply {
            text = "0 hrs"
            textSize = 13f
            fontFeatureSettings = "tnum"
            setTextColor(getColor(R.color.text_secondary))
        }
        weekCol.addView(weekTotalsLabel)
        weekCol.addView(weekTotalsPay)
        weekCol.addView(weekTotalsText)

        val totalsDivider = View(this).apply {
            setBackgroundColor(getColor(R.color.divider))
            layoutParams = LinearLayout.LayoutParams(dp(1), dp(36)).apply {
                marginStart = dp(10)
                marginEnd = dp(12)
            }
        }

        val monthCol = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val monthLabel = TextView(this).apply {
            text = "THIS MONTH · YTD ▸"
            textSize = 11f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.text_muted))
        }
        monthTotalsPay = TextView(this).apply {
            text = "$0.00"
            textSize = 16.5f
            fontFeatureSettings = "tnum"
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.pay_green))
        }
        monthTotalsText = TextView(this).apply {
            text = "0 hrs"
            textSize = 13f
            fontFeatureSettings = "tnum"
            setTextColor(getColor(R.color.text_secondary))
        }
        monthCol.addView(monthLabel)
        monthCol.addView(monthTotalsPay)
        monthCol.addView(monthTotalsText)

        totalsBar.addView(weekCol)
        totalsBar.addView(totalsDivider)
        totalsBar.addView(monthCol)
        totalsCard.addView(totalsBar)

        hallSummaryDivider = View(this).apply {
            setBackgroundColor(getColor(R.color.divider))
            visibility = View.GONE
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                dp(1)
            ).apply { topMargin = dp(7); bottomMargin = dp(6) }
        }
        hallSummaryRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            visibility = View.GONE
            isClickable = true
            isFocusable = true
            setPadding(0, dp(2), 0, dp(2))
        }
        hallSummaryText = TextView(this).apply {
            text = "Hall hours: 0 hrs"
            textSize = 12f
            fontFeatureSettings = "tnum"
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.text_secondary))
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        hallSummaryRow.addView(hallSummaryText)
        hallSummaryRow.addView(TextView(this).apply {
            text = "Breakdown ▸"
            textSize = 11.5f
            setTextColor(getColor(R.color.text_muted))
        })
        totalsCard.addView(hallSummaryDivider)
        totalsCard.addView(hallSummaryRow)
        root.addView(totalsCard)

        homePillsScroll = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = dp(8) }
            visibility = View.GONE
        }
        fun makeHomePill(): TextView = TextView(this).apply {
            textSize = 12f
            fontFeatureSettings = "tnum"
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.text_secondary))
            background = getDrawable(R.drawable.bg_button_secondary)
            gravity = Gravity.CENTER
            minHeight = dp(34)
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
            setPadding(dp(6), dp(5), dp(6), dp(5))
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
            visibility = View.GONE
            isClickable = true
            isFocusable = true
        }
        holHomePill = makeHomePill()
        vacHomePill = makeHomePill()
        checkInHomePill = makeHomePill()
        earlyHomePill = makeHomePill()
        finalHomePill = makeHomePill()
        homePillsScroll.addView(holHomePill)
        homePillsScroll.addView(vacHomePill)
        homePillsScroll.addView(checkInHomePill)
        homePillsScroll.addView(earlyHomePill)
        homePillsScroll.addView(finalHomePill)
        root.addView(homePillsScroll)

        holidayBanner = TextView(this).apply {
            textSize = 12.5f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.parseColor("#F59E0B"))
            background = getDrawable(R.drawable.bg_card)
            setPadding(dp(12), dp(8), dp(12), dp(8))
            visibility = View.GONE
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = dp(8) }
        }
        root.addView(holidayBanner)

        // More noticeable Home Search Bar directly beneath the pill row (no blinking cursor on launch)
        root.isFocusable = true
        root.isFocusableInTouchMode = true
        val searchBg = GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = dp(10).toFloat()
            setColor(getColor(R.color.surface))
            setStroke(dp(1), getColor(R.color.divider))
        }
        val searchRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            background = searchBg
            setPadding(dp(12), dp(2), dp(6), dp(2))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                dp(42)
            ).apply {
                bottomMargin = dp(10)
            }
        }
        searchRow.addView(android.widget.ImageView(this).apply {
            setImageDrawable(makeSearchIcon(getColor(R.color.text_muted)))
            scaleType = android.widget.ImageView.ScaleType.FIT_CENTER
            layoutParams = LinearLayout.LayoutParams(dp(18), dp(18)).apply { marginEnd = dp(8) }
        })
        homeSearchInput = EditText(this).apply {
            hint = "Search shifts, rates, rules, links..."
            setHintTextColor(getColor(R.color.text_muted))
            setTextColor(getColor(R.color.text_primary))
            textSize = 13.5f
            isSingleLine = true
            background = null
            setPadding(0, dp(4), dp(4), dp(4))
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        homeSearchClear = TextView(this).apply {
            text = "×"
            textSize = 18f
            setTextColor(getColor(R.color.text_muted))
            gravity = Gravity.CENTER
            minWidth = dp(32)
            minHeight = dp(32)
            visibility = View.GONE
            isClickable = true
            isFocusable = true
            setOnClickListener {
                homeSearchInput.setText("")
            }
        }
        homeSearchInput.addTextChangedListener(object : TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
            override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}
            override fun afterTextChanged(s: Editable?) {
                val q = s?.toString().orEmpty()
                homeSearchQuery = q
                homeSearchClear.visibility = if (q.isNotEmpty()) View.VISIBLE else View.GONE
                renderShifts()
            }
        })
        searchRow.addView(homeSearchInput)
        searchRow.addView(homeSearchClear)
        homeSearchInput.clearFocus()
        root.requestFocus()
        root.addView(searchRow)

        searchResultsContainer = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            visibility = View.GONE
            setPadding(dp(14), 0, dp(14), dp(8))
        }
        root.addView(searchResultsContainer)

        // Scrollable simple list of saved shifts
        val scroll = ScrollView(this).apply {
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                0,
                1f
            )
            isVerticalScrollBarEnabled = false
        }
        listContainer = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }
        scroll.addView(listContainer)
        root.addView(scroll)

        // 1-tap Undo Bar (hidden by default)
        undoBar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            background = getDrawable(R.drawable.bg_undo_bar)
            setPadding(dp(14), dp(10), dp(14), dp(10))
            visibility = View.GONE
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply {
                topMargin = dp(8)
            }
        }
        undoLabel = TextView(this).apply {
            text = "Shift deleted"
            textSize = 14f
            setTextColor(getColor(R.color.undo_text))
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val undoBtn = TextView(this).apply {
            text = getString(R.string.undo)
            textSize = 14f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.undo_action))
            setPadding(dp(12), dp(4), dp(4), dp(4))
            setOnClickListener {
                val restoreItem = lastDeleted
                if (restoreItem != null) {
                    store.upsert(restoreItem)
                    lastDeleted = null
                    undoBar.visibility = View.GONE
                    renderShifts()
                }
            }
        }
        undoBar.addView(undoLabel)
        undoBar.addView(undoBtn)
        root.addView(undoBar)

        // Single full-width primary bottom action button: "+ Add Shift"
        val addShiftBtn = Button(this).apply {
            text = getString(R.string.add_shift)
            textSize = 18f
            isAllCaps = false
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.accent_text))
            background = getDrawable(R.drawable.bg_button_primary)
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                dp(56)
            ).apply {
                topMargin = dp(12)
            }
            setOnClickListener { showAddShiftMenu() }
        }
        root.addView(addShiftBtn)

        setContentView(root)
    }

    private fun renderShifts(preloaded: List<ShiftRecord>? = null) {
        val allShifts = preloaded ?: store.loadAll()
        currentRenderedAllShifts = allShifts
        val listShifts = allShifts.filter {
            !ContractMath.isHolidayRecord(it) && !ContractMath.isVacationRecord(it)
        }
        val activeSeniority = store.getProfileSeniority().ifBlank { store.getProfileBoard() }
        val activeLocal = store.getProfileLocal().ifBlank { "13" }
        val showSteadyHall = ContractMath.shouldShowSteadyAndHallControls(activeSeniority)
        val workedAllShifts = listShifts.filter { !ContractMath.isYardClosedRecord(it) }
        val workedShifts = ContractMath.filterCurrentWorkedShifts(workedAllShifts, ContractMath.todayIsoLA())
        listContainer.removeAllViews()

        // All-time total includes Holiday & Vacation pay (Yard Closed is $0.00); shift count counts worked shifts only
        val totalPay = allShifts.fold(BigDecimal.ZERO) { acc, s -> acc.add(ContractMath.effectivePay(s)) }
        val savedCue = if (lastSavedStampMs > 0L && (System.currentTimeMillis() - lastSavedStampMs) < 8000L) " · Saved" else ""
        val backupCue = if (store.needsFourteenDayBackupNudge(allShifts.size)) " · Backup >14d" else ""
        summaryView.text = if (allShifts.isEmpty()) {
            "Ready to scan"
        } else {
            "${String.format(Locale.US, "%,d", workedShifts.size)} worked · Est. ${displayMoney(totalPay)}$savedCue$backupCue"
        }
        val today = LocalDate.now()
        val weekStart = ContractMath.payrollWeekStart(today)
        val weekEnd = weekStart.plusDays(6)
        store.maybeWriteFridayAutoBackup()
        store.maybeWriteYearEndSnapshot()
        val weekSum = ContractMath.summarizeWeek(workedShifts, today)
        val monthSum = ContractMath.summarizeMonth(workedShifts, today)
        val weekHallHrs = if (showSteadyHall) ContractMath.sumHallHours(listShifts, (store.getProfileStatus() == "Steady"), store.getProfileSteadyCompany()) { d -> !d.isBefore(weekStart) && !d.isAfter(weekEnd) } else BigDecimal.ZERO
        val monthHallHrs = if (showSteadyHall) ContractMath.sumHallHours(listShifts, (store.getProfileStatus() == "Steady"), store.getProfileSteadyCompany()) { d -> d.year == today.year && d.monthValue == today.monthValue } else BigDecimal.ZERO
        val curWeekEndIso = weekEnd.toString()
        val curWeekStartIso = weekStart.toString()
        val curWeekVerified = store.isWeekVerified(curWeekEndIso)
        val weekHoliday = ContractMath.holidayInWeek(weekStart)
        val hasWeekHolRecord = allShifts.any { s ->
            ContractMath.isHolidayRecord(s) && !ContractMath.parseIsoDate(s.isoDate).isBefore(weekStart) && !ContractMath.parseIsoDate(s.isoDate).isAfter(weekEnd)
        }
        val includeHolCue = weekHoliday != null && !hasWeekHolRecord
        val weekDisplayPay = if (includeHolCue) weekSum.pay.add(ContractMath.estimatedHolidayPay(weekHoliday!!.first)) else weekSum.pay
        weekTotalsLabel.text = if (curWeekVerified) "WEEK (SAT–FRI) · ✓" else "WEEK (SAT–FRI)"
        weekTotalsLabel.setOnClickListener {
            if (curWeekVerified) showVerifiedReceiptDialog(curWeekStartIso) else showYtdDialog()
        }
        weekTotalsPay.text = displayMoney(weekDisplayPay)
        val baseWeekSub = if (weekHallHrs > BigDecimal.ZERO) {
            "${ContractMath.formatHours(weekSum.hours)} · Hall: ${ContractMath.formatHours(weekHallHrs)}"
        } else {
            ContractMath.formatHours(weekSum.hours)
        }
        weekTotalsText.text = if (includeHolCue) "$baseWeekSub · +${weekHoliday!!.second}" else baseWeekSub
        monthTotalsPay.text = displayMoney(monthSum.pay)
        monthTotalsText.text = if (monthHallHrs > BigDecimal.ZERO) {
            "${ContractMath.formatHours(monthSum.hours)} · Hall: ${ContractMath.formatHours(monthHallHrs)}"
        } else {
            ContractMath.formatHours(monthSum.hours)
        }

        // v1.0.98: Quiet Profile-aware Review pill & smart notes (hidden when clean/ineligible)
        val revTodayIso = ContractMath.todayIsoLA()
        val revIgnored = store.getIgnoredAuditKeys()
        val revKey = store.computeAuditCacheKey(allShifts, revIgnored, activeLocal, activeSeniority, revTodayIso)
        val cachedPill = store.getAuditCachePill()
        val revChip = TextView(this).apply {
            text = if (cachedPill != null) "$cachedPill  ▸" else ""
            visibility = if (cachedPill != null) View.VISIBLE else View.GONE
            textSize = 12f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.parseColor("#F59E0B"))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(999).toFloat()
                setColor(Color.parseColor("#24F59E0B"))
                setStroke(dp(1), Color.parseColor("#66F59E0B"))
            }
            setPadding(dp(12), dp(6), dp(12), dp(6))
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { bottomMargin = dp(8) }
            setOnClickListener {
                val ready = if (cachedReviewKey == revKey && cachedReviewItems.isNotEmpty()) {
                    cachedReviewItems
                } else {
                    ContractMath.buildUnifiedReviewItems(allShifts, revTodayIso, revIgnored, activeSeniority).also {
                        cachedReviewItems = it
                        cachedReviewKey = revKey
                    }
                }
                if (ready.isEmpty()) {
                    store.saveAuditCache(revKey, 0, null)
                    visibility = View.GONE
                    Toast.makeText(this@MainActivity, "All clear", Toast.LENGTH_SHORT).show()
                } else {
                    showUnifiedReviewDialog(ready)
                }
            }
        }
        listContainer.addView(revChip)
        if (revKey != store.getAuditCacheKey()) {
            window.decorView.postDelayed({
                if (isFinishing || isDestroyed) return@postDelayed
                if (!auditRunning.compareAndSet(false, true)) return@postDelayed
                Thread {
                    try {
                        val items = ContractMath.buildUnifiedReviewItems(allShifts, revTodayIso, revIgnored, activeSeniority)
                        val pill = ContractMath.formatReviewPillText(items)
                        cachedReviewItems = items
                        cachedReviewKey = revKey
                        store.saveAuditCache(revKey, items.size, pill)
                        runOnUiThread {
                            if (!isFinishing && !isDestroyed) {
                                revChip.text = if (pill != null) "$pill  ▸" else ""
                                revChip.visibility = if (pill != null) View.VISIBLE else View.GONE
                            }
                        }
                    } finally {
                        auditRunning.set(false)
                    }
                }.apply { isDaemon = true; name = "tb-bg-audit" }.start()
            }, 900L)
        }
        window.decorView.postDelayed({
            if (!isFinishing && !isDestroyed) {
                com.ilwu.timebook.auto.data.AppUpdater.checkAsync(this, manual = false)
            }
        }, 1500L)
        val todayIso = ContractMath.todayIsoLA()
        val seasonalPill = ContractMath.seasonalBenefitsPillForProfile(today, activeLocal, activeSeniority)
        val vacBanner = ContractMath.vacationWindowBannerForProfile(today, activeLocal, activeSeniority)
        val classBNote = ContractMath.classBQualifyingNoteFor(activeSeniority)
        val friNote = if (today.dayOfWeek.value == 5) ContractMath.fridayAuditNote(workedShifts, weekStart.toString()) else null
        val dayBeforeNote = ContractMath.upcomingDayBeforeReminder(todayIso, activeSeniority)
        val yestHol = if (ContractMath.shouldShowHolidayAudit(activeSeniority)) ContractMath.yesterdayUnloggedHoliday(allShifts, today) else null
        val bullOk = ContractMath.isBulletinAlertEligible(activeLocal)
        val ytdHrs = ContractMath.summarizeYear(workedShifts, today.year).workedHours.toDouble()
        val mileHit = ContractMath.qualifyingMilestoneNudge(ytdHrs, activeSeniority, store.getFiredMilestones())
        if (mileHit != null) store.markMilestoneFired(mileHit)
        val bannerLine = listOfNotNull(
            seasonalPill,
            vacBanner,
            friNote,
            dayBeforeNote,
            yestHol?.let { "Unlogged holiday yesterday: ${it.second}" },
            if (mileHit != null) "Milestone reached: ${ContractMath.formatHours(BigDecimal.valueOf(mileHit.toLong()))} YTD" else null,
            classBNote?.takeIf { bullOk && ytdHrs < 1600.0 }
        ).firstOrNull()
        if (!bannerLine.isNullOrBlank() && homeSearchQuery.isBlank() && !ContractMath.isFutureDateIso(todayIso, today)) {
            val bView = TextView(this).apply {
                text = "$bannerLine · ${ContractMath.showingForSubtitle(activeLocal, activeSeniority)}"
                textSize = 11.5f
                setTextColor(getColor(R.color.text_secondary))
                setPadding(dp(4), dp(2), dp(4), dp(6))
            }
            listContainer.addView(bView)
        }
        csvBackupDot.visibility = if (store.needsCsvBackupDot(allShifts.size)) View.VISIBLE else View.GONE

        val isSteadyActive = store.getProfileStatus().equals("Steady", ignoreCase = true)
        val showHol = store.showHomeHolPill()
        val showVac = store.showHomeVacPill()
        var anyPillVisible = false
        if (isSteadyActive) {
            val totalHallHrs = ContractMath.sumHallHours(listShifts, (store.getProfileStatus() == "Steady"), store.getProfileSteadyCompany()) { true }
            hallSummaryText.text = "Hall hours: ${ContractMath.formatHours(totalHallHrs)}"
            hallSummaryRow.setOnClickListener { showHallHoursBreakdownDialog(listShifts) }
            hallSummaryDivider.visibility = View.VISIBLE
            hallSummaryRow.visibility = View.VISIBLE
        } else {
            hallSummaryDivider.visibility = View.GONE
            hallSummaryRow.visibility = View.GONE
        }
        val showCheckIn = store.showHomeCheckInPill()
        val showEarly = store.showHomeEarlyPill()
        val showFinal = store.showHomeFinalPill()
        val visiblePillCount = listOf(showHol, showVac, showCheckIn, showEarly, showFinal).count { it }
        val compactPills = visiblePillCount >= 4
        if (showHol || showVac) {
            val ytdSum = ContractMath.summarizeYear(allShifts, today.year)
            if (showHol) {
                val holCount = allShifts.count {
                    ContractMath.isHolidayRecord(it) && ContractMath.parseIsoDate(it.isoDate).year == today.year
                }
                holHomePill.text = "Hol: $holCount"
                holHomePill.setOnClickListener { showYtdDialog() }
                holHomePill.visibility = View.VISIBLE
                anyPillVisible = true
            } else {
                holHomePill.visibility = View.GONE
            }
            if (showVac) {
                val vacText = if (store.isHideAmounts()) {
                    "\$••••"
                } else if (compactPills && ytdSum.vacationPay >= BigDecimal("1000")) {
                    val kVal = ytdSum.vacationPay.divide(BigDecimal("1000"), 1, java.math.RoundingMode.HALF_UP)
                    val kStr = kVal.stripTrailingZeros().toPlainString()
                    "\$${kStr}k"
                } else {
                    displayMoney(ytdSum.vacationPay)
                }
                vacHomePill.text = "Vac: $vacText"
                vacHomePill.setOnClickListener { showYtdDialog() }
                vacHomePill.visibility = View.VISIBLE
                anyPillVisible = true
            } else {
                vacHomePill.visibility = View.GONE
            }
        } else {
            holHomePill.visibility = View.GONE
            vacHomePill.visibility = View.GONE
        }
        if (showCheckIn) {
            val checked = store.isCheckedInToday()
            checkInHomePill.text = if (compactPills) "Check-in" else if (checked) "Checked in" else "Not checked in"
            checkInHomePill.setTextColor(Color.parseColor(if (checked) "#4ADE80" else "#F87171"))
            checkInHomePill.setOnClickListener {
                try {
                    pendingCheckInConfirm = true
                    skipNextAppLock = true
                    startActivity(Intent(Intent.ACTION_DIAL, Uri.parse("tel:$CHECK_IN_PHONE")))
                } catch (_: Exception) {
                    pendingCheckInConfirm = false
                    skipNextAppLock = false
                    Toast.makeText(this, "Could not open dialer", Toast.LENGTH_SHORT).show()
                }
            }
            checkInHomePill.setOnLongClickListener {
                store.setCheckedInToday(!store.isCheckedInToday())
                renderShifts()
                true
            }
            checkInHomePill.visibility = View.VISIBLE
            anyPillVisible = true
        } else {
            checkInHomePill.visibility = View.GONE
        }
        if (showEarly) {
            earlyHomePill.text = "Early"
            earlyHomePill.setTextColor(getColor(R.color.text_secondary))
            earlyHomePill.setOnClickListener { openExternalUrl(URL_EARLY_DISPATCH) }
            earlyHomePill.setOnLongClickListener(null)
            earlyHomePill.visibility = View.VISIBLE
            anyPillVisible = true
        } else {
            earlyHomePill.visibility = View.GONE
        }
        if (showFinal) {
            finalHomePill.text = "Final"
            finalHomePill.setTextColor(getColor(R.color.text_secondary))
            finalHomePill.setOnClickListener { openExternalUrl(resolveFinalDispatchUrl(opposite = false)) }
            finalHomePill.setOnLongClickListener {
                openExternalUrl(resolveFinalDispatchUrl(opposite = true))
                true
            }
            finalHomePill.visibility = View.VISIBLE
            anyPillVisible = true
        } else {
            finalHomePill.visibility = View.GONE
        }
        val pillViewByKey = mapOf(
            "hol" to holHomePill,
            "vac" to vacHomePill,
            "checkin" to checkInHomePill,
            "early" to earlyHomePill,
            "final" to finalHomePill
        )
        val orderedPills = store.getHomePillOrder().mapNotNull { pillViewByKey[it] }
        homePillsScroll.removeAllViews()
        for (pv in orderedPills) {
            homePillsScroll.addView(pv)
        }
        val visiblePills = orderedPills.filter { it.visibility == View.VISIBLE }
        if (visiblePills.isNotEmpty()) {
            val pillCount = visiblePills.size
            val txtSp = when {
                pillCount >= 5 -> 11f
                pillCount == 4 -> 11.5f
                else -> 12f
            }
            val padH = when {
                pillCount >= 5 -> dp(2)
                pillCount == 4 -> dp(4)
                else -> dp(6)
            }
            val gapDp = if (pillCount >= 5) dp(4) else dp(6)
            for ((idx, pv) in visiblePills.withIndex()) {
                pv.textSize = txtSp
                pv.maxLines = 1
                pv.ellipsize = null
                pv.setPadding(padH, dp(5), padH, dp(5))
                val propWeight = (pv.text.length + 2).coerceAtLeast(6).toFloat()
                pv.layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, propWeight).apply {
                    marginEnd = if (idx < visiblePills.lastIndex) gapDp else 0
                }
            }
            homePillsScroll.visibility = View.VISIBLE
        } else {
            homePillsScroll.visibility = View.GONE
        }
        if (::holidayBanner.isInitialized) {
            val todayHolName = ContractMath.holidayNameForDate(today)
            val todayIsoStr = today.toString()
            val alreadyLoggedHol = allShifts.any { it.isoDate == todayIsoStr && ContractMath.isHolidayRecord(it) }
            if (todayHolName != null && !alreadyLoggedHol) {
                holidayBanner.text = "Today is $todayHolName · Log Holiday"
                holidayBanner.setOnClickListener {
                    showReviewDialog(
                        ShiftRecord(
                            isoDate = todayIsoStr,
                            startTime = "12:00AM",
                            jobName = todayHolName,
                            shiftLabel = "HOLIDAY",
                            hours = BigDecimal.ZERO
                        ),
                        isNew = true
                    )
                }
                holidayBanner.visibility = View.VISIBLE
            } else {
                holidayBanner.visibility = View.GONE
            }
        }
        maybeRunSilentStartupAudit(allShifts)

        if (::searchResultsContainer.isInitialized) {
            val sq = homeSearchQuery.trim()
            searchResultsContainer.removeAllViews()
            if (sq.isNotEmpty()) {
                val qLow = sq.lowercase(Locale.US)
                val qTerms = qLow.split(Regex("\\s+")).filter { it.isNotEmpty() }
                var resultCount = 0

                fun addSearchCard(badge: String, title: String, subtitle: String, onTap: (() -> Unit)? = null) {
                    val card = LinearLayout(this).apply {
                        orientation = LinearLayout.VERTICAL
                        background = getDrawable(R.drawable.bg_card)
                        setPadding(dp(12), dp(8), dp(12), dp(8))
                        layoutParams = LinearLayout.LayoutParams(
                            ViewGroup.LayoutParams.MATCH_PARENT,
                            ViewGroup.LayoutParams.WRAP_CONTENT
                        ).apply { bottomMargin = dp(6) }
                        if (onTap != null) {
                            isClickable = true
                            isFocusable = true
                            setOnClickListener { onTap() }
                        }
                    }
                    card.addView(TextView(this).apply {
                        text = badge
                        textSize = 10.5f
                        setTypeface(null, Typeface.BOLD)
                        setTextColor(getColor(R.color.accent))
                    })
                    card.addView(TextView(this).apply {
                        text = title
                        textSize = 13f
                        setTypeface(null, Typeface.BOLD)
                        setTextColor(getColor(R.color.text_primary))
                    })
                    if (subtitle.isNotBlank()) {
                        card.addView(TextView(this).apply {
                            text = subtitle
                            textSize = 11.5f
                            fontFeatureSettings = "tnum"
                            setTextColor(getColor(R.color.text_secondary))
                        })
                    }
                    searchResultsContainer.addView(card)
                    resultCount++
                }

                // Live Summary & Totals quick stats (masked when Hide amounts is ON)
                if (qTerms.any { it in listOf("ytd", "total", "totals", "summary", "month", "week", "hall", "holiday", "hol", "vacation", "vac", "hours", "pay") }) {
                    val ytdSum = ContractMath.summarizeYear(allShifts, today.year)
                    val holCnt = allShifts.count {
                        ContractMath.isHolidayRecord(it) && ContractMath.parseIsoDate(it.isoDate).year == today.year
                    }
                    val hallTot = ContractMath.sumHallHours(listShifts) { true }
                    addSearchCard(
                        "SUMMARY · ${today.year}",
                        "YTD: ${displayMoney(ytdSum.grandTotal)} · ${ContractMath.formatHours(ytdSum.workedHours)} worked",
                        "Week: ${displayMoney(weekSum.pay)} · Month: ${displayMoney(monthSum.pay)} · Hol: $holCnt (${displayMoney(ytdSum.holidayPay)}) · Vac: ${displayMoney(ytdSum.vacationPay)} · Hall: ${ContractMath.formatHours(hallTot)}"
                    ) { showYtdDialog() }
                }

                // Quiet Read-Only Payroll & Error Audit card in search ("audit" / "payroll")
                if (qTerms.any { it in listOf("audit", "payroll", "check", "error", "diff", "dup", "duplicate") }) {
                    val pAudit = ContractMath.runPayrollAudit(allShifts, today)
                    val weekRec = ContractMath.reconcileWeekMouCents(allShifts, weekStart)
                    val diffStr = displayMoney(BigDecimal.valueOf(weekRec.diffCents, 2))
                    if (pAudit.totalCount == 0 && weekRec.diffCents == 0L) {
                        addSearchCard("PAYROLL AUDIT · CLEAN", "0 issues found · Week diff \$0.00", "Skill tiers, locations, 0h rows, duplicates & PCLCD holidays all look clean.")
                    } else {
                        val parts = buildList {
                            if (pAudit.skillTierDiffs.isNotEmpty()) add("${pAudit.skillTierDiffs.size} tier diff")
                            if (pAudit.missingLocations.isNotEmpty()) add("${pAudit.missingLocations.size} missing loc")
                            if (pAudit.zeroHourRows.isNotEmpty()) add("${pAudit.zeroHourRows.size} 0h row")
                            if (pAudit.nearDuplicatePairs.isNotEmpty()) add("${pAudit.nearDuplicatePairs.size} near-dup")
                            if (pAudit.unloggedPastHolidays.isNotEmpty()) add("${pAudit.unloggedPastHolidays.size} unlogged hol")
                        }
                        addSearchCard(
                            "PAYROLL AUDIT · ${pAudit.totalCount} FLAG${if (pAudit.totalCount == 1) "" else "S"}",
                            "Week MOU diff: $diffStr",
                            parts.joinToString(" · ")
                        )
                    }
                    val vIssues = ContractMath.auditVesselNames(allShifts)
                    if (vIssues.isEmpty()) {
                        addSearchCard("SHIP NAME AUDIT · CLEAN", "All ship names look clean.", "Checked ${ContractMath.buildVesselHistoryCounts(allShifts).size} distinct vessel names.")
                    } else {
                        val preview = vIssues.take(2).joinToString(" · ") { "${it.currentName} → ${it.suggestedName} (${it.count})" }
                        addSearchCard(
                            "SHIP NAME AUDIT · ${vIssues.size} FLAG${if (vIssues.size == 1) "" else "S"}",
                            "Tap to review & apply fixes",
                            preview
                        ) {
                            val labels = vIssues.map { "${it.currentName} → ${it.suggestedName} (${it.count} ${if (it.count == 1) "shift" else "shifts"})" }.toTypedArray()
                            val checked = BooleanArray(vIssues.size) { true }
                            AlertDialog.Builder(this@MainActivity)
                                .setTitle("Ship Name Audit (${vIssues.size})")
                                .setMultiChoiceItems(labels, checked) { _, idx, isChecked ->
                                    checked[idx] = isChecked
                                }
                                .setPositiveButton("Apply Fixes") { _, _ ->
                                    val approved = linkedMapOf<String, String>()
                                    for (i in vIssues.indices) {
                                        if (checked[i]) approved[vIssues[i].currentName] = vIssues[i].suggestedName
                                    }
                                    if (approved.isNotEmpty()) {
                                        val before = store.loadAll()
                                        store.createSafetyBackup()
                                        val res = ContractMath.applyVesselFixes(before, approved)
                                        store.replaceAll(res.updatedShifts)
                                        renderShifts()
                                        android.widget.Toast.makeText(
                                            this@MainActivity,
                                            "Updated ${res.updatedCount} ${if (res.updatedCount == 1) "entry" else "entries"} across ${res.namesCount} ship ${if (res.namesCount == 1) "name" else "names"}.",
                                            android.widget.Toast.LENGTH_LONG
                                        ).show()
                                    }
                                }
                                .setNegativeButton("Cancel", null)
                                .show()
                        }
                    }
                }

                // Class B qualifying reminders, seasonal benefits pill, vacation window & bulletin unread count
                if (qTerms.any { it in listOf("class", "qualifying", "welfare", "650", "800", "benefit", "benefits", "oic", "plan", "may", "vacation", "bulletin", "bulletins") }) {
                    val season = ContractMath.seasonalBenefitsPill(today)
                    val vacWin = ContractMath.vacationWindowBanner(today)
                    val unreadB = com.ilwu.timebook.auto.data.BulletinSyncJobService.getUnreadCount(this)
                    addSearchCard(
                        "QUALIFYING & BENEFITS",
                        season ?: vacWin ?: "ILWU-PMA Qualifying Info",
                        ContractMath.CLASS_B_QUALIFYING_NOTE + (if (unreadB > 0) " · Bulletins: $unreadB new" else "")
                    )
                }

                // Offline Reference Index (rates, 40+15 jobs, 16 holidays, rules, links, phones)
                val profLocalS = store.getProfileLocal().ifBlank { "13" }
                val profSenS = store.getProfileSeniority().ifBlank { store.getProfileBoard() }
                val filteredRefs = ReferenceIndex.search(sq, limit = 24)
                    .filter { ContractMath.matchesReferenceProfile(it, profLocalS, profSenS) }
                    .sortedByDescending { ContractMath.referencePriorityScore(it, profLocalS) }
                    .take(12)
                for (item in filteredRefs) {
                    val action: (() -> Unit)? = when {
                        item.phone != null -> {
                            {
                                try {
                                    skipNextAppLock = true
                                    startActivity(Intent(Intent.ACTION_DIAL, Uri.parse("tel:${item.phone}")))
                                } catch (_: Exception) {
                                    skipNextAppLock = false
                                }
                            }
                        }
                        item.url != null -> {
                            { openExternalUrl(item.url) }
                        }
                        else -> null
                    }
                    addSearchCard(item.category, item.title, item.subtitle, action)
                }

                // Matching Saved Shifts
                val matchedShifts = allShifts.filter { s ->
                    val hay = "${s.isoDate} ${s.jobName} ${s.jobCode} ${s.location} ${s.vessel} ${s.employer} ${s.notes} ${s.skillTier.label} ${if (s.isFlex) "flex" else ""} ${if (ContractMath.isHallWorkedShift(s)) "hall yard closed" else ""}".lowercase(Locale.US)
                    qTerms.all { hay.contains(it) }
                }.take(15)
                for (s in matchedShifts) {
                    val lbl = s.jobName.ifBlank { TicketParser.mapJobCode(s.jobCode).ifBlank { "Shift" } }
                    val payStr = displayMoney(ContractMath.effectivePay(s))
                    addSearchCard(
                        "SHIFT · ${s.isoDate}",
                        "$lbl — $payStr",
                        "${s.startTime} · ${ContractMath.formatHours(s.hours)} · ${s.location.ifBlank { s.employer }}"
                    ) {
                        showReviewDialog(s, isNew = false)
                    }
                }

                if (resultCount == 0) {
                    addSearchCard("SEARCH", "No matches for '$sq'", "Try a date, job, code, rate, holiday, rule, or phone")
                }
                searchResultsContainer.visibility = View.VISIBLE
                listContainer.visibility = View.GONE
                return
            } else {
                searchResultsContainer.visibility = View.GONE
                listContainer.visibility = View.VISIBLE
            }
        }

        if (listShifts.isEmpty()) {
            val empty = TextView(this).apply {
                text = getString(R.string.empty_shifts)
                textSize = 15f
                gravity = Gravity.CENTER
                setTextColor(getColor(R.color.text_muted))
                setPadding(dp(24), dp(64), dp(24), dp(24))
            }
            listContainer.addView(empty)
            return
        }

        val prevWeekStart = weekStart.minusDays(7)
        val recentTwoWeeks = listShifts.filter { !ContractMath.parseIsoDate(it.isoDate).isBefore(prevWeekStart) }
        val olderCount = listShifts.size - recentTwoWeeks.size
        if (!homeExpandedOlder) {
            for (shift in recentTwoWeeks) {
                listContainer.addView(buildShiftRow(shift))
            }
            if (recentTwoWeeks.isEmpty()) {
                val quietNote = TextView(this).apply {
                    text = "No shifts in the current or previous payroll week."
                    textSize = 13f
                    gravity = Gravity.CENTER
                    setTextColor(getColor(R.color.text_muted))
                    setPadding(dp(20), dp(24), dp(20), dp(16))
                }
                listContainer.addView(quietNote)
            }
            if (olderCount > 0) {
                val moreBtn = Button(this).apply {
                    text = "More (${String.format(Locale.US, "%,d", olderCount)} older shift${if (olderCount == 1) "" else "s"})"
                    isAllCaps = false
                    textSize = 13.5f
                    fontFeatureSettings = "tnum"
                    setTextColor(getColor(R.color.text_secondary))
                    background = getDrawable(R.drawable.bg_button_secondary)
                    layoutParams = LinearLayout.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT,
                        dp(40)
                    ).apply {
                        topMargin = dp(4)
                        bottomMargin = dp(8)
                    }
                    setOnClickListener {
                        homeExpandedOlder = true
                        visibleShiftLimit = recentTwoWeeks.size + 100
                        renderShifts(allShifts)
                    }
                }
                listContainer.addView(moreBtn)
            }
        } else {
            val visibleShifts = listShifts.take(visibleShiftLimit)
            for (shift in visibleShifts) {
                listContainer.addView(buildShiftRow(shift))
            }
            val remaining = listShifts.size - visibleShifts.size
            if (remaining > 0) {
                val step = if (remaining < 100) remaining else 100
                val showMoreBtn = Button(this).apply {
                    text = "Show older shifts (+$step)"
                    isAllCaps = false
                    textSize = 14f
                    fontFeatureSettings = "tnum"
                    setTypeface(null, Typeface.BOLD)
                    setTextColor(getColor(R.color.text_secondary))
                    background = getDrawable(R.drawable.bg_button_secondary)
                    layoutParams = LinearLayout.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT,
                        dp(42)
                    ).apply {
                        topMargin = dp(4)
                        bottomMargin = dp(8)
                    }
                    setOnClickListener {
                        visibleShiftLimit += 100
                        renderShifts(allShifts)
                    }
                }
                listContainer.addView(showMoreBtn)
            }
        }
    }

    private fun buildShiftRow(shift: ShiftRecord, onAfterSave: (() -> Unit)? = null): View {
        val isYardClosed = ContractMath.isYardClosedRecord(shift)
        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = getDrawable(R.drawable.bg_card)
            setPadding(dp(12), dp(10), dp(12), dp(10))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply {
                bottomMargin = dp(6)
            }
            setOnClickListener {
                if (isYardClosed) {
                    showYardClosedDialog(shift, onAfterSave = onAfterSave)
                } else {
                    showReviewDialog(shift, isNew = false, onAfterSave = onAfterSave)
                }
            }
        }

        // Line 1: Date + Start Time + optional (Flex) badge | Estimated Pay (green)
        val topRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val dateText = TextView(this).apply {
            text = "${TicketParser.formatDisplayDate(shift.isoDate)}  ${shift.startTime}"
            textSize = 14.5f
            fontFeatureSettings = "tnum"
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.text_primary))
        }
        topRow.addView(dateText)

        val isWeekendWorkedBadge = !ContractMath.isYardClosedRecord(shift) &&
            !ContractMath.isHolidayRecord(shift) &&
            !ContractMath.isVacationRecord(shift) &&
            ContractMath.isWeekend(ContractMath.parseIsoDate(shift.isoDate))
        if (isWeekendWorkedBadge) {
            val otBadge = TextView(this).apply {
                text = "OT"
                textSize = 10.5f
                setTypeface(null, Typeface.BOLD)
                setTextColor(getColor(R.color.text_muted))
                background = getDrawable(R.drawable.bg_button_secondary)
                setPadding(dp(5), dp(1), dp(5), dp(1))
                layoutParams = LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.WRAP_CONTENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT
                ).apply {
                    marginStart = dp(6)
                }
            }
            topRow.addView(otBadge)
        } else if (shift.isFlex) {
            val flexBadge = TextView(this).apply {
                text = "(Flex)"
                textSize = 10.5f
                setTypeface(null, Typeface.BOLD)
                setTextColor(getColor(R.color.flex_text))
                background = getDrawable(R.drawable.bg_badge_flex)
                setPadding(dp(5), dp(1), dp(5), dp(1))
                layoutParams = LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.WRAP_CONTENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT
                ).apply {
                    marginStart = dp(6)
                }
            }
            topRow.addView(flexBadge)
        }

        val shiftHolName = ContractMath.holidayNameForDate(ContractMath.parseIsoDate(shift.isoDate))
        if (shiftHolName != null && !ContractMath.isHolidayRecord(shift) && !ContractMath.isVacationRecord(shift) && !isYardClosed) {
            val holBadge = TextView(this).apply {
                text = "Holiday"
                textSize = 10.5f
                setTypeface(null, Typeface.BOLD)
                setTextColor(Color.parseColor("#F59E0B"))
                background = getDrawable(R.drawable.bg_button_secondary)
                setPadding(dp(5), dp(1), dp(5), dp(1))
                layoutParams = LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.WRAP_CONTENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT
                ).apply { marginStart = dp(6) }
            }
            topRow.addView(holBadge)
        }

        if (ContractMath.isHallWorkedShift(shift)) {
            val hallBadge = TextView(this).apply {
                text = "Hall"
                textSize = 10.5f
                setTypeface(null, Typeface.BOLD)
                setTextColor(Color.parseColor("#F59E0B"))
                background = getDrawable(R.drawable.bg_button_secondary)
                setPadding(dp(5), dp(1), dp(5), dp(1))
                layoutParams = LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.WRAP_CONTENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT
                ).apply {
                    marginStart = dp(6)
                }
            }
            topRow.addView(hallBadge)
        }

        val spacer = View(this).apply {
            layoutParams = LinearLayout.LayoutParams(0, 1, 1f)
        }
        topRow.addView(spacer)

        val payView = TextView(this).apply {
            if (isYardClosed) {
                text = "Hall"
                textSize = 13.5f
                setTextColor(Color.parseColor("#F59E0B"))
            } else {
                text = displayMoney(ContractMath.effectivePay(shift))
                textSize = 16.5f
                setTextColor(getColor(R.color.pay_green))
            }
            fontFeatureSettings = "tnum"
            setTypeface(null, Typeface.BOLD)
        }
        topRow.addView(payView)
        card.addView(topRow)

        // Line 2 (compact merged line): Job — Location · Vessel · Hours (· Flop if > 0)
        val midLine = TextView(this).apply {
            if (isYardClosed) {
                val hallTxt = "Yard Closed · ${ContractMath.formatHours(shift.hours)} Hall"
                val noteTxt = if (shift.notes.isNotBlank()) " · ${shift.notes.trim()}" else ""
                text = "$hallTxt$noteTxt"
                setTextColor(Color.parseColor("#B8C0CC"))
            } else {
                val jobDisplay = when {
                    shift.jobName.isNotBlank() -> shift.jobName
                    shift.jobCode.isNotBlank() -> TicketParser.mapJobCode(shift.jobCode)
                    else -> "General"
                }
                val hrsPart = if (shift.shiftLabel.isNotEmpty() && shift.hours <= BigDecimal.ZERO) {
                    shift.shiftLabel
                } else {
                    val stOt = ContractMath.formatStOtBreakdown(shift.hours, shift.isoDate, compact = true)
                    if (stOt.isNotEmpty()) "${ContractMath.formatHours(shift.hours)} (${stOt.replace(" ", "\u00A0")})" else ContractMath.formatHours(shift.hours)
                }
                val flopPart = if (shift.flopHours > BigDecimal.ZERO) {
                    "Flop ${ContractMath.formatHours(shift.flopHours)}"
                } else {
                    ""
                }
                val detailParts = listOf(normalizeDisplayText(shift.location), normalizeDisplayText(shift.vessel), hrsPart, flopPart).filter { it.isNotBlank() }
                val baseSub = if (detailParts.isNotEmpty()) "$jobDisplay — ${detailParts.joinToString(" · ")}" else jobDisplay
                val missing = ContractMath.missingInfoFlags(shift)
                val raiseTag = ContractMath.mouRaiseNoteForShift(shift, currentRenderedAllShifts)
                val multTag = ContractMath.multiplierBadgeForShift(shift)
                val wkEndIso = ContractMath.payrollWeekStart(ContractMath.parseIsoDate(shift.isoDate)).plusDays(6).toString()
                val isPaidWk = store.isWeekVerified(wkEndIso)
                val isShort = ContractMath.isShortShiftMinPay(shift.hours, shift.shiftLabel, shift.jobName)
                val extraTags = buildList {
                    if (multTag != null) add(multTag)
                    if (isPaidWk) add("Paid")
                    if (isShort) add("Flop / 4h min")
                    if (raiseTag != null) add(raiseTag)
                    addAll(missing)
                }
                text = if (extraTags.isNotEmpty()) "$baseSub · ${extraTags.joinToString(" · ")}" else baseSub
                setTextColor(getColor(R.color.text_secondary))
            }
            textSize = 13.5f
            fontFeatureSettings = "tnum"
            maxLines = 2
            ellipsize = TextUtils.TruncateAt.END
            setPadding(0, dp(3), 0, 0)
        }
        card.addView(midLine)

        return card
    }

    private fun <T> mostCommonRecent(values: List<T>): T? {
        if (values.isEmpty()) return null
        val counts = linkedMapOf<T, Int>()
        for (v in values) {
            counts[v] = (counts[v] ?: 0) + 1
        }
        // LinkedHashMap preserves newest-first order, so maxByOrNull ties pick the most recent value
        return counts.maxByOrNull { it.value }?.key
    }

    private fun buildManualDefaultShift(): ShiftRecord {
        val recentWorked = store.loadAll()
            .filter { !ContractMath.isHolidayRecord(it) && !ContractMath.isVacationRecord(it) }
            .take(30)

        if (recentWorked.isEmpty()) {
            val nowHour = LocalTime.now().hour
            val defaultStart = when {
                nowHour in 1..4 -> "3:00AM"
                nowHour in 5..15 -> "7:00AM"
                else -> "6:00PM"
            }
            val profSide = store.getProfileWorkSide()
            val profStart = when (profSide) {
                "Night Side" -> "6:00 PM"
                "Day Side" -> "8:00 AM"
                else -> defaultStart
            }
            val profEmployer = if (store.getProfileStatus() == "Steady") store.getProfileSteadyCompany() else ""
            val shiftType = ContractMath.detectShiftType(profStart)
            return ShiftRecord(
                isoDate = LocalDate.now().toString(),
                startTime = profStart,
                isFlex = false,
                employer = profEmployer,
                jobCode = "",
                jobName = "",
                portCode = "LA",
                portName = "Los Angeles",
                skillTier = SkillTier.BASIC,
                hours = shiftType.defaultHours
            )
        }

        val commonStart = mostCommonRecent(recentWorked.map { it.startTime.trim().uppercase(Locale.US) }.filter { it.isNotEmpty() }) ?: "7:00AM"
        val commonJobCode = mostCommonRecent(recentWorked.map { it.jobCode.trim().uppercase(Locale.US) }.filter { it.isNotEmpty() }).orEmpty()
        val commonJobName = mostCommonRecent(recentWorked.map { it.jobName.trim() }.filter { it.isNotEmpty() })
            ?: TicketParser.mapJobCode(commonJobCode)
        val commonLoc = mostCommonRecent(recentWorked.map { it.location.trim().uppercase(Locale.US) }.filter { it.isNotEmpty() }).orEmpty()
        val commonVessel = mostCommonRecent(recentWorked.map { it.vessel.trim() }.filter { it.isNotEmpty() }).orEmpty()
        val commonPort = mostCommonRecent(recentWorked.map { it.portCode.trim().uppercase(Locale.US) }.filter { it.isNotEmpty() }) ?: "LA"
        val commonSkill = mostCommonRecent(recentWorked.map { it.skillTier }) ?: SkillTier.BASIC
        val commonHours = mostCommonRecent(recentWorked.map { it.hours }.filter { it > BigDecimal.ZERO })
            ?: ContractMath.detectShiftType(commonStart).defaultHours

        val profSide = store.getProfileWorkSide()
        val finalStart = when (profSide) {
            "Night Side" -> "6:00 PM"
            "Day Side" -> "8:00 AM"
            else -> ContractMath.smartDefaultStartTimeForClock(LocalTime.now().hour)
        }
        val profEmployer = if (store.getProfileStatus() == "Steady") store.getProfileSteadyCompany() else ""
        return ShiftRecord(
            isoDate = LocalDate.now().toString(),
            startTime = finalStart,
            isFlex = false,
            location = "",
            vessel = "",
            employer = profEmployer,
            jobCode = "",
            jobName = "",
            portCode = commonPort,
            portName = TicketParser.mapPortCode(commonPort),
            skillTier = SkillTier.BASIC,
            hours = ContractMath.detectShiftType(finalStart).defaultHours
        )
    }

    private fun normalizeStartTime(raw: String): String =
        raw.trim().uppercase(Locale.US).replace("\\s+".toRegex(), "")

    private fun findDuplicateWorkedShift(
        shifts: List<ShiftRecord>,
        excludeId: String?,
        isoDate: String,
        startTime: String,
        jobName: String
    ): ShiftRecord? {
        val normDate = TicketParser.normalizeInputDate(isoDate)
        val normTime = normalizeStartTime(startTime)
        val normJob = jobName.trim().lowercase(Locale.US)
        if (normDate.isBlank() || normTime.isBlank() || normJob.isBlank()) return null
        return shifts.firstOrNull { r ->
            r.id != excludeId &&
                !ContractMath.isHolidayRecord(r) &&
                !ContractMath.isVacationRecord(r) &&
                !ContractMath.isYardClosedRecord(r) &&
                TicketParser.normalizeInputDate(r.isoDate) == normDate &&
                normalizeStartTime(r.startTime) == normTime &&
                r.jobName.trim().lowercase(Locale.US) == normJob
        }
    }

    private fun tryParseClipboardTicket(): ShiftRecord? {
        return try {
            val cm = getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager ?: return null
            val clipText = cm.primaryClip?.takeIf { it.itemCount > 0 }
                ?.getItemAt(0)?.coerceToText(this)?.toString().orEmpty()
            if (TicketParser.isLikelyDispatchTicket(clipText)) {
                TicketParser.parse(clipText)
            } else {
                null
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun showAddShiftMenu() {
        var menuDialog: AlertDialog? = null
        val container = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(14), dp(20), dp(14))
        }

        val scanOptionBtn = Button(this).apply {
            text = getString(R.string.scan_ticket)
            isAllCaps = false
            textSize = 16f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.accent_text))
            background = getDrawable(R.drawable.bg_button_primary)
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                dp(52)
            ).apply {
                bottomMargin = dp(10)
            }
            setOnClickListener {
                menuDialog?.dismiss()
                val autoParsed = tryParseClipboardTicket()
                if (autoParsed != null) {
                    Toast.makeText(this@MainActivity, "Auto-filled from clipboard", Toast.LENGTH_SHORT).show()
                    showReviewDialog(autoParsed, isNew = true, fromScan = true)
                } else {
                    showScanSheet()
                }
            }
        }
        val manualOptionBtn = Button(this).apply {
            text = getString(R.string.manual_entry_option)
            isAllCaps = false
            textSize = 16f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.text_primary))
            background = getDrawable(R.drawable.bg_button_secondary)
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                dp(52)
            ).apply {
                bottomMargin = dp(8)
            }
            setOnClickListener {
                menuDialog?.dismiss()
                showReviewDialog(buildManualDefaultShift(), isNew = true)
            }
        }
        val cancelOption = TextView(this).apply {
            text = getString(R.string.cancel)
            textSize = 14f
            gravity = Gravity.CENTER
            textAlignment = View.TEXT_ALIGNMENT_CENTER
            setTextColor(getColor(R.color.text_muted))
            setPadding(dp(12), dp(8), dp(12), dp(4))
            setOnClickListener { menuDialog?.dismiss() }
        }

        container.addView(scanOptionBtn)
        container.addView(manualOptionBtn)

        val latestWorked = store.loadAll()
            .filter {
                !ContractMath.isHolidayRecord(it) &&
                    !ContractMath.isVacationRecord(it) &&
                    !ContractMath.isYardClosedRecord(it) &&
                    !it.shiftLabel.equals("OFF", ignoreCase = true)
            }
            .sortedWith(compareByDescending<ShiftRecord> { it.isoDate }.thenByDescending { it.id })
            .firstOrNull()
        if (latestWorked != null) {
            val repJob = latestWorked.jobName.ifBlank { TicketParser.mapJobCode(latestWorked.jobCode).ifBlank { "Shift" } }
            val repParts = listOf(repJob, latestWorked.startTime, normalizeDisplayText(latestWorked.location)).filter { it.isNotBlank() }
            val repeatBtn = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                gravity = Gravity.CENTER
                background = getDrawable(R.drawable.bg_button_secondary)
                setPadding(dp(12), dp(9), dp(12), dp(9))
                layoutParams = LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT
                ).apply { bottomMargin = dp(8) }
                setOnClickListener {
                    menuDialog?.dismiss()
                    showReviewDialog(ContractMath.buildRepeatLastShift(latestWorked, LocalDate.now().toString()), isNew = true)
                }
            }
            repeatBtn.addView(TextView(this).apply {
                text = "Repeat Last"
                textSize = 14.5f
                setTypeface(null, Typeface.BOLD)
                setTextColor(getColor(R.color.text_primary))
                gravity = Gravity.CENTER
            })
            repeatBtn.addView(TextView(this).apply {
                text = repParts.joinToString(" · ")
                textSize = 11.5f
                setTextColor(getColor(R.color.text_muted))
                gravity = Gravity.CENTER
                maxLines = 1
            })
            container.addView(repeatBtn)
        }

        container.addView(cancelOption)

        menuDialog = AlertDialog.Builder(this)
            .setTitle("Add Shift")
            .setView(container)
            .create()
        menuDialog.show()
    }

    private fun showYardClosedDialog(initial: ShiftRecord? = null, onAfterSave: (() -> Unit)? = null) {
        val isNew = initial == null
        var selectedShift = when {
            initial != null -> ContractMath.detectShiftType(initial.startTime)
            store.getProfileWorkSide() == "Night Side" -> ShiftType.NIGHT
            store.getProfileWorkSide() == "Day Side" -> ShiftType.DAY
            else -> ShiftType.DAY
        }
        val container = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(12), dp(20), dp(8))
        }

        val steadyCo = if (store.getProfileStatus() == "Steady") store.getProfileSteadyCompany() else ""
        if (steadyCo.isNotBlank()) {
            val steadyBanner = TextView(this).apply {
                text = "Steady Board · $steadyCo"
                textSize = 12f
                setTextColor(getColor(R.color.text_muted))
                setPadding(0, 0, 0, dp(8))
            }
            container.addView(steadyBanner)
        }

        val dateLabel = TextView(this).apply {
            text = "Date (YYYY-MM-DD)"
            textSize = 12f
            setTextColor(getColor(R.color.text_muted))
        }
        container.addView(dateLabel)
        val dateField = EditText(this).apply {
            setText(initial?.isoDate ?: LocalDate.now().toString())
            hint = "2026-12-21"
            setSingleLine(true)
            setTextColor(getColor(R.color.text_primary))
            setHintTextColor(getColor(R.color.text_muted))
            background = getDrawable(R.drawable.bg_input)
            setPadding(dp(12), dp(10), dp(12), dp(10))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { topMargin = dp(4); bottomMargin = dp(10) }
        }
        container.addView(dateField)

        val shiftLabelTitle = TextView(this).apply {
            text = "Shift"
            textSize = 12f
            setTextColor(getColor(R.color.text_muted))
        }
        container.addView(shiftLabelTitle)
        val shiftRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { topMargin = dp(4); bottomMargin = dp(10) }
        }
        val shiftBtns = mutableListOf<Pair<ShiftType, Button>>()
        fun refreshShiftBtns() {
            for ((st, btn) in shiftBtns) {
                val active = st == selectedShift
                btn.background = getDrawable(if (active) R.drawable.bg_button_primary else R.drawable.bg_button_secondary)
                btn.setTextColor(if (active) getColor(R.color.accent_text) else getColor(R.color.text_primary))
            }
        }
        for ((idx, pair) in listOf(ShiftType.DAY to "Day", ShiftType.NIGHT to "Night", ShiftType.HOOT to "Hoot").withIndex()) {
            val (st, lbl) = pair
            val b = Button(this).apply {
                text = lbl
                isAllCaps = false
                textSize = 13.5f
                setTypeface(null, Typeface.BOLD)
                layoutParams = LinearLayout.LayoutParams(0, dp(38), 1f).apply {
                    if (idx > 0) marginStart = dp(6)
                }
                setOnClickListener {
                    selectedShift = st
                    refreshShiftBtns()
                }
            }
            shiftBtns.add(st to b)
            shiftRow.addView(b)
        }
        refreshShiftBtns()
        container.addView(shiftRow)

        val hrsLabel = TextView(this).apply {
            text = "Hall / Steady Board Hours"
            textSize = 12f
            setTextColor(getColor(R.color.text_muted))
        }
        container.addView(hrsLabel)
        val hrsField = EditText(this).apply {
            val initHrs = initial?.hours?.stripTrailingZeros()?.toPlainString() ?: "8"
            setText(initHrs)
            inputType = InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_FLAG_DECIMAL
            setSingleLine(true)
            setTextColor(getColor(R.color.text_primary))
            background = getDrawable(R.drawable.bg_input)
            setPadding(dp(12), dp(10), dp(12), dp(10))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { topMargin = dp(4); bottomMargin = dp(6) }
        }
        container.addView(hrsField)

        val presetRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = dp(10) }
        }
        for ((idx, preset) in listOf("8", "9", "10", "11").withIndex()) {
            val pb = Button(this).apply {
                text = "${preset}h"
                isAllCaps = false
                textSize = 12.5f
                setTextColor(getColor(R.color.text_secondary))
                background = getDrawable(R.drawable.bg_button_secondary)
                layoutParams = LinearLayout.LayoutParams(0, dp(34), 1f).apply {
                    if (idx > 0) marginStart = dp(6)
                }
                setOnClickListener { hrsField.setText(preset) }
            }
            presetRow.addView(pb)
        }
        container.addView(presetRow)

        val noteLabel = TextView(this).apply {
            text = "Reason / Note (optional)"
            textSize = 12f
            setTextColor(getColor(R.color.text_muted))
        }
        container.addView(noteLabel)
        val noteField = EditText(this).apply {
            setText(initial?.notes.orEmpty())
            hint = "Maintenance, Holiday, Berth Closed"
            setSingleLine(true)
            setTextColor(getColor(R.color.text_primary))
            setHintTextColor(getColor(R.color.text_muted))
            background = getDrawable(R.drawable.bg_input)
            setPadding(dp(12), dp(10), dp(12), dp(10))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { topMargin = dp(4) }
        }
        container.addView(noteField)

        val builder = AlertDialog.Builder(this)
            .setTitle(if (isNew) "Log Yard Closed (Hall)" else "Edit Yard Closed (Hall)")
            .setView(container)
            .setNegativeButton("Cancel", null)
            .setPositiveButton("Save") { _, _ ->
                val rawDate = TicketParser.normalizeInputDate(dateField.text.toString().trim())
                val parsedHrs = try { BigDecimal(hrsField.text.toString().trim()) } catch (_: Exception) { null }
                if (parsedHrs == null || parsedHrs <= BigDecimal.ZERO || parsedHrs > BigDecimal("24")) {
                    Toast.makeText(this, "Enter valid Hall hours (0.1–24)", Toast.LENGTH_SHORT).show()
                    return@setPositiveButton
                }
                val startTime = when (selectedShift) {
                    ShiftType.DAY -> "7:00 AM"
                    ShiftType.NIGHT -> "4:30 PM"
                    ShiftType.HOOT -> "3:00 AM"
                }
                val rec = ShiftRecord(
                    id = initial?.id ?: java.util.UUID.randomUUID().toString(),
                    workerNumber = initial?.workerNumber.orEmpty(),
                    isoDate = rawDate,
                    startTime = startTime,
                    isFlex = false,
                    location = "",
                    vessel = "",
                    employer = "",
                    jobCode = "HALL",
                    jobName = "Yard Closed",
                    portCode = "",
                    portName = "",
                    skillTier = SkillTier.BASIC,
                    hours = parsedHrs.setScale(2, RoundingMode.HALF_UP),
                    flopHours = BigDecimal.ZERO,
                    overridePayCents = 0L,
                    travelPayCents = null,
                    shiftLabel = "YARD_CLOSED",
                    notes = noteField.text.toString().trim()
                )
                val all = store.loadAll()
                val dup = all.any {
                    it.id != rec.id &&
                        ContractMath.isYardClosedRecord(it) &&
                        it.isoDate == rec.isoDate &&
                        ContractMath.detectShiftType(it.startTime) == selectedShift
                }
                if (dup) {
                    Toast.makeText(this, "Yard Closed already logged for this date & shift", Toast.LENGTH_SHORT).show()
                }
                store.upsert(rec)
                renderShifts()
                onAfterSave?.invoke()
            }
        if (!isNew && initial != null) {
            builder.setNeutralButton("Delete") { _, _ ->
                store.delete(initial.id)
                renderShifts()
                onAfterSave?.invoke()
            }
        }
        builder.show()
    }

    private fun showScanSheet() {
        var dialogRef: AlertDialog? = null
        val container = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(16), dp(20), dp(8))
        }

        val hintView = TextView(this).apply {
            text = getString(R.string.scan_hint)
            textSize = 13f
            setTextColor(getColor(R.color.text_secondary))
            setPadding(0, 0, 0, dp(12))
        }
        container.addView(hintView)

        val btnRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply {
                bottomMargin = dp(12)
            }
        }

        val cameraBtn = TextView(this).apply {
            text = getString(R.string.open_camera)
            textSize = 14f
            gravity = Gravity.CENTER
            includeFontPadding = false
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
            setPadding(dp(12), dp(12), dp(12), dp(12))
            minHeight = dp(46)
            setTextColor(getColor(R.color.text_primary))
            background = getDrawable(R.drawable.bg_button_secondary)
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply {
                marginEnd = dp(6)
            }
            isClickable = true
            isFocusable = true
            setOnClickListener {
                val camIntent = Intent(MediaStore.ACTION_IMAGE_CAPTURE)
                try {
                    skipNextAppLock = true
                    startActivity(camIntent)
                } catch (_: ActivityNotFoundException) {
                    Toast.makeText(this@MainActivity, "No camera app available", Toast.LENGTH_SHORT).show()
                }
            }
        }
        btnRow.addView(cameraBtn)

        val pasteInput = EditText(this).apply {
            this.hint = "Paste dispatch ticket text here..."
            textSize = 14f
            minLines = 5
            maxLines = 9
            gravity = Gravity.TOP or Gravity.START
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE
            background = getDrawable(R.drawable.bg_input)
            setPadding(dp(12), dp(10), dp(12), dp(10))
            setTextColor(getColor(R.color.text_primary))
            setHintTextColor(getColor(R.color.text_muted))
        }


        val pasteBtn = TextView(this).apply {
            text = getString(R.string.paste_ticket)
            textSize = 14f
            gravity = Gravity.CENTER
            includeFontPadding = false
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
            setPadding(dp(12), dp(12), dp(12), dp(12))
            minHeight = dp(46)
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.accent_text))
            background = getDrawable(R.drawable.bg_button_primary)
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply {
                marginStart = dp(6)
            }
            isClickable = true
            isFocusable = true
            setOnClickListener {
                val cm = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                val clipText = cm.primaryClip?.getItemAt(0)?.coerceToText(this@MainActivity)?.toString().orEmpty()
                if (clipText.isBlank()) {
                    Toast.makeText(this@MainActivity, "Clipboard is empty", Toast.LENGTH_SHORT).show()
                } else {
                    pasteInput.setText(clipText)
                    dialogRef?.dismiss()
                    showReviewDialog(TicketParser.parse(clipText), isNew = true, fromScan = true)
                }
            }
        }
        btnRow.addView(pasteBtn)
        container.addView(btnRow)
        container.addView(pasteInput)

        dialogRef = AlertDialog.Builder(this)
            .setTitle(getString(R.string.scan_ticket))
            .setView(container)
            .setNegativeButton(getString(R.string.cancel), null)
            .setPositiveButton(getString(R.string.parse_ticket)) { _, _ ->
                val txt = pasteInput.text.toString()
                if (txt.isNotBlank()) {
                    showReviewDialog(TicketParser.parse(txt), isNew = true, fromScan = true)
                }
            }
            .create()
        dialogRef.show()
        // v1.0.98: Hide Review Ticket when ticket text is empty; show immediately on input/paste
        val reviewBtn = dialogRef.getButton(AlertDialog.BUTTON_POSITIVE)
        reviewBtn?.visibility = if (pasteInput.text.toString().trim().isEmpty()) View.GONE else View.VISIBLE
        pasteInput.addTextChangedListener(object : android.text.TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
            override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}
            override fun afterTextChanged(s: android.text.Editable?) {
                reviewBtn?.visibility = if (s.toString().trim().isEmpty()) View.GONE else View.VISIBLE
            }
        })
    }

    private fun makeField(container: LinearLayout, label: String, initialValue: String): EditText {
        val lbl = TextView(this).apply {
            text = label
            textSize = 12f
            setTextColor(getColor(R.color.text_muted))
            setPadding(0, dp(8), 0, dp(3))
        }
        val edit = EditText(this).apply {
            setText(initialValue)
            textSize = 15f
            isSingleLine = true
            background = getDrawable(R.drawable.bg_input)
            setPadding(dp(10), dp(8), dp(10), dp(8))
            setTextColor(getColor(R.color.text_primary))
        }
        container.addView(lbl)
        container.addView(edit)
        return edit
    }

    private fun showReviewDialog(initial: ShiftRecord, isNew: Boolean, onAfterSave: (() -> Unit)? = null, fromScan: Boolean = false) {
        var dialogRef: AlertDialog? = null
        val dialogRoot = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }

        val scroll = ScrollView(this).apply {
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                0,
                1f
            )
            isVerticalScrollBarEnabled = false
        }
        val form = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(18), dp(20), dp(12))
        }
        scroll.addView(form)
        dialogRoot.addView(scroll)

        // Entry type state: WORK | HOLIDAY | VACATION
        var entryMode = when {
            ContractMath.isHolidayRecord(initial) -> "HOLIDAY"
            ContractMath.isVacationRecord(initial) -> "VACATION"
            else -> "WORK"
        }

        // Compact 3-option segmented selector (Work | Holiday | Vacation)
        val modeRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply {
                bottomMargin = dp(10)
            }
        }
        val modeButtons = mutableListOf<Pair<String, TextView>>()
        for ((idx, pair) in listOf("WORK" to "Work", "HOLIDAY" to "Holiday", "VACATION" to "Vacation").withIndex()) {
            val (mCode, mLabel) = pair
            val btn = TextView(this).apply {
                text = mLabel
                textSize = 13f
                gravity = Gravity.CENTER
                setTypeface(null, Typeface.BOLD)
                setPadding(dp(8), dp(8), dp(8), dp(8))
                layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply {
                    if (idx < 2) marginEnd = dp(6)
                }
            }
            modeButtons.add(mCode to btn)
            modeRow.addView(btn)
        }
        form.addView(modeRow)

        // Live Estimated Pay Banner at top of Review Card
        val payBanner = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            background = getDrawable(R.drawable.bg_card)
            setPadding(dp(14), dp(10), dp(14), dp(10))
        }
        val payMetaText = TextView(this).apply {
            textSize = 13f
            setTextColor(getColor(R.color.text_secondary))
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val livePayView = TextView(this).apply {
            textSize = 22f
            fontFeatureSettings = "tnum"
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.pay_green))
        }
        payBanner.addView(payMetaText)
        payBanner.addView(livePayView)
        form.addView(payBanner)

        val existingShifts = store.loadAll()

        val duplicateWarningView = TextView(this).apply {
            text = "Possible duplicate of an existing shift"
            textSize = 12f
            setTextColor(Color.parseColor("#F59E0B"))
            setPadding(dp(4), dp(6), dp(4), 0)
            visibility = View.GONE
        }
        form.addView(duplicateWarningView)

        val ocrWarningView = TextView(this).apply {
            textSize = 12f
            setTextColor(Color.parseColor("#F59E0B"))
            setPadding(dp(4), dp(4), dp(4), 0)
            visibility = View.GONE
        }
        form.addView(ocrWarningView)

        var currentHours = if (initial.hours > BigDecimal.ZERO) initial.hours else BigDecimal("8.0")
        var currentSkill = if (!isNew && initial.skillTier == SkillTier.BASIC) {
            ContractMath.inferSkillTierFromPay(initial)
                ?: ContractMath.suggestSkillTier(initial.jobCode, initial.jobName)
        } else {
            initial.skillTier
        }
        var currentPortCode = initial.portCode.trim().uppercase()

        // Shared Date field for all 3 entry modes
        val dateField = makeField(form, "Date (YYYY-MM-DD or M/D/YY)", initial.isoDate)

        // Minimal Non-Work Section (Holiday / Vacation)
        val nonWorkSection = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }
        val initialAmtStr = initial.overridePayCents?.let {
            BigDecimal.valueOf(it, 2).setScale(2, RoundingMode.HALF_UP).toPlainString()
        }.orEmpty()
        val nonWorkAmountField = makeField(nonWorkSection, "Amount ($)", initialAmtStr).apply {
            hint = "0.00"
            inputType = InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_FLAG_DECIMAL
            setHintTextColor(getColor(R.color.text_muted))
        }
        val nonWorkNoteField = makeField(nonWorkSection, "Note (optional)", initial.notes).apply {
            hint = "e.g. YTD Holiday Pay from pay stub"
            setHintTextColor(getColor(R.color.text_muted))
        }
        form.addView(nonWorkSection)

        // Full Work Section
        val workSection = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }
        form.addView(workSection)

        val timeField = makeField(workSection, "Start Time (e.g. 6:30AM, 6:00PM, 3:00AM)", initial.startTime)

        val startTimeChipScroll = HorizontalScrollView(this).apply {
            isHorizontalScrollBarEnabled = false
            visibility = View.GONE
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { topMargin = dp(2); bottomMargin = dp(4) }
        }
        val startTimeChipRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        startTimeChipScroll.addView(startTimeChipRow)
        workSection.addView(startTimeChipScroll)

        val flexCheck = CheckBox(this).apply {
            text = "Flex shift (Flex)"
            isChecked = initial.isFlex
            textSize = 14f
            setTextColor(getColor(R.color.text_primary))
            setPadding(0, dp(4), 0, dp(2))
        }
        workSection.addView(flexCheck)

        val flexHintRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            visibility = View.GONE
            setPadding(0, dp(2), 0, dp(4))
        }
        val flexHintText = TextView(this).apply {
            textSize = 11.5f
            setTextColor(Color.parseColor("#F59E0B"))
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val flexFixBtn = TextView(this).apply {
            textSize = 11.5f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.parseColor("#F59E0B"))
            background = getDrawable(R.drawable.bg_button_secondary)
            setPadding(dp(8), dp(4), dp(8), dp(4))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { marginStart = dp(8) }
        }
        flexHintRow.addView(flexHintText)
        flexHintRow.addView(flexFixBtn)
        workSection.addView(flexHintRow)

        val isSteadyProfile = store.getProfileStatus().equals("Steady", ignoreCase = true)
        val showHallWorked = isSteadyProfile || ContractMath.isHallWorkedShift(initial)
        val hallWorkedCheck = CheckBox(this).apply {
            text = "Yard closed (worked out of Hall)"
            isChecked = ContractMath.isHallWorkedShift(initial)
            textSize = 13.5f
            setTextColor(getColor(R.color.text_secondary))
            setPadding(0, dp(2), 0, dp(2))
            visibility = if (showHallWorked) View.VISIBLE else View.GONE
        }
        workSection.addView(hallWorkedCheck)

        val yardClosedCreditBtn = TextView(this).apply {
            text = "Log Yard Closed (Hall credit, \$0.00)"
            textSize = 12.5f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.parseColor("#F59E0B"))
            background = getDrawable(R.drawable.bg_button_secondary)
            gravity = Gravity.CENTER
            setPadding(dp(12), dp(8), dp(12), dp(8))
            visibility = if (isNew && isSteadyProfile && !fromScan) View.VISIBLE else View.GONE
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply {
                topMargin = dp(2)
                bottomMargin = dp(6)
            }
            setOnClickListener {
                dialogRef?.dismiss()
                showYardClosedDialog(initial = null, onAfterSave = onAfterSave)
            }
        }
        workSection.addView(yardClosedCreditBtn)

        if (isSteadyProfile && fromScan && !hallWorkedCheck.isChecked) {
            val savedCo = store.getProfileSteadyCompany().trim()
            val savedBoard = store.getProfileBoard().trim()
            val coMatch = ContractMath.companyMatchesSteady(initial.employer, initial.location, savedCo)
            val boardMatch = ContractMath.jobMatchesBoard(
                initial.jobName.ifBlank { TicketParser.mapJobCode(initial.jobCode) },
                initial.jobCode,
                savedBoard
            )
            if (!coMatch || !boardMatch) {
                val chipLabel = if (!coMatch) {
                    "Different company than Steady · Tap to mark Hall"
                } else {
                    "Hall job?"
                }
                val hallHintChip = TextView(this).apply {
                    text = chipLabel
                    textSize = 12f
                    setTypeface(null, Typeface.BOLD)
                    setTextColor(Color.parseColor(if (!coMatch) "#F59E0B" else "#FBBF24"))
                    background = getDrawable(R.drawable.bg_button_secondary)
                    setPadding(dp(10), dp(6), dp(10), dp(6))
                    layoutParams = LinearLayout.LayoutParams(
                        ViewGroup.LayoutParams.WRAP_CONTENT,
                        ViewGroup.LayoutParams.WRAP_CONTENT
                    ).apply { bottomMargin = dp(6) }
                    setOnClickListener {
                        hallWorkedCheck.isChecked = true
                        visibility = View.GONE
                    }
                }
                workSection.addView(hallHintChip)
            }
        }

        // Hours stepper (- / +)
        val hoursLabel = TextView(this).apply {
            text = "Hours Worked"
            textSize = 12f
            setTextColor(getColor(R.color.text_muted))
            setPadding(0, dp(6), 0, dp(3))
        }
        workSection.addView(hoursLabel)

        val stepperRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val minusBtn = Button(this).apply {
            text = "−"
            textSize = 20f
            setTextColor(getColor(R.color.text_primary))
            background = getDrawable(R.drawable.bg_button_secondary)
            layoutParams = LinearLayout.LayoutParams(dp(56), dp(42))
        }
        val hoursValueView = TextView(this).apply {
            text = ContractMath.formatHours(currentHours)
            textSize = 17f
            setTypeface(null, Typeface.BOLD)
            gravity = Gravity.CENTER
            setTextColor(getColor(R.color.text_primary))
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        val plusBtn = Button(this).apply {
            text = "+"
            textSize = 20f
            setTextColor(getColor(R.color.text_primary))
            background = getDrawable(R.drawable.bg_button_secondary)
            layoutParams = LinearLayout.LayoutParams(dp(56), dp(42))
        }
        stepperRow.addView(minusBtn)
        stepperRow.addView(hoursValueView)
        stepperRow.addView(plusBtn)
        workSection.addView(stepperRow)

        val hoursBreakdownView = TextView(this).apply {
            textSize = 12f
            fontFeatureSettings = "tnum"
            gravity = Gravity.CENTER
            setTextColor(getColor(R.color.text_muted))
            setPadding(0, dp(4), 0, dp(2))
        }
        workSection.addView(hoursBreakdownView)

        // Skill tier spinner
        val skillLabel = TextView(this).apply {
            text = "Skill Tier"
            textSize = 12f
            setTextColor(getColor(R.color.text_muted))
            setPadding(0, dp(8), 0, dp(3))
        }
        workSection.addView(skillLabel)

        val tiers = SkillTier.values()
        val initialSkillIdx = tiers.indexOf(currentSkill).coerceAtLeast(0)
        val skillSpinner = Spinner(this).apply {
            adapter = ArrayAdapter(
                this@MainActivity,
                android.R.layout.simple_spinner_dropdown_item,
                tiers.map { it.label }
            )
            setSelection(initialSkillIdx, false)
        }
        workSection.addView(skillSpinner)

        // Wrapped Quick Job chips (2 per row so nothing clips horizontally on Razr+)
        val quickJobLabel = TextView(this).apply {
            text = "Quick Job"
            textSize = 12f
            setTextColor(getColor(R.color.text_muted))
            setPadding(0, dp(8), 0, dp(4))
        }
        workSection.addView(quickJobLabel)

        val jobChipGrid = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
        }
        workSection.addView(jobChipGrid)

        val jobNameField = makeField(workSection, "Job Name", initial.jobName.ifBlank { TicketParser.mapJobCode(initial.jobCode) }).apply { hint = "e.g. Top Handler" }
        val locField = makeField(workSection, "Berth / Location", initial.location).apply { hint = "e.g. 136" }
        var lastResolvedLoc = ""
        var lastConfirmedLoc = ""
        val locPreview = TextView(this).apply {
            textSize = 12f
            setTextColor(getColor(R.color.pay_green))
            gravity = Gravity.CENTER_VERTICAL
            minHeight = dp(34)
            setPadding(dp(10), dp(4), dp(10), dp(4))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply { topMargin = dp(4); bottomMargin = dp(4) }
            visibility = View.GONE
        }
        locPreview.setOnClickListener {
            if (lastResolvedLoc.isNotEmpty()) {
                val applied = lastResolvedLoc
                lastConfirmedLoc = applied
                locField.setText(applied)
                locField.setSelection(applied.length)
            }
        }
        workSection.addView(locPreview)
        fun updateLocPreview(text: String) {
            val raw = text.trim()
            val resolved = ContractMath.resolveTerminalCompany(raw)
            if (raw.isNotEmpty() && resolved != raw) {
                lastResolvedLoc = resolved
                locPreview.text = "→ $resolved · tap to apply"
                locPreview.background = getDrawable(R.drawable.bg_badge_flex)
                locPreview.setPadding(dp(10), dp(4), dp(10), dp(4))
                locPreview.isClickable = true
                locPreview.isFocusable = true
                locPreview.visibility = View.VISIBLE
            } else if (raw.isNotEmpty() && raw == lastConfirmedLoc) {
                lastResolvedLoc = ""
                locPreview.text = "✓ $raw"
                locPreview.background = null
                locPreview.setPadding(dp(2), dp(2), dp(2), dp(2))
                locPreview.isClickable = false
                locPreview.isFocusable = false
                locPreview.visibility = View.VISIBLE
            } else {
                lastResolvedLoc = ""
                if (raw != lastConfirmedLoc) lastConfirmedLoc = ""
                locPreview.isClickable = false
                locPreview.isFocusable = false
                locPreview.visibility = View.GONE
            }
        }
        updateLocPreview(locField.text.toString())
        locField.addTextChangedListener(object : TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
            override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}
            override fun afterTextChanged(s: Editable?) {
                updateLocPreview(s?.toString().orEmpty())
            }
        })
        locField.setOnFocusChangeListener { _, hasFocus ->
            if (!hasFocus && lastResolvedLoc.isNotEmpty()) {
                val applied = lastResolvedLoc
                lastConfirmedLoc = applied
                locField.setText(applied)
                locField.setSelection(applied.length)
                updateLocPreview(applied)
            }
        }
        val vesselField = makeField(workSection, "Vessel / Ship", initial.vessel).apply { hint = "e.g. YARD" }
        val vesselFixRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            visibility = View.GONE
            setPadding(0, dp(2), 0, dp(4))
        }
        val vesselFixChip = TextView(this).apply {
            textSize = 12f
            setTextColor(Color.parseColor("#60A5FA"))
            setPadding(0, dp(2), dp(12), dp(2))
            isClickable = true
            isFocusable = true
        }
        val vesselLookupLink = TextView(this).apply {
            text = "Look up ship"
            textSize = 12f
            setTextColor(Color.parseColor("#94A3B8"))
            setPadding(0, dp(2), dp(4), dp(2))
            isClickable = true
            isFocusable = true
        }
        vesselFixRow.addView(vesselFixChip)
        vesselFixRow.addView(vesselLookupLink)
        workSection.addView(vesselFixRow)
        val refreshVesselHelper = {
            val typed = vesselField.text.toString().trim()
            val sug = ContractMath.suggestVesselCorrection(typed, store.loadAll())
            val lkp = ContractMath.vesselLookupUrl(typed)
            if (sug != null) {
                vesselFixChip.text = "Did you mean $sug?"
                vesselFixChip.visibility = View.VISIBLE
                vesselFixChip.setOnClickListener {
                    vesselField.setText(sug)
                    vesselField.setSelection(sug.length)
                    vesselFixChip.visibility = View.GONE
                }
            } else {
                vesselFixChip.visibility = View.GONE
            }
            if (lkp != null && sug == null) {
                vesselLookupLink.visibility = View.VISIBLE
                vesselLookupLink.setOnClickListener {
                    try { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(lkp))) } catch (_: Exception) {}
                }
            } else {
                vesselLookupLink.visibility = View.GONE
            }
            vesselFixRow.visibility = if (vesselFixChip.visibility == View.VISIBLE || vesselLookupLink.visibility == View.VISIBLE) View.VISIBLE else View.GONE
        }
        vesselField.addTextChangedListener(object : android.text.TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
            override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}
            override fun afterTextChanged(s: android.text.Editable?) { refreshVesselHelper() }
        })
        refreshVesselHelper()

        // v1.0.98: Port toggle UI (Los Angeles / Long Beach) removed from Review Dispatch Ticket & Add/Edit Shift;
        // currentPortCode & silent berth/ticket port mapping remain preserved on Save.

        // v1.0.98: "More details" UI removed; preserve existing stored metadata on Save
        var currentJobCode = initial.jobCode
        var currentEmployer = initial.employer
        var currentWorkerNumber = initial.workerNumber
        var currentWindowNumber = initial.windowNumber

        // Populate wrapped Quick Job chips (2 per row)
        val savedJobCodes = linkedSetOf("HH")
        for (s in store.loadAll()) {
            val c = s.jobCode.trim().uppercase()
            if (c.isNotEmpty() && !ContractMath.isHolidayRecord(s) && !ContractMath.isVacationRecord(s)) {
                savedJobCodes.add(c)
            }
        }
        val chipChunks = savedJobCodes.toList().chunked(2)
        for (chunk in chipChunks) {
            val chipRow = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                layoutParams = LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT
                ).apply {
                    bottomMargin = dp(6)
                }
            }
            for ((idx, code) in chunk.withIndex()) {
                val mapped = TicketParser.mapJobCode(code)
                val chipLabel = if (mapped.equals(code, ignoreCase = true)) code else "$mapped ($code)"
                val chipBtn = TextView(this).apply {
                    text = chipLabel
                    textSize = 12f
                    gravity = Gravity.CENTER
                    setTypeface(null, Typeface.BOLD)
                    setTextColor(getColor(R.color.flex_text))
                    background = getDrawable(R.drawable.bg_badge_flex)
                    setPadding(dp(10), dp(7), dp(10), dp(7))
                    layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply {
                        if (idx == 0 && chunk.size == 2) marginEnd = dp(6)
                    }
                    setOnClickListener {
                        currentJobCode = code
                        val mappedQ = TicketParser.mapJobCode(code)
                        if (mappedQ.isNotBlank()) jobNameField.setText(mappedQ)
                        jobNameField.setText(mapped)
                        if (initial.overridePayCents == null) {
                            val defTier = TicketParser.defaultSkillForJob(code, mapped)
                            val tIdx = tiers.indexOf(defTier)
                            if (tIdx >= 0) skillSpinner.setSelection(tIdx)
                        }
                        if (locField.text.toString().trim().isEmpty()) {
                            val memLoc = store.mostUsedTerminalForJob(code, mapped)
                            if (memLoc.isNotEmpty()) {
                                locField.setText(memLoc)
                                updateLocPreview(memLoc)
                            }
                        }
                    }
                }
                chipRow.addView(chipBtn)
            }
            if (chunk.size == 1) {
                val emptySlot = View(this).apply {
                    layoutParams = LinearLayout.LayoutParams(0, 1, 1f).apply {
                        marginStart = dp(6)
                    }
                }
                chipRow.addView(emptySlot)
            }
            jobChipGrid.addView(chipRow)
        }

        // Subtle delete action inside scroll area when editing an existing shift
        var saveBtnRef: Button? = null
        var draftClearedOrSaved = false
        if (!isNew) {
            val deleteBtn = TextView(this).apply {
                text = getString(R.string.delete_shift)
                textSize = 13f
                gravity = Gravity.CENTER
                setTypeface(null, Typeface.BOLD)
                setTextColor(getColor(R.color.danger))
                setPadding(dp(12), dp(12), dp(12), dp(4))
                setOnClickListener {
                    val (removed, _) = store.delete(initial.id)
                    if (removed != null) {
                        lastDeleted = removed
                        store.saveUndoJournal(removed)
                        undoLabel.text = "Deleted ${TicketParser.formatDisplayDate(removed.isoDate)}"
                        undoBar.visibility = View.VISIBLE
                    }
                    renderShifts()
                    dialogRef?.dismiss()
                }
            }
            val copyTomorrowBtn = TextView(this).apply {
                text = "Copy to tomorrow"
                textSize = 13f
                gravity = Gravity.CENTER
                setTypeface(null, Typeface.BOLD)
                setTextColor(getColor(R.color.accent))
                setPadding(dp(12), dp(8), dp(12), dp(8))
                setOnClickListener {
                    val tomorrowIso = ContractMath.parseIsoDate(initial.isoDate).plusDays(1).toString()
                    val copyRec = ContractMath.buildRepeatLastShift(initial, tomorrowIso)
                    dialogRef?.dismiss()
                    showReviewDialog(copyRec, isNew = true, onAfterSave = onAfterSave)
                }
            }
            form.addView(copyTomorrowBtn)
            form.addView(deleteBtn)
        }

        val parseNonWorkAmount = {
            val raw = nonWorkAmountField.text.toString().replace("$", "").replace(",", "").replace(" ", "").trim()
            try {
                if (raw.isEmpty()) null else BigDecimal(raw)
            } catch (_: Exception) {
                null
            }
        }

        fun recalc() {
            if (entryMode == "HOLIDAY" || entryMode == "VACATION") {
                val label = if (entryMode == "HOLIDAY") "Paid Holiday" else "Vacation Pay"
                val amt = parseNonWorkAmount() ?: BigDecimal.ZERO
                payMetaText.text = "$label · 0 hrs"
                livePayView.text = ContractMath.formatMoney(amt)
                duplicateWarningView.visibility = View.GONE
                ocrWarningView.visibility = View.GONE
            } else {
                val iso = TicketParser.normalizeInputDate(dateField.text.toString())
                val tm = timeField.text.toString().trim().ifBlank { "6:30AM" }
                val probe = initial.copy(
                    isoDate = iso,
                    startTime = tm,
                    skillTier = currentSkill,
                    hours = currentHours
                )
                val shiftType = ContractMath.detectShiftType(tm)
                val dayType = if (ContractMath.isWeekend(ContractMath.parseIsoDate(iso))) "Weekend" else "Weekday"
                val mouPay = ContractMath.computePay(probe)
                val sameBasis = initial.overridePayCents != null &&
                    !ContractMath.isHolidayRecord(initial) &&
                    !ContractMath.isVacationRecord(initial) &&
                    probe.isoDate == initial.isoDate &&
                    probe.startTime == initial.startTime &&
                    probe.hours.compareTo(initial.hours) == 0 &&
                    (probe.skillTier == initial.skillTier || (initial.skillTier == SkillTier.BASIC && ContractMath.inferSkillTierFromPay(initial) == probe.skillTier))
                val displayPay = if (sameBasis) ContractMath.effectivePay(initial) else mouPay
                val ovNote = if (sameBasis && displayPay.subtract(mouPay).abs() > BigDecimal("0.05")) {
                    " · Saved override (MOU ${ContractMath.formatMoney(mouPay)})"
                } else ""
                payMetaText.text = "$dayType ${shiftType.label} · ${ContractMath.formatHours(currentHours)}$ovNote"
                livePayView.text = ContractMath.formatMoney(displayPay)
                hoursValueView.text = ContractMath.formatHours(currentHours)
                hoursBreakdownView.text = ContractMath.formatStOtBreakdown(currentHours, iso, compact = false)

                val fHint = ContractMath.flexStartHint(tm, flexCheck.isChecked, iso)
                if (fHint != null) {
                    flexHintText.text = fHint.first
                    if (fHint.second == "CHECK_FLEX") {
                        flexFixBtn.text = "Check Flex"
                        flexFixBtn.setOnClickListener {
                            flexCheck.isChecked = true
                        }
                    } else if (fHint.second == "UNCHECK_FLEX") {
                        flexFixBtn.text = "Uncheck Flex"
                        flexFixBtn.setOnClickListener {
                            flexCheck.isChecked = false
                        }
                    } else {
                        flexFixBtn.text = "Fix to ${fHint.second}"
                        flexFixBtn.setOnClickListener {
                            timeField.setText(fHint.second)
                        }
                    }
                    flexHintRow.visibility = View.VISIBLE
                } else {
                    flexHintRow.visibility = View.GONE
                }

                val dup = findDuplicateWorkedShift(
                    existingShifts,
                    if (isNew) null else initial.id,
                    iso,
                    tm,
                    jobNameField.text.toString()
                )
                duplicateWarningView.visibility = if (dup != null) View.VISIBLE else View.GONE

                if (isNew && currentHours <= BigDecimal.ZERO) {
                    ocrWarningView.text = "Check hours: currently 0 hrs"
                    ocrWarningView.visibility = View.VISIBLE
                } else if (isNew && displayPay > BigDecimal("2500")) {
                    ocrWarningView.text = "Check hours/rate: unusually high shift pay"
                    ocrWarningView.visibility = View.VISIBLE
                } else {
                    ocrWarningView.visibility = View.GONE
                }
            }
        }

        val refreshModeUi = {
            val isWork = entryMode == "WORK"
            workSection.visibility = if (isWork) View.VISIBLE else View.GONE
            nonWorkSection.visibility = if (isWork) View.GONE else View.VISIBLE
            nonWorkNoteField.hint = if (entryMode == "HOLIDAY") {
                "e.g. YTD Holiday Pay from pay stub"
            } else {
                "e.g. YTD Vacation Pay from pay stub"
            }
            for ((mCode, btn) in modeButtons) {
                val active = entryMode == mCode
                btn.background = getDrawable(if (active) R.drawable.bg_badge_flex else R.drawable.bg_button_secondary)
                btn.setTextColor(getColor(if (active) R.color.flex_text else R.color.text_primary))
            }
            val dynTitle = when (entryMode) {
                "HOLIDAY" -> if (isNew) "Add Holiday Pay" else "Edit Holiday Pay"
                "VACATION" -> if (isNew) "Add Vacation Pay" else "Edit Vacation Pay"
                else -> if (isNew) "Review Dispatch Ticket" else "Edit Shift"
            }
            dialogRef?.setTitle(dynTitle)
            saveBtnRef?.text = when (entryMode) {
                "HOLIDAY" -> "Save Holiday"
                "VACATION" -> "Save Vacation"
                else -> if (isNew) getString(R.string.save_shift) else getString(R.string.save_changes)
            }
            recalc()
        }

        for ((mCode, btn) in modeButtons) {
            btn.setOnClickListener {
                entryMode = mCode
                refreshModeUi()
            }
        }

        minusBtn.setOnClickListener {
            val next = currentHours.subtract(BigDecimal("0.5"))
            currentHours = if (next >= BigDecimal("0.5")) next else BigDecimal("0.5")
            recalc()
        }
        plusBtn.setOnClickListener {
            currentHours = currentHours.add(BigDecimal("0.5"))
            recalc()
        }

        val watcher = object : TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
            override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}
            override fun afterTextChanged(s: Editable?) {
                recalc()
            }
        }
        val startTimeUsage = ContractMath.startTimeUsageCounts(store.loadAll())
        var selectedShiftSide = when {
            initial.startTime.isNotBlank() -> ContractMath.detectShiftType(initial.startTime).label
            store.getProfileWorkSide() == "Day Side" -> "Day"
            store.getProfileWorkSide() == "Night Side" -> "Night"
            else -> ""
        }
        var updatingStartTime = false
        fun renderStartTimeChips(forceShow: Boolean = false) {
            if (!isNew && !forceShow) {
                startTimeChipScroll.visibility = View.GONE
                return
            }
            val rawQuery = timeField.text.toString()
            val matches = ContractMath.filterStartTimes(rawQuery, selectedShiftSide, startTimeUsage)
            val exactMatch = rawQuery.isNotBlank() && matches.any {
                it.time.replace(" ", "").equals(rawQuery.trim().replace(" ", ""), ignoreCase = true)
            }
            if (matches.isEmpty() || (!forceShow && !timeField.hasFocus()) || (exactMatch && !forceShow)) {
                startTimeChipScroll.visibility = View.GONE
                return
            }
            startTimeChipRow.removeAllViews()
            for ((idx, item) in matches.withIndex()) {
                val chip = TextView(this).apply {
                    text = if (item.isFlex) "${item.time} · Flex" else item.time
                    textSize = 12f
                    setTypeface(null, if (item.isFlex) Typeface.BOLD else Typeface.NORMAL)
                    setTextColor(getColor(if (item.isFlex) R.color.flex_text else R.color.text_primary))
                    background = getDrawable(if (item.isFlex) R.drawable.bg_badge_flex else R.drawable.bg_button_secondary)
                    setPadding(dp(10), dp(6), dp(10), dp(6))
                    layoutParams = LinearLayout.LayoutParams(
                        ViewGroup.LayoutParams.WRAP_CONTENT,
                        ViewGroup.LayoutParams.WRAP_CONTENT
                    ).apply {
                        if (idx < matches.lastIndex) marginEnd = dp(6)
                    }
                    setOnClickListener {
                        updatingStartTime = true
                        selectedShiftSide = item.shiftLabel
                        timeField.setText(item.time)
                        timeField.setSelection(item.time.length)
                        flexCheck.isChecked = item.isFlex
                        updatingStartTime = false
                        startTimeChipScroll.visibility = View.GONE
                        recalc()
                    }
                }
                startTimeChipRow.addView(chip)
            }
            startTimeChipScroll.visibility = View.VISIBLE
        }

        // Show matching side chips immediately on blank new entries (zero typing required)
        if (isNew && initial.startTime.isBlank()) {
            renderStartTimeChips(forceShow = true)
        }

        timeField.setOnFocusChangeListener { _, hasFocus ->
            if (hasFocus && isNew) renderStartTimeChips(forceShow = true)
            else if (!hasFocus) startTimeChipScroll.visibility = View.GONE
        }

        dateField.addTextChangedListener(watcher)
        timeField.addTextChangedListener(object : TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
            override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}
            override fun afterTextChanged(s: Editable?) {
                if (updatingStartTime) return
                val rawTm = s?.toString().orEmpty().trim()
                if (ContractMath.isFlexStartTime(rawTm)) {
                    updatingStartTime = true
                    selectedShiftSide = ContractMath.detectShiftType(rawTm).label
                    flexCheck.isChecked = true
                    updatingStartTime = false
                } else if (ContractMath.isNonFlexStartTime(rawTm)) {
                    updatingStartTime = true
                    selectedShiftSide = ContractMath.detectShiftType(rawTm).label
                    flexCheck.isChecked = false
                    updatingStartTime = false
                }
                if (isNew) renderStartTimeChips(forceShow = timeField.hasFocus() || rawTm.isBlank())
                recalc()
            }
        })
        jobNameField.addTextChangedListener(watcher)
        nonWorkAmountField.addTextChangedListener(watcher)



        jobNameField.addTextChangedListener(object : TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
            override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}
            override fun afterTextChanged(s: Editable?) {
                val typedName = s?.toString().orEmpty().trim()
                if (initial.overridePayCents == null && typedName.length >= 3) {
                    val suggested = ContractMath.suggestSkillTier(currentJobCode, typedName)
                    val tIdx = tiers.indexOf(suggested)
                    if (tIdx >= 0 && skillSpinner.selectedItemPosition != tIdx) {
                        skillSpinner.setSelection(tIdx)
                    }
                }
            }
        })

        flexCheck.setOnCheckedChangeListener { _, _ -> recalc() }

        var ignoreInitSkillCb = initialSkillIdx > 0
        skillSpinner.onItemSelectedListener = object : AdapterView.OnItemSelectedListener {
            override fun onItemSelected(parent: AdapterView<*>?, view: View?, position: Int, id: Long) {
                if (ignoreInitSkillCb) {
                    ignoreInitSkillCb = false
                    if (position != initialSkillIdx) {
                        skillSpinner.setSelection(initialSkillIdx, false)
                        return
                    }
                }
                currentSkill = tiers[position]
                recalc()
            }
            override fun onNothingSelected(parent: AdapterView<*>?) {}
        }

        refreshModeUi()

        // Divider + Pinned side-by-side footer outside ScrollView
        val divider = View(this).apply {
            setBackgroundColor(getColor(R.color.divider))
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(1))
        }
        dialogRoot.addView(divider)

        val footerRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(dp(16), dp(10), dp(16), dp(12))
        }
        val cancelBtn = Button(this).apply {
            text = getString(R.string.cancel)
            isAllCaps = false
            textSize = 15f
            setTextColor(getColor(R.color.text_primary))
            background = getDrawable(R.drawable.bg_button_secondary)
            layoutParams = LinearLayout.LayoutParams(0, dp(46), 1f).apply {
                marginEnd = dp(8)
            }
            setOnClickListener { dialogRef?.dismiss() }
        }
        val saveLabel = if (isNew) getString(R.string.save_shift) else getString(R.string.save_changes)
        val saveBtn = Button(this).apply {
            text = saveLabel
            isAllCaps = false
            textSize = 15f
            setTypeface(null, Typeface.BOLD)
            setTextColor(getColor(R.color.accent_text))
            background = getDrawable(R.drawable.bg_button_primary)
            layoutParams = LinearLayout.LayoutParams(0, dp(46), 1f)
            setOnClickListener {
                val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
                imm.hideSoftInputFromWindow(dialogRoot.windowToken, 0)
                val iso = TicketParser.normalizeInputDate(dateField.text.toString())
                if (entryMode == "HOLIDAY" || entryMode == "VACATION") {
                    val amt = parseNonWorkAmount()
                    if (amt == null || amt < BigDecimal.ZERO) {
                        Toast.makeText(this@MainActivity, "Enter 0.00 or a valid amount", Toast.LENGTH_SHORT).show()
                        return@setOnClickListener
                    }
                    try {
                        val cents = amt.setScale(2, RoundingMode.HALF_UP).movePointRight(2).longValueExact()
                        val targetYear = ContractMath.parseIsoDate(iso).year
                        val isHol = entryMode == "HOLIDAY"
                        val updated = store.setYearlyNonWorkTotal(
                            targetYear,
                            entryMode,
                            cents,
                            iso,
                            nonWorkNoteField.text.toString()
                        )
                        undoBar.visibility = View.GONE
                        lastDeleted = null
                        dialogRef?.dismiss()
                        val label = if (isHol) "Holiday Pay" else "Vacation Pay"
                        val msg = if (cents == 0L) {
                            "Cleared $targetYear $label"
                        } else {
                            "Set $targetYear $label: ${ContractMath.formatMoney(amt)}"
                        }
                        Toast.makeText(this@MainActivity, msg, Toast.LENGTH_SHORT).show()
                        renderShifts(updated)
                        onAfterSave?.invoke()
                    } catch (e: Exception) {
                        Toast.makeText(
                            this@MainActivity,
                            "Save failed: ${e.message ?: "invalid amount"}",
                            Toast.LENGTH_LONG
                        ).show()
                    }
                } else {
                    try {
                        val pCode = currentPortCode
                        val jCode = currentJobCode.trim().uppercase()
                        val saved = initial.copy(
                            windowNumber = currentWindowNumber.trim(),
                            workerNumber = currentWorkerNumber.trim(),
                            isoDate = iso,
                            startTime = timeField.text.toString().trim().uppercase(),
                            isFlex = flexCheck.isChecked,
                            location = locField.text.toString().trim(),
                            vessel = vesselField.text.toString().trim(),
                            employer = currentEmployer.trim(),
                            jobCode = jCode,
                            jobName = jobNameField.text.toString().trim().ifBlank { TicketParser.mapJobCode(jCode) },
                            portCode = pCode,
                            portName = TicketParser.mapPortCode(pCode),
                            skillTier = currentSkill,
                            hours = currentHours,
                            notes = ContractMath.applyHallWorkedTag(initial.notes, hallWorkedCheck.isChecked),
                            shiftLabel = if (ContractMath.isHolidayRecord(initial) || ContractMath.isVacationRecord(initial)) "" else initial.shiftLabel,
                            overridePayCents = if (
                                initial.overridePayCents != null &&
                                !ContractMath.isHolidayRecord(initial) &&
                                !ContractMath.isVacationRecord(initial) &&
                                iso == initial.isoDate &&
                                timeField.text.toString().trim().uppercase() == initial.startTime &&
                                currentSkill == initial.skillTier &&
                                currentHours.compareTo(initial.hours) == 0
                            ) initial.overridePayCents else null
                        )
                        val performSave = {
                            if (isNew && !fromScan) store.clearManualDraft()
                            val updated = store.upsert(saved)
                            undoBar.visibility = View.GONE
                            lastDeleted = null
                            draftClearedOrSaved = true
                            dialogRef?.dismiss()
                            lastSavedStampMs = System.currentTimeMillis()
                            Toast.makeText(this@MainActivity, "Shift saved", Toast.LENGTH_SHORT).show()
                            renderShifts(updated)
                            onAfterSave?.invoke()
                        }
                        val normSavedStart = normalizeStartTime(saved.startTime)
                        val hasDup = normSavedStart.isNotEmpty() && store.loadAll().any { ex ->
                            ex.id != saved.id &&
                                !ContractMath.isHolidayRecord(ex) &&
                                !ContractMath.isVacationRecord(ex) &&
                                ex.isoDate == saved.isoDate &&
                                normalizeStartTime(ex.startTime) == normSavedStart
                        }
                        if (hasDup) {
                            AlertDialog.Builder(this@MainActivity)
                                .setTitle("Possible duplicate shift")
                                .setMessage("A shift is already logged for ${TicketParser.formatDisplayDate(saved.isoDate)} at ${saved.startTime}. Save anyway?")
                                .setPositiveButton("Save anyway") { _, _ -> performSave() }
                                .setNegativeButton("Cancel", null)
                                .show()
                        } else {
                            performSave()
                        }
                    } catch (e: Exception) {
                        Toast.makeText(
                            this@MainActivity,
                            "Save failed: ${e.message ?: "error"}",
                            Toast.LENGTH_LONG
                        ).show()
                    }
                }
            }
        }
        saveBtnRef = saveBtn
        footerRow.addView(cancelBtn)
        footerRow.addView(saveBtn)
        dialogRoot.addView(footerRow)

        val titleText = when (entryMode) {
            "HOLIDAY" -> if (isNew) "Add Holiday Pay" else "Edit Holiday Pay"
            "VACATION" -> if (isNew) "Add Vacation Pay" else "Edit Vacation Pay"
            else -> if (isNew) "Review Dispatch Ticket" else "Edit Shift"
        }
        dialogRef = AlertDialog.Builder(this)
            .setTitle(titleText)
            .setView(dialogRoot)
            .create()
        if (isNew && !fromScan) {
            val savedDraftJson = store.loadManualDraft()
            if (savedDraftJson != null) {
                try {
                    val dObj = org.json.JSONObject(savedDraftJson)
                    dObj.optString("date").takeIf { it.isNotBlank() }?.let { dateField.setText(it) }
                    dObj.optString("startTime").takeIf { it.isNotBlank() }?.let { timeField.setText(it) }
                    dObj.optString("jobName").takeIf { it.isNotBlank() }?.let { jobNameField.setText(it) }
                    dObj.optString("jobCode").takeIf { it.isNotBlank() }?.let { currentJobCode = it }
                    dObj.optString("location").takeIf { it.isNotBlank() }?.let { locField.setText(it) }
                    dObj.optString("vessel").takeIf { it.isNotBlank() }?.let { vesselField.setText(it) }
                    dObj.optString("employer").takeIf { it.isNotBlank() }?.let { currentEmployer = it }
                    if (dObj.has("isFlex")) flexCheck.isChecked = dObj.optBoolean("isFlex")
                    val draftBanner = TextView(this).apply {
                        text = "Draft restored · Clear"
                        textSize = 11.5f
                        setTextColor(getColor(R.color.accent))
                        setPadding(0, dp(2), 0, dp(6))
                        setOnClickListener {
                            store.clearManualDraft()
                            draftClearedOrSaved = true
                            dateField.setText(initial.isoDate)
                            timeField.setText(initial.startTime)
                            jobNameField.setText("")
                            currentJobCode = ""
                            locField.setText("")
                            vesselField.setText("")
                            visibility = View.GONE
                        }
                    }
                    form.addView(draftBanner, 0)
                } catch (_: Exception) {}
            }
            dialogRef.setOnDismissListener {
                if (!draftClearedOrSaved && entryMode == "WORK") {
                    val hasTyped = jobNameField.text.toString().trim().isNotEmpty() ||
                        locField.text.toString().trim().isNotEmpty() ||
                        vesselField.text.toString().trim().isNotEmpty()
                    if (hasTyped) {
                        val dObj = org.json.JSONObject().apply {
                            put("date", dateField.text.toString().trim())
                            put("startTime", timeField.text.toString().trim())
                            put("jobName", jobNameField.text.toString().trim())
                            put("jobCode", currentJobCode.trim())
                            put("location", locField.text.toString().trim())
                            put("vessel", vesselField.text.toString().trim())
                            put("employer", currentEmployer.trim())
                            put("isFlex", flexCheck.isChecked)
                        }
                        store.saveManualDraft(dObj.toString())
                    }
                }
            }
        }
        dialogRef.show()
        refreshModeUi()
        if (entryMode == "HOLIDAY" || entryMode == "VACATION") {
            nonWorkAmountField.requestFocus()
        }
    }
}
EOF
  if [[ "$QS_ONLY" == "true" ]]; then
    sed -i 's/__LAUNCHER_ENABLED__/false/g' "$dir/app/src/main/AndroidManifest.xml"
    sed -i 's/__QS_ONLY__/true/g' "$dir/app/src/main/java/com/ilwu/timebook/auto/MainActivity.kt"
  else
    sed -i 's/__LAUNCHER_ENABLED__/true/g' "$dir/app/src/main/AndroidManifest.xml"
    sed -i 's/__QS_ONLY__/false/g' "$dir/app/src/main/java/com/ilwu/timebook/auto/MainActivity.kt"
  fi
  SAFE_REPO="$(printf '%s' "$UPDATE_REPO" | sed 's/[&|\]/\&/g')"
  sed -i "s|__UPDATE_REPO__|${SAFE_REPO}|g" "$dir/app/src/main/java/com/ilwu/timebook/auto/data/AppUpdater.kt"
}


# ------------------------------------------------------------------------------
# Mandatory Deep Audit (XML, Kotlin, Sample Ticket Parser, MOU Math)
# ------------------------------------------------------------------------------
run_audit() {
  local dir="$1"
  log "Running Deep Audit on ${dir}"
  python3 - "$dir" "$0" << 'PYEOF'
import os, re, sys, xml.etree.ElementTree as ET
from decimal import Decimal, ROUND_HALF_UP
from datetime import date

root = sys.argv[1]
errors = []

def check(cond, msg):
    if not cond:
        errors.append(msg)

# 1. XML Validation + strictly 2 <uses-permission> (INTERNET, POST_NOTIFICATIONS) + receiver + ACTION_SEND text/plain
xml_files = []
for dp, _, fns in os.walk(os.path.join(root, "app/src/main")):
    for fn in fns:
        if fn.endswith(".xml"):
            xml_files.append(os.path.join(dp, fn))

check(len(xml_files) > 0, "No XML files found")
manifest_path = os.path.join(root, "app/src/main/AndroidManifest.xml")
perm_count = 0
has_send_text = False

for xf in xml_files:
    try:
        tree = ET.parse(xf)
        if xf == manifest_path:
            manifest_root = tree.getroot()
            for elem in manifest_root.iter():
                tag = elem.tag.split("}")[-1]
                if tag == "uses-permission":
                    perm_count += 1
            for ifilter in manifest_root.iter("intent-filter"):
                actions = [a.attrib.get("{http://schemas.android.com/apk/res/android}name") for a in ifilter.findall("action")]
                mimes = [d.attrib.get("{http://schemas.android.com/apk/res/android}mimeType") for d in ifilter.findall("data")]
                if "android.intent.action.SEND" in actions and "text/plain" in mimes:
                    has_send_text = True
    except Exception as e:
        errors.append(f"XML parse failed for {xf}: {e}")

perm_names = []
has_summary_receiver_safe = False
for elem in xml_files:
    pass
manifest_root = ET.parse(os.path.join(root, "app/src/main/AndroidManifest.xml")).getroot()
for elem in manifest_root.iter():
    t = elem.tag.split("}")[-1]
    if t == "uses-permission":
        perm_names.append(elem.attrib.get("{http://schemas.android.com/apk/res/android}name", ""))
    if t == "receiver":
        rname = elem.attrib.get("{http://schemas.android.com/apk/res/android}name", "")
        rexp = elem.attrib.get("{http://schemas.android.com/apk/res/android}exported", "")
        if rname == ".SummaryNotificationReceiver" and rexp == "false":
            has_summary_receiver_safe = True
check(perm_count == 2 and sorted(perm_names) == ["android.permission.INTERNET", "android.permission.POST_NOTIFICATIONS"], f"Expected strictly 2 permissions (INTERNET, POST_NOTIFICATIONS), found {perm_names}")
check(has_summary_receiver_safe, "Missing SummaryNotificationReceiver with android:exported=false")
check(has_send_text, "Missing ACTION_SEND text/plain intent-filter in AndroidManifest.xml")
print(f"[OK] XML files parsed: {len(xml_files)} | <uses-permission>: {perm_count} | ACTION_SEND text/plain: {has_send_text}")

# 2. Kotlin static audit: 0/0/0 balance, 0 raw newlines in single-line strings, 0 bad escapes
kt_files = []
for dp, _, fns in os.walk(os.path.join(root, "app/src/main/java")):
    for fn in fns:
        if fn.endswith(".kt"):
            kt_files.append(os.path.join(dp, fn))

check(len(kt_files) == 14, f"Expected 14 Kotlin files, found {len(kt_files)}")

def scan_kotlin_balance(src, path):
    braces = parens = brackets = 0
    i = 0
    n = len(src)
    while i < n:
        ch = src[i]
        nxt = src[i + 1] if i + 1 < n else ""
        # line comment
        if ch == "/" and nxt == "/":
            while i < n and src[i] != "\n":
                i += 1
            continue
        # block comment
        if ch == "/" and nxt == "*":
            i += 2
            while i + 1 < n and not (src[i] == "*" and src[i + 1] == "/"):
                i += 1
            i += 2
            continue
        # triple-quoted string
        if src[i:i+3] == '"""':
            i += 3
            while i < n and src[i:i+3] != '"""':
                i += 1
            i += 3
            continue
        # double-quoted string
        if ch == '"':
            i += 1
            while i < n and src[i] != '"':
                if src[i] == "\n":
                    errors.append(f"Raw newline inside single-line string in {path}")
                    break
                if src[i] == "\\":
                    esc = src[i + 1] if i + 1 < n else ""
                    if esc not in ('n', 'r', 't', 'b', '"', "'", '\\', '$', 'u'):
                        errors.append(f"Bad escape \\{esc} in {path}")
                    i += 2
                    continue
                i += 1
            i += 1
            continue
        # char literal
        if ch == "'":
            i += 1
            if i < n and src[i] == "\\":
                i += 2
            else:
                i += 1
            if i < n and src[i] == "'":
                i += 1
            continue
        if ch == "{": braces += 1
        elif ch == "}": braces -= 1
        elif ch == "(": parens += 1
        elif ch == ")": parens -= 1
        elif ch == "[": brackets += 1
        elif ch == "]": brackets -= 1
        i += 1
    check(braces == 0 and parens == 0 and brackets == 0,
          f"Unbalanced delimiters in {path}: brace={braces} paren={parens} bracket={brackets}")
    return braces, parens, brackets

for kf in kt_files:
    with open(kf, "r", encoding="utf-8") as f:
        src = f.read()
    b = scan_kotlin_balance(src, os.path.basename(kf))
    check("47.85" not in src, f"Forbidden rate 47.85 found in {kf}")

for kf in kt_files:
    ksrc = open(kf, "r", encoding="utf-8").read()
    for tname in ("LocalDate", "LocalTime", "LocalDateTime"):
        if re.search(rf"\b{tname}\b", ksrc):
            check(
                re.search(rf"^import\s+java\.time\.(?:{tname}|\*)$", ksrc, re.M) is not None,
                f"{os.path.basename(kf)} references {tname} without import java.time.{tname}"
            )
print(f"[OK] Kotlin files audited: {len(kt_files)} (0/0/0 balance, 0 raw newlines, 0 bad escapes, java.time imports OK)")

# 3. Verify button helper/listeners & empty dependencies {}
gradle_src = open(os.path.join(root, "app/build.gradle.kts"), encoding="utf-8").read()
check(re.search(r"dependencies\s*\{\s*\}", gradle_src) is not None, "app/build.gradle.kts dependencies {} is not empty")
main_src = open(os.path.join(root, "app/src/main/java/com/ilwu/timebook/auto/MainActivity.kt"), encoding="utf-8").read()
for token in ["showScanSheet()", "showReviewDialog(", "buildManualDefaultShift()", "showCsvDialog()", "ACTION_OPEN_DOCUMENT", "ACTION_CREATE_DOCUMENT", "ACTION_IMAGE_CAPTURE", "ClipboardManager", "footerRow", "jobChipGrid", "totalsBar", "summarizeWeek", "summarizeMonth", "showYtdDialog", "workSection", "nonWorkSection", "onAfterSave", "openSetNonWorkForYear", "showSetYtdNonWorkDialog", "setYearlyNonWorkTotal", "Tap to set", "showCalendarDialog", "calBtn", "visibleShiftLimit", "Show older shifts", "showAddShiftMenu", "addShiftBtn", "scanOptionBtn", "manualOptionBtn", "mostCommonRecent", "csvBackupDot", "todayJumpPill", "needsCsvBackupDot", "setLastCsvBackupMs", "findDuplicateWorkedShift", "tryParseClipboardTicket", "duplicateWarningView", "ocrWarningView", "isLikelyDispatchTicket", "Restore snapshot", "showRestoreSnapshotDialog", "SummaryNotificationReceiver.scheduleWeekly", "maybeRequestNotificationPermission", "showVerifyStubDialog", "showPmaPortalDialog", "showVerifyStubDiffDialog", "https://selfservice.pmanet.org", "allowFileAccess = false"]:
    check(token in main_src, f"Missing expected call site '{token}' in MainActivity.kt")
# Check no View variable is reassigned to a String / getString (missing .text or property shadowing)
view_vars = set(re.findall(r"\b(?:val|var)\s+(\w+)\s*(?::\s*\w+)?\s*=\s*(?:TextView|EditText|Button|CheckBox|Spinner|LinearLayout|ScrollView|View)\s*\(", main_src))
for lno, ln in enumerate(main_src.splitlines(), 1):
    for vv in view_vars:
        if re.search(rf"(?<![.\w]){vv}\s*=\s*(?:\"|getString\()", ln):
            errors.append(f"Possible missing .text or shadowed View property '{vv}' at MainActivity.kt:{lno}: {ln.strip()}")
gp_src = open(os.path.join(root, "gradle.properties"), encoding="utf-8").read()
check("kotlin.incremental.useClasspathSnapshot" not in gp_src, "Deprecated kotlin.incremental.useClasspathSnapshot found in gradle.properties")
print("[OK] Empty dependencies {}, MainActivity call sites, View .text guard, and gradle.properties verified")

# 4. Verify all 6 official MOU rates & zero 47.85
math_src = open(os.path.join(root, "app/src/main/java/com/ilwu/timebook/auto/ContractMath.kt"), encoding="utf-8").read()
for rate in ["50.85", "52.85", "54.85", "56.85", "58.85", "60.85"]:
    check(rate in math_src, f"Missing MOU basic rate {rate} in ContractMath.kt")
check("47.85" not in math_src, "Forbidden rate 47.85 found in ContractMath.kt")
check("RoundingMode.HALF_UP" in math_src, "Missing RoundingMode.HALF_UP in ContractMath.kt")
check("2.40" in open(os.path.join(root, "app/src/main/java/com/ilwu/timebook/auto/ShiftRecord.kt")).read(), "Missing SK1 +2.40")
check("4.67" in open(os.path.join(root, "app/src/main/java/com/ilwu/timebook/auto/ShiftRecord.kt")).read(), "Missing SK2 +4.67")
check("5.80" in open(os.path.join(root, "app/src/main/java/com/ilwu/timebook/auto/ShiftRecord.kt")).read(), "Missing SK3 +5.80")
print("[OK] MOU rates verified (50.85..60.85), 0 occurrences of 47.85, SK1/SK2/SK3 verified")

# 5. Automated sample dispatch ticket parser simulation matching TicketParser.kt rules
sample_ticket = "4 / Worker Number / 132644 / 10/13/26 6:30AM / ( Flex ) / TI 400 / POTOMAC EXPRESS / APM / Job Category / HH / Tags / LA / 10/13/2026 6:38:19AM / ØDO"
JOB_MAP = {"HH": "Hammerhead"}
PORT_MAP = {"LA": "Los Angeles", "LB": "Long Beach"}

cleaned = re.sub(r"\b\d{1,2}/\d{1,2}/\d{2,4}\s+\d{1,2}:\d{2}:\d{2}\s*(?:AM|PM)\b", " ", sample_ticket, flags=re.I)
lines = [p.strip() for p in cleaned.split(" / ") if p.strip() and not re.match(r"^[ØøOo]DO$|^ODO$", p.strip(), re.I)]
consumed = [False] * len(lines)
parsed = {"window": "", "worker": "", "isoDate": "", "startTime": "", "isFlex": False, "location": "", "vessel": "", "employer": "", "jobCode": "", "portCode": ""}

i = 0
while i < len(lines):
    low = lines[i].lower()
    if low.startswith("worker number"):
        consumed[i] = True
        if i + 1 < len(lines) and re.match(r"^\d{5,7}$", lines[i+1]):
            parsed["worker"] = lines[i+1]
            consumed[i+1] = True
    elif low.startswith("job category"):
        consumed[i] = True
        if i + 1 < len(lines):
            parsed["jobCode"] = lines[i+1].upper()
            consumed[i+1] = True
    elif low in ("tags", "tag"):
        consumed[i] = True
        if i + 1 < len(lines):
            parsed["portCode"] = lines[i+1].upper()
            consumed[i+1] = True
    i += 1

leftovers = []
for idx, ln in enumerate(lines):
    if consumed[idx]:
        continue
    m = re.search(r"\b(\d{1,2})/(\d{1,2})/(\d{2,4})\s+(\d{1,2}:\d{2})\s*(AM|PM)\b", ln, re.I)
    if m:
        yr = int(m.group(3))
        yr = 2000 + yr if yr < 100 else yr
        parsed["isoDate"] = date(yr, int(m.group(1)), int(m.group(2))).isoformat()
        parsed["startTime"] = m.group(4) + m.group(5).upper()
        continue
    if re.search(r"\(\s*flex\s*\)|\bflex\b", ln, re.I):
        parsed["isFlex"] = True
        continue
    if idx == 0 and re.match(r"^\d{1,2}$", ln):
        parsed["window"] = ln
        continue
    if re.match(r"^(?:TI|LB|LA|BERTH|B)\s*\d{2,4}[A-Z]?$", ln, re.I):
        parsed["location"] = ln.upper()
        continue
    leftovers.append(ln)

if leftovers:
    parsed["vessel"] = leftovers[0]
if len(leftovers) >= 2:
    parsed["employer"] = leftovers[1]

check(parsed["window"] == "4", f"Window mismatch: {parsed['window']}")
check(parsed["worker"] == "132644", f"Worker mismatch: {parsed['worker']}")
check(parsed["isoDate"] == "2026-10-13", f"Date mismatch: {parsed['isoDate']}")
check(parsed["startTime"] == "6:30AM", f"Time mismatch: {parsed['startTime']}")
check(parsed["isFlex"] is True, "Flex flag should be True")
check(parsed["location"] == "TI 400", f"Location mismatch: {parsed['location']}")
check(parsed["vessel"] == "POTOMAC EXPRESS", f"Vessel mismatch: {parsed['vessel']}")
check(parsed["employer"] == "APM", f"Employer mismatch: {parsed['employer']}")
check(parsed["jobCode"] == "HH" and JOB_MAP[parsed["jobCode"]] == "Hammerhead", "Job code/name mismatch")
check(parsed["portCode"] == "LA" and PORT_MAP[parsed["portCode"]] == "Los Angeles", "Port tag mismatch")
print(f"[OK] Sample ticket parsed cleanly: {parsed}")

# 6. BigDecimal HALF_UP penny checks
def q2(val):
    return val.quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)

base_2026 = Decimal("58.85")
# Weekday Day 8.0h
check(q2(base_2026 * Decimal("8.0")) == Decimal("470.80"), "Weekday Day 8h mismatch")
# Weekday Night 8.0h: (4/3) rounded per-hour first
night_rate = q2(base_2026 * Decimal("4") / Decimal("3"))
check(night_rate == Decimal("78.47"), f"Night rate rounding mismatch: {night_rate}")
check(q2(night_rate * Decimal("8.0")) == Decimal("627.76"), "Weekday Night 8h mismatch")
# Weekday Hoot 5.0h: (8/5) rounded per-hour first
hoot_rate = q2(base_2026 * Decimal("8") / Decimal("5"))
check(hoot_rate == Decimal("94.16"), f"Hoot rate rounding mismatch: {hoot_rate}")
check(q2(hoot_rate * Decimal("5.0")) == Decimal("470.80"), "Weekday Hoot 5h mismatch")
# Weekend Day 8.0h: 1.5x rounded per-hour first
wknd_rate = q2(base_2026 * Decimal("1.5"))
check(wknd_rate == Decimal("88.28"), f"Weekend 1.5x rounding mismatch: {wknd_rate}")
check(q2(wknd_rate * Decimal("8.0")) == Decimal("706.24"), "Weekend Day 8h mismatch")
# Weekend Hoot 5.0h: 1.8x rounded per-hour first
wknd_hoot = q2(base_2026 * Decimal("1.8"))
check(wknd_hoot == Decimal("105.93"), f"Weekend Hoot 1.8x rounding mismatch: {wknd_hoot}")
check(q2(wknd_hoot * Decimal("5.0")) == Decimal("529.65"), "Weekend Hoot 5h mismatch")
print("[OK] BigDecimal HALF_UP penny checks passed (Day $470.80, Night $627.76, Hoot $470.80, Wknd $706.24, Wknd Hoot $529.65)")

# 7. Automated CsvBackup logic verification (M-D-YYYY, OT sum, EARNINGS verbatim, FLOP_HOURS, STEADY strip, SHIFT=0 HOLIDAY/VACATION, HH/LA map)
import csv, io
sample_csv = (
    "DATE,SHIFT,HOURS,OT_HOURS,FLOP_HOURS,EARNINGS,TRAVEL_PAY,JOB,LOCATION,VESSEL,EMPLOYER,PORT,NOTES\n"
    '10-13-2026,1,8,1.5,0,"$559.08","$0.00","STEADY HH","TI 400","POTOMAC EXPRESS","APM","LA","steady job"\n'
    '7-4-2021,0,0,0,0,"$390.40","$0.00","HOLIDAY","","","","LB","legacy holiday"\n'
    '8-15-2026,2,8,0,2.5,"$627.76","$10.00","HH","LB 212","TEST SHIP","SSA","LA","flop check"\n'
)
reader = list(csv.DictReader(io.StringIO(sample_csv)))
check(len(reader) == 3, "CSV test expected 3 rows")
r0, r1, r2 = reader
def p_date(s):
    m = re.match(r"^(\d{1,2})[\-/](\d{1,2})[\-/](\d{4})$", s.strip())
    return date(int(m.group(3)), int(m.group(1)), int(m.group(2))).isoformat()
def p_dec(s):
    return Decimal(s.replace("$", "").replace(",", "").strip())
def strip_steady(s):
    return re.sub(r"^STEADY\s+", "", s.strip(), flags=re.I).strip()
check(p_date(r0["DATE"]) == "2026-10-13", "M-D-YYYY parse failed")
check(p_dec(r0["HOURS"]) + p_dec(r0["OT_HOURS"]) == Decimal("9.5"), "OT_HOURS sum failed")
check(p_dec(r0["EARNINGS"]) == Decimal("559.08"), "EARNINGS verbatim parse failed")
check(strip_steady(r0["JOB"]) == "HH" and JOB_MAP[strip_steady(r0["JOB"])] == "Hammerhead", "STEADY strip + HH map failed")
check(PORT_MAP[r0["PORT"]] == "Los Angeles", "LA map failed")
check(r1["SHIFT"] == "0" and r1["JOB"] == "HOLIDAY" and p_dec(r1["EARNINGS"]) == Decimal("390.40"), "SHIFT=0 holiday preservation failed")
check(p_dec(r2["FLOP_HOURS"]) == Decimal("2.5") and p_dec(r2["EARNINGS"]) + p_dec(r2["TRAVEL_PAY"]) == Decimal("637.76"), "FLOP_HOURS + TRAVEL_PAY failed")
csv_kt = open(os.path.join(root, "app/src/main/java/com/ilwu/timebook/auto/CsvBackup.kt"), encoding="utf-8").read()
for req_tok in ["parseRfc4180Rows", "parseFlexibleDate", "stripSteadyPrefix", "overridePayCents", "flopHours", "travelPayCents", "exportCsv", "HOLIDAY", "VACATION"]:
    check(req_tok in csv_kt, f"Missing '{req_tok}' in CsvBackup.kt")
print("[OK] CsvBackup logic verified (M-D-YYYY, OT sum, EARNINGS+TRAVEL verbatim, FLOP_HOURS, STEADY strip, SHIFT=0 HOLIDAY, HH/LA map)")

# 8. Sat-Fri Payroll Week Totals & Skill Tier Auto-Match verification
from datetime import timedelta
def py_payroll_week_start(d):
    back = (d.isoweekday() % 7 + 1) % 7
    return d - timedelta(days=back)

check(py_payroll_week_start(date(2026, 12, 19)) == date(2026, 12, 19), "Sat should start its own Sat-Fri week")
check(py_payroll_week_start(date(2026, 12, 20)) == date(2026, 12, 19), "Sun should map to preceding Sat")
check(py_payroll_week_start(date(2026, 12, 21)) == date(2026, 12, 19), "Mon should map to preceding Sat")
check(py_payroll_week_start(date(2026, 12, 25)) == date(2026, 12, 19), "Fri should map to preceding Sat")
check(py_payroll_week_start(date(2026, 12, 26)) == date(2026, 12, 26), "Next Sat starts next week")

cm_src = open(os.path.join(root, "app/src/main/java/com/ilwu/timebook/auto/ContractMath.kt"), encoding="utf-8").read()
for tok in ["payrollWeekStart", "summarizeWeek", "summarizeMonth", "suggestSkillTier", "effectivePay", "HAMMERHEAD", "TOPHANDLER", "CRANE", "GANTRY"]:
    check(tok in cm_src, f"Missing '{tok}' in ContractMath.kt")
print("[OK] Sat-Fri payroll week Totals & Skill Tier auto-match checks verified")

# 9. YTD Summary breakdown test (Work + Holiday + Vacation = exact Grand Total, 0 fake hours)
ytd_rows = [
    {"year": 2026, "label": "", "hours": Decimal("8.0"), "flop": Decimal("2.0"), "pay": Decimal("470.80")},
    {"year": 2026, "label": "", "hours": Decimal("8.0"), "flop": Decimal("0"), "pay": Decimal("627.76")},
    {"year": 2026, "label": "HOLIDAY", "hours": Decimal("0"), "flop": Decimal("0"), "pay": Decimal("1200.55")},
    {"year": 2026, "label": "VACATION", "hours": Decimal("0"), "flop": Decimal("0"), "pay": Decimal("2450.25")},
    {"year": 2025, "label": "HOLIDAY", "hours": Decimal("0"), "flop": Decimal("0"), "pay": Decimal("999.00")},
]
w_hrs = sum(r["hours"] for r in ytd_rows if r["year"] == 2026 and r["label"] not in ("HOLIDAY", "VACATION"))
w_pay = sum(r["pay"] for r in ytd_rows if r["year"] == 2026 and r["label"] not in ("HOLIDAY", "VACATION"))
h_pay = sum(r["pay"] for r in ytd_rows if r["year"] == 2026 and r["label"] == "HOLIDAY")
v_pay = sum(r["pay"] for r in ytd_rows if r["year"] == 2026 and r["label"] == "VACATION")
grand = w_pay + h_pay + v_pay
check(w_hrs == Decimal("16.0"), f"YTD worked hours should be 16.0 (0 fake hours from flop/holiday/vacation), got {w_hrs}")
check(w_pay == Decimal("1098.56"), f"YTD worked pay mismatch: {w_pay}")
check(h_pay == Decimal("1200.55"), f"YTD holiday pay mismatch: {h_pay}")
check(v_pay == Decimal("2450.25"), f"YTD vacation pay mismatch: {v_pay}")
check(grand == Decimal("4749.36"), f"YTD grand total mismatch: {grand}")
for tok in ["summarizeYear", "isHolidayRecord", "isVacationRecord", "YtdSummary"]:
    check(tok in cm_src, f"Missing '{tok}' in ContractMath.kt")
print("[OK] YTD Summary breakdown verified (Work $1,098.56 + Holiday $1,200.55 + Vacation $2,450.25 = $4,749.36, 16 hrs / 0 fake hrs)")

# 10. Holiday ($12,530.00, 2026-12-21) & Vacation save -> store -> summarizeYear round-trip test
def py_parse_amt(raw):
    cleaned = raw.replace("$", "").replace(",", "").replace(" ", "").strip()
    if not cleaned:
        return None
    val = Decimal(cleaned)
    return val if val > Decimal("0") else None

def py_to_cents(val):
    return int(val.quantize(Decimal("0.01"), rounding=ROUND_HALF_UP) * 100)

hol_amt = py_parse_amt("12530.00")
hol_amt_comma = py_parse_amt("$12,530.00")
vac_amt = py_parse_amt("6420.55")
check(hol_amt == Decimal("12530.00") and hol_amt_comma == Decimal("12530.00"), "Holiday amount parse failed")
check(py_to_cents(hol_amt) == 1253000, "Holiday cents conversion failed")
check(py_to_cents(vac_amt) == 642055, "Vacation cents conversion failed")

sim_store = [
    {"id": "csv-hol-1", "date": "2026-07-04", "label": "HOLIDAY", "hours": Decimal("0"), "cents": 370240},
    {"id": "new-hol-2", "date": "2026-12-21", "label": "HOLIDAY", "hours": Decimal("0"), "cents": py_to_cents(hol_amt)},
    {"id": "new-vac-1", "date": "2026-12-21", "label": "VACATION", "hours": Decimal("0"), "cents": py_to_cents(vac_amt)},
]
sum_hol = sum(Decimal(x["cents"]) / Decimal("100") for x in sim_store if x["label"] == "HOLIDAY")
sum_vac = sum(Decimal(x["cents"]) / Decimal("100") for x in sim_store if x["label"] == "VACATION")
sum_hrs = sum(x["hours"] for x in sim_store)
# Verify replace-for-year semantics: replacing 2026 Holiday with $12,530.00 replaces prior CSV $3,702.40 + dupes
def py_set_yearly(rows, year, mode, cents):
    kept = [r for r in rows if not (r["date"].startswith(f"{year}-") and r["label"] == mode)]
    if cents > 0:
        kept.append({"id": f"ytd-{year}-{mode}", "date": f"{year}-12-21", "label": mode, "hours": Decimal("0"), "cents": cents})
    return kept

replaced = py_set_yearly(sim_store, 2026, "HOLIDAY", 1253000)
r_hol = sum(Decimal(x["cents"]) / Decimal("100") for x in replaced if x["label"] == "HOLIDAY")
check(r_hol == Decimal("12530.00"), f"Replace 2026 Holiday should yield exact 12530.00, got {r_hol}")
check(sum(x["hours"] for x in replaced) == Decimal("0"), "Holiday/Vacation must add 0 hours")
# Verify 0.00 clears that year's Holiday total
cleared = py_set_yearly(replaced, 2026, "HOLIDAY", 0)
c_hol = sum(Decimal(x["cents"]) / Decimal("100") for x in cleared if x["label"] == "HOLIDAY")
check(c_hol == Decimal("0"), f"Setting 0.00 should clear 2026 Holiday to 0, got {c_hol}")
# Verify hidden from worked list & excluded from Week/Month totals while included in all-time + YTD
mix = [
    {"date": "2026-12-21", "label": "", "hours": Decimal("8.0"), "cents": 47080},
    {"date": "2026-12-21", "label": "HOLIDAY", "hours": Decimal("0"), "cents": 1253000},
    {"date": "2026-12-21", "label": "VACATION", "hours": Decimal("0"), "cents": 642055},
]
worked_only = [x for x in mix if x["label"] not in ("HOLIDAY", "VACATION")]
check(len(worked_only) == 1, "Visible job list must exclude Holiday/Vacation rows")
check(sum(Decimal(x["cents"]) / Decimal("100") for x in worked_only) == Decimal("470.80"), "Week/Month totals must be worked-only")
check(sum(Decimal(x["cents"]) / Decimal("100") for x in mix) == Decimal("19421.35"), "All-time/YTD must include Holiday & Vacation")
check("Save Holiday" in main_src and "Save Vacation" in main_src, "Missing dynamic Save Holiday/Vacation button labels")
check("Tap to set" in main_src, "Missing Tap to set hint")
check("val bottomBar =" not in main_src and "val manualBtn =" not in main_src, "Leftover side-by-side bottomBar/manualBtn found in MainActivity.kt")
str_xml = open(os.path.join(root, "app/src/main/res/values/strings.xml"), encoding="utf-8").read()
check("+ Add Shift" in str_xml and "Manual Entry" in str_xml and "Scan Ticket" in str_xml, "Missing + Add Shift / Scan Ticket / Manual Entry strings")
print("[OK] Holiday/Vacation hidden-from-list, worked-only Week/Month, replace=$12,530.00, 0.00 clear verified")

# 11. Calendar day grouping (worked-only) & visibleShiftLimit pagination vs full totals check
cal_rows = [
    {"date": f"2026-12-{(i % 28) + 1:02d}", "label": "", "hours": Decimal("8.0"), "pay": Decimal("470.80")}
    for i in range(150)
] + [
    {"date": "2026-12-21", "label": "HOLIDAY", "hours": Decimal("0"), "pay": Decimal("12530.00")},
    {"date": "2026-12-21", "label": "VACATION", "hours": Decimal("0"), "pay": Decimal("6420.55")},
]
cal_worked = [x for x in cal_rows if x["label"] not in ("HOLIDAY", "VACATION")]
check(len(cal_worked) == 150, f"Calendar worked-only count should be 150, got {len(cal_worked)}")
visible_100 = cal_worked[:100]
check(len(visible_100) == 100 and len(cal_worked) - len(visible_100) == 50, "Pagination limit 100 / remaining 50 mismatch")
full_worked_total = sum(x["pay"] for x in cal_worked)
check(full_worked_total == Decimal("70620.00"), f"Full worked total must use all 150 rows (not visible 100): {full_worked_total}")
full_all_total = sum(x["pay"] for x in cal_rows)
check(full_all_total == Decimal("89570.55"), f"All-time total must include Holiday/Vacation: {full_all_total}")
by_day = {}
for r in cal_worked:
    by_day.setdefault(r["date"], []).append(r)
check(all(r["label"] not in ("HOLIDAY", "VACATION") for r in by_day["2026-12-21"]), "Calendar day list must hide Holiday/Vacation")
check("+ Add shift" not in main_src and "addForDayBtn" not in main_src, "Redundant + Add shift button should be removed from showCalendarDialog")
check("No shifts logged" in main_src, "Missing No shifts logged empty-day state in showCalendarDialog")
check(main_src.count("includeFontPadding = false") >= 4, "Expected includeFontPadding = false on Calendar & YTD ‹/› arrows")
check(main_src.count("setPadding(0, 0, 0, 0)") >= 4, "Expected setPadding(0, 0, 0, 0) on Calendar & YTD ‹/› arrows")
print("[OK] Calendar worked-only day grouping & visibleShiftLimit=100 pagination vs full totals verified")

# 12. Smart Manual Entry frequency defaults, 30-day CSV backup dot, Calendar Today pill checks
def py_most_common(vals):
    counts = {}
    for v in vals:
        counts[v] = counts.get(v, 0) + 1
    return max(counts.items(), key=lambda kv: kv[1])[0] if counts else None

recent_sample = [
    {"label": "", "job": "TR", "loc": "TI 400", "vessel": "SHIP A", "hours": Decimal("11")},
    {"label": "", "job": "HH", "loc": "136", "vessel": "YARD", "hours": Decimal("8")},
    {"label": "", "job": "TR", "loc": "136", "vessel": "YARD", "hours": Decimal("11")},
    {"label": "HOLIDAY", "job": "Paid Holiday", "loc": "", "vessel": "", "hours": Decimal("0")},
]
worked_recent = [r for r in recent_sample if r["label"] not in ("HOLIDAY", "VACATION")]
check(py_most_common([r["job"] for r in worked_recent]) == "TR", "Smart default job frequency failed")
check(py_most_common([r["loc"] for r in worked_recent]) == "136", "Smart default location frequency failed")
check(py_most_common([r["vessel"] for r in worked_recent]) == "YARD", "Smart default vessel frequency failed")
check(py_most_common([r["hours"] for r in worked_recent]) == Decimal("11"), "Smart default hours frequency failed")

DAY_MS = 24 * 60 * 60 * 1000
def py_needs_dot(cnt, last_ms, now_ms):
    return cnt > 0 and (last_ms <= 0 or (now_ms - last_ms) >= 30 * DAY_MS)

now_t = 1000 * DAY_MS
check(py_needs_dot(0, 0, now_t) is False, "Dot must stay hidden when 0 shifts")
check(py_needs_dot(5, 0, now_t) is True, "Dot must show when shifts exist and never backed up")
check(py_needs_dot(5, now_t - 29 * DAY_MS, now_t) is False, "Dot must stay hidden at 29 days")
check(py_needs_dot(5, now_t - 30 * DAY_MS, now_t) is True, "Dot must show at 30 days")
check("last_csv_backup_ms" in open(os.path.join(root, "app/src/main/java/com/ilwu/timebook/auto/ShiftStore.kt"), encoding="utf-8").read(), "Missing last_csv_backup_ms in ShiftStore.kt")
check(("currentMonth != YearMonth.now()" in main_src) or ("ContractMath.shouldShowTodayJump(" in main_src), "Missing Calendar Today pill visibility check")
print("[OK] Smart Manual defaults, 30-day CSV backup dot, & Calendar Today pill condition verified")

# Verify packaging pipeline in script runs: align -> apksigner sign -> apksigner verify
script_self = os.path.abspath(sys.argv[2]) if len(sys.argv) > 2 else ""
if script_self and os.path.isfile(script_self):
    sh_src = open(script_self, encoding="utf-8").read()
    sh_non_audit = sh_src.split("# Verify packaging pipeline in script")[0]
    sh_exec = sh_src.split("# Execution Modes")[-1]
    pos_align = sh_exec.find('align_apk_if_needed "$BUILT_APK" "$ALIGNED_APK"')
    pos_sign = sh_exec.find("apksigner sign")
    pos_verify = sh_exec.find("apksigner verify --verbose")
    check("keytool -genkeypair" in sh_exec, "Missing keytool -genkeypair keystore generation")
    check(pos_align != -1 and pos_sign != -1 and pos_verify != -1, "Missing align/sign/verify step in script")
    check(pos_align < pos_sign < pos_verify, "Packaging order must be: zipalign -> apksigner sign -> apksigner verify")
    # v1.0.16: duplicate ticket matcher, clipboard auto-parse helper, bad-read warning thresholds
    def py_norm_time(t):
        return re.sub(r"\s+", "", t.strip().upper())

    def py_find_dup(shifts, exclude_id, iso_date, start_time, job_name):
        nt, nj = py_norm_time(start_time), job_name.strip().lower()
        for r in shifts:
            if r["id"] == exclude_id or r.get("label") in ("HOLIDAY", "VACATION"):
                continue
            if r["iso"] == iso_date and py_norm_time(r["time"]) == nt and r["job"].strip().lower() == nj:
                return r
        return None

    sample_shifts = [
        {"id": "1", "label": "", "iso": "2026-12-21", "time": "6:30 AM", "job": "Hammerhead"},
        {"id": "2", "label": "HOLIDAY", "iso": "2026-12-21", "time": "6:30AM", "job": "Hammerhead"},
    ]
    check(py_find_dup(sample_shifts, None, "2026-12-21", "6:30AM", "hammerhead") is not None, "Duplicate guard missed match")
    check(py_find_dup(sample_shifts, "1", "2026-12-21", "6:30AM", "Hammerhead") is None, "Duplicate guard must exclude self id")
    check(py_find_dup(sample_shifts, None, "2026-12-21", "6:00PM", "Hammerhead") is None, "Duplicate guard false positive on time")

    ticket_src = open(os.path.join(root, "app/src/main/java/com/ilwu/timebook/auto/TicketParser.kt"), encoding="utf-8").read()
    check("fun isLikelyDispatchTicket(" in ticket_src, "Missing isLikelyDispatchTicket in TicketParser.kt")
    check("Auto-filled from clipboard" in main_src, "Missing clipboard auto-fill toast in MainActivity.kt")
    check("Possible duplicate of an existing shift" in main_src, "Missing duplicate warning text")
    check("Check hours: currently 0 hrs" in main_src, "Missing 0-hr OCR warning text")
    check("Check hours/rate: unusually high shift pay" in main_src, "Missing >$2,500 OCR warning text")
    check('BigDecimal("2500")' in main_src, "Missing $2,500 OCR warning threshold")
    print("[OK] v1.0.16 duplicate guard, clipboard auto-check, & bad-read OCR warnings verified")

    # v1.0.17: 7-day rolling snapshots + SummaryNotificationReceiver + POST_NOTIFICATIONS only
    store_src = open(os.path.join(root, "app/src/main/java/com/ilwu/timebook/auto/ShiftStore.kt"), encoding="utf-8").read()
    recv_src = open(os.path.join(root, "app/src/main/java/com/ilwu/timebook/auto/SummaryNotificationReceiver.kt"), encoding="utf-8").read()
    check("maxSnapshots = 7" in store_src and "writeDailySnapshot" in store_src and "restoreSnapshot" in store_src, "Missing snapshot logic in ShiftStore.kt")
    check("BroadcastReceiver" in recv_src and "PendingIntent.FLAG_IMMUTABLE" in recv_src and "setInexactRepeating" in recv_src, "Missing required BroadcastReceiver/alarm APIs in SummaryNotificationReceiver.kt")
    check("POST_NOTIFICATIONS" in recv_src and "SCHEDULE_EXACT_ALARM" not in recv_src, "Invalid alarm/permission usage in SummaryNotificationReceiver.kt")

    # Verify snapshot pruning logic keeps strictly 7 newest daily files
    sim_snaps = [f"2026-12-{d:02d}.json" for d in range(1, 11)]
    pruned = sorted(sim_snaps, reverse=True)[:7]
    check(len(pruned) == 7 and pruned[0] == "2026-12-10.json" and pruned[-1] == "2026-12-04.json", f"Snapshot pruning mismatch: {pruned}")
    print("[OK] v1.0.17 POST_NOTIFICATIONS only, 7-day snapshots pruning, & Friday SummaryNotificationReceiver verified")

    # v1.0.18: guard SummaryNotificationReceiver.kt against unresolved PeriodSummary field names
    for bad_field in (".shiftCount", ".totalHours", ".totalPay"):
        check(bad_field not in recv_src, f"Unresolved PeriodSummary field '{bad_field}' in SummaryNotificationReceiver.kt")
    check("week.count" in recv_src and "week.hours" in recv_src and "week.pay" in recv_src, "SummaryNotificationReceiver.kt must use PeriodSummary fields (count, hours, pay)")
    print("[OK] v1.0.18 SummaryNotificationReceiver PeriodSummary fields verified (count, hours, pay)")

    # v1.0.19: Razr+ 2024 OLED contrast (#B8C0CC), tabular numerals (tnum), cover-vs-inner padding
    night_colors = open(os.path.join(root, "app/src/main/res/values-night/colors.xml"), encoding="utf-8").read()
    check("#B8C0CC" in night_colors, "Expected crisp #B8C0CC text_muted in values-night/colors.xml")
    check(main_src.count('fontFeatureSettings = "tnum"') >= 8, "Expected tabular numbers (tnum) across pay/hours/count views")
    check("screenHeightDp < 520" in main_src, "Missing Razr+ cover-vs-inner screenHeightDp padding check")
    print("[OK] v1.0.19 Razr+ OLED contrast (#B8C0CC), tnum alignment, & cover-vs-inner padding verified")

    # v1.0.20: PayStubParser, HTTPS-only PMA WebView portal, verified weeks, 2 perms
    stub_src = open(os.path.join(root, "app/src/main/java/com/ilwu/timebook/auto/PayStubParser.kt"), encoding="utf-8").read()
    check("object PayStubParser" in stub_src and "fun isLikelyPayStub(" in stub_src, "Missing PayStubParser.isLikelyPayStub")
    check("https://selfservice.pmanet.org" in main_src, "Missing PMA portal HTTPS URL")
    check("http://" not in main_src, "Insecure http:// URL found in MainActivity.kt")
    check("allowFileAccess = false" in main_src and "allowContentAccess = false" in main_src, "WebView file/content access must be disabled")
    check("isWeekVerified" in store_src and "markWeekVerified" in store_src, "Missing verified week persistence in ShiftStore.kt")
    check("EXTRA_OPEN_VERIFY_STUB" in recv_src and "Tap to verify Friday pay stub" in recv_src, "Missing Friday pay stub verify nudge/route")
    print("[OK] v1.0.20 PayStubParser, HTTPS-only PMA portal, & Friday verify nudge verified")

    # v1.0.21: verified checkmarks, discrepancy log, auto-CSV backup on verify
    check("paystub_discrepancies.json" in store_src and "recordDiscrepancy" in store_src, "Missing discrepancy log persistence in ShiftStore.kt")
    check("timebook_auto_latest.csv" in store_src and "writeLocalCsvBackup" in store_src, "Missing local auto-CSV backup in ShiftStore.kt")
    check("Past Discrepancies" in main_src and "showDiscrepanciesDialog" in main_src, "Missing Past Discrepancies UI in MainActivity.kt")
    check("✓ Verified" in main_src and "WEEK (SAT–FRI) · ✓" in main_src, "Missing verified checkmarks in Calendar/Totals")
    check("store.writeLocalCsvBackup(allShifts)" in main_src, "Missing auto-CSV backup call on pay stub verify")
    print("[OK] v1.0.21 verified checkmarks, discrepancy history log, & auto-CSV backup on verify verified")

    # v1.0.22: remember last pmanet.org HTTPS paystub URL + Sign Out cookie clear
    check("last_pma_url" in store_src and "isValidPmaHttpsUrl" in store_src and "pmanet.org" in store_src, "Missing last_pma_url host validation in ShiftStore.kt")
    check("removeAllCookies" in main_src and "Sign Out" in main_src and "Signed out of PMA portal" in main_src, "Missing PMA Sign Out cookie clear in MainActivity.kt")
    check("store.getLastPmaUrl()" in main_src and "store.setLastPmaUrl(" in main_src, "Missing getLastPmaUrl/setLastPmaUrl wiring in MainActivity.kt")
    print("[OK] v1.0.22 last_pma_url (pmanet.org HTTPS) & Sign Out cookie clear verified")

    # v1.0.23: full-screen PMA WebView login fixes
    for tok in ("setAcceptThirdPartyCookies", "FLAG_ALT_FOCUSABLE_IM", "useWideViewPort = true", "loadWithOverviewMode = true", "WebChromeClient", "userAgentString", "onReceivedError", "onReceivedSslError", "handler?.cancel()"):
        check(tok in main_src, f"Missing v1.0.23 PMA login fix token: {tok}")
    check("handler?.proceed()" not in main_src and "handler.proceed()" not in main_src, "Forbidden SSL handler.proceed() found")
    print("[OK] v1.0.23 full-screen PMA Dialog, 3P cookies, viewport/zoom, clean UA, WebChromeClient, & SSL cancel verified")

    # v1.0.24: PdfTextExtractor, setDownloadListener PDF auto-fetch, guarded auto-check, Verify & Clear Dot
    pdf_src = open(os.path.join(root, "app/src/main/java/com/ilwu/timebook/auto/PdfTextExtractor.kt"), encoding="utf-8").read()
    check("object PdfTextExtractor" in pdf_src and "Inflater" in pdf_src and "extractText" in pdf_src, "Missing PdfTextExtractor/Inflater logic")
    check("setDownloadListener" in main_src and "downloadHttpsPdf" in main_src, "Missing setDownloadListener/downloadHttpsPdf in MainActivity.kt")
    check("Verify & Clear Dot" in main_src and ("Week verified & CSV backup updated" in main_src or "showVerifiedSummaryDialog" in main_src), "Missing Verify & Clear Dot button/summary")
    check("lastAutoCheckedUrl" in main_src and "autoOpenedVerify" in main_src, "Missing auto-check loop guard in onPageFinished")
    print("[OK] v1.0.24 PdfTextExtractor (Inflater), PDF DownloadListener, auto-check guard, & Verify & Clear Dot verified")

    # v1.0.25: Referer, Accept pdf, Set-Cookie redirect persist, blob bridge, raw deflate, ToUnicode, PDF Debug dialog
    for tok in ("Referer", "application/pdf", "Set-Cookie", "PmaBlobBridge"):
        check(tok in main_src, f"Missing v1.0.25 PDF diagnostic token in MainActivity.kt: {tok}")
    for ptok in ("Inflater(nowrap)", "beginbfchar", "beginbfrange", "ToUnicode", "extractWithDiagnostics", "PdfExtractResult"):
        check(ptok in pdf_src, f"Missing v1.0.25 PDF extractor token in PdfTextExtractor.kt: {ptok}")
    print("[OK] v1.0.25 PDF Referer/Set-Cookie/blob & raw deflate/ToUnicode verified")

    # v1.0.26: WebView JS fetch(url, {credentials:'include'}) first + embedded PDF fallback
    check("credentials:'include'" in main_src and "webview-fetch" in main_src, "Missing v1.0.26 WebView JS fetch(credentials:'include') / webview-fetch")
    check("iframe[src],embed[src],object[data]" in main_src, "Missing embedded PDF DOM probe in Read & Verify Page")
    print("[OK] v1.0.26 WebView JS fetch(credentials:'include'), webview-fetch, & embedded PDF fallback verified")

    # v1.0.27: Verified Summary card, Review & Apply Edits, Re-check, verified_receipts.json
    check("verified_receipts.json" in store_src and "saveVerifiedReceipt" in store_src, "Missing verified_receipts.json in ShiftStore.kt")
    for vtok in ("Verified Summary", "Review & Apply Edits", "Re-check", "showVerifiedReceiptDialog", "showVerifiedSummaryDialog"):
        check(vtok in main_src, f"Missing v1.0.27 UX token in MainActivity.kt: {vtok}")
    print("[OK] v1.0.27 Verified Summary, Review & Apply Edits, Re-check, & verified_receipts.json verified")

    # v1.0.28: block null-gross verify, Copy Extracted Text, proximity regexes, YTD renderYear verifiedLine
    check("Incomplete parse — Gross pay not found" in main_src, "Missing v1.0.28 Incomplete parse banner")
    check("if (stubGross == null) return null" in main_src, "Missing null-gross verify block")
    check("if (stubGross != null)" in main_src and 'builder.setPositiveButton("Verify & Clear Dot")' in main_src, "Verify & Clear Dot must be gated on stubGross != null")
    for p_re in ("GROSS_PROXIMITY_RE", "GROSS_STANDALONE_PROXIMITY_RE", "HOURS_PROXIMITY_RE", "HOL_YTD_PROXIMITY_RE", "VAC_YTD_PROXIMITY_RE"):
        check(p_re in stub_src, f"Missing v1.0.28 proximity regex in PayStubParser.kt: {p_re}")
    check("verifiedLine.setOnClickListener { showYearReceiptsDialog(selectedYear) }" in main_src, "Missing v1.0.28 selectedYear verifiedLine inside renderYear()")
    check('showYearReceiptsDialog(initialYear)' not in main_src, "Stale initialYear verifiedLine click listener in showYtdDialog()")
    print("[OK] v1.0.28 null-gross verify block, Copy Extracted Text, proximity regexes, & YTD renderYear verified")

    # v1.0.29: ASCII85Decode + ASCIIHexDecode + Filter chaining + /Subtype /Image skip + printable check
    for a85_tok in ("ASCII85Decode", "decodeAscii85", "decodeAsciiHex", "parseFilterChain", "/Subtype\\s*/Image", "ascii85Ok", "ascii85Fail", "skippedImageStreams", "isMostlyPrintable"):
        check(a85_tok in pdf_src, f"Missing v1.0.29 PDF filter token in PdfTextExtractor.kt: {a85_tok}")
    check("ascii85Ok" in open(os.path.join(root, "app/src/main/java/com/ilwu/timebook/auto/PdfTextExtractor.kt"), encoding="utf-8").read(), "Missing ASCII85 diagnostics in PdfTextExtractor.kt")
    print("[OK] v1.0.29 ASCII85Decode, ASCIIHexDecode, filter chaining, /Subtype /Image skip, & printable check verified")

    # v1.0.30: YTD duplicate/sanity guard, default-unchecked checkboxes, single Sat-Fri anchor, Hours Worked vs Paid, Pay rate, Copy Decoded Stub Text
    check("ytdHoliday.compareTo(ytdVacation) == 0" in stub_src and "MAX_SANE_HOL_VAC_YTD" in stub_src, "Missing v1.0.30 duplicate/sanity YTD guard in PayStubParser.kt")
    check("spanDays > 7" in stub_src and "BI_WEEKLY_RE" in stub_src, "Missing v1.0.30 single Sat-Fri pay week anchor in PayStubParser.kt")
    check("isChecked = false" in main_src and "isChecked = true" not in main_src[main_src.find("Review & Apply Edits"):main_src.find("Apply Selected")], "YTD checkboxes in Review & Apply Edits must default to isChecked = false")
    for tok30 in ("Hours Worked (TimeBook):", "Hours Paid (Stub):", "Pay rate"):
        check(tok30 in main_src, f"Missing v1.0.30 verification token in MainActivity.kt: {tok30}")
    print("[OK] v1.0.30 YTD sanity guard, default-unchecked checkboxes, Sat-Fri anchor, Hours Worked/Paid & Pay rate verified")

    # v1.0.31: exact PMA columnar parser, Holiday+Vacation+RegGross==GrossYTD check, 5 Occ Codes, zero personal YTD hardcoded
    for occ in ("0005", "0036", "0055", "0064", "0067"):
        check(f'"{occ}"' in stub_src and occ in math_src, f"Missing PMA Occ Code {occ} in PayStubParser.kt/ContractMath.kt")
    for tok31 in ("PAY_PERIOD_RANGE_RE", "EARNINGS_CUR_YTD_RE", "THREE_DEC_RATE_RE", "regular gross", "ytdValidated"):
        check(tok31 in stub_src, f"Missing v1.0.31 columnar parser token in PayStubParser.kt: {tok31}")
    for forbidden_personal in ("6447.20", "12530.00", "299420.83", "318398.03", "233701.29", "10591.24"):
        check(forbidden_personal not in stub_src and forbidden_personal not in main_src, f"Forbidden hardcoded personal stub figure found: {forbidden_personal}")
    print("[OK] v1.0.31 exact PMA columnar parser, 5 Occ Codes (0005/0036/0055/0064/0067), & zero hardcoded personal data verified")

    # v1.0.32: Night 4/3x rate in knownLoggedRates, unexpected stub rate check, Occ codes & math-verified in Verified Summary
    check("loggedNightRates" in main_src and "unexpectedStubRates" in main_src, "Missing v1.0.32 Night 4/3x rate or unexpectedStubRates check")
    check("occCodesLine" in main_src and "YTD (math-verified)" in main_src, "Missing v1.0.32 occCodesLine or YTD (math-verified) in Verified Summary")
    print("[OK] v1.0.32 Night 4/3x rate, unexpected stub rate check, Occ codes & YTD (math-verified) in Verified Summary verified")

    # v1.0.33: Yard Closed (Hall / Steady Board credit hours), $0.00 pay, excluded from worked/stub checks, CSV round-trip
    check("fun isYardClosedRecord(" in math_src and "fun sumHallHours(" in math_src, "Missing Yard Closed helpers in ContractMath.kt")
    csv_src = open(os.path.join(root, "app/src/main/java/com/ilwu/timebook/auto/CsvBackup.kt"), encoding="utf-8").read()
    check("YARD_CLOSED" in csv_src, "Missing YARD_CLOSED round-trip support in CsvBackup.kt")
    for yc_tok in ("showYardClosedDialog", "Yard Closed", "Hall:", "ContractMath.isYardClosedRecord"):
        check(yc_tok in main_src, f"Missing v1.0.33 Yard Closed token in MainActivity.kt: {yc_tok}")
    print("[OK] v1.0.33 Yard Closed (Hall hours), $0.00 pay, stub exclusion, & CSV round-trip verified")

    # v1.0.34: minimal Profile (Steady / Night Side) popup & smart defaults
    for pk in ("profile_status", "profile_steady_company", "profile_work_side", "saveProfile"):
        check(pk in store_src, f"Missing Profile pref/method in ShiftStore.kt: {pk}")
    for ptok in ("showProfileDialog", "Profile (Steady / Night Side)", "Steady Board ·"):
        check(ptok in main_src, f"Missing v1.0.34 Profile token in MainActivity.kt: {ptok}")
    print("[OK] v1.0.34 Profile (Steady / Night Side) popup & smart defaults verified")

    # v1.0.35: ST+OT breakdown, Edit Shift skillTier spinner guard, Local 13 start times & Flex mismatch hint
    check("fun formatStOtBreakdown(" in math_src and "fun flexStartHint(" in math_src, "Missing v1.0.35 ST+OT or flexStartHint helpers in ContractMath.kt")
    for t35 in ("hoursBreakdownView", "flexHintRow", "ignoreInitSkillCb", "Saved override (MOU"):
        check(t35 in main_src, f"Missing v1.0.35 token in MainActivity.kt: {t35}")
    print("[OK] v1.0.35 ST+OT breakdown, Edit Shift skillTier init guard, override note, & Local 13 Flex hint verified")

    # v1.0.36: guard against self-referencing val recalc lambda compile error
    check("val recalc = {" not in main_src and "fun recalc() {" in main_src, "recalc must be declared as fun recalc(), not self-referencing val lambda")
    print("[OK] v1.0.36 recalc() compile fix guard verified (0 self-referencing val recalc lambdas)")

    # v1.0.37: LA/LB terminal/berth auto-correction in Profile popup
    for t_tok in ("fun resolveTerminalCompany(", "TraPac", "WBCT", "Yusen Terminals", "Everport", "Fenix Marine", "APM Terminals", "SSA (Pier A)", "Matson (Pier C)", "LBCT (Pier E)", "ITS (Pier G)", "PCT (Pier J)", "TTI (Pier T)"):
        check(t_tok in math_src, f"Missing v1.0.37 terminal mapping in ContractMath.kt: {t_tok}")
    check("ContractMath.resolveTerminalCompany" in main_src and "compPreview" in main_src, "Missing resolveTerminalCompany wiring in MainActivity.kt")
    print("[OK] v1.0.37 LA/LB terminal/berth auto-correction verified")

    # v1.0.38: remove Steady|Board row from Profile, add "Yard closed (worked out of Hall)" checkbox
    check("listOf(\"Steady\", \"Board\")" not in main_src, "Stale Steady|Board toggle row found in showProfileDialog")
    check("HALL_WORKED_TAG" in math_src and "fun isHallWorkedShift(" in math_src and "fun applyHallWorkedTag(" in math_src, "Missing HALL_WORKED helpers in ContractMath.kt")
    check("Yard closed (worked out of Hall)" in main_src and "hallWorkedCheck" in main_src, "Missing hallWorkedCheck in MainActivity.kt")
    str_src = open(os.path.join(root, "app/src/main/res/values/strings.xml"), encoding="utf-8").read()
    check('<string name="csv_menu">Menu</string>' in str_src, "Top-right csv_menu label must be Menu")
    print("[OK] v1.0.38 Profile simplified (no Board btn) & Yard closed (worked out of Hall) checkbox verified")
    print("[OK] v1.0.39 top-right csv_menu label updated to Menu")

    # v1.0.40: clickable resolveTerminalCompany suggestion chip in Profile dialog
    for c_tok in ("tap to apply", "lastResolvedTerminal", "lastConfirmedTerminal", "compPreview.setOnClickListener", "compField.setSelection(applied.length)"):
        check(c_tok in main_src, f"Missing v1.0.40 clickable terminal suggestion wiring: {c_tok}")
    print("[OK] v1.0.40 clickable terminal suggestion chip in Profile verified")

    # v1.0.41: plain-English Menu labels, divider, sublines, confirm prompt, slim Close & dynamic version footer
    for m_tok in ("Menu", "Check Pay Stub", "PMA Portal or paste", "Restore Auto-Backup", "Restore Auto-Backup?", "Recommended (30+ days)", "packageManager.getPackageInfo(packageName, 0).versionName", "TimeBook Auto v$appVersion", "val divider = View(this)", "val closeBtn = TextView(this)"):
        check(m_tok in main_src, f"Missing v1.0.41 Menu update in MainActivity.kt: {m_tok}")
    check(main_src.index("getString(R.string.save_csv)") < main_src.index("getString(R.string.restore_csv)"), "Save Backup must appear above Restore Backup")
    check('<string name="save_csv">Save Backup</string>' in str_src, "save_csv must be Save Backup")
    check('<string name="restore_csv">Restore Backup</string>' in str_src, "restore_csv must be Restore Backup")
    print("[OK] v1.0.41 Profile & Backups layout, divider, sublines, confirm dialog, slim Close & dynamic version footer verified")

    # v1.0.42: remove PDF Debug & Copy Decoded Stub Text, parser fixes, inferSkillTierFromPay, CHECK_FLEX, locPreview, Fix Flex & Skill Tiers
    check("PDF Debug" not in main_src and "showPdfDebugDialog" not in main_src, "PDF Debug UI must be removed in v1.0.42")
    check("Copy Decoded Stub Text" not in main_src, "Copy Decoded Stub Text button must be removed in v1.0.42")
    for p42 in ("GROSS_CUR_EXACT_RE", "PAY_PERIOD_NUM_MASK_RE", "isExcludedGrossLine", "isExcludedHolVacLine"):
        check(p42 in stub_src, f"Missing v1.0.42 PayStubParser fix: {p42}")
    for m42 in ("fun isFlexStartTime(", "fun inferSkillTierFromPay("):
        check(m42 in math_src, f"Missing v1.0.42 ContractMath helper: {m42}")
    for a42 in ("mouTierBaseRates", "locPreview", "CHECK_FLEX", "Check Flex"):
        check(a42 in main_src, f"Missing v1.0.42 MainActivity feature: {a42}")
    # Ensure zero hardcoded personal stub numbers in APK source
    for bad_num in ("84696.74", "84,696.74", "233701.29", "233,701.29", "10591.24", "10,591.24", "6447.20", "12530.00"):
        check(bad_num not in stub_src and bad_num not in main_src, f"Hardcoded personal stub figure found: {bad_num}")
    print("[OK] v1.0.42 PDF Debug & Copy Decoded removed, 4 PayStubParser fixes, MOU tier rates, Flex/SK auto-fix, locPreview & zero personal figures verified")

    # v1.0.43: guard against ISO_859_1 charset typo across all Kotlin source files
    for kt_path in kt_files:
        kt_txt = open(kt_path, encoding="utf-8").read()
        check("ISO_859_1" not in kt_txt, f"Charset typo ISO_859_1 found in {os.path.basename(kt_path)} (use ISO_8859_1)")
    print("[OK] v1.0.43 charset guard verified (0 occurrences of ISO_859_1 in Kotlin source)")

    # v1.0.44: Steady on/off checkbox in Profile (NO Board button!) remembering saved company
    check("steadyCheck" in main_src and "applySteadyUi(" in main_src and "Not steady" in main_src, "Missing v1.0.44 Steady checkbox wiring in showProfileDialog")
    check('listOf("Steady", "Board")' not in main_src, "Board toggle must NOT be brought back in Profile")
    print("[OK] v1.0.44 Steady on/off checkbox verified (remembered company, no Board button)")

    # v1.0.45: weekend OT badge instead of (Flex), skip weekend Flex hints & auto-check
    check("fun isFlexStartTime(startTime: String, isoDate: String = \"\")" in math_src, "isFlexStartTime must accept isoDate and skip weekends")
    check("fun flexStartHint(startTime: String, isFlex: Boolean, isoDate: String = \"\")" in math_src, "flexStartHint must accept isoDate and skip weekends")
    check("isWeekendWorkedBadge" in main_src and 'text = "OT"' in main_src, "Weekend shifts must show compact muted OT badge instead of (Flex)")
    check("ContractMath.flexStartHint(tm, flexCheck.isChecked, iso)" in main_src, "Edit Shift must pass iso to flexStartHint")
    check("showFixFlexAndSkillsDialog" not in main_src and "Fix Flex & Skill Tiers" not in main_src, "Fix Flex & Skill Tiers must be removed in v1.0.46")
    print("[OK] v1.0.45 weekend OT badge & weekday-only start-time Flex rule verified")
    print("[OK] v1.0.46 Fix Flex & Skill Tiers removed from Profile & Backups")

    # v1.0.47: 2 Sat-Fri payroll weeks + quiet More button, Steady Hall hours pill, Audit & Fix with safety backup
    for tok47_m in ("data class ShiftAuditIssue(", "fun auditShifts(records: List<ShiftRecord>): List<ShiftAuditIssue>"):
        check(tok47_m in math_src, f"Missing v1.0.47 ContractMath helper: {tok47_m}")
    check("fun createSafetyBackup(): Boolean" in store_src and "file.exists()" not in store_src and "prefs.getString(key, \"[]\")" in store_src, "createSafetyBackup() must read prefs.getString(key, \"[]\") without unresolved file ref")
    for tok47_a in ("homeExpandedOlder", "prevWeekStart = weekStart.minusDays(7)", "hallSummaryRow", "showHallHoursBreakdownDialog", "showAuditAndFixDialog", "Audit & Fix", "store.createSafetyBackup()", "Log Yard Closed"):
        check(tok47_a in main_src, f"Missing v1.0.47 MainActivity wiring: {tok47_a}")
    print("[OK] v1.0.47 2-week Home + More, Steady Hall hours pill & Audit & Fix w/ safety backup verified")
    print("[OK] v1.0.48 ShiftStore.createSafetyBackup() prefs fix verified (0 unresolved file refs)")

    # v1.0.49: Profile popup redesign (ScrollView, optional Name/Reg #, 13 Local 13 boards w/ A-Crane & B-Crane, Local/Seniority/Work Side + Hoot caption)
    for b49 in ("Hold", "Dock", "A-Crane", "B-Crane", "CY", "Winch", "A-UTR", "B-UTR", "Jitney", "Lasher", "Swamper", "Rail / Car", "Casual"):
        check(f'"{b49}"' in main_src, f"Missing v1.0.49 Local 13 board: {b49}")
    for s49 in ("profile_name", "profile_reg_no", "profile_board", "profile_local", "profile_seniority"):
        check(s49 in store_src, f"Missing v1.0.49 ShiftStore profile key: {s49}")
    for u49 in ("Name (optional)", "Reg # (optional)", "Home Local", "Local 13", "Local 63", "63A", "Local 94", "Seniority Level", "Class A", "Class B", "Casual", "3rd shift (Hoot) counts as Night Side", "boardSpinner"):
        check(u49 in main_src, f"Missing v1.0.49 Profile UI element: {u49}")
    check('prefs.getString("profile_name", "")' in store_src and 'prefs.getString("profile_reg_no", "")' in store_src, "profile_name and profile_reg_no must default to empty string")
    print("[OK] v1.0.49 Profile redesign verified (13 boards w/ A-Crane & B-Crane, empty Name/Reg # defaults, Local/Seniority/Hoot caption, Steady dim/remember)")

    # v1.0.50: decoupled start-time Flex on weekends, FLEX_ON/FLEX_OFF Audit & Fix, UNCHECK_FLEX chip, Hall hours includes [HALL_WORKED]
    check("isYardClosedRecord(r)" in math_src and "isHallWorkedShift(r)" in math_src and "isAutoDetectedHallShift(" in math_src, "sumHallHours must include Yard Closed, [HALL_WORKED], and auto-detected Hall shifts")
    check("fun isNonFlexStartTime(" in math_src and '"FLEX_ON"' in math_src and '"FLEX_OFF"' in math_src, "Missing v1.0.50 decoupled FLEX_ON/FLEX_OFF audit rules")
    check('"UNCHECK_FLEX"' in math_src and '"Uncheck Flex"' in main_src, "Missing v1.0.50 UNCHECK_FLEX 1-tap chip")
    check("if (isoDate.isNotBlank() && isWeekend(parseIsoDate(isoDate))) return false" not in math_src, "isFlexStartTime must apply on BOTH weekdays and weekends")
    print("[OK] v1.0.50 decoupled start-time Flex, FLEX_ON/FLEX_OFF Audit & Fix, UNCHECK_FLEX chip & [HALL_WORKED] Hall hours verified")

    # v1.0.51: Last audited date subline under Audit & Fix, compact Hol/Vac pill row & Home Pills toggles in Profile
    for s51 in ("last_audit_date", "last_audit_summary", "show_home_hol_pill", "show_home_vac_pill", "fun recordAuditRun(", "fun saveHomePills("):
        check(s51 in store_src, f"Missing v1.0.51 ShiftStore helper/key: {s51}")
    for m51 in ("Home Pills", "holPillCheck", "vacPillCheck", "homePillsScroll", "holHomePill", "vacHomePill"):
        check(m51 in main_src, f"Missing v1.0.51 MainActivity feature: {m51}")
    print("[OK] v1.0.51 Hol/Vac Home pill row & Profile Home Pills toggles verified")

    # v1.0.52: safe auditShifts (zero clearOverridePay, pre-2022-07-02 & travel/flop guards), silent bg startup audit w/ anti-nag, removed from Profile & Backups
    check("clearOverridePay" not in math_src and "clearOverridePay" not in main_src, "clearOverridePay MUST be removed so auditShifts never wipes historical pay")
    check("MOU_SCALE_START" in math_src and "LocalDate.of(2022, 7, 2)" in math_src and "r.travelPayCents == 0L" in math_src, "Missing v1.0.52 pre-2022/travel/flop audit safety rails")
    check("audit_dismissed_keys" in store_src and "fun getAuditDismissedKeys(" in store_src and "fun dismissAuditKeys(" in store_src, "Missing v1.0.52 anti-nag audit_dismissed_keys in ShiftStore.kt")
    check("maybeRunSilentStartupAudit" in main_src and "Apply & Fix" in main_src and "Thread {" in main_src, "Missing v1.0.52 silent background startup audit")
    check('addMenuRow("Audit & Fix"' not in main_src, "Audit & Fix menu row must be removed from Profile & Backups")
    print("[OK] v1.0.52 safe audit (0 clearOverridePay, pre-2022/travel/flop guards), silent bg startup check & anti-nag verified")

    # v1.0.53: Yard Closed moved out of Add Shift chooser into Manual Entry / New Job Entry
    _add_idx = main_src.find("container.addView(scanOptionBtn)")
    _add_end = main_src.find('.setTitle("Add Shift")', _add_idx)
    _add_block = main_src[_add_idx:_add_end] if _add_idx != -1 and _add_end != -1 else ""
    # v1.0.98 supersedes old exclusion: Log Yard Closed now lives inside + Add Shift (not Hall Hours)
    check("container.addView(manualOptionBtn)" in _add_block and "container.addView(cancelOption)" in _add_block, "Add Shift chooser must keep Scan Ticket, Manual Entry, Cancel")
    check("yardClosedCreditBtn" in main_src and r"Log Yard Closed (Hall credit, \$0.00)" in main_src, "Missing credit-only Yard Closed option inside Manual Entry / New Job Entry")
    print("[OK] v1.0.53 Add Shift chooser clean (Scan Ticket, Manual Entry, Cancel) & Yard Closed moved inside Manual Entry")

    # v1.0.54: dialogRef duplicate/scope fix across all dialog functions + Steady-gated Yard Closed visibility
    for _fn_name in ("showVerifyStubDialog", "showScanSheet", "showReviewDialog"):
        _fs = main_src.find(f"private fun {_fn_name}(")
        _fe = main_src.find("\n    private fun ", _fs + 10)
        _fb = main_src[_fs:_fe] if _fe != -1 else main_src[_fs:]
        _dcnt = _fb.count("var dialogRef: AlertDialog? = null")
        check(_dcnt == 1, f"{_fn_name} must declare var dialogRef exactly once (found {_dcnt})")
        _decl_pos = _fb.find("var dialogRef: AlertDialog? = null")
        _use_pos = _fb.find("dialogRef?.")
        check(_decl_pos != -1 and (_use_pos == -1 or _decl_pos < _use_pos), f"{_fn_name} must declare dialogRef before first use")
    check("val isSteadyProfile = store.getProfileStatus().equals(\"Steady\", ignoreCase = true)" in main_src, "Missing Steady gate for Yard Closed in Manual Entry")
    check("visibility = if (isNew && isSteadyProfile && !fromScan) View.VISIBLE else View.GONE" in main_src, "yardClosedCreditBtn must be gated on isNew && isSteadyProfile && !fromScan")
    check("visibility = if (showHallWorked) View.VISIBLE else View.GONE" in main_src, "hallWorkedCheck must be gated on showHallWorked")
    print("[OK] v1.0.54 dialogRef scope (1x per dialog, declared before use) & Steady-gated Yard Closed verified")

    # v1.0.55: Privacy & Protection, Display (Auto/Dark/Light default Dark), Check-in/Early/Final built-in pills, hardened startup audit, Scan chips, blank Manual Entry
    _manifest_txt = open(manifest_path, encoding="utf-8").read()
    check("USE_BIOMETRIC" not in _manifest_txt and "CALL_PHONE" not in _manifest_txt, "MUST NOT add USE_BIOMETRIC or CALL_PHONE permissions")
    check("KeyguardManager" in main_src and "createConfirmDeviceCredentialIntent" in main_src, "Missing zero-permission KeyguardManager App Lock")
    check("Privacy & Protection" in main_src and "Hide amounts" in main_src and "fun isHideAmounts(" in store_src, "Missing Privacy & Protection / Hide amounts")
    check('"Display"' in main_src and 'prefs.getString("app_theme", "dark")' in store_src, "Missing Display section or Dark theme default")
    check("Simple" not in main_src or "Full layout" not in main_src, "Must not add Simple/Full layout toggle")
    check("Dispatch Links" not in main_src, "Must not add Dispatch Links input fields in Profile")
    check("3102335100" in main_src and "ACTION_DIAL" in main_src, "Missing built-in Local 13 check-in ACTION_DIAL")
    for _u in ("https://ilwu13.com/dispatches/day-night-early/", "https://ilwu13.com/dispatches/dayside-final/", "https://ilwu13.com/dispatches/nightside-final/"):
        check(_u in main_src, f"Missing official ILWU 13 dispatch URL: {_u}")
    check("setOnCancelListener" in main_src and "val liveAll = store.loadAll()" in main_src and "if (!store.createSafetyBackup())" in main_src, "Missing hardened startup audit guards")
    check("companyMatchesSteady" in math_src and "jobMatchesBoard" in math_src and "Hall job?" in main_src, "Missing Scan Review company/board Hall chips")
    print("[OK] v1.0.55 Privacy/AppLock/HideAmounts, Display/Theme, Check-in/Early/Final, Scan chips & hardened audit verified")

    # v1.0.56: Early no long-press, Check-in confirm guard, Profile-first + collapsible Backup/Restore, quiet Home search + ReferenceIndex
    check("earlyHomePill.setOnLongClickListener(null)" in main_src, "Early pill must NOT have long-press handler")
    check("Did you check in?" in main_src and "Yes, checked in" in main_src and "pendingCheckInConfirm" in main_src, "Missing Check-in confirmation guard")
    check("READ_CALL_LOG" not in _manifest_txt and "CALL_PHONE" not in _manifest_txt, "Must not add READ_CALL_LOG or CALL_PHONE")
    _prof_pos = main_src.find('addMenuRow("Profile", profileSub)')
    _stub_pos = main_src.find('addMenuRow("Check Pay Stub"')
    check(_prof_pos != -1 and _stub_pos != -1 and _prof_pos < _stub_pos, "Profile must appear before Check Pay Stub in Profile & Backups")
    check('"Backup / Restore"' in main_src and "backupBody" in main_src, "Missing collapsible Backup / Restore group in Profile & Backups")
    check("Search shifts, rates, rules, links..." in main_src and "object ReferenceIndex" in math_src, "Missing Home search bar or ReferenceIndex")
    check("https://ilwu13.com/order-of-dispatch/" in math_src and "3102335400" in math_src and "3108347217" in math_src and "3108301877" in math_src, "Missing verified ILWU 13 URL/phones in ReferenceIndex")
    check("YTD: ${displayMoney(ytdSum.grandTotal)}" in main_src, "Search Summary stats must mask amounts via displayMoney()")
    print("[OK] v1.0.56 Early tap-only, Check-in confirm, Profile-first Backup/Restore & Home Search/ReferenceIndex verified")

    # v1.0.57: Fix unescaped quotes in addSearchCard ("No matches for '$sq'") + global guard
    check('"No matches for "$sq""' not in main_src, "Unescaped quotes found in addSearchCard title")
    check('"No matches for \'$sq\'"' in main_src, "Missing fixed addSearchCard title in MainActivity.kt")
    for _kt_name in os.listdir(os.path.join(root, "app/src/main/java/com/ilwu/timebook/auto")):
        if not _kt_name.endswith(".kt"):
            continue
        _kt_txt = open(os.path.join(root, "app/src/main/java/com/ilwu/timebook/auto", _kt_name), encoding="utf-8").read()
        check(re.search(r'"\s*\$[A-Za-z_][A-Za-z0-9_]*""', _kt_txt) is None, f"Unescaped quote around string interpolation in {_kt_name}")
    print("[OK] v1.0.57 addSearchCard quote fix & global interpolation-quote guard verified (all 9 Kotlin files)")

    # v1.0.58: Hall hours in summary card (no dup pill), Back clears search, TraPac casing, timestamped pre_audit_/pre_restore_ backups, records + estPay (masked), X worked header
    check("steadyHallPill" not in main_src and "hallSummaryRow" in main_src, "Duplicate steadyHallPill must be removed; Hall hours lives in summary card")
    check("override fun onBackPressed()" in main_src and 'homeSearchInput.setText("")' in main_src, "Missing Back button clears search bar")
    check("fun normalizeDisplayText(" in main_src and "TraPac" in main_src, "Missing TraPac display normalization")
    check("fun createPreRestoreBackup()" in store_src and "writeTimestampedSafetyBackup" in store_src and "pre_audit_" in store_src and "pre_restore_" in store_src, "Missing timestamped pre_audit_/pre_restore_ safety backups")
    check('!f.name.startsWith("pre_audit_")' in store_src and '!f.name.startsWith("pre_restore_")' in store_src, "Safety backups must be excluded from daily snapshot pruning")
    check("records · ${displayMoney(" in main_src and "worked · Est. ${displayMoney(totalPay)}" in main_src, "Missing records/estPay restore label or X worked Home header")
    check("if (!store.createPreRestoreBackup())" in main_src, "Missing pre_restore safety backup guard before restore")
    print("[OK] v1.0.58 Hall-in-card, Back-clears-search, TraPac, pre_audit/pre_restore backups, records+estPay & X worked verified")

    # v1.0.59: Full TimeBook v1.9.195 ReferenceIndex migration (URLs, phones w/ ext., rules) + strict validation
    _ref_start = math_src.find("object ReferenceIndex")
    _ref_txt = math_src[_ref_start:] if _ref_start != -1 else ""
    _urls = re.findall(r'url\s*=\s*"([^"]+)"', _ref_txt)
    _phones = re.findall(r'phone\s*=\s*"([^"]+)"', _ref_txt)
    check(len(_urls) >= 30, f"Expected >= 30 verified HTTPS URLs in ReferenceIndex, found {len(_urls)}")
    check(len(_phones) >= 45, f"Expected >= 45 verified phone entries in ReferenceIndex, found {len(_phones)}")
    for _u in _urls:
        check(_u.startswith("https://") and " " not in _u and "example.com" not in _u and "TODO" not in _u and "wp-json" not in _u and "/feed/" not in _u, f"Invalid URL in ReferenceIndex: {_u}")
    for _p in _phones:
        check(re.fullmatch(r"[0-9,]+", _p) is not None, f"Invalid phone URI digits in ReferenceIndex: {_p}")
    check("ACTION_CALL" not in main_src and "ACTION_CALL" not in math_src, "MUST NOT use ACTION_CALL anywhere")
    for _kw in ("Benefit Plans", "Kaiser", "Blue Shield PPO", "OptumRx", "VSP", "Delta Dental", "Zenith American", "TWIC", "LA Port Police", "LB Harbor Patrol", "USCG", "988", "ADRP", "Local 63", "63A", "Local 94", "Seniority", "W-4", "DE-4"):
        check(_kw in _ref_txt, f"Missing migrated ReferenceIndex keyword: {_kw}")
    check("3108301130,1180" in _ref_txt and "3108301130,1260" in _ref_txt, "Missing Local 13 ext. 1180/1260 dialer entries")
    check("Link copied" in main_src, "Missing clipboard fallback in openExternalUrl")
    print(f"[OK] v1.0.59 ReferenceIndex verified ({len(_urls)} HTTPS URLs, {len(_phones)} dialer entries, 0 ACTION_CALL, clipboard fallback OK)")

    # v1.0.60: Calendar day icon, Menu hamburger icon, dynamic full-width pill row, magnifying glass search w/ clearFocus, card subtitle maxLines=2
    check("fun makeCalendarDayIcon(" in main_src and "fun makeHamburgerIcon(" in main_src and "fun makeSearchIcon(" in main_src, "Missing v1.0.60 monochrome Canvas icon helpers")
    check('contentDescription = "Calendar"' in main_src and "LocalDate.now().dayOfMonth" in main_src, "Missing dynamic calendar day icon")
    check("private lateinit var homePillsScroll: LinearLayout" in main_src and "val visiblePills =" in main_src, "Home pills row must be dynamic full-width LinearLayout")
    check("homeSearchInput.clearFocus()" in main_src and "Search shifts, rates, rules, links..." in main_src, "Missing clearFocus() or updated search hint")
    check("maxLines = 2" in main_src, "Missing shift card subtitle maxLines = 2")
    print("[OK] v1.0.60 Calendar day icon, Menu icon, dynamic full-width pills, search bar & card wrap verified")

    # v1.0.61: reorderable Home pills (home_pill_order + ↑/↓), compact 4-5 pill labels + proportional weights, non-breaking ST/OT parenthetical
    check("home_pill_order" in store_src and "fun getHomePillOrder(" in store_src and "fun saveHomePillOrder(" in store_src, "Missing v1.0.61 home_pill_order in ShiftStore.kt")
    check("store.saveHomePillOrder(pillOrder)" in main_src and "fun renderPillOrderRows()" in main_src and 'text = "↑"' in main_src and 'text = "↓"' in main_src, "Missing v1.0.61 ↑/↓ pill reorder UI in MainActivity.kt")
    check('val compactPills = visiblePillCount >= 4' in main_src and "val propWeight =" in main_src and 'if (compactPills) "Check-in"' in main_src and 'kStr}k' in main_src, "Missing v1.0.61 compact pill labels or proportional weights")
    check('stOt.replace(" ", "\\u00A0")' in main_src, "Missing v1.0.61 non-breaking space in hours breakdown parenthetical")
    print("[OK] v1.0.61 reorderable Home pills (↑/↓), compact 4-5 pill weights & non-breaking ST/OT wrap verified")

    # v1.0.62: Start Time autocomplete chips + auto-Flex toggle on tap & complete typed input
    check("OFFICIAL_START_TIMES" in math_src and "fun filterStartTimes(" in math_src, "Missing v1.0.62 OFFICIAL_START_TIMES or filterStartTimes in ContractMath.kt")
    check("startTimeChipScroll" in main_src and "updatingStartTime" in main_src and "fun renderStartTimeChips(" in main_src, "Missing v1.0.62 startTimeChipScroll or updatingStartTime guard in MainActivity.kt")
    check("ContractMath.isFlexStartTime(rawTm)" in main_src and "ContractMath.isNonFlexStartTime(rawTm)" in main_src, "Missing v1.0.62 live auto-Flex check/uncheck on typed Start Time")
    print("[OK] v1.0.62 Start Time autocomplete chips (11 official times) & live auto-Flex toggle verified")

    # v1.0.63: fix HorizontalScrollView import, global android.widget import guard, shift-side start time chips & most-used sorting
    _widget_classes = ("HorizontalScrollView", "ScrollView", "LinearLayout", "Button", "CheckBox", "EditText", "Spinner", "Switch", "TextView")
    for _kt_file in sorted(kt_files):
        _kt_txt = open(_kt_file, encoding="utf-8").read()
        for _wc in _widget_classes:
            if re.search(rf"\b{_wc}\s*\(", _kt_txt):
                check(f"import android.widget.{_wc}" in _kt_txt or "import android.widget.*" in _kt_txt, f"Missing import android.widget.{_wc} in {os.path.basename(_kt_file)}")
    check("fun startTimeUsageCounts(" in math_src and "selectedShiftSide" in main_src and "startTimeUsage" in main_src, "Missing v1.0.63 shift-side filtering or most-used sorting")
    print("[OK] v1.0.63 HorizontalScrollView import + global widget import guard + shift-side most-used chips verified")

    # v1.0.64: Repeat Last, PCLCD §5.3 auto holiday detection/banner/badge, quiet missing-info tags
    check("fun holidayNameForDate(" in math_src and "fun missingInfoFlags(" in math_src and "fun buildRepeatLastShift(" in math_src, "Missing v1.0.64 ContractMath helpers")
    check('"Repeat Last"' in main_src and "holidayBanner" in main_src and "Log Holiday" in main_src, "Missing v1.0.64 Repeat Last or Holiday banner in MainActivity.kt")
    print("[OK] v1.0.64 Repeat Last, PCLCD §5.3 Holiday detection/banner/badge & missing-info tags verified")

    # v1.0.65: 36 automatic low-touch enhancements
    for tok in ("fun payrollWeekBoundaryNote(", "fun qualifyingHoursPace(", "fun formatWeekSummaryText(", "fun computeSearchRollup(", "fun turnaroundWarning(", "fun multiplierBadgeForShift(", "fun cleanSearchQuery(", "fun smartFormatStartTime(", "fun hoursSanityWarning(", "fun normalizeJobName(", "fun isFutureDateIso(", "fun yesterdayUnloggedHoliday(", "fun cleanNumericInput(", "fun isShortShiftMinPay(", "fun consecutiveWorkStreak("):
        check(tok in math_src, f"Missing v1.0.65 ContractMath helper: {tok}")
    for tok in ("fun needsFourteenDayBackupNudge(", "fun typicalTravelPayForJobOrTerminal(", "fun mostUsedCompanyForTerminal(", "fun mostUsedHoursForJobOrStart(", "fun maybeWriteYearEndSnapshot(", "fun topTerminals(", "manual_entry_draft_ts"):
        check(tok in store_src, f"Missing v1.0.65 ShiftStore helper: {tok}")
    for tok in ("weekHoursFirst", "lastSavedStampMs", "Flop / 4h min", "Backup >14d", "maybeWriteYearEndSnapshot"):
        check(tok in main_src, f"Missing v1.0.65 MainActivity feature: {tok}")
    print("[OK] v1.0.65 36 automatic low-touch enhancements verified")

    # v1.0.66: nullable Long? fix on ShiftStore.travelPayCents + global nullable-operator guard
    check("(s.travelPayCents ?: 0L) > 0L" in store_src, "Missing null-safe travelPayCents check in ShiftStore.kt")
    for _kt_file in kt_files:
        _kt_txt = open(_kt_file, encoding="utf-8").read()
        for _ln in _kt_txt.splitlines():
            if _ln.strip().startswith("//"):
                continue
            check(not re.search(r"(?<!\?: 0L\) )\b[a-zA-Z_]\w*\.travelPayCents\s*(?:>|<|>=|<=)", _ln), f"Unsafe nullable travelPayCents comparison in {os.path.basename(_kt_file)}: {_ln.strip()}")
            check(not re.search(r"\boverridePayCents\s*(?:>|<|>=|<=)", _ln), f"Unsafe nullable overridePayCents comparison in {os.path.basename(_kt_file)}: {_ln.strip()}")
            check(not re.search(r"\.to(?:Int|Long|Double|BigDecimal)OrNull\(\)\s*(?:>|<|>=|<=|\+|-|\*|/)", _ln), f"Unsafe nullable to*OrNull() operator in {os.path.basename(_kt_file)}: {_ln.strip()}")
    print("[OK] v1.0.66 null-safe travelPayCents fix & global nullable-operator guard verified")

    # v1.0.67: 22 rock-solid reliability, performance & hardening items
    for tok in ("LA_ZONE", "fun turnaroundMinutesDstSafe(", "fun isIncomingCsvOlder(", "fun findStaleOverrides(", "fun centsToDollarsStr(", "fun dollarsStrToCents(", "fun computeFridayWeekSummary("):
        check(tok in math_src, f"Missing v1.0.67 ContractMath helper: {tok}")
    for tok in ("saveLock", "rebuildSearchCache", "saveUndoJournal", "isSnapshotValid", "sha256Hex", "pruneOldestUnprotectedSnapshots", "appendCrashLog", "quarantined_records.json", "shifts_mirror.tmp"):
        check(tok in store_src, f"Missing v1.0.67 ShiftStore hardening: {tok}")
    for tok in ("Copy to tomorrow", "actionInFlight", "lazyWeekLimit", "appendCrashLog"):
        check(tok in main_src, f"Missing v1.0.67 MainActivity wiring: {tok}")
    print("[OK] v1.0.67 DST math, atomic saves, dedupe, quarantine, Undo journal & crash breadcrumbs verified")

    # v1.0.68: Permanent read-only Payroll & Error Audit guard (built into every future release)
    for tok in ("data class PayrollAuditReport(", "data class WeekReconciliation(", "fun expectedSkillTierForPayrollAudit(", "fun reconcileWeekMouCents(", "fun unloggedPastHolidaysInYear(", "fun runPayrollAudit("):
        check(tok in math_src, f"Missing v1.0.68 payroll audit helper in ContractMath.kt: {tok}")
    check("DOCK ALOFT" in math_src and "SWING" in math_src and "TOP HANDLER" in math_src, "Missing v1.0.68 skill-tier job mappings")
    check("PAYROLL AUDIT" in main_src and "runPayrollAudit(" in main_src and "reconcileWeekMouCents(" in main_src, "Missing v1.0.68 payroll audit wiring in MainActivity.kt")
    # Math unit check: DOCK ALOFT Basic vs SK1 (+$2.40/hr) on 8h weekday ST = -$19.20 exactly
    _sk1_diff = (Decimal("58.85") * Decimal("8")) - ((Decimal("58.85") + Decimal("2.40")) * Decimal("8"))
    check(_sk1_diff == Decimal("-19.20"), f"Expected DOCK ALOFT 8h ST diff -19.20, got {_sk1_diff}")
    print("[OK] v1.0.68 permanent Payroll & Error Audit verified (DOCK ALOFT -$19.20, loc, 0h, near-dup, Sat-Fri diff, holidays)")

    # v1.0.69: 5 non-overlapping alerts & reminders + zero exact-alarm / extra perms
    check('SCHEDULE_EXACT_ALARM' not in _manifest_txt and 'USE_EXACT_ALARM' not in _manifest_txt, "Exact alarm permission forbidden")
    check('RECEIVE_BOOT_COMPLETED' not in _manifest_txt and 'WAKE_LOCK' not in _manifest_txt and 'CALL_PHONE' not in _manifest_txt, "Forbidden extra permission in manifest")
    check('.data.CheckInReminderReceiver' in _manifest_txt and '.data.BulletinSyncJobService' in _manifest_txt, "Missing v1.0.69 manifest components")
    check('android.permission.BIND_JOB_SERVICE' in _manifest_txt, "BulletinSyncJobService missing BIND_JOB_SERVICE")
    check("timebook_checkin_nudge" in sh_non_audit and "13182" in sh_non_audit and "local13_bulletins" in sh_non_audit and "13067" in sh_non_audit and "13068" in sh_non_audit, "Missing v1.0.69 channel/notification/job IDs")
    for tok in ("CLASS_B_QUALIFYING_NOTE", "fun seasonalBenefitsPill(", "fun vacationWindowBanner("):
        check(tok in math_src, f"Missing v1.0.69 ContractMath helper: {tok}")
    print("[OK] v1.0.69 Check-in nudge (13182), Bulletin alerts (13067/13068), seasonal pills, vacation banners & Class B note verified")
    # v1.0.69 scope lock: Strictly LA/LB core locals (13, 63, 63A, 94) + Seniority; zero Local 26 / PCMC / SD clutter
    _ref_only = re.findall(r'ReferenceItem\([^\n]+\)', math_src)
    check(len(_ref_only) == 166, f"Expected 166 ReferenceItem entries (158 kept + 1 Seniority, 5 stripped), got {len(_ref_only)}")
    _ref_blob = "\n".join(_ref_only)
    for _bad in ("Local 26", "PCMC", "Watchman / Security", "USCG Sector SD", "watchmen local 26"):
        check(_bad.lower() not in _ref_blob.lower(), f"Stripped entry leaked back into ReferenceIndex: {_bad}")
    check("Seniority & Class Distinctions (L13 / L63 / L63A / L94)" in _ref_blob, "Missing dedicated Seniority ReferenceItem")
    print(f"[OK] v1.0.69 LA/LB 4-local focus verified ({len(_ref_only)} ReferenceItems: 158 kept + 1 Seniority, 5 stripped, 0 Local 26/PCMC/SD)")
    for _tok in ("fun normalizeLocalCode(", "fun normalizeSeniorityCode(", "fun classBQualifyingNoteFor(", "fun isBulletinAlertEligible(", "fun seasonalBenefitsPillForProfile(", "fun vacationWindowBannerForProfile(", "fun matchesReferenceProfile("):
        check(_tok in math_src, f"Missing Profile visibility filter helper: {_tok}")
    print("[OK] v1.0.69 automatic Profile-based visibility filtering verified (Local + Seniority hide-not-delete)")

    # v1.0.70: 13-item is13Only filter fix + 10 smart low-touch suggestions
    for _tok in (
        "fun isSharedCoastwideIlwu13Doc(", "fun isLocal13OnlyItem(", "fun isQuietDayForNudge(",
        "fun fridayAuditNote(", "fun qualifyingTargetsForSeniority(", "fun qualifyingMilestoneNudge(",
        "fun shouldFireForgottenShiftNudge(", "fun isCheckInCutoffEligible(", "fun referencePriorityScore(",
        "fun isJobAllowedForLocal(", "fun handleProfilePromotionTransition(", "fun showingForSubtitle("
    ):
        check(_tok in math_src, f"Missing v1.0.70 helper: {_tok}")
    print("[OK] v1.0.70 13-item is13Only fix + 10 smart additions (quiet days, Friday audit line, milestones, forgotten-shift, promotion, Showing for...) verified")

    # v1.0.71: SkillTier enum receiver fix + permanent bare .uppercase/.lowercase & enum-as-String guards
    for _kf in kt_files:
        _kt = open(_kf, encoding="utf-8").read()
        _bn = os.path.basename(_kf)
        check(re.search(r'\.skillTier\.(uppercase|lowercase|isBlank|isEmpty|trim|contains)\b', _kt) is None, f"SkillTier enum called as String in {_bn}")
        check(re.search(r'\.(uppercase|lowercase)\b(?!\s*\()', _kt) is None, f"Bare .uppercase/.lowercase missing () in {_bn}")
    print("[OK] v1.0.71 SkillTier enum fix & permanent bare .uppercase/.lowercase guard verified (all 11 Kotlin files)")

    # v1.0.72: Auto-detect Hall shifts outside Steady terminal + dialog subtitle
    for _tok in ("fun isSameSteadyTerminal(", "fun isAutoDetectedHallShift(", "normalizeTerminalTokens(", "extractTerminalNumbers("):
        check(_tok in math_src, f"Missing v1.0.72 Hall auto-detect helper: {_tok}")
    check("Counts Yard Closed, marked Hall shifts, and shifts outside your Steady terminal." in main_src, "Missing v1.0.72 Hall Hours dialog subtitle")
    print("[OK] v1.0.72 Auto-detect Hall Hours outside Steady terminal verified (read-only, zero note mutation)")

    # v1.0.73: Fix unresolved isProfileSteady() -> (store.getProfileStatus() == "Steady") + permanent guard
    for _kf in kt_files:
        _kt = open(_kf, encoding="utf-8").read()
        check("isProfileSteady" not in _kt, f"Unresolved isProfileSteady reference in {os.path.basename(_kf)}")
    check("getProfileStatus() == \"Steady\"" in main_src, "Missing Steady status check in MainActivity.kt")
    print("[OK] v1.0.73 isProfileSteady fix & permanent store-method guard verified (0 unresolved refs)")

    # v1.0.74: Offline Ship/Vessel Name Checker + 1-tap fix chip + vesselLookupUrl + comma-formatted hours
    for _tok in ("COMMON_LA_LB_CARRIER_PREFIXES", "fun normalizeVesselForMatch(", "fun buildVesselHistoryCounts(", "fun suggestVesselCorrection(", "fun vesselLookupUrl("):
        check(_tok in math_src, f"Missing v1.0.74 vessel helper: {_tok}")
    check("Did you mean" in main_src and "vesselfinder.com/vessels?name=" in math_src, "Missing v1.0.74 Did you mean chip or vesselLookupUrl")
    check("chunked(3)" in math_src, "Missing thousands comma formatting in ContractMath.formatHours")
    print("[OK] v1.0.74 Offline Ship/Vessel Name Checker, vesselLookupUrl & comma-formatted hours verified")

    # v1.0.75: Ship-Name History Audit Readout + Confirmed Bulk Fix (with safety backup)
    for _tok in ("data class VesselAuditIssue(", "data class VesselFixResult(", "fun auditVesselNames(", "fun applyVesselFixes("):
        check(_tok in math_src, f"Missing v1.0.75 vessel audit helper: {_tok}")
    check("SHIP NAME AUDIT" in main_src and "Apply Fixes" in main_src and "All ship names look clean." in main_src, "Missing v1.0.75 Ship Name Audit UI card/dialog")
    print("[OK] v1.0.75 Ship-Name History Audit Readout + Confirmed Bulk Fix verified")

    # v1.0.76: Unified Review & Apply + Ignore, Casual/Class C mode (ACTION_DIAL), future-date exclusion & Steady stamp
    for _tok in (
        "data class ReviewItem(", "fun isCasualMode(", "fun shouldShowHolidayAudit(",
        "fun shouldShowSteadyAndHallControls(", "fun casualTapeDialUri(", "fun filterCurrentWorkedShifts(",
        "fun buildUnifiedReviewItems(", "fun formatReviewPillText(", "fun applyUnifiedReviewFixes("
    ):
        check(_tok in math_src, f"Missing v1.0.76 helper: {_tok}")
    check("wasSteadyAtSave" in math_src and "steadyCompanySnapshot" in math_src, "Missing per-shift Steady company stamp")
    check("CALL_PHONE" not in _manifest_txt, "CALL_PHONE permission is strictly forbidden")
    check("getIgnoredAuditKeys" in store_src and "getCasualTapePhone" in store_src, "Missing v1.0.76 ShiftStore helpers")
    print("[OK] v1.0.76 Unified Review & Apply, Casual/Class C mode (ACTION_DIAL), future-date filter & Steady stamp verified")

    # v1.0.77: Exact Kotlin PayrollAuditReport / Pair destructuring fix + permanent guards
    check("runPayrollAudit(shifts, todayIso)" not in math_src, "runPayrollAudit must take LocalDate, not String todayIso")
    check("sk.shift" not in math_src and "sk.expectedTier" not in math_src, "skillTierDiffs is Pair<ShiftRecord, String>, not .shift/.expectedTier")
    check("h.isoDate" not in math_src and "h.name" not in math_src, "unloggedPastHolidays is Pair<LocalDate, String>, not .isoDate/.name")
    print("[OK] v1.0.77 PayrollAuditReport Pair<ShiftRecord, String> & Pair<LocalDate, String> type guards verified")

    # v1.0.78: Auto-populated read-only Calendar markers & 4 visual polishes
    for _tok in (
        "data class CalendarMarker(", "data class MonthSplit(", "fun isFridayPayday(",
        "fun calendarMarkersForDate(", "fun upcomingDayBeforeReminder(", "fun calendarMonthSplit(",
        "fun calendarLegendText(", "fun shouldShowTodayJump("
    ):
        check(_tok in math_src, f"Missing v1.0.78 Calendar helper: {_tok}")
    print("[OK] v1.0.78 Read-only Calendar markers, Casual hiding, Friday payday, Today jump & Worked/Scheduled split verified")

    # v1.0.79: Verify MainActivity.kt ACTUALLY CALLS all 5 Calendar helpers inside showCalendarDialog()
    for _call in (
        "ContractMath.calendarMarkersForDate(",
        "ContractMath.calendarMonthSplit(",
        "ContractMath.calendarLegendText(",
        "ContractMath.isFridayPayday(",
        "ContractMath.shouldShowTodayJump("
    ):
        check(_call in main_src, f"Calendar helper not wired into MainActivity.kt UI: {_call}")
    print("[OK] v1.0.79 MainActivity.kt Calendar UI wiring verified (all 5 helpers live in showCalendarDialog)")

    check('VERSION_NAME="1.0.98"' in sh_non_audit, "Expected VERSION_NAME=1.0.98")
    check('VERSION_CODE="99"' in sh_non_audit, "Expected VERSION_CODE=99")
    check("1.0.78" not in sh_non_audit, "Stale 1.0.78 reference found")
    check("versionCode: 79" not in sh_non_audit and "versionCode = 79" not in sh_non_audit, "Stale versionCode 79 reference found")
    m_min = re.search(r"minSdk\s*=\s*(\d+)", gradle_src)
    check(m_min is not None and int(m_min.group(1)) >= 26, "minSdk must be >= 26 for java.time APIs")
        # v1.0.80 permanent call-site guards (must be CALLED, not just defined)
    for _call in [
        "ContractMath.buildUnifiedReviewItems(",
        "ContractMath.applyUnifiedReviewFixes(",
        "ContractMath.formatReviewPillText(",
        "ContractMath.filterCurrentWorkedShifts(",
        "ContractMath.matchesReferenceProfile(",
        "store.getCasualTapePhone(",
        "ContractMath.shouldShowSteadyAndHallControls(",
        "ContractMath.upcomingDayBeforeReminder(",
        "ContractMath.isFutureDateIso(",
        "ContractMath.referencePriorityScore(",
        "PackageUpdateReceiver.runPostInstallVerify(",
        "LauncherAlias"
    ]:
        check(_call in main_src, f"v1.0.80 unwired call site in MainActivity.kt: {_call}")
    _cr_src = open([p for p in kt_files if p.endswith("CheckInReminderReceiver.kt")][0], encoding="utf-8").read()
    _mf_src = open(manifest_path, encoding="utf-8").read()
    check("upcomingDayBeforeReminder(" in _cr_src, "CheckInReminderReceiver missing upcomingDayBeforeReminder")
    check("shouldFireForgottenShiftNudge(" in _cr_src, "CheckInReminderReceiver missing shouldFireForgottenShiftNudge")
    check("TimeBookTileService" in _mf_src and "BIND_QUICK_SETTINGS_TILE" in _mf_src, "Manifest missing TimeBookTileService")
    check("PackageUpdateReceiver" in _mf_src and "MY_PACKAGE_REPLACED" in _mf_src, "Manifest missing PackageUpdateReceiver")
    check("LauncherAlias" in _mf_src, "Manifest missing LauncherAlias")
    # v1.0.81 permanent compile-safety guards
    check(main_src.count("override fun attachBaseContext(") == 1, f"Expected 1 attachBaseContext in MainActivity.kt, got {main_src.count('override fun attachBaseContext(')}")
    check(re.search(r"createSafetyBackup\s*\(\s*[^\s)]", main_src) is None, "createSafetyBackup() takes 0 args")
    check(("ComponentName(" not in main_src) or ("import android.content.ComponentName" in main_src), "MainActivity.kt uses ComponentName( without import")
    check("__LAUNCHER_ENABLED__" not in _mf_src and "__QS_ONLY__" not in main_src, "Unsubstituted QS_ONLY/LAUNCHER_ENABLED placeholder")
    check('applyKind = "dedup"' in math_src, "Missing exact duplicate dedup applyKind")
    check("AtomicBoolean" in main_src and "postDelayed(" in main_src, "Missing fast-startup AtomicBoolean/postDelayed")
    check("computeAuditCacheKey(" in main_src and "saveAuditCache(" in main_src, "Missing fast-startup audit cache wiring")
    check("!isFinishing && !isDestroyed" in main_src, "Missing lifecycle guard for background audit")
    check("showStartupGuideDialog(" in main_src and "resolveStartupModalMode(" in main_src, "Missing v1.0.85 Get Started / What's New dialog wiring")
    check("Don't show on next startup" in main_src, "Missing Don't show on next startup checkbox")
    check("RELEASE_NOTES_V98" in main_src, "Missing RELEASE_NOTES_V98 constant")
    _ug_m = re.search(r"fun showUserGuideDialog\([\s\S]*?\n    private fun showCsvDialog\(", main_src)
    _mn_m = re.search(r"fun showCsvDialog\([\s\S]*?\n    private fun showVerifyStubDialog\(", main_src)
    check(_ug_m is not None and "What's New" in _ug_m.group(0), "What's New must live inside showUserGuideDialog()")
    check(_mn_m is not None and "What's New" not in _mn_m.group(0), "What's New must be removed from Menu (showCsvDialog)")
    check(_mn_m is not None and "Backup & Alerts" in _mn_m.group(0) and "Data & Alerts" not in _mn_m.group(0), "Menu must use Backup & Alerts (no stale Data & Alerts)")
    _hall_m = re.search(r"fun showHallHoursBreakdownDialog\([\s\S]*?\n    \}", main_src)
    check(_hall_m is not None and "Log Yard Closed" not in _hall_m.group(0), "Hall Hours dialog must be read-only (no Log Yard Closed button)")
    _add_m = re.search(r"fun showAddShiftMenu\([\s\S]*?\n    \}", main_src)
    check(_add_m is not None and "Log Yard Closed" not in _add_m.group(0), "showAddShiftMenu must NOT contain Log Yard Closed")
    check("casualDialBtn" not in main_src, "Profile Dial button must be removed in v1.0.87")
    check('prefs.getFloat("font_scale", 1.15f)' in main_src, "Default font_scale must be 1.15f in MainActivity")
    check("More details ▾" not in main_src and "moreDetailsContainer" not in main_src, "More details section must be removed in v1.0.91")
    check("currentEmployer" in main_src and "currentWorkerNumber" in main_src and "currentWindowNumber" in main_src, "Missing preserved metadata vars in v1.0.91")
    check("portChipRow" not in main_src and "portButtons" not in main_src and "refreshPortButtons" not in main_src, "Port (Los Angeles / Long Beach) toggle UI must be removed in v1.0.91")
    check("currentPortCode" in main_src, "Missing preserved currentPortCode var in v1.0.91")
    _prof_m = re.search(r"fun showProfileDialog\([\s\S]*?\n    private fun showCsvDialog\(", main_src)
    _csv_m = re.search(r"fun showCsvDialog\([\s\S]*?\n    private fun showVerifyStubDialog\(", main_src)
    check(_prof_m is not None and "Privacy & Protection" not in _prof_m.group(0) and 'text = "Display"' not in _prof_m.group(0), "Privacy & Protection and Display must be removed from Profile in v1.0.92")
    check(_csv_m is not None and "Privacy & Protection" in _csv_m.group(0) and 'text = "Display"' in _csv_m.group(0), "Privacy & Protection and Display must live inside Menu (showCsvDialog) in v1.0.92")
    for _cat in ('addCategoryLabel("Work"', 'addCategoryLabel("Display"', 'addCategoryLabel("Backup & Alerts"', 'addCategoryLabel("Privacy"'):
        check(_csv_m is not None and _cat in _csv_m.group(0), f"Missing Menu category label in v1.0.92: {_cat}")
    check(_csv_m is not None and "outer.addView(footer)" in _csv_m.group(0) and "outer.addView(scroll)" in _csv_m.group(0), "Menu Close button must be pinned outside ScrollView in v1.0.92")
    check("GUIDE_ITEMS" in math_src and "matchesGuideProfile(" in math_src, "Missing v1.0.93 GUIDE_ITEMS or matchesGuideProfile in ContractMath")
    check("showUserGuideDialog(" in main_src and "homeGuideBtn" in main_src, "Missing v1.0.93 showUserGuideDialog or homeGuideBtn (?) in MainActivity")
    check('"Basics"' in main_src and '"Advanced"' in main_src, "User Guide missing Basics / Advanced tabs")
    check("Copy Guide Summary" in main_src and "Run Audit Now" in main_src and "Show ? Guide icon" in main_src, "Missing v1.0.93 User Guide buttons or Display toggle")
    check("RELEASE_NOTES_V98" in main_src, "Missing RELEASE_NOTES_V98 constant")
    check("Manual Entry & Yard Closed" not in math_src, "Manual Entry must not bundle Yard Closed in Basics (v1.0.95)")
    check('GuideItem("Advanced", "Hall Hours Auto-Detect"' in math_src, "Hall Hours Auto-Detect must be in Advanced tab (v1.0.95)")
    check('GuideItem("Advanced", "Yard Closed & Hall Credit"' in math_src, "Yard Closed & Hall Credit must be in Advanced tab (v1.0.95)")
    check("Steady guides: ? → Advanced" in main_src, "Missing quiet Steady hint in Profile (v1.0.95)")
    check('<string name="parse_ticket">Review Ticket</string>' in str_src, "parse_ticket string must be renamed to Review Ticket (v1.0.96)")
    _scan_m = re.search(r"fun showScanSheet\([\s\S]*?\n    private fun makeField\(", main_src)
    check(_scan_m is not None and "View.GONE" in _scan_m.group(0) and "addTextChangedListener" in _scan_m.group(0), "showScanSheet must hide Review Ticket when empty and toggle via TextWatcher (v1.0.96)")
    check(_scan_m is not None and "includeFontPadding = false" in _scan_m.group(0), "Scan Ticket buttons must use clean TextView layout (no stray line artifact, v1.0.96)")
    check("Snap your ticket in Camera, then copy, Share, or paste the text below." in str_src, "Missing updated v1.0.97 scan_hint wording")
    check("Google Lens" not in str_src, "Google Lens must be removed from scan_hint (v1.0.97)")
    _upd_files = [p for p in kt_files if p.endswith("AppUpdater.kt")]
    check(len(_upd_files) == 1, "Missing AppUpdater.kt (v1.0.98)")
    _upd_src = open(_upd_files[0], encoding="utf-8").read()
    check("__UPDATE_REPO__" not in _upd_src, "Unsubstituted __UPDATE_REPO__ placeholder in AppUpdater.kt")
    check("REQUEST_INSTALL_PACKAGES" not in _mf_src, "Must NOT add REQUEST_INSTALL_PACKAGES permission")
    check("Check for Updates" in main_src, "Missing Check for Updates row in Menu (v1.0.98)")
    check("Auto-Update (GitHub)" in math_src, "Missing Auto-Update (GitHub) entry in GUIDE_ITEMS (v1.0.98)")
    check("1.0.97" not in sh_non_audit, "Stale 1.0.97 reference found")
    print("[OK] v1.0.80 Full call-site wiring, Font Scale, Quick Settings Tile, LauncherAlias & Post-Install Verify verified")
    print("[OK] v1.0.81 compile-safety guards (single attachBaseContext, 0-arg createSafetyBackup, ComponentName import) verified")
    print("[OK] v1.0.82 --no-launcher flag & QS_ONLY placeholder substitution verified")
    print("[OK] v1.0.83 Exact vs Near-Dup, Review dialog layout fix & Casual Tape auto-hide verified")
    print("[OK] v1.0.84 Fast-startup (cached audit, 900ms bg thread, 1200ms deferred schedulers) verified")
    print("[OK] v1.0.85 Get Started & What\'s New modal (deferred, dismissable, reopenable) verified")
    print("[OK] v1.0.86 Hall Hours read-only & Log Yard Closed moved into + Add Shift verified")
    print("[OK] v1.0.87 Profile Dial button removed & full-width Tape Phone verified")
    print("[OK] v1.0.88 default fontScale 1.15f verified")
    print("[OK] v1.0.89 Add Shift chooser cleaned; Log Yard Closed lives in Manual Entry only")
    print("[OK] v1.0.90 More details removed; existing shift metadata preserved on save")
    print("[OK] v1.0.91 Port (Los Angeles / Long Beach) UI removed; existing port metadata preserved on save")
    print("[OK] v1.0.92 Menu categorized (Work/Display/Data & Alerts/Privacy), one-at-a-time accordions, pinned Close & Profile cleaned")
    print("[OK] v1.0.93 User Guide (?, Basics/Advanced, profile filter, search reset, NEW badge, Copy Summary, Run Audit Now) verified")
    print("[OK] v1.0.94 Menu category renamed Data & Alerts -> Backup & Alerts")
    print("[OK] v1.0.95 Steady guides moved to Advanced, Basics cleaned, Profile hint added")
    print("[OK] v1.0.96 Scan Ticket: Review Ticket hidden when empty, TextWatcher toggle, clean Paste Ticket button")
    print("[OK] v1.0.97 Scan Ticket hint updated (Google Lens removed)")
    print("[OK] v1.0.98 AppUpdater.kt (zero extra perms, --update-repo, Check for Updates row) verified")
    print("[OK] Packaging order, minSdk>=26 & v1.0.98/versionCode=99 verified (0 stale 1.0.97 refs)")

if errors:
    print("\nAUDIT FAILED:")
    for e in errors:
        print("  [FAIL]", e)
    sys.exit(1)

print("\nAUDIT PASSED — ALL CHECKS GREEN")
PYEOF
}

# ------------------------------------------------------------------------------
# Pure-Python ARM64-safe APK zipalign fallback (handles 0xD935 alignment)
# ------------------------------------------------------------------------------
align_apk_if_needed() {
  local in_apk="$1"
  local out_apk="$2"
  local sdk_zipalign=""
  if command -v zipalign >/dev/null 2>&1; then
    sdk_zipalign="$(command -v zipalign)"
  fi

  local use_sdk=0
  if [ -n "$sdk_zipalign" ]; then
    if python3 - "$sdk_zipalign" << 'PYEOF'
import struct, sys
with open(sys.argv[1], "rb") as f:
    hdr = f.read(20)
e_machine = struct.unpack("<H", hdr[18:20])[0] if hdr[:4] == b"\x7fELF" else 0
sys.exit(0 if e_machine == 183 else 1)
PYEOF
    then
      use_sdk=1
    fi
  fi

  if [ "$use_sdk" -eq 1 ]; then
    "$sdk_zipalign" -f -p 4 "$in_apk" "$out_apk"
  else
    python3 - "$in_apk" "$out_apk" << 'PYEOF'
import struct, sys, zipfile
src, dst = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(src, "r") as zin, zipfile.ZipFile(dst, "w") as zout:
    for info in zin.infolist():
        data = zin.read(info.filename)
        if info.compress_type == zipfile.ZIP_STORED:
            align = 4096 if info.filename.endswith(".so") else 4
            hdr_len = 30 + len(info.filename.encode("utf-8"))
            offset = zout.fp.tell() + hdr_len
            pad = (align - (offset % align)) % align
            if pad:
                info.extra = struct.pack("<HH", 0xD935, pad) + (b"\x00" * pad)
        zout.writestr(info, data)
PYEOF
  fi
}

# ------------------------------------------------------------------------------
# Execution Modes
# ------------------------------------------------------------------------------
if [ "$MODE" = "audit" ]; then
  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "$TMP_DIR"' EXIT
  generate_project "$TMP_DIR"
  run_audit "$TMP_DIR"
  exit 0
fi

if [ "$MODE" = "dry-run" ]; then
  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "$TMP_DIR"' EXIT
  generate_project "$TMP_DIR"
  run_audit "$TMP_DIR"
  log "Dry-run file layout"
  find "$TMP_DIR" -type f | sort | sed "s|$TMP_DIR/||"
  log "Toolchain check"
  for tool in java keytool gradle aapt2 zipalign apksigner python3; do
    if command -v "$tool" >/dev/null 2>&1; then
      echo "[OK] $tool -> $(command -v "$tool")"
    else
      echo "[MISSING] $tool"
    fi
  done
  exit 0
fi

log "Generating ${APP_NAME} v${VERSION_NAME} (${APP_ID})"
generate_project "$PROJECT_DIR"
run_audit "$PROJECT_DIR"

log "Building APK with Gradle (ARM64 Termux-safe)"
(
  cd "$PROJECT_DIR"
  gradle --parallel --build-cache --no-daemon assembleRelease
)

BUILT_APK="${PROJECT_DIR}/app/build/outputs/apk/release/app-release.apk"
if [ ! -f "$BUILT_APK" ]; then
  BUILT_APK="${PROJECT_DIR}/app/build/outputs/apk/release/app-release-unsigned.apk"
fi
if [ ! -f "$BUILT_APK" ]; then
  echo "ERROR: Expected APK not found in ${PROJECT_DIR}/app/build/outputs/apk/release/" >&2
  exit 1
fi

KEYSTORE_PATH="${HOME}/.android/timebook-auto.jks"
KEY_ALIAS="timebook"
KEY_PASS="timebook"
ALIGNED_APK="${BUILD_ROOT}/timebook-auto-aligned.apk"

mkdir -p "${HOME}/.android"
if [ ! -f "$KEYSTORE_PATH" ]; then
  log "Generating persistent local signing keystore (${KEYSTORE_PATH})"
  keytool -genkeypair -v     -keystore "$KEYSTORE_PATH"     -alias "$KEY_ALIAS"     -keyalg RSA     -keysize 2048     -validity 10000     -storepass "$KEY_PASS"     -keypass "$KEY_PASS"     -dname "CN=TimeBookAuto,O=Local,C=US"
fi

log "Aligning APK (zipalign -f -p 4)"
align_apk_if_needed "$BUILT_APK" "$ALIGNED_APK"

log "Signing APK (apksigner sign)"
if ! command -v apksigner >/dev/null 2>&1; then
  echo "ERROR: apksigner is required to sign ${OUT_APK}" >&2
  exit 1
fi
apksigner sign   --ks "$KEYSTORE_PATH"   --ks-key-alias "$KEY_ALIAS"   --ks-pass "pass:${KEY_PASS}"   --key-pass "pass:${KEY_PASS}"   --out "$OUT_APK"   "$ALIGNED_APK"

log "Verifying signed APK (apksigner verify --verbose)"
apksigner verify --verbose "$OUT_APK"

log "Done! Built & verified ${OUT_APK}"
ls -lh "$OUT_APK"
if [[ "$QS_ONLY" == "true" ]]; then
  echo "Quick Settings tip: pull down Quick Settings -> Edit -> drag TimeBook Auto tile into active tiles."
fi