package com.omjaycargo.android

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.location.Location
import android.os.Build
import android.os.IBinder
import android.os.Looper
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import com.google.android.gms.location.FusedLocationProviderClient
import com.google.android.gms.location.LocationCallback
import com.google.android.gms.location.LocationRequest
import com.google.android.gms.location.LocationResult
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledExecutorService
import java.util.concurrent.TimeUnit

class LocationTrackingService : Service() {
    companion object {
        const val ACTION_START = "com.omjaycargo.android.ACTION_START_TRACKING"
        const val ACTION_STOP = "com.omjaycargo.android.ACTION_STOP_TRACKING"
        const val ACTION_SYNC_NOW = "com.omjaycargo.android.ACTION_SYNC_NOW"
        const val ACTION_CHECK_NOW = "com.omjaycargo.android.ACTION_CHECK_NOW"
        private const val CHANNEL_ID = "omjay_location_tracking_channel"
        private const val NOTIFICATION_ID = 4701
        private const val HEARTBEAT_REQUEST_CODE = 4702
        private const val RESTART_REQUEST_CODE = 4703

        @Volatile
        var isServiceRunning: Boolean = false
            private set

        fun scheduleHeartbeatAlarm(context: Context) {
            if (!LocationTrackingPrefs.isTracking(context)) return
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val intent = Intent(context, LocationRestartReceiver::class.java).apply {
                action = LocationRestartReceiver.ACTION_HEARTBEAT_ALARM
            }
            val pi = PendingIntent.getBroadcast(
                context,
                HEARTBEAT_REQUEST_CODE,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            // Wake every 15 minutes so the 30-min rule stays accurate even in Doze.
            val triggerAt = System.currentTimeMillis() + 15L * 60L * 1000L
            alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pi)
        }

        fun cancelAlarms(context: Context) {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            for ((code, action) in listOf(
                HEARTBEAT_REQUEST_CODE to LocationRestartReceiver.ACTION_HEARTBEAT_ALARM,
                RESTART_REQUEST_CODE to LocationRestartReceiver.ACTION_RESTART_TRACKING,
            )) {
                val intent = Intent(context, LocationRestartReceiver::class.java).apply {
                    this.action = action
                }
                val pi = PendingIntent.getBroadcast(
                    context,
                    code,
                    intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
                alarmManager.cancel(pi)
            }
        }
    }

    private lateinit var fusedClient: FusedLocationProviderClient
    private val workerExecutor = Executors.newSingleThreadExecutor()
    private val scheduler: ScheduledExecutorService = Executors.newSingleThreadScheduledExecutor()
    private var locationUpdatesStarted = false

    private val locationCallback = object : LocationCallback() {
        override fun onLocationResult(result: LocationResult) {
            val locations = if (result.locations.isNotEmpty()) {
                result.locations
            } else {
                listOfNotNull(result.lastLocation)
            }
            if (locations.isEmpty()) return
            workerExecutor.execute {
                var anySent = false
                for (loc in locations) {
                    val sent = LocationUploadHelper.evaluateAndSendIfNeeded(
                        this@LocationTrackingService,
                        loc,
                        isHeartbeat = false,
                    )
                    if (sent) anySent = true
                }
                if (anySent) {
                    updateNotification()
                }
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        fusedClient = LocationServices.getFusedLocationProviderClient(this)
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopTrackingAndSelf()
            return START_NOT_STICKY
        }

        // Start foreground immediately to satisfy Android 12+/14+ timing rules.
        if (!startForegroundCompat()) {
            isServiceRunning = false
            stopSelf()
            return START_NOT_STICKY
        }

        if (!LocationTrackingPrefs.isTracking(this) ||
            !LocationUploadHelper.hasForegroundLocationPermission(this)
        ) {
            stopTrackingAndSelf()
            return START_NOT_STICKY
        }

        isServiceRunning = true
        ensureLocationUpdatesStarted()
        scheduleHeartbeatAlarm(this)

        when (intent?.action) {
            ACTION_SYNC_NOW -> fetchCurrentAndEvaluate(forceSend = true)
            ACTION_CHECK_NOW -> {
                workerExecutor.execute {
                    LocationUploadHelper.flushPendingQueue(this)
                }
                fetchCurrentAndEvaluate(forceSend = false)
            }
            else -> {
                workerExecutor.execute {
                    LocationUploadHelper.flushPendingQueue(this)
                }
                // Check right away in case the user already moved >200m before
                // the service started or restarted.
                fetchCurrentAndEvaluate(forceSend = false)
            }
        }

        return START_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        super.onTaskRemoved(rootIntent)
        if (!LocationTrackingPrefs.isTracking(this)) return
        val alarmManager = getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val restartIntent = Intent(this, LocationRestartReceiver::class.java).apply {
            action = LocationRestartReceiver.ACTION_RESTART_TRACKING
        }
        val pi = PendingIntent.getBroadcast(
            this,
            RESTART_REQUEST_CODE,
            restartIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        alarmManager.setAndAllowWhileIdle(
            AlarmManager.RTC_WAKEUP,
            System.currentTimeMillis() + 2000L,
            pi,
        )
    }

    override fun onDestroy() {
        isServiceRunning = false
        super.onDestroy()
        if (locationUpdatesStarted) {
            try {
                fusedClient.removeLocationUpdates(locationCallback)
            } catch (_: Exception) {
            }
            locationUpdatesStarted = false
        }
        scheduler.shutdownNow()
        workerExecutor.shutdown()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun startForegroundCompat(): Boolean {
        val notification = buildNotification()
        val fgsType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION
        } else {
            0
        }
        return try {
            ServiceCompat.startForeground(this, NOTIFICATION_ID, notification, fgsType)
            true
        } catch (_: SecurityException) {
            false
        } catch (_: Exception) {
            false
        }
    }

    private fun ensureLocationUpdatesStarted() {
        if (locationUpdatesStarted) return
        if (!LocationUploadHelper.hasForegroundLocationPermission(this)) return

        val request = LocationRequest.Builder(Priority.PRIORITY_HIGH_ACCURACY, 15_000L)
            .setMinUpdateIntervalMillis(10_000L)
            .setMinUpdateDistanceMeters(15f)
            .setWaitForAccurateLocation(false)
            .setMaxUpdateAgeMillis(15_000L)
            .build()

        try {
            fusedClient.requestLocationUpdates(
                request,
                locationCallback,
                Looper.getMainLooper(),
            )
            locationUpdatesStarted = true
        } catch (_: SecurityException) {
            stopTrackingAndSelf()
            return
        }

        scheduler.scheduleAtFixedRate(
            {
                if (!LocationTrackingPrefs.isTracking(this)) return@scheduleAtFixedRate
                // Actively sample every 60s so >200m movement is detected reliably
                // even when OEM power savers throttle background callbacks.
                fetchCurrentAndEvaluate(forceSend = false)
            },
            60L,
            60L,
            TimeUnit.SECONDS,
        )
    }

    private fun fetchCurrentAndEvaluate(forceSend: Boolean) {
        if (!LocationUploadHelper.hasForegroundLocationPermission(this)) return
        try {
            fusedClient.getCurrentLocation(Priority.PRIORITY_HIGH_ACCURACY, null)
                .addOnSuccessListener { loc ->
                    if (loc != null) {
                        processFix(loc, isHeartbeat = true, forceSend = forceSend)
                    } else {
                        fallbackBalancedLocation(forceSend)
                    }
                }
                .addOnFailureListener {
                    fallbackBalancedLocation(forceSend)
                }
        } catch (_: SecurityException) {
        }
    }

    private fun fallbackBalancedLocation(forceSend: Boolean) {
        try {
            fusedClient.getCurrentLocation(Priority.PRIORITY_BALANCED_POWER_ACCURACY, null)
                .addOnSuccessListener { loc ->
                    if (loc != null) {
                        processFix(loc, isHeartbeat = true, forceSend = forceSend)
                    } else {
                        fallbackToLastLocation(forceSend)
                    }
                }
                .addOnFailureListener {
                    fallbackToLastLocation(forceSend)
                }
        } catch (_: SecurityException) {
            fallbackToLastLocation(forceSend)
        }
    }

    private fun fallbackToLastLocation(forceSend: Boolean) {
        try {
            fusedClient.lastLocation.addOnSuccessListener { loc ->
                if (loc != null) {
                    processFix(loc, isHeartbeat = true, forceSend = forceSend)
                }
            }
        } catch (_: SecurityException) {
        }
    }

    private fun processFix(location: Location, isHeartbeat: Boolean, forceSend: Boolean) {
        workerExecutor.execute {
            val sent = LocationUploadHelper.evaluateAndSendIfNeeded(
                this,
                location,
                isHeartbeat = isHeartbeat,
                forceSend = forceSend,
            )
            if (sent) {
                updateNotification()
            }
        }
    }

    private fun stopTrackingAndSelf() {
        isServiceRunning = false
        cancelAlarms(this)
        try {
            if (locationUpdatesStarted) {
                fusedClient.removeLocationUpdates(locationCallback)
                locationUpdatesStarted = false
            }
        } catch (_: Exception) {
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Attendance GPS Tracking",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "Keeps background location tracking active during your work shift."
                setShowBadge(false)
            }
            val nm = getSystemService(NotificationManager::class.java)
            nm?.createNotificationChannel(channel)
        }
    }

    private fun buildNotification(): Notification {
        val launchIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val contentIntent = PendingIntent.getActivity(
            this,
            0,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val lastAtMs = LocationTrackingPrefs.getLastSentAtMs(this)
        val lastAddr = LocationTrackingPrefs.getLastSentAddress(this)
        val body = if (lastAtMs > 0L) {
            val timeStr = SimpleDateFormat("h:mm a", Locale.getDefault()).format(Date(lastAtMs))
            if (!lastAddr.isNullOrBlank()) {
                "Last update $timeStr • $lastAddr"
            } else {
                "Last update $timeStr (every 200m / 30 min)"
            }
        } else {
            "Active shift tracking (every 200m / 30 min)"
        }

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("OmJay Cargo • Attendance Active")
            .setContentText(body)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setContentIntent(contentIntent)
            .build()
    }

    private fun updateNotification() {
        val nm = getSystemService(NotificationManager::class.java) ?: return
        nm.notify(NOTIFICATION_ID, buildNotification())
    }
}
