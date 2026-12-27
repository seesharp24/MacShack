// Read-only ARM64 Mac test. Run only this test's managed methods, using the
// game's Mono runtime and BCL. No UnityPlayer, Steam API or game assemblies.
#include <dlfcn.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

typedef void *P;
#define API(X) \
 X(void, set_dirs, const char *, const char *) \
 X(void, set_assemblies_path, const char *) \
 X(void, config_parse, const char *) \
 X(void, jit_set_aot_mode, int) \
 X(P, jit_init_version, const char *, const char *) \
 X(P, get_corlib, void) \
 X(P, class_from_name, P, const char *, const char *) \
 X(P, class_get_method_from_name, P, const char *, int) \
 X(P, class_get_field_from_name, P, const char *) \
 X(P, class_get_name, P) \
 X(P, class_get_type, P) \
 X(P, reflection_type_from_name, char *, P) \
 X(P, type_get_object, P, P) \
 X(P, field_get_value_object, P, P, P) \
 X(P, array_new, P, P, uintptr_t) \
 X(P, array_addr_with_size, P, int, uintptr_t) \
 X(void, gc_wbarrier_set_arrayref, P, P, P) \
 X(P, string_new, P, const char *) \
 X(P, object_new, P, P) \
 X(P, object_unbox, P) \
 X(P, object_get_class, P) \
 X(P, runtime_invoke, P, P, P *, P *) \
 X(P, runtime_delegate_invoke, P, P *, P *) \
 X(int, gc_max_generation, void) \
 X(void, gc_collect, int) \
 X(int, gc_collection_count, int) \
 X(uintptr_t, gchandle_new_v2, P, int) \
 X(P, gchandle_get_target_v2, uintptr_t) \
 X(P, thread_attach, P) \
 X(void, thread_detach, P) \
 X(void, thread_info_detach, void)
#define DECLARE(t, name, ...) static t (*name)(__VA_ARGS__);
API(DECLARE)
static P domain, core, dm, types, ctor, get_il, declare, emit, create;
// Mono does not scan arbitrary native globals. Root the managed references
// through the embedding API for this short-lived process.
static uintptr_t int_root, func_root, op[6];
static const char *instructions[] = {"Ldarg_0", "Ldc_I4_2", "Mul", "Stloc_0", "Ldloc_0", "Ret"};

