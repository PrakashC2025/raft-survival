// NovaEars: hears one English sentence, offline. A thin GDExtension in plain C
// round sherpa-onnx (Apache-2.0), which is opened only when the mic is first
// used, so a player who never talks to NOVA pays nothing. See build.sh.
#include "gdextension_interface.h"
#include "sherpa-onnx/c-api/c-api.h"
#include <stddef.h>
void *dlopen(const char *, int);
void *dlsym(void *, const char *);

typedef struct { uint64_t p; } Name;      // String and StringName: one pointer
typedef struct {
	const SherpaOnnxOnlineRecognizer *mind;
	const SherpaOnnxOnlineStream *line;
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

// sherpa-onnx, looked up at run time
static __typeof__(&SherpaOnnxCreateOnlineRecognizer) so_create;
static __typeof__(&SherpaOnnxDestroyOnlineRecognizer) so_destroy;
static __typeof__(&SherpaOnnxCreateOnlineStream) so_stream;
static __typeof__(&SherpaOnnxDestroyOnlineStream) so_end_stream;
static __typeof__(&SherpaOnnxOnlineStreamAcceptWaveform) so_accept;
static __typeof__(&SherpaOnnxIsOnlineStreamReady) so_ready;
static __typeof__(&SherpaOnnxDecodeOnlineStream) so_decode;
static __typeof__(&SherpaOnnxGetOnlineStreamResult) so_result;
static __typeof__(&SherpaOnnxDestroyOnlineRecognizerResult) so_free_result;
static __typeof__(&SherpaOnnxOnlineStreamInputFinished) so_finished;

static int open_library(const char *path) {
	if (so_finished) return 1;
	void *so = dlopen(path, 2);
	if (!so) return 0;
	so_create = dlsym(so, "SherpaOnnxCreateOnlineRecognizer");
	so_destroy = dlsym(so, "SherpaOnnxDestroyOnlineRecognizer");
	so_stream = dlsym(so, "SherpaOnnxCreateOnlineStream");
	so_end_stream = dlsym(so, "SherpaOnnxDestroyOnlineStream");
	so_accept = dlsym(so, "SherpaOnnxOnlineStreamAcceptWaveform");
	so_ready = dlsym(so, "SherpaOnnxIsOnlineStreamReady");
	so_decode = dlsym(so, "SherpaOnnxDecodeOnlineStream");
	so_result = dlsym(so, "SherpaOnnxGetOnlineStreamResult");
	so_free_result = dlsym(so, "SherpaOnnxDestroyOnlineRecognizerResult");
	so_finished = dlsym(so, "SherpaOnnxOnlineStreamInputFinished");
	return so_create && so_destroy && so_stream && so_end_stream && so_accept && so_ready && so_decode && so_result && so_free_result && so_finished;
}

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

// load(library, folder, threads) -> bool. Slow: call it from a thread.
static int ears_load(Ears *me, GDExtensionConstStringPtr library, GDExtensionConstStringPtr folder, int threads) {
	char path[512], dir[512], e[512], d[512], j[512], t[512];
	if (me->mind) return 1;
	text_of(library, path, 512);
	text_of(folder, dir, 512);
	if (!open_library(path)) return 0;
	SherpaOnnxOnlineRecognizerConfig c;
	zero(&c, sizeof c);
	c.feat_config.sample_rate = 16000;
	c.feat_config.feature_dim = 80;
	c.model_config.transducer.encoder = join(e, dir, "encoder.onnx");
	c.model_config.transducer.decoder = join(d, dir, "decoder.onnx");
	c.model_config.transducer.joiner = join(j, dir, "joiner.onnx");
	c.model_config.tokens = join(t, dir, "tokens.txt");
	c.model_config.num_threads = threads;
	c.model_config.provider = "cpu";
	c.decoding_method = "modified_beam_search";   // greedy swallows the first word
	c.max_active_paths = 4;
	me->mind = so_create(&c);
	return me->mind != NULL;
}

// hear(samples at 16 kHz, count, last) -> the words so far
static void ears_hear(Ears *me, GDExtensionConstTypePtr floats, int64_t count, int last) {
	if (!me->mind) { me->text[0] = 0; return; }
	if (!me->line) { me->line = so_stream(me->mind); me->text[0] = 0; }
	if (count > 0) so_accept(me->line, 16000, sample_at(floats, 0), (int32_t)count);
	if (last) so_finished(me->line);
	while (so_ready(me->mind, me->line)) so_decode(me->mind, me->line);
	const SherpaOnnxOnlineRecognizerResult *r = so_result(me->mind, me->line);
	int i = 0;
	if (r) {
		for (; r->text && r->text[i] && i < 1023; i++) me->text[i] = r->text[i];
		so_free_result(r);
	}
	me->text[i] = 0;
	if (last) { so_end_stream(me->line); me->line = NULL; }
}
static void ears_close(Ears *me) {
	if (me->line) so_end_stream(me->line);
	if (me->mind) so_destroy(me->mind);
	me->line = NULL;
	me->mind = NULL;
}

// ---- Godot's two ways of calling a method. `which`: 0 load, 1 hear, 2 close.
static void ptr_call(void *which, GDExtensionClassInstancePtr self, const GDExtensionConstTypePtr *a, GDExtensionTypePtr r) {
	Ears *me = self;
	switch ((intptr_t)which) {
		case 0: *(uint8_t *)r = (uint8_t)ears_load(me, a[0], a[1], (int)*(const int64_t *)a[2]); break;
		case 1:
			ears_hear(me, a[0], *(const int64_t *)a[1], *(const int64_t *)a[2] != 0);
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
	if (kind < 2 && n != 3) { err->error = n < 3 ? GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS : GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS; err->expected = 3; return; }
	if (kind == 0) {
		Name x, y; int64_t t; uint8_t ok;
		to_string(&x, (void *)a[0]); to_string(&y, (void *)a[1]); to_int(&t, (void *)a[2]);
		ok = (uint8_t)ears_load(me, &x, &y, (int)t);
		free_string(&x); free_string(&y);
		from_bool(r, &ok);
	} else if (kind == 1) {
		uint64_t f[2]; int64_t count, last; Name out;
		to_floats(f, (void *)a[0]); to_int(&count, (void *)a[1]); to_int(&last, (void *)a[2]);
		ears_hear(me, f, count, last != 0);
		free_floats(f);
		new_string(&out, me->text);
		from_string(r, &out);
		free_string(&out);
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
	GDExtensionPropertyInfo in[3], out = { gives, &none, &none, 0, &hint, 6 };
	GDExtensionClassMethodArgumentMetadata meta[3] = { 0, 0, 0 };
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
	const GDExtensionVariantType l[3] = { GDEXTENSION_VARIANT_TYPE_STRING, GDEXTENSION_VARIANT_TYPE_STRING, GDEXTENSION_VARIANT_TYPE_INT };
	const GDExtensionVariantType h[3] = { GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY, GDEXTENSION_VARIANT_TYPE_INT, GDEXTENSION_VARIANT_TYPE_INT };
	method("load_model", 0, 3, l, GDEXTENSION_VARIANT_TYPE_BOOL);
	method("hear", 1, 3, h, GDEXTENSION_VARIANT_TYPE_STRING);
	method("close", 2, 0, NULL, GDEXTENSION_VARIANT_TYPE_NIL);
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
