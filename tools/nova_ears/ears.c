// NovaEars: hears one sentence, offline, in English or Tamil (whatever the model knows). A small GDExtension in plain C
// round ONNX Runtime (MIT), which is opened only when the mic is first used, so
// a player who never talks to NOVA pays nothing. Besides the words it can say
// which of many known phrases sounds most like what was said: that is how she
// understands an accent, or a sentence that is a little wrong. See build.sh.
#include "gdextension_interface.h"
#include "onnxruntime_c_api.h"
#include <stddef.h>
void *dlopen(const char *, int);
void *dlsym(void *, const char *);

typedef struct { uint64_t p; } Name;      // String and StringName: one pointer
#define VOCAB me->vocab                   // English 1025, Tamil 257; the last one is CTC's blank
#define BLANK (me->vocab - 1)
#define PIECES 1025
#define PIECE 32                          // bytes; a Tamil letter has three
#define PHRASE 242
#define ARCS 1200
#define LONGEST 700                       // frames of 40 ms
typedef struct {
	OrtEnv *env; OrtSessionOptions *options; OrtSession *mind; OrtMemoryInfo *here;
	char pieces[PIECES][PIECE]; uint8_t size[PIECES]; int vocab; int16_t shelf[4096];
	float mel[80][257], window[400], cosine[256], sine[256];
	float *odds; int frames, room;          // what the last sentence sounded like: log odds per frame
	float lead[LONGEST], tail[LONGEST + 1], bare[LONGEST + 1], spot[LONGEST];
	char text[1024];
} Ears;

static GDExtensionClassLibraryPtr lib;
static GDExtensionInterfaceMemAlloc mem;
static GDExtensionInterfaceMemFree unmem;
static GDExtensionInterfaceStringNameNewWithUtf8Chars new_name;
static GDExtensionInterfaceStringNewWithUtf8Chars new_string;
static GDExtensionInterfaceStringToUtf8Chars to_utf8;
static GDExtensionInterfacePackedFloat32ArrayOperatorIndexConst sample_at;
static GDExtensionInterfaceClassdbConstructObject2 construct;
static GDExtensionInterfaceObjectSetInstance set_instance;
static GDExtensionPtrDestructor free_string, free_name, free_floats;
static GDExtensionVariantFromTypeConstructorFunc from_bool, from_string;
static GDExtensionTypeFromVariantConstructorFunc to_string, to_int, to_floats;
static Name class_name, base_name;

static const OrtApi *ort;
static double (*c_cos)(double), (*c_sin)(double), (*c_log)(double), (*c_exp)(double);

static int open_library(const char *path) {
	if (ort) return 1;
	void *math = dlopen("libm.so", 2);
	if (!math) math = dlopen("libm.so.6", 2);
	void *so = dlopen(path, 2);
	if (!so || !math) return 0;
	c_cos = dlsym(math, "cos"); c_sin = dlsym(math, "sin"); c_log = dlsym(math, "log"); c_exp = dlsym(math, "exp");
	const OrtApiBase *(*base)(void) = dlsym(so, "OrtGetApiBase");
	if (!base || !c_cos || !c_sin || !c_log || !c_exp) return 0;
	ort = base()->GetApi(17);
	return ort != NULL;
}
static int good(OrtStatus *s) { if (!s) return 1; ort->ReleaseStatus(s); return 0; }

static void zero(void *at, size_t n) { volatile char *p = at; while (n--) *p++ = 0; }
static void text_of(GDExtensionConstStringPtr s, char *out, int room) {
	GDExtensionInt n = to_utf8(s, out, room - 1);
	out[n < room - 1 ? n : room - 1] = 0;
}
static const char *join(char *out, const char *a, const char *b) {
	int i = 0;
	while (*a && i < 500) out[i++] = *a++;
	while (*b && i < 511) out[i++] = *b++;
	out[i] = 0;
	return out;
}

