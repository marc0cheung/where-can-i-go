package com.marcocheung.wherecanigo.ui

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.json.JSONObject
import java.io.File
import java.math.BigInteger
import java.nio.charset.StandardCharsets
import java.security.AlgorithmParameters
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.MessageDigest
import java.security.PrivateKey
import java.security.Signature
import java.security.interfaces.ECPrivateKey
import java.security.interfaces.ECPublicKey
import java.security.spec.ECFieldFp
import java.security.spec.ECGenParameterSpec
import java.security.spec.ECParameterSpec
import java.security.spec.ECPoint
import java.security.spec.ECPrivateKeySpec
import java.security.spec.ECPublicKeySpec
import java.security.spec.X509EncodedKeySpec
import java.time.Instant
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

internal object TravelCardCrypto {
    private val params: ECParameterSpec by lazy {
        AlgorithmParameters.getInstance("EC").apply { init(ECGenParameterSpec("secp256r1")) }
            .getParameterSpec(ECParameterSpec::class.java)
    }

    fun sharerID(publicKey: ByteArray): String = MessageDigest.getInstance("SHA-256").digest(publicKey)
        .joinToString("") { "%02x".format(it.toInt() and 0xff) }

    fun safetyCode(publicKey: ByteArray): String {
        val digest = MessageDigest.getInstance("SHA-256").digest("wcig-safety".toByteArray() + publicKey)
        val number = BigInteger(1, digest.copyOfRange(0, 8)).mod(BigInteger("1000000000000"))
        val digits = number.toString().padStart(12, '0')
        return "${digits.substring(0, 4)} ${digits.substring(4, 8)} ${digits.substring(8)}"
    }

    fun publicKeyBytes(encoded: ByteArray): ByteArray {
        val key = KeyFactory.getInstance("EC").generatePublic(X509EncodedKeySpec(encoded)) as ECPublicKey
        return fixed(key.w.affineX, 32) + fixed(key.w.affineY, 32)
    }

    private fun publicKey(raw: ByteArray) = KeyFactory.getInstance("EC").generatePublic(
        ECPublicKeySpec(ECPoint(BigInteger(1, raw.copyOfRange(0, 32)), BigInteger(1, raw.copyOfRange(32, 64))), params),
    )

    fun publicKeyFromPrivate(raw: ByteArray): ByteArray {
        require(raw.size == 32)
        val scalar = BigInteger(1, raw)
        require(scalar.signum() > 0 && scalar < params.order)
        val curve = params.curve
        val prime = (curve.field as ECFieldFp).p
        fun mod(value: BigInteger) = value.mod(prime)
        fun add(left: ECPoint?, right: ECPoint?): ECPoint? {
            if (left == null) return right
            if (right == null) return left
            val x1 = left.affineX
            val y1 = left.affineY
            val x2 = right.affineX
            val y2 = right.affineY
            if (x1 == x2 && mod(y1 + y2) == BigInteger.ZERO) return null
            val slope = if (x1 == x2 && y1 == y2) {
                mod(BigInteger.valueOf(3) * x1 * x1 + curve.a)
                    .multiply(mod(BigInteger.valueOf(2) * y1).modInverse(prime)).mod(prime)
            } else {
                mod(y2 - y1).multiply(mod(x2 - x1).modInverse(prime)).mod(prime)
            }
            val x3 = mod(slope * slope - x1 - x2)
            return ECPoint(x3, mod(slope * (x1 - x3) - y1))
        }
        var result: ECPoint? = null
        var addend: ECPoint? = params.generator
        var remaining = scalar
        while (remaining.signum() > 0) {
            if (remaining.testBit(0)) result = add(result, addend)
            addend = add(addend, addend)
            remaining = remaining.shiftRight(1)
        }
        val point = requireNotNull(result)
        return fixed(point.affineX, 32) + fixed(point.affineY, 32)
    }

    fun verify(rawPublic: ByteArray, message: ByteArray, rawSignature: ByteArray): Boolean {
        if (rawPublic.size != 64 || rawSignature.size != 64) return false
        return runCatching {
            Signature.getInstance("SHA256withECDSA").run {
                initVerify(publicKey(rawPublic))
                update(message)
                verify(rawToDer(rawSignature))
            }
        }.getOrDefault(false)
    }

    private fun fixed(value: BigInteger, size: Int): ByteArray {
        val bytes = value.toByteArray().let { if (it.size > size && it[0] == 0.toByte()) it.copyOfRange(1, it.size) else it }
        require(bytes.size <= size)
        return ByteArray(size - bytes.size) + bytes
    }

