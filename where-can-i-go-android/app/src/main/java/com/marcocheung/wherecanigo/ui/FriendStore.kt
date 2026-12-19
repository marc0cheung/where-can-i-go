package com.marcocheung.wherecanigo.ui

import android.content.Context
import android.os.Looper
import android.util.Log
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshots.Snapshot
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.Instant
import java.time.temporal.ChronoUnit

@Stable
internal class FriendStore(context: Context) {
    private val file = File(context.filesDir, LocalStore.FRIENDS_FILE)
    private val lock = Any()
    var friends: List<TravelCardFriend> by mutableStateOf(emptyList())
        private set
    var loadFailed: Boolean by mutableStateOf(false)
        private set

    init { load() }

    private inline fun updateState(crossinline block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) block()
        else Snapshot.withMutableSnapshot { block() }
    }

    internal fun readFriendsFromDisk(): List<TravelCardFriend> = synchronized(lock) {
        if (!file.exists()) emptyList() else {
            val json = JSONObject(file.readText())
            require(json.getInt("schemaVersion") == 1)
            json.getJSONArray("friends").objects().map(TravelCardFriend::fromJson)
                .also { require(it.map(TravelCardFriend::sharerID).distinct().size == it.size) }
        }
    }

    internal fun applyLoaded(list: List<TravelCardFriend>, failed: Boolean) {
        updateState {
            friends = list
            loadFailed = failed
        }
    }

    fun load() {
        synchronized(lock) {
            try {
                val loaded = readFriendsFromDisk()
                applyLoaded(loaded, false)
            } catch (failure: Exception) {
                Log.e("FriendStore", "Cannot read friend cards", failure)
                updateState { loadFailed = true }
            }
        }
    }

    fun receipt(card: VerifiedTravelCard, ownID: String?): TravelCardReceipt {
        if (card.sharerID == ownID) return TravelCardReceipt.OwnCard
        val existing = friends.firstOrNull { it.sharerID == card.sharerID }
        if (existing != null) {
            require(existing.publicKey.contentEquals(card.publicKey)) { "Travel card identity collision" }
            return when {
                card.payload.cardRevision > existing.card.cardRevision -> TravelCardReceipt.Update(existing)
                card.payload.cardRevision == existing.card.cardRevision -> TravelCardReceipt.Unchanged(existing)
                else -> TravelCardReceipt.Older(existing)
            }
        }
        val sameName = friends.filter {
            it.name.equals(card.payload.displayName, true) ||
                it.card.displayName.equals(card.payload.displayName, true)
        }
        return TravelCardReceipt.New(sameName)
    }

    fun save(card: VerifiedTravelCard, replacingID: String? = null): TravelCardFriend = synchronized(lock) {
        val old = friends.firstOrNull { it.sharerID == card.sharerID } ?: friends.firstOrNull { it.sharerID == replacingID }
        if (old?.sharerID == card.sharerID) {
            require(old.publicKey.contentEquals(card.publicKey)) { "Travel card identity collision" }
            require(card.payload.cardRevision > old.card.cardRevision) { "Travel card is not newer" }
        }
        val now = Instant.now().truncatedTo(ChronoUnit.SECONDS)
        val friend = TravelCardFriend(card.sharerID, card.publicKey, old?.nickname, old?.addedAt ?: now, now, card.payload)
        persist(friends.filterNot { it.sharerID == card.sharerID || it.sharerID == replacingID } + friend)
        friend
    }

    fun rename(id: String, nickname: String?) = synchronized(lock) {
        persist(
            friends.map {
                if (it.sharerID == id) it.copy(nickname = nickname?.trim()?.take(60)?.takeIf(String::isNotEmpty)) else it
            },
        )
    }

    fun remove(id: String) = synchronized(lock) { persist(friends.filterNot { it.sharerID == id }) }

    fun replaceAll(newFriends: List<TravelCardFriend>) = synchronized(lock) { persist(newFriends) }

    internal fun persistAll(newFriends: List<TravelCardFriend>) = synchronized(lock) {
        check(!loadFailed) { "Saved friends could not be read; refusing to overwrite them" }
        require(newFriends.map(TravelCardFriend::sharerID).distinct().size == newFriends.size)
        writeAtomic(
            file,
            JSONObject().put("schemaVersion", 1)
                .put("friends", JSONArray(newFriends.map(TravelCardFriend::toJson))).toString(),
        )
    }

    fun merge(incoming: List<TravelCardFriend>): Int = synchronized(lock) {
        val merged = friends.associateBy { it.sharerID }.toMutableMap()
        var changed = 0
        incoming.forEach { friend ->
            val existing = merged[friend.sharerID]
            if (existing == null) {
                merged[friend.sharerID] = friend
                changed++
            } else if (existing.publicKey.contentEquals(friend.publicKey) && friend.card.cardRevision > existing.card.cardRevision) {
                merged[friend.sharerID] = existing.copy(
                    card = friend.card,
                    lastReceivedAt = maxOf(existing.lastReceivedAt, friend.lastReceivedAt),
                    nickname = existing.nickname ?: friend.nickname,
                )
                changed++
            }
        }
        if (changed > 0) persist(merged.values.toList())
        changed
    }

    private fun persist(value: List<TravelCardFriend>) {
        persistAll(value)
        applyLoaded(value, false)
    }
}
