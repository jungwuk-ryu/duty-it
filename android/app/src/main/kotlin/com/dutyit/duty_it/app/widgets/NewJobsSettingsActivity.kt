package com.dutyit.app.widgets

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.WindowInsets
import android.widget.CheckBox
import android.widget.RadioButton
import android.widget.RadioGroup
import android.widget.Toast
import com.dutyit.app.R

/**
 * What a new-postings widget follows. The launcher opens it when the widget is added on older
 * systems, and from the widget's own menu.
 */
class NewJobsSettingsActivity : Activity() {
    private val facilities = mapOf(
        R.id.hospitals to Facility.HOSPITAL,
        R.id.care_hospitals to Facility.CARE_HOSPITAL,
        R.id.care_facilities to Facility.CARE_FACILITY,
    )

    private var id = AppWidgetManager.INVALID_APPWIDGET_ID
    private lateinit var regions: List<Set<String>>

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setResult(RESULT_CANCELED)
        id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
        val widget = AppWidgetManager.getInstance(this)?.getAppWidgetInfo(id)?.provider
        if (widget != ComponentName(this, DuitNewJobsWidget::class.java)) return finish()

        setContentView(R.layout.widget_settings)
        keepClearOfBars(findViewById(R.id.settings))
        val conditions = Widgets(this).conditions(id)
        for ((box, facility) in facilities) {
            findViewById<CheckBox>(box).apply {
                text = facility.label
                isChecked = facility in conditions.followed
            }
        }
        regions = (listOf(conditions.regions) + Regions.choices).let { all ->
            if (conditions.regions in Regions.choices) Regions.choices else all
        }
        val group = findViewById<RadioGroup>(R.id.regions)
        regions.forEachIndexed { index, choice ->
            val button = layoutInflater.inflate(R.layout.widget_settings_region, group, false) as RadioButton
            button.id = FIRST_REGION + index
            button.text = Regions.label(choice)
            group.addView(button)
        }
        // After a rotation, what was checked then is restored over this.
        group.check(FIRST_REGION + regions.indexOf(conditions.regions))
        findViewById<View>(R.id.save).setOnClickListener { save() }
    }

    private fun save() {
        val region = findViewById<RadioGroup>(R.id.regions).checkedRadioButtonId - FIRST_REGION
        val saved = WidgetStore.of(this).choose(
            id,
            JobConditions(
                regions.getOrNull(region).orEmpty(),
                facilities.filterKeys { findViewById<CheckBox>(it).isChecked }.values.toSet(),
            ),
        )
        if (!saved) {
            Toast.makeText(this, R.string.widget_settings_save_failed, Toast.LENGTH_SHORT).show()
            return
        }
        Widgets.later(this) { refresh(hurries = true) }
        setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id))
        finish()
    }

    private fun keepClearOfBars(view: View) = view.setOnApplyWindowInsetsListener { _, insets ->
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val bars = insets.getInsets(
                WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout(),
            )
            view.setPadding(bars.left, bars.top, bars.right, bars.bottom)
        } else {
            @Suppress("DEPRECATION")
            view.setPadding(
                insets.systemWindowInsetLeft, insets.systemWindowInsetTop,
                insets.systemWindowInsetRight, insets.systemWindowInsetBottom,
            )
        }
        insets
    }

    companion object {
        private const val FIRST_REGION = 1000
    }
}