    private fun rawToDer(raw: ByteArray): ByteArray {
        fun integer(part: ByteArray): ByteArray {
            var first = 0
            while (first < part.lastIndex && part[first] == 0.toByte()) first++
            val value = part.copyOfRange(first, part.size).let { if (it[0].toInt() < 0) byteArrayOf(0) + it else it }
            return byteArrayOf(2, value.size.toByte()) + value
        }
        val body = integer(raw.copyOfRange(0, 32)) + integer(raw.copyOfRange(32, 64))
        return byteArrayOf(0x30, body.size.toByte()) + body
    }

    internal fun derToRaw(der: ByteArray): ByteArray {
        var index = 2
        fun readInteger(): ByteArray {
            require(index + 2 <= der.size) { "Truncated DER integer" }
            require(der[index++].toInt() == 2) { "Expected DER integer tag" }
            val length = der[index++].toInt() and 0xff
            require(length in 1..33 && index + length <= der.size) { "Invalid DER integer length" }
            val value = der.copyOfRange(index, index + length).also { index += length }
                .let { if (it.size == 33) { require(it[0] == 0.toByte()); it.copyOfRange(1, 33) } else it }
            require(value.size <= 32)
            return ByteArray(32 - value.size) + value
        }
        require(der.size >= 8 && der[0].toInt() == 0x30 && (der[1].toInt() and 0xff) == der.size - 2) { "Invalid DER sequence" }
        val r = readInteger()
        val s = readInteger()
        require(index == der.size) { "Trailing DER bytes" }
        return r + s
    }

    fun decodeAndVerify(bytes: ByteArray): VerifiedTravelCard {
        require(bytes.size <= 4 * 1024 * 1024) { "Travel card is too large" }
        val envelope = JSONObject(bytes.toString(StandardCharsets.UTF_8))
        require(envelope.optString("format") == "wherecanigo.travelcard") { "This file isn't a travel card" }
        val version = envelope.getInt("schemaVersion")
        require(version <= 1) { "Update the app to open this travel card" }
        require(version >= 1)
        val public = Base64.decode(envelope.getString("publicKey"), Base64.DEFAULT)
        val payloadBytes = Base64.decode(envelope.getString("payload"), Base64.DEFAULT)
        val signature = Base64.decode(envelope.getString("signature"), Base64.DEFAULT)
        require(public.size == 64 && verify(public, payloadBytes, signature)) { "Travel card signature is invalid" }
        val payload = TravelCardPayload.fromJson(JSONObject(payloadBytes.toString(StandardCharsets.UTF_8))).validate(true)
        require(payload.sharerID == sharerID(public)) { "Travel card identity is invalid" }
        return VerifiedTravelCard(public, payload)
    }

    fun encode(payload: TravelCardPayload, key: PrivateKey, publicKey: ByteArray): ByteArray {
        require(sharerID(publicKey) == payload.sharerID)
        val payloadBytes = payload.toJson().toString().toByteArray(StandardCharsets.UTF_8)
        val signer = Signature.getInstance("SHA256withECDSA").apply { initSign(key); update(payloadBytes) }
        val raw = derToRaw(signer.sign())
        return JSONObject().put("format", "wherecanigo.travelcard").put("schemaVersion", 1)
            .put("publicKey", Base64.encodeToString(publicKey, Base64.NO_WRAP))
            .put("payload", Base64.encodeToString(payloadBytes, Base64.NO_WRAP))
            .put("signature", Base64.encodeToString(raw, Base64.NO_WRAP)).toString(2).toByteArray()
    }
}

internal data class SigningIdentity(val privateKey: PrivateKey, val publicKey: ByteArray, val lastRevision: Long) {
    override fun equals(other: Any?): Boolean {
        if (this === other) return true
        if (other !is SigningIdentity) return false
        return privateKey == other.privateKey && publicKey.contentEquals(other.publicKey) && lastRevision == other.lastRevision
    }

    override fun hashCode(): Int {
        var result = privateKey.hashCode()
        result = 31 * result + publicKey.contentHashCode()
        result = 31 * result + lastRevision.hashCode()
        return result
    }
}

internal object SharingIdentity {
    private const val alias = "wherecanigo-sharing-key"
    private const val fileName = LocalStore.IDENTITY_FILE

    @Synchronized
    fun current(context: Context): SigningIdentity? = read(context)

    @Synchronized
    fun loadOrCreate(context: Context): SigningIdentity {
        read(context)?.let { return it }
        val pair = KeyPairGenerator.getInstance("EC").apply { initialize(ECGenParameterSpec("secp256r1")) }.generateKeyPair()
        return SigningIdentity(pair.private, TravelCardCrypto.publicKeyBytes(pair.public.encoded), 0).also { save(context, it) }
    }

