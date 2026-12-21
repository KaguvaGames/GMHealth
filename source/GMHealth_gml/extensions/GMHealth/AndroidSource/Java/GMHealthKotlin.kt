package ${YYAndroidPackageName}

// GMHealth for Android: Health Connect (androidx.health.connect) and the phone's step counter.
//
// Rules kept here:
//  - every callback is called exactly once; answers that come after shutdown are dropped;
//  - only permissions that are in the manifest (the ticked options) are ever asked for or used;
//  - no health value goes into a log, a file or an error message. One exception to "file": the step counter's own reading at
//    the first look of the day is kept in the app's private storage, because Android only counts from the last start;
//  - nothing of Health Connect is touched below Android 8 (API 26).
// Health Connect answers in coroutines; GMFunction.call is thread-safe and the runner delivers it on the game thread.

import ${YYAndroidPackageName}.GMExtWire.GMFunction

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.PermissionController
import androidx.health.connect.client.aggregate.AggregateMetric
import androidx.health.connect.client.aggregate.AggregationResult
import androidx.health.connect.client.changes.DeletionChange
import androidx.health.connect.client.changes.UpsertionChange
import androidx.health.connect.client.records.ActiveCaloriesBurnedRecord
import androidx.health.connect.client.records.DistanceRecord
import androidx.health.connect.client.records.ExerciseSessionRecord
import androidx.health.connect.client.records.FloorsClimbedRecord
import androidx.health.connect.client.records.HeartRateRecord
import androidx.health.connect.client.records.Record
import androidx.health.connect.client.records.SleepSessionRecord
import androidx.health.connect.client.records.StepsRecord
import androidx.health.connect.client.records.metadata.Device
import androidx.health.connect.client.records.metadata.Metadata
import androidx.health.connect.client.request.AggregateGroupByDurationRequest
import androidx.health.connect.client.request.AggregateGroupByPeriodRequest
import androidx.health.connect.client.request.AggregateRequest
import androidx.health.connect.client.request.ChangesTokenRequest
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.time.TimeRangeFilter
import androidx.health.connect.client.units.Energy
import androidx.health.connect.client.units.Length
import java.time.Duration
import java.time.Instant
import java.time.LocalDateTime
import java.time.Period
import java.time.ZoneId
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import kotlin.reflect.KClass
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONArray
import org.json.JSONObject

class GMHealthKotlin : GMHealthInterface {

    // The numbers of the GML enums HealthError, HealthAccess and HealthKind
    private companion object {
        const val UNSUPPORTED = -1
        const val NEEDS_UPDATE = -2
        const val NOT_IN_BUILD = -3
        const val NOT_ASKED = -4
        const val REFUSED = -5
        const val INVALID_ARGUMENT = -6
        const val BUSY = -7
        const val TOO_MUCH = -11
        const val NOT_FOUND = -12
        const val FAILED = -99

        const val ACCESS_NOT_ASKED = 0
        const val ACCESS_REFUSED = 1
        const val ACCESS_GRANTED = 2

        const val HISTORY = "android.permission.health.READ_HEALTH_DATA_HISTORY"
        const val PREFS = "gmhealth"
        const val MAX_RAW = 50000
    }

    private class Problem(val code: Int, text: String) : Exception(text)

    private class Kind(val key: String, val permission: String, val record: KClass<out Record>)

    // Class names of the health library only appear in functions that run behind the version check.
    private val kinds: List<Kind> by lazy {
        listOf(
            Kind("steps", "android.permission.health.READ_STEPS", StepsRecord::class),
            Kind("distance", "android.permission.health.READ_DISTANCE", DistanceRecord::class),
            Kind("floors_climbed", "android.permission.health.READ_FLOORS_CLIMBED", FloorsClimbedRecord::class),
            Kind("active_energy", "android.permission.health.READ_ACTIVE_CALORIES_BURNED", ActiveCaloriesBurnedRecord::class),
            Kind("workouts", "android.permission.health.READ_EXERCISE", ExerciseSessionRecord::class),
            Kind("heart_rate", "android.permission.health.READ_HEART_RATE", HeartRateRecord::class),
            Kind("sleep", "android.permission.health.READ_SLEEP", SleepSessionRecord::class))
    }
    private val writeWorkout = "android.permission.health.WRITE_EXERCISE"
    private val writeEnergy = "android.permission.health.WRITE_ACTIVE_CALORIES_BURNED"
    private val writeDistance = "android.permission.health.WRITE_DISTANCE"

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val generation = AtomicInteger(0)
    private val asking = Mutex()

