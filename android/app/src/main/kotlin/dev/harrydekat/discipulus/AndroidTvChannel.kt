package dev.harrydekat.discipulus

import android.app.UiModeManager
import android.content.Context
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.File
import java.io.FileNotFoundException
import java.net.Inet4Address
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

internal class AndroidTvChannel(private val context: Context, messenger: BinaryMessenger) {
    init {
        val channel = MethodChannel(
            messenger,
            "discipulus/android_tv",
            StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        )
        channel.setMethodCallHandler { call, result ->
            if (call.method == "isTv") {
                result.success(isTv(context))
                return@setMethodCallHandler
            }
            if (!isTv(context)) {
                result.notImplemented()
                return@setMethodCallHandler
            }
            try {
                when (call.method) {
                    "localAddress" -> result.success(localAddress())
                    "dataDirectory" -> result.success(context.noBackupFilesDir.path)
                    "readSession" -> result.success(readSession(requireNotNull(call.argument<Number>("account")).toLong()))
                    "writeSession" -> {
                        writeSession(
                            requireNotNull(call.argument<Number>("account")).toLong(),
                            requireNotNull(call.argument<String>("session")),
                        )
                        result.success(null)
                    }
                    "deleteSession" -> {
                        sessionFile(requireNotNull(call.argument<Number>("account")).toLong()).delete()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) {
                result.error("ANDROID_TV", "Android TV kon deze actie niet uitvoeren.", null)
            }
        }
    }

    private fun localAddress(): String? {
        val manager = context.getSystemService(ConnectivityManager::class.java) ?: return null
        val network = manager.activeNetwork ?: return null
        val capabilities = manager.getNetworkCapabilities(network) ?: return null
        if (!capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) &&
            !capabilities.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)
        ) return null

        return manager.getLinkProperties(network)?.linkAddresses
            ?.map { it.address }
            ?.filterIsInstance<Inet4Address>()
            ?.firstOrNull { it.isSiteLocalAddress || it.isLinkLocalAddress }
            ?.hostAddress
    }

    private fun sessionFile(account: Long) = AtomicFile(File(context.noBackupFilesDir, "tv-session-$account"))

    private fun keyStore() = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    private fun readSession(account: Long): String? {
        val file = sessionFile(account)
        val encrypted = try {
            file.readFully()
        } catch (_: FileNotFoundException) {
            return null
        }
        val key = keyStore().getKey(KEY_ALIAS, null) as? SecretKey ?: return null
        require(encrypted.size > IV_LENGTH)
        val cipher = Cipher.getInstance(CIPHER)
        cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, encrypted, 0, IV_LENGTH))
        cipher.updateAAD(account.toString().encodeToByteArray())
        return cipher.doFinal(encrypted, IV_LENGTH, encrypted.size - IV_LENGTH).decodeToString()
    }

    private fun writeSession(account: Long, session: String) {
        val key = keyStore().getKey(KEY_ALIAS, null) as? SecretKey
            ?: KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
                init(KeyGenParameterSpec.Builder(KEY_ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setKeySize(256)
                    .build())
                generateKey()
            }
        val cipher = Cipher.getInstance(CIPHER)
        cipher.init(Cipher.ENCRYPT_MODE, key)
        cipher.updateAAD(account.toString().encodeToByteArray())
        require(cipher.iv.size == IV_LENGTH)
        val encrypted = cipher.iv + cipher.doFinal(session.encodeToByteArray())
        val file = sessionFile(account)
        val stream = file.startWrite()
        try {
            stream.write(encrypted)
            file.finishWrite(stream)
        } catch (error: Exception) {
            file.failWrite(stream)
            throw error
        }
    }

    companion object {
        private const val KEY_ALIAS = "discipulus-android-tv-session"
        private const val CIPHER = "AES/GCM/NoPadding"
        private const val IV_LENGTH = 12

        fun isTv(context: Context): Boolean =
            context.getSystemService(UiModeManager::class.java)?.currentModeType ==
                Configuration.UI_MODE_TYPE_TELEVISION ||
                context.packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK)
    }
}
