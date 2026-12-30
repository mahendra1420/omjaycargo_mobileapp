package com.omjaycargo.android

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject

internal object LocationTrackingPrefs {
    private const val PREFS_NAME = "omjay_location_tracking"

    private const val KEY_IS_TRACKING = "is_tracking"
    private const val KEY_EMPLOYEE_ID = "employee_id"
    private const val KEY_DATE_KEY = "date_key"
    private const val KEY_ENDPOINT_URL = "endpoint_url"
    private const val KEY_STARTED_AT_MS = "started_at_ms"
    private const val KEY_DISTANCE_METERS = "distance_meters"
    private const val KEY_INTERVAL_MS = "interval_ms"
    private const val KEY_LAST_LAT = "last_lat"
    private const val KEY_LAST_LNG = "last_lng"
    private const val KEY_LAST_AT_MS = "last_at_ms"
    private const val KEY_LAST_ADDRESS = "last_address"
    private const val KEY_SENT_COUNT = "sent_count"
    private const val KEY_LAST_ERROR = "last_error"
    private const val KEY_PENDING_QUEUE = "pending_queue"

    const val DEFAULT_ENDPOINT = "https://hrms.luckyenterprise.co/api/attendance/location"
    const val DEFAULT_DISTANCE_METERS = 200.0
    const val DEFAULT_INTERVAL_MS = 30L * 60L * 1000L
    private const val MAX_QUEUE_SIZE = 500

    private val lock = Any()