static uint32_t mark(const char *s, int n) {
	uint32_t h = 2166136261u;
	while (n--) h = (h ^ (uint8_t)*s++) * 16777619u;
	return (h ^ h >> 15) & 4095;
}
static int piece(const Ears *me, const char *s, int n) {
	for (uint32_t at = mark(s, n); me->shelf[at] >= 0; at = (at + 1) & 4095) {
		int k = me->shelf[at], i = 0;
		if (me->size[k] != n) continue;
		while (i < n && me->pieces[k][i] == s[i]) i++;
		if (i == n) return k;
	}
	return -1;
}
// tokens.txt holds "piece id" lines in order.
static int read_pieces(Ears *me, const char *b) {
	for (int i = 0; i < 4096; i++) me->shelf[i] = -1;
	me->vocab = 0;
	for (int k = 0; k < PIECES && *b; k++) {
		int n = 0;
		while (*b && *b != ' ') {
			char c = *b++;
			if (c == '\xe2' && b[0] == '\x96' && b[1] == '\x81') { c = '_'; b += 2; }
			if (n < PIECE - 1) me->pieces[k][n++] = c;
		}
		me->size[k] = (uint8_t)n; me->vocab = k + 1;
		while (*b && *b != '\n') b++;
		if (*b) b++;
		if (!n || me->pieces[k][0] == '<') continue;
		uint32_t at = mark(me->pieces[k], n);
		while (me->shelf[at] >= 0) at = (at + 1) & 4095;
		me->shelf[at] = (int16_t)k;
	}
	return me->vocab > 1;
}
static double hertz(double mel) { return mel < 15 ? mel * 200 / 3 : 1000 * c_exp((mel - 15) * .06875177742094912); }
static void tables(Ears *me) {
	for (int i = 0; i < 400; i++) me->window[i] = (float)(.5 - .5 * c_cos(6.283185307179586 * i / 399));
	for (int i = 0; i < 256; i++) { me->cosine[i] = (float)c_cos(6.283185307179586 * i / 512); me->sine[i] = (float)c_sin(6.283185307179586 * i / 512); }
	double top = 15 + c_log(8) / .06875177742094912;
	for (int m = 0; m < 80; m++) {
		double a = hertz(top * m / 81), b = hertz(top * (m + 1) / 81), c = hertz(top * (m + 2) / 81);
		for (int k = 0; k < 257; k++) {
			double f = k * 31.25, up = (f - a) / (b - a), down = (c - f) / (c - b), v = up < down ? up : down;
			me->mel[m][k] = v > 0 ? (float)(v * 2 / (c - a)) : 0;
		}
	}
}

// load(library, folder, threads) -> bool. Slow: call it from a thread.
static int ears_load(Ears *me, GDExtensionConstStringPtr library, GDExtensionConstStringPtr folder, GDExtensionConstStringPtr words, int threads) {
	char path[512], dir[512], m[512];
	if (me->mind) return 1;
	text_of(library, path, 512);
	text_of(folder, dir, 512);
	if (!open_library(path)) return 0;
	int size = (int)to_utf8(words, NULL, 0);
	char *list = mem(size + 1);
	text_of(words, list, size + 1);
	int whole = read_pieces(me, list);
	unmem(list);
	if (!whole) return 0;
	tables(me);
	return good(ort->CreateEnv(ORT_LOGGING_LEVEL_ERROR, "ears", &me->env))
		&& good(ort->CreateSessionOptions(&me->options))
		&& good(ort->SetIntraOpNumThreads(me->options, threads))
		&& good(ort->AddSessionConfigEntry(me->options, "session.intra_op.allow_spinning", "0"))   // the game needs the processor
		&& good(ort->CreateSession(me->env, join(m, dir, "model.onnx"), me->options, &me->mind))
		&& good(ort->CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &me->here));
}

