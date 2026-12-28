package com.r0madeus.locus

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.widget.RemoteViews

/**
 * Native Android home-screen widget providing 1-tap access to Daily Note,
 * Quick Capture, and Global Search via Locus deep links.
 */
class LocusWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.locus_widget)
            views.setOnClickPendingIntent(
                R.id.widget_btn_daily,
                deepLinkIntent(context, "locus://daily", 101),
            )
            views.setOnClickPendingIntent(
                R.id.widget_btn_capture,
                deepLinkIntent(context, "locus://capture", 102),
            )
            views.setOnClickPendingIntent(
                R.id.widget_btn_search,
                deepLinkIntent(context, "locus://search", 103),
            )
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    private fun deepLinkIntent(context: Context, uri: String, reqCode: Int): PendingIntent {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(uri), context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        return PendingIntent.getActivity(
            context,
            reqCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
