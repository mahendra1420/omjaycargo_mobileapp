package com.omjaycargo.android

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.content.ContextCompat
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import java.util.concurrent.Executors

class LocationRestartReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_RESTART_TRACKING = "com.omjaycargo.android.ACTION_RESTART_TRACKING"
        const val ACTION_HEARTBEAT_ALARM = "com.omjaycargo.android.ACTION_HEARTBEAT_ALARM"
    }

    override fun onReceive(context: Context, intent: Intent?) {
        val appContext = context.applicationContext
        if (!LocationTrackingPrefs.isTracking(appContext)) return
        if (!LocationUploadHelper.hasForegroundLocationPermission(appContext)) return

        val action = intent?.action ?: ""
        LocationTrackingService.scheduleHeartbeatAlarm(appContext)

        var serviceStarted = false
        if (LocationUploadHelper.hasBackgroundLocationPermission(appContext)) {
            val serviceIntent = Intent(appContext, LocationTrackingService::class.java).apply {
                this.action = LocationTrackingService.ACTION_START
            }
            try {
                ContextCompat.startForegroundService(appContext, serviceIntent)
                serviceStarted = true
            } catch (_: Exception) {
                serviceStarted = false
            }
        }

        // On Android 14/15, if starting a foreground service from background is
        // deferred by OS policy, still execute the GPS check & API sync here.
        if (action == ACTION_HEARTBEAT_ALARM || !serviceStarted) {
            val pendingResult = goAsync()
            val executor = Executors.newSingleThreadExecutor()
            val fused = LocationServices.getFusedLocationProviderClient(appContext)
            try {
                fused.getCurrentLocation(Priority.PRIORITY_HIGH_ACCURACY, null)
                    .addOnSuccessListener { loc ->
                        executor.execute {
                            try {
                                if (loc != null) {
                                    LocationUploadHelper.evaluateAndSendIfNeeded(
                                        appContext,
                                        loc,
                                        isHeartbeat = true,
                                    )
                                } else {
                                    LocationUploadHelper.flushPendingQueue(appContext)
                                }
                            } finally {
                                pendingResult.finish()
                                executor.shutdown()
                            }
                        }
                    }
                    .addOnFailureListener {
                        executor.execute {
                            try {
                                LocationUploadHelper.flushPendingQueue(appContext)
                            } finally {
                                pendingResult.finish()
                                executor.shutdown()
                            }
                        }
                    }
            } catch (_: SecurityException) {
                pendingResult.finish()
                executor.shutdown()
            }
        }
    }
}
