package com.example.manigest

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import android.provider.ContactsContract
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val channelName = "elproximo/native"
    private val contactsPermissionRequest = 4101
    private val contactPickerRequest = 4102

    /** Contacts are read off the UI thread: a large address book must not freeze the app. */
    private val contactsExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    // At most one contacts request runs at a time, so a result is never overwritten and left unanswered.
    private var pendingPickResult: MethodChannel.Result? = null
    private var pendingImportResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "contacts.pick" -> {
                    if (contactsBusy(result)) return@setMethodCallHandler
                    // The system picker grants temporary access to the chosen contact: no READ_CONTACTS needed.
                    pendingPickResult = result
                    launchContactPicker()
                }
                "contacts.importAll" -> {
                    if (contactsBusy(result)) return@setMethodCallHandler
                    pendingImportResult = result
                    if (hasContactsPermission()) {
                        importContacts()
                    } else {
                        requestPermissions(arrayOf(Manifest.permission.READ_CONTACTS), contactsPermissionRequest)
                    }
                }
                "shareText" -> {
                    val text = call.argument<String>("text") ?: ""
                    val intent = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
                    startActivity(Intent.createChooser(intent, "Compartir con"))
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        contactsExecutor.shutdown()
        super.onDestroy()
    }

    private fun contactsBusy(result: MethodChannel.Result): Boolean {
        if (pendingPickResult == null && pendingImportResult == null) return false
        result.error("contacts_busy", "Ya hay una operación con los contactos en curso.", null)
        return true
    }

    private fun hasContactsPermission() =
        ContextCompat.checkSelfPermission(this, Manifest.permission.READ_CONTACTS) == PackageManager.PERMISSION_GRANTED

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != contactsPermissionRequest) return
        val result = pendingImportResult ?: return
        if (grantResults.firstOrNull() != PackageManager.PERMISSION_GRANTED) {
            pendingImportResult = null
            result.error("contacts_permission", "Se necesita permiso para leer los contactos.", null)
            return
        }
        importContacts()
    }

    private fun launchContactPicker() {
        try {
            startActivityForResult(Intent(Intent.ACTION_PICK, ContactsContract.CommonDataKinds.Phone.CONTENT_URI), contactPickerRequest)
        } catch (error: Exception) {
            pendingPickResult?.error("contacts_picker", error.message, null)
            pendingPickResult = null
        }
    }

    @Deprecated("Deprecated in Android API, retained for FlutterActivity result forwarding")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != contactPickerRequest) return
        val result = pendingPickResult ?: return
        pendingPickResult = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        try {
            val projection = arrayOf(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME, ContactsContract.CommonDataKinds.Phone.NUMBER)
            val contact = contentResolver.query(uri, projection, null, null, null)?.use {
                if (it.moveToFirst()) mapOf("name" to (it.getString(0) ?: ""), "phone" to (it.getString(1) ?: "")) else null
            }
            result.success(contact)
        } catch (error: Exception) {
            result.error("contacts_picker", error.message, null)
        }
    }

    private fun importContacts() {
        contactsExecutor.execute {
            val outcome = runCatching { readContacts() }
            mainHandler.post {
                val result = pendingImportResult ?: return@post
                pendingImportResult = null
                outcome.fold(
                    onSuccess = { result.success(it) },
                    onFailure = { result.error("contacts_read", it.message, null) },
                )
            }
        }
    }

    private fun readContacts(): List<Map<String, String>> {
        val projection = arrayOf(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME, ContactsContract.CommonDataKinds.Phone.NUMBER)
        val sortOrder = "${ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME} COLLATE NOCASE ASC"
        val byDigits = linkedMapOf<String, Map<String, String>>()
        contentResolver.query(ContactsContract.CommonDataKinds.Phone.CONTENT_URI, projection, null, null, sortOrder)?.use {
            while (it.moveToNext()) {
                val name = it.getString(0)?.trim().orEmpty()
                val phone = it.getString(1)?.trim().orEmpty()
                val digits = phone.filter(Char::isDigit)
                if (name.isNotEmpty() && digits.isNotEmpty()) byDigits.putIfAbsent(digits, mapOf("name" to name, "phone" to phone))
            }
        }
        return byDigits.values.toList()
    }
}
