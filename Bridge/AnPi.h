#pragma once
#include "PhoneMECore.h"
#include <stddef.h>
#ifdef __cplusplus
extern "C" {
#endif
void *anpi_zip_open(const char *path, char *error, size_t capacity);
void anpi_zip_close(void *handle);
size_t anpi_zip_count(void *handle);
const char *anpi_zip_name(void *handle, size_t index);
long long anpi_zip_read(void *handle, const char *name, size_t limit, unsigned char **bytes);
void anpi_free(void *bytes);
void anpi_zip_digest(void *handle, char *out65);
#ifdef __cplusplus
}
#endif
