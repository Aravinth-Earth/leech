// One material-registration entry point for both UI hosts: the Linux wgpu backend compiles WGSL
// (vendor/ui/linux/wgpu_linux.c, blood_linux_register_material), the macOS Metal host compiles
// MSL (ui pkg/mac/shell_mac.m, blood_mac_register_material). liquid.blood picks the source
// language with std.os.linux(). Returns the slot when the pipeline compiled, 0 otherwise.
#include <stdint.h>

uint32_t blood_linux_register_material(uint64_t host, uint64_t slot, const uint8_t *src, uint64_t src_len, const uint8_t *fn, uint64_t fn_len);
uint32_t blood_mac_register_material(uint64_t host, uint32_t slot, const char *src, uint64_t src_len, const char *fn, uint64_t fn_len);

uint32_t leech_register_material(uint64_t host, uint64_t slot, const uint8_t *src, uint64_t src_len, const uint8_t *fn, uint64_t fn_len) {
#if defined(__linux__)
    return (uint32_t)blood_linux_register_material(host, slot, src, src_len, fn, fn_len);
#elif defined(__APPLE__)
    return (uint32_t)blood_mac_register_material(host, (uint32_t)slot, (const char *)src, src_len, (const char *)fn, fn_len);
#else
    (void)host; (void)slot; (void)src; (void)src_len; (void)fn; (void)fn_len;
    return 0u;
#endif
}