    @Synchronized
    fun next(context: Context): SigningIdentity {
        val current = loadOrCreate(context)
        val revision = maxOf(current.lastRevision + 1, Instant.now().epochSecond)
        return current.copy(lastRevision = revision).also { save(context, it) }
    }

    @Synchronized
    fun export(context: Context): JSONObject? = read(context)?.let { identity ->
        val raw = identity.privateKeyBytes()
        try {
            JSONObject()
                .put("privateKey", Base64.encodeToString(raw, Base64.NO_WRAP))
                .put("lastRevision", identity.lastRevision)
        } finally {
            raw.fill(0)
        }
    }

    @Synchronized
    fun install(context: Context, record: JSONObject?, replace: Boolean = true) {
        if (record == null) return
        val raw = Base64.decode(record.requireString("privateKey"), Base64.DEFAULT)
        try {
            require(raw.size == 32)
            val privateKey = KeyFactory.getInstance("EC").generatePrivate(ECPrivateKeySpec(BigInteger(1, raw), curveParams()))
            require(record.getLong("lastRevision") >= 0)
            val current = read(context)
            if (!replace && current != null) {
                val existingRaw = current.privateKeyBytes()
                val same = try { MessageDigest.isEqual(existingRaw, raw) } finally { existingRaw.fill(0) }
                if (!same) return
            }
            val revision = maxOf(record.getLong("lastRevision"), current?.lastRevision ?: 0)
            save(context, SigningIdentity(privateKey, TravelCardCrypto.publicKeyFromPrivate(raw), revision))
        } finally {
            raw.fill(0)
        }
    }

    @Synchronized
    fun reset(context: Context) {
        File(context.filesDir, fileName).takeIf(File::exists)?.let { check(it.delete()) }
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        if (store.containsAlias(alias)) store.deleteEntry(alias)
    }

    private fun SigningIdentity.privateKeyBytes(): ByteArray =
        (privateKey as ECPrivateKey).s.scalarBytes()

    private fun BigInteger.scalarBytes(): ByteArray {
        val raw = toByteArray().let { if (it.size == 33 && it[0] == 0.toByte()) it.copyOfRange(1, 33) else it }
        require(raw.size <= 32)
        return ByteArray(32 - raw.size) + raw
    }

    private fun curveParams(): ECParameterSpec = AlgorithmParameters.getInstance("EC").apply {
        init(ECGenParameterSpec("secp256r1"))
    }.getParameterSpec(ECParameterSpec::class.java)

    private fun encryptionKey(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(alias, null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
            init(
                KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setRandomizedEncryptionRequired(true)
                    .build(),
            )
            generateKey()
        }
    }

    private fun save(context: Context, identity: SigningIdentity) {
        val raw = identity.privateKeyBytes()
        var json: ByteArray? = null
        try {
            json = JSONObject()
                .put("privateKey", Base64.encodeToString(raw, Base64.NO_WRAP))
                .put("publicKey", Base64.encodeToString(identity.publicKey, Base64.NO_WRAP))
                .put("lastRevision", identity.lastRevision)
                .toString()
                .toByteArray()
            val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, encryptionKey()) }
            val wrapper = JSONObject()
                .put("iv", Base64.encodeToString(cipher.iv, Base64.NO_WRAP))
                .put("data", Base64.encodeToString(cipher.doFinal(json), Base64.NO_WRAP))
            writeAtomic(File(context.filesDir, fileName), wrapper.toString())
        } finally {
            raw.fill(0)
            json?.fill(0)
        }
    }

    private fun read(context: Context): SigningIdentity? {
        val file = File(context.filesDir, fileName)
        if (!file.exists()) return null
        val wrapper = JSONObject(file.readText())
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(Cipher.DECRYPT_MODE, encryptionKey(), GCMParameterSpec(128, Base64.decode(wrapper.getString("iv"), Base64.DEFAULT)))
        }
        val plaintext = cipher.doFinal(Base64.decode(wrapper.getString("data"), Base64.DEFAULT))
        val raw: ByteArray
        try {
            val data = JSONObject(plaintext.toString(StandardCharsets.UTF_8))
            raw = Base64.decode(data.getString("privateKey"), Base64.DEFAULT)
            try {
                require(raw.size == 32)
                val privateKey = KeyFactory.getInstance("EC").generatePrivate(ECPrivateKeySpec(BigInteger(1, raw), curveParams()))
                val publicBytes = Base64.decode(data.getString("publicKey"), Base64.DEFAULT)
                require(publicBytes.size == 64 && publicBytes.contentEquals(TravelCardCrypto.publicKeyFromPrivate(raw)))
                return SigningIdentity(privateKey, publicBytes, data.getLong("lastRevision"))
            } finally {
                raw.fill(0)
            }
        } finally {
            plaintext.fill(0)
        }
    }
}