    private fun activity(): Activity = RunnerActivity.CurrentActivity
    private fun context(): Context = activity().applicationContext
    private fun prefs() = context().getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    // What the build may use: the permissions in the manifest
    private val declared: Set<String> by lazy {
        try {
            val info = context().packageManager.getPackageInfo(context().packageName, PackageManager.GET_PERMISSIONS)
            info.requestedPermissions?.toSet() ?: emptySet()
        } catch (e: Exception) { emptySet() }
    }

    private fun usesStore() = kinds.any { it.permission in declared } || writeWorkout in declared

    // ------------------------------------------------------------------------------------------------------- answers

    /** Runs a request. Its result, or the problem it met, is the one answer of the callback. */
    private fun answer(callback: GMFunction, needsStore: Boolean = true, work: suspend () -> JSONObject) {
        val mine = generation.get()
        scope.launch {
            val out = JSONObject()
            try {
                if (needsStore) checkStore()
                out.put("data", work())
                out.put("error", 0).put("message", "")
            } catch (e: Throwable) {
                val (code, text) = explain(e)
                out.remove("data")
                out.put("error", code).put("message", text)
            }
            if (mine == generation.get()) callback.call(out.toString())
        }
    }

    private fun explain(e: Throwable): Pair<Int, String> {
        if (e is Problem) return Pair(e.code, e.message ?: "")
        // Health Connect's texts name records and permissions, never values
        val text = (e.javaClass.simpleName + ": " + (e.message ?: "")).take(300)
        val low = text.lowercase()
        return when {
            e is SecurityException -> Pair(REFUSED, text)
            low.contains("quota") || low.contains("rate limit") -> Pair(BUSY, "Health Connect: too many requests, try again later")
            e is IllegalArgumentException -> Pair(INVALID_ARGUMENT, text)
            else -> Pair(FAILED, text)
        }
    }

    private fun storeStatus(): Pair<Int, String> {
        if (!usesStore()) return Pair(0, "nothing of the health store is ticked in the options of the GMHealth extension")
        if (Build.VERSION.SDK_INT < 26) return Pair(0, "Health Connect needs Android 8 or newer")
        return when (HealthConnectClient.getSdkStatus(context())) {
            HealthConnectClient.SDK_AVAILABLE -> Pair(2, "")
            HealthConnectClient.SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED -> Pair(1, "the Health Connect app must be installed or updated")
            else -> Pair(0, "Health Connect is not available on this device")
        }
    }

    private fun checkStore() {
        val (status, reason) = storeStatus()
        if (status == 1) throw Problem(NEEDS_UPDATE, reason)
        if (status == 0) throw Problem(if (usesStore()) UNSUPPORTED else NOT_IN_BUILD, reason)
    }

    private fun client() = HealthConnectClient.getOrCreate(context())

    private fun kindOf(key: String): Kind {
        val k = kinds.firstOrNull { it.key == key } ?: throw Problem(INVALID_ARGUMENT, "unknown kind")
        if (k.permission !in declared) throw Problem(NOT_IN_BUILD, "$key: not ticked in the options of the GMHealth extension")
        return k
    }

    private suspend fun granted(): Set<String> = client().permissionController.getGrantedPermissions()

    private fun wasAsked(permission: String) = prefs().getBoolean("asked:$permission", false)

    private fun access(permission: String, granted: Set<String>) = when {
        permission in granted -> ACCESS_GRANTED
        wasAsked(permission) -> ACCESS_REFUSED
        else -> ACCESS_NOT_ASKED
    }

    private suspend fun need(permission: String, name: String) {
        when (access(permission, granted())) {
            ACCESS_NOT_ASKED -> throw Problem(NOT_ASKED, "$name: ask the player first (health_request_permission)")
            ACCESS_REFUSED -> throw Problem(REFUSED, "$name: the player refused")
        }
    }

    // ---------------------------------------------------------------------------------------------------------- info

    override fun __health_native_info_json(): String {
        val (status, reason) = storeStatus()
        val inBuild = JSONArray()
        for (k in kinds) if (k.permission in declared) inBuild.put(k.key)
        val history = Build.VERSION.SDK_INT >= 34 && context().checkSelfPermission(HISTORY) == PackageManager.PERMISSION_GRANTED
        val emulator = Build.HARDWARE.contains("ranchu") || Build.HARDWARE.contains("goldfish")
        return JSONObject()
            .put("source", "health_connect").put("status", status).put("reason", reason).put("os_version", Build.VERSION.RELEASE)
            .put("simulator", emulator).put("hides_refusals", false).put("history", if (history) -1 else 30)
            .put("in_build", inBuild).put("write_in_build", writeWorkout in declared)
            .put("pedometer_in_build", hasPedometerOption()).toString()
    }

