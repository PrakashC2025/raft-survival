package nova.ears;

import android.content.*;
import android.graphics.ImageFormat;
import android.media.*;
import android.net.Uri;
import android.os.*;
import android.provider.MediaStore;
import java.io.*;
import java.nio.ByteBuffer;
import java.util.*;
import java.util.concurrent.*;

/** Writes the game's own picture and sound into an MP4 and hands it to the
 *  phone's gallery. Nothing else of the screen, and no microphone. Everything
 *  slow happens on one thread of its own; a frame that comes too fast is left
 *  out instead of waited for. Called from scripts/nova_film.gd. */
public final class Film {
	private static final int WAIT = 3;                    // pictures that may stand in line
	private static volatile Film now;
	private static volatile String state = "";            // "", "on", "saving", "done|name|uri", "?why"
	private final LinkedBlockingQueue<Object[]> line = new LinkedBlockingQueue<Object[]>();
	private final Semaphore room = new Semaphore(WAIT);
	private final int wide, high, voice;
	private volatile String name;
	private MediaCodec eye, ear;
	private MediaMuxer box;
	private int eyeTrack = -1, earTrack = -1;
	private boolean open;
	private long heard;                                   // sound frames so far
	private long lastPicture = -1, lastSound = -1;
	private final ArrayList<Object[]> early = new ArrayList<Object[]>();
	private File file;

	private Film(String n, int w, int h, int a) { name = n; wide = w; high = h; voice = a; }

	private static Context app() throws Exception {
		return (Context) Class.forName("android.app.ActivityThread").getMethod("currentApplication").invoke(null);
	}
	public static String told() { return state; }