static void fourier(const Ears *me, float *re, float *im) {
	for (int i = 1, j = 0; i < 512; i++) {
		int bit = 256;
		for (; j & bit; bit >>= 1) j ^= bit;
		j ^= bit;
		if (i < j) { float t = re[i]; re[i] = re[j]; re[j] = t; }     // im is still empty
	}
	for (int n = 2; n <= 512; n <<= 1)
		for (int i = 0; i < 512; i += n)
			for (int k = 0; k < n / 2; k++) {
				float c = me->cosine[k * 512 / n], s = -me->sine[k * 512 / n];
				int a = i + k, b = a + n / 2;
				float x = re[b] * c - im[b] * s, y = re[b] * s + im[b] * c;
				re[b] = re[a] - x; im[b] = im[a] - y; re[a] += x; im[a] += y;
			}
}

// hear(samples at 16 kHz, count) -> the words in them. Remembers how they sounded for match().
static void ears_hear(Ears *me, const float *x, int64_t count) {
	me->text[0] = 0; me->frames = 0;
	if (!me->mind || count < 1600) return;
	int T = 1 + (int)(count / 160);
	float *f = mem(sizeof(float) * 80 * T), re[512], im[512];
	for (int t = 0; t < T; t++) {
		for (int i = 0; i < 512; i++) re[i] = im[i] = 0;
		for (int i = 0; i < 400; i++) {
			int64_t at = (int64_t)t * 160 - 200 + i;
			if (at >= 0 && at < count) re[56 + i] = (x[at] - (at ? .97f * x[at - 1] : 0)) * me->window[i];
		}
		fourier(me, re, im);
		for (int k = 0; k < 257; k++) re[k] = re[k] * re[k] + im[k] * im[k];
		for (int m = 0; m < 80; m++) {
			float sum = 5.9604645e-8f;
			for (int k = 0; k < 257; k++) sum += me->mel[m][k] * re[k];
			f[m * T + t] = (float)c_log(sum);
		}
	}
	for (int m = 0; m < 80; m++) {              // the same voice, loud or quiet, near or far
		double mean = 0, var = 0;
		for (int t = 0; t < T; t++) mean += f[m * T + t];
		mean /= T;
		for (int t = 0; t < T; t++) var += (f[m * T + t] - mean) * (f[m * T + t] - mean);
		double by = 1 / (__builtin_sqrt(var / (T - 1)) + 1e-5);
		for (int t = 0; t < T; t++) f[m * T + t] = (float)((f[m * T + t] - mean) * by);
	}
	OrtValue *in[2] = { 0, 0 }, *out = 0;
	OrtTensorTypeAndShapeInfo *shape = 0;
	int64_t size[3] = { 1, 80, T }, one = 1, length = T, got[3] = { 0, 0, 0 };
	const char *ask[2] = { "audio_signal", "length" }, *give[1] = { "logprobs" };
	float *odds = 0;
	if (good(ort->CreateTensorWithDataAsOrtValue(me->here, f, sizeof(float) * 80 * T, size, 3, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &in[0]))
		&& good(ort->CreateTensorWithDataAsOrtValue(me->here, &length, 8, &one, 1, ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64, &in[1]))
		&& good(ort->Run(me->mind, NULL, ask, (const OrtValue *const *)in, 2, give, 1, &out))
		&& good(ort->GetTensorTypeAndShape(out, &shape)) && good(ort->GetDimensions(shape, got, 3))
		&& got[2] == VOCAB && good(ort->GetTensorMutableData(out, (void **)&odds))) {
		if (got[1] > me->room) { if (me->odds) unmem(me->odds); me->room = (int)got[1] + 50; me->odds = mem(sizeof(float) * VOCAB * me->room); }
		me->frames = got[1] < LONGEST ? (int)got[1] : LONGEST;
		int n = 0, before = BLANK;
		for (int t = 0; t < me->frames; t++) {
			const float *p = odds + t * VOCAB;
			float *q = me->odds + t * VOCAB;
			int best = 0;
			for (int k = 1; k < VOCAB; k++) if (p[k] > p[best]) best = k;
			for (int k = 0; k < VOCAB; k++) q[k] = p[k] - p[best];
			if (best != before && best != BLANK)
				for (int i = 0; i < me->size[best] && n < 1022; i++) { char c = me->pieces[best][i]; if (c != '_' || n) me->text[n++] = c == '_' ? ' ' : c; }
			before = best;
		}
		me->text[n] = 0;
	}
	if (shape) ort->ReleaseTensorTypeAndShapeInfo(shape);
	if (out) ort->ReleaseValue(out);
	if (in[0]) ort->ReleaseValue(in[0]);
	if (in[1]) ort->ReleaseValue(in[1]);
	unmem(f);
}

