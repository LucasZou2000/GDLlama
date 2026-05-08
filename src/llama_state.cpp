#include "llama_state.hpp"
#include "logging_utils.hpp"
#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#endif
#include <ggml-backend.h>
#include <string>

static const char * gdllama_backend_device_type_name(enum ggml_backend_dev_type type) {
    switch (type) {
        case GGML_BACKEND_DEVICE_TYPE_CPU:
            return "CPU";
        case GGML_BACKEND_DEVICE_TYPE_GPU:
            return "GPU";
        case GGML_BACKEND_DEVICE_TYPE_IGPU:
            return "IGPU";
        case GGML_BACKEND_DEVICE_TYPE_ACCEL:
            return "ACCEL";
        default:
            return "UNKNOWN";
    }
}

static void gdllama_log_backend_devices() {
    const size_t device_count = ggml_backend_dev_count();
    GDLOG_INFO("GGML backend device count: " + std::to_string(device_count));
    GDLOG_INFO(std::string("GGML GPU offload supported: ") + (llama_supports_gpu_offload() ? "yes" : "no"));

    for (size_t i = 0; i < device_count; ++i) {
        ggml_backend_dev_t dev = ggml_backend_dev_get(i);
        ggml_backend_dev_props props = {};
        ggml_backend_dev_get_props(dev, &props);

        GDLOG_INFO(
            "GGML device[" + std::to_string(i) + "]: " +
            gdllama_backend_device_type_name(props.type) + " / " +
            (props.name ? props.name : "unknown") + " / " +
            (props.description ? props.description : "unknown") +
            " / free=" + std::to_string(props.memory_free / 1024 / 1024) + " MiB" +
            " / total=" + std::to_string(props.memory_total / 1024 / 1024) + " MiB"
        );
    }
}

LlamaState::LlamaState() : model(nullptr), model_context(nullptr), is_model_loaded(false) {}

LlamaState::~LlamaState() {
    unload();
}

bool LlamaState::load(common_params & params) {
    if (is_model_loaded) {
        GDLOG_WARN("A model is already loaded. GDLlama will unload it before loading the new one.");
        unload();
    }

    GDLOG_DEBUG("Loading model from path: " + params.model.path);

    llama_backend_init();

    static bool backends_loaded = false;
    if (!backends_loaded) {
        // Load GGML backend DLLs from the same directory as this GDExtension DLL.
        GDLOG_INFO("Loading GGML backend(s)...");
#ifdef _WIN32
        // Make addon/bin visible to dependency resolution when Godot's process cwd is not addon/bin.
        static int _anchor = 0;
        HMODULE hMod = NULL;
        if (GetModuleHandleExA(
                GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                reinterpret_cast<LPCSTR>(&_anchor), &hMod)) {
            char dll_path[MAX_PATH];
            if (GetModuleFileNameA(hMod, dll_path, MAX_PATH) > 0) {
                std::string full_path(dll_path);
                auto pos = full_path.find_last_of("\\/");
                if (pos != std::string::npos) {
                    std::string dir = full_path.substr(0, pos + 1);
                    SetDllDirectoryA(dir.c_str());
                    GDLOG_INFO("Loading GGML backends from: " + dir);
                    ggml_backend_load_all_from_path(dir.c_str());
                }
            }
        }
#else
        ggml_backend_load_all();
#endif
        backends_loaded = true;
    } else {
        GDLOG_INFO("GGML backend(s) already loaded; skipping reload.");
    }

    gdllama_log_backend_devices();
    llama_numa_init(params.numa);

    llama_init_result = common_init_from_params(params);
    model = llama_init_result.model.get();
    model_context = llama_init_result.context.get();

    if (model == nullptr) {
        GDLOG_ERROR("Failed to load model.");
        llama_backend_free();
        return false;
    }

    if (model_context == nullptr) {
        GDLOG_ERROR("Failed to create context.");
        llama_backend_free();
        return false;
    }

    is_model_loaded = true;
    GDLOG_DEBUG("Model loaded successfully.");
    return true;
}

void LlamaState::unload() {
    if (!is_model_loaded) {
        GDLOG_DEBUG("Model is not loaded.");
        return;
    }

    GDLOG_DEBUG("Unloading model...");

    llama_init_result = {};

    llama_backend_free();

    model = nullptr;
    model_context = nullptr;
    is_model_loaded = false;

    GDLOG_DEBUG("Model unloaded.");
}

bool LlamaState::is_loaded() const {
    return is_model_loaded;
}

llama_context* LlamaState::get_context() {
    return model_context;
}

llama_model* LlamaState::get_model() {
    return model;
}