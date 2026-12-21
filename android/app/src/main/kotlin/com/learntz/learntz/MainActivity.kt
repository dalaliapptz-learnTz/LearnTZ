package com.learntz.learntz

import android.app.AppOpsManager
import android.app.admin.DevicePolicyManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.os.Build
import android.os.Process
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val STUDY_LOCK_CHANNEL = "com.learntz.learntz/study_lock"
        private const val PREFS_NAME = "learntz_study_lock_prefs"
        private const val KEY_RESTRICTION_STATUS = "restriction_status"
        private const val KEY_RESTRICTED_PACKAGES = "restricted_packages"
        private const val KEY_LAST_SYNC_ISO = "last_sync_iso"
        private const val KEY_LAST_POLICY_STATE = "last_policy_state"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, STUDY_LOCK_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getCapabilities" -> result.success(buildCapabilitiesMap())
                    "getLaunchableApps" -> result.success(getLaunchableApps())
                    "openUsageAccessSettings" -> {
                        try {
                            val intent = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "syncPolicyState" -> {
                        val restrictionStatus = call.argument<String>("restrictionStatus") ?: "DISABLED"
                        val packages = (call.argument<List<String>>("restrictedPackages") ?: emptyList())
                            .map { it.trim() }
                            .filter { it.isNotEmpty() && it != packageName }
                            .distinct()
                        val syncIso = call.argument<String>("lastSyncIso") ?: ""
                        val shouldSuspend = restrictionStatus == "ACTIVE"

                        val response = applyAndVerifyDevicePolicy(
                            restrictionStatus = restrictionStatus,
                            packages = packages,
                            shouldSuspend = shouldSuspend,
                            syncIso = syncIso
                        )
                        result.success(response)
                    }
                    "verifyAppliedPolicy" -> {
                        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                        val persistedStatus = prefs.getString(KEY_RESTRICTION_STATUS, "DISABLED") ?: "DISABLED"
                        val persistedPackages = prefs.getStringSet(KEY_RESTRICTED_PACKAGES, emptySet())?.toList() ?: emptyList()
                        result.success(verifySuspendedPackages(persistedStatus, persistedPackages))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun getDevicePolicyManager(): DevicePolicyManager? =
        getSystemService(Context.DEVICE_POLICY_SERVICE) as? DevicePolicyManager

    private fun getActiveAdminComponent(dpm: DevicePolicyManager?): ComponentName? {
        if (dpm == null) return null
        val component = LearnTzDeviceAdminReceiver.componentName(this)
        return try {
            if (dpm.isAdminActive(component)) component else null
        } catch (_: Exception) {
            null
        }
    }

    private fun isDeviceOwnerApp(): Boolean {
        return try {
            getDevicePolicyManager()?.isDeviceOwnerApp(packageName) == true
        } catch (_: Exception) {
            false
        }
    }

    private fun hasUsageAccessPermission(): Boolean {
        return try {
            val appOps = getSystemService(Context.APP_OPS_SERVICE) as? AppOpsManager ?: return false
            val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                appOps.unsafeCheckOpNoThrow(
                    AppOpsManager.OPSTR_GET_USAGE_STATS,
                    Process.myUid(),
                    packageName
                )
            } else {
                @Suppress("DEPRECATION")
                appOps.checkOpNoThrow(
                    AppOpsManager.OPSTR_GET_USAGE_STATS,
                    Process.myUid(),
                    packageName
                )
            }
            mode == AppOpsManager.MODE_ALLOWED
        } catch (_: Exception) {
            false
        }
    }

    private fun applyAndVerifyDevicePolicy(
        restrictionStatus: String,
        packages: List<String>,
        shouldSuspend: Boolean,
        syncIso: String
    ): Map<String, Any> {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit()
            .putString(KEY_RESTRICTION_STATUS, restrictionStatus)
            .putStringSet(KEY_RESTRICTED_PACKAGES, packages.toSet())
            .putString(KEY_LAST_SYNC_ISO, syncIso)
            .apply()

        val dpm = getDevicePolicyManager()
        val isOwner = isDeviceOwnerApp()
        val admin = getActiveAdminComponent(dpm)

        if (!isOwner || dpm == null || admin == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.N) {
            prefs.edit().putString(KEY_LAST_POLICY_STATE, "ENFORCEMENT_UNAVAILABLE").apply()
            return mapOf(
                "persisted" to true,
                "enforced" to false,
                "policyState" to "ENFORCEMENT_UNAVAILABLE",
                "restrictionStatus" to restrictionStatus,
                "selectedCount" to packages.size,
                "appliedCount" to 0,
                "verifiedEnforcedCount" to 0,
                "failedPackages" to emptyList<String>(),
                "errorMessage" to "Device Owner admin privilege with Android N+ is required for OS-level suspension."
            )
        }

        if (packages.isEmpty()) {
            val state = if (shouldSuspend) "POLICY_CONFIGURED" else "POLICY_VERIFIED"
            prefs.edit().putString(KEY_LAST_POLICY_STATE, state).apply()
            return mapOf(
                "persisted" to true,
                "enforced" to false,
                "policyState" to state,
                "restrictionStatus" to restrictionStatus,
                "selectedCount" to 0,
                "appliedCount" to 0,
                "verifiedEnforcedCount" to 0,
                "failedPackages" to emptyList<String>()
            )
        }

        return try {
            val failed = dpm.setPackagesSuspended(admin, packages.toTypedArray(), shouldSuspend).toList()
            val verifiedCount = packages.count { pkg ->
                try {
                    dpm.isPackageSuspended(admin, pkg) == shouldSuspend
                } catch (_: Exception) {
                    false
                }
            }
            val policyState = when {
                shouldSuspend && failed.isEmpty() && verifiedCount == packages.size -> "POLICY_VERIFIED"
                shouldSuspend && verifiedCount > 0 -> "POLICY_APPLIED"
                !shouldSuspend && failed.isEmpty() && verifiedCount == packages.size -> "POLICY_VERIFIED"
                else -> "ENFORCEMENT_ERROR"
            }
            prefs.edit().putString(KEY_LAST_POLICY_STATE, policyState).apply()

            mapOf(
                "persisted" to true,
                "enforced" to (shouldSuspend && policyState == "POLICY_VERIFIED"),
                "policyState" to policyState,
                "restrictionStatus" to restrictionStatus,
                "selectedCount" to packages.size,
                "appliedCount" to (packages.size - failed.size),
                "verifiedEnforcedCount" to if (shouldSuspend) verifiedCount else 0,
                "failedPackages" to failed
            )
        } catch (e: Exception) {
            prefs.edit().putString(KEY_LAST_POLICY_STATE, "ENFORCEMENT_ERROR").apply()
            mapOf(
                "persisted" to true,
                "enforced" to false,
                "policyState" to "ENFORCEMENT_ERROR",
                "restrictionStatus" to restrictionStatus,
                "selectedCount" to packages.size,
                "appliedCount" to 0,
                "verifiedEnforcedCount" to 0,
                "failedPackages" to packages,
                "errorMessage" to (e.message ?: "DevicePolicyManager policy application failed.")
            )
        }
    }

    private fun verifySuspendedPackages(
        persistedStatus: String,
        packages: List<String>
    ): Map<String, Any> {
        val dpm = getDevicePolicyManager()
        val isOwner = isDeviceOwnerApp()
        val admin = getActiveAdminComponent(dpm)
        if (!isOwner || dpm == null || admin == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.N) {
            return mapOf(
                "policyState" to "ENFORCEMENT_UNAVAILABLE",
                "persistedStatus" to persistedStatus,
                "selectedCount" to packages.size,
                "verifiedEnforcedCount" to 0,
                "isDriftDetected" to (persistedStatus == "ACTIVE" && packages.isNotEmpty())
            )
        }
        val expectedSuspended = persistedStatus == "ACTIVE"
        var verifiedMatching = 0
        for (pkg in packages) {
            try {
                if (dpm.isPackageSuspended(admin, pkg) == expectedSuspended) {
                    verifiedMatching++
                }
            } catch (_: Exception) {
                // Leave unmatched so drift is surfaced truthfully.
            }
        }
        val isDrift = verifiedMatching != packages.size
        return mapOf(
            "policyState" to if (isDrift) "ENFORCEMENT_ERROR" else "POLICY_VERIFIED",
            "persistedStatus" to persistedStatus,
            "selectedCount" to packages.size,
            "verifiedEnforcedCount" to if (expectedSuspended) verifiedMatching else 0,
            "isDriftDetected" to isDrift
        )
    }

    private fun buildCapabilitiesMap(): Map<String, Any> {
        val isOwner = isDeviceOwnerApp()
        val hasUsage = hasUsageAccessPermission()
        val dpm = getDevicePolicyManager()
        val hasActiveAdmin = getActiveAdminComponent(dpm) != null
        val capabilityState = when {
            isOwner && hasActiveAdmin -> "SUPPORTED"
            !hasUsage -> "PERMISSION_REQUIRED"
            else -> "UNSUPPORTED"
        }
        val backendCapability = when {
            isOwner && hasActiveAdmin -> "device_owner"
            hasUsage -> "usage_access"
            else -> "unsupported"
        }
        val limitationNote = when {
            isOwner && hasActiveAdmin ->
                "Device Owner capability detected. Selected apps are only marked enforced after DevicePolicyManager suspension is applied and verified."
            isOwner && !hasActiveAdmin ->
                "Device Owner reported, but no active DeviceAdminReceiver component is registered for LearnTZ."
            hasUsage ->
                "Personal device detected with Usage Access only. Android cannot guarantee hard app blocking without Device Owner management."
            else ->
                "Personal device detected without Usage Access permission. Hard app blocking requires a fully managed Device Owner device."
        }
        return mapOf(
            "platform" to "android",
            "androidSdkInt" to Build.VERSION.SDK_INT,
            "isDeviceOwner" to isOwner,
            "hasActiveAdmin" to hasActiveAdmin,
            "hasUsageAccess" to hasUsage,
            "capabilityState" to capabilityState,
            "backendCapability" to backendCapability,
            "canGuaranteeBlocking" to (isOwner && hasActiveAdmin),
            "limitationNote" to limitationNote
        )
    }

    private fun getLaunchableApps(): List<Map<String, String>> {
        val pm = packageManager
        val intent = Intent(Intent.ACTION_MAIN, null).apply {
            addCategory(Intent.CATEGORY_LAUNCHER)
        }
        val excludedPackages = setOf(
            packageName,
            "com.android.settings",
            "com.android.dialer",
            "com.google.android.dialer",
            "com.android.emergency",
            "com.android.phone"
        )
        return try {
            pm.queryIntentActivities(intent, 0)
                .mapNotNull { resolveInfo ->
                    val appInfo = resolveInfo.activityInfo?.applicationInfo ?: return@mapNotNull null
                    val pkg = appInfo.packageName ?: return@mapNotNull null
                    if (excludedPackages.contains(pkg)) return@mapNotNull null
                    val isSystem = (appInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0 &&
                        (appInfo.flags and ApplicationInfo.FLAG_UPDATED_SYSTEM_APP) == 0
                    if (isSystem) return@mapNotNull null
                    val label = pm.getApplicationLabel(appInfo)?.toString()?.trim().orEmpty()
                    if (label.isEmpty()) return@mapNotNull null
                    mapOf("packageName" to pkg, "displayLabel" to label)
                }
                .distinctBy { it["packageName"] }
                .sortedBy { it["displayLabel"]?.lowercase() }
        } catch (_: Exception) {
            emptyList()
        }
    }
}