// How well one phrase explains what was heard: 0 perfect, less for every sound
// that fits badly (never below -FLOOR a frame) and every sound left over.
#define FLOOR 12.f
#define SPARE 8.f
#define SMALL 1.5f
#define NONE -1e9f
#define SPARED(p) ((p)[BLANK] < 0 ? -SPARE : 0)
// The frames before it are worth lead[], those behind it tail[] (or nothing: `out`
// then gets its worth when it ends at each frame).
static float explain(const Ears *me, const char *s, int L, int start, float *out) {
	int from[ARCS], to[ARCS], tok[ARCS], first[PHRASE], A = 0;
	float gap[PHRASE], next[PHRASE], arc[ARCS], best[PHRASE], second[PHRASE];
	int who[PHRASE];
	for (int j = 1; j <= L; j++) {                 // arcs in the order of their end
		first[j] = A;
		for (int n = 1; n <= j && n < PIECE && A < ARCS; n++) {
			int k = piece(me, s + j - n, n);
			if (k >= 0) { from[A] = j - n; to[A] = j; tok[A] = k; arc[A++] = NONE; }
		}
	}
	first[0] = 0;
	for (int i = 0; i <= L; i++) gap[i] = NONE;
	gap[0] = 0;
	float before = 0, all = NONE;
	for (int t = start; t < me->frames; t++) {
		const float *p = me->odds + t * VOCAB;
		before += SPARED(p);
		#define FITS(k) (p[k] < -FLOOR ? -FLOOR : p[k])
		for (int i = 0; i <= L; i++) { best[i] = second[i] = NONE; who[i] = -1; next[i] = gap[i]; }
		for (int a = 0; a < A; a++) {
			int j = to[a];
			if (arc[a] > next[j]) next[j] = arc[a];
			if (arc[a] > best[j]) { second[j] = best[j]; best[j] = arc[a]; who[j] = tok[a]; }
			else if (arc[a] > second[j]) second[j] = arc[a];
		}
		for (int a = 0; a < A; a++) {
			int i = from[a];
			float v = arc[a] > gap[i] ? arc[a] : gap[i], w = who[i] == tok[a] ? second[i] : best[i];
			arc[a] = (w > v ? w : v) + FITS(tok[a]);
		}
		for (int i = 0; i <= L; i++) gap[i] = next[i] + FITS(BLANK);
		float lead = start || out ? before : me->lead[t], end;
		if (lead > gap[0]) gap[0] = lead;
		end = gap[L];
		for (int a = first[L]; a < A; a++) if (arc[a] > end) end = arc[a];
		if (out) out[t] = end;
		else if (end + me->tail[t + 1] > all) all = end + me->tail[t + 1];
	}
	return all;
}
// A name or a small word before or behind the question costs next to nothing.
static void edges(Ears *me) {
	static const struct { const char *s; int n; } front[] = { { "_nova", 5 }, { "_hi_nova", 8 }, { "_hey_nova", 9 }, { "_hello_nova", 11 }, { "_okay_nova", 10 }, { "_okay", 5 }, { "_please", 7 }, { "_now", 4 }, { "_so", 3 }, { "_and", 4 }, { "_நோவா", 13 }, { "_இப்போ", 16 }, { "_சரி", 10 } },
		back[] = { { "_nova", 5 }, { "_please", 7 }, { "_now", 4 }, { "_here", 5 }, { "_today", 6 }, { "_நோவா", 13 }, { "_சொல்லு", 19 } };
	int T = me->frames;
	float sum = 0;
	me->tail[T] = 0;
	me->bare[T] = 0;
	for (int t = T - 1; t >= 0; t--) me->bare[t] = me->tail[t] = me->tail[t + 1] + SPARED(me->odds + t * VOCAB);
	for (int t = 0; t < T; t++) me->lead[t] = sum += SPARED(me->odds + t * VOCAB);
	for (int w = 0; w < 13; w++) {
		explain(me, front[w].s, front[w].n, 0, me->spot);
		for (int t = 0; t < T; t++) {
			float v = me->spot[t] - SMALL, u = t ? me->lead[t - 1] + SPARED(me->odds + t * VOCAB) : NONE;
			if (v < u) v = u;
			if (v > me->lead[t]) me->lead[t] = v;
		}
	}
	for (int w = 0; w < 7; w++)
		for (int from = T - 1; from > 0; from--) {
			explain(me, back[w].s, back[w].n, from, me->spot);
			for (int t = from; t < T; t++) if (me->spot[t] + me->bare[t + 1] - SMALL > me->tail[from]) me->tail[from] = me->spot[t] + me->bare[t + 1] - SMALL;
		}
}
static int put(char *o, int v) { char d[12]; int n = 0, m = 0; if (v < 0) { o[m++] = '-'; v = -v; } do d[n++] = (char)('0' + v % 10); while (v /= 10); while (n) o[m++] = d[--n]; return m; }

