# Koovu

Talk anywhere on your Mac. Koovu writes it where your cursor is.

You install one file: **Koovu.dmg**. It is free. There is no word limit and no Koovu subscription.

This build is for a Mac with Apple Silicon (M1, M2, M3, or M4) running macOS 13 or newer. It does not open on Windows, and it does not install on an iPhone.

Download the file from this release:

**[Koovu.dmg](https://github.com/iamyogesh2001/koovu/releases/download/v0.6.0/Koovu.dmg)**

The file is about 40 MB. Wait until the download finishes before you open it.

## Put it on your Mac

1. Open your Downloads folder.
2. Double-click **Koovu.dmg**.
3. A window opens. It says "Don't hold it in." On the left is the Koovu icon. On the right is a folder named Applications. A white arrow points from Koovu to Applications.
4. Drag the Koovu icon onto the Applications folder. Let go. Wait until the copy finishes.
5. Close the window. You can eject the Koovu disk on the desktop.
6. Open your Applications folder. Double-click **Koovu**.
7. The first time, the Mac may ask if you are sure. Click **Open**. Koovu is signed and notarized, so you can open it with a normal double-click.

Koovu lives in the menu bar, at the top of the screen. Look for the three white bars. Click that icon any time you want Settings, History, or Quit.

## The first window

Koovu opens a welcome window and walks you through setup. Click the white button at each step. You can press Back if you want to change something.

![Welcome to Koovu](docs/screenshots/01-welcome.jpg)

Click **Get Started**. A few short pictures explain what Koovu does. Click **Continue** until you reach the permissions step.

### Step 1. Turn on three switches

![Microphone, Accessibility, and Input Monitoring](docs/screenshots/02-permissions.jpg)

Click **Allow** on each row. The Mac opens System Settings on the right page and Koovu points at the switch.

- **Microphone.** So Koovu can hear you. Click Allow on the Mac's question too.
- **Accessibility.** So Koovu can type into Mail, Slack, Notes, Chrome, or whatever app you are using.
- **Input Monitoring.** So the hotkey works in every app. Turn Koovu's switch on, then quit Koovu and open it again from Applications. The hotkey stays asleep until you reopen it.

When a row says On, click **Continue**.

### Step 2. Pick the key you talk with

![Pick a hotkey](docs/screenshots/03-hotkey.jpg)

**F8** is already chosen. Click another key if you want a different one. Then pick how it starts:

- **Hold to talk.** Hold the key, speak, let go.
- **Double-tap.** Tap twice to start. Talk as long as you want. Tap once to stop.
- **Tap to start.** Tap once to start. Tap once to finish.

If the window says it cannot hear keys yet, the permission from step 1 is still off. You can still click a key in the picture. Then go back and turn Input Monitoring on.

Click **Continue**.

### Step 3. Choose what hears you

![Choose an engine and add a key](docs/screenshots/04-engine.jpg)

Pick one card.

- **Deepgram Live.** The words show up while you are still talking. A new Deepgram account comes with $200 of credit. You pay Deepgram after that, from their site.
- **Groq Whisper.** You talk, you stop, the text lands. Groq's free tier covers everyday use. This same key also runs the cleanup in the next step.
- **On your Mac**, on this screen, says Coming soon. That card is Koovu's own model, which is still being built. After setup you can open Settings and choose **On-device**. That one is Apple's speech model. The audio stays on your Mac. You can use it with no key. Cleanup, if you leave it on, still uses a Groq key.

Start with a Groq key even if you pick Deepgram, because cleanup uses Groq.

**To get a Groq key**

1. Click **Open Groq**. Sign in. It is free. The page is [console.groq.com/keys](https://console.groq.com/keys).
2. Click **Create API Key**. Name it Koovu.
3. Copy the key. Groq shows it one time.
4. Paste it in the box that says `gsk_…` and click **Save key**.

**To get a Deepgram key**, if you picked Deepgram Live

1. Click **Set up** on the Deepgram row.
2. Sign up at [console.deepgram.com](https://console.deepgram.com/signup).
3. Create an API key named Koovu. Choose the Admin role so Koovu can show how much credit is left.
4. Paste the key and click **Save key**.

Click **Continue**.

### Step 4. How tidy should the text be

![Cleanup levels](docs/screenshots/05-cleanup.jpg)

Koovu can take out the "um" and the "you know" and turn a ramble into a sentence. Pick one:

- **Light.** Takes out the filler. Keeps your words.
- **Medium.** The one most people want. Clean sentences.
- **Strong.** Shorter and sharper.

You can turn cleanup off later in Settings. When it is on, the text (not the recording) goes to Groq so it can be cleaned up. When it is off, that trip does not happen.

Click **Continue**.

### Step 5. An account, if you want one

![Sign in with an email code](docs/screenshots/06-account.jpg)

This step is optional. Click **Skip for now** and Koovu still works on this Mac.

If you want your dictionary and settings to follow you to another Mac, type your email and click **Send code**. Open the email, type the 6-digit code, and finish. There is no password.

![You are ready](docs/screenshots/07-ready.jpg)

Click **Start using Koovu**.

## Talk

1. Click into a text box. Notes, Mail, Slack, a browser, anywhere.
2. Press your key. With the suggested setup, that is **F8**.
3. Talk the way you talk.
4. Press the key again.

The text lands at the cursor. A small pill at the bottom of the screen shows while the microphone is open.

You can say "write this as an email", "new paragraph", or "make it a bullet list". Koovu treats those as instructions.

## The window you will use after that

Click the three bars in the menu bar and choose **Settings**.

**Home** shows today's words, your hotkey, and your recent dictation.

![Home](docs/screenshots/08-home.jpg)

**Settings** is where you change the engine, the microphone, the hotkey, cleanup, and your account.

![Settings](docs/screenshots/09-settings.jpg)

The engine menu has three choices:

- **On-device.** Apple's speech model on this Mac. The audio stays here.
- **Groq Whisper.** Fast cloud transcription with your Groq key. The audio goes from your Mac straight to Groq.
- **Deepgram Live.** Words appear while you talk. The audio goes straight to Deepgram.

Koovu never takes a copy of the recording onto a Koovu server.

**Dictionary** is your names and the fixes Koovu should remember.

![Dictionary](docs/screenshots/10-dictionary.jpg)

- Add a name under **Your words** when Koovu should always spell it that way.
- Under **Corrections**, if Koovu hears one thing and you meant another, teach it once. Every engine uses that correction after that.
- Leave **Learn from my fixes** on. After a dictation, if you correct a word in the text, Koovu can remember it.

**About** tells you the version and which engine is running.

## When something does not work

- **The hotkey does nothing.** System Settings, Privacy & Security, Input Monitoring. Turn Koovu on. Quit Koovu and open it again.
- **Nothing gets typed.** Accessibility is off. Turn it on for Koovu, then try again.
- **It cannot hear you.** Microphone is off, or the wrong mic is chosen. In Settings, set Microphone to Automatic, or pick the one you are wearing.
- **F8 does something else.** Pick another key in Settings. Function keys on a laptop sometimes need the Fn key as well, unless you turn on "Use F1, F2, etc. keys as standard function keys" in System Settings, Keyboard.
- **You installed an older Koovu before.** The Mac ties microphone and accessibility permission to the app's signature. Open Terminal, go to the Koovu folder if you have the source, and run `./reset.sh` once. Then open Koovu and allow the three switches again.
- **The Mac says the app is damaged.** Download **Koovu.dmg** again from the link at the top. Open that file. Drag Koovu to Applications again.

## Tell us what happened

Yes, you can comment. GitHub keeps the conversation on the project. You need a free GitHub account to write, and anyone can read it.

- A question, or "I got stuck on this step": open a [discussion](https://github.com/iamyogesh2001/koovu/discussions) and write it there. People reply underneath, like a comment thread.
- Something broke: open a [new issue](https://github.com/iamyogesh2001/koovu/issues/new). Write what you clicked, what you expected, and what the Mac did instead.

## What it costs

Koovu is free. A Groq key is free for normal personal use. A new Deepgram account starts with $200 of credit, then you pay Deepgram directly. On-device listening does not need a key. Heavy cloud use is a few dollars a month, billed by Groq or Deepgram, not by Koovu.

## If you want to build it yourself

You do not need this to install Koovu. The DMG above is the app.

```bash
git clone https://github.com/iamyogesh2001/koovu.git
cd koovu
./build.sh
```

`./build.sh` makes `dist/Koovu.app` and `Koovu.dmg`, then signs and notarizes them. That needs a Developer ID certificate and a notarization keychain profile named `koovu-notary`.

To run from source without packaging:

```bash
python3 -m venv venv && source venv/bin/activate
pip install -r requirements.txt
python3 koovu.py
```

MIT license.
