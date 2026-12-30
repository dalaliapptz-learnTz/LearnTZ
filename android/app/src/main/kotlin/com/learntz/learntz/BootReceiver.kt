package com.learntz.learntz

import android.app.admin.DevicePolicyManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

/**
 * Re-applies persisted LearnTZ Study Lock Device Owner restrictions after
 * device reboot so OS-level package suspension survives restarts.
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != Intent.ACTION_BOOT_COMPLETED) return
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return

        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val status = prefs.getString(KEY_RESTRICTION_STATUS, "DISABLED") ?: "DISABLED"
        if (status != "ACTIVE") return

        val packages = prefs.getStringSet(KEY_RESTRICTED_PACKAGES, emptySet())
            ?.map { it.trim() }
            ?.filter { it.isNotEmpty() && it != context.packageName }
            ?.distinct()
            ?: emptyList()
        if (packages.isEmpty()) return

        val dpm = context.getSystemService(Context.DEVICE_POLICY_SERVICE) as? DevicePolicyManager
            ?: return
        val admin = LearnTzDeviceAdminReceiver.componentName(context)
        try {
            if (!dpm.isDeviceOwnerApp(context.packageName) || !dpm.isAdminActive(admin)) {
                return
            }
            dpm.setPackagesSuspended(admin, packages.toTypedArray(), true)
        } catch (_: Exception) {
            // Fail safely on boot without crashing system broadcast dispatch.
        }
    }

    companion object {
        private const val PREFS_NAME = "learntz_study_lock_prefs"
        private const val KEY_RESTRICTION_STATUS = "restriction_status"
        private const val KEY_RESTRICTED_PACKAGES = "restricted_packages"
    }
}
