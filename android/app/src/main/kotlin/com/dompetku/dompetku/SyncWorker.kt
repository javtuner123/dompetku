package com.dompetku.dompetku

import android.content.Context
import android.net.Uri
import androidx.work.Constraints
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import es.antonborri.home_widget.HomeWidgetBackgroundIntent

/**
 * Menunggu sampai ada internet, lalu memicu sync di Dart
 * (walau aplikasi sedang ditutup).
 */
class SyncWorker(ctx: Context, params: WorkerParameters) : Worker(ctx, params) {
    override fun doWork(): Result {
        HomeWidgetBackgroundIntent
            .getBroadcast(applicationContext, Uri.parse("dompetku://sync"))
            .send()
        return Result.success()
    }

    companion object {
        fun schedule(ctx: Context) {
            val req = OneTimeWorkRequestBuilder<SyncWorker>()
                .setConstraints(
                    Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()
                )
                .build()
            WorkManager.getInstance(ctx)
                .enqueueUniqueWork("dompetku_sync", ExistingWorkPolicy.REPLACE, req)
        }
    }
}

/**
 * Sekali sehari (sekitar pukul 07.00): memicu cek harian di Dart, mis.
 * mencatat gaji otomatis, walau aplikasi tidak dibuka.
 */
class DailyWorker(ctx: Context, params: WorkerParameters) : Worker(ctx, params) {
    override fun doWork(): Result {
        HomeWidgetBackgroundIntent
            .getBroadcast(applicationContext, Uri.parse("dompetku://daily"))
            .send()
        return Result.success()
    }

    companion object {
        fun schedule(ctx: Context) {
            val now = java.util.Calendar.getInstance()
            val next = (now.clone() as java.util.Calendar).apply {
                set(java.util.Calendar.HOUR_OF_DAY, 7)
                set(java.util.Calendar.MINUTE, 0)
                set(java.util.Calendar.SECOND, 0)
                if (!after(now)) add(java.util.Calendar.DAY_OF_YEAR, 1)
            }
            val req = androidx.work.PeriodicWorkRequestBuilder<DailyWorker>(
                1, java.util.concurrent.TimeUnit.DAYS
            )
                .setInitialDelay(
                    next.timeInMillis - now.timeInMillis,
                    java.util.concurrent.TimeUnit.MILLISECONDS
                )
                .build()
            WorkManager.getInstance(ctx).enqueueUniquePeriodicWork(
                "dompetku_daily", androidx.work.ExistingPeriodicWorkPolicy.KEEP, req
            )
        }
    }
}