// match("phrase\nphrase...") -> "line score line score ... sounds": the nearest ones, scores times ten.
#define NEAREST 12
static void ears_match(Ears *me, GDExtensionConstStringPtr phrases) {
	int size = (int)to_utf8(phrases, NULL, 0), line = 0, top[NEAREST], n = 0, sounds = 0;
	float worth[NEAREST];
	char *list = mem(size + 1), one[PHRASE];
	for (int i = 0; i < NEAREST; i++) { top[i] = -1; worth[i] = NONE; }
	text_of(phrases, list, size + 1);
	edges(me);
	for (int t = 0; t < me->frames; t++) sounds += me->odds[t * VOCAB + BLANK] < 0;
	for (const char *b = list; *b && me->frames; line++) {
		int L = 1;
		one[0] = '_';
		for (; *b && *b != '\n'; b++) if (L < PHRASE - 2) one[L++] = *b == ' ' ? '_' : *b;
		if (*b) b++;
		float v = explain(me, one, L, 0, NULL);
		for (int i = 0; i < NEAREST; i++) if (v > worth[i]) {
			for (int k = NEAREST - 1; k > i; k--) { worth[k] = worth[k - 1]; top[k] = top[k - 1]; }
			worth[i] = v; top[i] = line;
			break;
		}
	}
	unmem(list);
	for (int i = 0; i < NEAREST && top[i] >= 0; i++) { n += put(me->text + n, top[i]); me->text[n++] = ' '; n += put(me->text + n, (int)(worth[i] * 10)); me->text[n++] = ' '; }
	n += put(me->text + n, sounds);
	me->text[n] = 0;
}
static void ears_close(Ears *me) {
	if (me->here) ort->ReleaseMemoryInfo(me->here);
	if (me->mind) ort->ReleaseSession(me->mind);
	if (me->options) ort->ReleaseSessionOptions(me->options);
	if (me->env) ort->ReleaseEnv(me->env);
	if (me->odds) unmem(me->odds);
	me->here = 0; me->mind = 0; me->options = 0; me->env = 0; me->odds = 0; me->room = me->frames = 0;
}