    private fun hasPedometerOption() = Manifest.permission.ACTIVITY_RECOGNITION in declared &&
        metaData("gmhealth.pedometer") == "1"

    private fun metaData(name: String): String = try {
        val info = context().packageManager.getApplicationInfo(context().packageName, PackageManager.GET_META_DATA)
        info.metaData?.get(name)?.toString() ?: ""
    } catch (e: Exception) { "" }

    // --------------------------------------------------------------------------------------------------- permission

    override fun __health_native_permission(request: String, callback: GMFunction) = answer(callback) {
        val q = JSONObject(request)
        val wanted = LinkedHashSet<String>()
        val list = q.getJSONArray("kinds")
        for (i in 0 until list.length()) wanted.add(kindOf(list.getString(i)).permission)
        if (wanted.isNotEmpty() && HISTORY in declared) wanted.add(HISTORY)
        if (q.optBoolean("write") || q.optInt("write") != 0) {
            if (writeWorkout !in declared) throw Problem(NOT_IN_BUILD, "writing workouts: not ticked in the options of the GMHealth extension")
            for (p in listOf(writeWorkout, writeEnergy, writeDistance)) if (p in declared) wanted.add(p)
        }
        var asked = false
        if (q.optBoolean("ask") || q.optInt("ask") != 0) {
            val missing = wanted - granted()
            if (missing.any { it != HISTORY }) {
                asking.withLock { askPlayer(missing) }
                asked = true
            }
        }
        val now = granted()
        val read = JSONObject()
        for (k in kinds) if (k.permission in declared) read.put(k.key, access(k.permission, now))
        JSONObject().put("read", read).put("write", if (writeWorkout in declared) access(writeWorkout, now) else -1).put("asked_now", asked)
    }

    /** Shows Health Connect's own screen and waits until the player leaves it */
    private suspend fun askPlayer(permissions: Set<String>) {
        val done = CompletableDeferred<Unit>()
        GMHealth.expect { done.complete(Unit) }
        Handler(Looper.getMainLooper()).post {
            try {
                if (Build.VERSION.SDK_INT >= 34) activity().requestPermissions(permissions.toTypedArray(), GMHealth.REQUEST_CODE)
                else {
                    val contract = PermissionController.createRequestPermissionResultContract()
                    activity().startActivityForResult(contract.createIntent(context(), permissions), GMHealth.REQUEST_CODE)
                }
            } catch (e: Exception) { done.completeExceptionally(e) }
        }
        done.await()
        val edit = prefs().edit()
        for (p in permissions) edit.putBoolean("asked:$p", true)
        edit.apply()
    }

    // -------------------------------------------------------------------------------------------------------- times

    private fun instant(seconds: Double): Instant = Instant.ofEpochMilli(Math.round(seconds * 1000))
    private fun seconds(t: Instant): Double = t.epochSecond + t.nano / 1000000 / 1000.0
    private fun zone(): ZoneId = ZoneId.systemDefault()

    // ------------------------------------------------------------------------------------------------------- totals

    private fun metricsOf(key: String): Set<AggregateMetric<*>> = when (key) {
        "steps" -> setOf(StepsRecord.COUNT_TOTAL)
        "distance" -> setOf(DistanceRecord.DISTANCE_TOTAL)
        "floors_climbed" -> setOf(FloorsClimbedRecord.FLOORS_CLIMBED_TOTAL)
        "active_energy" -> setOf(ActiveCaloriesBurnedRecord.ACTIVE_CALORIES_TOTAL)
        "heart_rate" -> setOf(HeartRateRecord.BPM_AVG, HeartRateRecord.BPM_MIN, HeartRateRecord.BPM_MAX)
        else -> throw Problem(INVALID_ARGUMENT, "this kind has no totals")
    }

    private fun bucket(key: String, from: Double, r: AggregationResult): JSONObject? {
        val o = JSONObject().put("from", from).put("lowest", 0).put("highest", 0)
        when (key) {
            "steps" -> o.put("value", r[StepsRecord.COUNT_TOTAL] ?: return null)
            "distance" -> o.put("value", (r[DistanceRecord.DISTANCE_TOTAL] ?: return null).inMeters)
            "floors_climbed" -> o.put("value", r[FloorsClimbedRecord.FLOORS_CLIMBED_TOTAL] ?: return null)
            "active_energy" -> o.put("value", (r[ActiveCaloriesBurnedRecord.ACTIVE_CALORIES_TOTAL] ?: return null).inKilocalories)
            else -> o.put("value", r[HeartRateRecord.BPM_AVG] ?: return null)
                .put("lowest", r[HeartRateRecord.BPM_MIN] ?: 0).put("highest", r[HeartRateRecord.BPM_MAX] ?: 0)
        }
        return o
    }

