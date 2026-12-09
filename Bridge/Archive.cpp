#include "AnPi.h"
#include "phoneme/archive/ZipArchive.hpp"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <memory>
#ifdef __APPLE__
#include <CommonCrypto/CommonDigest.h>
#else
#include <openssl/sha.h>
#endif
using phoneme::archive::ZipArchive;
void *anpi_zip_open(const char *path, char *error, size_t capacity) {
    phoneme::archive::ZipLimits limits;
    limits.maximum_archive_bytes = 96U << 20;
    limits.maximum_total_uncompressed_bytes = 192U << 20;
    limits.maximum_entries = 16000;
    auto result = ZipArchive::open(path, limits);
    if (!result) {
        std::snprintf(error, capacity, "%s", result.error().message.c_str());
        return nullptr;
    }
    return new ZipArchive(std::move(*result));
}
void anpi_zip_close(void *handle) { delete static_cast<ZipArchive *>(handle); }
size_t anpi_zip_count(void *handle) { return static_cast<ZipArchive *>(handle)->entries().size(); }
const char *anpi_zip_name(void *handle, size_t index) {
    const auto &entries = static_cast<ZipArchive *>(handle)->entries();
    return index < entries.size() ? entries[index].name.c_str() : nullptr;
}
long long anpi_zip_read(void *handle, const char *name, size_t limit, unsigned char **bytes) {
    auto *archive = static_cast<ZipArchive *>(handle);
    auto *entry = archive->find(name);
    if (!entry || entry->uncompressed_size > limit) return -1;
    auto result = archive->read(*entry);
    if (!result) return -1;
    auto copy = static_cast<unsigned char *>(std::malloc(result->size() + 1));
    if (!copy) return -1;
    if (!result->empty()) std::memcpy(copy, result->data(), result->size());
    *bytes = copy;
    return static_cast<long long>(result->size());
}
void anpi_free(void *bytes) { std::free(bytes); }
void anpi_zip_digest(void *handle, char *out65) {
    const auto bytes = static_cast<ZipArchive *>(handle)->raw_bytes();
    unsigned char digest[32];
#ifdef __APPLE__
    CC_SHA256(bytes.data(), static_cast<CC_LONG>(bytes.size()), digest);
#else
    SHA256(bytes.data(), bytes.size(), digest);
#endif
    for (size_t i = 0; i < sizeof(digest); ++i) std::snprintf(out65 + 2*i, 3, "%02x", digest[i]);
}
