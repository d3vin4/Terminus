// Placeholder to satisfy xct's link step; build.sh removes this object and
// relinks against the real -lcompression from the iOS SDK.
#include <stddef.h>
#include <stdint.h>
size_t compression_decode_buffer(uint8_t *d, size_t ds, const uint8_t *s, size_t ss, void *sc, uint32_t a) { return 0; }
size_t compression_encode_buffer(uint8_t *d, size_t ds, const uint8_t *s, size_t ss, void *sc, uint32_t a) { return 0; }
