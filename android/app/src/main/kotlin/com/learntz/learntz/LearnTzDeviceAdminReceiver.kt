package com.learntz.learntz

import android.app.admin.DeviceAdminReceiver
import android.content.ComponentName
import android.content.Context

/**
 * Minimal DeviceAdminReceiver for LearnTZ Study Lock Device Owner mode.
 * Requests no unnecessary legacy device-admin policies; OS-level package
 * suspension requires explicit Device Owner provisioning.
 */
class LearnTzDeviceAdminReceiver : DeviceAdminReceiver() {
    companion object {
        fun componentName(context: Context): ComponentName =
            ComponentName(context, LearnTzDeviceAdminReceiver::class.java)
    }
}
