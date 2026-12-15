#!/usr/bin/env python3
"""Smali edits for patch_autobrightness.sh (BUGS 322). Stops if any anchor is not found once.

Xiaomi's tcs3701 android.sensor.light (type 5) is on-change: when light drops/rises and settles,
it emits a single event and goes silent. ColorOS OplusBrightnessAmbientAdapter (LuxQueueProcess /
StabilityProcess) expects continuous lux samples over its 2-4 s trend window, so brightness stays
frozen at the old baseLux for 35-78+ s (or indefinitely) after a step change.

Fix in oplus-services.jar (classes.dex):
  1. DisplayManagerServiceExtImpl.onSystemReady: pass continuous tcs3701 front_cct_strm (33171089,
     5 Hz, values[0] = calibrated lux, already open when Adaptive tone is on) instead of type 5,
     with fallback to type 5 if unavailable.
  2. LuxEvent$1.onSensorChanged: copy only values[0] into a fresh float[7] so queued Handler
     messages never alias SensorEvent.values and values[6] (mIRRatio) stays 0.0f (front_cct_strm
     puts 1000.0 in slot 6).
  3. OplusBrightnessPhoneStateManager.isLightSensorAlwaysOnAllowed: return false so the 5 Hz
     stream unregisters immediately on screen-off (0 screen-off wakeups) and re-registers on wake.

Usage: edit_autobrightness.py <DisplayManagerServiceExtImpl.smali> <LuxEvent$1.smali>
                              <OplusBrightnessPhoneStateManager.smali>
"""
import sys

DMS_OLD = """    iget-object v0, p0, Lcom/android/server/display/DisplayManagerServiceExtImpl;->mOplusBrightnessAmbientAdapter:Lcom/android/server/display/feature/ambience/OplusBrightnessAmbientAdapter;

    .line 355
    const/4 v1, 0x5

    invoke-virtual {p1, v1}, Landroid/hardware/SensorManager;->getDefaultSensor(I)Landroid/hardware/Sensor;

    move-result-object v1

    .line 354
    invoke-virtual {v0, p1, v1}, Lcom/android/server/display/feature/ambience/OplusBrightnessAmbientAdapter;->setSensorManager(Landroid/hardware/SensorManager;Landroid/hardware/Sensor;)V"""

DMS_NEW = """    iget-object v0, p0, Lcom/android/server/display/DisplayManagerServiceExtImpl;->mOplusBrightnessAmbientAdapter:Lcom/android/server/display/feature/ambience/OplusBrightnessAmbientAdapter;

    .line 355
    const v1, 0x1fa2691

    invoke-virtual {p1, v1}, Landroid/hardware/SensorManager;->getDefaultSensor(I)Landroid/hardware/Sensor;

    move-result-object v1

    if-nez v1, :pipa_als_ok

    const/4 v1, 0x5

    invoke-virtual {p1, v1}, Landroid/hardware/SensorManager;->getDefaultSensor(I)Landroid/hardware/Sensor;

    move-result-object v1

    :pipa_als_ok
    .line 354
    invoke-virtual {v0, p1, v1}, Lcom/android/server/display/feature/ambience/OplusBrightnessAmbientAdapter;->setSensorManager(Landroid/hardware/SensorManager;Landroid/hardware/Sensor;)V"""

LUX_OLD = """.method public onSensorChanged(Landroid/hardware/SensorEvent;)V
    .registers 9
    .param p1, "event"    # Landroid/hardware/SensorEvent;

    .line 189
    if-eqz p1, :cond_26

    iget-object v0, p0, Lcom/android/server/display/feature/ambience/events/event/LuxEvent$1;->this$0:Lcom/android/server/display/feature/ambience/events/event/LuxEvent;

    iget-boolean v0, v0, Lcom/android/server/display/feature/ambience/events/event/LuxEvent;->mIsArcDebugMode:Z

    if-nez v0, :cond_26

    .line 190
    iget-object v0, p0, Lcom/android/server/display/feature/ambience/events/event/LuxEvent$1;->this$0:Lcom/android/server/display/feature/ambience/events/event/LuxEvent;

    invoke-static {v0}, Lcom/android/server/display/feature/ambience/events/event/LuxEvent;->-$$Nest$fgetmWorkHandler(Lcom/android/server/display/feature/ambience/events/event/LuxEvent;)Lcom/android/server/display/feature/ambience/events/event/LuxEvent$LuxEventHandler;

    move-result-object v0

    const/16 v1, 0x158f

    invoke-virtual {v0, v1}, Lcom/android/server/display/feature/ambience/events/event/LuxEvent$LuxEventHandler;->obtainMessage(I)Landroid/os/Message;

    move-result-object v0

    .line 192
    .local v0, "msg":Landroid/os/Message;
    new-instance v1, Landroid/hardware/SensorEvent;

    iget-object v2, p1, Landroid/hardware/SensorEvent;->sensor:Landroid/hardware/Sensor;

    iget v3, p1, Landroid/hardware/SensorEvent;->accuracy:I

    iget-wide v4, p1, Landroid/hardware/SensorEvent;->timestamp:J

    iget-object v6, p1, Landroid/hardware/SensorEvent;->values:[F

    invoke-direct/range {v1 .. v6}, Landroid/hardware/SensorEvent;-><init>(Landroid/hardware/Sensor;IJ[F)V"""