    override fun __health_native_totals(request: String, callback: GMFunction) = answer(callback) {
        val q = JSONObject(request)
        val kind = kindOf(q.getString("kind"))
        val metrics = metricsOf(kind.key)
        need(kind.permission, kind.key)
        val from = q.getDouble("from")
        val to = q.getDouble("to")
        val per = q.getInt("per")
        val out = JSONArray()
        if (q.optBoolean("ignore_typed") || q.optInt("ignore_typed") != 0) {
            // Health Connect's own totals can't leave typed entries out: add up without them, but only when there are any
            val raw = readRaw(kind, from, to)
            if (raw.any { it.getBoolean("typed") }) return@answer JSONObject().put("buckets", addUp(kind.key, raw, from, to, per))
        }
        when (per) {
            0 -> bucket(kind.key, from, client().aggregate(AggregateRequest(metrics, TimeRangeFilter.between(instant(from), instant(to)))))?.let { out.put(it) }
            1 -> for (g in client().aggregateGroupByDuration(AggregateGroupByDurationRequest(metrics, TimeRangeFilter.between(instant(from), instant(to)), Duration.ofHours(1))))
                bucket(kind.key, seconds(g.startTime), g.result)?.let { out.put(it) }
            else -> {
                val a = LocalDateTime.ofInstant(instant(from), zone())
                val b = LocalDateTime.ofInstant(instant(to), zone())
                for (g in client().aggregateGroupByPeriod(AggregateGroupByPeriodRequest(metrics, TimeRangeFilter.between(a, b), Period.ofDays(1))))
                    bucket(kind.key, seconds(g.startTime.atZone(zone()).toInstant()), g.result)?.let { out.put(it) }
            }
        }
        JSONObject().put("buckets", out)
    }

    /** Totals without typed entries. Several apps may have counted the same walk: in each hour the app that counted most is
     *  taken, never the sum of the apps. */
    private fun addUp(key: String, raw: List<JSONObject>, from: Double, to: Double, per: Int): JSONArray {
        val starts = ArrayList<Double>()
        when (per) {
            0 -> starts.add(from)
            1 -> { var t = from; while (t < to) { starts.add(t); t += 3600 } }
            else -> {
                var day = instant(from).atZone(zone())
                while (seconds(day.toInstant()) < to) { starts.add(seconds(day.toInstant())); day = day.plusDays(1) }
            }
        }
        fun indexOf(t: Double): Int { val i = starts.binarySearch(t); return if (i >= 0) i else -i - 2 }
        val clean = raw.filter { !it.getBoolean("typed") }
        val out = JSONArray()
        if (key == "heart_rate") {
            for ((i, list) in clean.groupBy { indexOf(it.getDouble("from")) }.toSortedMap()) {
                if (i < 0) continue
                val v = list.map { it.getDouble("value") }
                out.put(JSONObject().put("from", starts[i]).put("value", v.average()).put("lowest", v.min()).put("highest", v.max()))
            }
            return out
        }
        val hours = HashMap<Pair<Int, Int>, HashMap<String, Double>>() // (bucket, hour in it) -> app -> amount
        for (s in clean) {
            val a = s.getDouble("from")
            val b = s.getDouble("to")
            var t = maxOf(a, from)
            val end = minOf(b, to)
            var guard = 0
            do {
                val i = indexOf(t)
                if (i < 0 || i >= starts.size) break
                val hour = ((t - starts[i]) / 3600).toInt()
                val next = minOf(end, starts[i] + (hour + 1) * 3600.0, if (i + 1 < starts.size) starts[i + 1] else to)
                val share = if (b > a) maxOf(0.0, next - t) / (b - a) else 1.0
                val apps = hours.getOrPut(Pair(i, hour)) { HashMap() }
                apps[s.getString("package")] = (apps[s.getString("package")] ?: 0.0) + s.getDouble("value") * share
                t = next
            } while (t < end && ++guard < 10000)
        }
        val sums = java.util.TreeMap<Int, Double>()
        for ((k, apps) in hours) sums[k.first] = (sums[k.first] ?: 0.0) + (apps.values.maxOrNull() ?: 0.0)
        for ((i, v) in sums) out.put(JSONObject().put("from", starts[i]).put("value", v).put("lowest", 0).put("highest", 0))
        return out
    }

