# LP Test: install it on your iPad and run four tests

LP Test is a throwaway app. It only answers one question: what can an iPad or iPhone do with your cameras and our server. It is not the real app.

## What you need

- An iPad with **iPadOS 17 or later** (Settings → General → About).
- Your Windows laptop and a cable that connects the iPad to it.
- A **spare Apple ID** made just for this. Do not use your main one.
- An Android phone for a hotspot.
- A camera that can send by FTP (test 1) and its USB cable (test 4).

## Install

1. Make the spare Apple ID at appleid.apple.com.
2. On the laptop, install **iTunes from apple.com** (not the Microsoft Store version) and **Sideloadly** from sideloadly.io. If Sideloadly asks for iCloud, install Apple's download of it too. If Sideloadly does not work at all, use AltStore.
3. Get the app file: open the repository on GitHub → **Actions** → the newest run with a green tick → **Artifacts** → `LivePhotoSpike-ipa`. You must be signed in to GitHub. Unzip it to get `LivePhotoSpike.ipa`. It stays there for 14 days.
4. Connect the iPad by cable, open Sideloadly, choose the `.ipa` file, sign in with the spare Apple ID and press Start.
5. On the iPad: Settings → General → VPN & Device Management → tap the Apple ID → **Trust**.
6. On the iPad: Settings → Privacy & Security → **Developer Mode** → on. The iPad restarts.
7. Open **LP Test**.

The app stops opening after **7 days**. Install it again the same way.

## Test 1: the camera sends photos by FTP

**Set up:** turn on the Android phone's hotspot. Connect both the iPad and the camera to it.

1. In LP Test, open the **FTP** tab → **Start receiving**. If the iPad asks to find devices on your local network, tap Allow.
2. On the camera, set up FTP with:
   - the address shown on the FTP tab (the "Wi-Fi" line)
   - port `2121`
   - user `livephoto`
   - the password shown on the FTP tab
   - plain FTP (not FTPS), passive mode **on**
3. Keep LP Test open on the screen. Take 10 JPEG photos and send them.

**It passes when:** the tab shows 10 photos received.
**If you have cameras from more than one brand, do this for each.**

If you leave the app and come back, press **Stop** and then **Start receiving** again.

## Test 2: two hours with the screen locked

1. Unplug the charger. FTP tab → **Start receiving**.
2. **Keep-alive** tab → switch **Keep receiving when locked** on.
3. Lock the iPad.
4. Take one photo every 10 minutes for 2 hours.
5. At about 1 hour, take a 1-minute FaceTime audio call on the iPad. Then lock it again.
6. Some time later, play music from another app on the iPad for 5 minutes. Then lock it again.
7. After 2 hours, unlock and look at the FTP and Keep-alive tabs.

**It passes when:** every photo arrived and "Longest gap" is under 60 seconds.

Then switch Keep-alive **off**, lock the iPad and take a few photos over 15 minutes. We expect these to fail. Note what happens.

## Test 3: uploads finish while the iPad is locked

First, on the website, create an event called **iPhone test** and keep it open for uploads. These are real uploads to your account.

1. Check the **Keep-alive** switch is **off**.
2. **Upload** tab → sign in with your studio email and password. The password is not saved.
3. Choose **iPhone test** → **Prepare 5 test photos** → **Start background uploads**.
4. Lock the iPad at once. Wait 10 minutes, then unlock.
5. If the app asks you to sign in again, do that. Then tap **Complete finished**.

**It passes when:** every "finished" time is before you unlocked, each line says "app background" and "HTTP 200", and the 5 photos appear in the event's gallery.

You can delete the test event afterwards.

## Test 4: the camera connected by USB

1. Set the camera's USB mode to PTP or MTP. On Sony, choose MTP or PC Remote. On Canon, turn the camera's Wi-Fi off.
2. Connect the camera to the iPad. A USB-C iPad takes a USB-C cable. A Lightning iPad needs Apple's Lightning to USB camera adapter.
3. **USB** tab → **Start**. Allow anything the iPad asks. Wait until "Files on card" shows a number (a full card can take a few minutes).
4. With the cable still in, take 3 photos. Some cameras will not shoot while connected. If yours will not, note that.
5. Tap **Download newest**, then **Send PTP GetDeviceInfo**.
6. Write down every permission message the iPad showed.

## After each test: send me the log

**Log** tab → **Share log** → send the file to yourself (WhatsApp or email) and give it to me, with:

- the camera model
- the iPad model and iPadOS version
- anything that looked wrong

The log has network addresses and file names in it. It does not have passwords.
