package com.murekkep.gezgin

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/** Ana ekran widget'ı: bu ay yürünen mesafe. Veriyi Flutter tarafı yazar. */
class GezginWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.gezgin_widget).apply {
                setTextViewText(R.id.widget_label, widgetData.getString("label", "GEZGİN"))
                setTextViewText(R.id.widget_value, widgetData.getString("value", "0 m"))
                setTextViewText(
                    R.id.widget_detail,
                    widgetData.getString("detail", "Bu ay henüz gezi yok"),
                )
                // Dokununca uygulama açılır.
                setOnClickPendingIntent(
                    R.id.widget_root,
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
                )
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
