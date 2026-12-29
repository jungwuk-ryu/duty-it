package com.dutyit.app.wake

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.os.Build
import com.dutyit.app.DutyBox

/**
 * Tells the account that they are up as soon as there is a line to it. Many a phone has none at
 * night, and somebody else may be about to call. Another one has this phone ring by what was changed
 * on another device: the system lets a closed app do little without a job.
 */
class WakeJob : JobService() {
    override fun onStartJob(job: JobParameters): Boolean =
        if (job.jobId == FOLLOWS) follow(job) else tell(job)

    private fun follow(job: JobParameters): Boolean {
        val done = { jobFinished(job, false) }
        when {
            WakeBridge.isAppThere -> WakeBridge.askApp(WakeCourier.SYNC, done)
            // It has an answer to bring first.
            WakeCourier.isOnItsWay -> jobFinished(job, true)
            else -> return WakeCourier.send(applicationContext, WakeCourier.SYNC, done)
        }
        return true
    }

    private fun tell(job: JobParameters): Boolean {
        if (!WakeClock(this).book.owesAnswer(System.currentTimeMillis())) return false
        if (WakeBridge.isAppThere) {
            WakeCourier.tell(this)
            return false
        }
        return WakeCourier.send(applicationContext) { jobFinished(job, stillOwes) }
    }

    override fun onStopJob(job: JobParameters): Boolean = job.jobId == FOLLOWS || stillOwes

    private val stillOwes: Boolean get() = WakeClock(this).book.owesAnswer(System.currentTimeMillis())

    companion object {
        private const val TELLS = 0x0AC1
        private const val FOLLOWS = 0x0AC2

        /** By then the one who goes at once is back. */
        private const val SOON = 40_000L

        fun plan(context: Context) {
            context.getSystemService(JobScheduler::class.java).schedule(
                JobInfo.Builder(TELLS, ComponentName(context, WakeJob::class.java))
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setMinimumLatency(SOON)
                    .setBackoffCriteria(SOON, JobInfo.BACKOFF_POLICY_LINEAR)
                    .build(),
            )
        }

        /** The roster was changed on another device, and an alarm of this one may have moved. */
        fun follow(context: Context) {
            if (DutyBox.read(context)?.ringsHere != true) return
            val job = JobInfo.Builder(FOLLOWS, ComponentName(context, WakeJob::class.java))
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) job.setExpedited(true)
            try {
                context.getSystemService(JobScheduler::class.java).schedule(job.build())
            } catch (_: IllegalArgumentException) {
                // This build has no alarms, and thus no such service.
            }
        }
    }
}
