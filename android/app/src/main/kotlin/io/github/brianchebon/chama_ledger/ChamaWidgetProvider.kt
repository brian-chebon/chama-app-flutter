package io.github.brianchebon.chama_ledger

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

// The home-screen widget (app SPEC §3.13, docs/native.md): the group, the person's savings, and the next contribution
// due or what they are behind by. The app writes finished lines in the person's language through home_widget after
// each home refresh; this only draws them. Tapping it opens the app, behind the app lock when that is on.
class ChamaWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(id, views(context, widgetData))
        }
    }

    private fun views(context: Context, data: SharedPreferences): RemoteViews =
        RemoteViews(context.packageName, R.layout.chama_widget).apply {
            val title = data.getString("title", null)
            // Nothing written yet, or signed out: the app's name and a prompt to open it.
            setTextViewText(R.id.widget_title, title ?: context.getString(R.string.app_name))
            setTextViewText(R.id.widget_balance, data.getString("balance", null) ?: context.getString(R.string.widget_open_app))
            line(R.id.widget_due, data.getString("due", null))
            line(R.id.widget_updated, data.getString("updated", null))
            setOnClickPendingIntent(R.id.widget_root, HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java))
        }

    // A line with nothing to say takes no space.
    private fun RemoteViews.line(viewId: Int, text: String?) {
        setTextViewText(viewId, text ?: "")
        setViewVisibility(viewId, if (text.isNullOrEmpty()) View.GONE else View.VISIBLE)
    }
}
