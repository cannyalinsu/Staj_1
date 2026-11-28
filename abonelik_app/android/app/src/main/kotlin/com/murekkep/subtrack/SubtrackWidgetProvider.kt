package com.murekkep.subtrack

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * Ana ekran widget'ı: bu ay kalan ödeme ve sıradaki ödeme.
 * Metinler Flutter tarafında (dile uygun) hazırlanıp home_widget ile yazılır.
 */
class SubtrackWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.subtrack_widget).apply {
                setTextViewText(R.id.widget_label, widgetData.getString("label", "SUBTRACK"))
                setTextViewText(R.id.widget_amount, widgetData.getString("amount", "—"))
                setTextViewText(R.id.widget_next, widgetData.getString("next", ""))
                val locked = widgetData.getString("locked", null)
                if (locked.isNullOrEmpty()) {
                    setViewVisibility(R.id.widget_locked, View.GONE)
                } else {
                    setTextViewText(R.id.widget_locked, locked)
                    setViewVisibility(R.id.widget_locked, View.VISIBLE)
                }
                setOnClickPendingIntent(
                    R.id.widget_root,
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
                )
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
