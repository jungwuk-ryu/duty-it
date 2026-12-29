package com.dutyit.app

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.GeneralSecurityException
import java.security.KeyStore
import java.security.ProviderException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Keeps the key of the locked diary on this phone, over `com.dutyit.app/safe`.
 *
 * It lies where backups do not look, locked by a key that the phone's keystore never gives out: on
 * another phone the password is asked for.
 */
internal class SafeBridge(private val context: Context) : MethodChannel.MethodCallHandler {
    fun attach(messenger: BinaryMessenger) =
        MethodChannel(messenger, "com.dutyit.app/safe").setMethodCallHandler(this)

    private val file get() = File(context.noBackupFilesDir, "diary-key")

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val kept = try {
            when (call.method) {
                "read" -> read()
                "keep" -> null.also { keep(call.arguments() ?: "") }
                "drop" -> null.also { drop() }
                else -> return result.notImplemented()
            }
        } catch (error: Exception) {
            // What went wrong may be told, but nothing of what is kept.
            return result.error(error.javaClass.simpleName, null, null)
        }
        result.success(kept)
    }

    /** Null where there is none, and where the phone has lost the key to it. */
    private fun read(): String? {
        val kept = if (file.exists()) file.readBytes() else return null
        return try {
            val cipher = Cipher.getInstance(TRANSFORMATION)
            cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(TAG_BITS, kept, 0, NONCE_BYTES))
            cipher.doFinal(kept, NONCE_BYTES, kept.size - NONCE_BYTES).decodeToString()
        } catch (_: GeneralSecurityException) {
            null
        } catch (_: IllegalArgumentException) {
            // Cut short.
            null
        }
    }

    private fun keep(text: String) {
        val locked = try {
            lock(text)
        } catch (_: GeneralSecurityException) {
            lockAfresh(text)
        } catch (_: ProviderException) {
            lockAfresh(text)
        }
        // Half a key opens nothing.
        val draft = File(file.path + ".tmp")
        draft.writeBytes(locked)
        check(draft.renameTo(file)) { "Not renamed" }
    }

    /** Some phones lose what their keystore had, as when the screen lock is changed. */
    private fun lockAfresh(text: String): ByteArray {
        keystore().deleteEntry(ALIAS)
        return lock(text)
    }

    private fun lock(text: String): ByteArray {
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, key())
        return cipher.iv + cipher.doFinal(text.encodeToByteArray())
    }

    private fun drop() {
        check(!file.exists() || file.delete()) { "Not deleted" }
    }

    private fun keystore() = KeyStore.getInstance(STORE).apply { load(null) }

    private fun key(): SecretKey =
        keystore().getKey(ALIAS, null) as SecretKey?
            ?: KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, STORE).run {
                init(
                    KeyGenParameterSpec.Builder(
                        ALIAS,
                        KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
                    )
                        .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                        .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                        .setKeySize(256)
                        .build(),
                )
                generateKey()
            }

    private companion object {
        const val STORE = "AndroidKeyStore"
        const val ALIAS = "com.dutyit.app.diary"
        const val TRANSFORMATION = "AES/GCM/NoPadding"

        /** What the keystore draws for each time it locks something. */
        const val NONCE_BYTES = 12
        const val TAG_BITS = 128
    }
}