// ---- Godot's two ways of calling a method. `which`: 0 load, 1 hear, 2 match, 3 close.
static void ptr_call(void *which, GDExtensionClassInstancePtr self, const GDExtensionConstTypePtr *a, GDExtensionTypePtr r) {
	Ears *me = self;
	switch ((intptr_t)which) {
		case 0: *(uint8_t *)r = (uint8_t)ears_load(me, a[0], a[1], a[2], (int)*(const int64_t *)a[3]); break;
		case 1:
			ears_hear(me, sample_at(a[0], 0), *(const int64_t *)a[1]);
			free_string(r);
			new_string(r, me->text);
			break;
		case 2:
			ears_match(me, a[0]);
			free_string(r);
			new_string(r, me->text);
			break;
		default: ears_close(me);
	}
}
static void var_call(void *which, GDExtensionClassInstancePtr self, const GDExtensionConstVariantPtr *a, GDExtensionInt n, GDExtensionVariantPtr r, GDExtensionCallError *err) {
	Ears *me = self;
	int64_t kind = (intptr_t)which;
	err->error = GDEXTENSION_CALL_OK;
	static const int takes[4] = { 4, 2, 1, 0 };
	if (n != takes[kind]) { err->error = n < takes[kind] ? GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS : GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS; err->expected = takes[kind]; return; }
	Name x, y, z;
	if (kind == 0) {
		int64_t t; uint8_t ok;
		to_string(&x, (void *)a[0]); to_string(&y, (void *)a[1]); to_string(&z, (void *)a[2]); to_int(&t, (void *)a[3]);
		ok = (uint8_t)ears_load(me, &x, &y, &z, (int)t);
		free_string(&x); free_string(&y); free_string(&z);
		from_bool(r, &ok);
	} else if (kind < 3) {
		if (kind == 1) {
			uint64_t f[2]; int64_t count;
			to_floats(f, (void *)a[0]); to_int(&count, (void *)a[1]);
			ears_hear(me, sample_at(f, 0), count);
			free_floats(f);
		} else { to_string(&x, (void *)a[0]); ears_match(me, &x); free_string(&x); }
		new_string(&z, me->text);
		from_string(r, &z);
		free_string(&z);
	} else ears_close(me);
}

static const GDExtensionInstanceBindingCallbacks no_binding = { NULL, NULL, NULL };
static GDExtensionInterfaceObjectSetInstanceBinding set_binding;
static GDExtensionObjectPtr make(void *user, GDExtensionBool notify) {
	(void)user; (void)notify;
	GDExtensionObjectPtr object = construct(&base_name);
	Ears *me = mem(sizeof(Ears));
	zero(me, sizeof(Ears));
	set_instance(object, &class_name, me);
	set_binding(object, lib, me, &no_binding);
	return object;
}
static void unmake(void *user, GDExtensionClassInstancePtr self) { (void)user; ears_close(self); unmem(self); }

static GDExtensionInterfaceClassdbRegisterExtensionClassMethod add_method;
static void method(const char *name, int64_t which, int args, const GDExtensionVariantType *kinds, GDExtensionVariantType gives) {
	Name n, none, arg, hint;
	new_name(&n, name); new_name(&none, ""); new_name(&arg, "value"); new_string(&hint, "");
	GDExtensionPropertyInfo in[4], out = { gives, &none, &none, 0, &hint, 6 };
	GDExtensionClassMethodArgumentMetadata meta[4] = { 0, 0, 0, 0 };
	for (int i = 0; i < args; i++) { in[i] = out; in[i].type = kinds[i]; in[i].name = &arg; }
	GDExtensionClassMethodInfo m;
	zero(&m, sizeof m);
	m.name = &n; m.method_userdata = (void *)(intptr_t)which;
	m.call_func = var_call; m.ptrcall_func = ptr_call; m.method_flags = 1;
	m.has_return_value = gives != GDEXTENSION_VARIANT_TYPE_NIL; m.return_value_info = &out;
	m.argument_count = args; m.arguments_info = in; m.arguments_metadata = meta;
	add_method(lib, &class_name, &m);
	free_name(&n); free_name(&none); free_name(&arg); free_string(&hint);
}