    // ------------------------------------------------------------------------------------------------------ samples

    private fun sample(kind: String, uid: String, from: Instant, to: Instant, value: Double, m: Metadata): JSONObject {
        val pack = m.dataOrigin.packageName
        return JSONObject().put("kind", kind).put("uid", uid).put("from", seconds(from)).put("to", seconds(to)).put("value", value)
            .put("typed", m.recordingMethod == Metadata.RECORDING_METHOD_MANUAL_ENTRY).put("mine", pack == context().packageName)
            .put("app", appName(pack)).put("package", pack)
    }

    private val appNames = java.util.concurrent.ConcurrentHashMap<String, String>()
    private fun appName(pack: String): String = appNames.getOrPut(pack) {
        try {
            val pm = context().packageManager
            pm.getApplicationLabel(pm.getApplicationInfo(pack, 0)).toString()
        } catch (e: Exception) { pack }
    }

    private fun minutes(a: Instant, b: Instant) = Duration.between(a, b).toMillis() / 60000.0

    /** One record as samples. A heart rate record and a night hold many: their uids are "<uid of the record>#<number>" */
    private fun samplesOf(r: Record): List<JSONObject> = when (r) {
        is StepsRecord -> listOf(sample("steps", r.metadata.id, r.startTime, r.endTime, r.count.toDouble(), r.metadata))
        is DistanceRecord -> listOf(sample("distance", r.metadata.id, r.startTime, r.endTime, r.distance.inMeters, r.metadata))
        is FloorsClimbedRecord -> listOf(sample("floors_climbed", r.metadata.id, r.startTime, r.endTime, r.floors, r.metadata))
        is ActiveCaloriesBurnedRecord -> listOf(sample("active_energy", r.metadata.id, r.startTime, r.endTime, r.energy.inKilocalories, r.metadata))
        is ExerciseSessionRecord -> listOf(sample("workouts", r.metadata.id, r.startTime, r.endTime, minutes(r.startTime, r.endTime), r.metadata)
            .put("workout", workoutFrom(r.exerciseType)).put("title", r.title ?: ""))
        is HeartRateRecord -> r.samples.mapIndexed { i, s ->
            sample("heart_rate", r.metadata.id + "#" + i, s.time, s.time, s.beatsPerMinute.toDouble(), r.metadata) }
        is SleepSessionRecord ->
            if (r.stages.isEmpty()) listOf(sample("sleep", r.metadata.id, r.startTime, r.endTime, minutes(r.startTime, r.endTime), r.metadata).put("stage", 1))
            else r.stages.mapIndexed { i, s ->
                sample("sleep", r.metadata.id + "#" + i, s.startTime, s.endTime, minutes(s.startTime, s.endTime), r.metadata).put("stage", stage(s.stage)) }
        else -> emptyList()
    }

    private fun stage(s: Int) = when (s) {
        SleepSessionRecord.STAGE_TYPE_AWAKE, SleepSessionRecord.STAGE_TYPE_AWAKE_IN_BED, SleepSessionRecord.STAGE_TYPE_OUT_OF_BED -> 2
        SleepSessionRecord.STAGE_TYPE_LIGHT -> 3
        SleepSessionRecord.STAGE_TYPE_DEEP -> 4
        SleepSessionRecord.STAGE_TYPE_REM -> 5
        else -> 1
    }

    private fun touches(s: JSONObject, from: Double, to: Double): Boolean {
        val a = s.getDouble("from")
        val b = s.getDouble("to")
        return a < to && (b > from || a >= from)
    }

    /** Health Connect finds records by their start: a day more in front catches a night or a long walk */
    private fun around(from: Double, to: Double) = TimeRangeFilter.between(instant(from - 86400), instant(to))

    private suspend fun readRaw(kind: Kind, from: Double, to: Double): List<JSONObject> {
        val out = ArrayList<JSONObject>()
        var page: String? = null
        do {
            val r = client().readRecords(ReadRecordsRequest(kind.record, around(from, to), emptySet(), true, 1000, page))
            for (rec in r.records) for (s in samplesOf(rec)) if (touches(s, from, to)) out.add(s)
            if (out.size > MAX_RAW) throw Problem(TOO_MUCH, "too many entries to leave the typed ones out: ask for a shorter time")
            page = r.pageToken
        } while (!page.isNullOrEmpty())
        return out
    }