static void fail(const char *message) {
    fprintf(stderr, "FAIL %s\n", message);
    _exit(2);
}
static P check(P value, const char *what) {
    if (!value) fail(what);
    return value;
}
static P method(P cls, const char *name, int n) {
    return check(class_get_method_from_name(cls, name, n), name);
}
static void exception(P ex, const char *stage) {
    if (ex) {
        fprintf(stderr, "Managed exception at %s: %s\n", stage, (char *)class_get_name(object_get_class(ex)));
        _exit(3);
    }
}
static P call(P m, P target, P *args, const char *stage) {
    P ex = NULL;
    P result = runtime_invoke(m, target, args, &ex);
    exception(ex, stage);
    return result;
}
static void prepare(void) {
    const char *ns = "System.Reflection.Emit";
    dm = check(class_from_name(core, ns, "DynamicMethod"), "DynamicMethod");
    P il = check(class_from_name(core, ns, "ILGenerator"), "ILGenerator");
    P ops = check(class_from_name(core, ns, "OpCodes"), "OpCodes");
    types = check(class_from_name(core,"System","Type"), "Type");
    int_root = gchandle_new_v2(check(type_get_object(domain, class_get_type(check(class_from_name(core, "System", "Int32"), "Int32"))), "int type"), 1);
    char signature[] = "System.Func`2[System.Int32,System.Int32]";
    func_root = gchandle_new_v2(check(type_get_object(domain,check(reflection_type_from_name(signature,core),"Func<int,int>")), "delegate type"), 1);
    ctor = method(dm, ".ctor", 3);
    get_il = method(dm, "GetILGenerator", 0);
    declare = method(il, "DeclareLocal", 1);
    emit = method(il, "Emit", 1);
    create = method(dm, "CreateDelegate", 1);
    for (int i=0; i<6; ++i) {
        P field = check(class_get_field_from_name(ops, instructions[i]), instructions[i]);
        op[i] = gchandle_new_v2(check(field_get_value_object(domain, field, NULL), instructions[i]), 1);
    }
}
static P make_delegate(void) {
    P int_type = gchandle_get_target_v2(int_root), func_type = gchandle_get_target_v2(func_root);
    P args = check(array_new(domain, types, 1), "parameter types");
    gc_wbarrier_set_arrayref(args, array_addr_with_size(args, sizeof(P), 0), int_type);
    P obj = check(object_new(domain, dm), "new method");
    call(ctor, obj, (P[]){string_new(domain, "DoubleValue"), int_type, args}, "DynamicMethod");
    P il = check(call(get_il, obj, NULL, "GetILGenerator"), "ILGenerator");
    check(call(declare, il, &int_type, "DeclareLocal"), "local slot");
    for (int i=0; i<6; ++i)
        call(emit, il, (P[]){object_unbox(gchandle_get_target_v2(op[i]))}, instructions[i]);
    return check(call(create, obj, &func_type, "CreateDelegate"), "delegate");
}
static void verify(P fn, int x) {
    P ex = NULL;
    P value = runtime_delegate_invoke(fn, (P[]){&x}, &ex);
    exception(ex, "delegate invoke");
    if (*(int *)object_unbox(check(value, "boxed result")) != x*2) fail("incorrect result");
}
static void *worker(void *arg) {
    P thread = check(thread_attach(domain), "attach");
    for (int i=0; i<50; ++i) {
        P fn = make_delegate();
        for (int j=0; j<16; ++j)
            verify(fn, 1000*(*(int *)arg) + 16*i+j-2000);
    }
    thread_detach(thread);
    thread_info_detach();
    return NULL;
}
int main(int argc, char **argv) {
    if (argc != 6) fail("expected library, managed, lib, etc, and default or interp");
    setbuf(stdout, NULL);
    P h = dlopen(argv[1], RTLD_NOW|RTLD_GLOBAL);
    if (!h) fail(dlerror());
#define LOAD(t, name, ...) name = check(dlsym(h, "mono_" #name), "mono_" #name);
    API(LOAD)
    set_dirs(argv[3], argv[4]);
    set_assemblies_path(argv[2]);
    config_parse(NULL);
    if (!strcmp(argv[5], "interp")) jit_set_aot_mode(8);
    else if (strcmp(argv[5], "default")) fail("unknown mode");
    puts("Initializing Mono");
    domain = check(jit_init_version("LocalEmitTest", "v4.0.30319"), "domain");
    core = check(get_corlib(), "corlib");
    puts("Loading reflection types");
    prepare();
    puts("Generating delegate");
    uintptr_t first = gchandle_new_v2(make_delegate(), 0);
    verify(gchandle_get_target_v2(first),21);
    puts("PASS generated method 21 -> 42");
    int gen = gc_max_generation(), before = gc_collection_count(gen);
    gc_collect(gen);
    verify(gchandle_get_target_v2(first),-23);
    if (gc_collection_count(gen) <= before) fail("no collection recorded");
    puts("PASS delegate retained after GC");
    pthread_t threads[4];
    int ids[] = {0,1,2,3};
    for (int i=0; i<4; ++i)
        if (pthread_create(&threads[i], NULL, worker, &ids[i])) fail("pthread_create");
    for (int i=0; i<4; ++i)
        if (pthread_join(threads[i], NULL)) fail("pthread_join");
    gc_collect(gen);
    verify(gchandle_get_target_v2(first), 333);
    puts("PASS 4 workers, 200 generated delegates, 3200 worker calls, 2 explicit collections");
    return 0;
}
