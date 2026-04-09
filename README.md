# WiFiAudio 1.1 — Auto-Launch Wrapper

> **All credit for the WiFiAudio application goes entirely to the original developers at [https://wifiaudio.in](https://wifiaudio.in)**
>
> This repository only contains a small launcher wrapper that automates two startup steps. The WiFiAudio app itself (`wifiaudio_tray_icon_v1.1.exe`) belongs to and was created by the team at wifiaudio.in. Please visit their site to learn more, get support, and download the latest version.

---

## What This Wrapper Does

The official WiFiAudio desktop app works perfectly, but every time you open it you have to manually:
1. Click **Auto Discover**
2. Select your device from the dropdown

This wrapper automates both of those steps so the app connects to your last-used device immediately on startup — with no extra clicks.

---

## Folder Structure

```
WiFiAudio 1.1 Launcher.bat              ← Double-click this to start
YOU DON'T NEED TO TOUCH THIS FOLDER\
    wifiaudio_tray_icon_v1.1.exe        ← The WiFiAudio app (credit: wifiaudio.in)
    wifiaudio_launcher.ps1              ← Automation script (runs silently)
    wifiaudio_last_device.txt           ← Auto-created; remembers your last device
```

---

## How To Use

1. **Double-click `WiFiAudio 1.1 Launcher.bat`** instead of the EXE directly
2. The WiFiAudio window will open as normal
3. **Auto Discover activates automatically**
4. Your last-used device is selected and connection begins — all without any clicks
5. On first run it selects the first discovered device and remembers it for next time

### Optional: Run on Windows Startup
- Right-click `WiFiAudio 1.1 Launcher.bat` → **Create shortcut**
- Press **Win + R**, type `shell:startup`, press Enter
- Move the shortcut into that folder

---

## How It Works (Technical)

The launcher is a pure **PowerShell + Win32 API** script with no external dependencies:

1. Starts `wifiaudio_tray_icon_v1.1.exe` and captures its process ID
2. Waits for the main window to appear (found by PID, not title)
3. Sends a `BM_CLICK` message to the **Auto Discover** radio button
4. Polls the device ComboBox until it populates (up to ~8 seconds)
5. Looks up the last device name from `wifiaudio_last_device.txt`
6. Selects the matching entry (or the first item on first run)
7. Sends `WM_COMMAND / CBN_SELCHANGE` to trigger the app's connect logic
8. Saves the selected device name for next time, then exits silently

The original EXE is **completely untouched**.

---

## Requirements

- Windows 10 / 11
- PowerShell 5.1 (built into Windows — no install needed)
- A device running the WiFiAudio mobile app on the same network

---

## Credit & Licence

The WiFiAudio application is the sole property of **[wifiaudio.in](https://wifiaudio.in)**.
This wrapper script is provided as-is for personal convenience.
Please support the original developers by visiting [https://wifiaudio.in](https://wifiaudio.in).