    override fun __health_native_samples(request: String, callback: GMFunction) = answer(callback) {
        val q = JSONObject(request)
        val kind = kindOf(q.getString("kind"))
        need(kind.permission, kind.key)
        val from = q.getDouble("from")
        val to = q.getDouble("to")
        val limit = q.optInt("limit", 1000).coerceIn(1, 5000)
        val skipTyped = q.optBoolean("ignore_typed") || q.optInt("ignore_typed") != 0
        val newest = q.optBoolean("newest") || q.optInt("newest") != 0
        val found = ArrayList<JSONObject>()
        var page: String? = null
        do {
            val r = client().readRecords(ReadRecordsRequest(kind.record, around(from, to), emptySet(), !newest, 1000, page))
            for (rec in r.records) for (s in samplesOf(rec))
                if (touches(s, from, to) && !(skipTyped && s.getBoolean("typed"))) found.add(s)
            page = r.pageToken
        } while (!page.isNullOrEmpty() && found.size <= limit)
        if (newest) found.sortByDescending { it.getDouble("from") } else found.sortBy { it.getDouble("from") }
        val out = JSONArray()
        for (s in found.take(limit)) out.put(s)
        JSONObject().put("samples", out).put("more", found.size > limit)
    }

    // ------------------------------------------------------------------------------------------------------ changes

    override fun __health_native_changes(request: String, callback: GMFunction) = answer(callback) {
        val q = JSONObject(request)
        val list = q.getJSONArray("kinds")
        val wanted = (0 until list.length()).map { kindOf(list.getString(it)) }
        val now = granted()
        for (k in wanted) if (k.permission !in now) need(k.permission, k.key)
        val fresh = suspend { client().getChangesToken(ChangesTokenRequest(wanted.map { it.record }.toSet())) }
        var token = q.optString("token")
        val out = JSONObject().put("expired", false).put("more", false)
        val added = JSONArray()
        val removed = JSONArray()
        if (token.isEmpty()) token = fresh()
        else {
            var pages = 0
            while (true) {
                val r = client().getChanges(token)
                if (r.changesTokenExpired) {
                    out.put("expired", true)
                    token = fresh()
                    break
                }
                for (c in r.changes) {
                    if (c is UpsertionChange) for (s in samplesOf(c.record)) added.put(s)
                    if (c is DeletionChange) removed.put(c.recordId)
                }
                token = r.nextChangesToken
                if (!r.hasMore) break
                if (++pages >= 10 || added.length() >= 5000) { out.put("more", true); break }
            }
        }
        out.put("token", token).put("added", added).put("removed", removed)
    }

    // ----------------------------------------------------------------------------------------------------- workouts

    private val workouts = listOf(
        0 to ExerciseSessionRecord.EXERCISE_TYPE_OTHER_WORKOUT, 2 to ExerciseSessionRecord.EXERCISE_TYPE_WALKING,
        3 to ExerciseSessionRecord.EXERCISE_TYPE_RUNNING, 3 to ExerciseSessionRecord.EXERCISE_TYPE_RUNNING_TREADMILL,
        4 to ExerciseSessionRecord.EXERCISE_TYPE_HIKING, 5 to ExerciseSessionRecord.EXERCISE_TYPE_BIKING,
        5 to ExerciseSessionRecord.EXERCISE_TYPE_BIKING_STATIONARY, 6 to ExerciseSessionRecord.EXERCISE_TYPE_DANCING,
        7 to ExerciseSessionRecord.EXERCISE_TYPE_YOGA, 8 to ExerciseSessionRecord.EXERCISE_TYPE_STRENGTH_TRAINING,
        8 to ExerciseSessionRecord.EXERCISE_TYPE_WEIGHTLIFTING, 9 to ExerciseSessionRecord.EXERCISE_TYPE_HIGH_INTENSITY_INTERVAL_TRAINING,
        10 to ExerciseSessionRecord.EXERCISE_TYPE_STAIR_CLIMBING, 10 to ExerciseSessionRecord.EXERCISE_TYPE_STAIR_CLIMBING_MACHINE,
        11 to ExerciseSessionRecord.EXERCISE_TYPE_SWIMMING_POOL, 11 to ExerciseSessionRecord.EXERCISE_TYPE_SWIMMING_OPEN_WATER,
        12 to ExerciseSessionRecord.EXERCISE_TYPE_ROWING, 12 to ExerciseSessionRecord.EXERCISE_TYPE_ROWING_MACHINE,
        13 to ExerciseSessionRecord.EXERCISE_TYPE_BOXING, 14 to ExerciseSessionRecord.EXERCISE_TYPE_MARTIAL_ARTS,
        15 to ExerciseSessionRecord.EXERCISE_TYPE_TENNIS, 16 to ExerciseSessionRecord.EXERCISE_TYPE_SOCCER,
        17 to ExerciseSessionRecord.EXERCISE_TYPE_BASKETBALL, 18 to ExerciseSessionRecord.EXERCISE_TYPE_ROCK_CLIMBING,
        19 to ExerciseSessionRecord.EXERCISE_TYPE_SKATING, 19 to ExerciseSessionRecord.EXERCISE_TYPE_ICE_SKATING)

