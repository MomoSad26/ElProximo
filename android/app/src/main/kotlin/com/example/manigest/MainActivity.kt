package com.example.manigest

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.database.Cursor
import android.net.Uri
import android.provider.ContactsContract
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "elproximo/native"
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingPickResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "contacts.pick" -> {
                    pendingPickResult = result
                    if (hasContactsPermission()) launchContactPicker()
                    else { pendingPermissionResult = result; requestPermissions(arrayOf(Manifest.permission.READ_CONTACTS), 4101) }
                }
                "contacts.importAll" -> {
                    if (hasContactsPermission()) result.success(readContacts())
                    else { pendingPermissionResult = result; requestPermissions(arrayOf(Manifest.permission.READ_CONTACTS), 4101) }
                }
                "shareText" -> {
                    val text = call.argument<String>("text") ?: ""
                    val intent = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
                    startActivity(Intent.createChooser(intent, "Compartir con")); result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun hasContactsPermission() = ContextCompat.checkSelfPermission(this, Manifest.permission.READ_CONTACTS) == PackageManager.PERMISSION_GRANTED

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != 4101) return
        val result = pendingPermissionResult ?: return
        pendingPermissionResult = null
        if (grantResults.firstOrNull() != PackageManager.PERMISSION_GRANTED) {
            pendingPickResult = null
            result.error("contacts_permission", "Se necesita permiso para leer los contactos.", null)
            return
        }
        if (pendingPickResult === result) launchContactPicker() else result.success(readContacts())
    }

    private fun launchContactPicker() {
        try { startActivityForResult(Intent(Intent.ACTION_PICK, ContactsContract.CommonDataKinds.Phone.CONTENT_URI), 4102) }
        catch (error: Exception) { pendingPickResult?.error("contacts_picker", error.message, null); pendingPickResult = null }
    }

    @Deprecated("Deprecated in Android API, retained for FlutterActivity result forwarding")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 4102) return
        val result = pendingPickResult ?: return
        pendingPickResult = null
        if (resultCode != RESULT_OK || data?.data == null) { result.success(null); return }
        val cursor = contentResolver.query(data.data!!, arrayOf(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME, ContactsContract.CommonDataKinds.Phone.NUMBER), null, null, null)
        result.success(cursor?.use { if (it.moveToFirst()) mapOf("name" to it.getString(0), "phone" to it.getString(1)) else null })
    }

    private fun readContacts(): List<Map<String, String>> {
        val uri: Uri = ContactsContract.CommonDataKinds.Phone.CONTENT_URI
        val out = linkedMapOf<String, Map<String, String>>()
        val cursor: Cursor? = contentResolver.query(uri, arrayOf(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME, ContactsContract.CommonDataKinds.Phone.NUMBER), null, null, "${ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME} COLLATE NOCASE ASC")
        cursor?.use { while (it.moveToNext()) {
            val name = it.getString(0)?.trim().orEmpty(); val phone = it.getString(1)?.trim().orEmpty()
            val digits = phone.filter(Char::isDigit)
            if (name.isNotEmpty() && digits.isNotEmpty()) out.putIfAbsent(digits, mapOf("name" to name, "phone" to phone))
        } }
        return out.values.toList()
    }
}