LUX_NEW = """.method public onSensorChanged(Landroid/hardware/SensorEvent;)V
    .registers 11
    .param p1, "event"    # Landroid/hardware/SensorEvent;

    .line 189
    if-eqz p1, :cond_26

    iget-object v0, p0, Lcom/android/server/display/feature/ambience/events/event/LuxEvent$1;->this$0:Lcom/android/server/display/feature/ambience/events/event/LuxEvent;

    iget-boolean v0, v0, Lcom/android/server/display/feature/ambience/events/event/LuxEvent;->mIsArcDebugMode:Z

    if-nez v0, :cond_26

    .line 190
    iget-object v0, p0, Lcom/android/server/display/feature/ambience/events/event/LuxEvent$1;->this$0:Lcom/android/server/display/feature/ambience/events/event/LuxEvent;

    invoke-static {v0}, Lcom/android/server/display/feature/ambience/events/event/LuxEvent;->-$$Nest$fgetmWorkHandler(Lcom/android/server/display/feature/ambience/events/event/LuxEvent;)Lcom/android/server/display/feature/ambience/events/event/LuxEvent$LuxEventHandler;

    move-result-object v0

    const/16 v1, 0x158f

    invoke-virtual {v0, v1}, Lcom/android/server/display/feature/ambience/events/event/LuxEvent$LuxEventHandler;->obtainMessage(I)Landroid/os/Message;

    move-result-object v0

    .line 192
    .local v0, "msg":Landroid/os/Message;
    new-instance v1, Landroid/hardware/SensorEvent;

    iget-object v2, p1, Landroid/hardware/SensorEvent;->sensor:Landroid/hardware/Sensor;

    iget v3, p1, Landroid/hardware/SensorEvent;->accuracy:I

    iget-wide v4, p1, Landroid/hardware/SensorEvent;->timestamp:J

    const/4 v7, 0x7

    new-array v6, v7, [F

    iget-object v7, p1, Landroid/hardware/SensorEvent;->values:[F

    if-eqz v7, :pipa_lux_empty

    array-length v8, v7

    if-lez v8, :pipa_lux_empty

    const/4 v8, 0x0

    aget v7, v7, v8

    aput v7, v6, v8

    :pipa_lux_empty
    invoke-direct/range {v1 .. v6}, Landroid/hardware/SensorEvent;-><init>(Landroid/hardware/Sensor;IJ[F)V"""

AON_OLD = """.method private isLightSensorAlwaysOnAllowed()Z
    .registers 4

    .line 354
    invoke-direct {p0}, Lcom/android/server/display/feature/ambience/events/OplusBrightnessPhoneStateManager;->getConfig()Lcom/android/server/display/config/global/ComfortableBrightnessConfig;

    move-result-object v0

    .line 355
    .local v0, "config":Lcom/android/server/display/config/global/ComfortableBrightnessConfig;
    const/4 v1, 0x0

    if-eqz v0, :cond_16

    iget-boolean v2, v0, Lcom/android/server/display/config/global/ComfortableBrightnessConfig;->mLightSensorAlwaysOnSupport:Z

    if-nez v2, :cond_c

    goto :goto_16

    .line 358
    :cond_c
    iget-boolean v2, p0, Lcom/android/server/display/feature/ambience/events/OplusBrightnessPhoneStateManager;->mIsAutomaticMode:Z

    if-nez v2, :cond_11

    .line 359
    return v1

    .line 361
    :cond_11
    iget-boolean v1, p0, Lcom/android/server/display/feature/ambience/events/OplusBrightnessPhoneStateManager;->mIsDeepSleep:Z

    xor-int/lit8 v1, v1, 0x1

    return v1

    .line 356
    :cond_16
    :goto_16
    return v1
.end method"""

AON_NEW = """.method private isLightSensorAlwaysOnAllowed()Z
    .registers 2

    const/4 v0, 0x0

    return v0
.end method"""


def once(s, old, new, what):
    n = s.count(old)
    if n != 1:
        sys.exit(f"{what}: anchor found {n} times")
    return s.replace(old, new)


def main(dms_path, lux_path, psm_path):
    s = open(dms_path).read()
    if ':pipa_als_ok' in s:
        sys.exit("DisplayManagerServiceExtImpl already patched")
    open(dms_path, 'w').write(once(s, DMS_OLD, DMS_NEW, 'DisplayManagerServiceExtImpl.onSystemReady'))

    s = open(lux_path).read()
    if ':pipa_lux_empty' in s:
        sys.exit("LuxEvent$1 already patched")
    open(lux_path, 'w').write(once(s, LUX_OLD, LUX_NEW, 'LuxEvent$1.onSensorChanged'))

    s = open(psm_path).read()
    open(psm_path, 'w').write(once(s, AON_OLD, AON_NEW, 'OplusBrightnessPhoneStateManager.isLightSensorAlwaysOnAllowed'))
    print("auto-brightness: front_cct_strm (33171089) 5 Hz continuous lux, float[7] copy, screen-off unregister")


if __name__ == '__main__':
    main(*sys.argv[1:])