    private fun workoutFrom(theirs: Int) = workouts.firstOrNull { it.second == theirs }?.first ?: 0

    /** Health Connect has no kind for games: HealthWorkout.Game is saved as "other workout" */
    private fun workoutTo(ours: Int) = workouts.firstOrNull { it.first == ours }?.second ?: ExerciseSessionRecord.EXERCISE_TYPE_OTHER_WORKOUT

    override fun __health_native_workout_write(request: String, callback: GMFunction) = answer(callback) {
        if (writeWorkout !in declared) throw Problem(NOT_IN_BUILD, "writing workouts: not ticked in the options of the GMHealth extension")
        need(writeWorkout, "writing workouts")
        val q = JSONObject(request)
        val a = instant(q.getDouble("from"))
        val b = instant(q.getDouble("to"))
        val offA = zone().rules.getOffset(a)
        val offB = zone().rules.getOffset(b)
        val device = Device(type = Device.TYPE_PHONE)
        val title = q.optString("title")
        val uid = client().insertRecords(listOf(ExerciseSessionRecord(startTime = a, startZoneOffset = offA, endTime = b, endZoneOffset = offB,
            metadata = Metadata.activelyRecorded(device), exerciseType = workoutTo(q.optInt("workout")), title = title.ifEmpty { null }))).recordIdsList.first()
        // Its energy and distance are records of their own. Their names hold the uid, so that deleting the workout finds them.
        val now = granted()
        var energy = false
        var distance = false
        if (q.optDouble("energy", 0.0) > 0 && writeEnergy in now) try {
            client().insertRecords(listOf(ActiveCaloriesBurnedRecord(a, offA, b, offB, Energy.kilocalories(q.getDouble("energy")),
                Metadata.activelyRecorded(device, "gmhealth-energy-$uid"))))
            energy = true
        } catch (e: Exception) { }
        if (q.optDouble("distance", 0.0) > 0 && writeDistance in now) try {
            client().insertRecords(listOf(DistanceRecord(a, offA, b, offB, Length.meters(q.getDouble("distance")),
                Metadata.activelyRecorded(device, "gmhealth-distance-$uid"))))
            distance = true
        } catch (e: Exception) { }
        JSONObject().put("uid", uid).put("saved_energy", energy).put("saved_distance", distance)
    }

    override fun __health_native_workout_delete(uid: String, callback: GMFunction) = answer(callback) {
        if (writeWorkout !in declared) throw Problem(NOT_IN_BUILD, "writing workouts: not ticked in the options of the GMHealth extension")
        need(writeWorkout, "writing workouts")
        val mine = try { client().readRecord(ExerciseSessionRecord::class, uid).record.metadata.dataOrigin.packageName == context().packageName }
                   catch (e: Exception) { false }
        if (!mine) throw Problem(NOT_FOUND, "no workout of this game has that uid")
        val now = granted()
        if (writeEnergy in now) try { client().deleteRecords(ActiveCaloriesBurnedRecord::class, emptyList(), listOf("gmhealth-energy-$uid")) } catch (e: Exception) { }
        if (writeDistance in now) try { client().deleteRecords(DistanceRecord::class, emptyList(), listOf("gmhealth-distance-$uid")) } catch (e: Exception) { }
        client().deleteRecords(ExerciseSessionRecord::class, listOf(uid), emptyList())
        JSONObject()
    }

    // ------------------------------------------------------------------------------------------------- step counter

