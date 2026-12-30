package io.github.aster_void.minomo

import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.os.Bundle
import android.provider.Settings
import android.view.View

class MainActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.main)
        findViewById<View>(R.id.settings).setOnClickListener {
            startActivity(Intent(Settings.ACTION_INPUT_METHOD_SETTINGS))
        }
        findViewById<View>(R.id.licenses).setOnClickListener {
            val text = assets.open("licenses.txt").bufferedReader().use { it.readText() }
            AlertDialog.Builder(this).setMessage(text).show()
        }
    }
}
