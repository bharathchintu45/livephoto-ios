# LP Test: install it on your iPad and run four tests

LP Test is a throwaway app. It only answers one question: what can an iPad or iPhone do with your cameras and our server. It is not the real app.

## What you need

- An iPad with **iPadOS 17 or later** (Settings → General → About) and a **passcode** set. The log needs the passcode to record when the screen locks.
- Your Windows laptop and a cable that connects the iPad to it.
- A **spare Apple ID** made just for this. Do not use your main one.
- An Android phone for a hotspot.
- A camera that can send by FTP (test 1) and its USB cable (test 4).

## Install

**On the laptop (once):**

1. Make the spare Apple ID at account.apple.com. It needs a phone number for its codes; yours is fine.
2. If iTunes or iCloud came from the Microsoft Store, uninstall them. Then install both from the links on sideloadly.io ("Web iTunes" 64-bit and "Web iCloud"). Sideloadly needs both.
3. Install **Sideloadly** from sideloadly.io. If Windows warns about the installer, choose "Run anyway".
4. Get the app file: open the repository on GitHub, signed in → **Actions** → the newest run with a green tick → **Artifacts** → `LivePhotoSpike-ipa`. Unzip it to get `LivePhotoSpike.ipa`. Each file stays there for 14 days.

**On the iPad (once):** set a passcode, and check Settings → General → Date & Time → **Set Automatically** is on. A wrong clock breaks the install.

**Install:**

5. Connect the iPad to the laptop by cable and unlock it. Tap **Trust** on the iPad and enter the passcode.
6. Open Sideloadly. Check the iPad's name shows at the top. Drop `LivePhotoSpike.ipa` on it, type the spare Apple ID, press **Start**, then type the spare Apple ID's password and the code Apple sends. Wait for "Done".
7. On the iPad: Settings → Privacy & Security → **Developer Mode** → on → **Restart**. This switch only appears after step 6. After the restart, unlock and tap **Turn On**.
8. On the iPad: Settings → General → VPN & Device Management → tap the spare Apple ID's email → **Trust**. This needs internet.
9. Open **LP Test**. It looks like an iPhone app in the middle of the screen; that is expected.

While LP Test is open, the iPad does not lock by itself. You lock it with the top button when a test says so.

The app stops opening after **7 days**. Share the log first, then install it again the same way (steps 4–6). The log is kept.

## Test 1: the camera sends photos by FTP

**Set up:** turn on the Android phone's hotspot. Connect both the iPad and the camera to it.

1. In LP Test, open the **FTP** tab → **Start receiving**. If the iPad asks to find devices on your local network, tap Allow, and tell me that it asked (or that it did not).
2. On the camera, set up FTP with:
   - the address shown on the FTP tab (the "Wi-Fi" line)
   - port `2121`
   - user `livephoto`
   - the password shown on the FTP tab
   - plain FTP (not FTPS), passive mode **on** (Canon cameras start with it off)
3. Keep LP Test open on the screen. Take 10 JPEG photos and send them.

**It passes when:** the tab shows 10 photos received.
**If you have cameras from more than one brand, do this for each.**

If the tab shows "Failed" or photos stop arriving after you left the app, press **Stop** if you see it, then **Start receiving**.

## Test 2: two hours with the screen locked

1. Unplug the charger. FTP tab → **Start receiving**.
2. **Keep-alive** tab → switch **Keep receiving when locked** on.
3. Lock the iPad.
4. Take one photo every 10 minutes for 2 hours.
5. At about 1 hour, take a 1-minute FaceTime audio call on the iPad. Then lock it again.
6. Some time later, play music from another app on the iPad for 5 minutes. Then lock it again.
7. After 2 hours, unlock and look at the FTP and Keep-alive tabs.

**It passes when:** every photo arrived, including the ones taken after the call, and "Longest gap" is under 60 seconds. If the only long gap is during the call and photos arrive afterwards, that is still useful: tell me the number.

Then switch Keep-alive **off**, lock the iPad and take a few photos over 15 minutes. We expect these to fail. Note what happens.

## Test 3: uploads finish while the iPad is locked

First, on the website, create an event called **iPhone test** and keep it open for uploads. These are real uploads to your account.

1. Check the **Keep-alive** switch is **off**.
2. **Upload** tab → sign in with your studio email and password. The password is not saved.
3. Choose **iPhone test** → **Prepare 10 test photos** (wait for "Prepared 10 of 10") → **Start background uploads**. This sends about 200 MB, so use Wi-Fi or a hotspot with enough data, and make sure the studio has that much storage free.
4. Lock the iPad at once. Wait 10 minutes, then unlock.
5. If **Complete finished** is greyed out, sign in again. Then tap it.

**It passes when:** every "sent" time is before you unlocked, each line says "HTTP 200", the 10 photos appear in the event's gallery, and the Log tab has a line "iOS woke the app". If all the uploads finished within a few seconds of locking, run it again.

You can delete the test event afterwards.

## Test 4: the camera connected by USB

1. In the camera, **protect** (lock) the newest photo on the card. Then set the camera's USB mode to PTP or MTP. On Sony, choose MTP or PC Remote. On Canon, turn the camera's Wi-Fi off.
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

If "app started" appears in the middle of a test in the log, iOS closed the app. That also resets the count of photos received.

The log has network addresses and file names in it. It does not have passwords.
