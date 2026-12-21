package com.kaguva.gmhealthseed

// Puts made-up entries into Health Connect ON AN EMULATOR, for the [store] checks of GMHealth's self-test, or deletes them.
// It refuses to run on a real phone. The entries: see seed() and "store: seed" in scr_gh_tests.gml.
//   adb install -r app-release.apk         (without -g: Health Connect's totals only count apps on the player's list of data sources,
//                                          and an app gets on it when the player allows it on the permission screen)
//   adb shell am start -n com.kaguva.gmhealthseed/.MainActivity          (add --ez clear true to delete them again)
//   adb logcat -d -s GMHealthSeed                                        prints "SEED OK"

import android.app.Activity
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.util.Log
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.records.*
import androidx.health.connect.client.records.metadata.Device
import androidx.health.connect.client.records.metadata.Metadata
import androidx.health.connect.client.time.TimeRangeFilter
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

class MainActivity : Activity() {
    override fun onCreate(saved: Bundle?) {
        super.onCreate(saved)
        if (!(Build.HARDWARE.contains("ranchu") || Build.HARDWARE.contains("goldfish"))) { Log.i(TAG, "SEED REFUSED: not an emulator"); finish(); return }
        val wanted = packageManager.getPackageInfo(packageName, PackageManager.GET_PERMISSIONS).requestedPermissions!!.filter { it.startsWith("android.permission.health.") }
        val missing = wanted.filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
        if (missing.isEmpty()) work() else requestPermissions(missing.toTypedArray(), 1)
    }

    override fun onRequestPermissionsResult(code: Int, names: Array<out String>, results: IntArray) { work() }

    private fun work() {
        CoroutineScope(Dispatchers.IO).launch {
            try {
                val c = HealthConnectClient.getOrCreate(applicationContext)
                val all = TimeRangeFilter.after(Instant.now().minusSeconds(20 * 86400))
                for (r in listOf(StepsRecord::class, FloorsClimbedRecord::class, HeartRateRecord::class, SleepSessionRecord::class)) c.deleteRecords(r, all)
                if (!intent.getBooleanExtra("clear", false)) seed(c)
                Log.i(TAG, "SEED OK")
            } catch (e: Exception) { Log.i(TAG, "SEED FAILED $e") }
            finish()
        }
    }

    private suspend fun seed(c: HealthConnectClient) {
        val zone = ZoneId.systemDefault()
        val auto = Metadata.autoRecorded(Device(type = Device.TYPE_PHONE))
        val list = ArrayList<Record>()
        for (back in 1L..3L) {
            val day = LocalDate.now().minusDays(back)
            fun at(h: Int, m: Int = 0): Instant = day.atTime(h, m).atZone(zone).toInstant()
            fun off(t: Instant) = zone.rules.getOffset(t)
            for (i in 0 until 8) list.add(StepsRecord(at(9 + i), off(at(9 + i)), at(9 + i, 30), off(at(9 + i)), 500, auto))
            list.add(StepsRecord(at(20), off(at(20)), at(20, 30), off(at(20)), 1111, Metadata.manualEntry()))
            list.add(FloorsClimbedRecord(at(12), off(at(12)), at(12, 10), off(at(12)), 3.0, auto))
            list.add(HeartRateRecord(at(10), off(at(10)), at(10, 21), off(at(10)),
                listOf(60L, 70L, 80L).mapIndexed { i, v -> HeartRateRecord.Sample(at(10, i * 10), v) }, auto))
            val bed = day.minusDays(1).atTime(23, 0).atZone(zone).toInstant()
            val stages = listOf(0 to SleepSessionRecord.STAGE_TYPE_LIGHT, 180 to SleepSessionRecord.STAGE_TYPE_DEEP, 270 to SleepSessionRecord.STAGE_TYPE_AWAKE,
                300 to SleepSessionRecord.STAGE_TYPE_REM, 480 to 0)
            list.add(SleepSessionRecord(startTime = bed, startZoneOffset = off(bed), endTime = at(7), endZoneOffset = off(at(7)), metadata = auto,
                stages = stages.zipWithNext { a, b -> SleepSessionRecord.Stage(bed.plusSeconds(a.first * 60L), bed.plusSeconds(b.first * 60L), a.second) }))
        }
        c.insertRecords(list)
    }

    private companion object { const val TAG = "GMHealthSeed" }
}
