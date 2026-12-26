package nova.ears;

import android.content.*;
import android.media.*;
import android.media.audiofx.*;
import android.os.*;
import android.speech.*;
import java.io.*;
import java.util.*;

/** What the game cannot reach by itself on Android: a microphone that takes the
 *  phone's own speaker out again (so NOVA can be interrupted), and the phone's
 *  speech recogniser, given one finished sentence. Only static methods, called
 *  from scripts/nova_ears.gd; every one is quick and none ever throws. */
public final class Voice {
	private static final int RATE = 16000;
	private static volatile AudioRecord mic;
	private static Object echo, noise;
	private static final ByteArrayOutputStream heard = new ByteArrayOutputStream();
	private static volatile String told = "";
	private static volatile String partly = "";
	private static volatile int turn;
	private static SpeechRecognizer mind;
	private static int kind;             // 0 on the phone itself, 1 the phone's usual one
	private Voice() {}

	private static Context app() throws Exception {
		return (Context) Class.forName("android.app.ActivityThread").getMethod("currentApplication").invoke(null);
	}

	public static boolean open() {
		if (mic != null) return true;
		int[] ways = { MediaRecorder.AudioSource.VOICE_COMMUNICATION, MediaRecorder.AudioSource.VOICE_RECOGNITION };
		for (int i = 0; i < ways.length; i++) {
			AudioRecord made = null;
			try {
				int least = AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT);
				made = new AudioRecord(ways[i], RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, Math.max(least * 2, RATE));
				if (made.getState() != AudioRecord.STATE_INITIALIZED) { made.release(); continue; }
				try {
					if (AcousticEchoCanceler.isAvailable()) { AcousticEchoCanceler e = AcousticEchoCanceler.create(made.getAudioSessionId()); if (e != null) e.setEnabled(true); echo = e; }
					if (NoiseSuppressor.isAvailable()) { NoiseSuppressor n = NoiseSuppressor.create(made.getAudioSessionId()); if (n != null) n.setEnabled(true); noise = n; }
				} catch (Throwable t) { /* the plain microphone still hears */ }
				made.startRecording();
				if (made.getRecordingState() != AudioRecord.RECORDSTATE_RECORDING) { made.release(); continue; }
			} catch (Throwable t) { if (made != null) try { made.release(); } catch (Throwable u) { } continue; }
			synchronized (heard) { heard.reset(); }
			mic = made;
			final AudioRecord mine = made;
			Thread reader = new Thread(new Runnable() { public void run() { listen(mine); } }, "NovaMic");
			reader.setPriority(Thread.MAX_PRIORITY - 1);
			reader.start();
			return true;
		}
		return false;
	}

	private static void listen(AudioRecord mine) {
		byte[] piece = new byte[640];        // 20 ms
		while (mic == mine) {
			int n;
			try { n = mine.read(piece, 0, piece.length); } catch (Throwable t) { n = -1; }
			if (n < 0) { if (mic == mine) mic = null; break; }
			synchronized (heard) { if (heard.size() > RATE * 6) heard.reset(); heard.write(piece, 0, n); }
		}
		try { mine.stop(); } catch (Throwable t) { }
		try { mine.release(); } catch (Throwable t) { }
	}

	public static boolean isOpen() { return mic != null; }

	/** Everything since the last call: 16 bit, 16 kHz, one channel. */
	public static byte[] take() { synchronized (heard) { byte[] all = heard.toByteArray(); heard.reset(); return all; } }

	public static void close() {
		mic = null;                          // the reader lets go of it
		try { if (echo != null) ((AudioEffect) echo).release(); if (noise != null) ((AudioEffect) noise).release(); } catch (Throwable t) { }
		echo = noise = null;
	}

	/** 2: recognises on the phone itself; 1: with the phone's usual service;
	 *  3: only straight from the microphone (before Android 13); 0: cannot. */
	public static int understands() {
		try {
			if (Build.VERSION.SDK_INT < 33) return SpeechRecognizer.isRecognitionAvailable(app()) ? 3 : 0;
			if (SpeechRecognizer.isOnDeviceRecognitionAvailable(app())) return 2;
			return SpeechRecognizer.isRecognitionAvailable(app()) ? 1 : 0;
		} catch (Throwable t) { return 0; }
	}

	/** One sentence (nothing: it listens to the microphone itself), and words that are likely in it, one a line. */
	public static void ask(final byte[] sound, final String words, final String language, final boolean phoneOnly) {
		final int mine = ++turn;
		told = ""; partly = "";
		new Handler(Looper.getMainLooper()).post(new Runnable() { public void run() {
			try { begin(mine, sound, words, language, phoneOnly && !missing.contains(language)); } catch (Throwable t) { say(mine, "?" + t); }
		} });
	}

	/** Languages this phone has not loaded: its usual service hears them meanwhile. */
	private static final Set<String> missing = Collections.synchronizedSet(new HashSet<String>());

	private static void begin(final int mine, final byte[] sound, final String words, final String language, final boolean phoneOnly) throws Exception {
		int wish = phoneOnly ? 0 : 1;
		if (mind != null && kind != wish) { mind.destroy(); mind = null; }
		if (mind == null) mind = phoneOnly ? SpeechRecognizer.createOnDeviceSpeechRecognizer(app()) : SpeechRecognizer.createSpeechRecognizer(app());
		else mind.cancel();
		kind = wish;
		final Intent want = new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH);
		mind.setRecognitionListener(new RecognitionListener() {
			public void onReadyForSpeech(Bundle b) { }
			public void onBeginningOfSpeech() { }
			public void onRmsChanged(float v) { }
			public void onBufferReceived(byte[] b) { }
			public void onEndOfSpeech() { }
			public void onPartialResults(Bundle b) {
				ArrayList<String> all = b == null ? null : b.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION);
				if (mine == turn && all != null && !all.isEmpty()) partly = all.get(0);
			}
			public void onEvent(int i, Bundle b) { }
			public void onError(int code) {
				// 12, 13: not on this phone yet. It is fetched for later, and asked for elsewhere now.
				if (phoneOnly && (code == 12 || code == 13) && missing.add(language)) {
					try { Intent get = new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH); get.putExtra(RecognizerIntent.EXTRA_LANGUAGE, language); mind.triggerModelDownload(get); } catch (Throwable t) { }
					try { if (SpeechRecognizer.isRecognitionAvailable(app())) { begin(mine, sound, words, language, false); return; } } catch (Throwable t) { }
				}
				say(mine, "?" + code);
			}
			public void onResults(Bundle b) {
				ArrayList<String> all = b.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION);
				StringBuilder out = new StringBuilder();
				if (all != null) for (int i = 0; i < all.size(); i++) { if (i > 0) out.append('\n'); out.append(all.get(i)); }
				say(mine, out.length() == 0 ? "?" : out.toString());
			}
		});
		want.putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM);
		want.putExtra(RecognizerIntent.EXTRA_LANGUAGE, language);
		want.putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 5);
		want.putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, phoneOnly || !missing.contains(language));
		if (sound == null || sound.length == 0) {
			want.putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, false);
			want.putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true);
			want.putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 1300L);
			mind.startListening(want);
			return;
		}
		final ParcelFileDescriptor[] pipe = ParcelFileDescriptor.createPipe();
		want.putStringArrayListExtra(RecognizerIntent.EXTRA_BIASING_STRINGS, new ArrayList<String>(Arrays.asList(words.split("\n"))));
		want.putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE, pipe[0]);
		want.putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_CHANNEL_COUNT, 1);
		want.putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_ENCODING, AudioFormat.ENCODING_PCM_16BIT);
		want.putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_SAMPLING_RATE, RATE);
		mind.startListening(want);
		new Thread(new Runnable() { public void run() {
			OutputStream to = new ParcelFileDescriptor.AutoCloseOutputStream(pipe[1]);
			try { to.write(sound); to.write(new byte[RATE]); } catch (Throwable t) { }
			try { to.close(); } catch (Throwable t) { }
			try { Thread.sleep(6000); pipe[0].close(); } catch (Throwable t) { }
		} }, "NovaAsk").start();
	}

	private static void say(int mine, String words) { if (mine == turn) told = words; }

	/** What it reads while he still speaks. */
	public static String partly() { return partly; }
	/** Nobody waits for that answer any more. */
	public static void leave() {
		turn++;
		new Handler(Looper.getMainLooper()).post(new Runnable() { public void run() { try { if (mind != null) mind.cancel(); } catch (Throwable t) { } } });
	}

	/** "" while it thinks, "?..." when it failed, else the readings, best first. */
	public static String told() { return told; }
}
