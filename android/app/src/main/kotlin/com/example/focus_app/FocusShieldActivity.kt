package com.example.focus_app

import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import android.view.Gravity
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

class FocusShieldActivity : Activity() {
    companion object {
        const val EXTRA_BLOCKED_PACKAGE = "blockedPackage"
        const val EXTRA_TASK_TITLE = "taskTitle"
        const val EXTRA_REMAINING_MINUTES = "remainingMinutes"
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val blockedPackage = intent.getStringExtra(EXTRA_BLOCKED_PACKAGE) ?: "Ilova"
        val taskTitle = intent.getStringExtra(EXTRA_TASK_TITLE) ?: "Fokus sessiyasi"
        val remainingMinutes = intent.getIntExtra(EXTRA_REMAINING_MINUTES, 1)

        val friendlyName = when {
            blockedPackage.contains("instagram") -> "Instagram"
            blockedPackage.contains("musically") ||
                blockedPackage.contains("trill") ||
                blockedPackage.contains("aweme") -> "TikTok"
            blockedPackage.contains("youtube") -> "YouTube"
            blockedPackage.contains("telegram") ||
                blockedPackage.contains("thunderdog") -> "Telegram"
            else -> blockedPackage
        }

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.parseColor("#0C1815"))
            setPadding(64, 64, 64, 64)
        }

        val badge = TextView(this).apply {
            text = "FOKUS QALQONI FAOL"
            textSize = 13f
            setTextColor(Color.parseColor("#4FD1B5"))
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, 24)
        }

        val headline = TextView(this).apply {
            text = "$friendlyName vaqtincha yopiq"
            textSize = 24f
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, 16)
        }

        val description = TextView(this).apply {
            text = "Hozir \"$taskTitle\" vazifasiga diqqat qaratmoqdasiz. " +
                "Sessiya tugashiga taxminan $remainingMinutes daqiqa qoldi."
            textSize = 15f
            setTextColor(Color.parseColor("#C6D4CF"))
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, 40)
        }

        val backToAppButton = Button(this).apply {
            text = "Sokin Fokusga qaytish"
            setBackgroundColor(Color.parseColor("#4FD1B5"))
            setTextColor(Color.parseColor("#0C1815"))
            setPadding(36, 24, 36, 24)
            setOnClickListener {
                val mainIntent = Intent(this@FocusShieldActivity, MainActivity::class.java).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                }
                startActivity(mainIntent)
                finish()
            }
        }

        val homeButton = Button(this).apply {
            text = "Bosh ekranga chiqish"
            setBackgroundColor(Color.TRANSPARENT)
            setTextColor(Color.parseColor("#9FB4AD"))
            setPadding(24, 24, 24, 24)
            setOnClickListener {
                val homeIntent = Intent(Intent.ACTION_MAIN).apply {
                    addCategory(Intent.CATEGORY_HOME)
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK
                }
                startActivity(homeIntent)
                finish()
            }
        }

        root.addView(badge)
        root.addView(headline)
        root.addView(description)
        root.addView(backToAppButton)
        root.addView(homeButton)
        setContentView(root)
    }
}