    private fun prefs(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun startSession(
        context: Context,
        employeeId: String,
        dateKey: String,
        endpointUrl: String,
        startedAtMs: Long,
        distanceMeters: Double,
        intervalMs: Long,
        initialLat: Double?,
        initialLng: Double?,
        initialAddress: String?,
    ) {
        synchronized(lock) {
            val sp = prefs(context)
            val prevEmpId = sp.getString(KEY_EMPLOYEE_ID, null)
            val prevDate = sp.getString(KEY_DATE_KEY, null)
            val isSameShift = prevEmpId == employeeId && prevDate == dateKey && sp.getBoolean(KEY_IS_TRACKING, false)

            val editor = sp.edit()
                .putBoolean(KEY_IS_TRACKING, true)
                .putString(KEY_EMPLOYEE_ID, employeeId)
                .putString(KEY_DATE_KEY, dateKey)
                .putString(KEY_ENDPOINT_URL, endpointUrl.ifBlank { DEFAULT_ENDPOINT })
                .putLong(KEY_STARTED_AT_MS, startedAtMs)
                .putString(KEY_DISTANCE_METERS, distanceMeters.toString())
                .putLong(KEY_INTERVAL_MS, intervalMs)
                .putString(KEY_LAST_ERROR, "")

            if (!isSameShift) {
                editor.putInt(KEY_SENT_COUNT, 0)
                if (initialLat != null && initialLng != null && !initialLat.isNaN() && !initialLng.isNaN()) {
                    editor.putString(KEY_LAST_LAT, initialLat.toString())
                    editor.putString(KEY_LAST_LNG, initialLng.toString())
                    editor.putLong(KEY_LAST_AT_MS, startedAtMs)
                    editor.putString(KEY_LAST_ADDRESS, initialAddress ?: "")
                } else {
                    editor.remove(KEY_LAST_LAT)
                    editor.remove(KEY_LAST_LNG)
                    editor.putLong(KEY_LAST_AT_MS, 0L)
                    editor.remove(KEY_LAST_ADDRESS)
                }
            }
            editor.apply()
        }
    }

    fun stopSession(context: Context) {
        synchronized(lock) {
            prefs(context).edit()
                .putBoolean(KEY_IS_TRACKING, false)
                .remove(KEY_LAST_LAT)
                .remove(KEY_LAST_LNG)
                .putLong(KEY_LAST_AT_MS, 0L)
                .remove(KEY_LAST_ADDRESS)
                .remove(KEY_PENDING_QUEUE)
                .putInt(KEY_SENT_COUNT, 0)
                .putString(KEY_LAST_ERROR, "")
                .apply()
        }
    }

    fun isTracking(context: Context): Boolean =
        prefs(context).getBoolean(KEY_IS_TRACKING, false) &&
            !getEmployeeId(context).isNullOrBlank()

    fun getEmployeeId(context: Context): String? =
        prefs(context).getString(KEY_EMPLOYEE_ID, null)?.trim()?.ifEmpty { null }

    fun getDateKey(context: Context): String? =
        prefs(context).getString(KEY_DATE_KEY, null)?.trim()?.ifEmpty { null }

    fun getEndpointUrl(context: Context): String =
        prefs(context).getString(KEY_ENDPOINT_URL, DEFAULT_ENDPOINT) ?: DEFAULT_ENDPOINT

    fun getDistanceThresholdMeters(context: Context): Double =
        prefs(context).getString(KEY_DISTANCE_METERS, null)
            ?.toDoubleOrNull()
            ?.takeIf { !it.isNaN() && it > 0.0 }
            ?: DEFAULT_DISTANCE_METERS

    fun getIntervalMs(context: Context): Long =
        prefs(context).getLong(KEY_INTERVAL_MS, DEFAULT_INTERVAL_MS)
            .takeIf { it > 0L } ?: DEFAULT_INTERVAL_MS

    fun getLastSentLat(context: Context): Double? =
        prefs(context).getString(KEY_LAST_LAT, null)?.toDoubleOrNull()

    fun getLastSentLng(context: Context): Double? =
        prefs(context).getString(KEY_LAST_LNG, null)?.toDoubleOrNull()

    fun getLastSentAtMs(context: Context): Long =
        prefs(context).getLong(KEY_LAST_AT_MS, 0L)

    fun getLastSentAddress(context: Context): String? =
        prefs(context).getString(KEY_LAST_ADDRESS, null)?.ifEmpty { null }

    fun getSentCount(context: Context): Int =
        prefs(context).getInt(KEY_SENT_COUNT, 0)

    fun getLastError(context: Context): String? =
        prefs(context).getString(KEY_LAST_ERROR, null)?.ifEmpty { null }

    fun setLastError(context: Context, error: String?) {
        prefs(context).edit().putString(KEY_LAST_ERROR, error ?: "").apply()
    }

    fun updateLastBaseline(
        context: Context,
        lat: Double,
        lng: Double,
        atMs: Long,
        address: String,
    ) {
        synchronized(lock) {
            prefs(context).edit()
                .putString(KEY_LAST_LAT, lat.toString())
                .putString(KEY_LAST_LNG, lng.toString())
                .putLong(KEY_LAST_AT_MS, atMs)
                .putString(KEY_LAST_ADDRESS, address)
                .apply()
        }
    }

    fun incrementSentCount(context: Context) {
        synchronized(lock) {
            val sp = prefs(context)
            sp.edit()
                .putInt(KEY_SENT_COUNT, sp.getInt(KEY_SENT_COUNT, 0) + 1)
                .putString(KEY_LAST_ERROR, "")
                .apply()
        }
    }

    fun enqueuePoint(context: Context, payload: JSONObject) {
        synchronized(lock) {
            val queue = readQueueLocked(context)
            queue.put(payload)
            val trimmed = if (queue.length() > MAX_QUEUE_SIZE) {
                JSONArray().apply {
                    for (i in (queue.length() - MAX_QUEUE_SIZE) until queue.length()) {
                        put(queue.get(i))
                    }
                }
            } else {
                queue
            }
            prefs(context).edit().putString(KEY_PENDING_QUEUE, trimmed.toString()).apply()
        }
    }

    fun peekQueue(context: Context): List<JSONObject> {
        synchronized(lock) {
            val arr = readQueueLocked(context)
            val list = ArrayList<JSONObject>(arr.length())
            for (i in 0 until arr.length()) {
                arr.optJSONObject(i)?.let { list.add(it) }
            }
            return list
        }
    }

    fun popFrontQueue(context: Context) {
        synchronized(lock) {
            val arr = readQueueLocked(context)
            if (arr.length() <= 1) {
                prefs(context).edit().remove(KEY_PENDING_QUEUE).apply()
                return
            }
            val next = JSONArray()
            for (i in 1 until arr.length()) {
                next.put(arr.get(i))
            }
            prefs(context).edit().putString(KEY_PENDING_QUEUE, next.toString()).apply()
        }
    }

    fun getPendingCount(context: Context): Int {
        synchronized(lock) {
            return readQueueLocked(context).length()
        }
    }

    fun buildStatusMap(context: Context): Map<String, Any?> {
        synchronized(lock) {
            val sp = prefs(context)
            val lat = sp.getString(KEY_LAST_LAT, null)?.toDoubleOrNull()
            val lng = sp.getString(KEY_LAST_LNG, null)?.toDoubleOrNull()
            return mapOf(
                "isTracking" to isTracking(context),
                "employeeId" to getEmployeeId(context),
                "dateKey" to getDateKey(context),
                "lastSentAtMs" to getLastSentAtMs(context),
                "lastSentLat" to lat,
                "lastSentLng" to lng,
                "lastSentAddress" to getLastSentAddress(context),
                "sentCount" to getSentCount(context),
                "pendingCount" to readQueueLocked(context).length(),
                "lastError" to getLastError(context),
                "serviceRunning" to LocationTrackingService.isServiceRunning,
            )
        }
    }

    private fun readQueueLocked(context: Context): JSONArray {
        val raw = prefs(context).getString(KEY_PENDING_QUEUE, null) ?: return JSONArray()
        return try {
            JSONArray(raw)
        } catch (_: Exception) {
            JSONArray()
        }
    }
}
