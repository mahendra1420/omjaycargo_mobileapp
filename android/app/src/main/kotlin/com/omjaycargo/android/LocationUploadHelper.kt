package com.omjaycargo.android

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.location.Address
import android.location.Geocoder
import android.location.Location
import android.os.Build
import android.util.Log
import androidx.core.content.ContextCompat
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.sqrt

internal object LocationUploadHelper {
    private val sendLock = Any()
    private val plusCodeRegex = Regex("^[23456789CFGHJMPQRVWX]{4,8}\\+[23456789CFGHJMPQRVWX]{2,}$")

    fun hasForegroundLocationPermission(context: Context): Boolean {
        val fine = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.ACCESS_FINE_LOCATION,
        ) == PackageManager.PERMISSION_GRANTED
        val coarse = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.ACCESS_COARSE_LOCATION,
        ) == PackageManager.PERMISSION_GRANTED
        return fine || coarse
    }

    fun hasBackgroundLocationPermission(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            return hasForegroundLocationPermission(context)
        }
        return ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.ACCESS_BACKGROUND_LOCATION,
        ) == PackageManager.PERMISSION_GRANTED
    }

    fun distanceMeters(lat1: Double, lng1: Double, lat2: Double, lng2: Double): Double {
        val earthRadius = 6371000.0
        val dLat = Math.toRadians(lat2 - lat1)
        val dLng = Math.toRadians(lng2 - lng1)
        val a = sin(dLat / 2) * sin(dLat / 2) +
            cos(Math.toRadians(lat1)) *
            cos(Math.toRadians(lat2)) *
            sin(dLng / 2) *
            sin(dLng / 2)
        val c = 2 * atan2(sqrt(a), sqrt(1 - a))
        return earthRadius * c
    }

    /**
     * Evaluates whether [location] satisfies the 200 m OR 30 min rule, enqueues
     * the formatted payload, and flushes pending updates to HRMS.
     * Returns `true` if a new breadcrumb was queued/processed.
     */
    fun evaluateAndSendIfNeeded(
        context: Context,
        location: Location,
        isHeartbeat: Boolean = false,
        forceSend: Boolean = false,
    ): Boolean {
        synchronized(sendLock) {
            if (!LocationTrackingPrefs.isTracking(context)) return false
            val employeeId = LocationTrackingPrefs.getEmployeeId(context) ?: return false

            val lat = location.latitude
            val lng = location.longitude
            if (lat.isNaN() || lng.isNaN() || (lat == 0.0 && lng == 0.0)) return false

            val nowMs = System.currentTimeMillis()
            val lastLat = LocationTrackingPrefs.getLastSentLat(context)
            val lastLng = LocationTrackingPrefs.getLastSentLng(context)
            val lastAtMs = LocationTrackingPrefs.getLastSentAtMs(context)
            val distanceThreshold = LocationTrackingPrefs.getDistanceThresholdMeters(context)
            val intervalMs = LocationTrackingPrefs.getIntervalMs(context)

            val shouldTrigger: Boolean = if (forceSend || lastAtMs <= 0L || lastLat == null || lastLng == null) {
                true
            } else {
                val elapsedMs = nowMs - lastAtMs
                if (elapsedMs >= intervalMs) {
                    true
                } else {
                    val movedMeters = distanceMeters(lastLat, lastLng, lat, lng)
                    if (movedMeters < distanceThreshold) {
                        false
                    } else {
                        // Reject coarse cell jumps (e.g. 800m accuracy causing 250m stationary
                        // drift), while accepting real >200m movement with urban GPS/Wi-Fi
                        // accuracy (<= 250m) or any travel exceeding the reported accuracy.
                        val accuracy = if (location.hasAccuracy()) location.accuracy.toDouble() else 0.0
                        val accepted = accuracy <= 250.0 || movedMeters >= accuracy || isHeartbeat
                        if (!accepted) {
                            Log.d(
                                "LocationUploadHelper",
                                "Skipped low-accuracy fix moved=${movedMeters.toInt()}m acc=${accuracy.toInt()}m",
                            )
                        }
                        accepted
                    }
                }
            }

            if (!shouldTrigger) {
                flushPendingQueue(context)
                return false
            }

            val address = reverseGeocode(context, lat, lng)
            val recordedAt = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US)
                .format(Date(nowMs))

            val payload = JSONObject().apply {
                val numericId = employeeId.toLongOrNull()
                if (numericId != null) {
                    put("employee_id", numericId)
                } else {
                    put("employee_id", employeeId)
                }
                put("latitude", lat)
                put("longitude", lng)
                put("address", address)
                put("recorded_at", recordedAt)
            }

            LocationTrackingPrefs.updateLastBaseline(context, lat, lng, nowMs, address)
            LocationTrackingPrefs.enqueuePoint(context, payload)
            flushPendingQueue(context)
            return true
        }
    }

    fun flushPendingQueue(context: Context) {
        synchronized(sendLock) {
            if (!LocationTrackingPrefs.isTracking(context)) return
            val endpoint = LocationTrackingPrefs.getEndpointUrl(context)
            while (true) {
                val queue = LocationTrackingPrefs.peekQueue(context)
                if (queue.isEmpty()) break
                val item = queue.first()
                val outcome = postJson(endpoint, item)
                if (outcome.shouldDequeue) {
                    LocationTrackingPrefs.popFrontQueue(context)
                    if (outcome.success) {
                        LocationTrackingPrefs.incrementSentCount(context)
                    } else if (outcome.errorMessage != null) {
                        LocationTrackingPrefs.setLastError(context, outcome.errorMessage)
                    }
                } else {
                    LocationTrackingPrefs.setLastError(
                        context,
                        outcome.errorMessage ?: "Network retry pending",
                    )
                    break
                }
            }
        }
    }

    private data class PostOutcome(
        val success: Boolean,
        val shouldDequeue: Boolean,
        val errorMessage: String? = null,
    )

    private fun postJson(endpointUrl: String, payload: JSONObject): PostOutcome {
        var conn: HttpURLConnection? = null
        return try {
            val url = URL(endpointUrl)
            conn = (url.openConnection() as HttpURLConnection).apply {
                requestMethod = "POST"
                connectTimeout = 15_000
                readTimeout = 15_000
                doInput = true
                doOutput = true
                setRequestProperty("Accept", "application/json")
                setRequestProperty("Content-Type", "application/json")
            }

            OutputStreamWriter(conn.outputStream, Charsets.UTF_8).use { writer ->
                writer.write(payload.toString())
                writer.flush()
            }

            val code = conn.responseCode
            val stream = if (code in 200..299) conn.inputStream else conn.errorStream
            val bodyText = stream?.let {
                BufferedReader(InputStreamReader(it, Charsets.UTF_8)).use { r -> r.readText() }
            } ?: ""

            if (code in 200..299) {
                val json = try {
                    JSONObject(bodyText)
                } catch (_: Exception) {
                    null
                }
                if (json != null && json.optBoolean("status", true) == false) {
                    val msg = json.optString("message", "Server rejected location update")
                    PostOutcome(success = false, shouldDequeue = true, errorMessage = msg)
                } else {
                    PostOutcome(success = true, shouldDequeue = true)
                }
            } else if (code in 400..499 && code != 408 && code != 429) {
                // Permanent client/validation error: drop poison pill so newer points flow.
                PostOutcome(
                    success = false,
                    shouldDequeue = true,
                    errorMessage = "HTTP $code: ${bodyText.take(120)}",
                )
            } else {
                PostOutcome(
                    success = false,
                    shouldDequeue = false,
                    errorMessage = "HTTP $code",
                )
            }
        } catch (e: Exception) {
            PostOutcome(
                success = false,
                shouldDequeue = false,
                errorMessage = e.localizedMessage ?: "Network error",
            )
        } finally {
            conn?.disconnect()
        }
    }

    fun reverseGeocode(context: Context, lat: Double, lng: Double): String {
        val fallback = String.format(Locale.US, "%.5f, %.5f", lat, lng)
        if (Geocoder.isPresent()) {
            try {
                val geocoder = Geocoder(context.applicationContext, Locale.getDefault())
                val addresses: List<Address>? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    var resultList: List<Address>? = null
                    val latch = CountDownLatch(1)
                    geocoder.getFromLocation(lat, lng, 1) { list ->
                        resultList = list
                        latch.countDown()
                    }
                    latch.await(5, TimeUnit.SECONDS)
                    resultList
                } else {
                    @Suppress("DEPRECATION")
                    geocoder.getFromLocation(lat, lng, 1)
                }

                val first = addresses?.firstOrNull()
                if (first != null) {
                    val formatted = formatAddress(first)
                    if (formatted.isNotBlank()) return formatted
                }
            } catch (_: Exception) {
            }
        }

        val googleFormatted = reverseGeocodeViaGoogleApi(context, lat, lng)
        if (!googleFormatted.isNullOrBlank()) return googleFormatted
        return fallback
    }

    private fun reverseGeocodeViaGoogleApi(context: Context, lat: Double, lng: Double): String? {
        var conn: HttpURLConnection? = null
        return try {
            val appInfo = context.packageManager.getApplicationInfo(
                context.packageName,
                PackageManager.GET_META_DATA,
            )
            val apiKey = appInfo.metaData?.getString("com.google.android.geo.API_KEY")?.trim()
                ?: return null
            if (apiKey.isEmpty()) return null

            val url = URL(
                "https://maps.googleapis.com/maps/api/geocode/json?latlng=$lat,$lng&key=$apiKey",
            )
            conn = (url.openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = 5_000
                readTimeout = 5_000
            }
            if (conn.responseCode !in 200..299) return null
            val bodyText = BufferedReader(InputStreamReader(conn.inputStream, Charsets.UTF_8))
                .use { it.readText() }
            val json = JSONObject(bodyText)
            val results = json.optJSONArray("results") ?: return null
            if (results.length() == 0) return null
            results.optJSONObject(0)?.optString("formatted_address")?.trim()?.ifEmpty { null }
        } catch (_: Exception) {
            null
        } finally {
            conn?.disconnect()
        }
    }

    private fun formatAddress(address: Address): String {
        val parts = listOfNotNull(
            address.thoroughfare,
            address.subLocality,
            address.locality,
            address.adminArea,
        )
        val cleaned = ArrayList<String>(3)
        for (raw in parts) {
            val part = raw.trim()
            if (part.isEmpty()) continue
            if (part.equals("Unnamed Road", ignoreCase = true)) continue
            if (plusCodeRegex.matches(part)) continue
            val exists = cleaned.any {
                it.equals(part, ignoreCase = true) ||
                    it.contains(part, ignoreCase = true)
            }
            if (!exists) cleaned.add(part)
            if (cleaned.size >= 3) break
        }
        if (cleaned.isEmpty()) {
            val line0 = address.getAddressLine(0)?.trim() ?: ""
            if (line0.isNotEmpty()) return line0
        }
        return cleaned.joinToString(", ")
    }
}
