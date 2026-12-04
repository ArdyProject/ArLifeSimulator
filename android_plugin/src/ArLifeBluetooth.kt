package com.ardenton.arlife

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.SignalInfo
import org.godotengine.godot.plugin.UsedByGodot

class ArLifeBluetooth(godot: Godot) : GodotPlugin(godot) {
    override fun getPluginName(): String = "ArLifeBluetooth"

    override fun getPluginSignals(): MutableSet<SignalInfo> {
        return mutableSetOf(SignalInfo("device_found", String::class.java, String::class.java))
    }

    @SuppressLint("MissingPermission")
    @UsedByGodot
    fun scanDevices() {
        val adapter = BluetoothAdapter.getDefaultAdapter() ?: return
        if (!adapter.isEnabled) return
        val bonded: Set<BluetoothDevice> = adapter.bondedDevices ?: emptySet()
        for (device in bonded) {
            emitSignal("device_found", device.name ?: "Bluetooth Device", device.address ?: "")
        }
    }
}
