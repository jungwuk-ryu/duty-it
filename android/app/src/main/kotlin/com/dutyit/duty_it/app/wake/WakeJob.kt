package com.dutyit.app.wake

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context

/**
 * Tells the account that they are up as soon as there is a line to it. Many a phone has none at
 * night, and somebody else may be about to call.
 */
class WakeJob : JobService() {
    override fun onStartJob(job: JobParameters): Boolean {
        if (!WakeClock(this).book.owesAnswer(System.currentTimeMillis())) return false
        if (WakeBridge.isAppThere) {
            WakeCourier.tell(this)
            return false
        }
        return WakeCourier.send(applicationContext) { jobFinished(job, stillOwes) }
    }

    override fun onStopJob(job: JobParameters): Boolean = stillOwes

    private val stillOwes: Boolean get() = WakeClock(this).book.owesAnswer(System.currentTimeMillis())

    companion object {
        private const val ID = 0x0AC1

        /** By then the one who goes at once is back. */
        private const val SOON = 40_000L

        fun plan(context: Context) {
            context.getSystemService(JobScheduler::class.java).schedule(
                JobInfo.Builder(ID, ComponentName(context, WakeJob::class.java))
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setMinimumLatency(SOON)
                    .setBackoffCriteria(SOON, JobInfo.BACKOFF_POLICY_LINEAR)
                    .build(),
            )
        }
    }
}