    override fun __health_native_pedometer(request: String, callback: GMFunction) = answer(callback, false) {
        if (!hasPedometerOption()) throw Problem(NOT_IN_BUILD, "the phone's step counter: not ticked in the options of the GMHealth extension")
        val q = JSONObject(request)
        val manager = context().getSystemService(Context.SENSOR_SERVICE) as SensorManager
        val sensor = manager.getDefaultSensor(Sensor.TYPE_STEP_COUNTER) ?: throw Problem(UNSUPPORTED, "this phone has no step counter")
        val permission = Manifest.permission.ACTIVITY_RECOGNITION
        fun allowed() = Build.VERSION.SDK_INT < 29 || context().checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED
        if (!allowed()) {
            if (!(q.optBoolean("ask") || q.optInt("ask") != 0)) {
                if (wasAsked(permission)) throw Problem(REFUSED, "step counter: the player refused")
                throw Problem(NOT_ASKED, "step counter: the player has not been asked")
            }
            asking.withLock {
                val done = CompletableDeferred<Unit>()
                GMHealth.expect { done.complete(Unit) }
                Handler(Looper.getMainLooper()).post {
                    try { activity().requestPermissions(arrayOf(permission), GMHealth.REQUEST_CODE) } catch (e: Exception) { done.completeExceptionally(e) }
                }
                done.await()
                prefs().edit().putBoolean("asked:$permission", true).apply()
            }
            if (!allowed()) throw Problem(REFUSED, "step counter: the player refused")
        }
        val count = readCounter(manager, sensor) ?: throw Problem(FAILED, "the step counter gave no reading yet: walk a few steps and try again")
        countToday(count, q.getDouble("day"))
    }

    /** One reading: steps since the phone was started. null when none came in 5 seconds */
    private suspend fun readCounter(manager: SensorManager, sensor: Sensor): Double? {
        val result = CompletableDeferred<Double?>()
        val first = AtomicBoolean(true)
        val listener = object : SensorEventListener {
            override fun onSensorChanged(e: SensorEvent) { if (first.getAndSet(false)) result.complete(e.values[0].toDouble()) }
            override fun onAccuracyChanged(s: Sensor?, accuracy: Int) { }
        }
        val handler = Handler(Looper.getMainLooper())
        if (!manager.registerListener(listener, sensor, SensorManager.SENSOR_DELAY_NORMAL, handler)) return null
        handler.postDelayed({ if (first.getAndSet(false)) result.complete(null) }, 5000)
        try { return result.await() } finally { manager.unregisterListener(listener) }
    }

    /** Android only tells the steps since the phone was started. The first look of a day is the zero of that day. */
    @Synchronized
    private fun countToday(count: Double, day: Double): JSONObject {
        val p = prefs()
        val now = System.currentTimeMillis() / 1000.0
        val started = now - SystemClock.elapsedRealtime() / 1000.0
        var base = p.getFloat("walk_base", 0f).toDouble()
        var kept = p.getFloat("walk_kept", 0f).toDouble()
        var since = p.getLong("walk_since", 0L).toDouble()
        val last = p.getFloat("walk_last", 0f).toDouble()
        if (p.getLong("walk_day", 0L).toDouble() != day) {
            kept = 0.0
            if (started >= day) { base = 0.0; since = started } // started today: everything it counted is of today
            else { base = count; since = now }
        } else if (count < last) { kept += last - base; base = 0.0 }  // the phone was started again meanwhile
        p.edit().putLong("walk_day", day.toLong()).putFloat("walk_base", base.toFloat()).putFloat("walk_kept", kept.toFloat())
            .putLong("walk_since", since.toLong()).putFloat("walk_last", count.toFloat()).apply()
        return JSONObject().put("steps", Math.round(kept + count - base)).put("distance", -1).put("floors_climbed", -1)
            .put("since", since.toLong()).put("whole_day", false)
    }

    // ------------------------------------------------------------------------------------------------------ the rest

    /** Health Connect's own screen; when the app is missing or old: its page in the Play Store */
    override fun __health_native_open_settings(): Boolean {
        val list = ArrayList<Intent>()
        if (Build.VERSION.SDK_INT >= 26) {
            val status = HealthConnectClient.getSdkStatus(context())
            if (status == HealthConnectClient.SDK_AVAILABLE) {
                if (Build.VERSION.SDK_INT >= 34) list.add(Intent("android.health.connect.action.MANAGE_HEALTH_PERMISSIONS").putExtra(Intent.EXTRA_PACKAGE_NAME, context().packageName))
                list.add(HealthConnectClient.getHealthConnectManageDataIntent(context()))
            } else if (status == HealthConnectClient.SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED)
                list.add(Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=com.google.android.apps.healthdata&url=healthconnect%3A%2F%2Fonboarding"))
                    .setPackage("com.android.vending").putExtra("overlay", true).putExtra("callerId", context().packageName))
        }
        list.add(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context().packageName, null)))
        for (i in list) try { activity().startActivity(i); return true } catch (e: Exception) { }
        return false
    }

    override fun __health_native_shutdown() { generation.incrementAndGet() }
}