	public static boolean start(String name, int wide, int high, int rate, int bits, int voice) {
		if (now != null) return false;
		Film f = new Film(name, wide, high, voice);
		try {
			File dir = app().getExternalFilesDir(Environment.DIRECTORY_MOVIES);
			if (dir == null) dir = app().getFilesDir();
			dir.mkdirs();
			if (dir.getUsableSpace() < 300L << 20) { state = "?space"; return false; }
			f.file = new File(dir, "film-" + System.currentTimeMillis() + ".mp4");
			MediaFormat v = MediaFormat.createVideoFormat("video/avc", wide, high);
			v.setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible);
			v.setInteger(MediaFormat.KEY_BIT_RATE, bits);
			v.setInteger(MediaFormat.KEY_FRAME_RATE, rate);
			v.setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 2);
			f.eye = MediaCodec.createEncoderByType("video/avc");
			f.eye.configure(v, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE);
			f.eye.start();
			if (voice > 0) try {
				MediaFormat a = MediaFormat.createAudioFormat("audio/mp4a-latm", voice, 2);
				a.setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC);
				a.setInteger(MediaFormat.KEY_BIT_RATE, 96000);
				a.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 16384);
				f.ear = MediaCodec.createEncoderByType("audio/mp4a-latm");
				f.ear.configure(a, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE);
				f.ear.start();
			} catch (Throwable t) { if (f.ear != null) try { f.ear.release(); } catch (Throwable u) { } f.ear = null; }
			f.box = new MediaMuxer(f.file.getPath(), MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4);
		} catch (Throwable t) { state = "?" + t; f.drop(); return false; }
		now = f;
		state = "on";
		final Film mine = f;
		Thread hand = new Thread(new Runnable() { public void run() { mine.work(); } }, "NovaFilm");
		hand.setPriority(Thread.MIN_PRIORITY + 1);
		hand.start();
		return true;
	}
	/** RGBA, top row first. False when it was left out. */
	public static boolean frame(byte[] rgba, int ms) {
		Film f = now;
		if (f == null || rgba.length < f.wide * f.high * 4 || !f.room.tryAcquire()) return false;
		f.line.add(new Object[] { 0, rgba, Long.valueOf(ms * 1000L) });
		return true;
	}
	/** Two channels of 32 bit floats, as Godot gives them. */
	public static void sound(byte[] floats) {
		Film f = now;
		if (f != null && f.ear != null && f.line.size() < 200) f.line.add(new Object[] { 1, floats });
	}
	public static void name(String n) { Film f = now; if (f != null) f.name = n; }
	public static void stop() {
		Film f = now;
		if (f == null) return;
		now = null;
		state = "saving";
		f.line.add(new Object[] { 2 });
	}

	private void work() {
		String end;
		try {
			while (true) {
				Object[] job = line.poll(20, TimeUnit.SECONDS);
				if (job == null) { if (now != this) break; continue; }
				int kind = (Integer) job[0];
				if (kind == 0) { try { picture((byte[]) job[1], (Long) job[2]); } finally { room.release(); } }
				else if (kind == 1) noise((byte[]) job[1]);
				else break;
				drain(eye, true, false);
				if (ear != null) drain(ear, false, false);
			}
			close(eye, true);
			if (ear != null) close(ear, false);
			if (!open) throw new IOException("empty");
			box.stop();
			end = "done|" + name + "|" + publish();
		} catch (Throwable t) { end = "?" + t; if (file != null) file.delete(); }
		if (now == this) now = null;
		drop();
		state = end;
	}

	private void picture(byte[] rgba, long us) throws Exception {
		if (us <= lastPicture) us = lastPicture + 1000;
		int at = eye.dequeueInputBuffer(40000);
		if (at < 0) return;
		Image to = eye.getInputImage(at);
		if (to == null || to.getFormat() != ImageFormat.YUV_420_888) { eye.queueInputBuffer(at, 0, 0, us, 0); return; }
		Image.Plane[] p = to.getPlanes();
		yuv(rgba, wide, high, p[0].getBuffer(), p[0].getRowStride(), p[0].getPixelStride(),
			p[1].getBuffer(), p[2].getBuffer(), p[1].getRowStride(), p[1].getPixelStride(), p[2].getRowStride(), p[2].getPixelStride());
		lastPicture = us;
		eye.queueInputBuffer(at, 0, wide * high * 3 / 2, us, 0);
	}

	/** BT.601, limited range: what every phone's gallery expects at this size. */
	static void yuv(byte[] c, int w, int h, ByteBuffer y, int yRow, int yStep, ByteBuffer u, ByteBuffer v, int uRow, int uStep, int vRow, int vStep) {
		byte[] row = new byte[(w - 1) * yStep + 1];
		int y0 = y.position(), u0 = u.position(), v0 = v.position();
		for (int j = 0; j < h; j++) {
			int s = j * w * 4;
			if (yStep == 1) {
				for (int i = 0; i < w; i++, s += 4) row[i] = (byte) (16 + ((66 * (c[s] & 255) + 129 * (c[s + 1] & 255) + 25 * (c[s + 2] & 255) + 128) >> 8));
				y.position(y0 + j * yRow); y.put(row, 0, w);
			} else for (int i = 0; i < w; i++, s += 4) y.put(y0 + j * yRow + i * yStep, (byte) (16 + ((66 * (c[s] & 255) + 129 * (c[s + 1] & 255) + 25 * (c[s + 2] & 255) + 128) >> 8)));
			if ((j & 1) != 0) continue;
			s = j * w * 4;
			for (int i = 0; i < w / 2; i++, s += 8) {
				int r = c[s] & 255, g = c[s + 1] & 255, b = c[s + 2] & 255;
				u.put(u0 + j / 2 * uRow + i * uStep, (byte) (128 + ((-38 * r - 74 * g + 112 * b + 128) >> 8)));
				v.put(v0 + j / 2 * vRow + i * vStep, (byte) (128 + ((112 * r - 94 * g - 18 * b + 128) >> 8)));
			}
		}
	}

	private void noise(byte[] floats) throws Exception {
		java.nio.FloatBuffer in = ByteBuffer.wrap(floats).order(java.nio.ByteOrder.LITTLE_ENDIAN).asFloatBuffer();
		byte[] pcm = new byte[in.remaining() * 2];
		for (int i = 0; i < pcm.length; i += 2) { int s = (int) (Math.max(-1f, Math.min(1f, in.get())) * 32767f); pcm[i] = (byte) s; pcm[i + 1] = (byte) (s >> 8); }
		int from = 0;
		while (from < pcm.length) {
			int at = ear.dequeueInputBuffer(20000);
			if (at < 0) return;
			ByteBuffer to = ear.getInputBuffer(at);
			to.clear();
			int n = Math.min(to.remaining() & ~3, pcm.length - from);
			to.put(pcm, from, n);
			ear.queueInputBuffer(at, 0, n, heard * 1000000L / voice, 0);
			heard += n / 4;
			from += n;
			drain(ear, false, false);
		}
	}

	private void close(MediaCodec c, boolean picture) throws Exception {
		for (int i = 0; i < 50; i++) {
			int at = c.dequeueInputBuffer(20000);
			if (at >= 0) { c.queueInputBuffer(at, 0, 0, picture ? lastPicture + 50000 : heard * 1000000L / voice, MediaCodec.BUFFER_FLAG_END_OF_STREAM); break; }
			drain(c, picture, false);
		}
		drain(c, picture, true);
	}

	private void drain(MediaCodec c, boolean picture, boolean all) throws Exception {
		MediaCodec.BufferInfo i = new MediaCodec.BufferInfo();
		for (int idle = 0; idle < 100;) {
			int at = c.dequeueOutputBuffer(i, all ? 20000 : 0);
			if (at == MediaCodec.INFO_TRY_AGAIN_LATER) { if (!all) return; idle++; continue; }
			if (at == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
				if (picture) eyeTrack = box.addTrack(c.getOutputFormat()); else earTrack = box.addTrack(c.getOutputFormat());
				begin(false);
				continue;
			}
			if (at < 0) continue;
			if (i.size > 0 && (i.flags & MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0) {
				ByteBuffer b = c.getOutputBuffer(at);
				b.position(i.offset); b.limit(i.offset + i.size);
				if (open) write(picture, b, i);
				else {
					byte[] keep = new byte[i.size]; b.get(keep);
					MediaCodec.BufferInfo k = new MediaCodec.BufferInfo(); k.set(0, i.size, i.presentationTimeUs, i.flags);
					early.add(new Object[] { picture, ByteBuffer.wrap(keep), k });
					if (early.size() > 400) begin(true);       // no sound came: a silent film
				}
			}
			boolean last = (i.flags & MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0;
			c.releaseOutputBuffer(at, false);
			if (last) { if (picture) begin(true); return; }
		}
	}
	private void begin(boolean anyway) {
		if (open || eyeTrack < 0 || ear != null && earTrack < 0 && !anyway) return;
		box.start();
		open = true;
		for (Object[] e : early) write((Boolean) e[0], (ByteBuffer) e[1], (MediaCodec.BufferInfo) e[2]);
		early.clear();
	}
	private void write(boolean picture, ByteBuffer b, MediaCodec.BufferInfo i) {
		int track = picture ? eyeTrack : earTrack;
		if (track < 0) return;
		if (!picture) { if (i.presentationTimeUs <= lastSound) i.presentationTimeUs = lastSound + 1; lastSound = i.presentationTimeUs; }
		box.writeSampleData(track, b, i);
	}
	private void drop() {
		try { if (eye != null) eye.release(); } catch (Throwable t) { }
		try { if (ear != null) ear.release(); } catch (Throwable t) { }
		try { if (box != null) box.release(); } catch (Throwable t) { }
		eye = ear = null; box = null;
	}

	/** Into Movies/Ocean Survival of the gallery; older phones keep it in the game's folder. */
	private String publish() throws Exception {
		if (Build.VERSION.SDK_INT < 29) {                 // no permission for the gallery: let it look here
			File nice = new File(file.getParentFile(), name + ".mp4");
			if (!nice.exists() && file.renameTo(nice)) file = nice;
			final String[] got = { null };
			final CountDownLatch seen = new CountDownLatch(1);
			MediaScannerConnection.scanFile(app(), new String[] { file.getPath() }, new String[] { "video/mp4" }, new MediaScannerConnection.OnScanCompletedListener() {
				public void onScanCompleted(String path, Uri uri) { if (uri != null) got[0] = uri.toString(); seen.countDown(); }
			});
			seen.await(6, TimeUnit.SECONDS);
			return got[0] != null ? got[0] : file.getPath();
		}
		ContentResolver to = app().getContentResolver();
		ContentValues v = new ContentValues();
		v.put(MediaStore.MediaColumns.DISPLAY_NAME, name + ".mp4");
		v.put(MediaStore.MediaColumns.MIME_TYPE, "video/mp4");
		v.put("relative_path", "Movies/Ocean Survival");
		v.put("is_pending", 1);
		Uri at = to.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, v);
		if (at == null) return file.getPath();
		try {
			OutputStream out = to.openOutputStream(at);
			InputStream in = new FileInputStream(file);
			byte[] some = new byte[1 << 16]; int n;
			while ((n = in.read(some)) > 0) out.write(some, 0, n);
			in.close(); out.close();
			v = new ContentValues(); v.put("is_pending", 0);
			to.update(at, v, null, null);
			file.delete();
			return at.toString();
		} catch (Throwable t) { try { to.delete(at, null, null); } catch (Throwable u) { } return file.getPath(); }
	}

	/** Shows a saved film in the phone's own player. */
	public static boolean show(String uri) {
		try {
			if (!uri.startsWith("content:")) return false;
			Intent i = new Intent(Intent.ACTION_VIEW);
			i.setDataAndType(Uri.parse(uri), "video/mp4");
			i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_GRANT_READ_URI_PERMISSION);
			app().startActivity(i);
			return true;
		} catch (Throwable t) { return false; }
	}
}