static GDExtensionInterfaceGetProcAddress get;
static void begin(void *user, GDExtensionInitializationLevel level) {
	(void)user;
	if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
	new_name(&class_name, "NovaEars"); new_name(&base_name, "RefCounted");
	GDExtensionClassCreationInfo5 c;
	zero(&c, sizeof c);
	c.is_exposed = 1; c.create_instance_func = make; c.free_instance_func = unmake;
	((GDExtensionInterfaceClassdbRegisterExtensionClass5)get("classdb_register_extension_class5"))(lib, &class_name, &base_name, &c);
	const GDExtensionVariantType l[4] = { GDEXTENSION_VARIANT_TYPE_STRING, GDEXTENSION_VARIANT_TYPE_STRING, GDEXTENSION_VARIANT_TYPE_STRING, GDEXTENSION_VARIANT_TYPE_INT };
	const GDExtensionVariantType h[2] = { GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY, GDEXTENSION_VARIANT_TYPE_INT };
	method("load_model", 0, 4, l, GDEXTENSION_VARIANT_TYPE_BOOL);
	method("hear", 1, 2, h, GDEXTENSION_VARIANT_TYPE_STRING);
	method("match", 2, 1, l, GDEXTENSION_VARIANT_TYPE_STRING);
	method("close", 3, 0, NULL, GDEXTENSION_VARIANT_TYPE_NIL);
}
static void end(void *user, GDExtensionInitializationLevel level) {
	(void)user;
	if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
	((GDExtensionInterfaceClassdbUnregisterExtensionClass)get("classdb_unregister_extension_class"))(lib, &class_name);
	free_name(&class_name); free_name(&base_name);
}

__attribute__((visibility("default"))) GDExtensionBool nova_ears_init(GDExtensionInterfaceGetProcAddress g, GDExtensionClassLibraryPtr l, GDExtensionInitialization *init) {
	get = g; lib = l;
	mem = (GDExtensionInterfaceMemAlloc)g("mem_alloc");
	unmem = (GDExtensionInterfaceMemFree)g("mem_free");
	new_name = (GDExtensionInterfaceStringNameNewWithUtf8Chars)g("string_name_new_with_utf8_chars");
	new_string = (GDExtensionInterfaceStringNewWithUtf8Chars)g("string_new_with_utf8_chars");
	to_utf8 = (GDExtensionInterfaceStringToUtf8Chars)g("string_to_utf8_chars");
	sample_at = (GDExtensionInterfacePackedFloat32ArrayOperatorIndexConst)g("packed_float32_array_operator_index_const");
	construct = (GDExtensionInterfaceClassdbConstructObject2)g("classdb_construct_object2");
	set_instance = (GDExtensionInterfaceObjectSetInstance)g("object_set_instance");
	set_binding = (GDExtensionInterfaceObjectSetInstanceBinding)g("object_set_instance_binding");
	add_method = (GDExtensionInterfaceClassdbRegisterExtensionClassMethod)g("classdb_register_extension_class_method");
	GDExtensionInterfaceVariantGetPtrDestructor destroy = (GDExtensionInterfaceVariantGetPtrDestructor)g("variant_get_ptr_destructor");
	free_string = destroy(GDEXTENSION_VARIANT_TYPE_STRING);
	free_name = destroy(GDEXTENSION_VARIANT_TYPE_STRING_NAME);
	free_floats = destroy(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY);
	GDExtensionInterfaceGetVariantFromTypeConstructor from = (GDExtensionInterfaceGetVariantFromTypeConstructor)g("get_variant_from_type_constructor");
	GDExtensionInterfaceGetVariantToTypeConstructor to = (GDExtensionInterfaceGetVariantToTypeConstructor)g("get_variant_to_type_constructor");
	from_bool = from(GDEXTENSION_VARIANT_TYPE_BOOL); from_string = from(GDEXTENSION_VARIANT_TYPE_STRING);
	to_string = to(GDEXTENSION_VARIANT_TYPE_STRING); to_int = to(GDEXTENSION_VARIANT_TYPE_INT); to_floats = to(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY);
	init->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
	init->userdata = NULL; init->initialize = begin; init->deinitialize = end;
	return 1;
}
