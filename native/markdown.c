#include <limits.h>
#include <stdlib.h>
#include <string.h>
#include "gdextension_interface.h"
#include "md4c-html.h"

static const char md4c_license[] __attribute__((used)) =
#include "license.inc"
;

/* Godot's String and StringName each occupy one pointer on the supported
 * desktop targets. Only Godot constructs, converts and destroys them. */
typedef void *StringStorage;
static StringStorage class_name;
static GDExtensionInterfaceGetProcAddress lookup;
static GDExtensionInterfaceStringToUtf8Chars utf8;
static GDExtensionInterfaceStringNewWithUtf8CharsAndLen2 new_string;
static GDExtensionInterfaceVariantGetType variant_type;
static GDExtensionInterfaceVariantDestroy destroy_variant;
static GDExtensionVariantFromTypeConstructorFunc make_variant;
static GDExtensionVariantGetInternalPtrFunc get_string;
static GDExtensionPtrDestructor destroy_string, destroy_name;

typedef struct {
    char *data;
    size_t size, capacity;
    int failed;
} Buffer;

static void append(const char *bytes, MD_SIZE count, void *userdata) {
    Buffer *b = userdata;
    if (!count || b->failed) return;
    if (count > INT_MAX - b->size) {
        b->failed = 1;
        return;
    }
    size_t end = b->size + count;
    if (end > b->capacity) {
        size_t capacity = b->capacity ? b->capacity * 2 : 512;
        if (capacity < end) capacity = end;
        char *data = realloc(b->data, capacity);
        if (!data) {
            b->failed = 1;
            return;
        }
        b->data = data;
        b->capacity = capacity;
    }
    memcpy(b->data + b->size, bytes, count);
    b->size = end;
}

static void render(GDExtensionConstStringPtr source, GDExtensionStringPtr result) {
    GDExtensionInt size = utf8(source, NULL, 0);
    char *input = size > 0 && size <= INT_MAX ? malloc((size_t)size) : NULL;
    Buffer html = {0};
    if (input) {
        utf8(source, input, size);
        int status = md_html(input, (MD_SIZE)size, append, &html,
                             MD_DIALECT_GITHUB | MD_FLAG_NOHTML, MD_HTML_FLAG_XHTML);
        free(input);
        if (status || html.failed) html.size = 0;
    }
    destroy_string(result);
    new_string(result, html.size ? html.data : "", html.size);
    free(html.data);
}

static void call(void *data, GDExtensionClassInstancePtr instance,
                 const GDExtensionConstVariantPtr *args, GDExtensionInt count,
                 GDExtensionVariantPtr result, GDExtensionCallError *error) {
    (void)data;
    (void)instance;
    if (count != 1) {
        error->error = count < 1 ? GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS
                                 : GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS;
        error->expected = 1;
        return;
    }
    if (variant_type(args[0]) != GDEXTENSION_VARIANT_TYPE_STRING) {
        error->error = GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;
        error->argument = 0;
        error->expected = GDEXTENSION_VARIANT_TYPE_STRING;
        return;
    }
    error->error = GDEXTENSION_CALL_OK;
    if (!result) return;
    StringStorage output;
    new_string(&output, "", 0);
    render(get_string((GDExtensionVariantPtr)args[0]), &output);
    destroy_variant(result);
    make_variant(result, &output);
    destroy_string(&output);
}

static void ptrcall(void *data, GDExtensionClassInstancePtr instance,
                    const GDExtensionConstTypePtr *args, GDExtensionTypePtr result) {
    (void)data;
    (void)instance;
    if (!result) return;
    render(args[0], result);
}

/* The class has a single static method and cannot be instantiated. */
static void free_instance(void *data, GDExtensionClassInstancePtr instance) {
    (void)data;
    (void)instance;
}

#define API(type, symbol) ((GDExtensionInterface##type)lookup(#symbol))

static void initialize(void *library, GDExtensionInitializationLevel level) {
    if (level != GDEXTENSION_INITIALIZATION_SCENE) return;

    utf8 = API(StringToUtf8Chars, string_to_utf8_chars);
    new_string = API(StringNewWithUtf8CharsAndLen2, string_new_with_utf8_chars_and_len2);
    variant_type = API(VariantGetType, variant_get_type);
    destroy_variant = API(VariantDestroy, variant_destroy);
    get_string = API(GetVariantGetInternalPtrFunc, variant_get_ptr_internal_getter)(GDEXTENSION_VARIANT_TYPE_STRING);
    make_variant = API(GetVariantFromTypeConstructor, get_variant_from_type_constructor)(GDEXTENSION_VARIANT_TYPE_STRING);
    destroy_string = API(VariantGetPtrDestructor, variant_get_ptr_destructor)(GDEXTENSION_VARIANT_TYPE_STRING);
    destroy_name = API(VariantGetPtrDestructor, variant_get_ptr_destructor)(GDEXTENSION_VARIANT_TYPE_STRING_NAME);

    GDExtensionInterfaceStringNameNewWithUtf8Chars name = API(StringNameNewWithUtf8Chars, string_name_new_with_utf8_chars);
    StringStorage base, method, source, blank, hint;
    name(&class_name, "WorkflowMarkdown");
    name(&base, "Object");
    name(&method, "render");
    name(&source, "source");
    name(&blank, "");
    new_string(&hint, "", 0);

    GDExtensionClassCreationInfo6 info = {
        .is_abstract = 1, .is_exposed = 1, .free_instance_func = free_instance
    };
    API(ClassdbRegisterExtensionClass6, classdb_register_extension_class6)(library, &class_name, &base, &info);

    GDExtensionPropertyInfo output = {
        .type = GDEXTENSION_VARIANT_TYPE_STRING, .name = &blank,
        .class_name = &blank, .hint_string = &hint, .usage = 6
    };
    GDExtensionPropertyInfo input = output;
    input.name = &source;
    GDExtensionClassMethodArgumentMetadata metadata = GDEXTENSION_METHOD_ARGUMENT_METADATA_NONE;
    GDExtensionClassMethodInfo fn = {
        .name = &method, .call_func = call, .ptrcall_func = ptrcall,
        .method_flags = GDEXTENSION_METHOD_FLAG_NORMAL | GDEXTENSION_METHOD_FLAG_STATIC,
        .has_return_value = 1, .return_value_info = &output,
        .argument_count = 1, .arguments_info = &input, .arguments_metadata = &metadata
    };
    API(ClassdbRegisterExtensionClassMethod, classdb_register_extension_class_method)(library, &class_name, &fn);
    destroy_string(&hint);
    destroy_name(&blank);
    destroy_name(&source);
    destroy_name(&method);
    destroy_name(&base);
}

static void deinitialize(void *library, GDExtensionInitializationLevel level) {
    if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
    API(ClassdbUnregisterExtensionClass, classdb_unregister_extension_class)(library, &class_name);
    destroy_name(&class_name);
}

#ifdef _WIN32
__declspec(dllexport)
#else
__attribute__((visibility("default")))
#endif
GDExtensionBool workflow_markdown_init(GDExtensionInterfaceGetProcAddress get_proc_address,
                                       GDExtensionClassLibraryPtr library, GDExtensionInitialization *init) {
    lookup = get_proc_address;
    *init = (GDExtensionInitialization){
        .minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE,
        .userdata = library, .initialize = initialize, .deinitialize = deinitialize
    };
    return 1;
}
